import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:uplink_crypto/account_crypto.dart';
import 'package:uplink_crypto/argon2_browser.dart';
import 'package:uplink_crypto/crypto.dart';

/// The password's stretching (Argon2id) as both halves must give it (Matt: "the full web client"): Dart's here, held
/// to test/vectors/argon2id.json; the browser's own (web/argon2id.js) is held to the same file by
/// tool/web/build-argon2.mjs as it is built, and by tool/web/e2e.mjs in the page itself. An account made on a phone
/// is signed in to in a browser only if the two give the same key.
void main() {
  final file = jsonDecode(File('test/vectors/argon2id.json').readAsStringSync()) as Map;
  final vectors = (file['vectors'] as List).cast<Map>();

  test('the vectors are there: the reference implementation\'s own, an account\'s settings, and a password that is not ASCII', () {
    expect(vectors.length, greaterThanOrEqualTo(8));
    expect(vectors.where((v) => '${v['of']}'.contains('reference implementation')).length, greaterThanOrEqualTo(6));
    expect(vectors.any((v) => v['m'] == AccountCrypto.argonMemoryKiB && v['t'] == AccountCrypto.argonPasses && v['p'] == AccountCrypto.argonLanes), isTrue);
    expect(vectors.any((v) => utf8.encode(v['password'] as String).length != (v['password'] as String).length), isTrue);
  });

  for (final v in vectors) {
    test('Dart\'s gives ${v['key'].toString().substring(0, 12)}… (${v['m']} KiB, ${v['t']} passes, ${v['p']} lanes): ${v['of']}', () {
      final key = AccountCrypto.passwordKey(v['password'] as String, NetCrypto.unhex(v['salt'] as String), memoryKiB: v['m'] as int, passes: v['t'] as int, lanes: v['p'] as int);
      expect(NetCrypto.hex(key), v['key']);
    });
  }

  test('where this runs there is no browser to ask, and the password is stretched in Dart, off the screen\'s thread', () async {
    expect(browserArgon2id(Uint8List(8), Uint8List(16), memoryKiB: 256, passes: 1, lanes: 1), isNull);
    final v = vectors.firstWhere((v) => v['m'] == 256 && v['p'] == 1);
    final key = await AccountCrypto.passwordKeyAway(v['password'] as String, NetCrypto.unhex(v['salt'] as String), memoryKiB: v['m'] as int, passes: v['t'] as int, lanes: v['p'] as int);
    expect(NetCrypto.hex(key), v['key']);
  });
}
