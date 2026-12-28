#ifndef RUNNER_TASKBAR_TOOLBAR_H_
#define RUNNER_TASKBAR_TOOLBAR_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <array>
#include <cstdint>

// One toolbar per Explorer taskbar item. Only the window thread calls COM.
class TaskbarToolbar {
 public:
  TaskbarToolbar(HWND window, flutter::BinaryMessenger* messenger);
  ~TaskbarToolbar();

  bool HandleMessage(UINT message, WPARAM wparam);

 private:
  static constexpr UINT kCount = 4;
  static constexpr UINT kFirstId = 0x5300;
  struct Buttons {
    std::array<THUMBBUTTON, kCount> items{};
    ~Buttons();
  };

  bool SetButtons(int32_t revision, const flutter::EncodableList& rows);
  bool Publish();

  const HWND window_;
  const UINT created_;
  flutter::MethodChannel<> channel_;
  Microsoft::WRL::ComPtr<ITaskbarList3> taskbar_;
  Buttons buttons_;
  int32_t revision_ = 0;
  bool published_ = false;
  bool installed_ = false;
  bool visible_ = false;
#ifdef _DEBUG
  flutter::EncodableList submitted_;
#endif
};

#endif  // RUNNER_TASKBAR_TOOLBAR_H_
