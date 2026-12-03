import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/wallet/solana.dart';

/// Solana's addresses, token accounts and transfers (lib/wallet/solana.dart), checked against the chain itself.
void main() {
  const usdc = 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v';

  test('base58 both ways, leading zeros kept', () {
    expect(base58Encode([0, 0, 1, 2, 3]), '11Ldp');
    expect(base58Decode('11Ldp'), [0, 0, 1, 2, 3]);
    expect(base58Encode(Uint8List(32)), SolAddress.system);
    expect(base58Decode('0OIl'), isNull);
  });

  test('an address is base58 for 32 bytes, a signature for 64', () {
    expect(SolAddress.tidy(' $usdc '), usdc);
    expect(SolAddress.tidy('0x754704Bc059F8C67012fEd69BC8A327a5aafb603'), isNull);
    expect(SolAddress.tidy('${usdc}1'), isNull);
    expect(SolAddress.signature(base58Encode(List.filled(64, 7))), isNotNull);
    expect(SolAddress.signature(usdc), isNull);
  });

  test('a token account is the one the chain has for that owner and mint', () {
    // As solders' find_program_address and the SPL library work them out.
    expect(SolAddress.associatedTokenAddress('5Q544fKrFoe6tsEbD7S8EmxGTJYAKtTVhAW5Q5pge4j1', usdc), 'BmeV7UWExZeSboQXYW4biUVEx2SyYDVTdWhHoQEQcUFu');
    expect(SolAddress.associatedTokenAddress('Dz9e2cM3pKnSGGRtEhWyZ6RbtJ2Fq6m2hUHyHNPxB9jq', usdc), '2Ex6cjxUGxx8fzfwVqVffDhS7sUga7WJoWXAkDgYSVet');
    expect(SolAddress.onCurve(SolAddress.bytes('Dz9e2cM3pKnSGGRtEhWyZ6RbtJ2Fq6m2hUHyHNPxB9jq')), isTrue, reason: 'a person\'s key is a point');
    expect(SolAddress.onCurve(SolAddress.bytes('5Q544fKrFoe6tsEbD7S8EmxGTJYAKtTVhAW5Q5pge4j1')), isFalse, reason: 'that owner is itself a program\'s address (solders agrees)');
    expect(SolAddress.onCurve(SolAddress.bytes('BmeV7UWExZeSboQXYW4biUVEx2SyYDVTdWhHoQEQcUFu')), isFalse, reason: 'a program\'s address is not');
  });

  test('a SOL transfer: the payer signs and is first, the program is read only', () {
    const from = '5Q544fKrFoe6tsEbD7S8EmxGTJYAKtTVhAW5Q5pge4j1', to = 'Dz9e2cM3pKnSGGRtEhWyZ6RbtJ2Fq6m2hUHyHNPxB9jq';
    final m = solMessage(payer: from, blockhash: usdc, instructions: solTransfer(from: from, to: to, lamports: BigInt.from(1000000)));
    expect(m.sublist(0, 4), [1, 0, 1, 3], reason: 'one signer, the system program read only, three accounts');
    expect(m.sublist(4, 36), SolAddress.bytes(from));
    expect(m.sublist(36, 68), SolAddress.bytes(to));
    final tx = solUnsigned(m);
    expect(tx.length, 1 + 64 + m.length);
    expect(m.sublist(m.length - 12), [2, 0, 0, 0, 0x40, 0x42, 0x0f, 0, 0, 0, 0, 0]);
    // The same message as solana-py builds it (solders' Message.new_with_blockhash).
    expect(_hex(m), '010001034157b0580f31c5fce44a62582dbcf9d78ee75943a084a393b350368d22899308c0f01de0fb9e132ab709358562c13506669060f00e6a39db71d907ebf25301d40000000000000000000000000000000000000000000000000000000000000000c6fa7af3bedbad3a3d65f36aabc97431b1bbe4c2d2f6e0e47ca60203452f5d6101020200010c0200000040420f0000000000');
  });

  test('a USDC transfer makes the token account where it is missing, then moves the coins checked', () {
    const from = '5Q544fKrFoe6tsEbD7S8EmxGTJYAKtTVhAW5Q5pge4j1', to = 'Dz9e2cM3pKnSGGRtEhWyZ6RbtJ2Fq6m2hUHyHNPxB9jq';
    final ix = solTokenTransfer(from: from, to: to, mint: usdc, decimals: 6, amount: BigInt.from(2500000));
    expect(ix.first.program, SolAddress.ataProgram);
    expect(ix.last.data.first, 12);
    expect(ix.last.data.last, 6);
    final m = solMessage(payer: from, blockhash: usdc, instructions: ix);
    expect(m.sublist(0, 3), [1, 0, 5], reason: 'one signer; owner, mint, system, token and ATA programs read only');
    expect(m[3], 8);
    expect(_hex(m), '010005084157b0580f31c5fce44a62582dbcf9d78ee75943a084a393b350368d22899308126e891f0e73419900cb53032fc33edcec40d425f315bd143fd0cbd793b15e3da004cf15fc3435b672f58d5b719b2295c6c66025810a498a822e0993ef0ee5f4000000000000000000000000000000000000000000000000000000000000000006ddf6e1d765a193d9cbe146ceeb79ac1cb485ed5f5b37913a8cf5857eff00a98c97258f4e2489f1bb3d1029148e0d830b5a1399daff1084048e7bd8dbe9f859c0f01de0fb9e132ab709358562c13506669060f00e6a39db71d907ebf25301d4c6fa7af3bedbad3a3d65f36aabc97431b1bbe4c2d2f6e0e47ca60203452f5d61c6fa7af3bedbad3a3d65f36aabc97431b1bbe4c2d2f6e0e47ca60203452f5d6102050600010607030401010404020701000a0ca02526000000000006');
  });
}

String _hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
