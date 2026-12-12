import 'dart:typed_data';

import 'crypto.dart';
import 'keccak.dart';
import 'ml_kem_native.dart';

/// ML-KEM-768, the key encapsulation of NIST FIPS 203 (August 2024; the final standard, not round-3 Kyber), in
/// pure Dart. It is the half of forward secrecy's one-off keys (lib/net/forward_secrecy.dart) that a quantum computer
/// can't undo: the two ends make one secret from P-256 and one from this, and the key they use is made from both, so
/// it holds while either does.
///
/// Written from the standard's own algorithms, with its names: K-PKE.KeyGen, Encrypt and Decrypt (algorithms 13 to
/// 15) under ML-KEM's KeyGen_internal, Encaps_internal and Decaps_internal (16 to 18), the input checks of section 7,
/// and implicit rejection: a ciphertext that was changed decapsulates to J(z || c), a secret no one else knows,
/// never to an error an attacker could learn from. SHA3-256, SHA3-512, SHAKE-128 and SHAKE-256 are lib/net/keccak.dart's
/// (pointycastle's until 2026-12-05, and most of the time then); everything above them is here.
///
/// It must run in a browser too (the web build), where Dart's integers are JavaScript's numbers: exact only to 2^53,
/// and `<<`, `>>` and `&` keep 32 bits of them. So no value here goes past 2^44 and no shift or mask is used on one
/// past 2^31, except where [_web] picks a division by 2^32 instead; and the 64-bit Keccak is lib/net/keccak.dart's,
/// written for both.
///
/// test/ml_kem_test.dart holds it to two implementations made apart from it: Go 1.26's crypto/mlkem, whose keys,
/// ciphertexts, shared secrets and rejection values from fixed seeds tool/ml_kem_vectors.go writes to
/// test/vectors/ml_kem_768.json (with Go's own 100-round accumulated test), and OpenSSL 3.5 or later, asked live
/// for keys from seeds and to encapsulate to and decapsulate from this one.
///
/// Neither Dart nor JavaScript promises that anything takes the same time whatever the data, and nothing written in
/// them can. What can be done is done: decapsulation compares the whole re-encrypted ciphertext, with no early way
/// out, and picks the real secret or the rejection one with a mask, not an if; nothing branches on a secret;
/// Compress, where a division's timing gave keys away in other implementations (KyberSlash, 2023), multiplies and
/// shifts instead, and so does every reduction mod q ([_mod]).
///
/// So where the app's Rust core is there (a computer, Android), the work is done there instead ([usesNative];
/// lib/net/ml_kem_native.dart): Cryspen's libcrux-ml-kem (native/p2p, src/mlkem.rs), formally verified, constant time,
/// and quicker. The four functions below are the same either way, inputs, answers and errors; the Dart is the fallback
/// (a browser, an iPhone, a core from before) and the reference the core is held to, byte for byte
/// (test/ml_kem_native_test.dart). Seeds and messages come from [NetCrypto.randomBytes] either way.
class MlKem768 {
  MlKem768._();

  /// Whether this isolate does ML-KEM in the Rust core rather than in the Dart below: where the core is there with its
  /// three functions (a core from before them has none), and [debugNative] lets it. Each isolate asks for itself; its
  /// first ask opens the core there and looks the three up.
  static bool get usesNative => debugNative && MlKemNative.available;

  /// For tests: false has this isolate do ML-KEM in Dart even where the core is there, to hold one to the other. Per
  /// isolate, as every static is: a worker isolate keeps its own, true.
  static bool debugNative = true;

  /// Sizes, FIPS 203 table 3 for ML-KEM-768.
  static const int encapsulationKeyBytes = 1184;
  static const int decapsulationKeyBytes = 2400;
  static const int ciphertextBytes = 1088;
  static const int sharedSecretBytes = 32;
  static const int seedBytes = 64; // d || z

  /// ML-KEM.KeyGen_internal(d, z) with seed = d (32) || z (32): deterministic.
  static MlKemKeyPair keyPairFromSeed(Uint8List seed) {
    if (seed.length != seedBytes) throw ArgumentError('an ML-KEM-768 seed is $seedBytes bytes, not ${seed.length}');
    if (usesNative) {
      final ek = Uint8List(encapsulationKeyBytes), dk = Uint8List(decapsulationKeyBytes);
      if (MlKemNative.keyPair(seed, ek, dk) == MlKemNative.ok) return MlKemKeyPair(ek, dk);
      // Anything else is a bug the core caught: this key is made below instead.
    }
    final d = Uint8List.sublistView(seed, 0, 32), z = Uint8List.sublistView(seed, 32, 64);

    // K-PKE.KeyGen(d), algorithm 13. (ρ, σ) = G(d || k), k as one byte: the domain separation FIPS 203 added to
    // Kyber, so a seed makes a different key for each parameter set.
    final g = _g(d, Uint8List.fromList([_k]));
    final rho = Uint8List.sublistView(g, 0, 32), sigma = Uint8List.sublistView(g, 32, 64);
    final a = _matrix(rho);
    var n = 0;
    final s = [for (var i = 0; i < _k; i++) _cbd(_prf(sigma, n++))];
    final e = [for (var i = 0; i < _k; i++) _cbd(_prf(sigma, n++))];
    s.forEach(_ntt);
    e.forEach(_ntt);

    final ek = Uint8List(encapsulationKeyBytes);
    for (var i = 0; i < _k; i++) {
      // t̂ = Â ∘ ŝ + ê, a row at a time.
      final t = e[i];
      for (var j = 0; j < _k; j++) {
        _multiplyAdd(t, a[i * _k + j], s[j]);
      }
      _encode(t, 12, ek, 384 * i);
    }
    ek.setRange(_polysBytes, encapsulationKeyBytes, rho);

    // dk = dk_PKE || ek || H(ek) || z (algorithm 16).
    final dk = Uint8List(decapsulationKeyBytes);
    for (var i = 0; i < _k; i++) {
      _encode(s[i], 12, dk, 384 * i);
    }
    dk.setRange(_polysBytes, _polysBytes + encapsulationKeyBytes, ek);
    dk.setRange(_hAt, _zAt, _h(ek));
    dk.setRange(_zAt, decapsulationKeyBytes, z);
    return MlKemKeyPair(ek, dk);
  }

  /// A fresh key pair from a secure random seed; the seed is returned too, so it can be kept instead of the 2400-byte key.
  static ({Uint8List seed, MlKemKeyPair keys}) generate() {
    final seed = NetCrypto.randomBytes(seedBytes);
    return (seed: seed, keys: keyPairFromSeed(seed));
  }

  /// ML-KEM.Encaps(ek). [message] (32 bytes) only for tests: ML-KEM.Encaps_internal(ek, m). Throws ArgumentError when ek fails
  /// the FIPS 203 section 7.2 input checks (length; every coefficient decodes below q).
  static MlKemEncapsulation encapsulate(Uint8List encapsulationKey, {Uint8List? message}) {
    final ek = encapsulationKey;
    if (ek.length != encapsulationKeyBytes) throw ArgumentError('an ML-KEM-768 encapsulation key is $encapsulationKeyBytes bytes, not ${ek.length}');
    if (usesNative) {
      // The core makes the same checks (section 7.2's, in libcrux) before it encapsulates.
      if (message != null && message.length != 32) throw ArgumentError('an ML-KEM message is 32 bytes, not ${message.length}');
      final c = Uint8List(ciphertextBytes), k = Uint8List(sharedSecretBytes);
      final answer = MlKemNative.encapsulate(ek, message ?? NetCrypto.randomBytes(32), c, k);
      if (answer == MlKemNative.ok) return MlKemEncapsulation(c, k);
      if (answer == MlKemNative.badKey) throw ArgumentError('not an ML-KEM-768 encapsulation key: a coefficient is not below q');
      // Anything else is a bug the core caught: this one is done below instead.
    }
    // The modulus check: ByteEncode12(ByteDecode12(ek)) == ek, which is every 12-bit value below q, since
    // ByteDecode12 reduces mod q and only a value of q or more would come back different. ek is public, so this
    // may stop at the first.
    for (var at = 0; at < _polysBytes; at += 3) {
      if ((ek[at] | (ek[at + 1] & 0x0f) << 8) >= _q || (ek[at + 1] >> 4 | ek[at + 2] << 4) >= _q) {
        throw ArgumentError('not an ML-KEM-768 encapsulation key: a coefficient near byte $at is not below q');
      }
    }
    if (message != null && message.length != 32) throw ArgumentError('an ML-KEM message is 32 bytes, not ${message.length}');
    final m = message ?? NetCrypto.randomBytes(32);

    // Algorithm 17: (K, r) = G(m || H(ek)), c = K-PKE.Encrypt(ek, m, r).
    final g = _g(m, _h(ek));
    final c = _encrypt(ek, m, Uint8List.sublistView(g, 32, 64));
    return MlKemEncapsulation(c, Uint8List.fromList(Uint8List.sublistView(g, 0, 32)));
  }

  /// ML-KEM.Decaps(dk, c), with implicit rejection: a changed ciphertext gives J(z || c), never an error. Throws
  /// ArgumentError only for wrong lengths or a dk that fails the section 7.3 hash check.
  static Uint8List decapsulate(Uint8List decapsulationKey, Uint8List ciphertext) {
    final dk = decapsulationKey, c = ciphertext;
    if (c.length != ciphertextBytes) throw ArgumentError('an ML-KEM-768 ciphertext is $ciphertextBytes bytes, not ${c.length}');
    if (dk.length != decapsulationKeyBytes) throw ArgumentError('an ML-KEM-768 decapsulation key is $decapsulationKeyBytes bytes, not ${dk.length}');
    if (usesNative) {
      // The core makes the same hash check (section 7.3's, in libcrux) every time, and rejects implicitly as below.
      final k = Uint8List(sharedSecretBytes);
      final answer = MlKemNative.decapsulate(dk, c, k);
      if (answer == MlKemNative.ok) return k;
      if (answer == MlKemNative.badKey) throw ArgumentError('not an ML-KEM-768 decapsulation key: its H(ek) is not its encapsulation key\'s');
      // Anything else is a bug the core caught: this one is done below instead.
    }
    final ek = Uint8List.sublistView(dk, _polysBytes, _hAt);
    final h = Uint8List.sublistView(dk, _hAt, _zAt);
    final z = Uint8List.sublistView(dk, _zAt, decapsulationKeyBytes);
    // The hash check: the H(ek) kept in dk is ek's. Section 7.3 asks for it on every key decapsulated with; a key
    // whose halves were swapped or damaged is turned away here, not used to make wrong secrets.
    if (_differ(_h(ek), h) != 0) throw ArgumentError('not an ML-KEM-768 decapsulation key: its H(ek) is not its encapsulation key\'s');

    // Algorithm 18.
    final m = _decrypt(Uint8List.sublistView(dk, 0, _polysBytes), c);
    final g = _g(m, h);
    final kBar = _shake256(z, c, 32);
    final again = _encrypt(ek, m, Uint8List.sublistView(g, 32, 64));
    // 0xff when every byte of c is the re-encryption's, 0 when any differs: (0 - 1) >> 8 is -1, (1..255 - 1) >> 8 is 0.
    final keep = ((_differ(c, again) - 1) >> 8) & 0xff;
    final out = Uint8List(sharedSecretBytes);
    for (var i = 0; i < sharedSecretBytes; i++) {
      out[i] = kBar[i] ^ ((kBar[i] ^ g[i]) & keep);
    }
    return out;
  }

  // ML-KEM-768's parameters (FIPS 203, table 2): n = 256, q = 3329, k = 3, η1 = η2 = 2, du = 10, dv = 4.
  static const int _q = 3329, _k = 3, _du = 10, _dv = 4;

  // Where things sit: k polynomials of 384 bytes; in dk, H(ek) then z after dk_PKE and ek; in c, u's then v's.
  static const int _polysBytes = 384 * _k, _hAt = _polysBytes + encapsulationKeyBytes, _zAt = _hAt + 32;
  static const int _vAt = 32 * _du * _k;

  /// Whether this was compiled to JavaScript, where an integer is a double: there `1` and `1.0` are the same object.
  static const bool _web = identical(1, 1.0);

  // The hashes of section 4.1, lib/net/keccak.dart's. G = SHA3-512 (split in two by its callers), H = SHA3-256,
  // J(s) = SHAKE256(s, 32 bytes), PRF_η(s, b) = SHAKE256(s || b, 64η bytes).
  static Uint8List _g(Uint8List a, Uint8List b) => (Keccak.sha3_512()
        ..absorb(a)
        ..absorb(b))
      .read(64);

  static Uint8List _h(Uint8List a) => Keccak.sha3_256Of(a);

  static Uint8List _shake256(Uint8List a, Uint8List b, int length) => (Keccak.shake256()
        ..absorb(a)
        ..absorb(b))
      .read(length);

  static Uint8List _prf(Uint8List s, int b) => _shake256(s, Uint8List.fromList([b]), 64 * 2);

  /// Â, row by row (entry [i, j] at i * k + j), each entry SampleNTT(ρ || j || i): the column's index first, as
  /// algorithms 13 and 14 have it.
  static List<Uint16List> _matrix(Uint8List rho) => [
    for (var i = 0; i < _k; i++)
      for (var j = 0; j < _k; j++) _sampleNtt(rho, j, i),
  ];

  /// SampleNTT (algorithm 7): a polynomial in the NTT domain from SHAKE128(ρ || j || i), taking 12 bits at a time
  /// and keeping those below q. The XOF is read a block (168 bytes, 56 three-byte groups) at a time for as long as
  /// it takes. Three blocks are nearly always enough, but one entry in 120 needs a fourth (one key in 14, with nine
  /// entries), so there is no cap. lib/net/keccak.dart's SHAKE carries on from where the last read stopped
  /// (test/ml_kem_test.dart reads one in pieces against Go's, and holds a key that needs a fourth block to Go's).
  static Uint16List _sampleNtt(Uint8List rho, int j, int i) {
    final xof = Keccak.shake128()
      ..absorb(rho)
      ..absorbByte(j)
      ..absorbByte(i);
    final a = Uint16List(256);
    final block = Uint8List(168);
    var n = 0;
    while (n < 256) {
      xof.squeeze(block);
      for (var at = 0; at < block.length && n < 256; at += 3) {
        final d1 = block[at] | (block[at + 1] & 0x0f) << 8;
        final d2 = block[at + 1] >> 4 | block[at + 2] << 4;
        if (d1 < _q) a[n++] = d1;
        if (d2 < _q && n < 256) a[n++] = d2;
      }
    }
    return a;
  }

  /// SamplePolyCBD_2 (algorithm 8) from PRF_2's 128 bytes: each coefficient is (b0 + b1) - (b2 + b3) for its four
  /// bits, low bits first, so two to a byte. Without a branch or a division: a negative value gets q added by a mask.
  static Uint16List _cbd(Uint8List bytes) {
    final f = Uint16List(256);
    for (var i = 0; i < 128; i++) {
      final b = bytes[i];
      final lo = (b & 1) + (b >> 1 & 1) - (b >> 2 & 1) - (b >> 3 & 1);
      final hi = (b >> 4 & 1) + (b >> 5 & 1) - (b >> 6 & 1) - (b >> 7 & 1);
      f[2 * i] = lo + (lo >> 31 & _q);
      f[2 * i + 1] = hi + (hi >> 31 & _q);
    }
    return f;
  }

  /// [a] mod q for 0 <= a < 2q, without a branch: take q off, and put it back by a mask if that went below 0.
  static int _fold(int a) {
    final b = a - _q;
    return b + (b >> 31 & _q);
  }

  /// [a] mod q for 0 <= a < 2^26 (every product and sum of two products here is below 2^25), without a division: a
  /// division's time can follow its operands, and `%` by a constant is one wherever the compiler doesn't make it a
  /// multiplication, which nothing promises (KyberSlash; audit 2026-12-11, L6). Barrett's way, as [_compress] does it:
  /// ⌊a × ⌊2^32 / q⌋ / 2^32⌋ is a's quotient or one less, so what is left is below 2q and [_fold] finishes it. The
  /// product is below 2^47; on the web its top bits are taken by dividing by 2^32, which is exact for a double.
  static int _mod(int a) {
    final p = a * 1290167;
    return _fold(a - (_web ? p ~/ 0x100000000 : p >> 32) * _q);
  }

  /// [_mod], for test/ml_kem_test.dart to hold to `%` for every value it can meet.
  static int debugMod(int a) => _mod(a);

  /// ζ^BitRev7(i) for the NTT's layers, and ζ^(2·BitRev7(i) + 1) for multiplying in its domain, with ζ = 17
  /// (FIPS 203, appendix A).
  static final Uint16List _zetas = Uint16List.fromList([for (var i = 0; i < 128; i++) _power(_bitRev7(i))]);
  static final Uint16List _gammas = Uint16List.fromList([for (var i = 0; i < 128; i++) _power(2 * _bitRev7(i) + 1)]);

  static int _bitRev7(int i) {
    var r = 0;
    for (var b = 0; b < 7; b++) {
      r |= (i >> b & 1) << (6 - b);
    }
    return r;
  }

  static int _power(int e) {
    var r = 1;
    for (var n = 0; n < e; n++) {
      r = r * 17 % _q;
    }
    return r;
  }

  /// NTT (algorithm 9), in place. Every value stays below q, so every product is below 2^24.
  static void _ntt(Uint16List f) {
    var k = 1;
    for (var len = 128; len >= 2; len >>= 1) {
      for (var start = 0; start < 256; start += 2 * len) {
        final zeta = _zetas[k++];
        for (var j = start; j < start + len; j++) {
          final t = _mod(zeta * f[j + len]);
          f[j + len] = _fold(f[j] - t + _q);
          f[j] = _fold(f[j] + t);
        }
      }
    }
  }

  /// NTT⁻¹ (algorithm 10), in place, ending with the multiplication by 128⁻¹ = 3303 mod q.
  static void _inverseNtt(Uint16List f) {
    var k = 127;
    for (var len = 2; len <= 128; len <<= 1) {
      for (var start = 0; start < 256; start += 2 * len) {
        final zeta = _zetas[k--];
        for (var j = start; j < start + len; j++) {
          final t = f[j];
          f[j] = _fold(t + f[j + len]);
          f[j + len] = _mod(zeta * (f[j + len] - t + _q));
        }
      }
    }
    for (var j = 0; j < 256; j++) {
      f[j] = _mod(f[j] * 3303);
    }
  }

  /// [into] += [a] × [b] in the NTT domain: MultiplyNTTs (algorithm 11), 128 BaseCaseMultiply's (algorithm 12) of
  /// degree-one pieces, each mod X² - γ. The largest sum is two products below 2^24, so under 2^25.
  static void _multiplyAdd(Uint16List into, Uint16List a, Uint16List b) {
    for (var i = 0; i < 128; i++) {
      final a0 = a[2 * i], a1 = a[2 * i + 1], b0 = b[2 * i], b1 = b[2 * i + 1];
      final c0 = _mod(a0 * b0 + _mod(a1 * b1) * _gammas[i]);
      final c1 = _mod(a0 * b1 + a1 * b0);
      into[2 * i] = _fold(into[2 * i] + c0);
      into[2 * i + 1] = _fold(into[2 * i + 1] + c1);
    }
  }

  /// ByteEncode_d (algorithm 5): 256 values of [d] bits each, packed low bits first, into [out] at [at] (32d bytes).
  static void _encode(Uint16List f, int d, Uint8List out, int at) {
    var bits = 0, held = 0;
    for (var i = 0; i < 256; i++) {
      held |= f[i] << bits;
      bits += d;
      while (bits >= 8) {
        out[at++] = held & 0xff;
        held >>= 8;
        bits -= 8;
      }
    }
  }

  /// ByteDecode_d (algorithm 6): the 256 values of [d] bits packed in [b] from [at]. For d = 12 each is taken mod q,
  /// as the standard says; only a key that failed section 7's checks could hold one that needs it.
  static Uint16List _decode(Uint8List b, int at, int d) {
    final f = Uint16List(256);
    final mask = (1 << d) - 1;
    var bits = 0, held = 0;
    for (var i = 0; i < 256; i++) {
      while (bits < d) {
        held |= b[at++] << bits;
        bits += 8;
      }
      f[i] = d == 12 ? _fold(held & mask) : held & mask;
      held >>= d;
      bits -= d;
    }
    return f;
  }

  /// Compress_d (section 4.2.1): x × 2^d / q rounded to the nearest, a half up, mod 2^d. Not (x·2^d + 1664) ~/ q,
  /// though that is the same number: a division's time can follow its operands, and here x can be secret. Multiplying
  /// by 1290167 = ⌊2^32 / q⌋ and keeping the top bits gives the same answer for every x below q and every d up to 10
  /// (the test tries them all), with the product below 2^44. On the web, where `>>` would cut it to 32 bits first,
  /// the top bits are taken by dividing by 2^32, which is exact for a double.
  static int _compress(int x, int d) {
    final p = ((x << d) + 1665) * 1290167;
    return (_web ? p ~/ 0x100000000 : p >> 32) & ((1 << d) - 1);
  }

  /// [_compress], for test/ml_kem_test.dart to hold to the standard's rounding for every value.
  static int debugCompress(int x, int d) => _compress(x, d);

  /// Decompress_d (section 4.2.1): y × q / 2^d rounded to the nearest, a half up.
  static int _decompress(int y, int d) => (y * _q + (1 << (d - 1))) >> d;

  /// K-PKE.Encrypt(ek_PKE, m, r) (algorithm 14).
  static Uint8List _encrypt(Uint8List ek, Uint8List m, Uint8List r) {
    final t = [for (var i = 0; i < _k; i++) _decode(ek, 384 * i, 12)];
    final a = _matrix(Uint8List.sublistView(ek, _polysBytes, _polysBytes + 32));
    var n = 0;
    final y = [for (var i = 0; i < _k; i++) _cbd(_prf(r, n++))];
    final e1 = [for (var i = 0; i < _k; i++) _cbd(_prf(r, n++))];
    final e2 = _cbd(_prf(r, n++));
    y.forEach(_ntt);

    final c = Uint8List(ciphertextBytes);
    final packed = Uint16List(256);
    for (var i = 0; i < _k; i++) {
      // u = NTT⁻¹(Âᵀ ∘ ŷ) + e1: Âᵀ's row i is Â's column i, entries [j, i].
      final u = Uint16List(256);
      for (var j = 0; j < _k; j++) {
        _multiplyAdd(u, a[j * _k + i], y[j]);
      }
      _inverseNtt(u);
      for (var x = 0; x < 256; x++) {
        packed[x] = _compress(_fold(u[x] + e1[i][x]), _du);
      }
      _encode(packed, _du, c, 32 * _du * i);
    }
    // v = NTT⁻¹(t̂ᵀ ∘ ŷ) + e2 + μ, with μ = Decompress_1(m): each bit of m as 0 or ⌈q/2⌋ = 1665.
    final v = Uint16List(256);
    for (var j = 0; j < _k; j++) {
      _multiplyAdd(v, t[j], y[j]);
    }
    _inverseNtt(v);
    for (var x = 0; x < 256; x++) {
      final mu = _decompress(m[x >> 3] >> (x & 7) & 1, 1);
      packed[x] = _compress(_fold(_fold(v[x] + e2[x]) + mu), _dv);
    }
    _encode(packed, _dv, c, _vAt);
    return c;
  }

  /// K-PKE.Decrypt(dk_PKE, c) (algorithm 15): m = ByteEncode_1(Compress_1(v' - NTT⁻¹(ŝᵀ ∘ NTT(u')))).
  static Uint8List _decrypt(Uint8List dkPke, Uint8List c) {
    final w = Uint16List(256);
    for (var i = 0; i < _k; i++) {
      final u = _decode(c, 32 * _du * i, _du);
      for (var x = 0; x < 256; x++) {
        u[x] = _decompress(u[x], _du);
      }
      _ntt(u);
      _multiplyAdd(w, _decode(dkPke, 384 * i, 12), u);
    }
    _inverseNtt(w);
    final v = _decode(c, _vAt, _dv);
    final m = Uint8List(32);
    for (var x = 0; x < 256; x++) {
      final bit = _compress(_fold(_decompress(v[x], _dv) - w[x] + _q), 1);
      m[x >> 3] |= bit << (x & 7);
    }
    return m;
  }

  /// OR of every byte of [a] xor [b]'s (the same length): 0 only when they are equal, found with no early way out.
  static int _differ(Uint8List a, Uint8List b) {
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d;
  }
}

/// An ML-KEM-768 key pair: the 1184-byte encapsulation key, to hand out, and the 2400-byte decapsulation key, to keep
/// (or keep its 64-byte seed instead and make it again with [MlKem768.keyPairFromSeed]).
class MlKemKeyPair {
  const MlKemKeyPair(this.encapsulationKey, this.decapsulationKey);
  final Uint8List encapsulationKey;
  final Uint8List decapsulationKey;
}

/// What encapsulating to a key gives: the 1088-byte ciphertext, to send, and the 32-byte shared secret, to keep.
class MlKemEncapsulation {
  const MlKemEncapsulation(this.ciphertext, this.sharedSecret);
  final Uint8List ciphertext;
  final Uint8List sharedSecret;
}
