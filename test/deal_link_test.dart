import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/deal_link.dart';

/// A deal room's link (lib/files/deal_link.dart), as the viewer (site/d/deal.js) reads it. tool/net/live_deal_test.dart
/// makes one on a running relay for the viewer to open.
void main() {
  final key = List.generate(32, (i) => i * 7 & 0xff);

  test('a description and a view open under their own key and words, and nothing else', () {
    final sealed = dealSeal(key, utf8.encode('{"t":"Data room"}'));
    expect(utf8.decode(dealOpen(key, sealed)!), '{"t":"Data room"}');
    expect(dealOpen(key, sealed, view: true), isNull, reason: 'a description is not a view');
    expect(dealOpen(List.filled(32, 1), sealed), isNull);
    expect(dealOpen(key, 'not base64'), isNull);
    final v = dealSeal(key, utf8.encode(jsonEncode({'n': 'Ada', 'e': 'ada@example.com', 'f': 1, 'ua': 'Mozilla/5.0 (iPhone) Safari/604.1'})), view: true);
    final view = DealView.open(key, {'at': 1000, 'v': v})!;
    expect(view.who, 'Ada · ada@example.com');
    expect(view.file, 1);
    expect(view.browser, 'Safari on iPhone');
    final bare = DealView.open(key, {'at': 1000, 'v': dealSeal(key, utf8.encode('{"f":-1}'), view: true)})!;
    expect(bare.who, 'Someone');
    expect(bare.file, isNull, reason: '-1 is the link itself');
  });

  test('the link: the viewer on satellite.im, the key after the #, the relay named only where it isn\'t satellite.im\'s', () {
    final id = 'a' * 32;
    expect(dealUrl(id, key, ''), matches(RegExp(r'^https://satellite\.im/d/#a{32}\.[A-Za-z0-9_-]{43}$')));
    expect(dealUrl(id, key, 'relay.example.org'), endsWith('@relay.example.org'));
    expect(dealBase(Uri.parse('https://satellite.im/files')).toString(), 'https://satellite.im/share');
    expect(dealHost(Uri.parse('https://satellite.im/share')), '');
    expect(dealHost(Uri.parse('https://ghost-sms.com/share')), '');
    expect(dealHost(Uri.parse('http://127.0.0.1:8799/share')), '127.0.0.1:8799');
    // The viewer reads exactly that shape.
    final viewer = File('site/d/deal.js').readAsStringSync();
    expect(viewer, contains(r"/^#([0-9a-f]{32})\.([A-Za-z0-9_-]{43})(?:@([a-z0-9.-]+(?::\d{1,5})?))?$/"));
    expect(viewer, contains("'uplink-share v1'"));
    expect(viewer, contains("'uplink-share view v1'"));
    expect(viewer, contains("'ghost-file v1'"), reason: 'a file\'s chunks are bound as lib/net/file_seal.dart binds them');
  });

  test('what a link says is read back for the list: names and sizes, no keys needed', () {
    final said = DealManifest.read({'t': 'Seed', 'wm': true, 'dl': false, 'f': [{'n': 'Deck.pdf', 'z': 2048, 'k': 'x'}]})!;
    expect(said.title, 'Seed');
    expect(said.files.single.name, 'Deck.pdf');
    expect(said.files.single.size, 2048);
    expect(said.watermark, isTrue);
    expect(said.downloads, isFalse);
  });
}
