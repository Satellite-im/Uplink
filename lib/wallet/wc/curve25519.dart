/// X25519 and Ed25519, which WalletConnect is built on and the app's own library (pointycastle) has neither of: the
/// key agreement a wallet and the app make their shared key by (RFC 7748), and the signature the app signs in to
/// WalletConnect's relay with (RFC 8032). Written here on Dart's big integers and held to both RFCs' own test vectors
/// (test/wallet_curve25519_test.dart).
///
/// Neither runs in constant time, as a library made for it would: big integers take as long as their digits. What is
/// done with them here is a key agreement once a pairing and a signature once a connection, on the person's own device,
/// with keys that guard no money: a wallet's own keys never leave the wallet, and every transfer is approved in it.
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha512;

// Powers, not shifts: the app's source keeps no shift of 32 bits or more anywhere (test/source_guards_test.dart), since
// in a browser such a shift of an ordinary integer is silently wrong, and these read as one at a glance.
final BigInt _p = BigInt.two.pow(255) - BigInt.from(19);
final BigInt _two = BigInt.two;

BigInt _le(List<int> bytes) {
  var v = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    v = (v << 8) | BigInt.from(bytes[i]);
  }
  return v;
}

Uint8List _bytes(BigInt v, int length) {
  final out = Uint8List(length);
  var x = v;
  final mask = BigInt.from(0xff);
  for (var i = 0; i < length; i++) {
    out[i] = (x & mask).toInt();
    x = x >> 8;
  }
  return out;
}

BigInt _inv(BigInt x) => x.modPow(_p - _two, _p);

/// X25519 (RFC 7748, section 5): keys are 32 bytes.
abstract final class X25519 {
  static final BigInt _a24 = BigInt.from(121665);
  static final Uint8List _base = Uint8List(32)..[0] = 9;

  /// The public key of the private key [scalar].
  static Uint8List publicKey(List<int> scalar) => multiply(scalar, _base);

  /// What two sides both arrive at: [scalar], one's own private key, on [point], the other's public key.
  static Uint8List multiply(List<int> scalar, List<int> point) {
    if (scalar.length != 32 || point.length != 32) throw ArgumentError('X25519 keys are 32 bytes');
    final k = Uint8List.fromList(scalar);
    k[0] &= 248;
    k[31] &= 127;
    k[31] |= 64;
    final u = Uint8List.fromList(point);
    u[31] &= 127;
    final scalarN = _le(k);
    final x1 = _le(u) % _p;
    var x2 = BigInt.one, z2 = BigInt.zero, x3 = x1, z3 = BigInt.one;
    var swap = false;
    for (var t = 254; t >= 0; t--) {
      final bit = (scalarN >> t).isOdd;
      if (swap != bit) {
        (x2, x3) = (x3, x2);
        (z2, z3) = (z3, z2);
      }
      swap = bit;
      final a = (x2 + z2) % _p, aa = (a * a) % _p;
      final b = (x2 - z2) % _p, bb = (b * b) % _p;
      final e = (aa - bb) % _p;
      final c = (x3 + z3) % _p, d = (x3 - z3) % _p;
      final da = (d * a) % _p, cb = (c * b) % _p;
      final sum = (da + cb) % _p, diff = (da - cb) % _p;
      x3 = (sum * sum) % _p;
      z3 = (x1 * ((diff * diff) % _p)) % _p;
      x2 = (aa * bb) % _p;
      z2 = (e * ((aa + _a24 * e) % _p)) % _p;
    }
    if (swap) {
      (x2, x3) = (x3, x2);
      (z2, z3) = (z3, z2);
    }
    return _bytes((x2 * _inv(z2)) % _p, 32);
  }
}

/// A point of Ed25519's curve in extended coordinates: x = X/Z, y = Y/Z, T = XY/Z.
typedef _Point = (BigInt x, BigInt y, BigInt z, BigInt t);

/// Ed25519 (RFC 8032, section 5.1): a key is made from 32 secret bytes (its seed), a signature is 64 bytes.
abstract final class Ed25519 {
  static final BigInt _l = BigInt.two.pow(252) + BigInt.parse('27742317777372353535851937790883648493');
  static final BigInt _d = (-BigInt.from(121665) * _inv(BigInt.from(121666))) % _p;
  static final BigInt _sqrtM1 = _two.modPow((_p - BigInt.one) >> 2, _p);
  static final _Point _zero = (BigInt.zero, BigInt.one, BigInt.one, BigInt.zero);
  static final _Point _b = () {
    final y = (BigInt.from(4) * _inv(BigInt.from(5))) % _p;
    final x = _recoverX(y, false)!;
    return (x, y, BigInt.one, (x * y) % _p);
  }();

  static _Point _add(_Point p, _Point q) {
    final a = ((p.$2 - p.$1) * (q.$2 - q.$1)) % _p;
    final b = ((p.$2 + p.$1) * (q.$2 + q.$1)) % _p;
    final c = (p.$4 * _two * _d % _p * q.$4) % _p;
    final d = (p.$3 * _two * q.$3) % _p;
    final e = b - a, f = d - c, g = d + c, h = b + a;
    return ((e * f) % _p, (g * h) % _p, (f * g) % _p, (e * h) % _p);
  }

  static _Point _mul(BigInt s, _Point p) {
    var q = _zero, base = p, n = s;
    while (n > BigInt.zero) {
      if (n.isOdd) q = _add(q, base);
      base = _add(base, base);
      n = n >> 1;
    }
    return q;
  }

  static BigInt? _recoverX(BigInt y, bool odd) {
    if (y >= _p) return null;
    final x2 = ((y * y - BigInt.one) * _inv((_d * y * y + BigInt.one) % _p)) % _p;
    if (x2 == BigInt.zero) return odd ? null : BigInt.zero;
    var x = x2.modPow((_p + BigInt.from(3)) >> 3, _p);
    if ((x * x - x2) % _p != BigInt.zero) x = (x * _sqrtM1) % _p;
    if ((x * x - x2) % _p != BigInt.zero) return null;
    if (x.isOdd != odd) x = _p - x;
    return x;
  }

  static Uint8List _encode(_Point p) {
    final zi = _inv(p.$3);
    final x = (p.$1 * zi) % _p, y = (p.$2 * zi) % _p;
    final out = _bytes(y, 32);
    if (x.isOdd) out[31] |= 0x80;
    return out;
  }

  static _Point? _decode(List<int> bytes) {
    if (bytes.length != 32) return null;
    final b = Uint8List.fromList(bytes);
    final odd = b[31] & 0x80 != 0;
    b[31] &= 0x7f;
    final y = _le(b);
    final x = _recoverX(y, odd);
    return x == null ? null : (x, y, BigInt.one, (x * y) % _p);
  }

  static (BigInt a, Uint8List prefix) _expand(List<int> seed) {
    if (seed.length != 32) throw ArgumentError('An Ed25519 seed is 32 bytes');
    final h = Uint8List.fromList(sha512.convert(seed).bytes);
    final a = Uint8List.sublistView(h, 0, 32);
    a[0] &= 248;
    a[31] &= 127;
    a[31] |= 64;
    return (_le(a), Uint8List.sublistView(h, 32, 64));
  }

  static BigInt _hashMod(List<List<int>> parts) => _le(sha512.convert([for (final p in parts) ...p]).bytes) % _l;

  /// The public key of the key made from [seed].
  static Uint8List publicKey(List<int> seed) => _encode(_mul(_expand(seed).$1, _b));

  /// The signature of [message] by the key made from [seed].
  static Uint8List sign(List<int> seed, List<int> message) {
    final (a, prefix) = _expand(seed);
    final public = _encode(_mul(a, _b));
    final r = _hashMod([prefix, message]);
    final rs = _encode(_mul(r, _b));
    final h = _hashMod([rs, public, message]);
    final s = (r + h * a) % _l;
    return Uint8List.fromList([...rs, ..._bytes(s, 32)]);
  }

  /// Whether [signature] is [publicKey]'s over [message].
  static bool verify(List<int> publicKey, List<int> message, List<int> signature) {
    if (signature.length != 64) return false;
    final a = _decode(publicKey), r = _decode(signature.sublist(0, 32));
    if (a == null || r == null) return false;
    final s = _le(signature.sublist(32));
    if (s >= _l) return false;
    final h = _hashMod([signature.sublist(0, 32), publicKey, message]);
    final left = _encode(_mul(s, _b)), right = _encode(_add(r, _mul(h, a)));
    for (var i = 0; i < 32; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}
