#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <deque>
#include <memory>
#include <string>
#include <vector>

class SingleInstance final {
 public:
  enum class StartResult { primary, forwarded, failed };

  SingleInstance() = default;
  ~SingleInstance();
  SingleInstance(const SingleInstance&) = delete;
  SingleInstance& operator=(const SingleInstance&) = delete;

  StartResult Start(const std::vector<std::string>& arguments);
  void Attach(flutter::BinaryMessenger* messenger);
  void Detach();
  const std::wstring& error() const { return error_; }

 private:
  struct Request {
    std::vector<std::string> arguments;
    std::string working_directory;
    size_t bytes = 0;
  };

  static LRESULT CALLBACK WindowProc(HWND window, UINT message,
                                    WPARAM wparam, LPARAM lparam);
  static bool Decode(const COPYDATASTRUCT& data, Request& request);
  bool CreateEndpoint(const std::wstring& name);
  LRESULT Accept(const COPYDATASTRUCT& data);
  flutter::EncodableValue TakePending();
  void NotifyPending();

  HANDLE mutex_ = nullptr;
  HWND endpoint_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::deque<Request> pending_;
  size_t pending_bytes_ = 0;
  bool ready_ = false;
  bool notified_ = false;
  bool closing_ = false;
  std::wstring error_;
};

#endif  // RUNNER_SINGLE_INSTANCE_H_
