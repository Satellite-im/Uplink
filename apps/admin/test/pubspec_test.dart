import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Uplink Admin draws Uplink's own screens, which draw with Uplink's assets, shaders and fonts: its pubspec's flutter
/// section is the app's, word for word, so a sticker, nameplate or emoji set added there is here too.
void main() {
  test('the flutter section is the app\'s', () {
    String section(String path) {
      final text = File(path).readAsStringSync();
      return text.substring(text.indexOf('\nflutter:\n'));
    }

    expect(section('pubspec.yaml'), section('../../pubspec.yaml'));
  });
}
