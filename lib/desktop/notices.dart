import 'dart:async';

import '../app_lock/app_lock.dart';
import '../app_state.dart';
import '../island_notice.dart';
import '../l10n/words.dart';
import '../message_format.dart';
import '../platform_info.dart';
import '../sms.dart';
import '../sounds.dart';
import '../standalone/chat_notice.dart';
import '../ui/shell.dart' show AppShellState;
import 'platform.dart';

/// A Mac's own notifications (Matt, 2026-12-07: "I don't see stuff like "new message from tintin" with a message
/// preview or anything I'd like to have better notifications in the app they're all hid behind "someone has sent you a
/// message""). The Mac app said a message had come with its sound and the number on its dock icon, and nothing more:
/// who wrote and what was only in the window, and with the window behind another, or put away, in nobody's sight.
///
/// Now Notification Center says it (macos/Runner/DeskChannels.swift `DeskNotices`): the name of whoever wrote over
/// their words, one notification per conversation, a newer message taking the older one's place.
///
/// - **A friend by username** ([friend]), where their conversations are this Mac's own: a Mac of its own
///   (lib/standalone/standalone.dart) and one paired with a phone that has handed over (lib/desktop/own_calls.dart).
///   What it says is what an Android phone's notification says ([ChatNotice]): every line still unread, the newest
///   [mostLines]. And the app's own message sound, which a friend's message never played on a computer.
/// - **A text on the paired phone** ([text]), as the phone tells of it (lib/desktop/remote.dart): the conversation's
///   name over its newest line. Its sound is played there already.
///
/// Never while the app is in front (macOS's side sees to that: the message is on the screen), never for a
/// conversation that is muted or already read (its callers see to that), and "New message" in place of the words
/// where previews are off (Settings › Notifications) or the app's own lock is over it (GMFB-46). Pressed, the app
/// comes forward and the conversation opens. Read, here or on another of the account's devices, it is taken away.
///
/// Windows and Linux show none yet: there a friend's message plays the app's sound, as a text's does, and that is
/// all. Nor do the networks (Signal, Telegram and the rest) or mentions in spaces say anything on a computer yet
/// (lib/inbox/alerts.dart is the phone's).
class DeskNotices {
  DeskNotices({required this.show, required this.clear, required this.words, this.sound, this.open, DateTime Function()? now}) : _clock = now ?? DateTime.now;

  /// This Mac's, once started ([start]); null on a computer that shows none.
  static DeskNotices? instance;

  /// Shows [title] over [body] under [key], in place of what was shown under it; and takes it away.
  final Future<bool> Function(String key, {required String title, required String body}) show;
  final Future<void> Function(String key) clear;

  /// Whether a notification says the message's words now, or only that there is one.
  final bool Function() words;

  /// The app's own message sound.
  final void Function()? sound;

  /// The least between two of them: friends who wrote while the app was closed are all told of as it opens, and each
  /// conversation's sound over the last one's was a clatter.
  static const soundEvery = Duration(seconds: 2);
  final DateTime Function() _clock;
  DateTime? _sounded;

  /// Opens a conversation by its thread: a notification of it was pressed.
  final void Function(int thread)? open;

  /// The most lines of a conversation one notification says: a banner has room for about that many.
  static const mostLines = 4;

  /// What is said where the words are not, in the language the app is drawn in.
  static String get hidden => 'New message'.t;

  /// Starts this computer's notifications: friends' are told here from now on ([ChatNotice.onComputer]). On a Mac,
  /// macOS is asked (the first time) whether the app may show any, and one pressed opens its conversation, the one
  /// the app was opened by pressing included. On Windows and Linux nothing is shown: the sound alone.
  static void start(AppState app) {
    final mac = PlatformInfo.isMacOS;
    final notices = DeskNotices(
      show: mac ? MacPlatform.notice : (key, {required title, required body}) async => false,
      clear: mac ? MacPlatform.noticeClear : (key) async {},
      words: () => app.flag('notif_preview') && !AppLock.instance.locked,
      sound: () => Sounds.instance.play(UiSound.messageIn),
      open: openInShell,
    );
    use(notices);
    if (!mac) return;
    unawaited(MacPlatform.noticesReady(notices.pressed).then((key) {
      if (key != null) notices.pressed(key);
    }).catchError((_) {
      // A copy with no notifications of its own (run from the build folder): the sound alone.
    }));
  }

  /// [notices] as this computer's own, told of friends' messages; null for none (a test puts back what it changed).
  static void use(DeskNotices? notices) {
    instance = notices;
    ChatNotice.onComputer = notices?.friend;
    ChatNotice.offComputer = notices?.read;
  }

  /// The key a conversation's notification is shown under, and the conversation a key is of (null for any other).
  static String keyOf(int thread) => 'chat:$thread';
  static int? threadOf(String key) => key.startsWith('chat:') ? int.tryParse(key.substring('chat:'.length)) : null;

  /// A friend by username wrote ([ChatNotice.of]'s map): the app's own sound, and their name over their unread lines.
  void friend(Map<String, Object?> notice) {
    final thread = (notice['thread'] as num?)?.toInt();
    if (thread == null) return;
    final at = _clock();
    if (_sounded == null || at.difference(_sounded!).abs() >= soundEvery) {
      _sounded = at;
      sound?.call();
    }
    final said = [for (final l in (notice['lines'] as List?) ?? const []) if (l is Map) '${l['body'] ?? ''}'];
    if (said.isEmpty) said.add('${notice['body'] ?? ''}');
    _show(keyOf(thread), '${notice['who'] ?? ''}', bodyOf(said));
  }

  /// A text came in on the paired phone, in the conversation [c]: its name over its newest line.
  void text(Conversation c) => _show(keyOf(c.id), c.title, bodyOf([c.snippet]), people: c.people);

  /// The conversation was read: its notification goes.
  void read(int thread) => unawaited(clear(keyOf(thread)).catchError((_) {}));

  /// Nothing of the computer's own that fails here reaches the message that came. With the app in front, where the
  /// computer shows no notification, the island at the sidebar's foot says it (lib/ui/profile_island.dart): who wrote
  /// and the newest of those lines, with the face of whoever is in the conversation ([people], where it is known
  /// here).
  void _show(String key, String title, String body, {List<Person>? people}) {
    final thread = threadOf(key);
    if (thread != null) IslandNotices.say(thread, title, body.split('\n').last, people: people);
    unawaited(show(key, title: title, body: body).then((_) {}).catchError((_) {}));
  }

  /// What a notification says for [lines], oldest first: the newest [mostLines] of them without their formatting
  /// marks, one to a line; [hidden] where the words are not to be said, or there are none to say (a picture alone).
  String bodyOf(List<String> lines) {
    if (!words()) return hidden;
    final shown = lines.length > mostLines ? lines.sublist(lines.length - mostLines) : lines;
    final said = [for (final l in shown) MessageFormat.plain(l).trim()].where((l) => l.isNotEmpty).join('\n');
    return said.isEmpty ? hidden : said;
  }

  /// A notification was pressed: its conversation is opened.
  void pressed(String key) {
    final thread = threadOf(key);
    if (thread != null) open?.call(thread);
  }

  /// Opens [thread] in the app's frame (lib/ui/shell.dart), as soon as there is one: pressed as the app opens, the
  /// frame is a moment away, behind the splash.
  static Future<void> openInShell(int thread) async {
    for (var tries = 0; AppShellState.live == null && tries < 150; tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final shell = AppShellState.live;
    if (shell == null || !shell.mounted) return;
    try {
      final people = await Sms.instance.people(thread);
      if (!shell.mounted) return;
      shell.home();
      shell.openThread(thread, people);
    } catch (_) {
      // A conversation that is no more (deleted since): the app is in front, on whatever it was showing.
    }
  }
}
