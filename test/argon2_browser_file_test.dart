import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The browser's Argon2id (web/argon2id.js), built from the version the extension pins. Dart's own is held to
/// test/vectors/argon2id.json in uplink_crypto (packages/uplink_crypto/test/argon2_test.dart); the browser's is held to
/// the same file by tool/web/build-argon2.mjs as it is built, and by tool/web/e2e.mjs in the page itself.
void main() {
  test('the browser\'s file is the one its script builds, from the version the extension pins', () {
    final built = File('web/argon2id.js').readAsStringSync();
    final pinned = (jsonDecode(File('extension/package.json').readAsStringSync()) as Map)['dependencies']['@noble/hashes'] as String;
    expect(pinned, matches(RegExp(r'^\d+\.\d+\.\d+$')), reason: 'one version, not a range');
    expect(built, contains('From @noble/hashes $pinned ('));
    final integrity = ((jsonDecode(File('extension/package-lock.json').readAsStringSync()) as Map)['packages'] as Map)['node_modules/@noble/hashes']['integrity'] as String;
    expect(built, contains(integrity));
    expect(built, contains('tool/web/build-argon2.mjs'));
    // Nothing in it reaches out: no address, and nothing that fetches.
    expect(RegExp(r'https?://(?!paulmillr\.com\b)').hasMatch(built), isFalse);
    for (final word in ['fetch(', 'XMLHttpRequest', 'importScripts(', 'WebSocket', 'eval(']) {
      expect(built.contains(word), isFalse, reason: word);
    }
  });
}
