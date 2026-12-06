import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'sha256.dart';

/// Circle relays, stage 4 (docs/CIRCLE_RELAYS.md, section 5; Matt, 2026-12-06: "should expand the file storage
/// capabilities for circles by allowing the user to allot drive space for the relay and talk to official relays so
/// users don't need to switch to their relay to utilize the added space"). What an official relay asks of a circle
/// relay over the link, and what the circle relay keeps:
///
/// - **Chunks of Files spaces' files** ([CircleRelayLink.put] and the rest, the "Chunks" contract): an official relay
///   places a sealed file's chunks on its circle's relays ([Files] in files.dart), and the circle relay keeps them
///   under its share of the disk ([CircleStore]).
/// - **A second copy of history** ([CircleRelayLink.keep]): what a circle's rooms keep, passed on as it is kept
///   ([CircleCopies]), and kept by the circle relay's own hub, so a member catches up from either.
/// - **Held DMs** ([CircleRelayLink.hold]): a packet held for someone away, from someone they share a circle with, is
///   held on that circle's relays as well.
///
/// Everything here is sealed on a member's device before it leaves: chunks are pieces of a file sealed with a key in
/// its sealed description, history and DMs are packets sealed with the circle's or the DM's keys. The circle relay sees
/// sizes and the hash of each circle's room, never a name or what is said.
///
/// The link itself is stage 3's (`relay/lib/federation.dart`'s link with grants); [FramedCircleRelayLink] puts these
/// on it as frames, and nothing here is used unless an official relay is given a link ([Files.circles],
/// [Hub.circles]).

/// What a circle's room is named by in every grant and count: hex SHA-256 of the UTF-8 of its room id (`Circle.room`,
/// 32 hex characters), never the id itself.
String roomHashOf(String room) => hexOf(sha256(utf8.encode(room)));

/// The hub id of a key given in hex (33 bytes): what a grant's `owner` and `by` are.
String hubIdOfKey(String keyHex) {
  final key = [for (var i = 0; i + 1 < keyHex.length; i += 2) int.parse(keyHex.substring(i, i + 2), radix: 16)];
  return hexOf(sha256(key).sublist(0, 16));
}

/// How a circle relay answers each chunk frame: taken or there (`ok`), no room or not taken (`full`), not there or
/// not reachable (`gone`).
enum ChunkStatus { ok, full, gone }

/// A circle relay's `chunk-room` answer for a share: [left], what it may still take; [share], its share of the disk
/// (section 9, what the official relays count a space's extra room by); [over], how much of what that share borrowed
/// it wants moved elsewhere now that another share has asked for its own room back.
class ChunkRoom {
  const ChunkRoom(this.status, {this.left = 0, this.share = 0, this.over = 0});
  final ChunkStatus status;
  final int left;
  final int share;
  final int over;
}

/// A circle relay holding a live grant for a circle's room, as the link knows it: its name (federation.dart's), the
/// circle owner's hub id the grant names, and the disk the grant accepted.
class CircleRelayOffer {
  const CircleRelayOffer({required this.relay, required this.owner, required this.disk});
  final String relay;
  final String owner;
  final int disk;
}

/// What an official relay asks of circle relays, over the link to each (stage 3). Every call names the circle by its
/// room hash ([roomHashOf]). A relay not linked now answers `gone`.
abstract class CircleRelayLink {
  /// The circle relays linked now that hold a live grant for [room].
  List<CircleRelayOffer> relaysFor(String room);

  /// `chunk-put`: keep [bytes] (whose SHA-256 is [hash]) for [room]. `ok`, or `full` where it has no room for it.
  Future<ChunkStatus> put(String relay, String room, String hash, List<int> bytes);

  /// `chunk-get`: the chunk, with `ok`; `gone` where it isn't there.
  Future<(ChunkStatus, Uint8List?)> get(String relay, String room, String hash);

  /// `chunk-del`: forget it. `ok`, or `gone` where it wasn't there.
  Future<ChunkStatus> del(String relay, String room, String hash);

  /// `chunk-room`: how many bytes it may still take for [room], its share for [room], and how much of [room]'s chunks
  /// it wants moved elsewhere ([ChunkRoom]).
  Future<ChunkRoom> room(String relay, String room);

  /// `history-put`: keep [frame], kept by the room named [name] (`ro:` and its name for a read-only room; its token's
  /// hash [token]) at [at], as part of
  /// [room]'s circle's history.
  Future<ChunkStatus> keep(String relay, String room, String name, String token, int at, List<int> frame);

  /// `held-put`: hold [frame] for [to], away, from someone they share [room]'s circle with.
  Future<ChunkStatus> hold(String relay, String room, String to, int at, List<int> frame);
}

/// The frames these are on the link (docs/CIRCLE_RELAYS.md, "Chunks"): a request `{"t": "chunk-put", "id": n, ...}`,
/// answered `{"t": "chunk-ans", "id": n, "a": "ok"|"full"|"gone", "left"?: n, "share"?: n, "over"?: n, "bytes"?:
/// base64}`. Bytes go as base64.
class ChunkFrames {
  static Map<String, Object?> put(String room, String hash, List<int> bytes) => {'t': 'chunk-put', 'room': room, 'hash': hash, 'bytes': base64Encode(bytes)};
  static Map<String, Object?> get(String room, String hash) => {'t': 'chunk-get', 'room': room, 'hash': hash};
  static Map<String, Object?> del(String room, String hash) => {'t': 'chunk-del', 'room': room, 'hash': hash};
  static Map<String, Object?> room(String room) => {'t': 'chunk-room', 'room': room};
  static Map<String, Object?> keep(String room, String name, String token, int at, List<int> frame) => {'t': 'history-put', 'room': room, 'name': name, 'token': token, 'at': at, 'frame': base64Encode(frame)};
  static Map<String, Object?> hold(String room, String to, int at, List<int> frame) => {'t': 'held-put', 'room': room, 'to': to, 'at': at, 'frame': base64Encode(frame)};

  /// The frame types a circle relay answers ([CircleStore.answer]).
  static const asked = {'chunk-put', 'chunk-get', 'chunk-del', 'chunk-room', 'history-put', 'held-put'};

  static ChunkStatus statusOf(Map? answer) => switch (answer?['a']) {
        'ok' => ChunkStatus.ok,
        'full' => ChunkStatus.full,
        _ => ChunkStatus.gone,
      };
}

/// A [CircleRelayLink] over any link that carries a frame to a relay and brings back its answer: stage 3 gives it
/// [send] (null where that relay isn't linked or doesn't answer in time) and [relaysFor] (the live grants of a room it
/// holds), and adds the `id` that pairs an answer with its frame.
class FramedCircleRelayLink implements CircleRelayLink {
  FramedCircleRelayLink({required this.send, required List<CircleRelayOffer> Function(String room) relaysFor}) : _relaysFor = relaysFor;

  final Future<Map?> Function(String relay, Map<String, Object?> frame) send;
  final List<CircleRelayOffer> Function(String room) _relaysFor;

  Future<Map?> _ask(String relay, Map<String, Object?> frame) async {
    try {
      return await send(relay, frame);
    } catch (_) {
      return null;
    }
  }

  @override
  List<CircleRelayOffer> relaysFor(String room) => _relaysFor(room);

  @override
  Future<ChunkStatus> put(String relay, String room, String hash, List<int> bytes) async => ChunkFrames.statusOf(await _ask(relay, ChunkFrames.put(room, hash, bytes)));

  @override
  Future<(ChunkStatus, Uint8List?)> get(String relay, String room, String hash) async {
    final a = await _ask(relay, ChunkFrames.get(room, hash));
    final status = ChunkFrames.statusOf(a);
    if (status != ChunkStatus.ok || a!['bytes'] is! String) return (status == ChunkStatus.ok ? ChunkStatus.gone : status, null);
    try {
      return (ChunkStatus.ok, base64Decode(a['bytes'] as String));
    } catch (_) {
      return (ChunkStatus.gone, null);
    }
  }

  @override
  Future<ChunkStatus> del(String relay, String room, String hash) async => ChunkFrames.statusOf(await _ask(relay, ChunkFrames.del(room, hash)));

  @override
  Future<ChunkRoom> room(String relay, String room) async {
    final a = await _ask(relay, ChunkFrames.room(room));
    int n(Object? v) => v is int && v > 0 ? v : 0;
    return ChunkRoom(ChunkFrames.statusOf(a), left: n(a?['left']), share: n(a?['share']), over: n(a?['over']));
  }

  @override
  Future<ChunkStatus> keep(String relay, String room, String name, String token, int at, List<int> frame) async =>
      ChunkFrames.statusOf(await _ask(relay, ChunkFrames.keep(room, name, token, at, frame)));

  @override
  Future<ChunkStatus> hold(String relay, String room, String to, int at, List<int> frame) async => ChunkFrames.statusOf(await _ask(relay, ChunkFrames.hold(room, to, at, frame)));
}

/// The circle relay's side: chunks of its circles' Files spaces on its disk, under `<dir>/<room hash>/<chunk hash>`,
/// counted by room hash; and the history and held DMs it is passed, handed to its own hub ([keepCopy], [holdCopy]).
///
/// **Shares** (section 9; Matt, 2026-12-06: "divide the storage between public data, and the circles the relay is
/// partnered with"). The disk the host gave ([disk]) is divided between the circles holding a live grant ([circles])
/// and the public where the relay is shared with everyone ([public]), by the weights in limits.json's `shares`
/// (missing ones count 1). Each share is the ceiling for its circle's chunks, history and held DMs together
/// ([otherUsed] counts the last two): a share that isn't used lends its room to the others, until its owner asks for
/// it ([_fits] finding the disk lent out); then each borrower is told in its `chunk-room` answer how much it owes
/// (`over`), and is given no more until the official relays have moved that much of its chunks elsewhere.
class CircleStore {
  CircleStore({required this.dir, required this.disk, required this.circles, this.shares, this.public, this.otherUsed, this.keepCopy, this.holdCopy, this.diskOk});

  final Directory dir;

  /// The disk the host gave the relay (limits.json's `disk`), asked each time so a limit changed in place takes at once.
  final int Function() disk;

  /// The room hashes of the circles this relay holds a live grant for.
  final Iterable<String> Function() circles;

  /// limits.json's `shares`: a weight by room hash, and [publicKey]'s.
  final Map<String, int> Function()? shares;

  /// Whether the relay is shared with everyone on Uplink (stage 7), which gives the public a share.
  final bool Function()? public;

  /// What else is kept for a share besides its chunks: its circle's history and held DMs on the relay's own hub.
  final int Function(String key)? otherUsed;

  /// The relay's own hub keeping a room's frame, and holding a packet for someone (Hub.keepCopy, Hub.holdCopy); none
  /// where null, and those frames are answered `full`.
  final bool Function(String name, String token, Uint8List frame, DateTime at)? keepCopy;
  final bool Function(String to, Uint8List frame)? holdCopy;

  /// False where the drive is within 5% of full (stage 1's check): nothing new is taken.
  final bool Function()? diskOk;

  /// The public's share's key, in `shares` and in counts.
  static const publicKey = 'public';

  final Map<String, int> _byRoom = {};
  int _used = 0;
  bool _loaded = false;

  /// Shares under their own size that asked for room and found it lent out: what they still lack is owed back.
  final Set<String> _wanted = {};

  /// Bytes of chunks kept, in all and for [key].
  int get used {
    _load();
    return _used;
  }

  int chunksOf(String key) {
    _load();
    return _byRoom[key] ?? 0;
  }

  /// Bytes of chunks kept by share, for the dashboard's count (usage.json's `byRoom.<key>.disk`, with history and held).
  Map<String, int> get byRoom {
    _load();
    return Map.unmodifiable(_byRoom);
  }

  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');
  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');
  static final _roomKey = RegExp(r'^(ro:)?[0-9a-f]{32}$');
  static bool _isKey(String key) => key == publicKey || _hex64.hasMatch(key);

  File _file(String room, String hash) => File('${dir.path}/$room/$hash');

  /// Counts what is on the disk; once, before the first frame is answered.
  void _load() {
    if (_loaded) return;
    _loaded = true;
    if (!dir.existsSync()) return;
    for (final d in dir.listSync().whereType<Directory>()) {
      final room = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!_isKey(room)) continue;
      for (final f in d.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (!_hex64.hasMatch(name)) {
          // A chunk cut short by a stop in the middle of writing it.
          if (name.endsWith('.part')) f.deleteSync();
          continue;
        }
        final n = f.lengthSync();
        _byRoom[room] = (_byRoom[room] ?? 0) + n;
        _used += n;
      }
    }
  }

  /// The shares there are now: each circle with a live grant, and the public where the relay is shared.
  Set<String> get keys => {for (final c in circles()) if (_hex64.hasMatch(c)) c, if (public?.call() ?? false) publicKey};

  int _weightOf(String key) {
    final w = shares?.call()[key];
    return w == null || w < 0 ? 1 : w;
  }

  /// What [key]'s share of the disk is: 0 where there is no such share.
  int shareOf(String key) {
    final ks = keys;
    if (!ks.contains(key)) return 0;
    final total = ks.fold<int>(0, (n, k) => n + _weightOf(k));
    return total <= 0 ? 0 : disk() * _weightOf(key) ~/ total;
  }

  /// Everything kept for [key]: its chunks, history and held DMs.
  int usedBy(String key) => chunksOf(key) + (otherUsed?.call(key) ?? 0);

  /// The disk not used by any share.
  int get free {
    final ks = keys;
    var all = used;
    for (final k in ks) {
      all += otherUsed?.call(k) ?? 0;
    }
    return max(0, disk() - all);
  }

  int _need(String key) => max(0, shareOf(key) - usedBy(key));

  /// Room held back for shares that asked for their own (all but [except]); a share that has its room is let go.
  int _reserved({String? except}) {
    final ks = keys;
    _wanted.removeWhere((k) => !ks.contains(k) || _need(k) == 0);
    return _wanted.fold<int>(0, (n, k) => k == except ? n : n + _need(k));
  }

  /// How much room shares that asked for their own still lack beyond what is free: what borrowers owe back.
  int get owed => max(0, _reserved() - free);

  /// How much of what [key] borrowed it owes back now: the [owed] room, laid on the borrowers, the most over first.
  int overOf(String key) {
    var o = owed;
    if (o == 0 || usedBy(key) <= shareOf(key)) return 0;
    final borrowers = [for (final k in keys) if (usedBy(k) > shareOf(k)) k]..sort((a, b) => (usedBy(b) - shareOf(b)).compareTo(usedBy(a) - shareOf(a)));
    for (final k in borrowers) {
      final part = min(o, usedBy(k) - shareOf(k));
      if (k == key) return part;
      o -= part;
      if (o == 0) return 0;
    }
    return 0;
  }

  /// How many bytes [key] may still have: the rest of its own share, or what is free and not asked back, whichever is
  /// more; nothing while it owes.
  int left(String key) {
    if (!keys.contains(key) || (diskOk != null && !diskOk!())) return 0;
    if (overOf(key) > 0) return 0;
    return max(_need(key), max(0, free - _reserved(except: key)));
  }

  /// Whether [n] bytes more may be written for [key] now: from room free and not asked back by another share. Where
  /// it would be its own share's room and that is lent out, the share asks for it back, and borrowers are told.
  bool _fits(String key, int n) {
    if (!keys.contains(key) || (diskOk != null && !diskOk!())) return false;
    if (overOf(key) > 0) return false;
    if (n <= free - _reserved(except: key)) return true;
    if (n <= _need(key)) _wanted.add(key);
    return false;
  }

  ChunkStatus put(String room, String hash, List<int> bytes) {
    _load();
    if (!_isKey(room) || !_hex64.hasMatch(hash) || bytes.isEmpty) return ChunkStatus.full;
    // Kept by its hash, so what comes must be what it is named by: a chunk is never one another could swap.
    if (hexOf(sha256(bytes)) != hash) return ChunkStatus.full;
    final f = _file(room, hash);
    if (f.existsSync()) return ChunkStatus.ok;
    if (!_fits(room, bytes.length)) return ChunkStatus.full;
    try {
      Directory('${dir.path}/$room').createSync(recursive: true);
      final part = File('${f.path}.part')..writeAsBytesSync(bytes, flush: true);
      part.renameSync(f.path);
    } catch (_) {
      return ChunkStatus.full;
    }
    _byRoom[room] = chunksOf(room) + bytes.length;
    _used += bytes.length;
    return ChunkStatus.ok;
  }

  (ChunkStatus, Uint8List?) get(String room, String hash) {
    _load();
    if (!_isKey(room) || !_hex64.hasMatch(hash)) return (ChunkStatus.gone, null);
    final f = _file(room, hash);
    try {
      return f.existsSync() ? (ChunkStatus.ok, f.readAsBytesSync()) : (ChunkStatus.gone, null);
    } catch (_) {
      return (ChunkStatus.gone, null);
    }
  }

  ChunkStatus del(String room, String hash) {
    _load();
    if (!_isKey(room) || !_hex64.hasMatch(hash)) return ChunkStatus.gone;
    final f = _file(room, hash);
    if (!f.existsSync()) return ChunkStatus.gone;
    final n = f.lengthSync();
    try {
      f.deleteSync();
    } catch (_) {
      return ChunkStatus.gone;
    }
    final left = chunksOf(room) - n;
    left > 0 ? _byRoom[room] = left : _byRoom.remove(room);
    _used -= n;
    return ChunkStatus.ok;
  }

  /// Every chunk kept for [room], gone: its grant was withdrawn or the host turned the circle off (section 3).
  void dropRoom(String room) {
    _load();
    if (!_isKey(room)) return;
    final d = Directory('${dir.path}/$room');
    try {
      if (d.existsSync()) d.deleteSync(recursive: true);
    } catch (_) {}
    _used -= chunksOf(room);
    _byRoom.remove(room);
    _wanted.remove(room);
  }

  /// [key]'s `chunk-room` answer: `ok` with what it may still have (`left`), its share (`share`) and what it owes back
  /// (`over`); `full` where it has no share here.
  ChunkRoom roomOf(String key) {
    if (!_isKey(key) || !keys.contains(key)) return const ChunkRoom(ChunkStatus.full);
    return ChunkRoom(ChunkStatus.ok, left: left(key), share: shareOf(key), over: overOf(key));
  }

  /// The answer to a frame the link brought from an official relay (stage 3 hands it every frame of
  /// [ChunkFrames.asked]); null for any other.
  Map<String, Object?>? answer(Map frame) {
    final t = frame['t'];
    if (t is! String || !ChunkFrames.asked.contains(t)) return null;
    final room = frame['room'] is String ? frame['room'] as String : '';
    Map<String, Object?> out(ChunkStatus s, [Map<String, Object?> more = const {}]) => {'t': 'chunk-ans', 'id': frame['id'], 'a': s.name, ...more};
    Uint8List? bytesOf(Object? b) {
      try {
        return b is String ? base64Decode(b) : null;
      } catch (_) {
        return null;
      }
    }

    final hash = frame['hash'] is String ? frame['hash'] as String : '';
    switch (t) {
      case 'chunk-put':
        final bytes = bytesOf(frame['bytes']);
        return out(bytes == null ? ChunkStatus.full : put(room, hash, bytes));
      case 'chunk-get':
        final (s, bytes) = get(room, hash);
        return out(s, {if (bytes != null) 'bytes': base64Encode(bytes)});
      case 'chunk-del':
        return out(del(room, hash));
      case 'chunk-room':
        final r = roomOf(room);
        return out(r.status, {'left': r.left, if (r.status == ChunkStatus.ok) 'share': r.share, if (r.over > 0) 'over': r.over});
      case 'history-put':
        final name = frame['name'], token = frame['token'], at = frame['at'], bytes = bytesOf(frame['frame']);
        if (keepCopy == null || !_hex64.hasMatch(room) || name is! String || !_roomKey.hasMatch(name) || token is! String || !_hex64.hasMatch(token) || at is! int || bytes == null) {
          return out(ChunkStatus.full);
        }
        if (!_fits(room, bytes.length)) return out(ChunkStatus.full);
        return out(keepCopy!(name, token, bytes, DateTime.fromMillisecondsSinceEpoch(at, isUtc: true)) ? ChunkStatus.ok : ChunkStatus.full);
      case 'held-put':
        final to = frame['to'], bytes = bytesOf(frame['frame']);
        if (holdCopy == null || !_hex64.hasMatch(room) || to is! String || !_hex32.hasMatch(to) || bytes == null) return out(ChunkStatus.full);
        if (!_fits(room, bytes.length)) return out(ChunkStatus.full);
        return out(holdCopy!(to, bytes) ? ChunkStatus.ok : ChunkStatus.full);
    }
    return null;
  }
}

/// The official relay's side of the second copy of history and of held DMs: which circle each room and each person
/// is in, as far as it can tell, and what to pass on to that circle's relays.
///
/// - **Rooms.** A circle's own room is known by its hash ([roomHashOf]) matching a grant. A space's room is a circle's
///   where a join says so (`"circle": <room hash>`) from a connection in that circle's own room just then, which only
///   one holding the circle's token can be: so nobody fills a circle relay with a room not its circle's.
/// - **People.** Whoever has joined a circle's own room is in that circle, remembered for [holdFor] after, at most
///   [mostPeople] of them; a packet held for someone away from someone they share a circle with goes to that circle's
///   relays too.
class CircleCopies {
  CircleCopies(this.link, {DateTime Function()? now, this.mostPeople = 200000, this.mostRooms = 50000}) : _now = now ?? DateTime.now;

  final CircleRelayLink link;
  final DateTime Function() _now;
  final int mostPeople;
  final int mostRooms;

  /// How long someone is remembered in a circle after they last joined its room: as long as a DM is held.
  static const holdFor = Duration(days: 30);

  /// Room hash by hub room name (a read-only room's is `ro:` and its name).
  final Map<String, String> _circleOf = {};

  /// Circles' room hashes by hub id, with when each was last joined.
  final Map<String, Map<String, int>> _in = {};

  final Set<Future<void>> _going = {};

  /// Lets everything passed on so far finish: for a test.
  Future<void> settled() async {
    while (_going.isNotEmpty) {
      await Future.wait(_going.toList());
    }
  }

  void _go(Future<void> f) {
    _going.add(f);
    f.whenComplete(() => _going.remove(f));
  }

  static String _bare(String key) => key.startsWith('ro:') ? key.substring(3) : key;

  /// [id] came into the room kept under [key]; [claim] is the circle its join said, [inRooms] the keys of the rooms its
  /// connection is in now.
  void joined(String id, String key, {Object? claim, Iterable<String> inRooms = const []}) {
    final own = roomHashOf(_bare(key));
    if (link.relaysFor(own).isNotEmpty) {
      _note(key, own);
      _member(id, own);
      return;
    }
    if (claim is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(claim)) return;
    if (!inRooms.any((k) => roomHashOf(_bare(k)) == claim)) return;
    if (link.relaysFor(claim).isEmpty) return;
    _note(key, claim);
  }

  void _note(String key, String room) {
    if (_circleOf.length >= mostRooms && !_circleOf.containsKey(key)) _circleOf.remove(_circleOf.keys.first);
    _circleOf[key] = room;
  }

  void _member(String id, String room) {
    var rooms = _in.remove(id);
    if (rooms == null && _in.length >= mostPeople) _in.remove(_in.keys.first);
    rooms ??= {};
    rooms[room] = _now().millisecondsSinceEpoch;
    _in[id] = rooms;
  }

  /// The circles [id] has been in within [holdFor].
  Set<String> circlesOf(String id) {
    final cutoff = _now().subtract(holdFor).millisecondsSinceEpoch;
    return {for (final e in (_in[id] ?? const <String, int>{}).entries) if (e.value > cutoff) e.key};
  }

  /// The room kept under [key] (its token's hash [token]) kept [frame] at [at]: passed on to its circle's relays.
  void kept(String key, String token, Uint8List frame, DateTime at) {
    final room = _circleOf[key];
    if (room == null) return;
    for (final r in link.relaysFor(room)) {
      _go(link.keep(r.relay, room, key, token, at.millisecondsSinceEpoch, frame).then((_) {}));
    }
  }

  /// [frame] (`[1][from, 16 bytes][the packet]`) is held for [to], away: on the relays of a circle the two share too.
  void held(String to, Uint8List frame, DateTime at) {
    if (frame.length < 17) return;
    final from = hexOf(frame.sublist(1, 17));
    if (from == to) return;
    final shared = circlesOf(to).intersection(circlesOf(from));
    // One circle's relays are enough: each of them is one more place it waits.
    for (final room in shared) {
      final relays = link.relaysFor(room);
      if (relays.isEmpty) continue;
      for (final r in relays) {
        _go(link.hold(r.relay, room, to, at.millisecondsSinceEpoch, frame).then((_) {}));
      }
      return;
    }
  }
}
