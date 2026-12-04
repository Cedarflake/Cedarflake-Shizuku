#include "flutter_window.h"

#include <dwmapi.h>
#include <windowsx.h>

#include <algorithm>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {

bool IsTopCaptionPoint(HWND hwnd, LPARAM point) {
  if (IsZoomed(hwnd) || IsIconic(hwnd) ||
      !(GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_THICKFRAME)) {
    return false;
  }

  RECT window{};
  RECT visible{};
  POINT client_origin{};
  if (!GetWindowRect(hwnd, &window) ||
      !ClientToScreen(hwnd, &client_origin) ||
      client_origin.y != window.top ||
      FAILED(DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS,
                                   &visible, sizeof(visible)))) {
    return false;
  }
  const int frame = client_origin.x - window.left;
  if (frame <= 0) return false;

  UINT border = 0;
  if (FAILED(DwmGetWindowAttribute(hwnd, DWMWA_VISIBLE_FRAME_BORDER_THICKNESS,
                                   &border, sizeof(border)))) {
    border = GetSystemMetricsForDpi(SM_CYBORDER, GetDpiForWindow(hwnd));
  }
  const int border_height = std::clamp(static_cast<int>(border), 1, frame);
  const int x = GET_X_LPARAM(point);
  const int y = GET_Y_LPARAM(point);
  // Hidden-frame resizing otherwise consumes a full sizing band inside the
  // caption. Keep the visible edge and corners; return its blank interior to
  // native caption dragging, before the window plugin applies that sizing band.
  return x >= window.left + frame && x < window.right - frame &&
         y >= visible.top + border_height && y < window.top + frame;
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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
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
  if (message == WM_NCHITTEST && IsTopCaptionPoint(hwnd, lparam)) {
    return HTCAPTION;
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
