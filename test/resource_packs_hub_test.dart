import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/packs/resource_pack.dart';
import 'package:image/image.dart' as img;

/// The packs kept on this device and the hub they come from (lib/packs/resource_pack.dart's [ResourcePacks]), as
/// Settings › Appearance › Textures uses them: the hub's list, a pack fetched, kept and drawn with, another chosen,
/// plain stone, a pack taken off again, and a hub that fails or sends too much. What a pack is read as is
/// test/resource_pack_test.dart's. The hub is stood in for by a server on this machine ([_Hub]); nothing is fetched
/// from anywhere else.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Hub hub;
  late ResourcePacks packs;
  late AppState app;

  const duck = PackEntry(id: 'pack-duckscape', name: 'duckscape', author: 'degradee', commit: '895309cf7c498845c2300975e9e8b52314dcf223');
  const amber = PackEntry(id: 'pack-amber', name: 'Amber', author: 'A test', commit: '0123456789abcdef0123456789abcdef01234567');

  setUpAll(() {
    // Real sockets to the stand-in hub: the test binding answers every HTTP request with 400 otherwise.
    HttpOverrides.global = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });

  setUp(() async {
    root = Directory.systemTemp.createTempSync('packs-hub-');
    hub = await _Hub.start();
    hub.list = [duck.toJson(), amber.toJson(), {'internalName': '../escape', 'commit': duck.commit}, 'not a pack'];
    hub.archives = {duck.commit: _pack(0x3A3038), amber.commit: _pack(0xC08020)};
    packs = ResourcePacks(root: root, listUrl: '${hub.base}/manifest.js', archiveUrl: (e) => '${hub.base}/archive/${e.commit}.zip');
    app = AppState();
  });

  tearDown(() async {
    await hub.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('the hub\'s list is its packs by name, what is not a pack this can take left out', () async {
    final list = await packs.hub();
    expect([for (final e in list) e.id], ['pack-amber', 'pack-duckscape'], reason: 'by name, a to z, whatever case');
    expect(ResourcePacks.nameOf(list.last), 'Duckscape', reason: 'the usual pack goes by the name the app gave it');
    expect(ResourcePacks.nameOf(list.first), 'Amber');
  });

  test('nothing is kept here until a pack is installed; installed, it is kept, drawn with, and chosen', () async {
    expect(packs.installed(), isEmpty);
    expect(ResourcePacks.chosen(app), ResourcePacks.usual, reason: 'the usual pack until something else is chosen');
    await packs.install(app, amber);
    expect(packs.current!.entry.id, 'pack-amber');
    expect(ResourcePacks.chosen(app), 'pack-amber');
    expect([for (final e in packs.installed()) e.id], ['pack-amber']);
    expect(hub.paths, ['/archive/${amber.commit}.zip'], reason: 'the archive at the commit the hub listed, and nothing else');
  });

  test('a pack whose archive has gone from the disk is not listed as kept', () async {
    await packs.install(app, amber);
    await packs.install(app, duck);
    File('${root.path}/pack-amber.zip').deleteSync();
    expect([for (final e in packs.installed()) e.id], ['pack-duckscape']);
  });

  test('another pack kept here is read from the disk when chosen, with nothing fetched', () async {
    await packs.install(app, amber);
    await packs.install(app, duck);
    hub.paths.clear();
    // As the app starts again: a new set of packs over the same folder.
    final again = ResourcePacks(root: root, listUrl: '${hub.base}/manifest.js', archiveUrl: (e) => '${hub.base}/archive/${e.commit}.zip');
    await again.start(app);
    expect(again.current!.entry.id, 'pack-duckscape', reason: 'the one chosen last');
    await again.use(app, 'pack-amber');
    expect(again.current!.entry.id, 'pack-amber');
    expect(hub.paths, isEmpty);
  });

  test('plain stone is no pack, and stays chosen', () async {
    await packs.install(app, amber);
    await packs.use(app, '');
    expect(packs.current, isNull);
    expect(ResourcePacks.chosen(app), '');
    expect(packs.usedBy(app), isNull);
  });

  test('a pack taken off is gone from the disk, and where it was in use the look is plain stone, not fetched again', () async {
    await packs.install(app, amber);
    await packs.install(app, duck);
    await packs.remove(app, 'pack-amber');
    expect([for (final e in packs.installed()) e.id], ['pack-duckscape']);
    expect(ResourcePacks.chosen(app), 'pack-duckscape', reason: 'another pack was in use: it still is');
    hub.paths.clear();
    await packs.remove(app, 'pack-duckscape');
    expect(packs.installed(), isEmpty);
    expect(packs.current, isNull);
    expect(ResourcePacks.chosen(app), '', reason: 'plain stone said outright, so the usual pack is not fetched behind the person\'s back');
    expect(hub.paths, isEmpty);
  });

  test('fetched by itself: the pack chosen, from the commit the hub lists, kept and drawn with', () async {
    app.set(ResourcePacks.pref, 'pack-duckscape');
    final told = <String?>[];
    packs.addListener(() => told.add(packs.fetching));
    await packs.fetch(app, 'pack-duckscape');
    expect(told.first, 'pack-duckscape', reason: 'Settings shows it arriving');
    expect(packs.fetching, isNull);
    expect(packs.failed, isNull);
    expect(packs.current!.entry.id, 'pack-duckscape');
    expect(hub.paths, ['/manifest.js', '/archive/${duck.commit}.zip']);
    expect([for (final e in packs.installed()) e.id], ['pack-duckscape']);
  });

  test('fetched for a choice that changed on the way: kept, but not drawn with', () async {
    app.set(ResourcePacks.pref, '');
    await packs.fetch(app, 'pack-duckscape');
    expect(packs.current, isNull);
    expect([for (final e in packs.installed()) e.id], ['pack-duckscape']);
  });

  test('a pack the hub doesn\'t have, or a hub that is away, fails quietly and says which', () async {
    await packs.fetch(app, 'pack-nowhere');
    expect(packs.failed, 'pack-nowhere');
    expect(packs.current, isNull);
    hub.status = 503;
    await packs.fetch(app, 'pack-duckscape');
    expect(packs.failed, 'pack-duckscape');
    expect(packs.fetching, isNull, reason: 'it can be tried again');
    expect(packs.installed(), isEmpty);
  });

  test('a hub that answers with an error, a list that is not one, or an archive too large is refused', () async {
    hub.status = 500;
    await expectLater(packs.hub(), throwsA(isA<HttpException>()));
    hub
      ..status = null
      ..listBody = utf8.encode('{"not": "a list"}');
    await expectLater(packs.hub(), throwsFormatException);
    hub
      ..listBody = null
      ..archives = {amber.commit: Uint8List(ResourcePack.mostArchive + 64 * 1024)};
    await expectLater(packs.install(app, amber), throwsFormatException);
    expect(packs.installed(), isEmpty, reason: 'nothing kept of it');
    expect(ResourcePacks.chosen(app), ResourcePacks.usual, reason: 'what was chosen stays chosen');
  });

  test('an archive that is not a pack is not kept, and what was in use stays in use', () async {
    await packs.install(app, duck);
    final none = Archive()..addFile(ArchiveFile.bytes('folder/README.md', utf8.encode('not a pack')));
    hub.archives = {amber.commit: Uint8List.fromList(ZipEncoder().encode(none))};
    await expectLater(packs.install(app, amber), throwsFormatException);
    expect(packs.current!.entry.id, 'pack-duckscape');
    expect([for (final e in packs.installed()) e.id], ['pack-duckscape']);
  });
}

/// A pack as the hub serves one, small: an archive of one folder with a few of the game's pictures, each flat [rgb].
Uint8List _pack(int rgb) {
  final archive = Archive();
  img.Image flat(int w, int h) {
    final image = img.Image(width: w, height: h, numChannels: 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        image.setPixelRgba(x, y, (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF, 255);
      }
    }
    return image;
  }

  for (final (name, w, h) in [('chatbox/button', 56, 22), ('dialog/background', 8, 8), ('resizeable_mode/side_panel_background', 8, 8)]) {
    archive.addFile(ArchiveFile.bytes('resource-packs-0123/$name.png', img.encodePng(flat(w, h))));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// The hub on this machine: its list at /manifest.js and each archive at /archive/<commit>.zip; [status] where set
/// answers every request with it.
class _Hub {
  _Hub._(this._server);
  final HttpServer _server;
  List<Object?> list = const [];
  List<int>? listBody;
  Map<String, Uint8List> archives = const {};
  int? status;
  final paths = <String>[];

  String get base => 'http://127.0.0.1:${_server.port}';

  static Future<_Hub> start() async {
    final hub = _Hub._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    hub._server.listen(hub._serve);
    return hub;
  }

  Future<void> _serve(HttpRequest r) async {
    try {
      paths.add(r.uri.path);
      final res = r.response;
      final zip = RegExp(r'^/archive/([0-9a-f]{40})\.zip$').firstMatch(r.uri.path);
      final body = r.uri.path == '/manifest.js' ? (listBody ?? utf8.encode(jsonEncode(list))) : (zip == null ? null : archives[zip[1]]);
      if (status != null || body == null) {
        res.statusCode = status ?? 404;
      } else {
        res.add(body);
      }
      await res.close();
    } catch (_) {
      // The app stopped reading (an archive too large) and went.
    }
  }

  Future<void> close() => _server.close(force: true);
}
