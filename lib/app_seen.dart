import 'dart:async';

import 'package:flutter/widgets.dart';

/// Whether anyone can see the app now: on the screen (in front, or beside another window), not put away, minimised or
/// behind a locked screen.
///
/// What is only ever looked at stops while it can't be: a call's sound goes on, but how loud each voice is, read
/// several times a second to ripple a face, is not read (lib/voice/rtc.dart). Matt, 2026-11-24, with Android's battery
/// page saying "High CPU usage" under the app: "please see what you can do about the high CPU usage"; a call cost the
/// same with the phone in a pocket as with its screen on (docs/performance-audit.md, "Calls").
///
/// True until [follow] has been called and the app has been put away: where nothing follows the app's state (a
/// test with no binding), everything runs as if seen.
class AppSeen {
  AppSeen._();

  /// Whether the app can be seen now. Told when that changes.
  static final ValueNotifier<bool> now = ValueNotifier(true);

  static AppLifecycleListener? _listener;

  /// Whether the app can be seen in [state]: in front, or still on the screen without the keyboard's attention (a
  /// computer's window behind another, a phone's with the shade pulled down). Not while hidden, paused or detached.
  static bool seenIn(AppLifecycleState? state) => state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  /// Begins following the app's state, once. Safe to call again, and where there is no app to follow.
  static void follow() {
    if (_listener != null) return;
    try {
      now.value = seenIn(WidgetsBinding.instance.lifecycleState);
      _listener = AppLifecycleListener(onStateChange: (state) => now.value = seenIn(state));
    } catch (_) {
      // No binding (a plain test): nothing to follow, and everything stays as if seen.
    }
  }

  /// For a test: as if the app were put away or brought back.
  @visibleForTesting
  static void set(bool seen) => now.value = seen;
}

/// A repeating timer with two paces: [seen] while the app is on the screen, [away] while it is not, and none at all
/// away where [away] is null (Matt, 2026-11-29: "Uplink is using 2x more battery than reddit, are there any obvious
/// performance improvements we can make?"). Kept running past the screen by a foreground service, the app went on
/// asking each network every 15 to 30 seconds with the phone in a pocket: each asking wakes the phone's radio, which
/// then stays up for seconds, so at that pace it never slept.
///
/// Brought back to the screen, [work] is done at once (what was missed is caught up before the first tick), and the
/// pace is [seen] again. [cancel] ends it for good.
class PacedTimer {
  PacedTimer(this.seen, this.away, this.work) {
    // Nothing else may have asked yet whether the app can be seen.
    AppSeen.follow();
    _wasSeen = AppSeen.now.value;
    AppSeen.now.addListener(_changed);
    _arm();
  }

  final Duration seen;
  final Duration? away;
  final void Function() work;

  Timer? _timer;
  bool _wasSeen = true;
  bool _cancelled = false;

  /// Whether it is ticking now (not cancelled, and not stopped for being away).
  bool get isActive => _timer?.isActive ?? false;

  void _arm() {
    _timer?.cancel();
    final every = AppSeen.now.value ? seen : away;
    _timer = every == null ? null : Timer.periodic(every, (_) => work());
  }

  void _changed() {
    if (_cancelled || AppSeen.now.value == _wasSeen) return;
    _wasSeen = AppSeen.now.value;
    _arm();
    if (_wasSeen) work();
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _timer = null;
    AppSeen.now.removeListener(_changed);
  }
}
