// Streaming Windows IMA ADPCM via the system Audio Compression Manager.
// libmpv owns each open stream until close, including on seek or replacement.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <mmsystem.h>
#include <mmreg.h>
#include <msacm.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <memory>
#include <new>
#include <string_view>

namespace {

// Read-only callback ABI of the pinned libmpv client API (stream_cb.h).
struct StreamInfo {
  void* cookie;
  int64_t (*read)(void*, char*, uint64_t);
  int64_t (*seek)(void*, int64_t);
  int64_t (*size)(void*);
  void (*close)(void*);
  void (*cancel)(void*);
};

struct Chunk {
  DWORD id;
  DWORD size;
};

struct PcmHeader {
  Chunk riff{FOURCC_RIFF, 0};
  DWORD wave = mmioFOURCC('W', 'A', 'V', 'E');
  Chunk fmt{mmioFOURCC('f', 'm', 't', ' '), 16};
  PCMWAVEFORMAT format{};
  Chunk data{mmioFOURCC('d', 'a', 't', 'a'), 0};
};
static_assert(sizeof(PcmHeader) == 44);

class ImaWave {
 public:
  ~ImaWave() {
    if (prepared_) acmStreamUnprepareHeader(stream_, &block_, 0);
    if (stream_) acmStreamClose(stream_, 0);
    if (file_ != INVALID_HANDLE_VALUE) CloseHandle(file_);
  }

  bool Open(const wchar_t* path) {
    // The callback accepts only absolute drive paths, never device names or
    // URIs that could redirect a playlist entry to another protocol.
    const std::wstring_view name(path);
    if (name.size() < 4 || name[1] != L':' ||
        (name[2] != L'\\' && name[2] != L'/') ||
        !((name[0] >= L'A' && name[0] <= L'Z') ||
          (name[0] >= L'a' && name[0] <= L'z'))) return false;
    const DWORD flags = GetFileAttributesW(path);
    if (flags & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT |
                 FILE_ATTRIBUTE_OFFLINE | FILE_ATTRIBUTE_RECALL_ON_OPEN |
                 FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS)) return false;
    file_ = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE,
                        nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT,
                        nullptr);
    if (file_ == INVALID_HANDLE_VALUE || GetFileType(file_) != FILE_TYPE_DISK ||
        !ReadHeader()) return false;
    if (acmStreamOpen(&stream_, nullptr, &source_.wfx, &output_, nullptr,
                      0, 0, ACM_STREAMOPENF_NONREALTIME) != MMSYSERR_NOERROR)
      return false;
    block_.cbStruct = sizeof(block_);
    block_.cbSrcLength = source_.wfx.nBlockAlign;
    block_.cbDstLength = source_.wSamplesPerBlock * output_.nBlockAlign;
    input_.reset(new (std::nothrow) BYTE[block_.cbSrcLength]);
    pcm_.reset(new (std::nothrow) BYTE[block_.cbDstLength]);
    if (!input_ || !pcm_) return false;
    block_.pbSrc = input_.get();
    block_.pbDst = pcm_.get();
    prepared_ = acmStreamPrepareHeader(stream_, &block_, 0) == MMSYSERR_NOERROR;
    return prepared_ && Decode(0);
  }

  int64_t DurationMs() const {
    return (int64_t{header_.data.size} * 1000 + output_.nAvgBytesPerSec / 2) /
           output_.nAvgBytesPerSec;
  }

  int64_t Size() const { return int64_t{header_.data.size} + sizeof(header_); }

  int64_t Seek(int64_t offset) {
    if (offset < 0 || offset > Size()) return -1;
    position_ = offset;
    return offset;
  }

  int64_t Read(char* dst, uint64_t count) {
    const uint64_t start = position_;
    const uint64_t left = Size() - position_;
    if (!left || !count) return 0;
    if (start < sizeof(header_)) {
      count = std::min(count, sizeof(header_) - start);
      std::memcpy(dst, reinterpret_cast<const char*>(&header_) + start, count);
    } else {
      const auto offset = start - sizeof(header_);
      const auto index = offset / block_.cbDstLength;
      if (index != decoded_ && !Decode(index)) return -1;
      const auto skip = offset % block_.cbDstLength;
      count = std::min({count, left, block_.cbDstLength - skip});
      std::memcpy(dst, pcm_.get() + skip, count);
    }
    position_ += count;
    return count;
  }

 private:
  bool ReadAt(int64_t offset, void* data, DWORD size) {
    LARGE_INTEGER pos{};
    pos.QuadPart = offset;
    DWORD bytes = 0;
    return SetFilePointerEx(file_, pos, nullptr, FILE_BEGIN) &&
           ReadFile(file_, data, size, &bytes, nullptr) && bytes == size;
  }

  bool ReadHeader() {
    LARGE_INTEGER size{};
    DWORD riff[3]{};
    if (!GetFileSizeEx(file_, &size) || !ReadAt(0, riff, sizeof(riff)) ||
        riff[0] != FOURCC_RIFF || riff[2] != header_.wave) return false;
    const int64_t end = int64_t{riff[1]} + 8;
    if (end > size.QuadPart) return false;
    int64_t cursor = sizeof(riff);
    DWORD data_bytes = 0;
    DWORD frames = 0;
    for (int i = 0; i < 64 && cursor + 8 <= end; ++i) {
      Chunk chunk{};
      if (!ReadAt(cursor, &chunk, sizeof(chunk))) return false;
      cursor += sizeof(chunk);
      if (cursor + chunk.size > end) return false;
      if (chunk.id == header_.fmt.id) {
        if (chunk.size < sizeof(source_) ||
            !ReadAt(cursor, &source_, sizeof(source_)) ||
            source_.wfx.wFormatTag != WAVE_FORMAT_DVI_ADPCM) return false;
      } else if (chunk.id == mmioFOURCC('f', 'a', 'c', 't')) {
        if (chunk.size < 4 || !ReadAt(cursor, &frames, 4)) return false;
      } else if (chunk.id == header_.data.id) {
        data_start_ = cursor;
        data_bytes = chunk.size;
        break;
      }
      cursor += chunk.size + (chunk.size & 1LL);
    }
    auto& src = source_.wfx;
    const WORD channels = src.nChannels;
    const DWORD rate = src.nSamplesPerSec;
    const WORD align = src.nBlockAlign;
    if (!data_bytes || (channels != 1 && channels != 2) ||
        rate < 1000 || rate > 384000 || !src.nAvgBytesPerSec ||
        src.nAvgBytesPerSec > 2000000 || src.wBitsPerSample != 4 ||
        src.cbSize != 2 || align < 4 * channels || align % (4 * channels) ||
        data_bytes % align || source_.wSamplesPerBlock !=
            (align - 4 * channels) * 2 / channels + 1) return false;
    // Recorder headers can round the average byte rate. Only complete IMA
    // blocks and an optional final fact sample count determine PCM length.
    const uint64_t total = uint64_t{data_bytes / align} * source_.wSamplesPerBlock;
    const uint64_t valid = frames && frames <= total &&
        total - frames < source_.wSamplesPerBlock ? frames : total;
    const WORD stride = channels * 2;
    if (valid * stride > UINT32_MAX - 36) return false;
    output_ = {WAVE_FORMAT_PCM, channels, rate, rate * stride, stride, 16, 0};
    header_.format = {{WAVE_FORMAT_PCM, channels, rate, rate * stride, stride}, 16};
    header_.data.size = static_cast<DWORD>(valid * stride);
    header_.riff.size = 36 + header_.data.size;
    return true;
  }

  bool Decode(uint64_t index) {
    decoded_ = UINT64_MAX;
    if (!ReadAt(data_start_ + index * block_.cbSrcLength, input_.get(),
                block_.cbSrcLength)) return false;
    // IMA blocks carry independent predictors. Reset also covers nonsequential
    // seeks; never decode intervening blocks to reach the requested frame.
    if (acmStreamConvert(stream_, &block_, ACM_STREAMCONVERTF_BLOCKALIGN |
                         ACM_STREAMCONVERTF_START) != MMSYSERR_NOERROR ||
        block_.cbSrcLengthUsed != block_.cbSrcLength ||
        block_.cbDstLengthUsed != block_.cbDstLength) return false;
    decoded_ = index;
    return true;
  }

  HANDLE file_ = INVALID_HANDLE_VALUE;
  HACMSTREAM stream_ = nullptr;
  DVIADPCMWAVEFORMAT source_{};
  WAVEFORMATEX output_{};
  PcmHeader header_{};
  ACMSTREAMHEADER block_{};
  std::unique_ptr<BYTE[]> input_;
  std::unique_ptr<BYTE[]> pcm_;
  bool prepared_ = false;
  uint64_t decoded_ = UINT64_MAX;
  int64_t data_start_ = 0;
  int64_t position_ = 0;
};

}  // namespace

extern "C" __declspec(dllexport) int64_t MpvAudioKitImaWaveDurationMs(
    const wchar_t* path) {
  ImaWave source;
  return source.Open(path) ? source.DurationMs() : 0;
}

extern "C" __declspec(dllexport) int MpvAudioKitOpenImaWave(
    void*, char* uri, StreamInfo* info) {
  constexpr std::string_view prefix = "mak-ima://";
  constexpr int failed = -13;  // MPV_ERROR_LOADING_FAILED
  if (!std::string_view(uri).starts_with(prefix)) return failed;
  const char* utf8 = uri + prefix.size();
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                      utf8, -1, nullptr, 0);
  if (size < 4 || size > 32768) return failed;
  std::unique_ptr<wchar_t[]> path(new (std::nothrow) wchar_t[size]);
  if (!path || !MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1,
                                    path.get(), size)) return failed;
  auto file = std::unique_ptr<ImaWave>(new (std::nothrow) ImaWave());
  if (!file || !file->Open(path.get())) return failed;
  *info = {
      file.release(),
      [](void* p, char* dst, uint64_t count) { return static_cast<ImaWave*>(p)->Read(dst, count); },
      [](void* p, int64_t offset) { return static_cast<ImaWave*>(p)->Seek(offset); },
      [](void* p) { return static_cast<ImaWave*>(p)->Size(); },
      [](void* p) { delete static_cast<ImaWave*>(p); },
      nullptr,
  };
  return 0;
}
