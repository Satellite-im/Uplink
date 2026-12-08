import '../dm_reply.dart';
import '../l10n/words.dart';
import '../notes_to_self.dart';
import 'dart:convert';
import 'dart:math';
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

  /// The last kept time given ([_keptNow]); the newest any row holds, where the conversations were read ([load]).
  int _lastKept = 0;

  /// When a row is kept here, by this device's clock (ms): what a device of the account catching up is answered by
  /// ([history]). When a message was written says nothing of when it reached this device, and one that came late (a
  /// friend with no signal for two hours) was handed to no device that had caught up meanwhile (Matt, 2026-12-07:
  /// "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing").
  ///
  /// Never the same twice in one store, and never back: a moment past the last one given where the clock has not moved
  /// on (many rows kept at once) or has gone back. So "everything kept since" and "everything kept before" each cut
  /// between two rows, never through a pair, and an answer cut short is asked on from exactly where it stopped. After
  /// many at once it runs ahead of the clock by as many milliseconds.
  int _keptNow() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _lastKept = now > _lastKept ? now : _lastKept + 1;
  }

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
    _lastKept = 0;
    for (final t in (j['threads'] as List?) ?? const []) {
      final thread = ChatThread.fromJson(t as Map);
      // Kept by a build from before read marks: a conversation that is read is read up to its newest message.
      if (!thread.unread && thread.readAt == 0) thread.readAt = thread.newest;
      threads[thread.id] = thread;
      // Kept times go on from the last one given ([_keptNow]). Only from those: a row from before them has none, and
      // when it was written is its friend's clock's word, which may be tomorrow.
      for (final r in thread.rows) {
        final k = r.kept;
        if (k != null && k > _lastKept) _lastKept = k;
      }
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
    // Notes to self are pinned when first made ([sorted]), whoever makes them: a device that is handed its notes
    // before it has drawn its list ([keepHistory], a note's copy) has them at the top as every other device does.
    if (isNotes(address)) made.pinned = true;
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

  /// The row of [t] that is the message named [mid], where it is here already; null where it is new.
  ///
  /// It is the row kept under that name, whatever it says and whenever: another device may hold the message at another
  /// moment, or cut short. Else it is a row kept with no name (by a build from before names, or handed over by one)
  /// that says the same, the same way, near enough in time ([_sameMoment]; the nearest of those): that row takes the
  /// name, and is kept with it. A row under another name is never it, and neither is a line about a call.
  ///
  /// [state], where the message is not this device's to send (a copy of what another device of the account sent,
  /// Friends._mine): what one of ours that never went becomes, in place of being on its way again.
  ChatRow? _held(ChatThread t, String mid, String body, int at, {required bool out, String? state}) {
    ChatRow? near;
    Set<int>? times;
    for (final r in t.rows) {
      if (r.mid == mid) return r;
      if (r.mid != null || r.notice != null || r.out != out || r.body != body) continue;
      if (!_sameMoment(r.at, at, out: out, times: () => times ??= {for (final x in t.rows) x.at})) continue;
      if (near == null || (r.at - at).abs() < (near.at - at).abs()) near = r;
    }
    if (near == null) return null;
    near.mid = mid;
    // One of ours that never went is on its way again as this message: what becomes of it is said next ([textState]),
    // or it is taken back ([dropRow]). Or it went from another device of the account, and is kept from now.
    if (out && near.state == 'failed') {
      near.state = state ?? 'sending';
      if (near._handed) near.kept = _keptNow();
    }
    save();
    return near;
  }

  /// Whether two rows that say the same, the same way, at [a] and at [b] can be one message, where no name tells:
  /// within [sameMessageWithin] of each other. For what a friend wrote, within [sameIncomingWithin] too, where the
  /// later of the two is a time this app made: just after what had been read ([_newsAt]), which is a millisecond after
  /// another row of the conversation ([times]: when each row here, and each handed over with it, was written).
  ///
  /// Two devices hold one message from a friend at two moments only that way: the friend's app stamps it, and the
  /// device it comes to keeps it later where it has read past that stamp already. Without that sign, two that say the
  /// same minutes apart are two messages ("ok", and "ok" again): taken for one, the second was handed to a device that
  /// had the first and was kept by nobody.
  static bool _sameMoment(int a, int b, {required bool out, required Set<int> Function() times}) {
    final apart = (a - b).abs();
    if (apart <= sameMessageWithin) return true;
    return !out && apart <= sameIncomingWithin && times().contains(max(a, b) - 1);
  }

  /// What friends write, kept here as [Friends] sends and receives it.
  /// [at] where it was written elsewhere (a copy from another device of the account, GMFB-21): put in its place.
  ///
  /// [mid]: the message's own name (its envelope's id), the same on every device of the account. One that is here
  /// already ([_held]) is kept once: the row it has is the answer and nothing is added, so its copy coming again, or
  /// after a catching up has handed it over, keeps nothing twice (Matt, 2026-12-07: "the sidebar of chats don't match
  /// up 1 to 1"). With no name (said by a build from before), kept as it always was.
  ///
  /// [state]: where a row newly kept starts, in place of on its way: 'sent' for a copy of what another device of the
  /// account sent, which is not this device's to send (Friends._mine). One kept already stays as it stands: a copy
  /// that comes again takes no "delivered" back, and says nothing of one this device is still sending itself.
  int textOut(String address, String body, {int? at, String? mid, String? state}) {
    final t = threadWith(address);
    final name = mid == null || mid.isEmpty ? null : mid;
    final had = name == null ? null : _held(t, name, body, at ?? DateTime.now().millisecondsSinceEpoch, out: true, state: state);
    if (had != null) {
      // Answered all the same: what came before the answer has been read, however the answer came to be here (handed
      // over as a past message, it read nothing).
      if (had.out && t.readTo(had.at)) _changed(t.id);
      return had.id;
    }
    final row = ChatRow(id: _nextRow++, body: body, at: at ?? DateTime.now().millisecondsSinceEpoch, out: true, state: state ?? 'sending', mid: name, kept: _keptNow());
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
  ///
  /// 'sent' is news only of a row still on its way. A message's copy passed back by another device of the account is
  /// the row it has already ([textOut]), and that device knows only that it went: one the friend's app has said it
  /// has stays delivered, and one given up on stays to be tried again.
  ///
  /// A row is kept from when it first went ([_keptNow], given again): until then it is handed to no other device
  /// ([history]), and an answer made while it was on its way would have passed it over for good, as kept before it.
  void textState(int id, String state) {
    final row = _row(id);
    if (row == null) return;
    if (state == 'sent' && row.state != 'sending') return;
    final was = row._handed;
    row.state = state;
    if (!was && row._handed) row.kept = _keptNow();
    _changed(_threadOfRow(id)!.id);
  }

  /// Takes back a row [textOut] made for words no route then took (Friends.sendText). Only one still on its way:
  /// where [textOut] answered with a row that was here already, that message went before, and it stays.
  void dropRow(int id) {
    if (_row(id)?.state == 'sending') deleteRow(id);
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
  ///
  /// [mid]: the message's own name, as for [textOut]. One that is here already ([_held]) is not kept again, and
  /// nothing is made unread by it.
  ///
  /// Says when the message is kept at here (`at`: news may be kept later than it was stamped, and one here already
  /// stays where it has been), which its copy says to the account's other devices so every one of them holds it at
  /// the same moment; and whether a row was `added`, so the person is told of a message once
  /// (lib/standalone/overlay.dart).
  ({int at, bool added}) textIn(String address, String body, int at, {bool fresh = true, String? mid}) {
    final t = threadWith(address);
    final name = mid == null || mid.isEmpty ? null : mid;
    final had = name == null ? null : _held(t, name, body, at, out: false);
    if (had != null) return (at: had.at, added: false);
    if (fresh) at = _newsAt(t, at);
    // In its place by when it was written: a copy from another device of the account may come late (GMFB-21).
    final row = ChatRow(id: _nextRow++, body: body, at: at, out: false, state: 'received', mid: name, kept: _keptNow());
    final before = t.rows.indexWhere((r) => r.at > at);
    if (before < 0) {
      t.rows.add(row);
    } else {
      t.rows.insert(before, row);
    }
    _came(t, at);
    _changed(t.id);
    return (at: at, added: true);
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

  // --- a new device's history (GMFB-53), and what a device catching up is handed ------------------------------------

  /// Whether [address] is Notes to self and this device keeps them now ([notes]): they are handed over and taken as a
  /// friend's conversation is ([history], [keepHistory]).
  bool _notesHere(String address) => isNotes(address) && (notes?.call() ?? false);

  /// What this device holds of its conversations with friends by username, for another device of the account
  /// (Friends.historyKind): each conversation's address and its newest [most] messages, oldest written first. Beside
  /// each message, in step with `rows`: its own name where it has one (`ids`, [ChatRow.mid]), and when this device
  /// kept it (`kept`, [ChatRow.kept]; for a row from before kept times, when it was written).
  ///
  /// Only conversations with a friend of the account signed in now ([buddyAt]): a plain sign-out keeps the
  /// conversations on a device of its own, and they are never handed to whoever signs in next (review of GMFB-53).
  /// And Notes to self, where this device keeps them ([notes]): a conversation of the account's like the rest
  /// (lib/notes_to_self.dart), which was in no handover. Lines about calls and messages that never went are left out,
  /// and take no place among the [most]; a conversation with nothing left in it is left out too.
  ///
  /// [keptSince] and [keptBefore], for a device catching up (Friends.sinceAsk): only what this device kept at or after
  /// the one and before the other, whenever it was written. Answered by when a message was written, a device was
  /// never handed one that had reached this device late (Matt, 2026-12-07: "often times when i chat on mobile and then
  /// switch to desktop a bunch of the messages are missing"). The [most] are counted after that: the newest written
  /// of what was kept in that time, so what came late is not crowded out by a conversation's newest messages kept
  /// long before.
  ///
  /// [most] null: all of it. A device catching up is answered so ([historyAnswer]): its answer is cut into rounds by
  /// when each message was kept (Friends._roundOf), each round saying how far back it reaches. Cut here by when they
  /// were written, a round would say it reached past messages it never held, and those were handed to nobody.
  List<({String address, List<PastRow> rows, List<String?> ids, List<int> kept})> history({int? most = historyMost, int? keptSince, int? keptBefore}) {
    final out = <({String address, List<PastRow> rows, List<String?> ids, List<int> kept})>[];
    if (most != null && most <= 0) return out;
    for (final t in threads.values) {
      if (!isUsername(t.address) || (buddyAt(t.address) == null && !_notesHere(t.address))) continue;
      var held = [
        for (final r in t.rows)
          if (r._handed && (keptSince == null || r._keptAt >= keptSince) && (keptBefore == null || r._keptAt < keptBefore)) r,
      ];
      if (held.isEmpty) continue;
      if (most != null && held.length > most) held = held.sublist(held.length - most);
      out.add((
        address: t.address,
        rows: [for (final r in held) (t: r.body, at: r.at, o: r.out)],
        ids: [for (final r in held) r.mid],
        kept: [for (final r in held) r._keptAt],
      ));
    }
    return out;
  }

  /// [history] as the `netHistory` call answers it (lib/sms.dart): `{a: address, r: rows}` for each conversation, a
  /// row `[words, when, 1 where ours, the message's own name or '', when this device kept it]`. What [pastRows] and
  /// [pastIds] read back. With neither time (a new device's history), each conversation's newest [historyMost]; with
  /// either (a device catching up), everything kept in that time.
  List<Map<String, Object?>> historyAnswer({int? keptSince, int? keptBefore}) => [
        for (final c in history(most: keptSince == null && keptBefore == null ? historyMost : null, keptSince: keptSince, keptBefore: keptBefore))
          {
            'a': c.address,
            'r': [
              for (var i = 0; i < c.rows.length; i++) <Object>[c.rows[i].t, c.rows[i].at, c.rows[i].o ? 1 : 0, c.ids[i] ?? '', c.kept[i]],
            ],
          },
      ];

  /// The lists in [j] that are a message handed over: `[words, when, 1 where ours, …]`. Anything else is passed over,
  /// by [pastRows] and [pastIds] alike, so the two stay in step.
  static List<List> _pastLists(Object? j) => [
        if (j is List)
          for (final r in j)
            if (r is List && r.length >= 3 && r[0] is String && r[1] is num) r,
      ];

  /// [PastRow]s from `[words, when, 1 where ours]` lists (as [history] is sent); anything else in [j] is passed over.
  static List<PastRow> pastRows(Object? j) => [
        for (final r in _pastLists(j)) (t: r[0] as String, at: (r[1] as num).toInt(), o: r[2] == 1 || r[2] == true),
      ];

  /// Each of those messages' own name, in step with [pastRows]: the fourth in its list, where a device that names
  /// messages put one there; null where it said none (a build from before names, or a row it holds without one).
  static List<String?> pastIds(Object? j) => [
        for (final r in _pastLists(j)) r.length > 3 && r[3] is String && (r[3] as String).isNotEmpty ? r[3] as String : null,
      ];

  /// How close in time two copies of one message can be and still be one: a row is stamped as it is kept, which on a
  /// device from before GMFB-53's fix was a moment before its copy's envelope.
  static const sameMessageWithin = 5000;

  /// How far apart two devices can hold one message a friend wrote: ten minutes, and only where the later of the two
  /// times is one this app made ([_sameMoment]). What has just come is kept just after what the account has read,
  /// where the friend's stamp says it is older ([_newsAt]: their clock runs behind, or it was a while on its way and
  /// something was said here meanwhile), and that is the time on the device it came to alone: another device holds the
  /// same message at the friend's stamp, or just after its own mark. With five seconds, as it was, such a message was
  /// kept twice by whichever device was handed the other's.
  static const sameIncomingWithin = 10 * 60 * 1000;

  /// The most messages of one conversation handed to a new device, and taken from one handover at a time.
  static const historyMost = Friends.historyMost;

  /// Whether [words] are a message cut short to fit a part of a handover (Friends.cutNote). It is kept, as the most
  /// this device has of the message, but under no name: named, it would be the message, and the whole of it would be
  /// passed over as here already when its copy came, where it has always been kept.
  static bool _cutShort(String words) => words.endsWith(Friends.cutNote);

  /// Whether [cut], a message cut short ([_cutShort]), is as much of [words] as fitted: [words] is the whole of it,
  /// or the same message cut somewhere else. A device hands on what it was handed, so the device that holds a long
  /// message whole is handed it back cut short by the one it gave it to, and kept that beside the message itself.
  static bool _cutOf(String cut, String words) {
    String start(String w) => _cutShort(w) ? w.substring(0, w.length - Friends.cutNote.length) : w;
    final a = start(cut), b = start(words);
    return a.isNotEmpty && b.isNotEmpty && (b.startsWith(a) || (_cutShort(words) && a.startsWith(b)));
  }

  /// Messages of the conversation with [address] that another device of the account holds (its [history]), kept here
  /// in their places by when they were written, each once, so two devices answering, or a copy that came live
  /// meanwhile, keep nothing twice. Only with a friend of this account, or Notes to self where this device keeps them
  /// (no conversation is made for anyone else), and [most] at most. Past messages, so nothing is made unread. How many
  /// were new.
  ///
  /// [ids]: each message's own name, in step with [rows]; null where the device that hands them over said none
  /// ([pastIds]). A message is here already where a row is kept under its name, whenever and however the two devices
  /// hold it. Or where the nearest row in time that says the same, the same way, is near enough ([_sameMoment]), is
  /// not what an earlier one of [rows] was, and the two are not each under a name of their own: that is the message,
  /// and where it had no name it takes the one it is handed over with. Anything else is new, kept under its name, and
  /// stands for itself alone, so two that say the same in one handover are two messages, and the same handover kept
  /// again keeps nothing. One cut short to fit its part is kept under no name ([_cutShort]), and not at all where the
  /// message it is cut from is here ([_cutOf]).
  ///
  /// By words and times alone, as it was, a message two devices held more than five seconds apart was kept twice,
  /// and "ok" said twice in five seconds was kept once (Matt, 2026-12-07: "a bunch of the messages are missing and the
  /// sidebar of chats don't match up 1 to 1").
  ///
  /// [readAt], where the device that hands them over says it (a build with read marks): what it has read the
  /// conversation up to, 0 where it never has. The mark here moves forward to it, and what is new here from the
  /// friend is unread where it is newer than the mark: a message that came while this device was closed and has been
  /// read nowhere is unread here too, where it used to arrive read. From a build that says none, nothing is made
  /// unread, as before.
  int keepHistory(String address, List<PastRow> rows, {int most = historyMost, int? readAt, List<String?>? ids}) {
    if (!isUsername(address) || (buddyAt(address) == null && !_notesHere(address))) return 0;
    if (rows.isEmpty) {
      if (readAt != null) readUpTo(address, readAt);
      return 0;
    }
    final t = threadWith(address);
    // What is here, by its name and by its words and way: looked up, not searched for every row. A line about a call
    // is no message.
    final named = <String, ChatRow>{};
    final alike = <String, List<ChatRow>>{};
    for (final r in t.rows) {
      if (r.notice != null) continue;
      final name = r.mid;
      if (name != null) named[name] = r;
      alike.putIfAbsent('${r.out ? 1 : 0}${r.body}', () => []).add(r);
    }
    // The rows here that one of [rows] already is, found here or kept just now: each is one message of the handover.
    final taken = Set<ChatRow>.identity();
    final fresh = <ChatRow>[];
    var renamed = false;
    // When each row here, and each handed over, was written: a time a millisecond after one of them is a time this
    // app made ([_sameMoment]).
    Set<int>? written;
    Set<int> times() => written ??= {for (final r in t.rows) r.at, for (var i = 0; i < rows.length && i < most; i++) rows[i].at};
    for (var i = 0; i < rows.length && i < most; i++) {
      final p = rows[i];
      if (p.t.isEmpty) continue;
      final said = ids != null && i < ids.length ? ids[i] : null;
      final id = said == null || said.isEmpty ? null : said;
      final same = id == null ? null : named[id];
      if (same != null) {
        taken.add(same);
        continue;
      }
      final like = alike.putIfAbsent('${p.o ? 1 : 0}${p.t}', () => []);
      ChatRow? near;
      for (final r in like) {
        if ((id != null && r.mid != null) || taken.contains(r) || !_sameMoment(r.at, p.at, out: p.o, times: times)) continue;
        if (near == null || (r.at - p.at).abs() < (near.at - p.at).abs()) near = r;
      }
      // Cut short, and the message it is cut from is here (whole, or cut elsewhere): this device's own, handed back
      // by the device it was handed to. Looked for among every row: a message that long is rare.
      if (near == null && _cutShort(p.t)) {
        for (final r in t.rows) {
          if (r.notice != null || r.out != p.o || taken.contains(r) || !_cutOf(p.t, r.body) || !_sameMoment(r.at, p.at, out: p.o, times: times)) continue;
          if (near == null || (r.at - p.at).abs() < (near.at - p.at).abs()) near = r;
        }
        if (near != null) {
          taken.add(near);
          continue;
        }
      }
      if (near != null) {
        taken.add(near);
        if (id != null) {
          // The one row for that name in this handover, whether or not it keeps the name ([_cutShort]).
          named[id] = near;
          if (!_cutShort(near.body)) {
            near.mid = id;
            renamed = true;
          }
        }
        continue;
      }
      final row = ChatRow(id: _nextRow++, body: p.t, at: p.at, out: p.o, state: p.o ? 'sent' : 'received', mid: _cutShort(p.t) ? null : id, kept: _keptNow());
      fresh.add(row);
      like.add(row);
      taken.add(row);
      if (id != null) named[id] = row;
    }
    final marked = readAt != null && t.readTo(readAt);
    if (fresh.isEmpty) {
      // Nothing new: the mark that moved is told to the screens, a name taken is only kept.
      if (marked) {
        _changed(t.id);
      } else if (renamed) {
        save();
      }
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

  /// The person takes a message away, whatever became of it.
  void deleteRow(int id) {
    final t = _threadOfRow(id);
    if (t == null) return;
    t.rows.removeWhere((r) => r.id == id);
    _changed(t.id);
  }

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
  ChatRow({required this.id, required this.body, required this.at, required this.out, required this.state, this.notice, this.mid, this.kept});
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

  /// The message's own name: its envelope's id, the same on every device of the account, so its copy or a handover of
  /// it is known for the message that is here, whenever each device holds it ([UsernameChats.textOut], `textIn`,
  /// `keepHistory`). Null for one kept by a build from before names, or handed over by one, until it is handed over
  /// with its name; and for one that was handed over cut short, which is not the whole message.
  String? mid;

  /// When this device kept it, by its own clock in milliseconds, never the same for two rows of one store
  /// ([UsernameChats._keptNow]): what a device catching up is answered by ([UsernameChats.history]), which [at] can't
  /// be, since a message may reach a device long after it was written. Null for a row from before kept times: when it
  /// was written stands for it.
  int? kept;

  /// When it was kept, for what is asked by that: for a row from before kept times, when it was written.
  int get _keptAt => kept ?? at;

  /// Whether it is a message another device of the account is handed ([UsernameChats.history]): not a line about a
  /// call, nor one that never went or is still on its way.
  bool get _handed => notice == null && state != 'failed' && state != 'sending' && body.isNotEmpty;

  /// `m` and `k` are written only where there is one, and read where they are: a file from before has neither, and a
  /// build from before reads everything else of a file that has them.
  Map<String, Object?> toJson() => {'i': id, 'b': body, 't': at, 'o': out, 's': state, 'n': ?notice, 'm': ?mid, 'k': ?kept};

  factory ChatRow.fromJson(Map j) =>
      ChatRow(id: (j['i'] as num).toInt(), body: '${j['b']}', at: (j['t'] as num).toInt(), out: j['o'] == true, state: '${j['s']}', notice: j['n'] as String?, mid: j['m'] as String?, kept: (j['k'] as num?)?.toInt());
}
