#include "flutter_window.h"

#include <optional>

#include <flutter/method_result_functions.h>
#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  lifecycle_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.anitrack/lifecycle",
          &flutter::StandardMethodCodec::GetInstance());
  lifecycle_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setBrandIconVariant") {
          bool is_pro = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("isPro"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                is_pro = *val;
              }
            }
          }
          ApplyBrandIconVariant(is_pro);
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "confirmWindowClose") {
          HWND hwnd = GetHandle();
          allow_close_ = true;
          close_prompt_pending_ = false;
          result->Success(flutter::EncodableValue(true));
          if (hwnd != nullptr && ::IsWindow(hwnd)) {
            ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
          }
          return;
        }
        if (call.method_name() == "cancelWindowClose") {
          close_prompt_pending_ = false;
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::ApplyBrandIconVariant(bool is_pro) {
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  HINSTANCE instance = GetModuleHandleW(nullptr);
  int icon_id = is_pro ? IDI_APP_ICON_PRO : IDI_APP_ICON;

  HICON next_small = static_cast<HICON>(LoadImageW(
      instance, MAKEINTRESOURCEW(icon_id), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
  HICON next_big = static_cast<HICON>(LoadImageW(
      instance, MAKEINTRESOURCEW(icon_id), IMAGE_ICON,
      GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), 0));

  if (next_small) {
    SendMessageW(hwnd, WM_SETICON, ICON_SMALL,
                 reinterpret_cast<LPARAM>(next_small));
    if (active_small_icon_) {
      DestroyIcon(active_small_icon_);
    }
    active_small_icon_ = next_small;
  }
  if (next_big) {
    SendMessageW(hwnd, WM_SETICON, ICON_BIG,
                 reinterpret_cast<LPARAM>(next_big));
    if (active_big_icon_) {
      DestroyIcon(active_big_icon_);
    }
    active_big_icon_ = next_big;
  }
}

void FlutterWindow::OnDestroy() {
  lifecycle_channel_.reset();
  if (active_small_icon_) {
    DestroyIcon(active_small_icon_);
    active_small_icon_ = nullptr;
  }
  if (active_big_icon_) {
    DestroyIcon(active_big_icon_);
    active_big_icon_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Track interactive resize/move so WM_SIZE skips registry writes per pixel,
  // and save once when closing or when resize/move finishes.
  if (message == WM_ENTERSIZEMOVE) {
    in_size_move_ = true;
  } else if (message == WM_EXITSIZEMOVE) {
    in_size_move_ = false;
    SaveWindowPlacement();
  } else if (message == WM_CLOSE) {
    SaveWindowPlacement();
    if (!allow_close_) {
      if (!close_prompt_pending_ && lifecycle_channel_) {
        close_prompt_pending_ = true;
        auto result_handler =
            std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
                [this, hwnd](const flutter::EncodableValue* value) {
                  bool should_close = false;
                  if (value != nullptr) {
                    if (const auto* flag = std::get_if<bool>(value)) {
                      should_close = *flag;
                    }
                  }
                  close_prompt_pending_ = false;
                  if (should_close && ::IsWindow(hwnd)) {
                    allow_close_ = true;
                    ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
                  }
                },
                [this, hwnd](const std::string& /*error_code*/,
                             const std::string& /*error_message*/,
                             const flutter::EncodableValue* /*error_details*/) {
                  close_prompt_pending_ = false;
                  if (::IsWindow(hwnd)) {
                    allow_close_ = true;
                    ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
                  }
                },
                [this, hwnd]() {
                  close_prompt_pending_ = false;
                  if (::IsWindow(hwnd)) {
                    allow_close_ = true;
                    ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
                  }
                });
        lifecycle_channel_->InvokeMethod(
            "onCloseRequested", nullptr, std::move(result_handler));
      }
      return 0;
    }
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
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
