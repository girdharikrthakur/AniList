#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <cwchar>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr const wchar_t kSingleInstanceMutexName[] =
    L"Local\\com.anitrack.frontend.single_instance";
constexpr const wchar_t kFlutterWindowClassName[] =
    L"FLUTTER_RUNNER_WIN32_WINDOW";

BOOL CALLBACK FindExistingAniTrackWindowProc(HWND hwnd, LPARAM lparam) {
  wchar_t class_name[128] = {0};
  if (::GetClassNameW(hwnd, class_name, 128) == 0) {
    return TRUE;
  }
  if (::wcscmp(class_name, kFlutterWindowClassName) != 0) {
    return TRUE;
  }
  wchar_t title[256] = {0};
  ::GetWindowTextW(hwnd, title, 256);
  if (::wcsncmp(title, L"AniTrack", 8) == 0) {
    *reinterpret_cast<HWND*>(lparam) = hwnd;
    return FALSE;
  }
  return TRUE;
}

void FocusExistingAniTrackWindow() {
  HWND existing_hwnd = nullptr;
  ::EnumWindows(FindExistingAniTrackWindowProc,
                reinterpret_cast<LPARAM>(&existing_hwnd));
  if (existing_hwnd == nullptr) {
    return;
  }
  if (::IsIconic(existing_hwnd)) {
    ::ShowWindow(existing_hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(existing_hwnd, SW_SHOW);
  }
  ::SetForegroundWindow(existing_hwnd);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Initialize COM early so single-instance focus helpers behave cleanly.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // Enforce a single running AniTrack desktop instance per user session.
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutexName);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    FocusExistingAniTrackWindow();
    ::CloseHandle(single_instance_mutex);
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"AniTrack - Anime Watchlist", origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::ReleaseMutex(single_instance_mutex);
      ::CloseHandle(single_instance_mutex);
    }
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  if (single_instance_mutex != nullptr) {
    ::ReleaseMutex(single_instance_mutex);
    ::CloseHandle(single_instance_mutex);
  }
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
