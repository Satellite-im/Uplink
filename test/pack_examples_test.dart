import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The docs' example plugins (plugins/examples, Matt, 2026-11-20: "Please include documents on how users can develop
/// plugins") are the packs the tests hold to the format, byte for byte (test/fixtures/packs): what a reader copies is
/// what is checked. They are in the packs' own repository since 2026-12-11 (uplink-plugins, the submodule at plugins/;
/// Matt: "make sure the plugins and bridges are all in their own respective monorepos"); they were examples/plugins.
void main() {
  final examples = Directory('plugins/examples');
  test('plugins/examples/*.uplinkplugin equal test/fixtures/packs/*.uplinkplugin byte for byte', () {
    final fixtures = Directory('test/fixtures/packs').listSync().whereType<File>().where((f) => f.path.endsWith('.uplinkplugin')).toList();
    expect(fixtures.map((f) => f.uri.pathSegments.last).toSet(), {'bills.uplinkplugin', 'parcels.uplinkplugin'});
    for (final f in fixtures) {
      final name = f.uri.pathSegments.last;
      final example = File('${examples.path}/$name');
      expect(example.existsSync(), isTrue, reason: '$name is in plugins/examples');
      expect(example.readAsBytesSync(), f.readAsBytesSync(), reason: name);
    }
  }, skip: examples.existsSync() ? false : 'plugins/ is not checked out (git submodule update --init plugins)');
}
