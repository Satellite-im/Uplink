import 'dart:typed_data';

/// SHA-3 and SHAKE (FIPS 202), for ML-KEM (lib/net/ml_kem.dart): Keccak-f[1600] written for speed in both of the
/// places the app's Dart runs.
///
/// pointycastle's Keccak keeps each 64-bit lane as an object of two halves and makes new ones as it goes, about 22 µs a
/// permutation on a Mac; ML-KEM-768 runs about 50 permutations for a key, an encapsulation or a decapsulation, so
/// hashing was most of its time (1.1 to 1.3 ms each, against Go's 25 µs). Here the 25 lanes are local variables and the
/// 24 rounds are unrolled (tool/keccak_gen.py writes [_permute64] and [_permute32]):
///
/// - on a phone or computer (the Dart VM, 64-bit integers that wrap), each lane is one int, kept in an [Int64List];
/// - in a browser (JavaScript, exact to 2^53 and with 32-bit `<<`, `>>>` and `&`), each lane is two 32-bit halves in a
///   [Uint32List], low then high, and no 64-bit literal is written anywhere (the round constants are halves too).
///
/// Which is used is decided when compiled ([_web]). test/keccak_test.dart holds both to pointycastle's SHA3-256,
/// SHA3-512, SHAKE128 and SHAKE256 for every length around each block's edge, and to FIPS 202's own examples.
class Keccak {
  /// A sponge of [rate] bytes (168 for SHAKE128, 136 for SHAKE256 and SHA3-256, 72 for SHA3-512) whose padding starts
  /// with [suffix] (0x1f for SHAKE, 0x06 for SHA-3).
  Keccak(this.rate, this.suffix) : _block = Uint8List(rate) {
    if (_web) {
      _s32 = Uint32List(50);
    } else {
      _s64 = Int64List(25);
    }
  }

  Keccak.shake128() : this(168, 0x1f);
  Keccak.shake256() : this(136, 0x1f);
  Keccak.sha3_256() : this(136, 0x06);
  Keccak.sha3_512() : this(72, 0x06);

  final int rate, suffix;

  /// Whether this was compiled to JavaScript, where `1` and `1.0` are the same object.
  static const bool _web = identical(1, 1.0);

  Int64List? _s64;
  Uint32List? _s32;

  /// Bytes taken in and not yet in the state (absorbing), or the block squeezed out and not yet handed over.
  final Uint8List _block;
  late final ByteData _view = ByteData.sublistView(_block);
  int _at = 0;
  bool _squeezing = false;

  /// Takes in [data] (from [start] to [end]).
  void absorb(Uint8List data, [int start = 0, int? end]) {
    if (_squeezing) throw StateError('a Keccak sponge takes nothing in once read');
    final stop = end ?? data.length;
    var i = start;
    while (i < stop) {
      final n = (rate - _at) < (stop - i) ? rate - _at : stop - i;
      _block.setRange(_at, _at + n, data, i);
      _at += n;
      i += n;
      if (_at == rate) {
        _xorBlock();
        _permute();
        _at = 0;
      }
    }
  }

  void absorbByte(int b) {
    if (_squeezing) throw StateError('a Keccak sponge takes nothing in once read');
    _block[_at++] = b;
    if (_at == rate) {
      _xorBlock();
      _permute();
      _at = 0;
    }
  }

  /// Writes the next [length] bytes of output into [out] at [offset]; reading carries on where the last read stopped.
  void squeeze(Uint8List out, [int offset = 0, int? length]) {
    final n = length ?? out.length - offset;
    if (!_squeezing) {
      // pad10*1 with the domain's suffix: the suffix's bits, then a 1 at the block's last bit.
      _block.fillRange(_at, rate, 0);
      _block[_at] ^= suffix;
      _block[rate - 1] ^= 0x80;
      _xorBlock();
      _permute();
      _squeezing = true;
      _readBlock();
      _at = 0;
    }
    var i = offset;
    final stop = offset + n;
    while (i < stop) {
      if (_at == rate) {
        _permute();
        _readBlock();
        _at = 0;
      }
      final k = (rate - _at) < (stop - i) ? rate - _at : stop - i;
      out.setRange(i, i + k, _block, _at);
      _at += k;
      i += k;
    }
  }

  /// [length] bytes of output, as a new list.
  Uint8List read(int length) {
    final out = Uint8List(length);
    squeeze(out);
    return out;
  }

  static Uint8List sha3_256Of(Uint8List data) => (Keccak.sha3_256()..absorb(data)).read(32);
  static Uint8List sha3_512Of(Uint8List data) => (Keccak.sha3_512()..absorb(data)).read(64);
  static Uint8List shake128Of(Uint8List data, int length) => (Keccak.shake128()..absorb(data)).read(length);
  static Uint8List shake256Of(Uint8List data, int length) => (Keccak.shake256()..absorb(data)).read(length);

  void _xorBlock() {
    final lanes = rate >> 3;
    if (_web) {
      final s = _s32!;
      for (var i = 0; i < lanes; i++) {
        s[2 * i] ^= _view.getUint32(8 * i, Endian.little);
        s[2 * i + 1] ^= _view.getUint32(8 * i + 4, Endian.little);
      }
    } else {
      final s = _s64!;
      for (var i = 0; i < lanes; i++) {
        s[i] ^= _view.getUint32(8 * i, Endian.little) | _view.getUint32(8 * i + 4, Endian.little) << 32;
      }
    }
  }

  void _readBlock() {
    final lanes = rate >> 3;
    if (_web) {
      final s = _s32!;
      for (var i = 0; i < lanes; i++) {
        _view.setUint32(8 * i, s[2 * i], Endian.little);
        _view.setUint32(8 * i + 4, s[2 * i + 1], Endian.little);
      }
    } else {
      final s = _s64!;
      for (var i = 0; i < lanes; i++) {
        final v = s[i];
        _view.setUint32(8 * i, v & 0xffffffff, Endian.little);
        _view.setUint32(8 * i + 4, v >>> 32, Endian.little);
      }
    }
  }

  void _permute() => _web ? _permute32(_s32!) : _permute64(_s64!);

  /// The round constants for the VM, made from [_rc32]'s halves.
  static final Int64List? _rc64 = _web ? null : Int64List.fromList([for (var i = 0; i < 24; i++) _rc32[2 * i] | _rc32[2 * i + 1] << 32]);

  static void _permute64(Int64List s) {
    var a0 = s[0]; var a1 = s[1]; var a2 = s[2]; var a3 = s[3]; var a4 = s[4]; var a5 = s[5]; var a6 = s[6]; var a7 = s[7]; var a8 = s[8]; var a9 = s[9]; var a10 = s[10]; var a11 = s[11]; var a12 = s[12]; var a13 = s[13]; var a14 = s[14]; var a15 = s[15]; var a16 = s[16]; var a17 = s[17]; var a18 = s[18]; var a19 = s[19]; var a20 = s[20]; var a21 = s[21]; var a22 = s[22]; var a23 = s[23]; var a24 = s[24];
    final rc = _rc64!;
    for (var round = 0; round < 24; round++) {
      final c0 = a0 ^ a5 ^ a10 ^ a15 ^ a20;
      final c1 = a1 ^ a6 ^ a11 ^ a16 ^ a21;
      final c2 = a2 ^ a7 ^ a12 ^ a17 ^ a22;
      final c3 = a3 ^ a8 ^ a13 ^ a18 ^ a23;
      final c4 = a4 ^ a9 ^ a14 ^ a19 ^ a24;
      final d0 = c4 ^ (c1 << 1 | c1 >>> 63);
      final d1 = c0 ^ (c2 << 1 | c2 >>> 63);
      final d2 = c1 ^ (c3 << 1 | c3 >>> 63);
      final d3 = c2 ^ (c4 << 1 | c4 >>> 63);
      final d4 = c3 ^ (c0 << 1 | c0 >>> 63);
      final b0 = (a0 ^ d0);
      final t5 = (a5 ^ d0); final b16 = t5 << 36 | t5 >>> 28;
      final t10 = (a10 ^ d0); final b7 = t10 << 3 | t10 >>> 61;
      final t15 = (a15 ^ d0); final b23 = t15 << 41 | t15 >>> 23;
      final t20 = (a20 ^ d0); final b14 = t20 << 18 | t20 >>> 46;
      final t1 = (a1 ^ d1); final b10 = t1 << 1 | t1 >>> 63;
      final t6 = (a6 ^ d1); final b1 = t6 << 44 | t6 >>> 20;
      final t11 = (a11 ^ d1); final b17 = t11 << 10 | t11 >>> 54;
      final t16 = (a16 ^ d1); final b8 = t16 << 45 | t16 >>> 19;
      final t21 = (a21 ^ d1); final b24 = t21 << 2 | t21 >>> 62;
      final t2 = (a2 ^ d2); final b20 = t2 << 62 | t2 >>> 2;
      final t7 = (a7 ^ d2); final b11 = t7 << 6 | t7 >>> 58;
      final t12 = (a12 ^ d2); final b2 = t12 << 43 | t12 >>> 21;
      final t17 = (a17 ^ d2); final b18 = t17 << 15 | t17 >>> 49;
      final t22 = (a22 ^ d2); final b9 = t22 << 61 | t22 >>> 3;
      final t3 = (a3 ^ d3); final b5 = t3 << 28 | t3 >>> 36;
      final t8 = (a8 ^ d3); final b21 = t8 << 55 | t8 >>> 9;
      final t13 = (a13 ^ d3); final b12 = t13 << 25 | t13 >>> 39;
      final t18 = (a18 ^ d3); final b3 = t18 << 21 | t18 >>> 43;
      final t23 = (a23 ^ d3); final b19 = t23 << 56 | t23 >>> 8;
      final t4 = (a4 ^ d4); final b15 = t4 << 27 | t4 >>> 37;
      final t9 = (a9 ^ d4); final b6 = t9 << 20 | t9 >>> 44;
      final t14 = (a14 ^ d4); final b22 = t14 << 39 | t14 >>> 25;
      final t19 = (a19 ^ d4); final b13 = t19 << 8 | t19 >>> 56;
      final t24 = (a24 ^ d4); final b4 = t24 << 14 | t24 >>> 50;
      a0 = b0 ^ (~b1 & b2);
      a1 = b1 ^ (~b2 & b3);
      a2 = b2 ^ (~b3 & b4);
      a3 = b3 ^ (~b4 & b0);
      a4 = b4 ^ (~b0 & b1);
      a5 = b5 ^ (~b6 & b7);
      a6 = b6 ^ (~b7 & b8);
      a7 = b7 ^ (~b8 & b9);
      a8 = b8 ^ (~b9 & b5);
      a9 = b9 ^ (~b5 & b6);
      a10 = b10 ^ (~b11 & b12);
      a11 = b11 ^ (~b12 & b13);
      a12 = b12 ^ (~b13 & b14);
      a13 = b13 ^ (~b14 & b10);
      a14 = b14 ^ (~b10 & b11);
      a15 = b15 ^ (~b16 & b17);
      a16 = b16 ^ (~b17 & b18);
      a17 = b17 ^ (~b18 & b19);
      a18 = b18 ^ (~b19 & b15);
      a19 = b19 ^ (~b15 & b16);
      a20 = b20 ^ (~b21 & b22);
      a21 = b21 ^ (~b22 & b23);
      a22 = b22 ^ (~b23 & b24);
      a23 = b23 ^ (~b24 & b20);
      a24 = b24 ^ (~b20 & b21);
      a0 ^= rc[round];
    }
    s[0] = a0; s[1] = a1; s[2] = a2; s[3] = a3; s[4] = a4; s[5] = a5; s[6] = a6; s[7] = a7; s[8] = a8; s[9] = a9; s[10] = a10; s[11] = a11; s[12] = a12; s[13] = a13; s[14] = a14; s[15] = a15; s[16] = a16; s[17] = a17; s[18] = a18; s[19] = a19; s[20] = a20; s[21] = a21; s[22] = a22; s[23] = a23; s[24] = a24;
  }

  static void _permute32(Uint32List s) {
    var l0 = s[0], h0 = s[1]; var l1 = s[2], h1 = s[3]; var l2 = s[4], h2 = s[5]; var l3 = s[6], h3 = s[7]; var l4 = s[8], h4 = s[9]; var l5 = s[10], h5 = s[11]; var l6 = s[12], h6 = s[13]; var l7 = s[14], h7 = s[15]; var l8 = s[16], h8 = s[17]; var l9 = s[18], h9 = s[19]; var l10 = s[20], h10 = s[21]; var l11 = s[22], h11 = s[23]; var l12 = s[24], h12 = s[25]; var l13 = s[26], h13 = s[27]; var l14 = s[28], h14 = s[29]; var l15 = s[30], h15 = s[31]; var l16 = s[32], h16 = s[33]; var l17 = s[34], h17 = s[35]; var l18 = s[36], h18 = s[37]; var l19 = s[38], h19 = s[39]; var l20 = s[40], h20 = s[41]; var l21 = s[42], h21 = s[43]; var l22 = s[44], h22 = s[45]; var l23 = s[46], h23 = s[47]; var l24 = s[48], h24 = s[49];
    for (var round = 0; round < 24; round++) {
      final cl0 = l0 ^ l5 ^ l10 ^ l15 ^ l20;
      final ch0 = h0 ^ h5 ^ h10 ^ h15 ^ h20;
      final cl1 = l1 ^ l6 ^ l11 ^ l16 ^ l21;
      final ch1 = h1 ^ h6 ^ h11 ^ h16 ^ h21;
      final cl2 = l2 ^ l7 ^ l12 ^ l17 ^ l22;
      final ch2 = h2 ^ h7 ^ h12 ^ h17 ^ h22;
      final cl3 = l3 ^ l8 ^ l13 ^ l18 ^ l23;
      final ch3 = h3 ^ h8 ^ h13 ^ h18 ^ h23;
      final cl4 = l4 ^ l9 ^ l14 ^ l19 ^ l24;
      final ch4 = h4 ^ h9 ^ h14 ^ h19 ^ h24;
      final dl0 = cl4 ^ ((cl1 << 1 | ch1 >>> 31) & 0xffffffff);
      final dh0 = ch4 ^ ((ch1 << 1 | cl1 >>> 31) & 0xffffffff);
      final dl1 = cl0 ^ ((cl2 << 1 | ch2 >>> 31) & 0xffffffff);
      final dh1 = ch0 ^ ((ch2 << 1 | cl2 >>> 31) & 0xffffffff);
      final dl2 = cl1 ^ ((cl3 << 1 | ch3 >>> 31) & 0xffffffff);
      final dh2 = ch1 ^ ((ch3 << 1 | cl3 >>> 31) & 0xffffffff);
      final dl3 = cl2 ^ ((cl4 << 1 | ch4 >>> 31) & 0xffffffff);
      final dh3 = ch2 ^ ((ch4 << 1 | cl4 >>> 31) & 0xffffffff);
      final dl4 = cl3 ^ ((cl0 << 1 | ch0 >>> 31) & 0xffffffff);
      final dh4 = ch3 ^ ((ch0 << 1 | cl0 >>> 31) & 0xffffffff);
      final tl0 = l0 ^ dl0, th0 = h0 ^ dh0;
      final bl0 = tl0, bh0 = th0;
      final tl5 = l5 ^ dl0, th5 = h5 ^ dh0;
      final bl16 = (th5 << 4 | tl5 >>> 28) & 0xffffffff, bh16 = (tl5 << 4 | th5 >>> 28) & 0xffffffff;
      final tl10 = l10 ^ dl0, th10 = h10 ^ dh0;
      final bl7 = (tl10 << 3 | th10 >>> 29) & 0xffffffff, bh7 = (th10 << 3 | tl10 >>> 29) & 0xffffffff;
      final tl15 = l15 ^ dl0, th15 = h15 ^ dh0;
      final bl23 = (th15 << 9 | tl15 >>> 23) & 0xffffffff, bh23 = (tl15 << 9 | th15 >>> 23) & 0xffffffff;
      final tl20 = l20 ^ dl0, th20 = h20 ^ dh0;
      final bl14 = (tl20 << 18 | th20 >>> 14) & 0xffffffff, bh14 = (th20 << 18 | tl20 >>> 14) & 0xffffffff;
      final tl1 = l1 ^ dl1, th1 = h1 ^ dh1;
      final bl10 = (tl1 << 1 | th1 >>> 31) & 0xffffffff, bh10 = (th1 << 1 | tl1 >>> 31) & 0xffffffff;
      final tl6 = l6 ^ dl1, th6 = h6 ^ dh1;
      final bl1 = (th6 << 12 | tl6 >>> 20) & 0xffffffff, bh1 = (tl6 << 12 | th6 >>> 20) & 0xffffffff;
      final tl11 = l11 ^ dl1, th11 = h11 ^ dh1;
      final bl17 = (tl11 << 10 | th11 >>> 22) & 0xffffffff, bh17 = (th11 << 10 | tl11 >>> 22) & 0xffffffff;
      final tl16 = l16 ^ dl1, th16 = h16 ^ dh1;
      final bl8 = (th16 << 13 | tl16 >>> 19) & 0xffffffff, bh8 = (tl16 << 13 | th16 >>> 19) & 0xffffffff;
      final tl21 = l21 ^ dl1, th21 = h21 ^ dh1;
      final bl24 = (tl21 << 2 | th21 >>> 30) & 0xffffffff, bh24 = (th21 << 2 | tl21 >>> 30) & 0xffffffff;
      final tl2 = l2 ^ dl2, th2 = h2 ^ dh2;
      final bl20 = (th2 << 30 | tl2 >>> 2) & 0xffffffff, bh20 = (tl2 << 30 | th2 >>> 2) & 0xffffffff;
      final tl7 = l7 ^ dl2, th7 = h7 ^ dh2;
      final bl11 = (tl7 << 6 | th7 >>> 26) & 0xffffffff, bh11 = (th7 << 6 | tl7 >>> 26) & 0xffffffff;
      final tl12 = l12 ^ dl2, th12 = h12 ^ dh2;
      final bl2 = (th12 << 11 | tl12 >>> 21) & 0xffffffff, bh2 = (tl12 << 11 | th12 >>> 21) & 0xffffffff;
      final tl17 = l17 ^ dl2, th17 = h17 ^ dh2;
      final bl18 = (tl17 << 15 | th17 >>> 17) & 0xffffffff, bh18 = (th17 << 15 | tl17 >>> 17) & 0xffffffff;
      final tl22 = l22 ^ dl2, th22 = h22 ^ dh2;
      final bl9 = (th22 << 29 | tl22 >>> 3) & 0xffffffff, bh9 = (tl22 << 29 | th22 >>> 3) & 0xffffffff;
      final tl3 = l3 ^ dl3, th3 = h3 ^ dh3;
      final bl5 = (tl3 << 28 | th3 >>> 4) & 0xffffffff, bh5 = (th3 << 28 | tl3 >>> 4) & 0xffffffff;
      final tl8 = l8 ^ dl3, th8 = h8 ^ dh3;
      final bl21 = (th8 << 23 | tl8 >>> 9) & 0xffffffff, bh21 = (tl8 << 23 | th8 >>> 9) & 0xffffffff;
      final tl13 = l13 ^ dl3, th13 = h13 ^ dh3;
      final bl12 = (tl13 << 25 | th13 >>> 7) & 0xffffffff, bh12 = (th13 << 25 | tl13 >>> 7) & 0xffffffff;
      final tl18 = l18 ^ dl3, th18 = h18 ^ dh3;
      final bl3 = (tl18 << 21 | th18 >>> 11) & 0xffffffff, bh3 = (th18 << 21 | tl18 >>> 11) & 0xffffffff;
      final tl23 = l23 ^ dl3, th23 = h23 ^ dh3;
      final bl19 = (th23 << 24 | tl23 >>> 8) & 0xffffffff, bh19 = (tl23 << 24 | th23 >>> 8) & 0xffffffff;
      final tl4 = l4 ^ dl4, th4 = h4 ^ dh4;
      final bl15 = (tl4 << 27 | th4 >>> 5) & 0xffffffff, bh15 = (th4 << 27 | tl4 >>> 5) & 0xffffffff;
      final tl9 = l9 ^ dl4, th9 = h9 ^ dh4;
      final bl6 = (tl9 << 20 | th9 >>> 12) & 0xffffffff, bh6 = (th9 << 20 | tl9 >>> 12) & 0xffffffff;
      final tl14 = l14 ^ dl4, th14 = h14 ^ dh4;
      final bl22 = (th14 << 7 | tl14 >>> 25) & 0xffffffff, bh22 = (tl14 << 7 | th14 >>> 25) & 0xffffffff;
      final tl19 = l19 ^ dl4, th19 = h19 ^ dh4;
      final bl13 = (tl19 << 8 | th19 >>> 24) & 0xffffffff, bh13 = (th19 << 8 | tl19 >>> 24) & 0xffffffff;
      final tl24 = l24 ^ dl4, th24 = h24 ^ dh4;
      final bl4 = (tl24 << 14 | th24 >>> 18) & 0xffffffff, bh4 = (th24 << 14 | tl24 >>> 18) & 0xffffffff;
      l0 = bl0 ^ (~bl1 & bl2 & 0xffffffff);
      h0 = bh0 ^ (~bh1 & bh2 & 0xffffffff);
      l1 = bl1 ^ (~bl2 & bl3 & 0xffffffff);
      h1 = bh1 ^ (~bh2 & bh3 & 0xffffffff);
      l2 = bl2 ^ (~bl3 & bl4 & 0xffffffff);
      h2 = bh2 ^ (~bh3 & bh4 & 0xffffffff);
      l3 = bl3 ^ (~bl4 & bl0 & 0xffffffff);
      h3 = bh3 ^ (~bh4 & bh0 & 0xffffffff);
      l4 = bl4 ^ (~bl0 & bl1 & 0xffffffff);
      h4 = bh4 ^ (~bh0 & bh1 & 0xffffffff);
      l5 = bl5 ^ (~bl6 & bl7 & 0xffffffff);
      h5 = bh5 ^ (~bh6 & bh7 & 0xffffffff);
      l6 = bl6 ^ (~bl7 & bl8 & 0xffffffff);
      h6 = bh6 ^ (~bh7 & bh8 & 0xffffffff);
      l7 = bl7 ^ (~bl8 & bl9 & 0xffffffff);
      h7 = bh7 ^ (~bh8 & bh9 & 0xffffffff);
      l8 = bl8 ^ (~bl9 & bl5 & 0xffffffff);
      h8 = bh8 ^ (~bh9 & bh5 & 0xffffffff);
      l9 = bl9 ^ (~bl5 & bl6 & 0xffffffff);
      h9 = bh9 ^ (~bh5 & bh6 & 0xffffffff);
      l10 = bl10 ^ (~bl11 & bl12 & 0xffffffff);
      h10 = bh10 ^ (~bh11 & bh12 & 0xffffffff);
      l11 = bl11 ^ (~bl12 & bl13 & 0xffffffff);
      h11 = bh11 ^ (~bh12 & bh13 & 0xffffffff);
      l12 = bl12 ^ (~bl13 & bl14 & 0xffffffff);
      h12 = bh12 ^ (~bh13 & bh14 & 0xffffffff);
      l13 = bl13 ^ (~bl14 & bl10 & 0xffffffff);
      h13 = bh13 ^ (~bh14 & bh10 & 0xffffffff);
      l14 = bl14 ^ (~bl10 & bl11 & 0xffffffff);
      h14 = bh14 ^ (~bh10 & bh11 & 0xffffffff);
      l15 = bl15 ^ (~bl16 & bl17 & 0xffffffff);
      h15 = bh15 ^ (~bh16 & bh17 & 0xffffffff);
      l16 = bl16 ^ (~bl17 & bl18 & 0xffffffff);
      h16 = bh16 ^ (~bh17 & bh18 & 0xffffffff);
      l17 = bl17 ^ (~bl18 & bl19 & 0xffffffff);
      h17 = bh17 ^ (~bh18 & bh19 & 0xffffffff);
      l18 = bl18 ^ (~bl19 & bl15 & 0xffffffff);
      h18 = bh18 ^ (~bh19 & bh15 & 0xffffffff);
      l19 = bl19 ^ (~bl15 & bl16 & 0xffffffff);
      h19 = bh19 ^ (~bh15 & bh16 & 0xffffffff);
      l20 = bl20 ^ (~bl21 & bl22 & 0xffffffff);
      h20 = bh20 ^ (~bh21 & bh22 & 0xffffffff);
      l21 = bl21 ^ (~bl22 & bl23 & 0xffffffff);
      h21 = bh21 ^ (~bh22 & bh23 & 0xffffffff);
      l22 = bl22 ^ (~bl23 & bl24 & 0xffffffff);
      h22 = bh22 ^ (~bh23 & bh24 & 0xffffffff);
      l23 = bl23 ^ (~bl24 & bl20 & 0xffffffff);
      h23 = bh23 ^ (~bh24 & bh20 & 0xffffffff);
      l24 = bl24 ^ (~bl20 & bl21 & 0xffffffff);
      h24 = bh24 ^ (~bh20 & bh21 & 0xffffffff);
      l0 ^= _rc32[2 * round];
      h0 ^= _rc32[2 * round + 1];
    }
    s[0] = l0; s[1] = h0; s[2] = l1; s[3] = h1; s[4] = l2; s[5] = h2; s[6] = l3; s[7] = h3; s[8] = l4; s[9] = h4; s[10] = l5; s[11] = h5; s[12] = l6; s[13] = h6; s[14] = l7; s[15] = h7; s[16] = l8; s[17] = h8; s[18] = l9; s[19] = h9; s[20] = l10; s[21] = h10; s[22] = l11; s[23] = h11; s[24] = l12; s[25] = h12; s[26] = l13; s[27] = h13; s[28] = l14; s[29] = h14; s[30] = l15; s[31] = h15; s[32] = l16; s[33] = h16; s[34] = l17; s[35] = h17; s[36] = l18; s[37] = h18; s[38] = l19; s[39] = h19; s[40] = l20; s[41] = h20; s[42] = l21; s[43] = h21; s[44] = l22; s[45] = h22; s[46] = l23; s[47] = h23; s[48] = l24; s[49] = h24;
  }

  /// The round constants, ι's, as 32-bit halves (low, high): no 64-bit literal, which JavaScript can't hold.
  static const List<int> _rc32 = [
    0x00000001, 0x00000000, 0x00008082, 0x00000000, 0x0000808a, 0x80000000, 0x80008000, 0x80000000,
    0x0000808b, 0x00000000, 0x80000001, 0x00000000, 0x80008081, 0x80000000, 0x00008009, 0x80000000,
    0x0000008a, 0x00000000, 0x00000088, 0x00000000, 0x80008009, 0x00000000, 0x8000000a, 0x00000000,
    0x8000808b, 0x00000000, 0x0000008b, 0x80000000, 0x00008089, 0x80000000, 0x00008003, 0x80000000,
    0x00008002, 0x80000000, 0x00000080, 0x80000000, 0x0000800a, 0x00000000, 0x8000000a, 0x80000000,
    0x80008081, 0x80000000, 0x00008080, 0x80000000, 0x80000001, 0x00000000, 0x80008008, 0x80000000,
  ];
}
