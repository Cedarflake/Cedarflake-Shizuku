#ifndef RUNNER_AUDIO_OUTPUT_CHANNEL_H_
#define RUNNER_AUDIO_OUTPUT_CHANNEL_H_

#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <windows.h>

#include <memory>
#include <mutex>
#include <optional>
#include <thread>

class AudioOutputChannel {
 public:
  static constexpr UINT kOutputChanged = WM_APP + 2;

  AudioOutputChannel(HWND window, flutter::BinaryMessenger* messenger);
  ~AudioOutputChannel();
  void SendPending();

 private:
  void Observe();
  void Publish(flutter::EncodableValue output);
  void Stop();

  const HWND window_;
  flutter::EventChannel<> channel_;
  std::unique_ptr<flutter::EventSink<>> sink_;
  HANDLE stop_ = nullptr;
  std::thread worker_;
  std::mutex mutex_;
  std::optional<flutter::EncodableValue> pending_;
};

#endif  // RUNNER_AUDIO_OUTPUT_CHANNEL_H_
