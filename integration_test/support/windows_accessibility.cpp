#include <windows.h>
#include <oleacc.h>
#include <wrl/client.h>

#include <algorithm>
#include <string>
#include <vector>

namespace {
using Microsoft::WRL::ComPtr;

constexpr int kMaxNodes = 2048;
constexpr int kMaxDepth = 88;

bool IsTestWindow(HWND window) {
  DWORD owner = 0;
  return window && GetWindowThreadProcessId(window, &owner) &&
         owner == GetCurrentProcessId();
}

struct Snapshot {
  int count = 0;
  std::wstring names;

  void ReadName(IAccessible* node, VARIANT child) {
    BSTR name = nullptr;
    if (SUCCEEDED(node->get_accName(child, &name)) && name &&
        names.size() < 65535) {
      names.append(name, std::min(512u, SysStringLen(name)));
      names.push_back(L'\n');
    }
    SysFreeString(name);
  }

  int Visit(IAccessible* node, int depth) {
    if (depth > kMaxDepth || ++count > kMaxNodes) return -4;
    VARIANT self{};
    self.vt = VT_I4;
    self.lVal = CHILDID_SELF;
    ReadName(node, self);

    LONG size = 0;
    if (FAILED(node->get_accChildCount(&size)) || size < 0 ||
        size > kMaxNodes - count) {
      return -5;
    }
    if (!size) return 0;

    // Exercise the MSAA child walk used by Windows, including ignored nodes
    // flattened by Flutter. A root-only query misses a stale descendant.
    std::vector<VARIANT> children(size);
    LONG returned = 0;
    HRESULT status = AccessibleChildren(node, 0, size, children.data(), &returned);
    int error = FAILED(status) || returned != size ? -6 : 0;
    for (auto& child : children) {
      if (!error) {
        if (child.vt == VT_I4 && ++count <= kMaxNodes) {
          ReadName(node, child);
        } else if (child.vt == VT_DISPATCH && child.pdispVal) {
          ComPtr<IAccessible> nested;
          if (SUCCEEDED(child.pdispVal->QueryInterface(IID_PPV_ARGS(&nested))) &&
              nested) {
            error = Visit(nested.Get(), depth + 1);
          } else {
            error = -7;
          }
        } else {
          error = -8;
        }
      }
      VariantClear(&child);
    }
    return error;
  }
};

}  // namespace

// Only linked into the Debug integration runner. The first query asks Flutter
// to enable semantics. Later calls take a fresh, bounded snapshot on that view.
extern "C" __declspec(dllexport) int ShizukuReadTestAccessibility(
    HWND host, wchar_t* buffer, int capacity, int walk) {
  if (!IsTestWindow(host) || !buffer || capacity < 1) return -1;
  HWND view = FindWindowExW(host, nullptr, L"FLUTTERVIEW", nullptr);
  if (!IsTestWindow(view)) return -1;

  HRESULT init = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  if (FAILED(init) && init != RPC_E_CHANGED_MODE) return -2;
  Snapshot snapshot;
  int error = 0;
  {
    ComPtr<IAccessible> root;
    const HRESULT status = AccessibleObjectFromWindow(
        view, static_cast<DWORD>(OBJID_CLIENT), IID_PPV_ARGS(&root));
    if (FAILED(status) || !root) {
      error = -3;
    } else if (walk) {
      error = snapshot.Visit(root.Get(), 0);
    }
  }
  if (SUCCEEDED(init)) CoUninitialize();
  if (error) return error;
  if (snapshot.names.size() >= static_cast<size_t>(capacity)) return -9;
  std::copy_n(snapshot.names.c_str(), snapshot.names.size() + 1, buffer);
  return snapshot.count;
}
