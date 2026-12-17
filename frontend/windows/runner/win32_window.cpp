#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <algorithm>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  has_saved_placement_ = LoadWindowPlacement(&saved_placement_);

  int win_x = 0;
  int win_y = 0;
  int win_width = 0;
  int win_height = 0;

  if (has_saved_placement_) {
    win_x = saved_placement_.rcNormalPosition.left;
    win_y = saved_placement_.rcNormalPosition.top;
    win_width = saved_placement_.rcNormalPosition.right - saved_placement_.rcNormalPosition.left;
    win_height = saved_placement_.rcNormalPosition.bottom - saved_placement_.rcNormalPosition.top;
  } else {
    const POINT target_point = {static_cast<LONG>(origin.x),
                                static_cast<LONG>(origin.y)};
    HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
    UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    double scale_factor = dpi / 96.0;

    win_x = Scale(origin.x, scale_factor);
    win_y = Scale(origin.y, scale_factor);
    win_width = Scale(size.width, scale_factor);
    win_height = Scale(size.height, scale_factor);
  }

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      win_x, win_y, win_width, win_height,
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  HICON icon_big = static_cast<HICON>(LoadImage(
      GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), LR_DEFAULTCOLOR));
  HICON icon_small = static_cast<HICON>(LoadImage(
      GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  if (icon_big) {
    SendMessage(window, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(icon_big));
  }
  if (icon_small) {
    SendMessage(window, WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(icon_small));
  }

  if (!OnCreate()) {
    return false;
  }

  SaveWindowPlacement();
  return true;
}

bool Win32Window::Show() {
  BOOL shown = FALSE;
  if (has_saved_placement_ && saved_placement_.showCmd == SW_SHOWMAXIMIZED) {
    shown = ShowWindow(window_handle_, SW_SHOWMAXIMIZED);
  } else {
    shown = ShowWindow(window_handle_, SW_SHOWNORMAL);
  }
  SaveWindowPlacement();
  return shown;
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_CLOSE:
      SaveWindowPlacement();
      break;

    case WM_ENTERSIZEMOVE:
      in_size_move_ = true;
      return 0;

    case WM_EXITSIZEMOVE:
      in_size_move_ = false;
      return 0;

    case WM_GETMINMAXINFO: {
      auto* min_max_info = reinterpret_cast<MINMAXINFO*>(lparam);
      // Enforce sensible minimum window dimensions for desktop
      min_max_info->ptMinTrackSize.x = 480;
      min_max_info->ptMinTrackSize.y = 540;
      return 0;
    }

    case WM_DESTROY:
      SaveWindowPlacement();
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      // Avoid synchronous Registry I/O on every resize pixel during interactive drag;
      // WM_EXITSIZEMOVE persists final placement once the drag completes.
      if (!in_size_move_ &&
          (wparam == SIZE_MAXIMIZED ||
           (wparam == SIZE_RESTORED && last_size_state_ == SIZE_MAXIMIZED))) {
        SaveWindowPlacement();
      }
      if (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED) {
        last_size_state_ = static_cast<UINT>(wparam);
      }
      if (wparam == SIZE_MINIMIZED) {
        return 0;
      }
      RECT rect = GetClientArea();
      if (child_content_ != nullptr &&
          (rect.right - rect.left) > 0 &&
          (rect.bottom - rect.top) > 0) {
        // Size and position the child window while preserving non-zero area.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE && child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  SaveWindowPlacement();
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}

void Win32Window::SaveWindowPlacement() {
  if (!window_handle_) {
    return;
  }
  WINDOWPLACEMENT wp = { sizeof(WINDOWPLACEMENT) };
  if (::GetWindowPlacement(window_handle_, &wp)) {
    // If closed while minimized, save SW_SHOWNORMAL so it does not launch minimized
    if (wp.showCmd == SW_SHOWMINIMIZED) {
      wp.showCmd = SW_SHOWNORMAL;
    }
    HKEY key = nullptr;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, L"Software\\AniTrack\\Window", 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &key, nullptr) == ERROR_SUCCESS) {
      RegSetValueExW(key, L"Placement", 0, REG_BINARY,
                     reinterpret_cast<const BYTE*>(&wp), sizeof(wp));
      RegCloseKey(key);
    }
  }
}

bool Win32Window::LoadWindowPlacement(WINDOWPLACEMENT* placement) {
  if (!placement) {
    return false;
  }
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\AniTrack\\Window", 0, KEY_READ, &key) != ERROR_SUCCESS) {
    return false;
  }

  WINDOWPLACEMENT wp = { sizeof(WINDOWPLACEMENT) };
  DWORD type = 0;
  DWORD data_size = sizeof(wp);
  LSTATUS status = RegQueryValueExW(key, L"Placement", nullptr, &type,
                                    reinterpret_cast<BYTE*>(&wp), &data_size);
  RegCloseKey(key);

  if (status != ERROR_SUCCESS || type != REG_BINARY || data_size != sizeof(wp) ||
      wp.length != sizeof(WINDOWPLACEMENT)) {
    return false;
  }

  // Check if the saved position intersects with an active monitor's working area
  HMONITOR monitor = MonitorFromRect(&wp.rcNormalPosition, MONITOR_DEFAULTTONULL);
  if (!monitor) {
    // Saved position is on a disconnected display. Reposition to primary monitor
    POINT pt_zero = {0, 0};
    HMONITOR primary_monitor = MonitorFromPoint(pt_zero, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi = { sizeof(MONITORINFO) };
    if (GetMonitorInfo(primary_monitor, &mi)) {
      int width = wp.rcNormalPosition.right - wp.rcNormalPosition.left;
      int height = wp.rcNormalPosition.bottom - wp.rcNormalPosition.top;
      int work_width = mi.rcWork.right - mi.rcWork.left;
      int work_height = mi.rcWork.bottom - mi.rcWork.top;

      if (width <= 0 || width > work_width) width = (std::min)(1280, work_width);
      if (height <= 0 || height > work_height) height = (std::min)(720, work_height);

      wp.rcNormalPosition.left = mi.rcWork.left + (work_width - width) / 2;
      wp.rcNormalPosition.top = mi.rcWork.top + (work_height - height) / 2;
      wp.rcNormalPosition.right = wp.rcNormalPosition.left + width;
      wp.rcNormalPosition.bottom = wp.rcNormalPosition.top + height;
    } else {
      return false;
    }
  } else {
    // Ensure the titlebar / window is not placed completely off the visible edge
    MONITORINFO mi = { sizeof(MONITORINFO) };
    if (GetMonitorInfo(monitor, &mi)) {
      int width = wp.rcNormalPosition.right - wp.rcNormalPosition.left;
      int height = wp.rcNormalPosition.bottom - wp.rcNormalPosition.top;
      int work_width = mi.rcWork.right - mi.rcWork.left;
      int work_height = mi.rcWork.bottom - mi.rcWork.top;

      if (width <= 0 || width > work_width) width = (std::min)(1280, work_width);
      if (height <= 0 || height > work_height) height = (std::min)(720, work_height);

      if (wp.rcNormalPosition.left < mi.rcWork.left) {
        wp.rcNormalPosition.left = mi.rcWork.left;
        wp.rcNormalPosition.right = wp.rcNormalPosition.left + width;
      } else if (wp.rcNormalPosition.right > mi.rcWork.right) {
        wp.rcNormalPosition.right = mi.rcWork.right;
        wp.rcNormalPosition.left = wp.rcNormalPosition.right - width;
      }

      if (wp.rcNormalPosition.top < mi.rcWork.top) {
        wp.rcNormalPosition.top = mi.rcWork.top;
        wp.rcNormalPosition.bottom = wp.rcNormalPosition.top + height;
      } else if (wp.rcNormalPosition.bottom > mi.rcWork.bottom) {
        wp.rcNormalPosition.bottom = mi.rcWork.bottom;
        wp.rcNormalPosition.top = wp.rcNormalPosition.bottom - height;
      }
    }
  }

  *placement = wp;
  return true;
}
