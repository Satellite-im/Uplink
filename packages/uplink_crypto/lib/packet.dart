import 'dart:convert';
import 'dart:typed_data';

import 'crypto.dart';

/// One thing said from one install to another over the routes (lib/net): a text, a receipt, "typing", a call being
/// set up. It is the same envelope whichever route carries it, and its [id] is how a second copy arriving by
/// another route is known for one.
class Envelope {
  Envelope({String? id, required this.kind, this.body = const {}, int? at, this.ack = true, this.fs})
      : id = id ?? NetCrypto.hex(NetCrypto.randomBytes(8)),
        at = at ?? DateTime.now().millisecondsSinceEpoch;

  /// Sixteen hex digits, made by the sender.
  final String id;

  /// What it is: `text`, `read`, `typing`, `call`, `room`, `hello`, `ack`. A kind this build does not know is
  /// passed over, not an error: a newer build may say more.
  final String kind;
  final Map<String, dynamic> body;

  /// When it was made, by the sender's clock, in milliseconds.
  final int at;

  /// Whether the sender wants to be told it arrived. Not for chatter (typing), nor for the telling itself.
  final bool ack;

  /// The sending device's forward-secrecy key, as it offers it (lib/net/forward_secrecy.dart, GMFB-26): `f` in the
  /// bytes, which a build from before passes over. Null where it offers none.
  final Map<String, dynamic>? fs;

  /// Nothing anyone wrote: a friend's profile, what they're playing, a vouch, "typing", a receipt. A route that holds
  /// packets for a closed app says so of it, so the app's check for something new while closed doesn't count it
  /// (GMFB-132, tintin: "on android if there is a new version I get a notification that i have a new message from a
  /// friend"; relay/lib/hub.dart toPeerQuiet). Anything not known to be so counts, as everything did.
  bool get nobodyWrote => switch (kind) {
        'buddy' => const {'me', 'bn', 'vo', 'ga'}.contains(body['s']),
        'vouch' || 'home' || 'typing' || 'ack' || 'ping' => true,
        _ => false,
      };

  /// This envelope with [bundle] as its [fs], the same in every other way.
  Envelope withFs(Map<String, dynamic>? bundle) => Envelope(id: id, kind: kind, body: body, at: at, ack: ack, fs: bundle);

  /// The envelope as bytes: JSON, with a key only for what says something (`n` where no answer is asked for).
  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode({'i': id, 'k': kind, 'a': at, if (body.isNotEmpty) 'b': body, if (!ack) 'n': 1, if (fs != null) 'f': fs})));

  static Envelope? decode(List<int> bytes) {
    try {
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final id = m['i'], kind = m['k'];
      if (id is! String || kind is! String || id.isEmpty || id.length > 64) return null;
      final f = m['f'];
      return Envelope(id: id, kind: kind, body: (m['b'] as Map?)?.cast<String, dynamic>() ?? const {}, at: (m['a'] as num?)?.toInt() ?? 0, ack: m['n'] != 1, fs: f is Map ? f.cast<String, dynamic>() : null);
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'Envelope($kind $id)';
}

/// An envelope as a route carries it: a byte saying how it is wrapped, who it is from (their name, 16 bytes), and
/// the envelope, sealed or not. A packet too long for a route (a data SMS holds 133 bytes) crosses in parts.
///
///     [version and flags][from, 16 bytes][the envelope, sealed with the pair's key or as it is]
///     [version and flags | part][from, 16 bytes][which packet, 4 bytes][part number][how many][a piece of the above's last field]
///
/// The flags: 1 sealed, 2 a part, 4 sealed for forward secrecy (lib/net/forward_secrecy.dart, GMFB-26), whose last
/// field is laid out as that file says, 8 passed on by a device of the account it was for to the account's own name,
/// unopened (never passed on again); 8 on a sealed packet that is not forward secret, sealed with the key of its own
/// direction ([Packet.directed]). A build from before takes a forward-secret packet for an ordinary sealed one,
/// can't open it, and drops it; it is only sent to devices that said they can open it.
class Packet {
  Packet._(this.from, this.sealed, this.payload, this.group, this.index, this.count, {this.fs = false, this.passed = false, this.directed = false});

  /// Sealed the old way with the key of its own direction ([NetCrypto.sealFrom]; audit 2026-12-11, M1): flag 8 on a
  /// sealed packet that is not forward secret, where the flag meant nothing before. A build from before takes it for
  /// an ordinary sealed one, can't open it, and drops it; it is only sent to devices that said they can open it.
  final bool directed;

  /// Passed on, unopened, by a device of the account it was for (flag 8).
  final bool passed;
  static const _passed = 8;

  // The first byte holds the version in its high four bits and these flags in its low. [head] is how many bytes
  // come before a whole packet's envelope, [partHead] before a part's piece.
  static const version = 1;
  static const _sealed = 1;
  static const _part = 2;
  static const _fs = 4;
  static const head = 17;
  static const partHead = head + 6;

  /// The sender's name (NetCrypto.idOf), 32 hex digits.
  final String from;
  final bool sealed;

  /// Sealed for forward secrecy, not with the pair's key alone.
  final bool fs;
  final Uint8List payload;

  /// For a part: which packet it is a piece of, which piece, and of how many. Null for a whole packet.
  final String? group;
  final int index;
  final int count;

  bool get isPart => group != null;

  /// A whole packet's bytes: one byte of version and flags, the sender's id, then [payload]. [fs] counts only with
  /// [sealed], and [passed] only with both.
  static Uint8List wrap({required String from, required bool sealed, required List<int> payload, bool fs = false, bool passed = false, bool directed = false}) {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(from)) throw ArgumentError('a sender is named by 32 hex digits');
    final eight = sealed && (fs ? passed : directed);
    return Uint8List.fromList([(version << 4) | (sealed ? _sealed : 0) | (sealed && fs ? _fs : 0) | (eight ? _passed : 0), ...NetCrypto.unhex(from), ...payload]);
  }

  /// [packet] as the pieces a route that carries at most [max] bytes at a time can take, or the packet itself where
  /// it fits. Null when it would take more than [maxParts].
  static List<Uint8List>? split(Uint8List packet, int max, {int maxParts = 255}) {
    if (packet.length <= max) return [packet];
    final room = max - partHead;
    if (room <= 0) return null;
    final body = packet.sublist(head);
    final count = (body.length / room).ceil();
    if (count > maxParts || count > 255) return null;
    final group = NetCrypto.randomBytes(4);
    return [
      for (var i = 0; i < count; i++)
        Uint8List.fromList([packet[0] | _part, ...packet.sublist(1, head), ...group, i, count, ...body.sublist(i * room, (i + 1) * room > body.length ? body.length : (i + 1) * room)]),
    ];
  }

  /// The packet [bytes] are, whole or a part; null for another version, or one cut short.
  static Packet? parse(List<int> bytes) {
    if (bytes.length < head + 1 || (bytes[0] >> 4) != version) return null;
    final from = NetCrypto.hex(bytes.sublist(1, head));
    final sealed = bytes[0] & _sealed != 0;
    final fs = sealed && bytes[0] & _fs != 0;
    final passed = fs && bytes[0] & _passed != 0;
    final directed = sealed && !fs && bytes[0] & _passed != 0;
    if (bytes[0] & _part == 0) return Packet._(from, sealed, Uint8List.fromList(bytes.sublist(head)), null, 0, 1, fs: fs, passed: passed, directed: directed);
    if (bytes.length < partHead + 1) return null;
    final count = bytes[head + 5], index = bytes[head + 4];
    if (count == 0 || index >= count) return null;
    return Packet._(from, sealed, Uint8List.fromList(bytes.sublist(partHead)), NetCrypto.hex(bytes.sublist(head, head + 4)), index, count, fs: fs, passed: passed, directed: directed);
  }
}

/// Puts a packet's parts back together as they arrive, in any order. Parts of a packet that never finishes are
/// dropped after [keepFor], and no more than [maxOpen] unfinished packets are held: a route anyone can send over
/// (SMS) must not be a way to fill the phone.
///
/// A part says who it is from and which packet it is a piece of, and nothing vouches for either until the whole is
/// opened. So where two different pieces claim one place, both are kept ([mostRivals] at most) and every way of putting
/// them together is handed back ([join], [mostWholes] at most) for whoever opens them to try: a forged piece then can't
/// take a real one's place and lose the message (audit 2026-12-11, L7).
///
/// And a packet is not finished by having a piece for every place, only by opening: whoever tries the joinings says so
/// ([opened]), and until then, or until [keepFor] is over, its pieces are kept and a piece that comes after is joined
/// with them. A forged piece that fills the last place before the real one comes then loses nothing (second audit,
/// 2026-12-12, L7).
class PartJoiner {
  PartJoiner({this.keepFor = const Duration(minutes: 10), this.maxOpen = 64, DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Duration keepFor;
  final int maxOpen;
  final DateTime Function() _now;
  final Map<String, _Open> _open = {};

  /// The most different pieces kept for one place, and the most ways of joining them handed back for one piece: of a
  /// forward-secret packet, which costs a key agreement to try, and ([mostCheapWholes]) of any other, which costs one
  /// pass of AES-GCM over a small packet. The second is every joining of five places with four rivals each, or of nine
  /// with one forged piece each.
  static const mostRivals = 4;
  static const mostWholes = 16;
  static const mostCheapWholes = 256;

  /// The whole packet once [part] is its last missing piece; null until then. Where pieces rivalled each other this is
  /// only the first way of joining them, and the packet is done with whether or not that was the right one: [join]
  /// gives them all, and keeps the pieces until one [opened].
  Packet? add(Packet part) {
    final whole = join(part).firstOrNull;
    if (whole != null) opened(part);
    return whole;
  }

  /// Every whole packet the pieces make with [part] in its place, once there is a piece for every place: one, unless
  /// two different pieces claimed the same place; none until then, and none for a piece that came before. The whole is
  /// what [part] says it is (sealed, and how), so a copy of a real piece that says otherwise is one more rival, not the
  /// last word. Only the joinings [part] is in are given: the others were given when their own last piece came.
  ///
  /// The pieces are kept until [opened] is told of one of them, or [keepFor] is over.
  List<Packet> join(Packet part) {
    if (!part.isPart) return [part];
    final now = _now();
    _open.removeWhere((_, o) => now.difference(o.since) > keepFor);
    final key = _key(part);
    var open = _open[key];
    if (open == null) {
      if (_open.length >= maxOpen) _open.remove(_open.keys.first);
      open = _open[key] = _Open(part.count, now);
    }
    if (open.count != part.count) return const [];
    final rivals = open.pieces[part.index] ??= [];
    if (rivals.any((p) => _same(p, part)) || rivals.length >= mostRivals) return const [];
    rivals.add(part);
    if (open.pieces.length < open.count) return const [];
    // Every choice of one piece for each other place, counted through like a number with a digit for each place; this
    // piece's place stays this piece.
    final wholes = <Packet>[];
    final pick = List<int>.filled(open.count, 0);
    pick[part.index] = rivals.length - 1;
    final most = part.fs ? mostWholes : mostCheapWholes;
    while (wholes.length < most) {
      wholes.add(Packet._(part.from, part.sealed, Uint8List.fromList([for (var i = 0; i < open.count; i++) ...open.pieces[i]![pick[i]].payload]), null, 0, 1, fs: part.fs, passed: part.passed, directed: part.directed));
      var i = 0;
      while (i < open.count) {
        if (i == part.index) {
          i++;
        } else if (++pick[i] == open.pieces[i]!.length) {
          pick[i++] = 0;
        } else {
          break;
        }
      }
      if (i == open.count) break;
    }
    return wholes;
  }

  /// One of the wholes [join] gave for [part] opened, or the packet is one nothing can be opened of (in the clear, or
  /// from someone no key is held for): its pieces are let go of.
  void opened(Packet part) {
    if (part.isPart) _open.remove(_key(part));
  }

  static String _key(Packet part) => '${part.from}:${part.group}';

  /// The same piece: the same bytes, said to be the same kind of packet.
  static bool _same(Packet a, Packet b) {
    if (a.sealed != b.sealed || a.fs != b.fs || a.passed != b.passed || a.directed != b.directed) return false;
    final x = a.payload, y = b.payload;
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }
}

/// The pieces of one packet come so far (each place's, and its rivals), how many there are to be, and when the first
/// came.
class _Open {
  _Open(this.count, this.since);
  final int count;
  final DateTime since;
  final Map<int, List<Packet>> pieces = {};
}
