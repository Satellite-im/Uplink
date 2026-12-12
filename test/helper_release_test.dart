// What tool/release-helpers.mjs made is what a copy of the app would take, and it runs: each file in
// build/release-helpers (pins.json, helpers/<name>/<sha256>/<file>) is served from this computer as satellite.im
// would serve it, fetched by HelperStore against the pin the tool wrote for it, and, where it is this computer's own
// kind, started as the app starts a helper and asked for its first line. Run after `node tool/release-helpers.mjs`
// and before `--publish --built`; with nothing built it has nothing to check and says so.
//
// After a publish, `UPLINK_HELPERS_LIVE=1 flutter test test/helper_release_test.dart` asks the site itself: every pin
// this build carries (lib/inbox/helper_pins.g.dart) is fetched from the backend's address (lib/site.dart) as a copy of the app would fetch it,
// with its licence and its source's address beside it, and this computer's own are run. Without that it asks nothing
// of the network.
//
// Matt, 2026-12-11: "go ahead and break out plugins and integrations as well and make them download into the app".
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/inbox/helper_pins.g.dart';
import 'package:ghost_messaging/inbox/helper_store.dart';
import 'package:ghost_messaging/site.dart' show backendUrl;

/// Starts the helper [name] at [path] as the app starts it, where it is this computer's own kind. Every helper says a
/// line of JSON first; the Google Messages one waits to be asked, so it is only seen to start and stay up; Telegram's
/// library is opened as the app opens it, and has the call the app makes first.
Future<void> runs(String key, String name, String path, Directory root) async {
  if (name == 'tdjson') {
    expect(DynamicLibrary.open(path).providesSymbol('td_create_client_id'), isTrue, reason: '$key opens, but is not TDLib');
    return;
  }
  final dir = await Directory('${root.path}/run-$name').create();
  final process = await Process.start(path, ['--dir', dir.path]);
  addTearDown(process.kill);
  if (name == 'gm') {
    final ended = await process.exitCode.timeout(const Duration(seconds: 2), onTimeout: () => -1);
    expect(ended, -1, reason: '$key ended by itself as soon as it started');
  } else {
    final first = await process.stdout.transform(utf8.decoder).transform(const LineSplitter()).first.timeout(const Duration(seconds: 20));
    expect(jsonDecode(first), isA<Map>(), reason: '$key said "$first"');
  }
  process.kill();
}

void main() {
  final out = Directory('build/release-helpers');
  final pinsFile = File('${out.path}/pins.json');
  final built = pinsFile.existsSync() ? (jsonDecode(pinsFile.readAsStringSync()) as Map).cast<String, Object?>() : const <String, Object?>{};
  // Only what this run of the tool left on disk: a pin carried over from an earlier release has no file here.
  final here = <String, HelperPin>{
    for (final e in built.entries)
      if (e.value case {'file': final String file, 'version': final String version, 'sha256': final String sha256, 'bytes': final int bytes})
        if (File('${out.path}/helpers/${e.key.split('/').last}/$sha256/$file').existsSync()) e.key: HelperPin(file: file, version: version, sha256: sha256, bytes: bytes),
  };

  test('each helper the tool built is fetched against its pin, kept, and runs on this kind of computer', () async {
    if (here.isEmpty) {
      markTestSkipped('nothing in build/release-helpers: node tool/release-helpers.mjs first');
      return;
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final file = File('${out.path}${request.uri.path}');
      if (!request.uri.path.startsWith('/helpers/') || request.uri.path.contains('..') || !file.existsSync()) {
        request.response.statusCode = 404;
      } else {
        request.response.contentLength = file.lengthSync();
        await request.response.addStream(file.openRead());
      }
      await request.response.close();
    });
    final root = await Directory.systemTemp.createTemp('helper-release');
    addTearDown(() => root.delete(recursive: true));
    final mine = HelperStore.here;
    for (final platform in here.keys.map((k) => k.split('/').first).toSet()) {
      final store = HelperStore(pins: here, root: Directory('${root.path}/$platform'), platform: platform, base: 'http://127.0.0.1:${server.port}/helpers');
      for (final key in here.keys.where((k) => k.startsWith('$platform/'))) {
        final name = key.split('/').last;
        final path = await store.ensure(name);
        expect(path, isNotNull, reason: '$key: ${store.error(name)}');
        expect(File(path!).lengthSync(), here[key]!.bytes);
        // Beside it on the server, as the AGPL asks: its licence, and where its source is.
        for (final paper in ['LICENSE.txt', 'SOURCE.txt']) {
          expect(File('${out.path}/helpers/$name/${here[key]!.sha256}/$paper').lengthSync(), greaterThan(20), reason: '$key has no $paper beside it');
        }
        if (platform == mine) await runs(key, name, path, root);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('every helper this build pins is served by the site, with its papers, and runs on this kind of computer', () async {
    if (Platform.environment['UPLINK_HELPERS_LIVE'] != '1') {
      markTestSkipped('asks the site: UPLINK_HELPERS_LIVE=1 to run it');
      return;
    }
    expect(helperPins, isNotEmpty, reason: 'no helper is pinned in lib/inbox/helper_pins.g.dart');
    final root = await Directory.systemTemp.createTemp('helper-live');
    addTearDown(() => root.delete(recursive: true));
    final client = HttpClient();
    addTearDown(client.close);
    final mine = HelperStore.here;
    for (final platform in helperPins.keys.map((k) => k.split('/').first).toSet()) {
      // The store as the app has it (its pins, the site's address), keeping what it fetches in a folder of this test's.
      final store = HelperStore(root: Directory('${root.path}/$platform'), platform: platform);
      for (final key in helperPins.keys.where((k) => k.startsWith('$platform/'))) {
        final name = key.split('/').last;
        final path = await store.ensure(name);
        expect(path, isNotNull, reason: '$key: ${store.error(name)}');
        expect(File(path!).lengthSync(), helperPins[key]!.bytes);
        for (final paper in ['LICENSE.txt', 'SOURCE.txt']) {
          final answer = await (await client.getUrl(Uri.parse('$backendUrl/helpers/$name/${helperPins[key]!.sha256}/$paper'))).close();
          final bytes = await answer.fold<int>(0, (n, chunk) => n + chunk.length);
          expect(answer.statusCode, 200, reason: '$key has no $paper beside it on the site');
          expect(bytes, greaterThan(20), reason: '$key has an empty $paper on the site');
        }
        if (platform == mine) await runs(key, name, path, root);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
