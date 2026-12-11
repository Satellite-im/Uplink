import 'dart:io' show Process, ProcessStartMode;

import 'src/platform_info.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Whether other sounds are turned down while the app is in a call: "Lower other sounds in calls" in Settings › Voice
/// and video (VoiceSettings.duckOthers), off unless switched on.
///
/// A Mac turns other apps down through Apple's voice processing, which a call's microphone went through, while it is on,
/// and more as people speak (Matt, 2026-11-25: "when i'm playing the audio on spotify while in a call it makes spotify
/// quieter"). Asked for its least, it still did (GMFB-117, Matt, 2026-12-03: "however other apps do our app shouldn't
/// quiet other apps"), so unless the switch is on it is not used at all: WebRTC's own echo cancelling and noise
/// suppression take its place.
///
/// Windows turns every other app down by a setting of its own while a call talks through the communications device
/// (Sound › Communications: "Reduce the volume of other sounds by 80%" unless changed there; Matt, 2026-11-21: "When on
/// windows in a call it's making my background audio on my PC quieter is this a setting we can turn off?"). The one way
/// out Microsoft gives an app, IAudioSessionControl2::SetDuckingPreference, is for the app that would be turned down, on
/// its own sessions: a call app cannot spare another app with it. So on Windows the switch keeps Uplink's own sounds as
/// loud as they were, or lets Windows turn them down with the rest; Spotify, games and videos follow Windows' setting
/// whatever it says (the 2026-12-04 deep dive), and Settings opens that setting ([openWindowsSettings]).
///
/// The native halves are windows/runner/ducking.cpp and macos/Runner/VoiceFx.swift, on "ghost/ducking". Elsewhere nothing
/// is asked.
class Ducking {
  Ducking._();
  static const _channel = MethodChannel('ghost/ducking');

  /// The kind of computer the rules below are for: this one, or the one a test says ('macos', 'windows', 'linux').
  @visibleForTesting
  static String? platformForTest;

  /// Stands in for opening Windows' setting, in a test.
  @visibleForTesting
  static Future<void> Function()? openForTest;

  /// A PC: its other apps follow Windows' own setting, which the app can only open.
  static bool get windows => platformForTest == null ? !kIsWeb && PlatformInfo.isWindows : platformForTest == 'windows';

  /// A Mac.
  static bool get mac => platformForTest == null ? !kIsWeb && PlatformInfo.isMacOS : platformForTest == 'macos';

  /// This device turns sounds down in a call, and can be told not to.
  static bool get here => windows || mac;

  /// Said before a call opens the microphone and again once it is open (VoiceFx.apply), and when the switch changes.
  static Future<void> apply({required bool duckOthers}) async {
    if (!here) return;
    try {
      await _channel.invokeMethod<int>('set', {'leaveOthers': !duckOthers});
    } on MissingPluginException {
      // An older Windows build: Windows does as it does.
    } on PlatformException {
      // Likewise.
    }
  }

  /// Opens Windows' Sound settings at their Communications tab, where "Do nothing" keeps other apps as loud as they were
  /// in a call: Control Panel's own way there (`control mmsys.cpl,,3`), from Windows' own folder.
  static Future<void> openWindowsSettings() async {
    final test = openForTest;
    if (test != null) return test();
    if (!windows) return;
    final root = PlatformInfo.environment['SystemRoot'] ?? r'C:\Windows';
    try {
      await Process.start('$root\\System32\\control.exe', const ['mmsys.cpl,,3'], mode: ProcessStartMode.detached);
    } catch (e) {
      debugPrint('ducking: Windows\' sound settings not opened: $e');
    }
  }
}
