#include "flutter_window.h"

#include <flutter/encodable_value.h>
#include <cstdint>
#include <optional>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

#ifndef PW_RENDERFULLCONTENT
#define PW_RENDERFULLCONTENT 0x00000002
#endif
#ifndef SPI_GETCLIENTAREAANIMATION
#define SPI_GETCLIENTAREAANIMATION 0x1042
#endif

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

  theme_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "bitvivid.theme_transition",
      &flutter::StandardMethodCodec::GetInstance());
  theme_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleThemeMethod(call, std::move(result)); });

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
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Flutter's RawKeyboard asserts on Windows Alt (VK_LMENU) when the embedder
  // sends a key-down with modifiers=0, which also yields
  // "Unable to parse JSON message: The document is empty."
  // https://github.com/flutter/flutter/issues/73653
  const bool alt_key =
      wparam == VK_MENU || wparam == VK_LMENU || wparam == VK_RMENU;
  if (alt_key && (message == WM_SYSKEYDOWN || message == WM_SYSKEYUP ||
                  message == WM_KEYDOWN || message == WM_KEYUP)) {
    return 0;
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

void FlutterWindow::HandleThemeMethod(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  if (method == "setImmersiveDarkMode") {
    bool dark = true;
    if (const auto* v = std::get_if<bool>(call.arguments())) {
      dark = *v;
    }
    SetImmersiveDarkMode(dark);
    result->Success();
    return;
  }
  if (method == "queryAccessibility") {
    BOOL anim = TRUE;
    SystemParametersInfo(SPI_GETCLIENTAREAANIMATION, 0, &anim, 0);
    HIGHCONTRASTW hc = {};
    hc.cbSize = sizeof(hc);
    SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(hc), &hc, 0);
    const bool high_contrast = (hc.dwFlags & HCF_HIGHCONTRASTON) != 0;
    const bool remote = GetSystemMetrics(SM_REMOTESESSION) != 0;
    flutter::EncodableMap map;
    map[flutter::EncodableValue("animationsEnabled")] =
        flutter::EncodableValue(anim != FALSE);
    map[flutter::EncodableValue("highContrast")] =
        flutter::EncodableValue(high_contrast);
    map[flutter::EncodableValue("remoteSession")] =
        flutter::EncodableValue(remote);
    result->Success(flutter::EncodableValue(map));
    return;
  }
  if (method == "captureWindow") {
    HWND hwnd = GetHandle();
    if (!hwnd) {
      result->Success();
      return;
    }
    RECT rc;
    GetClientRect(hwnd, &rc);
    const int width = rc.right - rc.left;
    const int height = rc.bottom - rc.top;
    if (width <= 0 || height <= 0) {
      result->Success();
      return;
    }
    HDC hdc = GetDC(hwnd);
    HDC mem = CreateCompatibleDC(hdc);
    BITMAPINFO bmi = {};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = width;
    bmi.bmiHeader.biHeight = -height;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;
    void* bits = nullptr;
    HBITMAP bmp = CreateDIBSection(mem, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
    HGDIOBJ old = SelectObject(mem, bmp);
    const BOOL ok = PrintWindow(hwnd, mem, PW_RENDERFULLCONTENT);
    std::vector<uint8_t> rgba;
    if (ok && bits) {
      const int count = width * height;
      rgba.resize(static_cast<size_t>(count) * 4);
      const auto* bgra = static_cast<const uint8_t*>(bits);
      for (int i = 0; i < count; i++) {
        rgba[static_cast<size_t>(i) * 4 + 0] = bgra[i * 4 + 2];
        rgba[static_cast<size_t>(i) * 4 + 1] = bgra[i * 4 + 1];
        rgba[static_cast<size_t>(i) * 4 + 2] = bgra[i * 4 + 0];
        rgba[static_cast<size_t>(i) * 4 + 3] = 255;
      }
    }
    SelectObject(mem, old);
    DeleteObject(bmp);
    DeleteDC(mem);
    ReleaseDC(hwnd, hdc);
    if (rgba.empty()) {
      result->Success();
      return;
    }
    flutter::EncodableMap map;
    map[flutter::EncodableValue("width")] = flutter::EncodableValue(width);
    map[flutter::EncodableValue("height")] = flutter::EncodableValue(height);
    map[flutter::EncodableValue("rgba")] = flutter::EncodableValue(rgba);
    result->Success(flutter::EncodableValue(map));
    return;
  }
  result->NotImplemented();
}
