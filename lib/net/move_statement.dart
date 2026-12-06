import 'dart:convert';
import 'dart:typed_data';

import 'crypto.dart';
import 'hub_carrier.dart' show NetSigner;

/// A move statement: an identity saying it is retired in favour of a new one (docs/COMPROMISE_RECOVERY.md, section 2;
/// Matt, 2026-12-06: "Start, safety numbers first", then the starting-over stages). Someone who thinks a device of
/// theirs was copied makes new words and a new identity from them, and the old identity signs that it moved, the new
/// one countersigning, so neither half alone is a move:
///
///     {"v":1, "o": old name, "ok": old key (33 bytes, base64), "n": new name, "nk": new key,
///      "t": made (ms), "d": the account device id it was made on (32 hex) or "", "so": old signature, "sn": new}
///
/// What is signed ([signedBytes]): the words `ghost-move v1` and a newline, then the old name (16 bytes), the old key
/// (33), the new name (16), the new key (33), the time (8 bytes, big end first), and the device id as its length (1
/// byte) and its ASCII. [sn] signs the same bytes followed by [so], so the new key agrees to this exact old signature.
/// Both are P-256 identity signatures. The relay checks the same bytes (stage 2), and both are held to
/// test/vectors/move_v1.json.
///
/// Reading one ([check]) is all a build of stage 1 does: what follows from it is lib/net/moves.dart's.
class MoveStatement {
  MoveStatement._(this.o, this.ok, this.n, this.nk, this.t, this.d, this.so, this.sn);

  /// The old identity's name (NetCrypto.idOf [ok]) and its public key, 33 bytes.
  final String o;
  final Uint8List ok;

  /// The new identity's name and its public key.
  final String n;
  final Uint8List nk;

  /// When it was made, in milliseconds.
  final int t;

  /// The account device id it was made on, or '' from a device not on the account's list (section 3: a listed move is
  /// ranked ahead of an unlisted one at the relay).
  final String d;

  /// The old key's signature over [signedBytes], and the new key's over the same bytes and [so]: r then s, 64 bytes.
  final Uint8List so;
  final Uint8List sn;

  static const words = 'ghost-move v1\n';

  /// The furthest ahead of this device's clock a statement's time may be.
  static const ahead = Duration(minutes: 10);

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  /// The new key in hex, as friends' keys are kept (Buddy.key).
  String get newKeyHex => NetCrypto.hex(nk);
  String get oldKeyHex => NetCrypto.hex(ok);

  /// What the old key signs to say it moved to [n].
  static Uint8List signedBytes({required String o, required List<int> ok, required String n, required List<int> nk, required int t, required String d}) {
    final device = ascii.encode(d);
    return (BytesBuilder()
          ..add(utf8.encode(words))
          ..add(NetCrypto.unhex(o))
          ..add(ok)
          ..add(NetCrypto.unhex(n))
          ..add(nk)
          // Eight bytes, big end first, without 64-bit arithmetic (a browser has none), as HomeRecord's.
          ..add([0, (t ~/ 0x1000000000000) & 0xff, (t ~/ 0x10000000000) & 0xff, (t ~/ 0x100000000) & 0xff, (t ~/ 0x1000000) & 0xff, (t ~/ 0x10000) & 0xff, (t ~/ 0x100) & 0xff, t & 0xff])
          ..addByte(device.length)
          ..add(device))
        .toBytes();
  }

  /// What the new key signs: the old key's bytes and its signature.
  static Uint8List countersignedBytes(Uint8List signed, List<int> so) => Uint8List.fromList([...signed, ...so]);

  /// The statement that [old] moved to [next], made on account device [device] ('' where it isn't on the list).
  static Future<MoveStatement> make(NetSigner old, NetSigner next, {String device = '', DateTime? now}) async {
    if (old.id == next.id) throw ArgumentError('an identity cannot move to itself');
    if (device.isNotEmpty && !_hex32.hasMatch(device)) throw ArgumentError('not an account device id');
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final bytes = signedBytes(o: old.id, ok: old.publicKey, n: next.id, nk: next.publicKey, t: t, d: device);
    final so = await old.sign(bytes);
    final sn = await next.sign(countersignedBytes(bytes, so));
    return MoveStatement._(old.id, old.publicKey, next.id, next.publicKey, t, device, so, sn);
  }

  /// The statement [json] is, where every part of it is as section 2 lays it out and both signatures check; null where
  /// it is not. [forOld] holds it to one old identity: a move said for a friend must be that friend's.
  static MoveStatement? check(Object? json, {DateTime? now, String? forOld}) {
    if (json is! Map || json['v'] != 1) return null;
    final o = json['o'], ok = json['ok'], n = json['n'], nk = json['nk'], t = json['t'], d = json['d'], so = json['so'], sn = json['sn'];
    if (o is! String || ok is! String || n is! String || nk is! String || d is! String || so is! String || sn is! String) return null;
    if (ok.length > 64 || nk.length > 64 || so.length > 128 || sn.length > 128) return null;
    if (forOld != null && o != forOld) return null;
    if (!_hex32.hasMatch(o) || !_hex32.hasMatch(n) || o == n) return null;
    if (d.isNotEmpty && !_hex32.hasMatch(d)) return null;
    if (t is! int || t < 0 || t > 0x1fffffffffffff) return null;
    if (t > (now ?? DateTime.now()).add(ahead).millisecondsSinceEpoch) return null;
    final Uint8List oldKey, newKey, oldSig, newSig;
    try {
      oldKey = base64Decode(ok);
      newKey = base64Decode(nk);
      oldSig = base64Decode(so);
      newSig = base64Decode(sn);
    } catch (_) {
      return null;
    }
    if (oldKey.length != 33 || newKey.length != 33 || oldSig.length != 64 || newSig.length != 64) return null;
    if (NetCrypto.idOf(oldKey) != o || NetCrypto.idOf(newKey) != n) return null;
    final bytes = signedBytes(o: o, ok: oldKey, n: n, nk: newKey, t: t, d: d);
    if (!NetCrypto.verifyOnce(oldKey, bytes, oldSig)) return null;
    if (!NetCrypto.verifyOnce(newKey, countersignedBytes(bytes, oldSig), newSig)) return null;
    return MoveStatement._(o, oldKey, n, newKey, t, d, oldSig, newSig);
  }

  Map<String, Object> toJson() => {'v': 1, 'o': o, 'ok': base64Encode(ok), 'n': n, 'nk': base64Encode(nk), 't': t, 'd': d, 'so': base64Encode(so), 'sn': base64Encode(sn)};

  /// Whether [other] is this same statement (a repeat heard another way).
  bool same(MoveStatement other) => other.o == o && other.n == n && other.t == t && other.d == d && _eq(other.so, so) && _eq(other.sn, sn);

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
