/// The order of the list of conversations (lib/ui/conversations.dart), whatever each row is: a conversation of texts,
/// another network's chat, a space.
///
/// **One order, made in one place.** Pinned ones first. Then, among the pinned and among the rest alike, what is
/// brought up before what is not, and the newest message first throughout (Matt, 2026-11-24: "sort unread messages at
/// the top in the app, new messages should come first (before unreads)"). A row is brought up while something in it is
/// unread and it is not muted.
///
/// **Reading a conversation here does not move it** (Matt, 2026-11-26: "clicking a message to read it shoots it down
/// the list if it's old which is un desirable"). An old unread conversation stands near the top; read, it used to fall
/// to where its date puts it, far down, as it was pressed: the row under the finger went, and every row under it moved
/// up one. Now a row that was up and is read **by something done to it in this list** (pressed open, Mark as read,
/// Mark all read: [ListHold.readHere]) is held where it is. Nothing moves but for a message that comes or goes, which
/// takes its conversation to the top as it does everywhere.
///
/// **What was read anywhere else goes straight to its place** (Matt, 2026-12-02: "on some devices read messages that
/// were sent days ago remain on the top"). Every row that went from unread to read used to be held, whoever read it,
/// for as long as the app was in front: a conversation read on the phone was held at the top of a computer's list, and
/// a Mac left in front with its screen locked is in front for days. Only a hand in this list holds a row now.
///
/// **A hold ends by itself.** The list is put straight when it is looked away from (the app or its window left,
/// another tab or a search opened, the list pulled down to read it again), and once it has been left alone for
/// [ListHold.keepFor]: no row stands out of its place for longer than that after the list was last touched. So it
/// never moves under a hand, and it is never left wrong.
library;

/// One row as the order sees it.
class ListEntry {
  const ListEntry({required this.row, required this.key, required this.at, this.unread = false, this.pinned = false});

  /// What is drawn: a conversation, another network's chat, a space.
  final Object row;

  /// The row's own name, the same for as long as it is in the list: `t:<thread>` for a conversation of texts,
  /// `n:<network>:<id>` for another network's chat, `s:<room>` for a space.
  final String key;

  /// When its newest message was written.
  final DateTime at;

  /// Something in it is unread and it is not muted: what brings a row up.
  final bool unread;
  final bool pinned;

  static String textKey(int thread) => 't:$thread';
  static String chatKey(String network, String id) => 'n:$network:$id';
  static String spaceKey(String room) => 's:$room';
}

/// [entries] in the order the list shows them: the pinned first, and in each part what is brought up (unread, or
/// [held] there) before the rest, the newest first throughout. Two written at the same moment stand by their keys, so
/// the same rows are in the same order however they arrived.
List<ListEntry> arranged(Iterable<ListEntry> entries, {Set<String> held = const {}}) {
  int part(ListEntry e) => (e.pinned ? 0 : 2) + (e.unread || held.contains(e.key) ? 0 : 1);
  return entries.toList()
    ..sort((a, b) {
      final byPart = part(a).compareTo(part(b));
      if (byPart != 0) return byPart;
      final byDate = b.at.compareTo(a.at);
      return byDate != 0 ? byDate : a.key.compareTo(b.key);
    });
}

/// The rows held where they are though they have been read: each was up (unread) when the list last showed it, was
/// read by something done to it here ([readHere]), and is read now. [follow] is asked as the list is drawn; [settle]
/// lets them all go to where their dates put them, and so does the list being left alone for [keepFor].
class ListHold {
  ListHold({this.keepFor = const Duration(minutes: 2), this.noteFor = const Duration(seconds: 30)});

  /// How long after the list was last touched ([touch], [readHere]) the rows held are let go.
  final Duration keepFor;

  /// How long a row said to be read here ([readHere]) is waited for to come back read: the phone, or the network,
  /// answers a moment after the press. One that is read later than this was read by something else.
  final Duration noteFor;

  /// What time it is: the device's clock, but for a test of how long a row is held.
  static DateTime Function() clock = DateTime.now;

  final Set<String> _held = {};

  /// The rows that were up the last time the list was drawn.
  final Set<String> _up = {};

  /// The rows something was done to here that reads them, each with when.
  final Map<String, DateTime> _noted = {};

  /// When each row's newest message was written, as the list last showed it.
  final Map<String, DateTime> _at = {};

  /// Rows that took a message while others were held, not brought up by it (the conversation open beside the list,
  /// one's own message sent): up with the held ones, by their dates, until the hold ends. Else a held row read an hour
  /// ago stood over a conversation that had just taken a new message (Matt, 2026-12-07: "new messages from users in
  /// uplink are not getting sorted above old messages from other platforms").
  final Set<String> _risen = {};

  /// When the list was last touched.
  DateTime? _touched;

  /// Whether the list is being looked at. While it is not, nothing new is held: a conversation opened from a
  /// notification with this list put away goes straight to its place.
  bool watching = true;

  /// The rows held up now.
  Set<String> get held => _held;

  /// The row [key] is being read by something done to it in this list (pressed open, marked read): where it is up, it
  /// is held once it comes back read. Nothing is held for a row not said here: one read on another device, or by the
  /// conversation open beside the list taking a new message, goes to its place.
  void readHere(String key, [DateTime? now]) {
    now ??= clock();
    _noted[key] = now;
    _touched = now;
  }

  /// The list was touched (a finger down, a wheel turned, the pointer moved over it): what is held stays for
  /// [keepFor] from now.
  void touch([DateTime? now]) => _touched = now ?? clock();

  /// A finger came down on the list, or went up: while any is down nothing held is let go, however long it stays, and
  /// [keepFor] runs from when the last one goes up.
  void down([DateTime? now]) {
    _fingers++;
    touch(now);
  }

  void up([DateTime? now]) {
    if (_fingers > 0) _fingers--;
    touch(now);
  }

  /// Whether a finger is on the list now.
  bool get touching => _fingers > 0;
  int _fingers = 0;

  /// When the rows held are let go if the list is not touched again; null while none is held.
  DateTime? get due => _held.isEmpty ? null : (_touched ?? DateTime.fromMillisecondsSinceEpoch(0)).add(keepFor);

  /// Notes [entries], the rows the list is about to show, and answers with the keys of those held up: every one that
  /// was up, was read here and is read now, until [settle] or [due]. One that is unread again is up by itself and is
  /// held no longer; one that is no longer in the list is forgotten.
  Set<String> follow(Iterable<ListEntry> entries, [DateTime? now]) {
    final at = now ?? clock();
    _noted.removeWhere((_, noted) => at.difference(noted) > noteFor);
    // Left alone for long enough: everything held goes to its place at once, in one move.
    final until = due;
    if (until != null && !touching && !at.isBefore(until)) _held.clear();
    final seen = <String>{};
    final up = <String>{};
    for (final e in entries) {
      seen.add(e.key);
      if (e.unread) {
        _held.remove(e.key);
        up.add(e.key);
      } else if (_held.contains(e.key)) {
        up.add(e.key);
      } else if (watching && _up.contains(e.key) && _noted.containsKey(e.key)) {
        _held.add(e.key);
        _noted.remove(e.key);
        up.add(e.key);
      }
    }
    _held.removeWhere((k) => !seen.contains(k));
    if (_held.isEmpty) {
      _risen.clear();
    } else {
      for (final e in entries) {
        final was = _at[e.key];
        if (!e.unread && !_held.contains(e.key) && was != null && e.at.isAfter(was)) _risen.add(e.key);
      }
      _risen.removeWhere((k) => !seen.contains(k) || _held.contains(k));
    }
    _at
      ..clear()
      ..addAll({for (final e in entries) e.key: e.at});
    _up
      ..clear()
      ..addAll(up);
    return _risen.isEmpty ? _held : {..._held, ..._risen};
  }

  /// The list was looked away from: every row goes to where its date puts it. True where any was held.
  bool settle() {
    final any = _held.isNotEmpty;
    _held.clear();
    _risen.clear();
    _up.clear();
    _noted.clear();
    return any;
  }
}
