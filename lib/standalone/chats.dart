import '../dm_reply.dart';
import '../l10n/words.dart';
import '../notes_to_self.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../friends/buddies.dart';
import '../friends/friends.dart';
import '../net/crypto.dart';
import '../sms.dart';

/// Conversations with friends by username (Matt, 2026-11-15: "roll a version of the app that works without sms", then
/// "Yes, Android next": an iPhone and an Android phone texting each other). Kept here in Dart, since no store of the
/// phone's has room for someone with no number: on an iPhone of its own as all its conversations
/// (StandaloneCalls), and on an Android phone beside its texts (OverlayCalls).
///
/// Each friend is a conversation addressed `@username` ([addressOf]); [Friends] carries what is written by the routes
/// as it does for a phone-number friend, and keeps it here (`netTextOut`, `netTextIn`). Ids are made from [base] up,
/// so a phone's own conversations and rows, numbered from 1, never meet them.
class UsernameChats {
  UsernameChats({this.base = 0, required this.save, required this.buddies, this.onRead, this.photos = false, this.notes});

  /// Whether Notes to self (GMFB-88) are kept here now: on a device with an Uplink account, which is what keeps them
  /// and copies them to its other devices. None given (a test's store), never.
  final bool Function()? notes;

  /// Where this store's conversation and row ids start: 0 on an iPhone, which has no others; high on a phone.
  final int base;

  /// Called after every change: the owner writes [toJson] where it keeps things.
  final void Function() save;

  /// The friends by username, as they are kept now.
  final List<Buddy> Function() buddies;

  /// Whether a friend's own picture, from their profile, is their face in a conversation ([person]): on an iPhone or
  /// iPad of its own, which has no contacts' photos to give. Drawn from the friend kept here (lib/ui/common.dart), never
  /// asked of a phone.
  final bool photos;

  /// How a person's photo names a friend's own picture: this, then the friend's id.
  static const photoPrefix = 'friend:';

  /// Every conversation kept here, by its id.
  final Map<int, ChatThread> threads = {};

  /// The id the next row gets: one counter for every thread, so a row's id alone finds it.
  late int _nextRow = base + 1;

  /// Told when a conversation is read on this device, with what it is now read up to ([ChatThread.readAt]): the
  /// account's other devices are told in turn (Friends.noteRead). Never for a mark that came from one of them.
  final void Function(String address, int at)? onRead;

  /// The thread open on the screen in front of the person (the conversation's page sets it only while the app is in
  /// front: lib/ui/thread.dart): what comes into it is read as it comes.
  int open = -1;

  /// A friend's address here is their username with an @ before it, which no phone number has.
  static String addressOf(String username) => '@$username';
  static bool isUsername(String address) => address.startsWith('@');

  /// Takes what [toJson] wrote, in place of whatever is held.
  void load(Map j) {
    threads.clear();
    _nextRow = (j['next'] as num?)?.toInt() ?? base + 1;
    for (final t in (j['threads'] as List?) ?? const []) {
      final thread = ChatThread.fromJson(t as Map);
      // Kept by a build from before read marks: a conversation that is read is read up to its newest message.
      if (!thread.unread && thread.readAt == 0) thread.readAt = thread.newest;
      threads[thread.id] = thread;
    }
  }

  Map<String, Object?> toJson() => {'next': _nextRow, 'threads': [for (final t in threads.values) t.toJson()]};

  /// Joins each conversation kept under `@name@relay` into `@name`'s where the friend is kept as plain `name` now and
  /// nobody as `name@relay` (Matt, 2026-12-06, as Uplink's official relays became one network and friends there lost
  /// the relay after their name: "also make sure all old messages and stuff still load and history and whatnot"). A
  /// friend labelled by their relay for a while wrote into a conversation of that name, and their history before it is
  /// under the plain one: both are one conversation again, every message kept, in the order written. True where any
  /// was joined.
  bool joinRelabelled() {
    final plain = {for (final b in buddies()) if (!b.username.contains('@')) b.username.toLowerCase()};
    final labelled = {for (final b in buddies()) if (b.username.contains('@')) b.username.toLowerCase()};
    var joined = false;
    for (final t in threads.values.toList()) {
      if (!isUsername(t.address)) continue;
      final name = t.address.substring(1).toLowerCase();
      final at = name.indexOf('@');
      if (at <= 0 || labelled.contains(name) || !plain.contains(name.substring(0, at))) continue;
      final into = threadWith(addressOf(name.substring(0, at)));
      if (identical(into, t)) continue;
      into.rows
        ..addAll(t.rows)
        ..sort((a, b) => a.at.compareTo(b.at));
      into.unread = into.unread || t.unread;
      if (t.readAt > into.readAt) into.readAt = t.readAt;
      into.pinned = into.pinned || t.pinned;
      into.draft ??= t.draft;
      threads.remove(t.id);
      joined = true;
    }
    if (joined) _changed(-1);
    return joined;
  }

  /// Whether a conversation or a row is one of these, not the phone's own: how OverlayCalls decides who answers.
  bool ownsThread(int id) => threads.containsKey(id);
  bool ownsRow(int id) => _threadOfRow(id) != null;

  // --- friends by username ---------------------------------------------------------------------------------------

  /// The friend by username [address] stands for, as [states] has them: of those who said yes under that username, the
  /// newest (Buddies.onePerUsername). Never a request not yet answered, or someone blocked, whatever username it gave:
  /// one could name itself after a friend and give the conversation with them its own name (found in review,
  /// 2026-11-23). Null for anyone else.
  Buddy? buddyAt(String address) {
    if (!isUsername(address)) return null;
    final name = address.substring(1).toLowerCase();
    return Buddies.onePerUsername([for (final b in buddies()) if (b.state == 'yes' && b.username.toLowerCase() == name) b]).firstOrNull;
  }

  /// The friend at [address] in the shape the phone gives a person of a conversation.
  Map<String, Object?> person(String address) {
    // Notes to self (GMFB-88): the app's own name for it.
    if (isNotes(address)) return {'address': address, 'name': 'Notes'.t};
    final b = buddyAt(address);
    return {'address': address, 'name': b?.shown, if (photos && b != null && b.picture.isNotEmpty) 'photo': '$photoPrefix${b.id}'};
  }

  /// Where things stand with each friend, as the phone's encryption record has it: on, and friends. One for each
  /// username, by the install it stands for (the newest: Buddies.onePerUsername), which is where what is written to them
  /// goes (`id`), with the username's other installs that are friends too (`others`), whose words are theirs as well.
  /// Who sent something, and where it goes, is decided by these ids (lib/friends/friends.dart), never by the address
  /// the routes were given for someone: on Android a member of a group can be there as "@anyone" (found in review,
  /// 2026-11-23).
  List<Map<String, Object?>> states() {
    final yes = [for (final b in buddies()) if (b.state == 'yes') b];
    return [
      for (final b in Buddies.onePerUsername(yes))
        {
          'address': addressOf(b.username),
          'state': 'on',
          'friend': 'yes',
          'hasGhost': true,
          'person': person(addressOf(b.username)),
          'id': b.id,
          'others': [for (final o in yes) if (o.id != b.id && o.username.toLowerCase() == b.username.toLowerCase()) o.id],
        },
    ];
  }

  /// The phone's own records (android E2e.list) with any whose address is a username's left out: a number's record
  /// can't be one, and a text from a sender named "@maya" (some networks let a sender name itself) would otherwise
  /// stand for the friend by username with that name.
  static List<Object?> phoneRecords(List<Object?>? list) => [
        for (final s in list ?? const <Object?>[])
          if (s is Map && !isUsername('${s['address'] ?? ''}')) s,
      ];

  /// Those the routes reach, sealed with [keys] (an iPhone's own; android Buddies.peers works it out on a phone):
  /// friends who said yes, and those asked or asking, so a sealed yes can be opened.
  static List<Map<String, Object>> peersOf(List<Buddy> list, NetKeys keys) {
    final out = <Map<String, Object>>[];
    for (final b in list) {
      if (b.state != 'yes' && b.state != 'asked' && b.state != 'invited') continue;
      Uint8List pub;
      try {
        pub = base64Decode(b.key);
      } catch (_) {
        continue;
      }
      if (pub.length != 33 || NetCrypto.idOf(pub) != b.id) continue;
      final pair = NetCrypto.conversationKey(keys, pub);
      if (pair == null) continue;
      out.add({'id': b.id, 'address': b.state == 'yes' ? addressOf(b.username) : '', 'key': NetCrypto.netKey(pair)});
    }
    return out;
  }

  // --- the conversations -----------------------------------------------------------------------------------------

  /// The thread with [address], made where there is none.
  ChatThread threadWith(String address) {
    for (final t in threads.values) {
      if (t.address.toLowerCase() == address.toLowerCase()) return t;
    }
    // An odd id made from the address, stepped by two past any thread already there.
    var id = base + ((address.toLowerCase().hashCode & 0x3fffffff) | 1);
    while (threads.containsKey(id)) {
      id += 2;
    }
    final made = ChatThread(id: id, address: address);
    threads[id] = made;
    return made;
  }

  ChatRow? _row(int id) {
    for (final t in threads.values) {
      for (final r in t.rows) {
        if (r.id == id) return r;
      }
    }
    return null;
  }

  ChatThread? _threadOfRow(int id) {
    for (final t in threads.values) {
      if (t.rows.any((r) => r.id == id)) return t;
    }
    return null;
  }

  /// Saves, and tells the screens which conversation changed, as the phone does for its own (-1: the list).
  void _changed(int thread) {
    save();
    Sms.instance.changes.add(thread);
  }

  /// A thread as a row of the conversation list, in the shape the phone's own conversations have.
  Map<String, Object?> conversation(ChatThread t) {
    final last = t.rows.isEmpty ? null : t.rows.last;
    // Never later than now: a friend whose clock runs ahead wrote "tomorrow", and their conversation would stand over
    // everything that is said until then.
    final now = DateTime.now().millisecondsSinceEpoch;
    final at = last?.at ?? t.made;
    return {
      'id': t.id,
      'date': at > now ? now : at,
      'people': [person(t.address)],
      // A reply (GMFB-93) by its answer; notes by their words alone, all of them yours.
      'snippet': last == null ? '' : (last.out && !isNotes(t.address) ? 'You: ${dmReplyShown(last.body)}' : dmReplyShown(last.body)),
      'unread': t.unread,
      'error': last?.state == 'failed',
      'archived': t.archived,
      'pinned': t.pinned,
      'muted': t.muted,
      'blocked': false,
      'draft': t.draft,
      'encrypted': true,
    };
  }

  /// When a thread last had something written in it, or was made: what the list is sorted by.
  int _at(ChatThread t) => t.rows.isEmpty ? t.made : t.rows.last.at;

  /// The conversations shown (those with something in them), newest first.
  /// Notes to self (GMFB-88) are always there, empty or not, pinned to the top when first made (unpinned after if the
  /// person likes).
  List<ChatThread> sorted({bool archived = false}) {
    final keepsNotes = notes?.call() ?? false;
    if (keepsNotes && !threads.values.any((t) => isNotes(t.address))) {
      threadWith(notesAddress).pinned = true;
      save();
    }
    final list = [
      for (final t in threads.values)
        if (t.archived == archived && (t.rows.isNotEmpty || t.draft != null || (keepsNotes && isNotes(t.address)))) t,
    ];
    list.sort((a, b) => _at(b).compareTo(_at(a)));
    return list;
  }

  /// The newest [limit] rows of a thread (all of them at 0), newest first, in the shape of the phone's messages.
  List<Map<String, Object?>> messages(int thread, int limit) {
    final t = threads[thread];
    if (t == null) return const [];
    final rows = limit > 0 && t.rows.length > limit ? t.rows.sublist(t.rows.length - limit) : t.rows;
    return [
      for (final r in rows.reversed)
        {'id': r.id, 'kind': 'sms', 'address': t.address, 'body': r.body, 'date': r.at, 'outgoing': r.out, 'state': r.state, 'encrypted': true, 'via': 'net', 'notice': ?r.notice},
    ];
  }

  /// What friends write, kept here as [Friends] sends and receives it.
  /// [at] where it was written elsewhere (a copy from another device of the account, GMFB-21): put in its place.
  int textOut(String address, String body, {int? at}) {
    final t = threadWith(address);
    final row = ChatRow(id: _nextRow++, body: body, at: at ?? DateTime.now().millisecondsSinceEpoch, out: true, state: 'sending');
    final before = at == null ? -1 : t.rows.indexWhere((r) => r.at > at);
    if (before < 0) {
      t.rows.add(row);
    } else {
      t.rows.insert(before, row);
    }
    t.draft = null;
    // Answered, here or on another device of the account (a copy, [at]): what came before the answer has been read.
    // A conversation answered on the phone used to stay unread on the computer for good.
    t.readTo(row.at);
    _changed(t.id);
    return row.id;
  }

  /// What became of a row from [textOut]: 'sent', 'delivered' or 'failed'.
  void textState(int id, String state) {
    final row = _row(id);
    if (row == null) return;
    row.state = state;
    _changed(_threadOfRow(id)!.id);
  }

  void dropRow(int id) {
    final t = _threadOfRow(id);
    if (t == null) return;
    t.rows.removeWhere((r) => r.id == id);
    _changed(t.id);
  }

  /// A line about a call with [address] (GMFB-28: a missed call, a declined one, no answer). A missed call is unread.
  void callNote(String address, String body, int at, {required bool out}) {
    final t = threadWith(address);
    if (!out) at = _newsAt(t, at);
    t.rows.add(ChatRow(id: _nextRow++, body: body, at: at, out: out, state: out ? 'sent' : 'received', notice: 'call'));
    if (!out) _came(t, at);
    _changed(t.id);
  }

  /// Words from [address], written at [at]. [fresh]: they have just come from the friend, so they are news whatever
  /// their time says ([_newsAt]). Not fresh: a copy passed on by another device of the account (GMFB-21), which is
  /// unread only where it is newer than what the account has read ([ChatThread.readAt]); a copy of something read days
  /// ago on the phone used to arrive on a computer as unread.
  void textIn(String address, String body, int at, {bool fresh = true}) {
    final t = threadWith(address);
    if (fresh) at = _newsAt(t, at);
    // In its place by when it was written: a copy from another device of the account may come late (GMFB-21).
    final row = ChatRow(id: _nextRow++, body: body, at: at, out: false, state: 'received');
    final before = t.rows.indexWhere((r) => r.at > at);
    if (before < 0) {
      t.rows.add(row);
    } else {
      t.rows.insert(before, row);
    }
    _came(t, at);
    _changed(t.id);
  }

  /// When something that has just come from the friend is kept as written: at [at], as they stamped it, or just after
  /// what the account has read where their clock runs behind it. News is never at or before the read mark: said a
  /// minute "before" one's own last message, a friend's answer would arrive read (and unnotified), and stand above the
  /// message it answers. So a conversation is unread exactly where something from the friend is newer than its mark,
  /// on every device, and a mark that comes again or late ([readUpTo]) reads nothing it did not read the first time.
  int _newsAt(ChatThread t, int at) => at <= t.readAt ? t.readAt + 1 : at;

  /// Something from the friend came into [t], written at [at]: read as it comes where the conversation is open in
  /// front of the person (and the account's other devices are told), unread where it is newer than the mark.
  ///
  /// News, which is whatever is newer than the mark, brings an archived conversation back to the list, as a text
  /// brings one back on a phone (Store.setArchived in Messaging.kt, Store.backFromArchive): here nothing did, and a
  /// friend's answer in an archived conversation stayed in the archive unread. What the account has read already (a
  /// copy another device passes on) leaves it where it was put.
  void _came(ChatThread t, int at) {
    if (at > t.readAt) t.archived = false;
    if (t.id == open) {
      if (t.readTo(at)) onRead?.call(t.address, t.readAt);
      return;
    }
    if (at > t.readAt) t.unread = true;
  }

  // --- read marks ---------------------------------------------------------------------------------------------------

  /// What each conversation is read up to: for this account's other devices (Friends.readKind, and with what a
  /// device catching up is handed). One never read is not among them.
  Map<String, int> readMarks() => {
        for (final t in threads.values)
          if (isUsername(t.address) && t.readAt > 0) t.address: t.readAt,
      };

  /// Another device of the account has read the conversation with [address] up to [at]: the mark here moves forward
  /// to it, never back, and the conversation is read where nothing from the friend is newer. True where anything
  /// changed. Only for a conversation held here or a friend of this account: no conversation is made for anyone else.
  bool readUpTo(String address, int at) {
    if (!isUsername(address) || at <= 0) return false;
    ChatThread? t;
    for (final x in threads.values) {
      if (x.address.toLowerCase() == address.toLowerCase()) t = x;
    }
    if (t == null && buddyAt(address) == null) return false;
    t ??= threadWith(address);
    if (!t.readTo(at)) return false;
    _changed(t.id);
    return true;
  }

  // --- a new device's history (GMFB-53) -----------------------------------------------------------------------------

  /// What this device holds of its conversations with friends by username, for another device of the account that has
  /// just been signed in on (Friends.historyKind): each conversation's address and its newest [most] messages, oldest
  /// first. Only conversations with a friend of the account signed in now ([buddyAt]): a plain sign-out keeps the
  /// conversations on a device of its own, and they are never handed to whoever signs in next (review of GMFB-53).
  /// Lines about calls and messages that never went are left out.
  List<({String address, List<PastRow> rows})> history({int most = 300}) => [
        for (final t in threads.values)
          if (isUsername(t.address) && buddyAt(t.address) != null)
            (
              address: t.address,
              rows: [
                for (final r in t.rows.length > most ? t.rows.sublist(t.rows.length - most) : t.rows)
                  if (r.notice == null && r.state != 'failed' && r.state != 'sending' && r.body.isNotEmpty) (t: r.body, at: r.at, o: r.out),
              ],
            ),
      ]..removeWhere((c) => c.rows.isEmpty);

  /// [PastRow]s from `[words, when, 1 where ours]` lists (as [history] is sent); anything else in [j] is passed over.
  static List<PastRow> pastRows(Object? j) => [
        if (j is List)
          for (final r in j)
            if (r is List && r.length >= 3 && r[0] is String && r[1] is num) (t: r[0] as String, at: (r[1] as num).toInt(), o: r[2] == 1 || r[2] == true),
      ];

  /// How close in time two copies of one message can be and still be one: a row is stamped as it is kept, which on a
  /// device from before GMFB-53's fix was a moment before its copy's envelope.
  static const sameMessageWithin = 5000;

  /// Messages of the conversation with [address] that another device of the account holds (its [history]), kept here
  /// in their places by when they were written, each once: one already here (the same words, the same way, within
  /// [sameMessageWithin]) is passed over, so two devices answering, or a copy that came live meanwhile, keep nothing
  /// twice. Only with a friend of this account (no conversation is made for anyone else), and [most] at most. Past
  /// messages, so nothing is made unread. How many were new.
  ///
  /// [readAt], where the device that hands them over says it (a build with read marks): what it has read the
  /// conversation up to, 0 where it never has. The mark here moves forward to it, and what is new here from the
  /// friend is unread where it is newer than the mark: a message that came while this device was closed and has been
  /// read nowhere is unread here too, where it used to arrive read. From a build that says none, nothing is made
  /// unread, as before.
  int keepHistory(String address, List<PastRow> rows, {int most = 300, int? readAt}) {
    if (!isUsername(address) || buddyAt(address) == null) return 0;
    if (rows.isEmpty) {
      if (readAt != null) readUpTo(address, readAt);
      return 0;
    }
    final t = threadWith(address);
    // What is here, by its words and way, each with its times: looked up, not searched for every row.
    final had = <String, List<int>>{};
    for (final r in t.rows) {
      had.putIfAbsent('${r.out ? 1 : 0}${r.body}', () => []).add(r.at);
    }
    final fresh = <ChatRow>[];
    for (final p in rows.take(most)) {
      if (p.t.isEmpty) continue;
      final times = had.putIfAbsent('${p.o ? 1 : 0}${p.t}', () => []);
      if (times.any((at) => (at - p.at).abs() <= sameMessageWithin)) continue;
      times.add(p.at);
      fresh.add(ChatRow(id: _nextRow++, body: p.t, at: p.at, out: p.o, state: p.o ? 'sent' : 'received'));
    }
    final marked = readAt != null && t.readTo(readAt);
    if (fresh.isEmpty) {
      if (marked) _changed(t.id);
      return 0;
    }
    // In their places, once: put together and sorted by time (a stable sort keeps what was here before what came).
    final all = [...t.rows, ...fresh];
    final order = {for (var i = 0; i < all.length; i++) all[i]: i};
    all.sort((x, y) => x.at != y.at ? x.at.compareTo(y.at) : order[x]!.compareTo(order[y]!));
    t.rows
      ..clear()
      ..addAll(all);
    // Said by a build with read marks: what is new from the friend is unread where the account has not read that far.
    // Open in front of the person, it is read as it comes.
    if (readAt != null && fresh.any((r) => !r.out)) {
      _came(t, fresh.where((r) => !r.out).map((r) => r.at).reduce((a, b) => a > b ? a : b));
    }
    _changed(t.id);
    return fresh.length;
  }

  /// What offers [body] to the routes for the friend at [address], true where one took it: [Friends.sendText]. A
  /// test's own, where it has no routes.
  @visibleForTesting
  Future<bool> Function(String address, String body) sendBy = (address, body) => Friends.instance.sendText(address, body);

  /// To a friend by username: by the routes ([Friends.sendText] keeps it here as it goes). Pictures and groups are not
  /// carried this way yet.
  ///
  /// [tries] is more than one where the app may not be reaching its relay as this is asked, though it is about to:
  /// a reply written on a friend's notification with the app out of sight (lib/standalone/overlay.dart). Android cuts
  /// an app off the network seconds after it leaves the screen and lets it back only while it is given a moment's
  /// work (android HubPeek.soon), and an app started with no screen for the reply has not dialled yet. Offered once,
  /// such a reply was taken by no route and kept as not sent, a second before the relay was reached again (seen on
  /// the emulator, 2026-12-07). So it is offered again [every] so often until a route takes it, and kept as not sent
  /// only where none did in [tries]. Counted in tries, not time: Android may stop the app's clock between them.
  Future<int> send(String address, String body, {int tries = 1, Duration every = const Duration(seconds: 1)}) async {
    if (body.isEmpty) throw StateError('Only words can be sent to a friend by username yet');
    final t = threadWith(address);
    var taken = await sendBy(address, body);
    for (var n = 1; !taken && n < tries; n++) {
      await Future<void>.delayed(every);
      taken = await sendBy(address, body);
    }
    // Not taken by any route: nothing was kept on the way, so a failed row is kept here for it to show.
    if (!taken) {
      t.rows.add(ChatRow(id: _nextRow++, body: body, at: DateTime.now().millisecondsSinceEpoch, out: true, state: 'failed'));
      _changed(t.id);
    }
    return t.id;
  }

  /// The conversation is read on this device, up to its newest message: its mark moves there, and the account's other
  /// devices are told ([onRead]). Nothing where it is read that far already.
  void markRead(int thread) {
    final t = threads[thread];
    if (t == null) return;
    final was = t.unread;
    final moved = t.readTo(t.newest);
    if (was) t.unread = false;
    if (!was && !moved) return;
    _changed(t.id);
    onRead?.call(t.address, t.readAt);
  }

  void delete(Iterable<int> ids) {
    var any = false;
    for (final id in ids) {
      any = threads.remove(id) != null || any;
    }
    if (any) _changed(-1);
  }

  void deleteRow(int id) => dropRow(id);

  void archive(int thread, bool on) {
    final t = threads[thread];
    if (t == null) return;
    t.archived = on;
    _changed(t.id);
  }

  /// Sets a thread's 'pinned' or 'muted'; any other name changes nothing.
  void flag(String name, int thread, bool on) {
    final t = threads[thread];
    if (t == null) return;
    switch (name) {
      case 'pinned':
        t.pinned = on;
      case 'muted':
        t.muted = on;
    }
    _changed(t.id);
  }

  String? draft(int thread) => threads[thread]?.draft;

  /// Keeps what is half written in a thread (nothing, where it is empty). Saved, but the screens are not told.
  void setDraft(int thread, String text) {
    final t = threads[thread];
    if (t == null) return;
    t.draft = text.isEmpty ? null : text;
    save();
  }

  /// Friends by username whose name or username has [query] in it, as the phone's contacts are searched.
  List<Map<String, String>> search(String query) {
    final q = query.toLowerCase().replaceAll('@', '');
    return [
      for (final b in buddies())
        if (b.state == 'yes' && (q.isEmpty || b.username.toLowerCase().contains(q) || b.name.toLowerCase().contains(q)))
          {'name': b.shown, 'address': addressOf(b.username)},
    ];
  }
}

/// One conversation with a friend by username, and everything written in it. Kept as JSON under short keys.
class ChatThread {
  ChatThread({required this.id, required this.address, int? made}) : made = made ?? DateTime.now().millisecondsSinceEpoch;
  final int id;

  /// The friend's `@username`.
  final String address;

  /// When the thread was made, in milliseconds: its place in the list until something is written.
  final int made;

  /// What was written, oldest first.
  final List<ChatRow> rows = [];

  /// Something from the friend is here that has not been read, on this device or (as far as it has been told) any
  /// other of the account.
  bool unread = false;

  /// The read mark: everything written at or before this (ms, as the messages are stamped) has been read, on this
  /// device or another of the account. It only ever moves forward, so marks from several devices arrive in any order,
  /// any number of times, and every device ends at the same one.
  int readAt = 0;

  /// When the newest thing in it was written; when it was made, where nothing is.
  int get newest => rows.isEmpty ? made : rows.fold(rows.last.at, (n, r) => r.at > n ? r.at : n);

  /// When the newest thing from the friend was written; 0 where nothing is.
  int get newestIn {
    var at = 0;
    for (final r in rows) {
      if (!r.out && r.at > at) at = r.at;
    }
    return at;
  }

  /// Read up to [at]: the mark moves forward to it (never back), and the conversation is read where nothing from the
  /// friend is newer than the mark. True where the mark moved; one that comes again, or late, changes nothing.
  bool readTo(int at) {
    if (at <= readAt) return false;
    readAt = at;
    if (unread && newestIn <= readAt) unread = false;
    return true;
  }

  bool archived = false;
  bool pinned = false;
  bool muted = false;
  String? draft;

  Map<String, Object?> toJson() => {
        'id': id,
        'a': address,
        'm': made,
        'u': unread,
        'ra': readAt,
        'ar': archived,
        'p': pinned,
        'mu': muted,
        'd': draft,
        'rows': [for (final r in rows) r.toJson()],
      };

  factory ChatThread.fromJson(Map j) {
    final t = ChatThread(id: (j['id'] as num).toInt(), address: '${j['a']}', made: (j['m'] as num?)?.toInt());
    t.unread = j['u'] == true;
    t.readAt = (j['ra'] as num?)?.toInt() ?? 0;
    t.archived = j['ar'] == true;
    t.pinned = j['p'] == true;
    t.muted = j['mu'] == true;
    t.draft = j['d'] as String?;
    for (final r in (j['rows'] as List?) ?? const []) {
      t.rows.add(ChatRow.fromJson(r as Map));
    }
    return t;
  }
}

/// One message of a [ChatThread].
class ChatRow {
  ChatRow({required this.id, required this.body, required this.at, required this.out, required this.state, this.notice});
  final int id;
  final String body;

  /// When it was written or came in, in milliseconds.
  final int at;

  /// Whether it is ours.
  final bool out;

  /// 'sending', 'sent', 'delivered' or 'failed' for ours; 'received' for theirs.
  String state;

  /// A line about the conversation rather than a message: `call` for a call's (GMFB-28).
  final String? notice;

  Map<String, Object?> toJson() => {'i': id, 'b': body, 't': at, 'o': out, 's': state, 'n': ?notice};

  factory ChatRow.fromJson(Map j) =>
      ChatRow(id: (j['i'] as num).toInt(), body: '${j['b']}', at: (j['t'] as num).toInt(), out: j['o'] == true, state: '${j['s']}', notice: j['n'] as String?);
}
