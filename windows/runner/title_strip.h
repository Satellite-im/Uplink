// The window's top on Windows (lib/desktop/ui/desk_title_bar.dart; Matt, 2026-12-06: "Bring the titlebar Mac has over
// to the windows app where it shows the pills for stardust, ip masking, the relay etc"): the app's own title strip
// where Windows' title bar was, the window's three buttons drawn by the app at its right (title_strip.cpp).
#ifndef RUNNER_TITLE_STRIP_H_
#define RUNNER_TITLE_STRIP_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <optional>
#include <string>

// The window the strip is for, and the channel ("ghost_desktop/window") the app is told the window's state on.
void TitleStripAttach(HWND window, flutter::MethodChannel<flutter::EncodableValue>* channel);

// The app says its strip is up ([on]): Windows' own title bar goes and the client area takes the window's top.
void TitleStripWanted(bool on);

// Windows' own title bar back for a while (the call's mini window, which shows none of the strip), or not.
void TitleStripSuspend(bool on);

// Answers a call on "ghost_desktop/window" that is the strip's: drag, zoom, minimize, close, resize, menu, title,
// frame. False for any other.
bool TitleStripCall(const std::string& method, const flutter::EncodableValue* args, flutter::EncodableValue* reply);

// The window's own messages: the client area over the top while the strip is up, and the app told when the window is
// maximised, restored, made active or not, or loses its maximise button.
std::optional<LRESULT> TitleStripMessage(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);

#endif
