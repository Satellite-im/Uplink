import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ai/qwen.dart' show fetchFileInto;
import 'package:ghost_messaging/inbox/helper_store.dart';

/// The helpers a computer fetches (lib/inbox/helper_store.dart; Matt, 2026-12-11: "make them download into the app"):
/// what came is run only where it is the file this build pins, wherever it came from.
void main() {
  late Directory root;
  late HttpServer server;
  late List<int> served;
  var asked = 0;

  final helper = List<int>.generate(70000, (i) => (i * 31 + 7) % 251);
  HelperPin pinOf(List<int> bytes, {String file = 'signal-sidecar'}) => HelperPin(file: file, version: 'abc1234', sha256: sha256.convert(bytes).toString(), bytes: bytes.length);

  HelperStore store({Map<String, HelperPin>? pins, String? platform = 'mac-arm64'}) =>
      HelperStore(pins: pins ?? {'mac-arm64/signal': pinOf(helper)}, root: root, platform: platform, base: 'http://127.0.0.1:${server.port}/helpers');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('helpers');
    served = helper;
    asked = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked++;
      final range = request.headers.value(HttpHeaders.rangeHeader);
      final from = range == null ? 0 : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      // As the standard has it: nothing after the end is asked for in vain.
      if (from >= served.length) {
        request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        await request.response.close();
        return;
      }
      request.response.statusCode = from > 0 ? HttpStatus.partialContent : HttpStatus.ok;
      request.response.add(served.sublist(from));
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  test('a helper is fetched once, kept under its SHA-256, and can be run', () async {
    final s = store();
    expect(s.offers('signal'), isTrue);
    expect(s.wanting('signal'), isTrue);
    final path = await s.ensure('signal');
    final pin = s.pin('signal')!;
    expect(path, '${root.path}/signal/${pin.sha256}/signal-sidecar');
    expect(File(path!).readAsBytesSync(), helper);
    expect(File(path).statSync().mode & 0x49, 0x49, reason: 'anyone may run it');
    expect(s.wanting('signal'), isFalse);
    expect(s.progress('signal'), isNull);
    // Asked again, by this start or a later one, it is not fetched again.
    expect(await s.ensure('signal'), path);
    expect(await store().ensure('signal'), path);
    expect(asked, 1);
  });

  test('what is not the pinned file is refused and thrown away, and nothing of it is kept', () async {
    served = [...helper]..[100] ^= 1;
    final s = store();
    expect(await s.ensure('signal'), isNull);
    expect(s.error('signal'), contains('not the file'));
    expect(s.kept('signal'), isNull);
    expect(root.listSync(recursive: true).whereType<File>(), isEmpty);
    // The right file, asked for again, is taken.
    served = helper;
    expect(await s.ensure('signal'), isNotNull);
    expect(s.error('signal'), isNull);
  });

  test('a fetch goes on from the part an earlier try left', () async {
    final s = store();
    final pin = s.pin('signal')!;
    final part = File('${root.path}/signal/${pin.sha256}/signal-sidecar.part');
    await part.create(recursive: true);
    await part.writeAsBytes(helper.sublist(0, 30000));
    final path = await s.ensure('signal');
    expect(File(path!).readAsBytesSync(), helper);
  });

  test('a kept helper changed on disk is not run: it is fetched again', () async {
    final path = (await store().ensure('signal'))!;
    // Same size, other bytes: only reading it whole tells.
    await File(path).writeAsBytes([...helper]..[5] ^= 0xff);
    final again = await store().ensure('signal');
    expect(again, path);
    expect(File(path).readAsBytesSync(), helper);
    expect(asked, 2);
  });

  test('a server that does not answer leaves a reason, and no file', () async {
    final s = store();
    await server.close(force: true);
    expect(await s.ensure('signal'), isNull);
    expect(s.error('signal'), contains('Couldn\'t download'));
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  });

  test('a helper beside the app wins, and nothing is fetched', () async {
    final beside = File('${root.path}/beside-sidecar')..writeAsBytesSync([1, 2, 3]);
    expect(await store().locate('signal', beside: ['/nowhere/at/all', beside.path]), beside.path);
    expect(asked, 0);
  });

  test('where this build pins none for this computer, nothing is offered or fetched', () async {
    for (final s in [store(platform: 'linux-x64'), store(pins: const {})]) {
      expect(s.offers('signal'), isFalse);
      expect(s.wanting('signal'), isFalse);
      expect(await s.locate('signal', beside: const []), isNull);
      expect(await s.ensure('signal'), isNull);
    }
    expect(asked, 0);
  });

  test('located without fetching, a helper not here is not brought down', () async {
    final s = store();
    expect(await s.locate('signal', beside: const [], fetch: false), isNull);
    expect(asked, 0);
    await s.ensure('signal');
    expect(await store().locate('signal', beside: const [], fetch: false), isNotNull);
  });

  test('a newer pin leaves the older copy behind, and forgetting takes all of it', () async {
    final old = (await store().ensure('signal'))!;
    final newer = [...helper, 9, 9, 9];
    served = newer;
    final s = store(pins: {'mac-arm64/signal': pinOf(newer)});
    final path = (await s.ensure('signal'))!;
    expect(path, isNot(old));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(File(old).existsSync(), isFalse);
    expect(File(path).existsSync(), isTrue);
    await s.forget('signal');
    expect(Directory('${root.path}/signal').existsSync(), isFalse);
    expect(s.wanting('signal'), isTrue);
  });

  test('while it is fetched its listeners are told, and the part in hand is between 0 and 1', () async {
    final s = store();
    final seen = <double>[];
    s.addListener(() {
      final p = s.progress('signal');
      if (p != null) seen.add(p);
    });
    final going = s.ensure('signal');
    expect(s.progress('signal'), isNotNull);
    expect(identical(s.ensure('signal'), going), isTrue, reason: 'asked again meanwhile, it waits for the same fetch');
    await going;
    expect(seen, isNotEmpty);
    expect(seen.every((p) => p >= 0 && p <= 1), isTrue);
  });

  // The second audit of the bridges, 2026-12-12.
  test('changed after one start, it is not run at the next, in the same run of the app', () async {
    final s = store();
    final path = (await s.ensure('signal'))!;
    await File(path).writeAsBytes([...helper]..[5] ^= 0xff);
    expect(await s.ensure('signal'), path);
    expect(File(path).readAsBytesSync(), helper);
    expect(asked, 2);
  });

  test('quit after the last of it came: what is here is checked, and nothing is asked for', () async {
    final s = store();
    final part = File('${root.path}/signal/${s.pin('signal')!.sha256}/signal-sidecar.part');
    await part.create(recursive: true);
    await part.writeAsBytes(helper);
    final path = await s.ensure('signal');
    expect(File(path!).readAsBytesSync(), helper);
    expect(File(path).statSync().mode & 0x49, 0x49);
    expect(asked, 0);
    // As long, and not the file: thrown away, and fetched whole at the next try.
    await File(path).delete();
    await part.writeAsBytes([...helper]..[1] ^= 1);
    expect(await s.ensure('signal'), isNull);
    expect(part.existsSync(), isFalse);
    expect(await s.ensure('signal'), path);
    // Longer than the file is begun again.
    await File(path).delete();
    await part.writeAsBytes([...helper, 1, 2, 3]);
    expect(await s.ensure('signal'), path);
  });

  test('a server with nothing after what is here is asked for all of it', () async {
    final at = '${root.path}/some';
    await File('$at.part').writeAsBytes([...helper, 1]);
    await fetchFileInto('http://127.0.0.1:${server.port}/x', at, got: (_, _) {}, stop: () => false);
    expect(File('$at.part').readAsBytesSync(), helper);
    expect(asked, 2);
  });

  test('a kept helper that was never made to run is made so', () async {
    final s = store();
    final path = (await s.ensure('signal'))!;
    Process.runSync('/bin/chmod', ['644', path]);
    expect(await s.ensure('signal'), path);
    expect(File(path).statSync().mode & 0x49, 0x49);
    expect(asked, 1);
  });

  test('a server that sends more than the file is stopped', () async {
    served = List.filled(30 << 20, 7);
    final s = store();
    var most = 0;
    final part = File('${root.path}/signal/${s.pin('signal')!.sha256}/signal-sidecar.part');
    await fetchFileInto('http://127.0.0.1:${server.port}/x', part.path.replaceAll('.part', ''), most: helper.length, got: (got, _) => most = got, stop: () => false);
    expect(most, lessThan(10 << 20), reason: 'the piece that went over, and no more of the 30 MB');
    expect(part.lengthSync(), most);
    expect(await s.ensure('signal'), isNull);
    expect(s.error('signal'), contains('not the file'));
    expect(root.listSync(recursive: true).whereType<File>(), isEmpty);
  });
}
