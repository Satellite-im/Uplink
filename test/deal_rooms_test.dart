import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/deal_link.dart';
import 'package:ghost_messaging/files/files_api.dart' show FilesError;
import 'package:ghost_messaging/files/files_http.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';

/// A device's deal room links as the Files space's Share sheet keeps them (lib/files/deal_link.dart's [DealRooms]):
/// made, listed, their views read, turned off and given a new end, removed; each request signed as the relay
/// (relay/lib/shares.dart) checks it, and each link's key kept on this device alone. What a link and a view are sealed
/// as is test/deal_link_test.dart's. The relay is stood in for by [_Relay], which answers as shares.dart does.
void main() {
  final keys = NetKeys.generate();
  final signer = KeysSigner(keys);
  final filesBase = Uri.parse('https://satellite.im/files');
  final now = DateTime.utc(2026, 12, 11, 12);
  late _Relay relay;
  late _Vault vault;
  late DealRooms rooms;

  final file = SpaceFile(
    id: 'ab' * 16,
    name: 'Term sheet.pdf',
    size: 48213,
    mime: 'application/pdf',
    sha: 'cd' * 32,
    key: Uint8List.fromList(List.generate(32, (i) => i)),
    prefix: Uint8List.fromList(List.generate(4, (i) => 9 - i)),
    by: 'me',
    byName: 'Me',
    at: now.millisecondsSinceEpoch,
  );
  final manifest = DealManifest(title: 'Series A', from: 'Matt', files: [file], watermark: true, downloads: false);

  setUp(() {
    relay = _Relay();
    vault = _Vault();
    rooms = DealRooms(vault: vault, http: () => relay, now: () => now);
  });

  Future<DealLink> make({DealLife life = DealLife.week}) =>
      rooms.make(filesBase: filesBase, space: 'space-1', token: 'tok', signer: signer, manifest: manifest, life: life);

  test('a link is made at the relay\'s share route, signed, with the space\'s token, its description sealed with a key the relay never sees', () async {
    final link = await make();
    final req = relay.requests.single;
    expect([req.method, req.url.toString()], ['POST', 'https://satellite.im/share']);
    expect(req.headers['authorization'], 'Ghost tok');
    // Signed as the relay checks it: the method, the path, the time and the body's hash, under this install's key.
    final words = 'ghost-files v1\nPOST\n/share\n${now.millisecondsSinceEpoch}\n${crypto.sha256.convert(req.body)}';
    expect(req.headers['x-ghost-key'], base64Encode(keys.public));
    expect(req.headers['x-ghost-time'], '${now.millisecondsSinceEpoch}');
    expect(NetCrypto.verify(keys.public, utf8.encode(words), base64Decode(req.headers['x-ghost-sig']!)), isTrue);

    final sent = jsonDecode(utf8.decode(req.body)) as Map;
    expect(sent['space'], 'space-1');
    expect(sent['blobs'], [file.id], reason: 'the space\'s own sealed bytes are shared, not sealed or sent again');
    expect(sent['expires'], now.add(const Duration(days: 7)).millisecondsSinceEpoch);
    expect(jsonEncode(sent), isNot(contains('Series A')), reason: 'the relay can read none of what the link says');
    final said = jsonDecode(utf8.decode(dealOpen(link.key, sent['manifest'] as String)!)) as Map;
    expect(said['t'], 'Series A');
    expect(((said['f'] as List).single as Map)['k'], base64Encode(file.key), reason: 'the viewer gets each file\'s key from the link alone');

    expect(link.id, relay.lastId);
    expect(link.url, startsWith('https://satellite.im/d/#${link.id}.'));
    expect(link.expires!.millisecondsSinceEpoch, now.add(const Duration(days: 7)).millisecondsSinceEpoch);
    expect(rooms.links!.single.id, link.id);
    // Its key is kept on this device, in the vault, by the link's id.
    expect(jsonDecode(vault.value!), {link.id: base64Encode(link.key)});
  });

  test('a link that never runs out is sent with no end', () async {
    final link = await make(life: DealLife.never);
    expect((jsonDecode(utf8.decode(relay.requests.single.body)) as Map)['expires'], 0);
    expect(link.expires, isNull);
  });

  test('the list is read from the relay, and holds only the links this device has the key to', () async {
    final mine = await make();
    relay.shares.add({'id': 'f' * 32, 'manifest': 'not ours', 'created': 1, 'expires': 0});
    // As the app starts again: the keys read back from the vault.
    final again = DealRooms(vault: vault, http: () => relay, now: () => now);
    final list = await again.refresh(filesBase: filesBase, signer: signer);
    expect([for (final l in list) l.id], [mine.id]);
    final l = list.single;
    expect([l.title, l.files, l.watermark, l.downloads, l.open, l.views], ['Series A', [(name: 'Term sheet.pdf', size: 48213)], true, false, true, 0]);
    expect(relay.requests.last.method, 'GET');
  });

  test('who opened a link, newest first, each opened with the link\'s key; a view that doesn\'t open is left out', () async {
    final link = await make();
    String view(Map v) => dealSeal(link.key, utf8.encode(jsonEncode(v)), view: true);
    relay.views[link.id] = [
      {'at': 1000, 'v': view({'n': 'Ada', 'e': 'ada@example.com', 'f': 0, 'ua': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Chrome/120.0 Safari/537.36'})},
      {'at': 2000, 'v': 'tampered'},
      {'at': 3000, 'v': view({'f': -1, 'ua': 'Mozilla/5.0 (Windows NT 10.0) Firefox/121.0'})},
    ];
    final views = await rooms.views(link, filesBase: filesBase, signer: signer);
    expect([for (final v in views) (v.at.millisecondsSinceEpoch, v.who, v.file, v.browser)], [
      (3000, 'Someone', null, 'Firefox on Windows'),
      (1000, 'Ada · ada@example.com', 0, 'Chrome on Mac'),
    ]);
    expect(relay.requests.last.url.path, '/share/${link.id}/views');
  });

  test('a link turned off, then on with a new end counted from now, and the list read again', () async {
    final link = await make();
    await rooms.change(link, filesBase: filesBase, signer: signer, on: false);
    final off = relay.requests.firstWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(utf8.decode(off.body)), {'revoked': true});
    expect(rooms.links!.single.revoked, isTrue);
    expect(rooms.links!.single.open, isFalse);
    await rooms.change(link, filesBase: filesBase, signer: signer, on: true, life: DealLife.day);
    final on = relay.requests.lastWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(utf8.decode(on.body)), {'revoked': false, 'expires': now.add(const Duration(days: 1)).millisecondsSinceEpoch});
    expect(rooms.links!.single.open, isTrue);
  });

  test('a link removed is gone from the relay, the list and this device\'s keys', () async {
    final a = await make();
    final b = await make();
    await rooms.remove(a, filesBase: filesBase, signer: signer);
    expect(relay.requests.last.method, 'DELETE');
    expect(relay.requests.last.url.path, '/share/${a.id}');
    expect([for (final l in rooms.links!) l.id], [b.id]);
    expect((jsonDecode(vault.value!) as Map).keys, [b.id]);
  });

  test('what the relay refuses comes back in its own words; a relay without links says it doesn\'t make them', () async {
    relay.refuse = (403, {'err': 'Not your space'});
    await expectLater(make(), throwsA(isA<FilesError>().having((e) => e.message, 'message', 'Not your space')));
    relay.refuse = (404, null);
    await expectLater(make(), throwsA(isA<FilesError>().having((e) => e.message, 'message', 'This relay doesn\'t make links yet.')));
    relay.refuse = (502, null);
    await expectLater(make(), throwsA(isA<FilesError>().having((e) => e.message, 'message', 'The relay said 502.')));
    expect(vault.value, isNull, reason: 'no key kept for a link that wasn\'t made');
  });

  test('a vault whose words are not a list of keys is read as none, not an error', () async {
    vault.value = 'not json';
    final list = await rooms.refresh(filesBase: filesBase, signer: signer);
    expect(list, isEmpty);
  });

  test('the routes are the relay\'s own beside its files, and a relay that isn\'t satellite.im\'s is named in the link', () {
    expect(dealBase(Uri.parse('https://relay.example:8443/files')).toString(), 'https://relay.example:8443/share');
    expect(dealBase(Uri.parse('https://relay.example/x/files/')).toString(), 'https://relay.example/x/share');
    expect(dealHost(Uri.parse('https://relay.example:8443/share')), 'relay.example:8443');
    expect(dealHost(Uri.parse('https://relay.example:443/share')), 'relay.example');
    expect(dealHost(Uri.parse('https://satellite.im/share')), '');
  });
}

class _Vault implements DealKeyVault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

typedef _Request = ({String method, Uri url, Map<String, String> headers, List<int> body});

/// The relay's share routes as relay/lib/shares.dart answers them, in memory.
class _Relay implements FilesHttp {
  final requests = <_Request>[];
  final shares = <Map<String, Object?>>[];
  final views = <String, List<Map>>{};
  (int, Map?)? refuse;
  String? lastId;
  var _n = 0;

  @override
  Future<FilesAnswer> send(String method, Uri url, Map<String, String> headers, List<int>? body) async {
    requests.add((method: method, url: url, headers: headers, body: body ?? const []));
    FilesAnswer answer(int status, Object? json) => (status: status, body: Stream.value(utf8.encode(json == null ? '' : jsonEncode(json))));
    if (refuse case (final status, final json)) return answer(status, json);
    final parts = url.pathSegments;
    final id = parts.length > 1 ? parts[1] : null;
    final sent = body == null || body.isEmpty ? null : jsonDecode(utf8.decode(body)) as Map;
    switch ((method, parts.length)) {
      case ('POST', 1):
        lastId = (++_n).toRadixString(16).padLeft(32, '0');
        shares.add({'id': lastId, 'manifest': sent!['manifest'], 'created': 1, 'expires': sent['expires'], 'views': 0});
        return answer(200, {'id': lastId});
      case ('GET', 1):
        return answer(200, {'shares': shares});
      case ('GET', 3):
        return answer(200, {'views': views[id] ?? const []});
      case ('PATCH', 2):
        final s = shares.firstWhere((s) => s['id'] == id);
        if (sent!['revoked'] is bool) {
          s['revoked'] = sent['revoked'];
          s['gone'] = sent['revoked'] == true ? 'revoked' : null;
        }
        if (sent['expires'] is int) s['expires'] = sent['expires'];
        return answer(200, {'ok': true});
      case ('DELETE', 2):
        shares.removeWhere((s) => s['id'] == id);
        return answer(200, {'ok': true});
    }
    return answer(404, null);
  }

  @override
  void close({bool force = false}) {}
}
