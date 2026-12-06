import 'dart:io';

import 'package:flutter/services.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

import 'relay_shell.dart';

/// Starting with the computer, through launch_at_startup: on the Mac its channel, answered by the Runner with
/// SMAppService (macos/Runner/MainFlutterWindow.swift); on Windows the Run key; on Linux an autostart .desktop file.
/// Started that way, the window stays closed ([hiddenArg], or [launchedAtLogin] on the Mac, where a login item is
/// given no arguments).
class SystemAutostart implements Autostart {
  SystemAutostart() {
    launchAtStartup.setup(appName: 'Uplink Relay', appPath: Platform.resolvedExecutable, packageName: 'com.infamousvague.uplinkrelay', args: const [hiddenArg]);
  }

  /// Given at sign-in on Windows and Linux: open in the menu bar or tray only.
  static const hiddenArg = '--hidden';

  static const _channel = MethodChannel('launch_at_startup');

  /// Whether the Mac opened it as a login item.
  static Future<bool> launchedAtLogin() async {
    if (!Platform.isMacOS) return false;
    try {
      return await _channel.invokeMethod<bool>('launchedAtLogin') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> enabled() => launchAtStartup.isEnabled();

  @override
  Future<void> set(bool on) async {
    if (on) {
      await launchAtStartup.enable();
    } else {
      await launchAtStartup.disable();
    }
  }
}
