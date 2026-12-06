// The window's top on Windows (lib/desktop/ui/desk_title_bar.dart; Matt, 2026-12-06: "Bring the titlebar Mac has over
// to the windows app where it shows the pills for stardust, ip masking, the relay etc ... ideally just shift windows
// buttons down over the titlebar and adjust the content accordingly"). While the app's strip is up, Windows draws no
// title bar: the client area starts at the window's top (WM_NCCALCSIZE), so the strip is where the title bar was, and
// the edges at the sides and bottom still resize it. Windows' own caption buttons can't be kept under a client area
// the app draws over, so the strip draws minimise, maximise and close as Windows does and asks for them here; the top
// edge's resizing, the move and the window menu are asked for too, and handed to Windows as if its title bar were
// pressed, so Snap, shaking and dragging off a maximised window all work as they do. Off during the splash and the
// call's mini window, which keep Windows' own bar.
#include "title_strip.h"

#include <map>
#include <memory>
#include <string>
#include <variant>

namespace {

HWND g_window = nullptr;
flutter::MethodChannel<flutter::EncodableValue>* g_channel = nullptr;
bool g_wanted = false;
bool g_suspended = false;
// What the app was last told, so it is told only of a change.
int g_told = -1;

bool Own() { return g_window != nullptr && g_wanted && !g_suspended; }

// The window's frame worked out again, after the strip came or went.
void Reframe() {
  if (g_window == nullptr) return;
  SetWindowPos(g_window, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
}

bool Maximised() { return g_window != nullptr && IsZoomed(g_window); }
bool CanMaximise() { return g_window != nullptr && (GetWindowLongPtr(g_window, GWL_STYLE) & WS_MAXIMIZEBOX) != 0; }
bool CanResize() { return g_window != nullptr && (GetWindowLongPtr(g_window, GWL_STYLE) & WS_THICKFRAME) != 0; }
bool Active() { return g_window != nullptr && GetActiveWindow() == g_window; }

flutter::EncodableValue State(bool active) {
  return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("maximized"), flutter::EncodableValue(Maximised())},
      {flutter::EncodableValue("maximizable"), flutter::EncodableValue(CanMaximise())},
      {flutter::EncodableValue("resizable"), flutter::EncodableValue(CanResize() && !Maximised())},
      {flutter::EncodableValue("active"), flutter::EncodableValue(active)},
  });
}

// Tells the app the window's state when it has changed: its buttons and its top edge follow it.
void Tell(bool active) {
  if (g_channel == nullptr || g_window == nullptr) return;
  const int now = (Maximised() ? 1 : 0) | (CanMaximise() ? 2 : 0) | (CanResize() ? 4 : 0) | (active ? 8 : 0);
  if (now == g_told) return;
  g_told = now;
  g_channel->InvokeMethod("frame", std::make_unique<flutter::EncodableValue>(State(active)));
}

// The press the app took is handed to Windows as one on the part of the frame [hit] names (HTCAPTION, HTTOP, ...):
// Windows moves or sizes the window from there for as long as the button is held.
void PressFrame(WPARAM hit) {
  if (g_window == nullptr) return;
  ReleaseCapture();
  POINT at;
  GetCursorPos(&at);
  SendMessage(g_window, WM_NCLBUTTONDOWN, hit, MAKELPARAM(at.x, at.y));
}

// The window menu (Restore, Move, Size, Minimise, Maximise, Close) where the pointer is, as a right click on a title
// bar opens it.
void Menu() {
  if (g_window == nullptr) return;
  HMENU menu = GetSystemMenu(g_window, FALSE);
  if (menu == nullptr) return;
  const bool max = Maximised();
  auto set = [&](UINT item, bool on) { EnableMenuItem(menu, item, MF_BYCOMMAND | (on ? MF_ENABLED : MF_GRAYED)); };
  set(SC_RESTORE, max);
  set(SC_MOVE, !max);
  set(SC_SIZE, !max && CanResize());
  set(SC_MINIMIZE, true);
  set(SC_MAXIMIZE, !max && CanMaximise());
  set(SC_CLOSE, true);
  SetMenuDefaultItem(menu, SC_CLOSE, FALSE);
  POINT at;
  GetCursorPos(&at);
  const BOOL command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_TOPALIGN | (GetSystemMetrics(SM_MENUDROPALIGNMENT) ? TPM_RIGHTALIGN : TPM_LEFTALIGN), at.x, at.y, 0, g_window, nullptr);
  if (command != 0) PostMessage(g_window, WM_SYSCOMMAND, static_cast<WPARAM>(command), 0);
}

// The part of the frame an edge's name means.
WPARAM EdgeHit(const std::string& edge) {
  static const std::map<std::string, WPARAM> hits = {
      {"top", HTTOP}, {"topLeft", HTTOPLEFT}, {"topRight", HTTOPRIGHT},
  };
  auto it = hits.find(edge);
  return it == hits.end() ? HTTOP : it->second;
}

std::wstring Wide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int n = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), n);
  return out;
}

}  // namespace

void TitleStripAttach(HWND window, flutter::MethodChannel<flutter::EncodableValue>* channel) {
  g_window = window;
  g_channel = channel;
}

void TitleStripWanted(bool on) {
  if (g_wanted == on) return;
  g_wanted = on;
  Reframe();
  g_told = -1;
  Tell(Active());
}

void TitleStripSuspend(bool on) {
  if (g_suspended == on) return;
  g_suspended = on;
  Reframe();
}

bool TitleStripCall(const std::string& method, const flutter::EncodableValue* args, flutter::EncodableValue* reply) {
  if (method == "chrome") {
    // The strip is up (lib/ui/window_chrome.dart, sayStrip): its height and look are the app's to draw.
    TitleStripWanted(true);
  } else if (method == "frame") {
    *reply = State(Active());
  } else if (method == "drag") {
    PressFrame(HTCAPTION);
  } else if (method == "resize") {
    const auto* edge = args != nullptr ? std::get_if<std::string>(args) : nullptr;
    if (CanResize() && !Maximised()) PressFrame(EdgeHit(edge != nullptr ? *edge : "top"));
  } else if (method == "zoom") {
    // A double click on the strip, or its maximise button: maximised, or back to its size.
    if (g_window != nullptr && CanMaximise()) ShowWindow(g_window, Maximised() ? SW_RESTORE : SW_MAXIMIZE);
  } else if (method == "minimize") {
    if (g_window != nullptr) ShowWindow(g_window, SW_MINIMIZE);
  } else if (method == "close") {
    // As Windows' own close button: the window's close, which the app may answer as it does that.
    if (g_window != nullptr) PostMessage(g_window, WM_SYSCOMMAND, SC_CLOSE, 0);
  } else if (method == "menu") {
    Menu();
  } else if (method == "title") {
    // The name of what is open (lib/ui/window_title.dart): what the taskbar and Alt+Tab call the window.
    const auto* title = args != nullptr ? std::get_if<std::string>(args) : nullptr;
    if (g_window != nullptr) SetWindowTextW(g_window, Wide(title != nullptr ? *title : "Uplink").c_str());
  } else {
    return false;
  }
  return true;
}

std::optional<LRESULT> TitleStripMessage(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_NCCALCSIZE: {
      // Only a window with a title bar to take away: not one made full screen (a video), which has none.
      if (wparam == 0 || !Own() || (GetWindowLongPtr(hwnd, GWL_STYLE) & WS_CAPTION) != WS_CAPTION) break;
      auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
      const LONG top = params->rgrc[0].top;
      // Windows' own sides and bottom, which are where it resizes from (and, maximised, what hangs off the screen)...
      DefWindowProc(hwnd, message, wparam, lparam);
      // ...but no title bar: the client area reaches the top, save what hangs off the screen while maximised.
      params->rgrc[0].top = top;
      if (IsZoomed(hwnd)) {
        const UINT dpi = GetDpiForWindow(hwnd);
        params->rgrc[0].top += GetSystemMetricsForDpi(SM_CYFRAME, dpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      }
      return 0;
    }
    case WM_SIZE:
    case WM_STYLECHANGED:
      Tell(Active());
      break;
    case WM_ACTIVATE:
      Tell(LOWORD(wparam) != WA_INACTIVE);
      break;
  }
  return std::nullopt;
}
