import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Uplink Admin's page in a browser is served under Uplink's web app's block (tool/deploy-site.mjs --admin), which
/// sends Uplink's page's policy as a header: its own page says the same, word for word, and carries Uplink's own
/// password worker and loader, linked from web/.
void main() {
  String policy(String page) => RegExp(r'http-equiv="Content-Security-Policy" content="([^"]+)"').firstMatch(File(page).readAsStringSync())!.group(1)!;

  test('the page\'s policy is Uplink\'s', () {
    expect(policy('web/index.html'), policy('../../web/index.html'));
  });

  test('the worker and the loader are Uplink\'s own', () {
    for (final f in ['argon2id.js', 'flutter_bootstrap.js']) {
      expect(File('web/$f').readAsStringSync(), File('../../web/$f').readAsStringSync(), reason: f);
    }
  });
}
