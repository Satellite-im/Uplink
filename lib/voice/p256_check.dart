import 'dart:typed_data';

import '../net/crypto.dart';

/// ECDSA on P-256 with SHA-256, checked only: what NetCrypto.verify answers, several times quicker, for the signatures
/// on a circle's messages (lib/voice/space_seals.dart), where a device coming in may be handed a thousand at once (Matt,
/// 2026-12-11: "start on the per-message author signatures").
///
/// NetCrypto.verify (pointycastle) adds points in affine coordinates, a modular inverse of a big integer at every step,
/// and took 25 to 30 ms a signature in a release build on a Mac, 100 ms or more in a browser: a newcomer's history of a
/// thousand messages would have been half a minute's work. Here the field is held in twelve limbs of 22 bits each in
/// Montgomery form, points in Jacobian coordinates, and the two products u1·G + u2·Q are made in one pass of windowed
/// non-adjacent forms (G's odd multiples worked out once): one inverse at the end, a few milliseconds a signature.
///
/// Only public values pass through it (a key, a message, a signature), so nothing here needs to take the same time
/// whatever it is given. Every product of two limbs is below 2^45, so the same arithmetic is exact in a browser, where
/// an int is a double, and on a computer or phone, where it is 64 bits; in a browser it divides where it would shift.
/// test/space_seals_test.dart holds it to NetCrypto.verify on signatures good and bad.
class P256 {
  P256._();

  /// Whether [signature] (r then s, 64 bytes) is the holder of [publicKey]'s (33 bytes, compressed) over [message].
  static bool verify(List<int> publicKey, List<int> message, List<int> signature) => verifyDigest(publicKey, NetCrypto.sha256(message), signature);

  /// The same, for a message already hashed with SHA-256 ([digest], 32 bytes).
  static bool verifyDigest(List<int> publicKey, List<int> digest, List<int> signature) {
    if (signature.length != 64 || digest.length != 32 || publicKey.length != 33) return false;
    final table = _tableOf(publicKey);
    if (table == null) return false;
    final r = _int(signature, 0, 32), s = _int(signature, 32, 64);
    if (r == BigInt.zero || s == BigInt.zero || r >= _nBig || s >= _nBig) return false;
    final w = s.modInverse(_nBig);
    final u1 = (_int(digest, 0, 32) * w) % _nBig, u2 = (r * w) % _nBig;
    final n1 = _naf(u1, _gWidth), n2 = _naf(u2, _qWidth);
    final acc = _Point()..inf = true;
    for (var i = n1.length - 1; i >= 0; i--) {
      _double(acc);
      final a = n1[i], b = n2[i];
      if (a != 0) _addTo(acc, a > 0 ? _g.plus[a >> 1] : _g.minus[(-a) >> 1]);
      if (b != 0) _addTo(acc, b > 0 ? table.plus[b >> 1] : table.minus[(-b) >> 1]);
    }
    if (acc.inf) return false;
    // x = X / Z², out of Montgomery form, then taken mod n and held to r.
    final z = _fromMont(acc.z);
    if (z == BigInt.zero) return false;
    final zi = z.modInverse(_pBig);
    final x = (_fromMont(acc.x) * zi % _pBig) * zi % _pBig;
    return x % _nBig == r;
  }

  // --- the field: 12 limbs of 22 bits, little end first, in Montgomery form (times R = 2^264, mod p) ----------------

  static const _bits = 22, _base = 1 << _bits, _mask = _base - 1, _limbs = 12;

  /// Whether ints are doubles here (a browser compiled to JavaScript): its bitwise operators keep only 32 bits.
  static const _web = identical(0, 0.0);

  static final BigInt _pBig = BigInt.parse('ffffffff00000001000000000000000000000000ffffffffffffffffffffffff', radix: 16);
  static final BigInt _nBig = BigInt.parse('ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551', radix: 16);
  static final BigInt _bBig = BigInt.parse('5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b', radix: 16);
  static final BigInt _gxBig = BigInt.parse('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296', radix: 16);
  static final BigInt _gyBig = BigInt.parse('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5', radix: 16);
  static final BigInt _rBig = BigInt.one << (_bits * _limbs);
  static final BigInt _rInv = _rBig.modInverse(_pBig);
  static final BigInt _sqrtPower = (_pBig + BigInt.one) >> 2;

  static final Uint32List _p = _toLimbs(_pBig);
  static final Uint32List _one = _toLimbs(_rBig % _pBig);

  static Uint32List _toLimbs(BigInt x) {
    final out = Uint32List(_limbs);
    final mask = BigInt.from(_mask);
    for (var i = 0; i < _limbs; i++) {
      out[i] = (x & mask).toInt();
      x >>= _bits;
    }
    return out;
  }

  static BigInt _fromLimbs(Uint32List a) {
    var x = BigInt.zero;
    for (var i = _limbs - 1; i >= 0; i--) {
      x = (x << _bits) + BigInt.from(a[i]);
    }
    return x;
  }

  static Uint32List _toMont(BigInt x) => _toLimbs((x * _rBig) % _pBig);
  static BigInt _fromMont(Uint32List a) => (_fromLimbs(a) * _rInv) % _pBig;

  static bool _isZero(Uint32List a) {
    for (var i = 0; i < _limbs; i++) {
      if (a[i] != 0) return false;
    }
    return true;
  }

  /// Whether [a] is at least p.
  static bool _atLeastP(Uint32List a) {
    final p = _p;
    for (var i = _limbs - 1; i >= 0; i--) {
      if (a[i] != p[i]) return a[i] > p[i];
    }
    return true;
  }

  /// [a] less p, where [a] is at least p (or carried past the top limbs).
  static void _lessP(Uint32List a) {
    final p = _p;
    var borrow = 0;
    for (var i = 0; i < _limbs; i++) {
      var d = a[i] - p[i] - borrow;
      if (d < 0) {
        d += _base;
        borrow = 1;
      } else {
        borrow = 0;
      }
      a[i] = d;
    }
  }

  /// [out] = [a] + [b] mod p; any of them may be the same list.
  static void _add(Uint32List out, Uint32List a, Uint32List b) {
    var carry = 0;
    for (var i = 0; i < _limbs; i++) {
      final s = a[i] + b[i] + carry;
      if (s >= _base) {
        out[i] = s - _base;
        carry = 1;
      } else {
        out[i] = s;
        carry = 0;
      }
    }
    if (_atLeastP(out)) _lessP(out);
  }

  /// [out] = [a] − [b] mod p; any of them may be the same list.
  static void _sub(Uint32List out, Uint32List a, Uint32List b) {
    var borrow = 0;
    for (var i = 0; i < _limbs; i++) {
      var d = a[i] - b[i] - borrow;
      if (d < 0) {
        d += _base;
        borrow = 1;
      } else {
        borrow = 0;
      }
      out[i] = d;
    }
    if (borrow == 0) return;
    final p = _p;
    var carry = 0;
    for (var i = 0; i < _limbs; i++) {
      final s = out[i] + p[i] + carry;
      if (s >= _base) {
        out[i] = s - _base;
        carry = 1;
      } else {
        out[i] = s;
        carry = 0;
      }
    }
  }

  /// [out] = [a]·[b]/R mod p (Montgomery, one limb at a time); any of them may be the same list. p is −1 mod 2^22, so
  /// the multiple of p that clears each lowest limb is that limb itself.
  static void _mul(Uint32List out, Uint32List a, Uint32List b) => _web ? _mulDoubles(out, a, b) : _mulInts(out, a, b);

  static final Int64List _wideInts = Int64List(_limbs + 2);

  /// [_mul] where an int is 64 bits: every sum below 2^46, carried by shifts.
  static void _mulInts(Uint32List out, Uint32List a, Uint32List b) {
    // Statics read once: a lazily made one is a call each time it is read.
    final t = _wideInts, p = _p;
    for (var k = 0; k < _limbs + 2; k++) {
      t[k] = 0;
    }
    for (var i = 0; i < _limbs; i++) {
      final ai = a[i];
      var c = 0;
      for (var j = 0; j < _limbs; j++) {
        final s = t[j] + ai * b[j] + c;
        t[j] = s & _mask;
        c = s >> _bits;
      }
      var s = t[_limbs] + c;
      t[_limbs] = s & _mask;
      t[_limbs + 1] = s >> _bits;
      final m = t[0];
      c = (t[0] + m * p[0]) >> _bits;
      for (var j = 1; j < _limbs; j++) {
        s = t[j] + m * p[j] + c;
        t[j - 1] = s & _mask;
        c = s >> _bits;
      }
      s = t[_limbs] + c;
      t[_limbs - 1] = s & _mask;
      t[_limbs] = t[_limbs + 1] + (s >> _bits);
      t[_limbs + 1] = 0;
    }
    for (var k = 0; k < _limbs; k++) {
      out[k] = t[k];
    }
    if (t[_limbs] != 0 || _atLeastP(out)) _lessP(out);
  }

  static final List<int> _wideDoubles = List<int>.filled(_limbs + 2, 0);

  /// [_mul] in a browser, where an int is a double: the same sums, each below 2^46 and so exact, carried by dividing.
  static void _mulDoubles(Uint32List out, Uint32List a, Uint32List b) {
    final t = _wideDoubles, p = _p;
    for (var k = 0; k < _limbs + 2; k++) {
      t[k] = 0;
    }
    for (var i = 0; i < _limbs; i++) {
      final ai = a[i];
      var c = 0;
      for (var j = 0; j < _limbs; j++) {
        final s = t[j] + ai * b[j] + c;
        c = s ~/ _base;
        t[j] = s - c * _base;
      }
      var s = t[_limbs] + c;
      c = s ~/ _base;
      t[_limbs] = s - c * _base;
      t[_limbs + 1] = c;
      final m = t[0];
      c = (t[0] + m * p[0]) ~/ _base;
      for (var j = 1; j < _limbs; j++) {
        s = t[j] + m * p[j] + c;
        c = s ~/ _base;
        t[j - 1] = s - c * _base;
      }
      s = t[_limbs] + c;
      c = s ~/ _base;
      t[_limbs - 1] = s - c * _base;
      t[_limbs] = t[_limbs + 1] + c;
      t[_limbs + 1] = 0;
    }
    for (var k = 0; k < _limbs; k++) {
      out[k] = t[k];
    }
    if (t[_limbs] != 0 || _atLeastP(out)) _lessP(out);
  }

  // --- points ------------------------------------------------------------------------------------------------------

  // Scratch for [_double] and [_addTo]: one check at a time (an isolate has its own).
  static final _t1 = Uint32List(_limbs), _t2 = Uint32List(_limbs), _t3 = Uint32List(_limbs), _t4 = Uint32List(_limbs);
  static final _t5 = Uint32List(_limbs), _t6 = Uint32List(_limbs), _t7 = Uint32List(_limbs), _t8 = Uint32List(_limbs);

  /// [p] doubled where it is (a = −3: dbl-2001-b).
  static void _double(_Point p) {
    if (p.inf) return;
    final delta = _t1, gamma = _t2, beta = _t3, alpha = _t4, u = _t5, v = _t6;
    _mul(delta, p.z, p.z);
    _mul(gamma, p.y, p.y);
    _mul(beta, p.x, gamma);
    _sub(u, p.x, delta);
    _add(v, p.x, delta);
    _mul(u, u, v);
    _add(alpha, u, u);
    _add(alpha, alpha, u);
    // Z3 = (Y + Z)² − γ − δ, before Y or Z is written.
    _add(u, p.y, p.z);
    _mul(u, u, u);
    _sub(u, u, gamma);
    _sub(p.z, u, delta);
    // X3 = α² − 8β.
    _mul(u, alpha, alpha);
    _add(v, beta, beta);
    _add(v, v, v);
    _add(beta, v, v);
    _sub(p.x, u, beta);
    // Y3 = α(4β − X3) − 8γ².
    _sub(v, v, p.x);
    _mul(v, alpha, v);
    _mul(gamma, gamma, gamma);
    _add(gamma, gamma, gamma);
    _add(gamma, gamma, gamma);
    _add(gamma, gamma, gamma);
    _sub(p.y, v, gamma);
    if (_isZero(p.z)) p.inf = true;
  }

  /// [q] added to [p], where [p] is.
  static void _addTo(_Point p, _Point q) {
    if (q.inf) return;
    if (p.inf) {
      p.copy(q);
      return;
    }
    final z1z1 = _t1, z2z2 = _t2, u1 = _t3, u2 = _t4, s1 = _t5, s2 = _t6, h = _t7, r = _t8;
    _mul(z1z1, p.z, p.z);
    _mul(z2z2, q.z, q.z);
    _mul(u1, p.x, z2z2);
    _mul(u2, q.x, z1z1);
    _mul(s1, p.y, q.z);
    _mul(s1, s1, z2z2);
    _mul(s2, q.y, p.z);
    _mul(s2, s2, z1z1);
    _sub(h, u2, u1);
    _sub(r, s2, s1);
    if (_isZero(h)) {
      if (_isZero(r)) {
        _double(p);
      } else {
        p.inf = true;
      }
      return;
    }
    // z1z1, z2z2 and u2 are done with: HH, HHH and V go in their place.
    final hh = z1z1, hhh = z2z2, v = u2;
    _mul(hh, h, h);
    _mul(hhh, h, hh);
    _mul(v, u1, hh);
    // X3 = r² − HHH − 2V.
    _mul(u1, r, r);
    _sub(u1, u1, hhh);
    _sub(u1, u1, v);
    _sub(p.x, u1, v);
    // Y3 = r(V − X3) − S1·HHH.
    _sub(v, v, p.x);
    _mul(v, r, v);
    _mul(s1, s1, hhh);
    _sub(p.y, v, s1);
    // Z3 = Z1·Z2·H.
    _mul(p.z, p.z, q.z);
    _mul(p.z, p.z, h);
  }

  // --- G and the keys --------------------------------------------------------------------------------------------

  static const _gWidth = 7, _qWidth = 5;

  /// G's odd multiples, 1G to 63G, and their negatives: worked out once.
  static final _Table _g = _Table.of(_Point.affine(_toMont(_gxBig), _toMont(_gyBig)), _gWidth);

  /// The newest keys' tables, by the key (hex): one person's messages come one after another.
  static final Map<String, _Table?> _keys = {};
  static const _keysKept = 128;

  static _Table? _tableOf(List<int> key) {
    final name = NetCrypto.hex(key);
    if (_keys.containsKey(name)) {
      final t = _keys.remove(name);
      return _keys[name] = t;
    }
    final q = _decompress(key);
    final t = q == null ? null : _Table.of(q, _qWidth);
    if (_keys.length >= _keysKept) _keys.remove(_keys.keys.first);
    return _keys[name] = t;
  }

  /// The point a compressed key names: x, and the root of x³ − 3x + b whose parity the first byte says. Null where
  /// [key] names no point on the curve.
  static _Point? _decompress(List<int> key) {
    final xy = _xy(key);
    return xy == null ? null : _Point.affine(_toMont(xy.x), _toMont(xy.y));
  }

  static ({BigInt x, BigInt y})? _xy(List<int> key) {
    if (key.length != 33 || (key[0] != 2 && key[0] != 3)) return null;
    final x = _int(key, 1, 33);
    if (x >= _pBig) return null;
    final rhs = (x * x * x - BigInt.from(3) * x + _bBig) % _pBig;
    var y = rhs.modPow(_sqrtPower, _pBig);
    if ((y * y) % _pBig != rhs) return null;
    if (y.isOdd != (key[0] == 3)) y = (_pBig - y) % _pBig;
    if (y == BigInt.zero) return null;
    return (x: x, y: y);
  }

  /// [key] (33 bytes, compressed) opened out: 04, then x, then y (65 bytes), as WebCrypto takes a key; null where it
  /// names no point on the curve.
  static Uint8List? uncompressed(List<int> key) {
    final xy = _xy(key);
    if (xy == null) return null;
    final out = Uint8List(65)..[0] = 4;
    for (var i = 0; i < 32; i++) {
      out[32 - i] = ((xy.x >> (8 * i)) & BigInt.from(0xff)).toInt();
      out[64 - i] = ((xy.y >> (8 * i)) & BigInt.from(0xff)).toInt();
    }
    return out;
  }

  static BigInt _int(List<int> bytes, int from, int to) {
    var x = BigInt.zero;
    for (var i = from; i < to; i++) {
      x = (x << 8) | BigInt.from(bytes[i]);
    }
    return x;
  }

  /// [k]'s width-[w] non-adjacent form, lowest digit first, 258 digits long: each odd and below 2^(w−1) in size, or
  /// nothing, and at least w − 1 nothings after each that is something.
  static List<int> _naf(BigInt k, int w) {
    const length = 258;
    final bits = Uint8List(length + _gWidth + 1);
    final hex = k.toRadixString(16);
    for (var i = 0; i < hex.length; i++) {
      final nibble = int.parse(hex[hex.length - 1 - i], radix: 16);
      for (var b = 0; b < 4; b++) {
        bits[i * 4 + b] = (nibble >> b) & 1;
      }
    }
    final out = List<int>.filled(length, 0);
    final half = 1 << (w - 1), full = 1 << w;
    var i = 0;
    while (i < length) {
      if (bits[i] == 0) {
        i++;
        continue;
      }
      var v = 0;
      for (var j = w - 1; j >= 0; j--) {
        v = v * 2 + bits[i + j];
        bits[i + j] = 0;
      }
      if (v >= half) {
        v -= full;
        // 2^w carried into the next bits.
        var c = i + w;
        while (bits[c] == 1) {
          bits[c] = 0;
          c++;
        }
        bits[c] = 1;
      }
      out[i] = v;
      i += w;
    }
    return out;
  }
}

/// A point in Jacobian coordinates (x = X/Z², y = Y/Z³), each in Montgomery form; [inf] the point at infinity.
class _Point {
  _Point();
  _Point.affine(Uint32List x, Uint32List y) {
    this.x.setAll(0, x);
    this.y.setAll(0, y);
    z.setAll(0, P256._one);
  }

  final x = Uint32List(P256._limbs), y = Uint32List(P256._limbs), z = Uint32List(P256._limbs);
  bool inf = false;

  void copy(_Point o) {
    x.setAll(0, o.x);
    y.setAll(0, o.y);
    z.setAll(0, o.z);
    inf = o.inf;
  }

  _Point clone() => _Point()..copy(this);

  _Point negated() {
    final out = clone();
    P256._sub(out.y, Uint32List(P256._limbs), y);
    return out;
  }
}

/// A point's odd multiples 1P, 3P, … (2^(w−1) − 1)P, and the same negated.
class _Table {
  _Table(this.plus, this.minus);
  final List<_Point> plus, minus;

  static _Table of(_Point p, int w) {
    final twice = p.clone();
    P256._double(twice);
    final plus = <_Point>[p.clone()];
    for (var i = 1; i < (1 << (w - 2)); i++) {
      plus.add(plus.last.clone());
      P256._addTo(plus.last, twice);
    }
    return _Table(plus, [for (final x in plus) x.negated()]);
  }
}
