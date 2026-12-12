/// Keeps a network's helper running (the second audit of the bridges, 2026-12-12; Matt: "fixed in the app"): a helper
/// that ended stayed ended until Uplink was started again, its network quiet and still shown as signed in.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../app_state.dart';
import '../l10n/words.dart';
import 'inbox.dart';

/// A helper that ended is started again after a wait, longer each time it ends: a minute at most for the first ten, then
/// every ten minutes. And after a few times in a row the person is told ([keepsStopping]).
mixin HelperWatch on InboxNetwork {
  AppState? get app;

  Timer? _again;

  /// Ends in a row, each soon after its start; when the one running was started; and which start is the latest, so one
  /// overtaken by the person's own ([helperAsked]) lets go of what it started.
  int _ends = 0, _run = 0;
  DateTime? _up;

  /// How many ends in a row before it is said, and how long one runs for the count to begin again.
  static const sayAfter = 3;
  static const stands = Duration(minutes: 5);

  /// The wait after the [ends]th end in a row; a test's own.
  @visibleForTesting
  static Duration Function(int ends) wait = defaultWait;
  @visibleForTesting
  static Duration defaultWait(int ends) => ends > 10 ? const Duration(minutes: 10) : Duration(seconds: (1 << (ends - 1).clamp(0, 6)).clamp(1, 60));

  /// Said where a helper keeps ending, beside the chats and in Settings.
  String get keepsStopping => '{name} keeps stopping on this device. Uplink will keep trying to start it.'.tf({'name': name});

  @override
  bool get troubled => _ends >= sayAfter;

  /// The network is being started (switched on, or the app's own start): whatever start was waiting is off.
  void helperAsked() {
    helperDone();
    _ends = 0;
  }

  /// No more starts: the network is let go of.
  void helperDone() {
    _again?.cancel();
    _again = null;
    _run++;
  }

  /// A start is waited for: the helper ended, and the network is still on.
  bool get helperComing => _again != null;

  /// A helper is running.
  void helperUp() {
    _up = DateTime.now();
    _again = null;
  }

  /// The helper ended, or could not be started again: [start] is asked for after the wait, and answers whether the
  /// start is still wanted as it was asked for ([run] goes on being the latest). Nothing where the network is off.
  void helperEnded(Future<void> Function(bool Function() wanted) start) {
    final up = _up;
    _up = null;
    if (up != null && DateTime.now().difference(up) >= stands) _ends = 0;
    _again?.cancel();
    _again = null;
    if (_switchedOff) return;
    _ends++;
    final run = ++_run;
    bool wanted() => run == _run && !_switchedOff;
    _again = Timer(wait(_ends), () {
      if (wanted()) unawaited(start(wanted));
    });
  }

  /// The person switched the network off, or it never was on: its helper is left ended.
  bool get _switchedOff => app?.choice('inbox_on_$id', '') == 'off';

  // --- a sign-out the helper did not hear ----------------------------------------------------------------------------

  /// Signed out of while the helper was not there to hear it: its session is still on this device, and the next start
  /// would sign in with it again. Kept until a helper has taken the sign-out, which a new
  /// sign-in waits for; until then nothing a helper says of the account is taken.
  bool get signOutWaits => app?.choice('inbox_signout_$id', '') == 'waits';
  set signOutWaits(bool yes) {
    if (yes != signOutWaits) app?.set('inbox_signout_$id', yes ? 'waits' : '');
  }

  Future<bool>? _telling;

  /// Tells the helper of the sign-out that waits ([tell]), and lets go of what was kept once more ([letGo]: the helper
  /// may have said something of the account before it was told); whether it was told. Nothing where none waits. Said once
  /// at a time, so that none said late ends a sign-in made since.
  Future<bool> sayOut(Future<void> Function() tell, Future<void> Function() letGo) {
    if (!signOutWaits) return Future.value(true);
    return _telling ??= _sayOut(tell, letGo).whenComplete(() => _telling = null);
  }

  Future<bool> _sayOut(Future<void> Function() tell, Future<void> Function() letGo) async {
    try {
      await tell();
      await letGo();
      signOutWaits = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Said of a sign-in not begun, the helper still having the session signed out of.
  String get stillSignedIn => 'That took too long. Try again.'.t;
}
