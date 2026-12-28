#include "taskbar_toolbar.h"

#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;

bool ReadButton(const EncodableValue& row, int size, THUMBBUTTON& target) {
  const auto* fields = std::get_if<EncodableList>(&row);
  if (!fields || fields->size() != 3) return false;
  const auto* png = std::get_if<std::vector<uint8_t>>(&fields->at(0));
  const auto* tip = std::get_if<std::string>(&fields->at(1));
  const auto* enabled = std::get_if<bool>(&fields->at(2));
  if (!png || png->empty() || png->size() > 64 * 1024 || !tip || !enabled ||
      !MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, tip->c_str(), -1,
                           target.szTip, ARRAYSIZE(target.szTip))) {
    return false;
  }
  // A PNG is a supported RT_ICON payload. The API takes a mutable pointer.
  auto data = *png;
  target.hIcon = CreateIconFromResourceEx(
      data.data(), static_cast<DWORD>(data.size()), TRUE, 0x00030000,
      size, size, LR_DEFAULTCOLOR);
  target.dwFlags = *enabled ? THBF_ENABLED : THBF_DISABLED;
  return target.hIcon != nullptr;
}

}  // namespace

TaskbarToolbar::Buttons::~Buttons() {
  for (const auto& item : items) {
    if (item.hIcon) DestroyIcon(item.hIcon);
  }
}

TaskbarToolbar::TaskbarToolbar(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      created_(RegisterWindowMessageW(L"TaskbarButtonCreated")),
      channel_(messenger, "cedarflake_shizuku/taskbar",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
#ifdef _DEBUG
    if (call.method_name() == "debugSubmittedButtons") {
      result->Success(EncodableValue(submitted_));
      return;
    }
    if (call.method_name() == "debugClickButton") {
      const auto* index = std::get_if<int32_t>(call.arguments());
      if (!index || static_cast<UINT>(*index) >= kCount ||
          !PostMessageW(window_, WM_COMMAND,
                        MAKEWPARAM(kFirstId + *index, THBN_CLICKED), 0)) {
        result->Error("toolbar", "Unable to post a taskbar click");
        return;
      }
      result->Success();
      return;
    }
#endif
    if (call.method_name() != "setButtons") {
      result->NotImplemented();
      return;
    }
    const auto* batch = std::get_if<EncodableList>(call.arguments());
    if (!batch || batch->size() != 2) {
      result->Error("toolbar", "Invalid taskbar controls");
      return;
    }
    const auto* revision = std::get_if<int32_t>(&batch->at(0));
    const auto* rows = std::get_if<EncodableList>(&batch->at(1));
    if (!revision || !rows || !SetButtons(*revision, *rows)) {
      result->Error("toolbar", "Unable to update taskbar controls");
      return;
    }
    result->Success();
  });
}

TaskbarToolbar::~TaskbarToolbar() {
  channel_.SetMethodCallHandler(nullptr);
}

bool TaskbarToolbar::SetButtons(int32_t revision, const EncodableList& rows) {
  if (!rows.empty() && rows.size() != kCount) return false;
  Buttons batch;
  const int size = GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForWindow(window_));
  for (UINT i = 0; i < kCount; ++i) {
    auto& button = batch.items[i];
    button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
    button.iId = kFirstId + i;
    button.dwFlags = THBF_HIDDEN;
    if (!rows.empty() && !ReadButton(rows[i], size, button)) return false;
  }
  buttons_.items.swap(batch.items);
  revision_ = revision;
  published_ = false;
  visible_ = !rows.empty();
  return Publish();
}

bool TaskbarToolbar::Publish() {
  if (!taskbar_ || (!installed_ && !visible_)) return true;
  // Explorer accepts one Add for the entire toolbar. Later state changes
  // (including hiding all slots) must use Update with the same command IDs.
  auto* items = buttons_.items.data();
  const HRESULT hr = installed_
      ? taskbar_->ThumbBarUpdateButtons(window_, kCount, items)
      : taskbar_->ThumbBarAddButtons(window_, kCount, items);
  if (FAILED(hr)) return false;
  installed_ = true;
  published_ = true;
#ifdef _DEBUG
  submitted_.clear();
  for (const auto& item : buttons_.items) {
    if (item.dwFlags & THBF_HIDDEN) continue;
    char tip[sizeof(item.szTip) * 2]{};
    WideCharToMultiByte(CP_UTF8, 0, item.szTip, -1, tip, ARRAYSIZE(tip),
                        nullptr, nullptr);
    submitted_.emplace_back(EncodableList{
        EncodableValue(static_cast<int>(item.iId - kFirstId)),
        EncodableValue(std::string(tip)),
        EncodableValue((item.dwFlags & THBF_DISABLED) == 0)});
  }
#endif
  return true;
}

bool TaskbarToolbar::HandleMessage(UINT message, WPARAM wparam) {
  if (created_ && message == created_) {
    // Also fires when Explorer restarts or a hidden window returns from tray.
    installed_ = false;
    published_ = false;
#ifdef _DEBUG
    submitted_.clear();
#endif
    taskbar_.Reset();
    if (SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr,
                                   CLSCTX_INPROC_SERVER,
                                   IID_PPV_ARGS(taskbar_.GetAddressOf()))) &&
        SUCCEEDED(taskbar_->HrInit())) {
      Publish();
    } else {
      taskbar_.Reset();
    }
    return false;
  }
  if (message != WM_COMMAND || HIWORD(wparam) != THBN_CLICKED) return false;
  const UINT index = LOWORD(wparam) - kFirstId;
  if (index >= kCount) return false;
  if (published_ && visible_ &&
      !(buttons_.items[index].dwFlags & THBF_DISABLED)) {
    channel_.InvokeMethod("click", std::make_unique<EncodableValue>(
        EncodableList{EncodableValue(revision_),
                      EncodableValue(static_cast<int>(index))}));
  }
  return true;
}
