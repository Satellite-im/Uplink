import 'dart:convert';
import 'dart:typed_data';

import 'p256.dart';
import 'sha256.dart';

/// A move statement as the relay reads it: an identity saying it is retired in favour of a new one (the app's
/// docs/COMPROMISE_RECOVERY.md, section 2). Someone who thinks a device of theirs was copied makes new words and a new
/// identity, and the old identity signs that it moved, the new one countersigning, so neither half alone is a move:
///
///     {"v":1, "o": old name, "ok": old key (33 bytes, base64), "n": new name, "nk": new key,
///      "t": made (ms), "d": the account device id it was made on (32 hex) or "", "so": old signature, "sn": new}
///
/// What is signed ([signedBytes]): the words `ghost-move v1` and a newline, then the old name (16 bytes), the old key
/// (33), the new name (16), the new key (33), the time (8 bytes, big end first), and the device id as its length (1
/// byte) and its ASCII. [sn] signs the same bytes followed by [so]. Both P-256, as every identity signature is. The app
/// makes and checks the same bytes (lib/net/move_statement.dart there), and both are held to test/vectors/move_v1.json.
///
/// Nothing of the app's is used here: this folder's own P-256 and SHA-256.
class MoveStatement {
  MoveStatement._(this.o, this.ok, this.n, this.nk, this.t, this.d, this.so, this.sn, this.json);

  /// The old identity's name (the first 16 bytes of the SHA-256 of [ok], in hex) and its public key, 33 bytes.
  final String o;
  final Uint8List ok;

  /// The new identity's name and its public key.
  final String n;
  final Uint8List nk;

  /// When it was made, in milliseconds.
  final int t;

  /// The account device id it was made on, or '' from a device not on the account's list.
  final String d;

  /// The old key's signature over [signedBytes], and the new key's over the same bytes and [so]: r then s, 64 bytes.
  final Uint8List so;
  final Uint8List sn;

  /// The statement as it is said on the wire and kept: exactly what [read] reads back.
  final Map<String, Object> json;

  static const words = 'ghost-move v1\n';

  /// The furthest ahead of this relay's clock a statement's time may be.
  static const ahead = Duration(minutes: 10);

  /// The longest a statement is as JSON (it is about 400 bytes).
  static const maxJson = 1024;

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  /// The new key in base64, as a username's key is said (Handles, `whois`).
  String get newKey => base64Encode(nk);
  String get oldKey => base64Encode(ok);

  /// What the old key signs to say it moved to [n].
  static Uint8List signedBytes({required String o, required List<int> ok, required String n, required List<int> nk, required int t, required String d}) {
    final device = ascii.encode(d);
    return (BytesBuilder()
          ..add(utf8.encode(words))
          ..add(_unhex(o))
          ..add(ok)
          ..add(_unhex(n))
          ..add(nk)
          ..add((ByteData(8)..setUint64(0, t)).buffer.asUint8List())
          ..addByte(device.length)
          ..add(device))
        .toBytes();
  }

  /// What the new key signs: the old key's bytes and its signature.
  static Uint8List countersignedBytes(List<int> signed, List<int> so) => Uint8List.fromList([...signed, ...so]);

  /// The statement [json] is, where every part of it is as section 2 lays it out and both signatures check; else why
  /// not, in a word: `shape`, `name` (a key that doesn't make its name), `future` (more than [ahead] in front of [now]),
  /// `signature`. Everything else is looked at before the signatures, which alone cost anything.
  ///
  /// [verify] false passes over the signatures and the time ahead: for what this relay checked before it kept it.
  static ({MoveStatement? move, String? err}) read(Object? json, {required DateTime now, bool verify = true}) {
    ({MoveStatement? move, String? err}) no(String why) => (move: null, err: why);
    if (json is! Map || json['v'] != 1) return no('shape');
    final o = json['o'], ok = json['ok'], n = json['n'], nk = json['nk'], t = json['t'], d = json['d'], so = json['so'], sn = json['sn'];
    if (o is! String || ok is! String || n is! String || nk is! String || d is! String || so is! String || sn is! String) return no('shape');
    if (ok.length > 64 || nk.length > 64 || so.length > 128 || sn.length > 128) return no('shape');
    if (!_hex32.hasMatch(o) || !_hex32.hasMatch(n) || o == n) return no('shape');
    if (d.isNotEmpty && !_hex32.hasMatch(d)) return no('shape');
    if (t is! int || t < 0 || t > 0x1fffffffffffff) return no('shape');
    final Uint8List oldKey, newKey, oldSig, newSig;
    try {
      oldKey = base64Decode(ok);
      newKey = base64Decode(nk);
      oldSig = base64Decode(so);
      newSig = base64Decode(sn);
    } catch (_) {
      return no('shape');
    }
    if (oldKey.length != 33 || newKey.length != 33 || oldSig.length != 64 || newSig.length != 64) return no('shape');
    if (_nameOf(oldKey) != o || _nameOf(newKey) != n) return no('name');
    if (verify && t > now.add(ahead).millisecondsSinceEpoch) return no('future');
    final bytes = signedBytes(o: o, ok: oldKey, n: n, nk: newKey, t: t, d: d);
    if (verify && !P256.verify(oldKey, bytes, oldSig)) return no('signature');
    if (verify && !P256.verify(newKey, countersignedBytes(bytes, oldSig), newSig)) return no('signature');
    final kept = <String, Object>{'v': 1, 'o': o, 'ok': ok, 'n': n, 'nk': nk, 't': t, 'd': d, 'so': so, 'sn': sn};
    return (move: MoveStatement._(o, oldKey, n, newKey, t, d, oldSig, newSig, kept), err: null);
  }

  /// The statement [json] is, or null: [read] without why.
  static MoveStatement? check(Object? json, {required DateTime now}) => read(json, now: now).move;

  /// Whether [other] is this same statement (a repeat heard another way).
  bool same(MoveStatement other) => other.o == o && other.n == n && other.t == t && other.d == d && _eq(other.so, so) && _eq(other.sn, sn);

  /// Whether [json] is, field for field, this statement: a repeat known without checking a signature.
  bool sameAs(Object? json) {
    if (json is! Map) return false;
    for (final e in this.json.entries) {
      if (json[e.key] != e.value) return false;
    }
    return true;
  }

  static String _nameOf(List<int> key) => hexOf(sha256(key).sublist(0, 16));
  static List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// A statement that [oldScalar] moved to [newScalar], signed here: for the tests, which need someone to move.
  static Map<String, Object> make(List<int> oldScalar, List<int> newScalar, {required int t, String d = '', required List<int> Function() nonce}) {
    final ok = P256.publicOf(oldScalar), nk = P256.publicOf(newScalar);
    final o = _nameOf(ok), n = _nameOf(nk);
    final bytes = signedBytes(o: o, ok: ok, n: n, nk: nk, t: t, d: d);
    final so = P256.sign(oldScalar, bytes, nonce());
    final sn = P256.sign(newScalar, countersignedBytes(bytes, so), nonce());
    return {'v': 1, 'o': o, 'ok': base64Encode(ok), 'n': n, 'nk': base64Encode(nk), 't': t, 'd': d, 'so': base64Encode(so), 'sn': base64Encode(sn)};
  }
}
