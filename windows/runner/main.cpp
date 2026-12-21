#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "single_instance.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  const auto arguments = GetCommandLineArguments();
  // Velopack invokes its lifecycle hooks during portable replacement. They
  // must exit before single-instance activation can reopen the player.
  if (arguments.size() == 2 &&
      (arguments[0] == "--veloapp-obsolete" || arguments[0] == "--veloapp-updated" ||
       arguments[0] == "--veloapp-install" || arguments[0] == "--veloapp-uninstall")) {
    return EXIT_SUCCESS;
  }
  SingleInstance activation;
  const auto activation_result = activation.Start(arguments);
  if (activation_result == SingleInstance::StartResult::forwarded) {
    return EXIT_SUCCESS;
  }
  if (activation_result == SingleInstance::StartResult::failed) {
    const std::wstring message =
        L"\u65e0\u6cd5\u542f\u52a8\u6216\u8054\u7cfb\u73b0\u6709 Shizuku \u7a97\u53e3\u3002"
        L"\u8bf7\u7a0d\u540e\u91cd\u8bd5\u3002\n\n" + activation.error();
    MessageBoxW(nullptr, message.c_str(), L"Shizuku", MB_OK | MB_ICONERROR);
    return EXIT_FAILURE;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  // Keep animation and semantics work off the thread that dispatches input.
  project.set_ui_thread_policy(flutter::UIThreadPolicy::RunOnSeparateThread);

  FlutterWindow window(project, activation);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Shizuku", origin, size)) {
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  MSG msg;
  while (window.GetHandle() && ::GetMessageW(&msg, nullptr, 0, 0) > 0) {
    // GetMessage can dispatch a sent close before returning queued plugin work.
    if (!window.GetHandle()) break;
    ::TranslateMessage(&msg);
    ::DispatchMessageW(&msg);
  }

  window.Destroy();
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
