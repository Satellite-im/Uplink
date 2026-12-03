/// Solana's side of the Wallet plugin (Matt, 2026-12-03: "Solana (SOL + USDC)"): its addresses, the token account a
/// person's USDC is held in, and the transfers a connected wallet is asked to sign. Nothing here talks to anything:
/// lib/wallet/rpc.dart reads the chain and lib/wallet/wc/ asks the wallet.
///
/// **Addresses are base58.** A Solana address is a 32-byte public key written in base58 (32 to 44 characters, case
/// matters). There is no checksum in it, so one is only taken where it decodes to exactly 32 bytes, and a payment is
/// always shown in full before it goes.
///
/// **USDC lives in a token account.** A person's USDC is not held at their address but at their associated token
/// account, an address worked out from theirs and the mint's ([associatedTokenAddress]). A transfer makes the
/// recipient's where they have none yet (paid by the sender, about 0.002 SOL, once) and moves the coins into it.
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

const _alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

/// [bytes] in base58, as Solana writes keys and signatures.
String base58Encode(List<int> bytes) {
  var zeros = 0;
  while (zeros < bytes.length && bytes[zeros] == 0) {
    zeros++;
  }
  var n = BigInt.zero;
  for (final b in bytes) {
    n = (n << 8) | BigInt.from(b);
  }
  final out = StringBuffer();
  final digits = <int>[];
  final f = BigInt.from(58);
  while (n > BigInt.zero) {
    digits.add((n % f).toInt());
    n = n ~/ f;
  }
  for (var i = 0; i < zeros; i++) {
    out.write('1');
  }
  for (final d in digits.reversed) {
    out.write(_alphabet[d]);
  }
  return out.toString();
}

/// [text] read as base58; null where a character is not one of its.
Uint8List? base58Decode(String text) {
  var n = BigInt.zero;
  final f = BigInt.from(58);
  for (final ch in text.split('')) {
    final d = _alphabet.indexOf(ch);
    if (d < 0) return null;
    n = n * f + BigInt.from(d);
  }
  final body = <int>[];
  while (n > BigInt.zero) {
    body.add((n & BigInt.from(0xff)).toInt());
    n = n >> 8;
  }
  var zeros = 0;
  while (zeros < text.length && text[zeros] == '1') {
    zeros++;
  }
  return Uint8List.fromList([...List.filled(zeros, 0), ...body.reversed]);
}

abstract final class SolAddress {
  static final _shape = RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,44}$');
  static final _sig = RegExp(r'^[1-9A-HJ-NP-Za-km-z]{64,90}$');

  /// The system program's address, which no one can spend from.
  static const system = '11111111111111111111111111111111';
  static const tokenProgram = 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';
  static const ataProgram = 'ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL';

  /// [text] as an address, where it is one: base58 for exactly 32 bytes.
  static String? tidy(String text) {
    final s = text.trim();
    if (!_shape.hasMatch(s)) return null;
    final b = base58Decode(s);
    return b != null && b.length == 32 ? s : null;
  }

  static Uint8List bytes(String address) => base58Decode(address)!;

  /// [text] as a transfer's signature (64 bytes in base58); null where it is not one.
  static String? signature(String text) {
    final s = text.trim();
    if (!_sig.hasMatch(s)) return null;
    final b = base58Decode(s);
    return b != null && b.length == 64 ? s : null;
  }

  /// Whether [address] is a point on ed25519: a key someone can sign for. A program's own addresses are off it.
  static bool onCurve(List<int> address) => _Ed25519.onCurve(address);

  /// The address a program [program] owns for [seeds], and the bump that put it off the curve.
  static ({String address, int bump}) findProgramAddress(List<List<int>> seeds, String program) {
    final p = bytes(program);
    for (var bump = 255; bump >= 0; bump--) {
      final h = crypto.sha256.convert([
        for (final s in seeds) ...s,
        bump,
        ...p,
        ...'ProgramDerivedAddress'.codeUnits,
      ]).bytes;
      if (!onCurve(h)) return (address: base58Encode(h), bump: bump);
    }
    throw StateError('no program address');
  }

  /// Where [owner]'s coins of the token [mint] are held.
  static String associatedTokenAddress(String owner, String mint) => findProgramAddress([bytes(owner), bytes(tokenProgram), bytes(mint)], ataProgram).address;
}

/// The arithmetic of ed25519's points, only as far as telling whether 32 bytes are one.
abstract final class _Ed25519 {
  // 2^255 - 19, written out: a shift keeps 32 bits in a browser (test/source_guards_test.dart).
  static final _p = BigInt.parse('57896044618658097711785492504343953926634992332820282019728792003956564819949');
  static final _d = (BigInt.from(-121665) * BigInt.from(121666).modInverse(_p)) % _p;
  static final _sqrtM1 = BigInt.two.modPow((_p - BigInt.one) ~/ BigInt.from(4), _p);

  static bool onCurve(List<int> b) {
    if (b.length != 32) return false;
    var y = BigInt.zero;
    for (var i = 31; i >= 0; i--) {
      y = (y << 8) | BigInt.from(i == 31 ? b[i] & 0x7f : b[i]);
    }
    if (y >= _p) return false;
    final y2 = y * y % _p;
    final u = (y2 - BigInt.one) % _p, v = (_d * y2 + BigInt.one) % _p;
    // x² = u / v: a square, or the point is not on the curve.
    final x2 = u * v.modInverse(_p) % _p;
    if (x2 == BigInt.zero) return true;
    var x = x2.modPow((_p + BigInt.from(3)) ~/ BigInt.from(8), _p);
    if (x * x % _p == x2) return true;
    x = x * _sqrtM1 % _p;
    return x * x % _p == x2;
  }
}

/// One account an instruction touches: who, whether it signs, and whether it is written to.
typedef SolMeta = ({String key, bool signer, bool writable});

/// One instruction: the program it calls, the accounts it gives that program, and its data.
typedef SolInstruction = ({String program, List<SolMeta> accounts, List<int> data});

void _compact(List<int> out, int n) {
  var v = n;
  while (true) {
    var b = v & 0x7f;
    v >>= 7;
    if (v == 0) {
      out.add(b);
      return;
    }
    b |= 0x80;
    out.add(b);
  }
}

List<int> _u64(BigInt v) => [for (var i = 0; i < 8; i++) ((v >> (8 * i)) & BigInt.from(0xff)).toInt()];

/// A legacy message for [instructions], paid for and signed by [payer] alone, made on [blockhash].
Uint8List solMessage({required String payer, required String blockhash, required List<SolInstruction> instructions}) {
  // Every account once, with the most it is asked of anywhere: signers first, written-to before read, payer first.
  final metas = <String, ({bool signer, bool writable})>{payer: (signer: true, writable: true)};
  for (final ix in instructions) {
    for (final m in ix.accounts) {
      final had = metas[m.key];
      metas[m.key] = (signer: (had?.signer ?? false) || m.signer, writable: (had?.writable ?? false) || m.writable);
    }
    metas.putIfAbsent(ix.program, () => (signer: false, writable: false));
  }
  int rank(String k) {
    final m = metas[k]!;
    if (k == payer) return 0;
    return m.signer ? (m.writable ? 1 : 2) : (m.writable ? 3 : 4);
  }

  // Within each group by the keys' bytes, as Solana's own compiler orders them, so a message is the one it would make.
  final keys = metas.keys.toList();
  final raw = {for (final k in keys) k: SolAddress.bytes(k)};
  int bytesOrder(String a, String b) {
    final x = raw[a]!, y = raw[b]!;
    for (var i = 0; i < 32; i++) {
      if (x[i] != y[i]) return x[i].compareTo(y[i]);
    }
    return 0;
  }

  keys.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : bytesOrder(a, b);
  });
  final signers = keys.where((k) => metas[k]!.signer).length;
  final roSigned = keys.where((k) => metas[k]!.signer && !metas[k]!.writable).length;
  final roUnsigned = keys.where((k) => !metas[k]!.signer && !metas[k]!.writable).length;
  final out = <int>[signers, roSigned, roUnsigned];
  _compact(out, keys.length);
  for (final k in keys) {
    out.addAll(SolAddress.bytes(k));
  }
  out.addAll(SolAddress.bytes(blockhash));
  _compact(out, instructions.length);
  for (final ix in instructions) {
    out.add(keys.indexOf(ix.program));
    _compact(out, ix.accounts.length);
    for (final m in ix.accounts) {
      out.add(keys.indexOf(m.key));
    }
    _compact(out, ix.data.length);
    out.addAll(ix.data);
  }
  return Uint8List.fromList(out);
}

/// [message] as a transaction with an empty place for each of its signatures: what the wallet is given to sign.
Uint8List solUnsigned(Uint8List message) {
  final out = <int>[];
  _compact(out, message[0]);
  for (var i = 0; i < message[0]; i++) {
    out.addAll(List.filled(64, 0));
  }
  out.addAll(message);
  return Uint8List.fromList(out);
}

/// [lamports] of SOL from [from] to [to].
List<SolInstruction> solTransfer({required String from, required String to, required BigInt lamports}) => [
      (
        program: SolAddress.system,
        accounts: [(key: from, signer: true, writable: true), (key: to, signer: false, writable: true)],
        data: [2, 0, 0, 0, ..._u64(lamports)],
      ),
    ];

/// [amount] of the token [mint] ([decimals] places) from [from]'s token account to [to]'s, which is made first where
/// it isn't there (and left as it is where it is).
List<SolInstruction> solTokenTransfer({required String from, required String to, required String mint, required int decimals, required BigInt amount}) {
  final source = SolAddress.associatedTokenAddress(from, mint), target = SolAddress.associatedTokenAddress(to, mint);
  return [
    (
      program: SolAddress.ataProgram,
      accounts: [
        (key: from, signer: true, writable: true),
        (key: target, signer: false, writable: true),
        (key: to, signer: false, writable: false),
        (key: mint, signer: false, writable: false),
        (key: SolAddress.system, signer: false, writable: false),
        (key: SolAddress.tokenProgram, signer: false, writable: false),
      ],
      data: [1],
    ),
    (
      program: SolAddress.tokenProgram,
      accounts: [
        (key: source, signer: false, writable: true),
        (key: mint, signer: false, writable: false),
        (key: target, signer: false, writable: true),
        (key: from, signer: true, writable: false),
      ],
      data: [12, ..._u64(amount), decimals],
    ),
  ];
}
