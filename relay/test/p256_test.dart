import 'dart:convert';
import 'dart:math';

import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

List<int> unhex(String text) => [for (var i = 0; i + 1 < text.length; i += 2) int.parse(text.substring(i, i + 2), radix: 16)];

/// The check as it was before the audit of 2026-12-11 made it quicker (each multiple by itself, bit by bit, then
/// added): what the one in lib/p256.dart is held to, input for input.
class OldP256 {
  static final BigInt p = P256.p, n = P256.n;
  static final BigInt _b = BigInt.parse('5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b', radix: 16);
  static final BigInt _gx = BigInt.parse('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296', radix: 16);
  static final BigInt _gy = BigInt.parse('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5', radix: 16);
  static final BigInt _three = BigInt.from(3);
  static BigInt _int(List<int> bytes) => bytes.fold(BigInt.zero, (v, b) => (v << 8) | BigInt.from(b & 0xff));

  // A point as (X, Y, Z) with x = X/Z², y = Y/Z³; Z of nothing is the point at infinity.
  static List<BigInt> _double(List<BigInt> a) {
    final x = a[0], y = a[1], z = a[2];
    if (z == BigInt.zero || y == BigInt.zero) return [BigInt.one, BigInt.one, BigInt.zero];
    final delta = z * z % p;
    final gamma = y * y % p;
    final beta = x * gamma % p;
    final alpha = _three * (x - delta) * (x + delta) % p;
    final x3 = (alpha * alpha - BigInt.from(8) * beta) % p;
    final z3 = ((y + z) * (y + z) - gamma - delta) % p;
    final y3 = (alpha * (BigInt.from(4) * beta - x3) - BigInt.from(8) * gamma * gamma) % p;
    return [x3, y3, z3];
  }

  // The sum of two points; the same point twice is doubled, a point and its opposite is the point at infinity.
  static List<BigInt> _add(List<BigInt> a, List<BigInt> b) {
    if (a[2] == BigInt.zero) return b;
    if (b[2] == BigInt.zero) return a;
    final z1z1 = a[2] * a[2] % p;
    final z2z2 = b[2] * b[2] % p;
    final u1 = a[0] * z2z2 % p;
    final u2 = b[0] * z1z1 % p;
    final s1 = a[1] * b[2] * z2z2 % p;
    final s2 = b[1] * a[2] * z1z1 % p;
    final h = (u2 - u1) % p;
    final r = (s2 - s1) % p;
    if (h == BigInt.zero) return r == BigInt.zero ? _double(a) : [BigInt.one, BigInt.one, BigInt.zero];
    final hh = h * h % p;
    final hhh = h * hh % p;
    final v = u1 * hh % p;
    final x3 = (r * r - hhh - BigInt.two * v) % p;
    final y3 = (r * (v - x3) - s1 * hhh) % p;
    final z3 = a[2] * b[2] * h % p;
    return [x3, y3, z3];
  }

  // [point] added to itself [k] times, by doubling and adding from k's highest bit down.
  static List<BigInt> _times(List<BigInt> point, BigInt k) {
    var out = [BigInt.one, BigInt.one, BigInt.zero];
    for (var i = k.bitLength - 1; i >= 0; i--) {
      out = _double(out);
      if ((k >> i) & BigInt.one == BigInt.one) out = _add(out, point);
    }
    return out;
  }

  /// The point's own x and y, or null for the point at infinity.
  static (BigInt, BigInt)? _affine(List<BigInt> a) {
    if (a[2] == BigInt.zero) return null;
    final zi = a[2].modInverse(p);
    final zi2 = zi * zi % p;
    return (a[0] * zi2 % p, a[1] * zi2 * zi % p);
  }

  /// The point those 33 bytes name, or null when they are not one on the curve.
  static List<BigInt>? _point(List<int> key) {
    if (key.length != 33 || (key[0] != 2 && key[0] != 3)) return null;
    final x = _int(key.sublist(1));
    if (x >= p) return null;
    final rhs = (x * x * x - _three * x + _b) % p;
    // p is 3 mod 4, so a square root is rhs^((p+1)/4).
    var y = rhs.modPow((p + BigInt.one) >> 2, p);
    if (y * y % p != rhs) return null;
    if (y.isOdd != (key[0] == 3)) y = p - y;
    return [x, y, BigInt.one];
  }

  static bool verify(List<int> key, List<int> message, List<int> signature) {
    final q = _point(key);
    if (q == null || signature.length != 64) return false;
    final r = _int(signature.sublist(0, 32));
    final s = _int(signature.sublist(32));
    if (r <= BigInt.zero || r >= n || s <= BigInt.zero || s >= n) return false;
    final z = _int(sha256(message));
    final w = s.modInverse(n);
    final at = _affine(_add(_times([_gx, _gy, BigInt.one], z * w % n), _times(q, r * w % n)));
    return at != null && at.$1 % n == r;
  }
}

void main() {
  // RFC 6979, A.2.5: P-256 with SHA-256, the message "sample".
  final scalar = unhex('c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721');
  const x = '60fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6';
  final k = unhex('a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60');
  const r = 'efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716';
  const s = 'f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8';

  test('the public key of a private key, as the apps send it', () {
    // y of this key is odd (…a903 7c29 ends 9299 → 03).
    expect(hexOf(P256.publicOf(scalar)), '03$x');
    expect(P256.isKey(P256.publicOf(scalar)), isTrue);
  });

  test('a signature is the one the standard gives, and is taken', () {
    final sig = P256.sign(scalar, utf8.encode('sample'), k);
    expect(hexOf(sig), '$r$s');
    expect(P256.verify(P256.publicOf(scalar), utf8.encode('sample'), sig), isTrue);
  });

  test('a signature over other words, by another key, or changed, is not', () {
    final key = P256.publicOf(scalar);
    final sig = P256.sign(scalar, utf8.encode('sample'), k);
    expect(P256.verify(key, utf8.encode('simple'), sig), isFalse);
    expect(P256.verify(P256.publicOf(unhex('11' * 32)), utf8.encode('sample'), sig), isFalse);
    expect(P256.verify(key, utf8.encode('sample'), [...sig.sublist(0, 63), sig[63] ^ 1]), isFalse);
    expect(P256.verify(key, utf8.encode('sample'), List.filled(64, 0)), isFalse);
    expect(P256.verify(key, utf8.encode('sample'), sig.sublist(0, 60)), isFalse);
  });

  test('what is not a key is not taken for one', () {
    expect(P256.isKey([4, ...List.filled(32, 1)]), isFalse);
    expect(P256.isKey(List.filled(32, 2)), isFalse);
    // An x with no point on the curve over it.
    expect(P256.isKey([2, ...List.filled(31, 0), 5]) || P256.isKey([2, ...List.filled(31, 0), 6]) || P256.isKey([2, ...List.filled(31, 0), 7]), isTrue);
    expect([for (var i = 0; i < 16; i++) P256.isKey([2, ...List.filled(31, 0), i])].contains(false), isTrue);
  });

  test('the quicker check says of every input what the check before it said', () {
    final random = Random(20261211);
    List<int> bytes(int n) => List.generate(n, (_) => random.nextInt(256));
    List<int> be(BigInt v) => [for (var i = 31; i >= 0; i--) ((v >> (8 * i)) & BigInt.from(0xff)).toInt()];
    BigInt intOf(List<int> b) => b.fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x));
    var taken = 0, refused = 0;
    void same(List<int> key, List<int> message, List<int> sig) {
      final was = OldP256.verify(key, message, sig), now = P256.verify(key, message, sig);
      expect(now, was, reason: 'key ${hexOf(key)} message ${hexOf(message)} signature ${hexOf(sig)}');
      was ? taken++ : refused++;
    }

    // Keys of every kind: at random, and the ones whose multiples meet the base point's own (1, 2, 3, 15, 16, 17, and
    // the order less each), where a sum is a doubling or nothing at all.
    final scalars = [
      for (var i = 0; i < 24; i++) bytes(32),
      for (final d in [1, 2, 3, 15, 16, 17, 255, 256]) be(BigInt.from(d)),
      for (final d in [1, 2, 3, 15, 16, 17]) be(P256.n - BigInt.from(d)),
    ];
    for (final scalar in scalars) {
      final key = P256.publicOf(scalar);
      for (var i = 0; i < 4; i++) {
        final message = bytes(random.nextInt(80));
        final sig = P256.sign(scalar, message, bytes(32));
        same(key, message, sig);
        // Its twin (s and the order less s), which checks out too.
        same(key, message, [...sig.sublist(0, 32), ...be(P256.n - intOf(sig.sublist(32)))]);
        // One bit of the signature, of the message, of the key changed; another key's; r and s swapped.
        final bit = random.nextInt(512);
        same(key, message, [for (var j = 0; j < 64; j++) j == bit >> 3 ? sig[j] ^ (1 << (bit & 7)) : sig[j]]);
        same(key, [...message, 0], sig);
        same([key[0] ^ 1, ...key.sublist(1)], message, sig);
        same(P256.publicOf(bytes(32)), message, sig);
        same(key, message, [...sig.sublist(32), ...sig.sublist(0, 32)]);
        // Signatures of nothing but numbers: at random, and at the edges of what r and s may be.
        same(key, message, bytes(64));
        for (final r in [BigInt.zero, BigInt.one, P256.n - BigInt.one, P256.n, P256.n + BigInt.one, P256.p, (BigInt.one << 256) - BigInt.one]) {
          same(key, message, [...be(r), ...sig.sublist(32)]);
          same(key, message, [...sig.sublist(0, 32), ...be(r)]);
        }
        // Made so the two multiples are each other's opposite (the sum is nothing) or the same point (a doubling), for
        // a key that is d times the base point: r such that z + r·d is nothing, or z is r·d, by the order.
        final d = intOf(scalar) % P256.n, z = intOf(sha256(message)), di = d.modInverse(P256.n);
        for (final r in [(-z * di) % P256.n, (z * di) % P256.n]) {
          if (r == BigInt.zero) continue;
          same(key, message, [...be(r), ...be(BigInt.one)]);
          same(key, message, [...be(r), ...bytes(31), 1]);
        }
      }
    }
    // What is no key, and no signature.
    same(bytes(33), bytes(10), bytes(64));
    same([2, ...bytes(32)], bytes(10), bytes(64));
    same([4, ...bytes(32)], bytes(10), bytes(64));
    same([2, ...be(P256.p)], bytes(10), bytes(64));
    same(P256.publicOf(be(BigInt.two)), bytes(10), bytes(63));
    same(P256.publicOf(be(BigInt.two)), bytes(10), bytes(65));
    expect(taken, greaterThanOrEqualTo(scalars.length * 8));
    expect(refused, greaterThan(taken));
    // ignore: avoid_print
    print('p256: $taken taken and $refused refused, each as before');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
