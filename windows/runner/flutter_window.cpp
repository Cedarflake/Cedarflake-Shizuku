#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>

#include <algorithm>
#include <cstdint>
#include <optional>

#include <flutter/standard_method_codec.h>

#include "audio_output_channel.h"
#include "taskbar_toolbar.h"
#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr char kSystemThemeChannelName[] = "cedarflake_shizuku/system_theme";
constexpr char kGetAccentColorMethod[] = "getAccentColor";
constexpr char kAccentColorChangedMethod[] = "accentColorChanged";

std::optional<std::int64_t> ReadSystemAccentColor() {
  DWORD color = 0;
  BOOL opaque = FALSE;
  if (FAILED(DwmGetColorizationColor(&color, &opaque))) {
    return std::nullopt;
  }
  return static_cast<std::int64_t>(color);
}

// DWMWA_BORDER_MARGINS and FRAME_MARGIN were added in the 26100 SDK.
// Keep the documented ABI available when building with an older SDK.
constexpr DWORD kDwmBorderMargins = 40;
struct FrameMargins {
  short left;
  short right;
  short top;
  short bottom;
};

bool UpdateFrameBorder(HWND hwnd) {
  FrameMargins margins{};
  if (!IsZoomed(hwnd) && !IsIconic(hwnd) &&
      (GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_THICKFRAME)) {
    const UINT dpi = GetDpiForWindow(hwnd);
    const int padding = GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
    const auto horizontal = static_cast<short>(std::max(
        1, GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) + padding));
    const auto vertical = static_cast<short>(std::max(
        1, GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) + padding));
    // DWM draws the thin outline outside this client inset.
    margins = {horizontal, horizontal, vertical, vertical};
  }
  return SUCCEEDED(DwmSetWindowAttribute(hwnd, kDwmBorderMargins, &margins,
                                       sizeof(margins)));
}

LRESULT CALLBACK PreserveTopResizeFrame(HWND hwnd, UINT message, WPARAM wparam,
                                       LPARAM lparam, UINT_PTR subclass_id,
                                       DWORD_PTR) {
  if (message == WM_NCCALCSIZE) {
    auto* client = wparam
                       ? &reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam)->rgrc[0]
                       : reinterpret_cast<RECT*>(lparam);
    const RECT proposed = *client;
    const LRESULT result = DefSubclassProc(hwnd, message, wparam, lparam);
    if (!IsZoomed(hwnd) && !IsIconic(hwnd) &&
        (GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_THICKFRAME) &&
        client->top == proposed.top && client->left > proposed.left) {
      // The hidden-title-bar plugin also removes the top sizing frame. Keep
      // that native non-client strip so its hit area matches the other edges.
      const UINT dpi = GetDpiForWindow(hwnd);
      client->top += GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                     GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      return 0;
    }
    return result;
  }
  if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, PreserveTopResizeFrame, subclass_id);
  }
  const LRESULT result = DefSubclassProc(hwnd, message, wparam, lparam);
  if (message == WM_SIZE || message == WM_DPICHANGED) {
    UpdateFrameBorder(hwnd);
  }
  return result;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             SingleInstance& activation)
    : project_(project), activation_(activation) {}

FlutterWindow::~FlutterWindow() {
  Destroy();
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  activation_.Attach(flutter_controller_->engine()->messenger());
  InitializeSystemThemeChannel();
  audio_output_ = std::make_unique<AudioOutputChannel>(
      GetHandle(), flutter_controller_->engine()->messenger());
  taskbar_ = std::make_unique<TaskbarToolbar>(
      GetHandle(), flutter_controller_->engine()->messenger());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    const HWND hwnd = GetHandle();
    if (SetWindowSubclass(hwnd, PreserveTopResizeFrame, 1, 0)) {
      if (UpdateFrameBorder(hwnd)) {
        SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                         SWP_FRAMECHANGED);
      } else {
        RemoveWindowSubclass(hwnd, PreserveTopResizeFrame, 1);
      }
    }
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  taskbar_.reset();
  audio_output_.reset();
  if (system_theme_channel_) {
    system_theme_channel_->SetMethodCallHandler(nullptr);
    system_theme_channel_.reset();
  }
  if (flutter_controller_) {
    activation_.Detach();
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (taskbar_ && taskbar_->HandleMessage(message, wparam)) {
    return 0;
  }
  if (message == AudioOutputChannel::kOutputChanged && audio_output_) {
    audio_output_->SendPending();
    return 0;
  }
  if (message == WM_DWMCOLORIZATIONCOLORCHANGED) {
    NotifySystemAccentColor();
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::InitializeSystemThemeChannel() {
  system_theme_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), kSystemThemeChannelName,
          &flutter::StandardMethodCodec::GetInstance());
  system_theme_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != kGetAccentColorMethod) {
          result->NotImplemented();
          return;
        }
        const auto color = ReadSystemAccentColor();
        if (!color) {
          result->Error("system_accent_unavailable",
                        "Windows did not provide a system accent color");
          return;
        }
        result->Success(flutter::EncodableValue(*color));
      });
}

void FlutterWindow::NotifySystemAccentColor() {
  if (!system_theme_channel_) return;
  const auto color = ReadSystemAccentColor();
  if (!color) return;
  system_theme_channel_->InvokeMethod(
      kAccentColorChangedMethod,
      std::make_unique<flutter::EncodableValue>(*color));
}
