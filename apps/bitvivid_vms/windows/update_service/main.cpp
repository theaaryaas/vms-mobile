#include <windows.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <tlhelp32.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <exception>
#include <filesystem>
#include <fstream>
#include <string>
#include <system_error>
#include <vector>

#include <winrt/base.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Management.Deployment.h>
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.ApplicationModel.Core.h>

namespace {

constexpr wchar_t kServiceName[] = L"BitVividUpdateService";
constexpr wchar_t kServiceDisplay[] = L"BitVivid Update Service";
constexpr wchar_t kMutexName[] = L"Local\\BitVividUpdateService";
constexpr wchar_t kTaskName[] = L"BitVividUpdateService";
constexpr wchar_t kApplyTaskName[] = L"BitVividVmsApply";
constexpr wchar_t kAppProcess[] = L"bitvivid_vms.exe";
constexpr wchar_t kPackageNameHint[] = L"com.bitvivid.vms";

SERVICE_STATUS_HANDLE g_status = nullptr;
SERVICE_STATUS g_svc{};
HANDLE g_stop = nullptr;

std::wstring DataDir() {
  wchar_t path[MAX_PATH] = {};
  if (FAILED(SHGetFolderPathW(nullptr, CSIDL_LOCAL_APPDATA, nullptr, 0, path))) {
    return L".";
  }
  return std::wstring(path) + L"\\BitVivid\\VMS";
}

std::wstring Join(std::wstring const& dir, wchar_t const* file) {
  return dir + L"\\" + file;
}

std::string Narrow(std::wstring const& w) {
  if (w.empty()) return {};
  int n = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (n <= 1) return {};
  std::string s(static_cast<size_t>(n - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, w.c_str(), -1, s.data(), n, nullptr, nullptr);
  return s;
}

std::wstring Wide(std::string const& s) {
  if (s.empty()) return {};
  int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, nullptr, 0);
  if (n <= 1) return {};
  std::wstring w(static_cast<size_t>(n - 1), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), -1, w.data(), n);
  return w;
}

void EnsureDir(std::wstring const& dir) {
  SHCreateDirectoryExW(nullptr, dir.c_str(), nullptr);
}

constexpr std::size_t kMaxApplyLogBytes = 10 * 1024;

void TrimApplyLog() {
  auto const path = Narrow(Join(DataDir(), L"apply.log"));
  std::ifstream in(path, std::ios::binary | std::ios::ate);
  if (!in) return;
  auto const size = static_cast<std::size_t>(in.tellg());
  if (size <= kMaxApplyLogBytes) return;
  in.seekg(static_cast<std::streamoff>(size - kMaxApplyLogBytes));
  std::string tail(kMaxApplyLogBytes, '\0');
  in.read(tail.data(), static_cast<std::streamsize>(kMaxApplyLogBytes));
  in.close();
  auto nl = tail.find('\n');
  if (nl != std::string::npos && nl + 1 < tail.size()) tail.erase(0, nl + 1);
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  out.write(tail.data(), static_cast<std::streamsize>(tail.size()));
}

void DeleteTree(std::wstring const& path) {
  std::error_code ec;
  std::filesystem::remove_all(std::filesystem::path(path), ec);
}

void CleanupInstallCache() {
  auto const dir = DataDir();
  DeleteTree(Join(dir, L"staging"));
  TrimApplyLog();
}

void Log(std::wstring const& msg) {
  auto const dir = DataDir();
  EnsureDir(dir);
  {
    std::ofstream out(Narrow(Join(dir, L"apply.log")), std::ios::app);
    SYSTEMTIME st{};
    GetLocalTime(&st);
    char stamp[64];
    std::snprintf(stamp, sizeof(stamp), "%04u-%02u-%02uT%02u:%02u:%02u ",
                  st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond);
    out << stamp << Narrow(msg) << "\n";
  }
  TrimApplyLog();
}

void WriteError(std::wstring const& msg) {
  auto const dir = DataDir();
  EnsureDir(dir);
  std::ofstream out(Narrow(Join(dir, L"apply.error")), std::ios::trunc);
  out << Narrow(msg);
  Log(L"ERROR " + msg);
}

void ClearError() {
  DeleteFileW(Join(DataDir(), L"apply.error").c_str());
}

std::wstring SelfPath() {
  wchar_t path[MAX_PATH] = {};
  GetModuleFileNameW(nullptr, path, MAX_PATH);
  return path;
}

std::vector<std::wstring> Args() {
  int argc = 0;
  LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  std::vector<std::wstring> out;
  if (!argv) return out;
  for (int i = 1; i < argc; ++i) out.emplace_back(argv[i]);
  LocalFree(argv);
  return out;
}

std::wstring ArgValue(std::vector<std::wstring> const& args, wchar_t const* key) {
  for (size_t i = 0; i + 1 < args.size(); ++i) {
    if (args[i] == key) return args[i + 1];
  }
  return {};
}

bool HasFlag(std::vector<std::wstring> const& args, wchar_t const* key) {
  for (auto const& a : args) {
    if (a == key) return true;
  }
  return false;
}

DWORD WaitForPid(DWORD pid, DWORD timeoutMs) {
  if (pid == 0) return WAIT_OBJECT_0;
  HANDLE h = OpenProcess(SYNCHRONIZE, FALSE, pid);
  if (!h) return WAIT_OBJECT_0;
  DWORD const r = WaitForSingleObject(h, timeoutMs);
  CloseHandle(h);
  return r;
}

void KillAppProcesses() {
  HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snap == INVALID_HANDLE_VALUE) return;
  PROCESSENTRY32W pe{};
  pe.dwSize = sizeof(pe);
  DWORD const self = GetCurrentProcessId();
  if (Process32FirstW(snap, &pe)) {
    do {
      if (_wcsicmp(pe.szExeFile, kAppProcess) == 0 && pe.th32ProcessID != self) {
        HANDLE h = OpenProcess(PROCESS_TERMINATE, FALSE, pe.th32ProcessID);
        if (h) {
          TerminateProcess(h, 0);
          CloseHandle(h);
        }
      }
    } while (Process32NextW(snap, &pe));
  }
  CloseHandle(snap);
}

std::wstring ToFileUri(std::wstring path) {
  for (auto& c : path) {
    if (c == L'\\') c = L'/';
  }
  if (path.size() >= 2 && path[1] == L':') return L"file:///" + path;
  return L"file://" + path;
}

bool LaunchInstalledApp() {
  using winrt::Windows::Management::Deployment::PackageManager;
  PackageManager pm;
  auto packages = pm.FindPackagesForUser(L"");
  for (auto const& pkg : packages) {
    auto const name = std::wstring(pkg.Id().Name());
    auto const family = std::wstring(pkg.Id().FamilyName());
    if (name.find(L"bitvivid") == std::wstring::npos &&
        family.find(kPackageNameHint) == std::wstring::npos) {
      continue;
    }
    auto entries = pkg.GetAppListEntriesAsync().get();
    if (entries.Size() > 0) {
      entries.GetAt(0).LaunchAsync().get();
      Log(L"launched " + family);
      return true;
    }
  }
  return false;
}

int ApplyPackage(std::wstring const& packagePath, DWORD waitPid) {
  ClearError();
  Log(L"apply start pid=" + std::to_wstring(waitPid) + L" package=" + packagePath);
  Log(L"helper=" + SelfPath());
  WaitForPid(waitPid, 180000);
  Sleep(2000);
  KillAppProcesses();
  Sleep(1000);

  if (!PathFileExistsW(packagePath.c_str())) {
    WriteError(L"Package missing: " + packagePath);
    return 2;
  }

  try {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    winrt::Windows::Foundation::Uri uri(ToFileUri(packagePath));
    winrt::Windows::Management::Deployment::AddPackageOptions options;
    options.ForceUpdateFromAnyVersion(true);
    options.ForceTargetAppShutdown(true);
    winrt::Windows::Management::Deployment::PackageManager pm;
    auto result = pm.AddPackageByUriAsync(uri, options).get();
    auto const err = result.ExtendedErrorCode();
    if (err != S_OK) {
      std::wstring text = result.ErrorText().c_str();
      if (text.empty()) text = L"HRESULT " + std::to_wstring(static_cast<uint32_t>(err));
      WriteError(text);
      return 1;
    }
    Sleep(2000);
    if (!LaunchInstalledApp()) {
      WriteError(L"MSIX installed but BitVivid VMS could not be launched.");
      return 1;
    }
    Log(L"apply done");
    return 0;
  } catch (winrt::hresult_error const& e) {
    WriteError(e.message().c_str());
    return 1;
  } catch (std::exception const& e) {
    WriteError(Wide(e.what()));
    return 1;
  }
}

bool ReadJob(std::wstring const& jobPath, DWORD* waitPid, std::wstring* package) {
  std::ifstream in(Narrow(jobPath));
  if (!in) return false;
  std::string pidLine;
  std::string pkgLine;
  if (!std::getline(in, pidLine)) return false;
  if (!std::getline(in, pkgLine)) return false;
  while (!pkgLine.empty() && (pkgLine.back() == '\r' || pkgLine.back() == '\n')) {
    pkgLine.pop_back();
  }
  *waitPid = static_cast<DWORD>(std::strtoul(pidLine.c_str(), nullptr, 10));
  *package = Wide(pkgLine);
  return !package->empty();
}

void RunSchtasks(std::wstring const& args) {
  std::wstring cmd = L"schtasks.exe " + args;
  STARTUPINFOW si{};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi{};
  std::vector<wchar_t> buf(cmd.begin(), cmd.end());
  buf.push_back(0);
  if (!CreateProcessW(nullptr, buf.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
    return;
  }
  WaitForSingleObject(pi.hProcess, 15000);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
}

void NeutralizeApplyArtifacts() {
  auto const dir = DataDir();
  DeleteFileW(Join(dir, L"pending-apply.txt").c_str());
  std::ofstream cmd(Narrow(Join(dir, L"apply.cmd")), std::ios::trunc);
  cmd << "@echo off\r\nexit /b 0\r\n";
  cmd.close();
  RunSchtasks(L"/Delete /TN \"" + std::wstring(kApplyTaskName) + L"\" /F");
  RunSchtasks(L"/Delete /TN \"" + std::wstring(kTaskName) + L"\" /F");
  CleanupInstallCache();
  Log(L"neutralized leftover apply task/job");
}

int RunApplyFromArgs(std::vector<std::wstring> const& args) {
  auto job = ArgValue(args, L"--job");
  DWORD waitPid = 0;
  std::wstring package;
  if (!job.empty()) {
    if (!ReadJob(job, &waitPid, &package)) {
      Log(L"apply job already consumed");
      NeutralizeApplyArtifacts();
      return 0;
    }
    DeleteFileW(job.c_str());
  } else {
    auto pid = ArgValue(args, L"--wait-pid");
    package = ArgValue(args, L"--package");
    if (!pid.empty()) waitPid = static_cast<DWORD>(std::wcstoul(pid.c_str(), nullptr, 10));
  }
  if (package.empty()) {
    Log(L"no package to apply");
    NeutralizeApplyArtifacts();
    return 0;
  }
  int const rc = ApplyPackage(package, waitPid);
  NeutralizeApplyArtifacts();
  return rc;
}

int RunPendingJob() {
  auto const job = Join(DataDir(), L"pending-apply.txt");
  if (!PathFileExistsW(job.c_str())) return 0;
  DWORD waitPid = 0;
  std::wstring package;
  if (!ReadJob(job, &waitPid, &package)) {
    NeutralizeApplyArtifacts();
    return 0;
  }
  DeleteFileW(job.c_str());
  int const rc = ApplyPackage(package, waitPid);
  NeutralizeApplyArtifacts();
  return rc;
}

void DaemonLoop() {
  Log(L"daemon start");
  HANDLE mutex = CreateMutexW(nullptr, TRUE, kMutexName);
  if (mutex && GetLastError() == ERROR_ALREADY_EXISTS) {
    Log(L"daemon already running");
    if (mutex) CloseHandle(mutex);
    return;
  }
  if (!g_stop) g_stop = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  while (WaitForSingleObject(g_stop, 1500) == WAIT_TIMEOUT) {
    RunPendingJob();
  }
  if (mutex) CloseHandle(mutex);
  Log(L"daemon stop");
}

void WINAPI ServiceCtrl(DWORD code) {
  if (code == SERVICE_CONTROL_STOP && g_stop) {
    g_svc.dwCurrentState = SERVICE_STOP_PENDING;
    SetServiceStatus(g_status, &g_svc);
    SetEvent(g_stop);
  }
}

void WINAPI ServiceMain(DWORD, LPWSTR*) {
  g_status = RegisterServiceCtrlHandlerW(kServiceName, ServiceCtrl);
  if (!g_status) return;
  g_svc.dwServiceType = SERVICE_WIN32_OWN_PROCESS;
  g_svc.dwControlsAccepted = SERVICE_ACCEPT_STOP;
  g_svc.dwCurrentState = SERVICE_RUNNING;
  SetServiceStatus(g_status, &g_svc);
  g_stop = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  DaemonLoop();
  g_svc.dwCurrentState = SERVICE_STOPPED;
  SetServiceStatus(g_status, &g_svc);
}

bool TryDispatchService() {
  static wchar_t name[] = L"BitVividUpdateService";
  SERVICE_TABLE_ENTRYW table[] = {
      {name, ServiceMain},
      {nullptr, nullptr},
  };
  return StartServiceCtrlDispatcherW(table) != 0;
}

int InstallTask() {
  auto const exe = SelfPath();
  std::wstring tr = exe + L" --daemon";
  std::wstring cmd = L"schtasks.exe /Create /TN \"" + std::wstring(kTaskName) +
                     L"\" /SC ONCE /ST 23:59 /RL LIMITED /F /TR \"" + tr + L"\"";
  STARTUPINFOW si{};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi{};
  std::vector<wchar_t> buf(cmd.begin(), cmd.end());
  buf.push_back(0);
  if (!CreateProcessW(nullptr, buf.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
    WriteError(L"Could not register scheduled task.");
    return 1;
  }
  WaitForSingleObject(pi.hProcess, 15000);
  DWORD code = 1;
  GetExitCodeProcess(pi.hProcess, &code);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  if (code != 0) {
    WriteError(L"schtasks failed with code " + std::to_wstring(code));
    return static_cast<int>(code);
  }
  Log(L"scheduled task registered");
  return 0;
}

int TryInstallScm() {
  SC_HANDLE scm = OpenSCManagerW(nullptr, nullptr, SC_MANAGER_CREATE_SERVICE);
  if (!scm) return 1;
  auto const exe = SelfPath();
  SC_HANDLE svc = CreateServiceW(
      scm, kServiceName, kServiceDisplay, SERVICE_ALL_ACCESS, SERVICE_WIN32_OWN_PROCESS,
      SERVICE_AUTO_START, SERVICE_ERROR_NORMAL, exe.c_str(), nullptr, nullptr, nullptr, nullptr, nullptr);
  if (!svc) {
    DWORD err = GetLastError();
    CloseServiceHandle(scm);
    if (err == ERROR_SERVICE_EXISTS) return 0;
    return 1;
  }
  StartServiceW(svc, 0, nullptr);
  CloseServiceHandle(svc);
  CloseServiceHandle(scm);
  Log(L"SCM service installed");
  return 0;
}

int Install() {
  if (TryInstallScm() == 0) return 0;
  return InstallTask();
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
  if (TryDispatchService()) return 0;
  auto const args = Args();
  if (HasFlag(args, L"--install") || HasFlag(args, L"--daemon")) {
    Log(L"ignoring persistent --install/--daemon");
    NeutralizeApplyArtifacts();
    return 0;
  }
  if (HasFlag(args, L"--apply") || !ArgValue(args, L"--job").empty() ||
      !ArgValue(args, L"--package").empty()) {
    return RunApplyFromArgs(args);
  }
  return RunPendingJob();
}
