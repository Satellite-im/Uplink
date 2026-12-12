import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'sha256.dart';

/// Public relays (docs/CIRCLE_RELAYS.md in the app, section 8; Matt, 2026-12-06: "Would it be possible for relays to
/// join the public network so they can share their connection with all users on the uplink network optionally, without
/// seeing IPs or data by proxying through an official relay first", then "yes").
///
/// A relay hosted from someone's app may share its disk with everyone on Uplink. Nobody's app ever connects to it:
/// apps stay on the official relays, and an official relay hands a public relay work over the link the public relay
/// dialled out ([Federation]). What it is given is sealed: Files chunks sealed on the sender's device, and copies of
/// history and held messages sealed again here, with a key only this official relay holds ([CopySeal]), under names
/// it can't read back. It sees an official relay's address and sealed bytes, never a person's address, a name or
/// what was said.
///
/// - **Standing** ([PublicBook]): given by the official relays, never claimed. A relay that says `"public": true` is
///   watched while its link stays up, and admitted once it has stayed up for [PublicConfig.watch]; so many in each
///   network range ([rangeOf]) and in all; dropped the moment it loses or refuses what it was given, and watched from
///   the start again, longer each time.
/// - **Placement** ([placeCopies]): two copies of each chunk, at least one of them never on a public relay, so a
///   public relay never holds the only copy of anything; the official relay keeps the index ([ChunkIndex]) and places
///   again what a relay loses ([Placer.lost]).
/// - **Second hops** for people who ask for two: an official relay carries the hop over a public relay's link, and the
///   public relay on to another official relay it is linked with ([Federation.secondHopVia], [Federation.carriesSecondHop]).
///
/// Off unless the keeper says so (`GHOST_FED_PUBLIC=on` on an official relay, `GHOST_FED_SHARE_PUBLIC=on` on a relay
/// that shares): with neither, nothing here is made or looked at, and a relay does exactly what it did before.

/// What public relays read from the server's environment; every one is off or its default unless set.
class PublicConfig {
  const PublicConfig({this.on = false, this.watch = const Duration(hours: 24), this.grace = const Duration(minutes: 10), this.eachRange = 2, this.all = 100, this.share = false, this.disk = 1 << 30});

  /// Reads `GHOST_FED_PUBLIC`, `GHOST_FED_PUBLIC_WATCH_MINUTES`, `GHOST_FED_PUBLIC_EACH`, `GHOST_FED_PUBLIC_ALL`,
  /// `GHOST_FED_SHARE_PUBLIC` and `GHOST_FED_PUBLIC_DISK` from [env]. Anything typed wrong is read as its default and
  /// said in [problems].
  factory PublicConfig.fromEnvironment(Map<String, String> env, List<String> problems) {
    String said(String name) => (env[name] ?? '').trim().toLowerCase();
    bool onOff(String name) {
      final s = said(name);
      if (s.isEmpty || s == 'off') return false;
      if (s == 'on') return true;
      problems.add('$name is on or off: read as off');
      return false;
    }

    int number(String name, int fallback, int most) {
      final s = said(name);
      if (s.isEmpty) return fallback;
      final n = RegExp(r'^[0-9]{1,15}$').hasMatch(s) ? int.parse(s) : -1;
      if (n < 1) {
        problems.add('$name is a whole number above nothing: its default is used');
        return fallback;
      }
      return n > most ? most : n;
    }

    const d = PublicConfig();
    return PublicConfig(
      on: onOff('GHOST_FED_PUBLIC'),
      watch: Duration(minutes: number('GHOST_FED_PUBLIC_WATCH_MINUTES', d.watch.inMinutes, 60 * 24 * 30)),
      eachRange: number('GHOST_FED_PUBLIC_EACH', d.eachRange, 1000),
      all: number('GHOST_FED_PUBLIC_ALL', d.all, 100000),
      share: onOff('GHOST_FED_SHARE_PUBLIC'),
      disk: number('GHOST_FED_PUBLIC_DISK', d.disk, 1 << 50),
    );
  }

  /// On an official relay: whether relays that ask may share with everyone through it (`GHOST_FED_PUBLIC=on`).
  final bool on;

  /// How long a relay's link must have stayed up, watched here, before it is admitted
  /// (`GHOST_FED_PUBLIC_WATCH_MINUTES`, a day by default); doubled for each time it was dropped, to a week at most.
  final Duration watch;

  /// How long a link may be down and its watch carry on when it comes back (a restart, a new address).
  final Duration grace;

  /// How many relays may be watched or admitted from one network range (`GHOST_FED_PUBLIC_EACH`: a /24 of IPv4, a /48
  /// of IPv6), and in all (`GHOST_FED_PUBLIC_ALL`).
  final int eachRange;
  final int all;

  /// How many may be watched or admitted from one wider range ([wideOf]: a /16 of IPv4, a /32 of IPv6): four ranges'
  /// worth.
  int get eachWide => eachRange * 4;

  /// On a relay hosted from an app: whether it shares with everyone on Uplink (`GHOST_FED_SHARE_PUBLIC=on`; the app
  /// sets it from `limits.json`'s `"public"`), and how much of its disk it gives them (`GHOST_FED_PUBLIC_DISK`).
  final bool share;
  final int disk;

  /// How long one that was dropped [drops] times must be watched.
  Duration watchAfter(int drops) {
    final ms = watch.inMilliseconds * (1 << min(drops, 8));
    return Duration(milliseconds: min(ms, max(watch.inMilliseconds, const Duration(days: 7).inMilliseconds)));
  }
}

/// The network range [place] is in, as the caps count it: an IPv4 address's /24, an IPv6 address's /48 (the hub's
/// places are already those: hub.dart, placeOf); '' where it has none (a connection made in this program).
String rangeOf(String place) {
  if (place.isEmpty) return '';
  if (place.endsWith('/48')) return place;
  final a = InternetAddress.tryParse(place);
  if (a == null) return '';
  final b = a.rawAddress;
  if (a.type == InternetAddressType.IPv4) return '${b[0]}.${b[1]}.${b[2]}.0/24';
  if (b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff) return '${b[12]}.${b[13]}.${b[14]}.0/24';
  return '${[for (var i = 0; i < 6; i += 2) ((b[i] << 8) | b[i + 1]).toRadixString(16)].join(':')}::/48';
}

/// The wider network [range] (from [rangeOf]) is in: an IPv4 /24's /16, an IPv6 /48's /32; '' for none. What one
/// provider hands out by the thousand: a /48 each from one tunnel broker's /32 filled every watch place there is
/// (audit of 2026-12-11, L7), so the wider range has a share too ([PublicConfig.eachWide]).
String wideOf(String range) {
  if (range.endsWith('/24')) {
    final p = range.split('.');
    return p.length < 2 ? '' : '${p[0]}.${p[1]}.0.0/16';
  }
  if (range.endsWith('::/48')) {
    final p = range.substring(0, range.length - 5).split(':');
    return p.length < 2 ? '' : '${p[0]}:${p[1]}::/32';
  }
  return '';
}

/// What a relay that asked to share with everyone is told: admitted (`public`), watched for so long yet (`waiting`),
/// or not taken (`full`, with why: its range or all).
class PublicVerdict {
  const PublicVerdict._(this.state, {this.wait = Duration.zero, this.why});
  const PublicVerdict.public() : this._('public');
  const PublicVerdict.waiting(Duration wait) : this._('waiting', wait: wait);
  const PublicVerdict.full(String why) : this._('full', why: why);
  final String state;
  final Duration wait;
  final String? why;

  bool get admitted => state == 'public';
  bool get watched => state == 'public' || state == 'waiting';

  /// What goes in the official relay's answer to its hello (contract, "Public standing").
  Map<String, Object?> get answer => switch (state) {
        'public' => {'public': 'public'},
        'waiting' => {'public': 'waiting', 'wait': wait.inMilliseconds},
        _ => {'public': 'full', 'why': ?why},
      };
}

class _Watched {
  _Watched(this.range, this.since);
  String range;
  DateTime since;
  DateTime? downAt;
  bool up = true;
  bool admitted = false;
  int drops = 0;
  DateTime? lastDrop;
}

/// The official relay's book of relays sharing with everyone: who is watched, since when, who is admitted, and who was
/// dropped. Everything it goes by is what this relay saw itself: when a link came and went, and where from.
class PublicBook {
  PublicBook(this.config, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final PublicConfig config;
  final DateTime Function() _now;
  final Map<String, _Watched> _w = {};

  /// Whether the relay named [relay] is admitted now.
  bool isPublic(String relay) => _w[relay]?.admitted ?? false;

  /// The relays admitted now.
  Iterable<String> get admitted => [for (final e in _w.entries) if (e.value.admitted && e.value.up) e.key];

  /// How many are admitted and how many are watched, for /mesh and the log.
  ({int admitted, int waiting}) get counts {
    var a = 0, w = 0;
    for (final x in _w.values) {
      if (!_holds(x, _now())) continue;
      x.admitted ? a++ : w++;
    }
    return (admitted: a, waiting: w);
  }

  /// Whether [x] holds a place under the caps: up, or down for less than [PublicConfig.grace].
  bool _holds(_Watched x, DateTime now) => x.up || (x.downAt != null && now.difference(x.downAt!) < config.grace);

  /// The relay named [relay] linked from [place] and asked to share with everyone: watched, admitted, or not taken.
  PublicVerdict hello(String relay, String place) {
    final now = _now();
    final range = rangeOf(place);
    if (!config.on) return const PublicVerdict.full('off');
    if (range.isEmpty) return const PublicVerdict.full('no address');
    var x = _w[relay];
    // Its place under the caps: the others watched or admitted from the same range, and in all.
    final inRange = _w.entries.where((e) => e.key != relay && e.value.range == range && _holds(e.value, now)).length;
    final inAll = _w.entries.where((e) => e.key != relay && _holds(e.value, now)).length;
    if (inRange >= config.eachRange) return const PublicVerdict.full('range');
    final wide = wideOf(range);
    if (wide.isNotEmpty && _w.entries.where((e) => e.key != relay && wideOf(e.value.range) == wide && _holds(e.value, now)).length >= config.eachWide) return const PublicVerdict.full('range');
    if (inAll >= config.all) return const PublicVerdict.full('all');
    if (x == null) {
      x = _w[relay] = _Watched(range, now);
    } else if (!_holds(x, now)) {
      // Down for longer than the grace: watched from the start again, and admitted no longer.
      x
        ..since = now
        ..admitted = false;
    }
    if (x.range != range) {
      // Moved to another range while watched: what it had earned is kept, its place is counted where it is now.
      x.range = range;
    }
    x
      ..up = true
      ..downAt = null;
    _admitIfDue(x, now);
    return x.admitted ? const PublicVerdict.public() : PublicVerdict.waiting(_left(x, now));
  }

  Duration _left(_Watched x, DateTime now) {
    final left = config.watchAfter(x.drops) - now.difference(x.since);
    return left.isNegative ? Duration.zero : left;
  }

  bool _admitIfDue(_Watched x, DateTime now) {
    if (x.admitted || !x.up || _left(x, now) > Duration.zero) return false;
    x.admitted = true;
    return true;
  }

  /// Its link closed.
  void down(String relay) {
    final x = _w[relay];
    if (x == null || !x.up) return;
    x
      ..up = false
      ..downAt = _now();
  }

  /// What the clock has done: those whose watch has run its course while their link stayed up are admitted now, to be
  /// told so (`admitted`); those admitted whose link has been down past the grace are admitted no longer, and what they
  /// held is to be placed again (`gone`). Those long gone are let go here too (one that was dropped is remembered for a
  /// month, so its next watch is longer).
  ({List<String> admitted, List<String> gone}) due() {
    final now = _now();
    final admitted = <String>[], gone = <String>[];
    for (final e in _w.entries) {
      if (_admitIfDue(e.value, now)) admitted.add(e.key);
      if (!_holds(e.value, now) && e.value.admitted) {
        e.value.admitted = false;
        gone.add(e.key);
      }
    }
    _w.removeWhere((_, x) => !_holds(x, now) && (x.drops == 0 || now.difference(x.lastDrop!) > const Duration(days: 30)));
    return (admitted: admitted, gone: gone);
  }

  /// It lost or refused what it was given: its standing is taken back, and it is watched from the start again, for
  /// longer than last time. True where it was admitted.
  bool drop(String relay) {
    final x = _w[relay];
    if (x == null) return false;
    final was = x.admitted;
    final now = _now();
    x
      ..admitted = false
      ..since = now
      ..drops = x.drops + 1
      ..lastDrop = now;
    return was;
  }

  /// How long the relay named [relay] has yet to be watched; null where it isn't watched.
  Duration? waitOf(String relay) {
    final x = _w[relay];
    if (x == null || x.admitted) return null;
    return _left(x, _now());
  }
}

// --- placement ------------------------------------------------------------------------------------------------------

/// What kind of relay may hold a copy: the official relay itself, a circle relay of the space's circle (stage 4), or a
/// public relay.
enum HolderKind { official, circle, public }

/// A relay that may hold a copy of a chunk, with how many bytes it has left for the room.
class Holder {
  const Holder(this.relay, this.kind, {this.left = 1 << 62});
  final String relay;
  final HolderKind kind;
  final int left;

  @override
  String toString() => '$relay(${kind.name})';
}

/// Where the copies of a chunk of [size] bytes go, from [candidates]: [copies] in all with the holders it is on
/// already ([kept]), those and [exclude] left out. The rules (docs/CIRCLE_RELAYS.md, section 8):
///
/// - At least one copy is never on a public relay: a public relay never holds the only copy of anything, and both
///   copies are never on public relays where a circle relay or an official relay can hold one. Where no circle relay
///   and no official relay can, nothing is placed on a public relay at all ([] is returned).
/// - A circle's own relays first, then the official relay for the first copy; the second on another circle relay
///   where there is one, else on a public relay (which saves the official relays the storage), else on the official
///   relay.
/// - Of public relays, the one with most room first.
List<Holder> placeCopies(List<Holder> candidates, {int size = 0, int copies = 2, List<Holder> kept = const [], Set<String> exclude = const {}}) {
  final out = <Holder>[];
  final skip = {...exclude, for (final k in kept) k.relay};
  final fits = [for (final c in candidates) if (c.left >= size && !skip.contains(c.relay)) c];
  int rank(Holder h) => h.kind == HolderKind.circle ? 0 : 1;
  final steady = [for (final c in fits) if (c.kind != HolderKind.public) c]..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : b.left - a.left);
  final public = [for (final c in fits) if (c.kind == HolderKind.public) c]..sort((a, b) => b.left - a.left);
  var want = copies - kept.length;
  if (want <= 0) return out;
  var hasSteady = kept.any((k) => k.kind != HolderKind.public);
  if (!hasSteady) {
    if (steady.isEmpty) return out;
    out.add(steady.removeAt(0));
    hasSteady = true;
    want--;
  }
  while (want > 0) {
    // A second circle relay before anything else; then a public relay; then the official relay again.
    final circle = steady.where((s) => s.kind == HolderKind.circle).firstOrNull;
    final next = circle ?? (public.isNotEmpty ? public.first : steady.firstOrNull);
    if (next == null) break;
    out.add(next);
    steady.remove(next);
    public.remove(next);
    want--;
  }
  return out;
}

/// The official relay's index of placed chunks: which relays hold each, by `room/hash`.
class ChunkIndex {
  final Map<String, List<Holder>> _holders = {};
  final Map<String, Set<String>> _byRelay = {};

  static String _key(String room, String hash) => '$room/$hash';

  List<Holder> holders(String room, String hash) => List.unmodifiable(_holders[_key(room, hash)] ?? const <Holder>[]);

  void placed(String room, String hash, Holder h) {
    final k = _key(room, hash);
    final list = _holders[k] ??= [];
    if (list.any((x) => x.relay == h.relay)) return;
    list.add(h);
    (_byRelay[h.relay] ??= {}).add(k);
  }

  void unplaced(String room, String hash, String relay) {
    final k = _key(room, hash);
    _holders[k]?.removeWhere((x) => x.relay == relay);
    if (_holders[k]?.isEmpty ?? false) _holders.remove(k);
    _byRelay[relay]?.remove(k);
    if (_byRelay[relay]?.isEmpty ?? false) _byRelay.remove(relay);
  }

  /// Every chunk [relay] holds, let go of here: what each is left on ([ChunkIndex.holders] after).
  List<({String room, String hash})> lose(String relay) {
    final keys = _byRelay.remove(relay) ?? const <String>{};
    final out = <({String room, String hash})>[];
    for (final k in keys) {
      _holders[k]?.removeWhere((x) => x.relay == relay);
      final slash = k.lastIndexOf('/');
      out.add((room: k.substring(0, slash), hash: k.substring(slash + 1)));
    }
    return out;
  }

  /// How many chunks [relay] holds, by this index.
  int heldBy(String relay) => _byRelay[relay]?.length ?? 0;

  /// Whether no copy of the chunk is on anything but public relays: never true while the rules hold.
  bool onlyPublic(String room, String hash) {
    final list = _holders[_key(room, hash)];
    return list != null && list.isNotEmpty && list.every((h) => h.kind == HolderKind.public);
  }
}

/// The answers to a chunk frame (stage 4's contract): kept, no room, or not there.
abstract final class Answer {
  static const ok = 'ok', full = 'full', gone = 'gone';
}

/// What moves chunks between relays: stage 4's `CircleRelayLink` put, get and del, over the link to each relay (and the
/// official relay's own store for itself). Each answers [Answer.ok], [Answer.full] or [Answer.gone]; one not linked or
/// not answering in time answers [Answer.gone].
abstract class ChunkMover {
  Future<String> put(String relay, String room, String hash, List<int> bytes);
  Future<(String, Uint8List?)> get(String relay, String room, String hash);
  Future<String> del(String relay, String room, String hash);
}

/// The official relay's placing of chunks: puts each on two holders by [placeCopies], fetches from whichever holds it,
/// and, when a relay is found to have lost something it was given, takes its standing back ([onLoss]) and places again
/// everything it held ([lost]).
class Placer {
  Placer({required this.mover, required this.candidates, ChunkIndex? index, this.onLoss}) : index = index ?? ChunkIndex();
  final ChunkMover mover;

  /// The holders a room's chunks may go on now: its circle's relays (stage 4), the official relay itself, and the
  /// public relays admitted ([PublicBook.admitted]).
  final List<Holder> Function(String room) candidates;
  final ChunkIndex index;

  /// Told when [relay] lost or refused a chunk it was given (before it is placed again elsewhere).
  final void Function(String relay)? onLoss;

  /// Puts [bytes] (named by [hash]) for [room] on two holders where it can; a holder that answers full is passed over
  /// for the next. The holders it went on: never only public ones.
  Future<List<Holder>> store(String room, String hash, List<int> bytes) => _place(room, hash, bytes, const []);

  Future<List<Holder>> _place(String room, String hash, List<int> bytes, List<Holder> kept, {String? not}) async {
    final tried = <String>{?not};
    final put = <Holder>[];
    while (true) {
      final pick = placeCopies(candidates(room), size: bytes.length, kept: [...kept, ...put], exclude: tried);
      if (pick.isEmpty) break;
      // One at a time, so a full answer is made up for before the rule about public copies is looked at again.
      final h = pick.first;
      tried.add(h.relay);
      if (await mover.put(h.relay, room, hash, bytes) == Answer.ok) {
        put.add(h);
        index.placed(room, hash, h);
      }
    }
    return put;
  }

  /// The chunk, from the first holder that hands back what it is named by; a holder that answers otherwise lost it, and
  /// is [lost].
  Future<Uint8List?> fetch(String room, String hash) async {
    final holders = [...index.holders(room, hash)]..sort((a, b) => a.kind.index - b.kind.index);
    for (final h in holders) {
      final (a, bytes) = await mover.get(h.relay, room, hash);
      if (a == Answer.ok && bytes != null && hexOf(sha256(bytes)) == hash) return bytes;
      await lost(h.relay);
    }
    return null;
  }

  /// [relay] lost or refused what it was given, or its standing is gone: [onLoss] is told, and every chunk it held is
  /// copied from a holder that still has it onto another, by the same rules. How many were placed again.
  Future<int> lost(String relay) async {
    final chunks = index.lose(relay);
    if (chunks.isEmpty) return 0;
    onLoss?.call(relay);
    var placed = 0;
    for (final c in chunks) {
      Uint8List? bytes;
      for (final h in index.holders(c.room, c.hash)) {
        final (a, b) = await mover.get(h.relay, c.room, c.hash);
        if (a == Answer.ok && b != null && hexOf(sha256(b)) == c.hash) {
          bytes = b;
          break;
        }
      }
      if (bytes == null) continue;
      final kept = index.holders(c.room, c.hash);
      final put = await _place(c.room, c.hash, bytes, [...kept], not: relay);
      placed += put.isEmpty ? 0 : 1;
    }
    return placed;
  }
}

// --- copies of history and held messages ----------------------------------------------------------------------------

/// What seals a copy of history or a held message before it goes to a public relay, and names it there: a key only
/// this official relay holds (`public-seal.key` in its folder). A public relay sees the room and the person a copy is
/// for only as [tag]s it can't read back, and the copy only as [seal]ed bytes, though what is in it is sealed on the
/// sender's device already, and holds the people's numbers it was sent between.
///
/// HMAC-SHA256 throughout: the bytes XORed with HMAC(enc, nonce | counter) blocks, then HMAC(mac, nonce | sealed)
/// after them (encrypt, then MAC).
class CopySeal {
  CopySeal(List<int> key) : _enc = _hmac(key, utf8.encode('public copy enc')), _mac = _hmac(key, utf8.encode('public copy mac')), _tag = _hmac(key, utf8.encode('public copy tag'));

  /// The key kept in [dir] (`public-seal.key`), made where there is none; one in memory where [dir] is null.
  factory CopySeal.inFolder(Directory? dir, {Random? random}) {
    final r = random ?? Random.secure();
    List<int> fresh() => [for (var i = 0; i < 32; i++) r.nextInt(256)];
    if (dir == null) return CopySeal(fresh());
    final f = File('${dir.path}/public-seal.key');
    try {
      final b = f.readAsBytesSync();
      if (b.length == 32) return CopySeal(b);
    } catch (_) {}
    final k = fresh();
    f.writeAsBytesSync(k, flush: true);
    return CopySeal(k);
  }

  final List<int> _enc, _mac, _tag;

  static List<int> _hmac(List<int> key, List<int> msg) {
    var k = key.length > 64 ? sha256(key) : key;
    k = [...k, ...List.filled(64 - k.length, 0)];
    final inner = sha256([for (final b in k) b ^ 0x36, ...msg]);
    return sha256([for (final b in k) b ^ 0x5c, ...inner]);
  }

  /// A name for [what] (a room's key, a person's number) a public relay keeps a copy under: the same each time, so
  /// copies of one room's history go together, and nothing it can turn back into [what].
  String tag(String what) => hexOf(_hmac(_tag, utf8.encode(what)));

  /// [bytes] sealed, with a fresh nonce from [random].
  Uint8List seal(List<int> bytes, {Random? random}) {
    final r = random ?? Random.secure();
    final nonce = [for (var i = 0; i < 16; i++) r.nextInt(256)];
    final out = Uint8List(16 + bytes.length + 32)..setRange(0, 16, nonce);
    _xor(nonce, bytes, out, 16);
    out.setRange(16 + bytes.length, out.length, _hmac(_mac, out.sublist(0, 16 + bytes.length)));
    return out;
  }

  /// What [sealed] holds; null where it was not sealed with this key, or was changed.
  Uint8List? open(List<int> sealed) {
    if (sealed.length < 48) return null;
    final body = sealed.sublist(0, sealed.length - 32);
    final mac = _hmac(_mac, body);
    var diff = 0;
    for (var i = 0; i < 32; i++) {
      diff |= mac[i] ^ sealed[sealed.length - 32 + i];
    }
    if (diff != 0) return null;
    final out = Uint8List(body.length - 16);
    _xor(body.sublist(0, 16), body.sublist(16), out, 0);
    return out;
  }

  void _xor(List<int> nonce, List<int> bytes, Uint8List out, int at) {
    for (var block = 0; block * 32 < bytes.length; block++) {
      final ks = _hmac(_enc, [...nonce, (block >> 24) & 255, (block >> 16) & 255, (block >> 8) & 255, block & 255]);
      for (var i = 0; i < 32 && block * 32 + i < bytes.length; i++) {
        out[at + block * 32 + i] = bytes[block * 32 + i] ^ ks[i];
      }
    }
  }
}

/// The frames an official relay sends a public relay (stage 4's, with `room` naming the space by its hash, or `"*"`
/// for history and held messages), each with an `id` its answer carries back:
/// `{"t":"chunk-ans","id":n,"a":"ok"|"full"|"gone","left"?:n,"bytes"?:base64,"copies"?:[base64,…]}`.
abstract final class PublicFrames {
  static Map<String, Object?> put(String room, String hash, List<int> bytes) => {'t': 'chunk-put', 'room': room, 'hash': hash, 'bytes': base64Encode(bytes)};
  static Map<String, Object?> get(String room, String hash) => {'t': 'chunk-get', 'room': room, 'hash': hash};
  static Map<String, Object?> del(String room, String hash) => {'t': 'chunk-del', 'room': room, 'hash': hash};
  static Map<String, Object?> room(String room) => {'t': 'chunk-room', 'room': room};

  /// A copy of a room's history: [name] the room's [CopySeal.tag], [frame] sealed with [CopySeal.seal].
  static Map<String, Object?> keep(String name, int at, List<int> frame) => {'t': 'history-put', 'room': '*', 'name': name, 'at': at, 'frame': base64Encode(frame)};

  /// A copy of a message held for someone away: [to] their [CopySeal.tag].
  static Map<String, Object?> hold(String to, int at, List<int> frame) => {'t': 'held-put', 'room': '*', 'to': to, 'at': at, 'frame': base64Encode(frame)};

  /// The copies kept under [name] (a room's tag, or a person's for held messages) since [since]: for an official relay
  /// that lost its own.
  static Map<String, Object?> copies(String name, int since) => {'t': 'copies-get', 'room': '*', 'name': name, 'since': since};

  /// The frames a public relay answers ([PublicStore.answer]).
  static const asked = {'chunk-put', 'chunk-get', 'chunk-del', 'chunk-room', 'history-put', 'held-put', 'copies-get'};
}

/// A public relay's side: what it keeps for everyone on Uplink, within the disk its keeper gave them
/// ([PublicConfig.disk]). Chunks on disk in [dir] where one is given (`public/` in the relay's folder), else in memory;
/// copies of history and held messages in memory, the oldest let go first, for 30 days at most.
class PublicStore {
  PublicStore({required this.capacity, this.dir, DateTime Function()? now}) : _now = now ?? DateTime.now {
    final d = dir;
    if (d == null) return;
    d.createSync(recursive: true);
    for (final f in d.listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(d.path.length + 1).split(Platform.pathSeparator);
      if (rel.length == 2 && _hex64.hasMatch(rel[0]) && _hex64.hasMatch(rel[1])) {
        final n = f.lengthSync();
        _sizes['${rel[0]}/${rel[1]}'] = n;
        used += n;
      }
    }
  }

  /// The public share's ceiling: what `limits.json`'s `"shares"` gives `"public"` of the disk (section 9). Set again by
  /// whatever divides the disk (stage 4 lends and reclaims room between the shares); what is past it stays until it
  /// is moved, and nothing new is taken until there is room.
  int capacity;
  final Directory? dir;
  final DateTime Function() _now;

  /// What the public share has left.
  int get left => max(0, capacity - used);

  static const keepCopiesFor = Duration(days: 30);
  static const mostChunk = 2 << 20;
  static const mostCopy = 128 << 10;

  int used = 0;
  final Map<String, int> _sizes = {};
  final Map<String, Uint8List> _mem = {};
  final Map<String, List<({int at, Uint8List frame})>> _copies = {};
  final List<({String name, int at, int size})> _copyOrder = [];

  /// What was kept for everyone, for the dashboard's line: chunks and copies, and bytes in all.
  ({int chunks, int copies, int bytes}) get counts => (chunks: _sizes.length, copies: _copyOrder.length, bytes: used);

  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');

  /// The answer to [frame], one of [PublicFrames.asked]; null for anything else.
  Map<String, Object?>? answer(Map frame) {
    final id = frame['id'];
    Map<String, Object?> out(String a, [Map<String, Object?> more = const {}]) => {'t': 'chunk-ans', 'id': id, 'a': a, ...more};
    Uint8List? bytesOf(Object? b) {
      if (b is! String) return null;
      try {
        return base64Decode(b);
      } catch (_) {
        return null;
      }
    }

    final room = frame['room'];
    final t = frame['t'];
    if (!PublicFrames.asked.contains(t) || id is! int) return null;
    // Chunks name their space; `chunk-room` may also name `"*"`, the public share as a whole, which is what each space
    // has too: everything here is the public share's.
    final chunkFrame = t is String && t.startsWith('chunk-');
    final roomOk = room is String && (_hex64.hasMatch(room) || (room == '*' && (!chunkFrame || t == 'chunk-room')));
    if (!roomOk) return out(Answer.gone);
    room as String;
    switch (t) {
      case 'chunk-put':
        final hash = frame['hash'], bytes = bytesOf(frame['bytes']);
        if (hash is! String || !_hex64.hasMatch(hash) || bytes == null || bytes.length > mostChunk || hexOf(sha256(bytes)) != hash) return out(Answer.gone);
        final k = '$room/$hash';
        if (_sizes.containsKey(k)) return out(Answer.ok, {'left': left});
        if (used + bytes.length > capacity) return out(Answer.full, {'left': left});
        _write(k, room, hash, bytes);
        return out(Answer.ok, {'left': left});
      case 'chunk-get':
        final hash = frame['hash'];
        if (hash is! String) return out(Answer.gone);
        final b = _read('$room/$hash', room, hash);
        return b == null ? out(Answer.gone) : out(Answer.ok, {'bytes': base64Encode(b)});
      case 'chunk-del':
        final hash = frame['hash'];
        if (hash is String) _delete('$room/$hash', room, hash);
        return out(Answer.ok, {'left': left});
      case 'chunk-room':
        return out(left > 0 ? Answer.ok : Answer.full, {'left': left});
      case 'history-put' || 'held-put':
        final name = t == 'history-put' ? frame['name'] : frame['to'];
        final at = frame['at'], bytes = bytesOf(frame['frame']);
        if (name is! String || !_hex64.hasMatch(name) || at is! int || bytes == null || bytes.length > mostCopy) return out(Answer.gone);
        _sweep();
        while (used + bytes.length > capacity && _copyOrder.isNotEmpty) {
          _dropOldestCopy();
        }
        if (used + bytes.length > capacity) return out(Answer.full);
        (_copies[name] ??= []).add((at: at, frame: bytes));
        _copyOrder.add((name: name, at: at, size: bytes.length));
        used += bytes.length;
        return out(Answer.ok, {'left': left});
      case 'copies-get':
        final name = frame['name'], since = frame['since'];
        if (name is! String || since is! int) return out(Answer.gone);
        final list = _copies[name] ?? const [];
        var size = 0;
        final copies = <String>[];
        for (final c in list.where((c) => c.at >= since)) {
          size += c.frame.length;
          if (size > 768 << 10) break;
          copies.add(base64Encode(c.frame));
        }
        return out(Answer.ok, {'copies': copies});
    }
    return null;
  }

  void _sweep() {
    final old = _now().subtract(keepCopiesFor).millisecondsSinceEpoch;
    while (_copyOrder.isNotEmpty && _copyOrder.first.at < old) {
      _dropOldestCopy();
    }
  }

  void _dropOldestCopy() {
    final c = _copyOrder.removeAt(0);
    final list = _copies[c.name];
    if (list != null && list.isNotEmpty) {
      list.removeAt(0);
      if (list.isEmpty) _copies.remove(c.name);
    }
    used -= c.size;
  }

  void _write(String k, String room, String hash, Uint8List bytes) {
    final d = dir;
    if (d == null) {
      _mem[k] = bytes;
    } else {
      Directory('${d.path}/$room').createSync(recursive: true);
      File('${d.path}/$room/$hash').writeAsBytesSync(bytes, flush: true);
    }
    _sizes[k] = bytes.length;
    used += bytes.length;
  }

  Uint8List? _read(String k, String room, String hash) {
    if (!_sizes.containsKey(k)) return null;
    final d = dir;
    if (d == null) return _mem[k];
    try {
      return File('${d.path}/$room/$hash').readAsBytesSync();
    } catch (_) {
      return null;
    }
  }

  void _delete(String k, String room, String hash) {
    final n = _sizes.remove(k);
    if (n == null) return;
    used -= n;
    _mem.remove(k);
    final d = dir;
    if (d != null) {
      try {
        File('${d.path}/$room/$hash').deleteSync();
      } catch (_) {}
    }
  }
}
