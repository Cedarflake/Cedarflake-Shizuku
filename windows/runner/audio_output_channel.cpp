#include "audio_output_channel.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>

#include <initguid.h>
#include <mmdeviceapi.h>
#include <functiondiscoverykeys_devpkey.h>

#include <utility>

#include "utils.h"

namespace {

using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;

// Core Audio callbacks must not block, perform discovery or call Flutter.
// An auto-reset event folds a burst of device notifications into one read.
class EndpointChanges final
    : public Microsoft::WRL::RuntimeClass<
          Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
          IMMNotificationClient> {
 public:
  Microsoft::WRL::Wrappers::Event changed{
      CreateEventW(nullptr, FALSE, FALSE, nullptr)};

  HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow flow, ERole role,
                                                    LPCWSTR) override {
    if (flow == eRender && role == eMultimedia) SetEvent(changed.Get());
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override {
    SetEvent(changed.Get());
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override {
    SetEvent(changed.Get());
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override {
    SetEvent(changed.Get());
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR,
                                                    const PROPERTYKEY key) override {
    if (key == PKEY_Device_FriendlyName) SetEvent(changed.Get());
    return S_OK;
  }
};

EncodableValue ReadOutput(IMMDeviceEnumerator* enumerator) {
  // Match mpv's automatic WASAPI selection, including Windows app preferences.
  ComPtr<IMMDevice> device;
  if (FAILED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia,
                                                 &device))) {
    return EncodableValue();
  }
  LPWSTR endpoint = nullptr;
  if (FAILED(device->GetId(&endpoint))) return EncodableValue();
  const auto id = Utf8FromUtf16(endpoint);
  CoTaskMemFree(endpoint);

  ComPtr<IPropertyStore> properties;
  if (id.empty() || FAILED(device->OpenPropertyStore(STGM_READ, &properties))) {
    return EncodableValue();
  }
  PROPVARIANT value{};
  std::string name;
  if (SUCCEEDED(properties->GetValue(PKEY_Device_FriendlyName, &value)) &&
      value.vt == VT_LPWSTR) {
    name = Utf8FromUtf16(value.pwszVal);
  }
  PropVariantClear(&value);
  if (name.empty()) return EncodableValue();
  return EncodableValue(flutter::EncodableMap{
      {EncodableValue("id"), EncodableValue(id)},
      {EncodableValue("name"), EncodableValue(name)}});
}

}  // namespace

AudioOutputChannel::AudioOutputChannel(HWND window,
                                       flutter::BinaryMessenger* messenger)
    : window_(window),
      channel_(messenger, "cedarflake_shizuku/wave_output",
               &flutter::StandardMethodCodec::GetInstance()) {
  using Error = std::unique_ptr<flutter::StreamHandlerError<EncodableValue>>;
  channel_.SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [this](const EncodableValue*,
                 std::unique_ptr<flutter::EventSink<>>&& sink) -> Error {
            sink_ = std::move(sink);
            stop_ = CreateEventW(nullptr, TRUE, FALSE, nullptr);
            if (stop_) {
              worker_ = std::thread(&AudioOutputChannel::Observe, this);
            } else {
              sink_->Success();
            }
            return nullptr;
          },
          [this](const EncodableValue*) -> Error {
            Stop();
            return nullptr;
          }));
}

AudioOutputChannel::~AudioOutputChannel() {
  channel_.SetStreamHandler(nullptr);
  Stop();
}

void AudioOutputChannel::Observe() {
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) {
    Publish(EncodableValue());
    return;
  }
  {
    ComPtr<IMMDeviceEnumerator> enumerator;
    auto changes = Microsoft::WRL::Make<EndpointChanges>();
    if (changes && changes->changed.Get() &&
        SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                   CLSCTX_INPROC_SERVER,
                                   IID_PPV_ARGS(&enumerator))) &&
        SUCCEEDED(enumerator->RegisterEndpointNotificationCallback(
            changes.Get()))) {
      const HANDLE events[] = {stop_, changes->changed.Get()};
      do {
        Publish(ReadOutput(enumerator.Get()));
      } while (WaitForMultipleObjects(2, events, FALSE, INFINITE) ==
               WAIT_OBJECT_0 + 1);
      enumerator->UnregisterEndpointNotificationCallback(changes.Get());
    } else {
      Publish(EncodableValue());
    }
  }
  CoUninitialize();
}

void AudioOutputChannel::Publish(EncodableValue output) {
  std::lock_guard<std::mutex> lock(mutex_);
  const bool queued = pending_.has_value();
  pending_ = std::move(output);
  if (!queued && !PostMessageW(window_, kOutputChanged, 0, 0)) {
    pending_.reset();
  }
}

void AudioOutputChannel::SendPending() {
  std::optional<EncodableValue> output;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    output.swap(pending_);
  }
  if (output && sink_) sink_->Success(*output);
}

void AudioOutputChannel::Stop() {
  if (stop_) {
    SetEvent(stop_);
    worker_.join();
    CloseHandle(stop_);
    stop_ = nullptr;
  }
  pending_.reset();
  sink_.reset();
}
