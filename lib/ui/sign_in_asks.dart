import 'dart:async';

import 'package:flutter/widgets.dart';

import '../account/account.dart';
import '../art/lucide.g.dart';
import '../l10n/words.dart';
import 'common.dart';

/// A new device asking to sign in to this account with its password, put to the person on a device already signed in
/// (docs/DEVICE_APPROVAL.md; Matt, 2026-12-11: "Device approval", after the extension's audit found that a password
/// alone, guessed or known, joined an account as a new device). The relay tells the account's connected devices only
/// once the asker gave the right password ([Account.asks]); each is raised here once, over whatever is on the screen,
/// with who is asking as it described itself, when, and the code its own screen shows. Put away unanswered, it stays
/// under Settings › Me until it is answered or ten minutes have passed.
class SignInAsks {
  SignInAsks._();
  static GlobalKey<NavigatorState>? _navigator;
  static bool _listening = false;
  static bool _open = false;
  static final Set<String> _raised = {};

  /// The navigator the sheet is raised on, from here on (a computer's app hands over its own as it mounts).
  static void navigateWith(GlobalKey<NavigatorState> navigator) => _navigator = navigator;

  static void attach([GlobalKey<NavigatorState>? navigator]) {
    if (navigator != null) _navigator = navigator;
    if (_listening) return;
    _listening = true;
    Account.instance.addListener(_changed);
    _changed();
  }

  static void _changed() => unawaited(_raise());

  /// Raises the next sign-in not raised yet, one at a time.
  static Future<void> _raise() async {
    if (_open) return;
    final ask = Account.instance.asks.where((a) => !_raised.contains(a.req)).firstOrNull;
    final context = _navigator?.currentContext;
    if (ask == null || context == null || !context.mounted) return;
    _raised.add(ask.req);
    _open = true;
    try {
      await showSignInAsk(context, ask);
    } finally {
      _open = false;
    }
    _changed();
  }
}

/// The asking device as it described itself: its name and what it is, or that it gave neither. Nothing vouches for
/// these words; they are the asker's own.
String signInAskDevice(SignInAsk ask) {
  final what = switch (ask.platform) {
    'android' => 'Android',
    'ios' => 'iPhone',
    'macos' => 'Mac',
    'windows' => 'Windows',
    'linux' => 'Linux',
    'web' => 'a browser'.t,
    'extension' => 'a browser extension'.t,
    _ => '',
  };
  if (ask.name.isEmpty && what.isEmpty) return 'A device that gave no name'.t;
  if (ask.name.isEmpty) return what;
  return what.isEmpty ? ask.name : '${ask.name} · $what';
}

/// When it was asked, as a clock's time on this device (14:05): a request is at most ten minutes old.
String signInAskTime(DateTime at) => '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// A day and a clock's time on this device (2026-12-14 14:05): when a sign-in with nobody to approve it is let in.
String signInAskDay(DateTime at) => '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')} ${signInAskTime(at)}';

/// The sheet for one sign-in: who asks, when, the code to compare, and Approve or Refuse.
Future<void> showSignInAsk(BuildContext context, SignInAsk ask) {
  Future<void> answer(bool ok) async {
    try {
      await Account.instance.answerAsk(ask, ok);
      if (context.mounted) toast(context, ok ? 'Approved. That device is signing in.'.t : 'Refused. If that wasn\'t you, change your password.'.t);
    } on AccountError catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  return showChoices(
    context,
    title: 'Someone typed your password and is signing in to your account on a new device: {device}, at {time}. Approve only if this is you, right now, and that device shows the code {code}. Approving gives it your whole account: your messages, your friends and your wallet.'
            .tf({'device': signInAskDevice(ask), 'time': ask.until == null ? signInAskTime(ask.at) : signInAskDay(ask.at), 'code': ask.code}) +
        // Nobody on the account's list could be asked: unanswered, the password lets it in after its days.
        (ask.until == null ? '' : ' ${'If nobody refuses, it is let in on {day}.'.tf({'day': signInAskDay(ask.until!)})}'),
    choices: [
      Choice('Approve', Lucide.check, () => unawaited(answer(true)), hint: 'It is me, and the code matches'.t),
      Choice('Refuse', Lucide.x, () => unawaited(answer(false)), danger: true, hint: 'It isn\'t me'.t),
    ],
  );
}
