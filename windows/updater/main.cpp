// The desktop process retires its playback and database owners before committing
// the handoff. Windows Installer and Velopack own the replacement transactions.
#include <windows.h>
#include <appmodel.h>
#include <bcrypt.h>
#include <msiquery.h>
#include <shellapi.h>
#include <shlobj.h>

#include <array>
#include <filesystem>
#include <fstream>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
namespace fs = std::filesystem;
using Handle = std::unique_ptr<void, decltype(&CloseHandle)>;
constexpr wchar_t kApplication[] = L"cedarflake_shizuku.exe";
constexpr wchar_t kUpgradeCode[] = L"{22A53233-99C6-4A97-B3E2-CDCC6D7197D5}";
constexpr wchar_t kEngine[] =
    L"5afda331ca7c9940a17178bc9878a6acec95cd5a0a74b3e3c133fabd67b7cb1c";

void Check(bool ok) {
  if (!ok) throw std::runtime_error("Invalid update handoff");
}

fs::path LocalCache() {
  PWSTR local = nullptr;
  Check(SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local)));
  const fs::path root(local);
  CoTaskMemFree(local);
  return root / L"Cedarflake" / L"Shizuku" / L"Updates";
}

fs::path ImagePath(HANDLE process) {
  std::wstring name(32768, L'\0');
  DWORD n = static_cast<DWORD>(name.size());
  Check(QueryFullProcessImageNameW(process, 0, name.data(), &n) != 0);
  name.resize(n);
  return fs::path(name);
}

bool Installed(const fs::path& dir) {
  wchar_t value[32768]{};
  DWORD size = sizeof(value);
  return RegGetValueW(HKEY_LOCAL_MACHINE,
      L"SOFTWARE\\Cedarflake\\Shizuku\\Installer", L"InstallFolder",
      RRF_RT_REG_SZ | RRF_SUBKEY_WOW6464KEY, nullptr, value, &size) == ERROR_SUCCESS &&
      fs::equivalent(dir, value);
}

bool Portable(const fs::path& dir) {
  const auto root = dir.parent_path();
  return dir.filename() == L"current" && fs::is_regular_file(dir / L"sq.version") &&
      fs::is_regular_file(root / L".portable") &&
      fs::is_regular_file(root / L"Update.exe") &&
      fs::is_regular_file(root / L"Cedarflake Shizuku.exe");
}

void RejectLinks(fs::path path) {
  Check(path.is_absolute() && path.root_name().native().size() == 2);
  for (;;) {
    const DWORD attributes = GetFileAttributesW(path.c_str());
    Check(attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_REPARSE_POINT));
    if (path == path.root_path()) break;
    path = path.parent_path();
  }
}

Handle Verify(const fs::path& path, const std::wstring& hash, uint64_t length) {
  RejectLinks(path);
  Handle file(CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr,
                          OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr), CloseHandle);
  Check(file.get() != INVALID_HANDLE_VALUE);
  BY_HANDLE_FILE_INFORMATION info{};
  Check(GetFileInformationByHandle(file.get(), &info) && info.nNumberOfLinks == 1 &&
        !(info.dwFileAttributes & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY)) &&
        info.nFileSizeHigh == 0 && info.nFileSizeLow == length &&
        length && length <= 512ULL * 1024 * 1024);
  BCRYPT_HASH_HANDLE digest = nullptr;
  Check(BCryptCreateHash(BCRYPT_SHA256_ALG_HANDLE, &digest, nullptr, 0, nullptr, 0, 0) >= 0);
  const auto destroy = [](void* p) { BCryptDestroyHash(p); };
  std::unique_ptr<void, decltype(destroy)> guard(digest, destroy);
  std::array<UCHAR, 65536> buffer{};
  DWORD n = 0;
  for (;;) {
    Check(ReadFile(file.get(), buffer.data(), static_cast<DWORD>(buffer.size()), &n, nullptr) != 0);
    if (!n) break;
    Check(BCryptHashData(digest, buffer.data(), n, 0) >= 0);
  }
  UCHAR bytes[32]{};
  Check(BCryptFinishHash(digest, bytes, sizeof(bytes), 0) >= 0);
  constexpr wchar_t digits[] = L"0123456789abcdef";
  std::wstring actual;
  for (auto b : bytes) {
    actual.push_back(digits[b >> 4]);
    actual.push_back(digits[b & 15]);
  }
  Check(hash == actual);
  return file;
}

void CheckInstaller(const fs::path& path, const std::wstring& expected) {
  PMSIHANDLE db;
  Check(MsiOpenDatabaseW(path.c_str(), MSIDBOPEN_READONLY, &db) == ERROR_SUCCESS);
  const auto property = [&](const wchar_t* key) {
    PMSIHANDLE view;
    PMSIHANDLE row;
    std::wstring sql = L"SELECT `Value` FROM `Property` WHERE `Property` = '";
    sql += key;
    sql += L"'";
    Check(MsiDatabaseOpenViewW(db, sql.c_str(), &view) == ERROR_SUCCESS &&
          MsiViewExecute(view, 0) == ERROR_SUCCESS && MsiViewFetch(view, &row) == ERROR_SUCCESS);
    wchar_t value[128]{};
    DWORD size = ARRAYSIZE(value);
    Check(MsiRecordGetStringW(row, 1, value, &size) == ERROR_SUCCESS);
    return std::wstring(value);
  };
  Check(property(L"UpgradeCode") == kUpgradeCode && property(L"ProductVersion") == expected);
}

std::wstring Quote(const fs::path& path) {
  return L"\"" + path.native() + L"\"";
}

DWORD Run(const fs::path& exe, std::wstring parameters, bool wait) {
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION child{};
  auto args = Quote(exe) + L" " + parameters;
  Check(CreateProcessW(exe.c_str(), args.data(), nullptr, nullptr, FALSE, 0,
                       nullptr, exe.parent_path().c_str(), &startup, &child) != 0);
  const Handle process(child.hProcess, CloseHandle);
  CloseHandle(child.hThread);
  if (!wait) return ERROR_SUCCESS;
  Check(WaitForSingleObject(process.get(), INFINITE) == WAIT_OBJECT_0);
  DWORD code = 0;
  Check(GetExitCodeProcess(process.get(), &code) != 0);
  return code;
}

DWORD Install(const fs::path& package) {
  wchar_t system[32768]{};
  Check(GetSystemDirectoryW(system, ARRAYSIZE(system)) != 0);
  const auto exe = fs::path(system) / L"msiexec.exe";
  const auto args = L"/i " + Quote(package) + L" /passive /norestart";
  SHELLEXECUTEINFOW info{};
  info.cbSize = sizeof(info);
  info.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI;
  info.lpVerb = L"runas";
  info.lpFile = exe.c_str();
  info.lpParameters = args.c_str();
  info.nShow = SW_SHOWNORMAL;
  if (!ShellExecuteExW(&info)) return GetLastError();
  const Handle process(info.hProcess, CloseHandle);
  DWORD code = 0;
  Check(process && WaitForSingleObject(process.get(), INFINITE) == WAIT_OBJECT_0 &&
        GetExitCodeProcess(process.get(), &code));
  return code;
}

int Execute(int argc, wchar_t** args) {
  UINT32 n = 0;
  if (GetCurrentPackageFullName(&n, nullptr) != APPMODEL_ERROR_NO_PACKAGE) return 3;
  const auto dir = ImagePath(GetCurrentProcess()).parent_path();
  if (argc == 2 && std::wstring(args[1]) == L"--detect") {
    return Installed(dir) ? 1 : Portable(dir) ? 2 : 0;
  }
  Check(argc == 8 && std::wstring(args[1]) == L"--apply");
  Check(fs::equivalent(dir.parent_path(), LocalCache()));
  const Handle parent(OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION,
      FALSE, std::stoul(args[2])), CloseHandle);
  Check(parent != nullptr);
  const auto app = ImagePath(parent.get());
  Check(app.filename() == kApplication);
  RejectLinks(app);
  const auto folder = app.parent_path();
  const auto root = folder.parent_path();
  const bool portable = std::wstring(args[3]) == L"portable";
  Check(portable ? Portable(folder) : std::wstring(args[3]) == L"installed" && Installed(folder));
  const std::wstring version(args[4]);
  Check(!version.empty() && version.size() <= 64 &&
        version.find_first_not_of(L"0123456789.-alphabetrc") == std::wstring::npos);
  const auto path = dir / (portable ? L"CedarflakeShizuku-" + version + L"-full.nupkg"
                                    : L"Cedarflake-Shizuku-v" + version + L"-windows-x64.msi");
  const auto package = Verify(path, args[5], std::stoull(args[6]));
  Handle engine(nullptr, CloseHandle);
  if (portable) {
    RejectLinks(root / L".portable");
    engine = Verify(dir / L"Update.exe", kEngine, 5268992);
  } else {
    CheckInstaller(path, args[7]);
  }
  std::ofstream(dir / L"ready") << "ready";
  if (WaitForSingleObject(parent.get(), 120000) != WAIT_OBJECT_0) return 4;
  if (!fs::is_regular_file(dir / L"commit")) return 4;
  DWORD code = ERROR_INSTALL_FAILURE;
  try {
    if (portable) {
      const auto packages = root / L"packages";
      fs::create_directories(packages);
      RejectLinks(packages);
      code = Run(dir / L"Update.exe", L"apply --package " + Quote(path) +
          L" --root " + Quote(root) + L" --packageDir " + Quote(packages) + L" --noRestart", true);
    } else {
      code = Install(path);
    }
  } catch (...) { code = ERROR_INSTALL_FAILURE; }
  std::ofstream(dir / L"result") << code;
  if (fs::is_regular_file(app)) Run(app, L"", false);
  return static_cast<int>(code);
}
}  // namespace

int APIENTRY wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int) {
  int count = 0;
  auto args = CommandLineToArgvW(GetCommandLineW(), &count);
  if (!args) return 5;
  const auto initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  int code = 5;
  try { code = Execute(count, args); } catch (...) { code = 5; }
  LocalFree(args);
  if (SUCCEEDED(initialized)) CoUninitialize();
  return code;
}
