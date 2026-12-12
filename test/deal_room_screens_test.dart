import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart' show GlacierSwitch;
import 'package:ghost_messaging/files/deal_link.dart';
import 'package:ghost_messaging/files/files_http.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/files/files_store.dart';
import 'package:ghost_messaging/kit/settings_kit.dart' show Pick;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/ui/files_space/deal_room.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/space_call_harness.dart';

/// A deal room's screens (lib/ui/files_space/deal_room.dart; Matt, 2026-12-03, "a private deal room"): Share as a
/// link makes the link with what was chosen (how long it stays open, whether viewers are asked who they are, whether
/// downloads are offered, its title), copies it and shows it; Shared links lists the space's links with how each
/// stands and how often it was opened; one link shows who opened what, and is turned off, on again, and removed after
/// asking. What the requests are and how they are signed is test/deal_rooms_test.dart's; the relay is stood in for by
/// [_Relay], answering as relay/lib/shares.dart does.
void main() {
  const space = VoiceChannel(seed: '9393939393939393939393939393939393939393939393939393939393939393', name: 'Series A', kind: SpaceKind.files);
  final signer = KeysSigner(NetKeys.generate());
  final now = DateTime(2026, 12, 11, 12);
  late Directory dir;
  late FilesStore store;
  late _Relay relay;
  late DealRooms rooms;
  late List<String> copied;

  SpaceFile file(int n, String name, int size) => SpaceFile(
        id: n.toRadixString(16).padLeft(32, '0'),
        name: name,
        size: size,
        mime: 'application/pdf',
        sha: '',
        key: Uint8List.fromList(List.filled(32, n)),
        prefix: Uint8List(8),
        by: 'me',
        byName: 'Me',
        at: now.millisecondsSinceEpoch,
      );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('deal-room-screens-');
    store = FilesStore.forTest(base: Uri.parse('https://relay.example/files'), signer: signer, data: dir);
    relay = _Relay();
    rooms = DealRooms(vault: _Vault(), http: () => relay, now: () => now);
    copied = [];
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> show(WidgetTester tester, Widget page) async {
    final h = await SpaceHarness.load(tester);
    // The clipboard, kept here once the harness has put in its own answer of nothing.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add('${(call.arguments as Map)['text']}');
      return null;
    });
    await h.shoot(tester, page, 'deal-room', dir: '../build/test-shots');
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tapIn(WidgetTester tester, String key, Type type) async {
    final target = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(type));
    await tester.ensureVisible(target.first);
    await tester.pump();
    await tester.tap(target.first);
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await settle(tester);
  }

  testWidgets('a link is made with what was chosen, copied, and shown where the button was', (tester) async {
    final files = [file(1, 'Term sheet.pdf', 48213), file(2, 'Cap table.pdf', 2000)];
    await show(tester, DealShareScreen(channel: space, files: files, store: store, title: 'Series A', rooms: rooms));
    expect(find.text('2 files · ${fileSize(50213)}'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('deal-title')).last, '  Data room  ');
    await tapIn(tester, 'deal-life-never', Pick);
    await tapIn(tester, 'deal-watermark', GlacierSwitch);
    await tapIn(tester, 'deal-downloads', GlacierSwitch);
    await tapText(tester, 'Make the link');
    final sent = jsonDecode(utf8.decode(relay.requests.single.body)) as Map;
    expect(sent['expires'], 0, reason: 'until turned off');
    expect(sent['blobs'], [files[0].id, files[1].id]);
    final link = rooms.links!.single;
    expect([link.title, link.watermark, link.downloads], ['Data room', false, true]);
    expect(copied, [link.url]);
    expect(find.byKey(const ValueKey('deal-made')), findsOneWidget);
    expect(find.text(link.url), findsOneWidget);
    expect(find.text('Make the link'), findsNothing);
    // The first "Link copied." put away before the row under it is pressed.
    await tester.pump(const Duration(seconds: 6));
    await tapText(tester, 'Copy the link');
    expect(copied, [link.url, link.url]);
  });

  testWidgets('a link the relay refuses says why, and the page stays as it was to try again', (tester) async {
    relay.refuse = (403, {'err': 'Not your space'});
    await show(tester, DealShareScreen(channel: space, files: [file(1, 'Term sheet.pdf', 10)], store: store, title: 'Series A', rooms: rooms));
    expect(find.text('Term sheet.pdf · ${fileSize(10)}'), findsOneWidget);
    await tapText(tester, 'Make the link');
    expect(find.textContaining('Not your space'), findsWidgets);
    expect(copied, isEmpty);
    expect(find.text('Make the link'), findsOneWidget);
  });

  testWidgets('Shared links: each with how it stands and how often it was opened; none, it says how to make one', (tester) async {
    await show(tester, DealLinksScreen(channel: space, store: store, rooms: rooms));
    await settle(tester);
    expect(find.text('No links yet. Press and hold a file or a folder and choose Share as a link.'), findsOneWidget);
    final open = await rooms.make(filesBase: Uri.parse('https://relay.example/files'), space: 's', token: 't', signer: signer, life: DealLife.never,
        manifest: DealManifest(title: 'Open one', from: 'Me', files: [file(1, 'a.pdf', 1)], watermark: true, downloads: false));
    final off = await rooms.make(filesBase: Uri.parse('https://relay.example/files'), space: 's', token: 't', signer: signer, life: DealLife.day,
        manifest: DealManifest(title: '', from: 'Me', files: [file(2, 'b.pdf', 1)], watermark: true, downloads: false));
    relay.shares.firstWhere((s) => s['id'] == open.id)['views'] = 1;
    relay.shares.firstWhere((s) => s['id'] == off.id)
      ..['views'] = 3
      ..['revoked'] = true
      ..['gone'] = 'revoked';
    await show(tester, DealLinksScreen(key: const ValueKey('again'), channel: space, store: store, rooms: rooms));
    await settle(tester);
    expect(find.text('Open · 1 view'), findsOneWidget);
    expect(find.text('Shared files'), findsOneWidget, reason: 'a link with no title');
    expect(find.text('Off · 3 views'), findsOneWidget);
  });

  testWidgets('one link: who opened what, turned off and on again, and removed only once asked', (tester) async {
    final link = await rooms.make(filesBase: Uri.parse('https://relay.example/files'), space: 's', token: 't', signer: signer, life: DealLife.week,
        manifest: DealManifest(title: 'Data room', from: 'Me', files: [file(1, 'Term sheet.pdf', 1), file(2, 'Cap table.pdf', 1)], watermark: true, downloads: false));
    String view(Map v) => dealSeal(link.key, utf8.encode(jsonEncode(v)), view: true);
    relay.views[link.id] = [
      {'at': now.millisecondsSinceEpoch, 'v': view({'n': 'Ada', 'e': 'ada@example.com', 'f': 1, 'ua': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Chrome/120.0 Safari/537.36'})},
    ];
    await show(tester, DealLinkScreen(channel: space, store: store, link: link, rooms: rooms));
    await settle(tester);
    expect(find.text('Ada · ada@example.com'), findsOneWidget);
    expect(find.text('Opened Cap table.pdf · 2026-12-11 12:00 · Chrome on Mac'), findsOneWidget);
    expect(find.text(link.url), findsOneWidget);

    await tapText(tester, 'Turn the link off');
    expect(rooms.links!.single.gone, 'revoked');
    expect(find.text('Turn the link on'), findsOneWidget);
    await tapText(tester, 'Turn the link on');
    expect(rooms.links!.single.gone, isNull);
    expect(find.text('Turn the link off'), findsOneWidget);

    await tapText(tester, 'Remove the link');
    expect(find.text('Remove this link? It stops opening, and who opened it is forgotten. The files stay in the space.'), findsOneWidget);
    expect(relay.shares, hasLength(1), reason: 'nothing removed by asking');
    await tapText(tester, 'Remove');
    expect(relay.shares, isEmpty);
    expect(rooms.links, isEmpty);
  });

  testWidgets('a link that ran out is opened for another week', (tester) async {
    final link = await rooms.make(filesBase: Uri.parse('https://relay.example/files'), space: 's', token: 't', signer: signer, life: DealLife.day,
        manifest: DealManifest(title: 'Old', from: 'Me', files: [file(1, 'a.pdf', 1)], watermark: false, downloads: true));
    relay.shares.single['gone'] = 'expired';
    await rooms.refresh(filesBase: Uri.parse('https://relay.example/files'), signer: signer);
    await show(tester, DealLinkScreen(channel: space, store: store, link: rooms.links!.single, rooms: rooms));
    await settle(tester);
    expect(find.text('Nobody has opened it yet.'), findsOneWidget);
    expect(find.text('This link doesn\'t ask viewers who they are, so each view says only when and in what browser.'), findsOneWidget);
    await tapText(tester, 'Open it for another week');
    final patch = relay.requests.lastWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(utf8.decode(patch.body)), {'expires': now.add(const Duration(days: 7)).millisecondsSinceEpoch}, reason: 'a new end, and nothing else');
    expect(patch.url.path, '/share/${link.id}');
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

/// The relay's share routes (relay/lib/shares.dart), kept in memory.
class _Relay implements FilesHttp {
  final requests = <_Request>[];
  final shares = <Map<String, Object?>>[];
  final views = <String, List<Map>>{};
  (int, Map?)? refuse;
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
        final made = (++_n).toRadixString(16).padLeft(32, '0');
        shares.add({'id': made, 'manifest': sent!['manifest'], 'created': 1, 'expires': sent['expires'], 'views': 0});
        return answer(200, {'id': made});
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
