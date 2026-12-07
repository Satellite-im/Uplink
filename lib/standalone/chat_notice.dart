import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../dm_reply.dart' show dmReplyShown;
import '../friends/file_card.dart';
import '../reactions.dart' show reactionSnippet;
import '../souls/souls_send.dart' show SoulsCard;
import '../wallet/pay_card.dart' show walletPreview;
import 'chats.dart';

/// A friend's notification: what it says, and when it is said (Matt, 2026-12-07: "I don't see stuff like "new message
/// from tintin" with a message preview or anything I'd like to have better notifications in the app").
///
/// Friends by username are kept in Dart ([UsernameChats]) wherever the app runs, so what their notification says is
/// worked out here once and said by whatever the device has: an Android phone's own notification (android
/// Notifier.chat, told by `notifyChat`: lib/standalone/overlay.dart), a Mac's (lib/desktop/notices.dart, for a Mac
/// with friends of its own, paired or not).
class ChatNotice {
  ChatNotice(this.chats, {required this.say});

  /// The conversations it speaks for.
  final UsernameChats chats;

  /// Says a notification on this device: [of]'s map.
  final void Function(Map<String, Object?> notice) say;

  /// A computer's own notifications, where it has them (a Mac's: lib/desktop/notices.dart): what says a friend's
  /// notification there, and what takes it away once the conversation is read. Null on a phone, whose own side says
  /// them, and on a computer that has none.
  static void Function(Map<String, Object?> notice)? onComputer;
  static void Function(int thread)? offComputer;

  /// How long a friend's message waits for another before the conversation's notification is said ([soon]), and the
  /// longest the first of a run of them waits. Nothing: said at once (a test's).
  @visibleForTesting
  static Duration after = const Duration(milliseconds: 300);
  @visibleForTesting
  static Duration most = const Duration(milliseconds: 1200);

  /// As the app has them, for a test to put back.
  @visibleForTesting
  static void resetTiming() {
    after = const Duration(milliseconds: 300);
    most = const Duration(milliseconds: 1200);
  }

  /// The most of a friend's unread messages one notification lists, as a text's does (android Notifier.MOST_LINES).
  static const lines = 8;

  /// Conversations with a notification about to be said: what says it, and since when it has been waiting.
  final _waiting = <int, ({Timer timer, DateTime since})>{};

  /// [t]'s notification, said a moment from now and once for everything that comes in that moment. What the relay
  /// held for a closed phone is handed over all at once (android HubPeek.kt starts the app to take it): said message
  /// by message, the phone rang for each one, and Android lets an app change a notification only so many times a
  /// second and drops the rest, the newest among them, so the notification stopped short of the last lines. One
  /// message alone is said [after] after it came; a run of them, that long after its last, and never more than [most]
  /// after its first.
  void soon(ChatThread t, String body) {
    if (after == Duration.zero) return _now(t, body);
    final had = _waiting[t.id];
    had?.timer.cancel();
    final since = had?.since ?? DateTime.now();
    final left = most - DateTime.now().difference(since);
    final wait = left < after ? (left.isNegative ? Duration.zero : left) : after;
    _waiting[t.id] = (
      timer: Timer(wait, () {
        _waiting.remove(t.id);
        _now(t, body);
      }),
      since: since,
    );
  }

  /// Says [t]'s notification, where it is still kept, still unread and not muted: read or deleted while it waited,
  /// there is nothing to say.
  void _now(ChatThread t, String body) {
    if (!identical(chats.threads[t.id], t) || t.muted || !t.unread) return;
    say(of(t, body));
  }

  /// [body] as a notification says it, which is how the conversation's line in the list does (lib/ui/
  /// conversations.dart): a reply by its answer, a reaction as "Reacted ❤️ to “…”", a card of files, souls or a payment
  /// by its own words without the line that is for the app. Formatting marks are taken off where it is shown.
  static String words(String body) {
    final shown = dmReplyShown(body);
    return reactionSnippet(shown) ?? FileCard.preview(walletPreview(SoulsCard.preview(shown)));
  }

  /// What a notification of [t] says once [body] has come into it: the friend's name, each message of theirs that is
  /// still unread as a line with when it was written (oldest first, the newest [lines]: a second message used to take
  /// the first one's place), how many are unread in all, and their own picture where they have one. `body` is what
  /// has just come, for where no line is unread.
  Map<String, Object?> of(ChatThread t, String body) {
    final unread = [for (final r in t.rows) if (!r.out && r.notice == null && r.at > t.readAt) r];
    final shown = unread.length > lines ? unread.sublist(unread.length - lines) : unread;
    Uint8List? picture;
    try {
      final kept = chats.buddyAt(t.address)?.picture ?? '';
      if (kept.isNotEmpty) picture = base64Decode(kept);
    } catch (_) {
      // A picture that can't be read: their letter.
    }
    return {
      'thread': t.id,
      'who': chats.person(t.address)['name'] as String? ?? t.address,
      'body': words(body),
      'lines': [for (final r in shown) {'body': words(r.body), 'at': r.at}],
      'unread': unread.length,
      'picture': ?picture,
    };
  }
}
