#include "audio_output_channel.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>

#include <initguid.h>
#include <mmdeviceapi.h>
#include <cfgmgr32.h>
#include <devpkey.h>
#include <functiondiscoverykeys_devpkey.h>

#include <string>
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
    if (key == PKEY_Device_FriendlyName || key == PKEY_AudioEndpoint_FormFactor ||
        key == PKEY_Device_InstanceId) {
      SetEvent(changed.Get());
    }
    return S_OK;
  }
};

std::wstring DeviceProperty(DEVINST node, const DEVPROPKEY& key) {
  wchar_t value[128]{};
  ULONG size = sizeof(value);
  DEVPROPTYPE type = 0;
  if (CM_Get_DevNode_PropertyW(node, &key, &type,
                              reinterpret_cast<PBYTE>(value), &size, 0) !=
          CR_SUCCESS ||
      type != DEVPROP_TYPE_STRING) {
    return {};
  }
  return std::wstring(value, wcsnlen(value, _countof(value)));
}

bool IsBluetoothHeadset(IPropertyStore* properties,
                        const std::wstring& endpoint) {
  PROPVARIANT value{};
  const bool headphones =
      SUCCEEDED(properties->GetValue(PKEY_AudioEndpoint_FormFactor, &value)) &&
      value.vt == VT_UI4 &&
      (value.ulVal == Headphones || value.ulVal == Headset);
  PropVariantClear(&value);
  if (!headphones) return false;

  // The render endpoint is a software node. Its parent identifies the
  // transport even when the user has renamed the headphones.
  std::wstring instance;
  if (SUCCEEDED(properties->GetValue(PKEY_Device_InstanceId, &value)) &&
      value.vt == VT_LPWSTR && value.pwszVal) {
    instance = value.pwszVal;
  }
  PropVariantClear(&value);
  // Some property stores omit the instance ID. Use the complete, opaque
  // endpoint ID under the Windows software audio enumerator in that case.
  if (instance.empty()) instance = L"SWD\\MMDEVAPI\\" + endpoint;
  DEVINST node = 0, parent = 0;
  if (CM_Locate_DevNodeW(&node, instance.data(), CM_LOCATE_DEVNODE_NORMAL) !=
          CR_SUCCESS ||
      CM_Get_Parent(&parent, node, 0) != CR_SUCCESS) {
    return false;
  }

  const auto bus = DeviceProperty(parent, DEVPKEY_Device_EnumeratorName);
  return _wcsicmp(bus.c_str(), L"BTHENUM") == 0 ||
         _wcsicmp(bus.c_str(), L"BTHHFENUM") == 0 ||
         _wcsicmp(bus.c_str(), L"BTHLEAUDIO") == 0 ||
         _wcsicmp(bus.c_str(), L"BTHLE") == 0 ||
         _wcsicmp(bus.c_str(), L"BTHLEDEVICE") == 0 ||
         _wcsicmp(DeviceProperty(parent, DEVPKEY_Device_Service).c_str(),
                  L"BthLEAudio") == 0;
}

std::wstring EndpointId(IMMDevice* device) {
  LPWSTR endpoint = nullptr;
  if (FAILED(device->GetId(&endpoint))) return {};
  const std::wstring endpoint_id(endpoint);
  CoTaskMemFree(endpoint);
  return endpoint_id;
}

void AppendOutput(IMMDevice* device, flutter::EncodableList* outputs) {
  const auto endpoint_id = EndpointId(device);
  const auto id = Utf8FromUtf16(endpoint_id.c_str());

  ComPtr<IPropertyStore> properties;
  if (id.empty() || FAILED(device->OpenPropertyStore(STGM_READ, &properties))) {
    return;
  }
  PROPVARIANT value{};
  std::string name;
  if (SUCCEEDED(properties->GetValue(PKEY_Device_FriendlyName, &value)) &&
      value.vt == VT_LPWSTR) {
    name = Utf8FromUtf16(value.pwszVal);
  }
  PropVariantClear(&value);
  if (name.empty()) return;
  outputs->emplace_back(flutter::EncodableMap{
      {EncodableValue("id"), EncodableValue(id)},
      {EncodableValue("name"), EncodableValue(name)},
      {EncodableValue("isBluetoothHeadset"),
       EncodableValue(IsBluetoothHeadset(properties.Get(), endpoint_id))}});
}

EncodableValue ReadOutputs(IMMDeviceEnumerator* enumerator) {
  // Match mpv's automatic WASAPI selection, including Windows app preferences.
  ComPtr<IMMDevice> preferred;
  std::string default_id;
  if (SUCCEEDED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia,
                                                    &preferred))) {
    default_id = Utf8FromUtf16(EndpointId(preferred.Get()).c_str());
  }

  flutter::EncodableList outputs;
  ComPtr<IMMDeviceCollection> devices;
  UINT count = 0;
  if (SUCCEEDED(enumerator->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE,
                                              &devices)) &&
      SUCCEEDED(devices->GetCount(&count))) {
    for (UINT index = 0; index < count; ++index) {
      ComPtr<IMMDevice> device;
      if (SUCCEEDED(devices->Item(index, &device))) {
        AppendOutput(device.Get(), &outputs);
      }
    }
  } else if (preferred) {
    AppendOutput(preferred.Get(), &outputs);
  }
  return EncodableValue(flutter::EncodableMap{
      {EncodableValue("defaultId"), EncodableValue(default_id)},
      {EncodableValue("devices"), EncodableValue(std::move(outputs))}});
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
        Publish(ReadOutputs(enumerator.Get()));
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
