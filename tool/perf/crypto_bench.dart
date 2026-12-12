// What each of the app's cryptographic steps costs, compiled ahead of time as the app's are:
//
//     dart compile exe tool/perf/crypto_bench.dart -o /tmp/crypto_bench && /tmp/crypto_bench
//
// Each line is one step's median and worst over its runs, in milliseconds of this thread's processor time, and how many a second that is on one core.
// The package is plain Dart (packages/uplink_crypto), so this is the same machine code a phone or a computer runs.
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:uplink_crypto/account_crypto.dart';
import 'package:uplink_crypto/crypto.dart';
import 'package:uplink_crypto/ml_kem.dart';

// This thread's own processor time in nanoseconds (macOS and Linux: CLOCK_THREAD_CPUTIME_ID), so a busy computer,
// which stretches the clock on the wall, does not stretch the answer.
final int Function(int) _cpuNs = DynamicLibrary.process().lookupFunction<Uint64 Function(Int32), int Function(int)>('clock_gettime_nsec_np');
const _threadCpu = 16;

void bench(String name, int runs, void Function() body, {void Function()? warm}) {
  (warm ?? body)();
  final took = <int>[];
  for (var i = 0; i < runs; i++) {
    final from = _cpuNs(_threadCpu);
    body();
    took.add((_cpuNs(_threadCpu) - from) ~/ 1000);
  }
  took.sort();
  final mid = took[took.length ~/ 2] / 1000, worst = took.last / 1000;
  final each = mid <= 0 ? '-' : (1000 / mid).toStringAsFixed(0);
  print('${name.padRight(46)} mid ${mid.toStringAsFixed(3).padLeft(9)} ms   worst ${worst.toStringAsFixed(3).padLeft(9)} ms   $each/s');
}

void main() {
  final a = NetKeys.generate(), b = NetKeys.generate();
  final message = utf8.encode('ghost-test|${'x' * 200}');
  final sig = NetCrypto.sign(a, message);
  final pair = NetCrypto.conversationKey(a, b.public)!;
  final key = NetCrypto.netKey(pair);
  final small = Uint8List(256), kb64 = Uint8List(64 * 1024), mb1 = Uint8List(1024 * 1024);
  final sealedSmall = NetCrypto.seal(key, small), sealed64 = NetCrypto.seal(key, kb64), sealed1 = NetCrypto.seal(key, mb1);

  print('P-256 (pointycastle, BigInt)');
  bench('  a new identity (NetKeys.generate)', 30, NetKeys.generate);
  bench('  a pair\'s key (conversationKey: ECDH)', 30, () => NetCrypto.conversationKey(a, b.public));
  bench('  agree', 30, () => NetCrypto.agree(a, b.public));
  bench('  sign', 30, () => NetCrypto.sign(a, message));
  bench('  verify', 30, () => NetCrypto.verify(a.public, message, sig));
  bench('  verifyOnce, asked again', 2000, () => NetCrypto.verifyOnce(a.public, message, sig));

  print('AES-256-GCM (FastGcm)');
  bench('  seal 256 B', 2000, () => NetCrypto.seal(key, small));
  bench('  open 256 B', 2000, () => NetCrypto.open(key, sealedSmall));
  bench('  seal 64 KB', 200, () => NetCrypto.seal(key, kb64));
  bench('  open 64 KB', 200, () => NetCrypto.open(key, sealed64));
  bench('  seal 1 MB', 20, () => NetCrypto.seal(key, mb1));
  bench('  open 1 MB', 20, () => NetCrypto.open(key, sealed1));

  print('Hashes');
  bench('  sha256 256 B', 5000, () => NetCrypto.sha256(small));
  bench('  sha256 1 MB', 20, () => NetCrypto.sha256(mb1));
  bench('  hmac 256 B', 5000, () => NetCrypto.hmac(key, small));
  bench('  hex of 1 MB', 5, () => NetCrypto.hex(mb1));
  bench('  unhex of 1 MB', 5, () {
    NetCrypto.unhex('ab' * (1024 * 1024));
  });

  print('ML-KEM-768 (plain Dart)');
  final kem = MlKem768.generate().keys;
  final enc = MlKem768.encapsulate(kem.encapsulationKey);
  bench('  key pair', 50, MlKem768.generate);
  bench('  encapsulate', 50, () => MlKem768.encapsulate(kem.encapsulationKey));
  bench('  decapsulate', 50, () => MlKem768.decapsulate(kem.decapsulationKey, enc.ciphertext));

  print('The account');
  final words = AccountCrypto.newWords();
  bench('  seed of the twelve words (PBKDF2)', 5, () => AccountCrypto.seedOf(words));
  final seed = AccountCrypto.seedOf(words);
  bench('  identity of the seed', 20, () => AccountCrypto.identityOf(seed));
  bench('  wallet key (BIP-32 path)', 20, () => AccountCrypto.derive(seed, AccountCrypto.ethPath));
  final scalar = AccountCrypto.derive(seed, AccountCrypto.ethPath);
  bench('  wallet address (secp256k1 public)', 20, () => AccountCrypto.publicOf(scalar));
  bench('  wallet signature', 20, () => AccountCrypto.sign(scalar, message));
  bench('  password key (Argon2id 64 MB x3)', 3, () => AccountCrypto.passwordKey('correct horse battery', Uint8List(16)));
}
