#include "single_instance.h"

#include <flutter/standard_method_codec.h>
#include <sddl.h>

#include <algorithm>
#include <cstdint>
#include <cstring>
#include <utility>

#include "utils.h"

namespace {

constexpr wchar_t kEndpointClass[] = L"Cedarflake.Shizuku.Activation.v1";
constexpr char kChannel[] = "cedarflake.shizuku/activation";
constexpr ULONG_PTR kPayloadKind = 0x53485A31;
constexpr UINT kNotifyPending = WM_APP + 1;
constexpr size_t kMaxPayload = 256 * 1024;
constexpr size_t kMaxPendingBytes = 1024 * 1024;
constexpr size_t kMaxPendingRequests = 32;
constexpr uint32_t kMaxArguments = 64;
constexpr LRESULT kAccepted = 1;
constexpr LRESULT kClosing = 2;
constexpr LRESULT kRejected = 3;
constexpr ULONGLONG kForwardTimeoutMs = 5000;

bool UserSid(std::wstring& sid) {
  HANDLE token = nullptr;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return false;
  DWORD length = 0;
  GetTokenInformation(token, TokenUser, nullptr, 0, &length);
  if (length == 0 || length > 65536) {
    CloseHandle(token);
    return false;
  }
  std::vector<uint8_t> buffer(length);
  const BOOL success =
      GetTokenInformation(token, TokenUser, buffer.data(), length, &length);
  CloseHandle(token);
  if (!success) return false;
  LPWSTR value = nullptr;
  if (!ConvertSidToStringSidW(
          reinterpret_cast<TOKEN_USER*>(buffer.data())->User.Sid, &value)) {
    return false;
  }
  sid = value;
  LocalFree(value);
  return true;
}

bool ProfileIdentity(std::wstring& profile) {
  const DWORD length = GetEnvironmentVariableW(
      L"SHIZUKU_DATA_DIRECTORY", nullptr, 0);
  if (length == 0) {
    profile = L"default";
    return true;
  }
  if (length > 32768) return false;
  std::vector<wchar_t> environment(length);
  if (GetEnvironmentVariableW(L"SHIZUKU_DATA_DIRECTORY", environment.data(),
                              length) != length - 1) {
    return false;
  }
  const DWORD full_length =
      GetFullPathNameW(environment.data(), 0, nullptr, nullptr);
  if (full_length == 0 || full_length > 32768) return false;
  std::vector<wchar_t> full_path(full_length);
  const DWORD written = GetFullPathNameW(
      environment.data(), full_length, full_path.data(), nullptr);
  if (written == 0 || written >= full_length) return false;
  profile.assign(full_path.data(), written);
  std::replace(profile.begin(), profile.end(), L'/', L'\\');
  while (profile.size() > 3 && profile.back() == L'\\') profile.pop_back();
  CharLowerBuffW(profile.data(), static_cast<DWORD>(profile.size()));
  return true;
}

bool InstanceName(std::wstring& name) {
  std::wstring sid;
  std::wstring profile;
  DWORD session = 0;
  if (!UserSid(sid) || !ProfileIdentity(profile) ||
      !ProcessIdToSessionId(GetCurrentProcessId(), &session)) {
    return false;
  }
  uint64_t hash = 14695981039346656037ULL;
  for (const wchar_t character : profile) {
    hash ^= static_cast<uint16_t>(character);
    hash *= 1099511628211ULL;
  }
  name = L"Cedarflake.Shizuku." + sid + L"." + std::to_wstring(session) +
         L"." + std::to_wstring(hash);
  return true;
}

void AppendInteger(std::vector<uint8_t>& data, uint32_t value) {
  const auto* bytes = reinterpret_cast<const uint8_t*>(&value);
  data.insert(data.end(), bytes, bytes + sizeof(value));
}

bool AppendString(std::vector<uint8_t>& data, const std::string& value) {
  if (value.size() > kMaxPayload ||
      data.size() + sizeof(uint32_t) + value.size() > kMaxPayload ||
      value.find('\0') != std::string::npos) {
    return false;
  }
  AppendInteger(data, static_cast<uint32_t>(value.size()));
  data.insert(data.end(), value.begin(), value.end());
  return true;
}

bool Encode(const std::vector<std::string>& arguments,
            std::vector<uint8_t>& data) {
  if (arguments.size() > kMaxArguments) return false;
  const DWORD length = GetCurrentDirectoryW(0, nullptr);
  if (length == 0 || length > 32768) return false;
  std::vector<wchar_t> directory(length);
  if (GetCurrentDirectoryW(length, directory.data()) != length - 1) return false;
  const std::string working_directory = Utf8FromUtf16(directory.data());
  if (working_directory.empty()) return false;
  AppendInteger(data, 1);
  AppendInteger(data, static_cast<uint32_t>(arguments.size()));
  if (!AppendString(data, working_directory)) return false;
  for (const auto& argument : arguments) {
    if (!AppendString(data, argument)) return false;
  }
  return true;
}

bool ReadInteger(const uint8_t*& cursor, const uint8_t* end, uint32_t& value) {
  if (static_cast<size_t>(end - cursor) < sizeof(value)) return false;
  std::memcpy(&value, cursor, sizeof(value));
  cursor += sizeof(value);
  return true;
}

bool ReadString(const uint8_t*& cursor, const uint8_t* end, std::string& value) {
  uint32_t length = 0;
  if (!ReadInteger(cursor, end, length) ||
      length > static_cast<size_t>(end - cursor)) return false;
  if (length != 0 &&
      MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                          reinterpret_cast<const char*>(cursor),
                          static_cast<int>(length), nullptr, 0) == 0) {
    return false;
  }
  value.assign(reinterpret_cast<const char*>(cursor), length);
  cursor += length;
  return value.find('\0') == std::string::npos;
}

}  // namespace

SingleInstance::~SingleInstance() {
  Detach();
  if (endpoint_) DestroyWindow(endpoint_);
  if (mutex_) CloseHandle(mutex_);
}

SingleInstance::StartResult SingleInstance::Start(
    const std::vector<std::string>& arguments) {
  std::wstring name;
  std::vector<uint8_t> payload;
  if (!InstanceName(name) || !Encode(arguments, payload)) {
    error_ = L"The activation identity or arguments could not be read.";
    return StartResult::failed;
  }
  const std::wstring mutex_name = L"Local\\" + name;
  const ULONGLONG deadline = GetTickCount64() + kForwardTimeoutMs;
  while (GetTickCount64() < deadline) {
    HANDLE candidate = CreateMutexW(nullptr, FALSE, mutex_name.c_str());
    if (!candidate) {
      error_ = L"The instance lock could not be created. Windows error " +
               std::to_wstring(GetLastError()) + L".";
      return StartResult::failed;
    }
    if (GetLastError() != ERROR_ALREADY_EXISTS) {
      mutex_ = candidate;
      COPYDATASTRUCT data{kPayloadKind, static_cast<DWORD>(payload.size()),
                          payload.data()};
      if (Accept(data) != kAccepted) {
        error_ = L"The initial activation could not be accepted.";
        return StartResult::failed;
      }
      if (!CreateEndpoint(name)) {
        error_ = L"The activation endpoint could not be created.";
        return StartResult::failed;
      }
      return StartResult::primary;
    }
    CloseHandle(candidate);
    HWND primary = FindWindowExW(HWND_MESSAGE, nullptr, kEndpointClass,
                                 name.c_str());
    if (primary) {
      DWORD process = 0;
      GetWindowThreadProcessId(primary, &process);
      if (process != 0) AllowSetForegroundWindow(process);
      COPYDATASTRUCT data{kPayloadKind, static_cast<DWORD>(payload.size()),
                          payload.data()};
      DWORD_PTR reply = 0;
      const ULONGLONG now = GetTickCount64();
      if (now >= deadline) break;
      const LRESULT sent = SendMessageTimeoutW(
          primary, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data),
          SMTO_ABORTIFHUNG | SMTO_BLOCK | SMTO_ERRORONEXIT,
          static_cast<UINT>(deadline - now), &reply);
      if (sent && reply == kAccepted) return StartResult::forwarded;
      if (sent && reply == kRejected) {
        error_ = L"The existing window could not accept another open request.";
        return StartResult::failed;
      }
      // A close in progress can finish inside the deadline. A timed-out send is
      // not retried against the same live endpoint because it may still arrive.
      if (!sent && IsWindow(primary)) {
        error_ = L"The existing window did not acknowledge the open request.";
        return StartResult::failed;
      }
    }
    Sleep(25);
  }
  error_ = L"The existing window is starting or closing. Please try again.";
  return StartResult::failed;
}

bool SingleInstance::CreateEndpoint(const std::wstring& name) {
  WNDCLASSW window_class{};
  window_class.lpfnWndProc = WindowProc;
  window_class.hInstance = GetModuleHandleW(nullptr);
  window_class.lpszClassName = kEndpointClass;
  if (!RegisterClassW(&window_class) &&
      GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
  endpoint_ = CreateWindowExW(0, kEndpointClass, name.c_str(), 0, 0, 0, 0, 0,
                              HWND_MESSAGE, nullptr, window_class.hInstance,
                              this);
  return endpoint_ != nullptr;
}

LRESULT CALLBACK SingleInstance::WindowProc(HWND window, UINT message,
                                           WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    const auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtrW(window, GWLP_USERDATA,
                      reinterpret_cast<LONG_PTR>(create->lpCreateParams));
  }
  auto* instance = reinterpret_cast<SingleInstance*>(
      GetWindowLongPtrW(window, GWLP_USERDATA));
  if (instance) {
    if (message == WM_COPYDATA && lparam != 0) {
      return instance->Accept(*reinterpret_cast<const COPYDATASTRUCT*>(lparam));
    }
    if (message == kNotifyPending) {
      instance->NotifyPending();
      return 0;
    }
    if (message == WM_NCDESTROY) {
      SetWindowLongPtrW(window, GWLP_USERDATA, 0);
      instance->endpoint_ = nullptr;
    }
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

bool SingleInstance::Decode(const COPYDATASTRUCT& data, Request& request) {
  if (data.dwData != kPayloadKind || data.lpData == nullptr ||
      data.cbData < 12 || data.cbData > kMaxPayload) return false;
  const auto* cursor = static_cast<const uint8_t*>(data.lpData);
  const auto* end = cursor + data.cbData;
  uint32_t version = 0;
  uint32_t count = 0;
  if (!ReadInteger(cursor, end, version) || version != 1 ||
      !ReadInteger(cursor, end, count) || count > kMaxArguments ||
      !ReadString(cursor, end, request.working_directory) ||
      request.working_directory.empty()) return false;
  request.arguments.reserve(count);
  for (uint32_t index = 0; index < count; ++index) {
    std::string argument;
    if (!ReadString(cursor, end, argument)) return false;
    request.arguments.push_back(std::move(argument));
  }
  request.bytes = data.cbData;
  return cursor == end;
}

LRESULT SingleInstance::Accept(const COPYDATASTRUCT& data) {
  if (closing_) return kClosing;
  if (pending_.size() >= kMaxPendingRequests ||
      data.cbData > kMaxPendingBytes - pending_bytes_) return kRejected;
  Request request;
  if (!Decode(data, request)) return kRejected;
  pending_bytes_ += request.bytes;
  pending_.push_back(std::move(request));
  if (ready_) PostMessageW(endpoint_, kNotifyPending, 0, 0);
  return kAccepted;
}

flutter::EncodableValue SingleInstance::TakePending() {
  flutter::EncodableList requests;
  requests.reserve(pending_.size());
  for (const auto& request : pending_) {
    flutter::EncodableList arguments;
    arguments.reserve(request.arguments.size());
    for (const auto& argument : request.arguments) {
      arguments.emplace_back(argument);
    }
    requests.emplace_back(flutter::EncodableMap{
        {flutter::EncodableValue("arguments"),
         flutter::EncodableValue(std::move(arguments))},
        {flutter::EncodableValue("workingDirectory"),
         flutter::EncodableValue(request.working_directory)}});
  }
  pending_.clear();
  pending_bytes_ = 0;
  notified_ = false;
  return flutter::EncodableValue(std::move(requests));
}

void SingleInstance::Attach(flutter::BinaryMessenger* messenger) {
  channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, kChannel, &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "closing") {
          closing_ = true;
          pending_.clear();
          pending_bytes_ = 0;
          result->Success();
        } else if (call.method_name() == "ready" ||
                   call.method_name() == "takePending") {
          if (closing_) {
            result->Error("closing", "The application is closing.");
            return;
          }
          if (call.method_name() == "ready") ready_ = true;
          result->Success(TakePending());
        } else {
          result->NotImplemented();
        }
      });
}

void SingleInstance::NotifyPending() {
  if (!channel_ || !ready_ || closing_ || notified_ || pending_.empty()) return;
  notified_ = true;
  channel_->InvokeMethod("pending", nullptr);
}

void SingleInstance::Detach() {
  closing_ = true;
  ready_ = false;
  pending_.clear();
  pending_bytes_ = 0;
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }
}
