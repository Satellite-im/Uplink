import 'package:flutter/foundation.dart';

import '../reactions.dart' show isEmojiRun;

/// Reactions to messages in a space's or a circle's chat (Matt, 2026-11-20: "add reactions after done to spaces and
/// circles"): who put which emoji on which message, as the room said it.
///
/// Each person's each emoji on a message is on or off, with when that was said, and the newest word wins (so a
/// reaction taken off and put back on, said in any order or said again by the hub's kept packets, ends as it was last
/// left). Said in the room as `react` (`id` the message, `e` the emoji, `on`, `at`), sent apart from other packets where
/// the relay takes reactions (relay/lib/hub.dart toRoomReaction) so that someone who may not post in a read-only space
/// may still react; a device coming in is handed them with the history (`reacts`).
///
/// Since 2026-12-11 each is signed by whoever said it (lib/voice/space_seals.dart; Matt: "start on the per-message
/// author signatures"), its seal kept with it, so that any device can hand it on in a history answer and whoever gets it
/// can tell it is theirs: in a map of its own beside the reactions (`rs`), since 0.13.61 reads each as `[on, at]` and
/// nothing more.
@immutable
class ReactionSay {
  const ReactionSay({required this.on, required this.at, this.seal});
  final bool on;
  final int at;

  /// Its sayer's seal over it (SpaceSeals.reactionBytes); null where it came unsigned.
  final String? seal;
}

/// One emoji on one message, as drawn: how many put it there, whether this person did, and who.
typedef ReactionTally = ({String emoji, int count, bool mine, List<String> who});

/// Every reaction one space's chat has heard, held by its HangoutRoom: takes what is said, and counts it for drawing.
class SpaceReactions {
  /// By message id, then person, then emoji.
  final Map<String, Map<String, Map<String, ReactionSay>>> _all = {};

  /// At most this many messages' reactions are kept, the newest said first.
  static const messagesKept = 400;

  /// At most this many kinds of emoji on one message from one person.
  static const perPerson = 20;

  bool get isEmpty => _all.isEmpty;

  /// Takes [person]'s word that [emoji] is [on] [message] at [at], with their [seal] where it came signed; true where it
  /// changed anything.
  bool take(String message, String person, String emoji, {required bool on, required int at, String? seal}) {
    if (message.isEmpty || person.isEmpty || !isEmojiRun(emoji, max: 12)) return false;
    final byPerson = _all.putIfAbsent(message, () => {});
    final mine = byPerson.putIfAbsent(person, () => {});
    final had = mine[emoji];
    // The same word come again signed, where it was held unsigned: its seal kept, nothing else changed.
    if (had != null && had.at == at && had.on == on && had.seal == null && seal != null) mine[emoji] = ReactionSay(on: on, at: at, seal: seal);
    if (had != null && had.at >= at) return false;
    // Over the limit a new emoji is refused; one already there can still be changed.
    if (had == null && mine.length >= perPerson && on) return false;
    mine[emoji] = ReactionSay(on: on, at: at, seal: seal);
    // Most recently touched last, so the oldest go first.
    _all.remove(message);
    _all[message] = byPerson;
    while (_all.length > messagesKept) {
      _all.remove(_all.keys.first);
    }
    return had?.on != on;
  }

  /// [person]'s seal on what they said of [emoji] on [message] at [at], where that is still what is held (this device's
  /// own, signed after it was taken).
  void sealOn(String message, String person, String emoji, int at, String seal) {
    final had = _all[message]?[person]?[emoji];
    if (had != null && had.at == at) _all[message]![person]![emoji] = ReactionSay(on: had.on, at: at, seal: seal);
  }

  /// When [person] last said anything of [emoji] on [message]; null where never.
  int? atOf(String message, String person, String emoji) => _all[message]?[person]?[emoji]?.at;

  /// Whether [person]'s word on [emoji] on [message] at [at] is held already, and with a seal where [sealed]: one heard
  /// again (the relay hands its kept packets over at each coming, a history answer every reaction) is not checked again.
  bool holds(String message, String person, String emoji, int at, {required bool sealed}) {
    final had = _all[message]?[person]?[emoji];
    return had != null && (had.at > at || (had.at == at && (!sealed || had.seal != null)));
  }

  /// Whether [person] has [emoji] on [message] now.
  bool has(String message, String person, String emoji) => _all[message]?[person]?[emoji]?.on ?? false;

  /// [message]'s reactions, in the order they were first put there, with [me]'s marked. [same] tells whether two ids are
  /// one person (a phone and its computer).
  List<ReactionTally> of(String message, String me, {bool Function(String a, String b)? same}) {
    final byPerson = _all[message];
    if (byPerson == null) return const [];
    final first = <String, int>{};
    final who = <String, List<String>>{};
    for (final p in byPerson.entries) {
      for (final e in p.value.entries) {
        if (!e.value.on) continue;
        final at = first[e.key];
        if (at == null || e.value.at < at) first[e.key] = e.value.at;
        (who[e.key] ??= []).add(p.key);
      }
    }
    final order = first.keys.toList()..sort((a, b) => first[a]!.compareTo(first[b]!));
    return [
      for (final e in order) (emoji: e, count: who[e]!.length, mine: who[e]!.any((id) => id == me || (same?.call(id, me) ?? false)), who: who[e]!),
    ];
  }

  /// What [ids]' reactions are, as a `reacts` answer and the device's store carry them: message, person, emoji, then
  /// `[on ? 1 : 0, at]`. [only]: whose of them, by the person and the seal held (a history answer hands on only what its
  /// sayer signed, and this device's own person's).
  Map<String, Object> toJson([Iterable<String>? ids, bool Function(String person, String? seal)? only]) {
    final out = <String, Object>{};
    for (final m in _all.entries) {
      if (ids != null && !ids.contains(m.key)) continue;
      final people = <String, Object>{};
      for (final p in m.value.entries) {
        final said = {
          for (final e in p.value.entries)
            if (only == null || only(p.key, e.value.seal)) e.key: [e.value.on ? 1 : 0, e.value.at],
        };
        if (said.isNotEmpty) people[p.key] = said;
      }
      if (people.isNotEmpty) out[m.key] = people;
    }
    return out;
  }

  /// The seals on the reactions in [said] ([toJson]'s, or a part of them that goes in one packet), in its shape (`rs`):
  /// message, person, emoji, then the seal. On all there are where it is null.
  Map<String, Object> sealsJson([Map<String, Object>? said]) {
    final out = <String, Object>{};
    for (final m in _all.entries) {
      final ofMessage = said?[m.key];
      if (said != null && ofMessage is! Map) continue;
      final people = <String, Object>{};
      for (final p in m.value.entries) {
        if (ofMessage is Map && !ofMessage.containsKey(p.key)) continue;
        final sealed = {for (final e in p.value.entries) if (e.value.seal != null) e.key: e.value.seal!};
        if (sealed.isNotEmpty) people[p.key] = sealed;
      }
      if (people.isNotEmpty) out[m.key] = people;
    }
    return out;
  }

  /// Each reaction [j] says, as [toJson] writes them, with its seal from [seals] ([sealsJson]'s shape) where there is
  /// one: no more than would be kept.
  static Iterable<({String message, String person, String emoji, bool on, int at, String? seal})> said(Object? j, [Object? seals]) sync* {
    if (j is! Map) return;
    for (final m in j.entries.take(messagesKept)) {
      if (m.key is! String || m.value is! Map) continue;
      final sm = seals is Map ? seals[m.key] : null;
      for (final p in (m.value as Map).entries) {
        if (p.key is! String || p.value is! Map) continue;
        final sp = sm is Map ? sm[p.key] : null;
        for (final e in (p.value as Map).entries.take(perPerson)) {
          final v = e.value, seal = sp is Map ? sp[e.key] : null;
          if (e.key is! String || v is! List || v.length != 2 || v[1] is! int) continue;
          yield (message: m.key as String, person: p.key as String, emoji: e.key as String, on: v[0] == 1, at: v[1] as int, seal: seal is String ? seal : null);
        }
      }
    }
  }

  /// Takes everything [j] says, with the [seals] ([sealsJson]'s shape) kept beside it; true where anything changed.
  /// [may] says whose words are taken.
  bool takeAll(Object? j, {bool Function(String person)? may, Object? seals}) {
    var any = false;
    for (final r in said(j, seals)) {
      if (!(may?.call(r.person) ?? true)) continue;
      any = take(r.message, r.person, r.emoji, on: r.on, at: r.at, seal: r.seal) || any;
    }
    return any;
  }
}
