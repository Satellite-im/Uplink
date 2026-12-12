import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ai/qwen.dart';
import 'package:ghost_messaging/ai/qwen_files_io.dart' as files;

/// Fetching and keeping the device's own Qwen (lib/ai/qwen.dart, lib/ai/qwen_files_io.dart): Settings › Messages ›
/// Summaries and TL;DR's bar read [Qwen.state], [Qwen.got] and [Qwen.error] to say where the model stands, and a fetch
/// cut short must go on from where it stopped rather than start the 1.1 GB again. What it is asked and how its answers
/// are read is test/qwen_test.dart's.
///
/// Nothing is fetched from Hugging Face: the model's address is stood in for by a server on this machine
/// ([_ToHere]), which serves a few bytes that are not the model, so the SHA-256 check is seen to refuse them.
void main() {
  late Directory dir;
  late _Hub hub;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('qwen-download-');
    Directory('${dir.path}/models').createSync();
    hub = await _Hub.start();
    Qwen.folder = dir.path;
    Qwen.debugAsk = null;
    Qwen.instance.debugReset(state: QwenState.absent);
  });

  tearDown(() async {
    Qwen.folder = null;
    Qwen.instance.debugReset();
    await hub.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  String modelPath() => '${dir.path}/models/${Qwen.file}';

  group('the model\'s file (qwen_files_io.dart)', () {
    test('a fresh fetch writes the part from nothing, and says how much of how much has come', () async {
      final body = _bytes(300 * 1024);
      hub.body = body;
      final path = modelPath();
      final heard = <(int, int?)>[];
      await files.fetchInto(hub.url, path, got: (got, whole) => heard.add((got, whole)), stop: () => false);
      expect(File('$path.part').readAsBytesSync(), body);
      expect(hub.ranges, [null], reason: 'nothing was asked to be skipped: there was no part');
      expect(heard.last, (body.length, body.length));
      expect([for (final h in heard) h.$1], orderedEquals([...heard.map((h) => h.$1)]..sort()), reason: 'what has come only grows');
    });

    test('a part an earlier try left is gone on from: only the rest is asked for, and added to it', () async {
      final body = _bytes(200 * 1024);
      hub.body = body;
      final path = modelPath();
      File('$path.part')
        ..createSync(recursive: true)
        ..writeAsBytesSync(body.sublist(0, 5000));
      final heard = <(int, int?)>[];
      await files.fetchInto(hub.url, path, got: (got, whole) => heard.add((got, whole)), stop: () => false);
      expect(hub.ranges, ['bytes=5000-']);
      expect(File('$path.part').readAsBytesSync(), body, reason: 'the part and the rest are the file whole');
      // What has come counts the part already here, and the whole is the whole file, not the rest of it.
      expect(heard.first.$1, greaterThan(5000));
      expect(heard.last, (body.length, body.length));
    });

    test('a server that will not skip sends it all again, and the part is written over rather than added to', () async {
      final body = _bytes(64 * 1024);
      hub
        ..body = body
        ..honoursRange = false;
      final path = modelPath();
      File('$path.part')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(4000, 7));
      await files.fetchInto(hub.url, path, got: (_, _) {}, stop: () => false);
      expect(hub.ranges, ['bytes=4000-'], reason: 'it was asked');
      expect(File('$path.part').readAsBytesSync(), body, reason: 'not 4000 stale bytes and then the file');
    });

    test('a server that answers with an error throws, and the part is left as it was to go on from', () async {
      hub.status = 503;
      final path = modelPath();
      File('$path.part')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      await expectLater(files.fetchInto(hub.url, path, got: (_, _) {}, stop: () => false), throwsA(isA<HttpException>()));
      expect(File('$path.part').readAsBytesSync(), [1, 2, 3]);
    });

    test('stopped, what came so far is kept', () async {
      hub.body = _bytes(512 * 1024);
      final path = modelPath();
      await files.fetchInto(hub.url, path, got: (_, _) {}, stop: () => true);
      final kept = File('$path.part').lengthSync();
      expect(kept, greaterThan(0));
      expect(kept, lessThanOrEqualTo(512 * 1024));
    });

    test('the part is checked whole by its SHA-256, put in place, and deleted with the file', () async {
      final path = modelPath();
      final body = _bytes(10000);
      File('$path.part')
        ..createSync(recursive: true)
        ..writeAsBytesSync(body);
      expect(await files.partSha256(path), sha256.convert(body).toString());
      expect(await files.sizeOf(path), isNull, reason: 'no model until the part is put in place');
      await files.keepPart(path);
      expect(await files.sizeOf(path), body.length);
      expect(File('$path.part').existsSync(), isFalse);
      File('$path.part').writeAsBytesSync([1]);
      await files.deleteModel(path);
      expect([File(path).existsSync(), File('$path.part').existsSync()], [false, false]);
      await files.deleteModel(path); // Nothing there: nothing thrown.
    });
  });

  group('Qwen as Settings sees it', () {
    test('looked for once: the model is ready only where the file is there whole, and absent otherwise', () async {
      Qwen.instance.debugReset();
      expect(Qwen.instance.state, QwenState.unsupported);
      await Qwen.instance.look();
      expect(Qwen.instance.state, QwenState.absent, reason: 'nothing in the folder');
      expect(Qwen.instance.ready, isFalse);

      // A file cut short (a copy that stopped) is not the model.
      Qwen.instance.debugReset();
      File(modelPath())
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      await Qwen.instance.look();
      expect(Qwen.instance.state, QwenState.absent);

      // The whole size: taken as the model (it was checked by its SHA-256 as it was put there). Made sparse, so the
      // test writes nothing like 1.1 GB.
      Qwen.instance.debugReset();
      File(modelPath()).openSync(mode: FileMode.write)
        ..truncateSync(Qwen.bytes)
        ..closeSync();
      await Qwen.instance.look();
      expect(Qwen.instance.state, QwenState.ready);
      expect(Qwen.instance.ready, isTrue);
    });

    test('a computer with no folder set has no model to offer, and fetching then does nothing', () async {
      Qwen.folder = null;
      Qwen.instance.debugReset();
      await Qwen.instance.look();
      expect(Qwen.instance.state, isNot(QwenState.ready));
      await _here(hub, () => Qwen.instance.download());
      expect(hub.asked, 0);
    });

    test('what came is not the model: it is thrown away, and the fetch says so and can be tried again', () async {
      hub.body = _bytes(100 * 1024);
      final states = <QwenState>[];
      void heard() => states.add(Qwen.instance.state);
      Qwen.instance.addListener(heard);
      addTearDown(() => Qwen.instance.removeListener(heard));

      await _here(hub, () => Qwen.instance.download());
      expect(hub.paths, ['/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/${Qwen.file}'], reason: 'Qwen\'s own file was asked for');
      expect(states.first, QwenState.downloading);
      expect(Qwen.instance.state, QwenState.failed);
      expect(Qwen.instance.error, Qwen.wrongFile);
      // Thrown away whole: the next fetch starts from nothing, rather than going on from bytes that were wrong.
      expect([File(modelPath()).existsSync(), File('${modelPath()}.part').existsSync()], [false, false]);
      expect(Qwen.instance.ready, isFalse);
    });

    test('a server that fails says the model could not be downloaded, not what the server said', () async {
      hub.status = 404;
      await _here(hub, () => Qwen.instance.download());
      expect(Qwen.instance.state, QwenState.failed);
      expect(Qwen.instance.error, 'Couldn\'t download the model');
    });

    test('a fetch stopped by the person is absent again with what came kept, and the next one goes on from it', () async {
      hub.body = _bytes(256 * 1024);
      // Stopped as the first bytes are told: the bar's Stop pressed as it starts to fill.
      void heard() {
        if (Qwen.instance.state == QwenState.downloading && Qwen.instance.got > 0) Qwen.instance.stop();
      }

      Qwen.instance.addListener(heard);
      await _here(hub, () => Qwen.instance.download());
      Qwen.instance.removeListener(heard);
      expect(Qwen.instance.state, QwenState.absent);
      expect(Qwen.instance.error, isNull, reason: 'stopping is not a failure');
      final kept = File('${modelPath()}.part').lengthSync();
      expect(kept, greaterThan(0));

      // Fetched again: only what is missing is asked for (and, not being the model, then thrown away).
      await _here(hub, () => Qwen.instance.download());
      expect(hub.ranges.last, 'bytes=$kept-');
      expect(Qwen.instance.error, Qwen.wrongFile);
    });

    test('fetching while the model is here, or already being fetched, asks for nothing', () async {
      Qwen.instance.debugReset(state: QwenState.ready);
      await _here(hub, () => Qwen.instance.download());
      Qwen.instance.debugReset(state: QwenState.downloading);
      await _here(hub, () => Qwen.instance.download());
      expect(hub.asked, 0);
    });

    test('deleting takes the model and any part off the device, and it is absent again', () async {
      File(modelPath()).openSync(mode: FileMode.write)
        ..truncateSync(Qwen.bytes)
        ..closeSync();
      File('${modelPath()}.part').writeAsBytesSync([1, 2]);
      Qwen.instance.debugReset(state: QwenState.ready, got: 99);
      await Qwen.instance.delete();
      expect(Qwen.instance.state, QwenState.absent);
      expect(Qwen.instance.got, 0);
      expect([File(modelPath()).existsSync(), File('${modelPath()}.part').existsSync()], [false, false]);
    });

    test('asked before the model is here, a summary and replies are null rather than an error', () async {
      expect(await Qwen.instance.summarize('Maya: Still on for 7?'), isNull);
      expect(await Qwen.instance.replies('Maya: Still on for 7?'), isNull);
    });
  });
}

/// [n] bytes that are not the model, the same every time.
Uint8List _bytes(int n) => Uint8List.fromList(List.generate(n, (i) => (i * 31 + 7) & 0xFF));

/// Runs [body] with every [HttpClient] it makes sent to [hub] instead of where it was asked to go.
Future<T> _here<T>(_Hub hub, Future<T> Function() body) => HttpOverrides.runWithHttpOverrides(body, _ToHereOverrides(hub));

class _ToHereOverrides extends HttpOverrides {
  _ToHereOverrides(this.hub);
  final _Hub hub;

  @override
  HttpClient createHttpClient(SecurityContext? context) => _ToHere(super.createHttpClient(context), hub);
}

/// A real client whose every address is [hub]'s, the path kept: Hugging Face's address stood in for.
class _ToHere implements HttpClient {
  _ToHere(this._real, this._hub);
  final HttpClient _real;
  final _Hub _hub;

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _real.getUrl(Uri.parse(_hub.url).replace(path: url.path));

  @override
  set connectionTimeout(Duration? d) => _real.connectionTimeout = d;

  @override
  void close({bool force = false}) => _real.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('not stood in for: ${invocation.memberName}');
}

/// A server on this machine that serves [body], going on from a `Range: bytes=N-` where [honoursRange], or answers
/// [status] where it is set; it notes each request's path and range.
class _Hub {
  _Hub._(this._server);
  final HttpServer _server;
  Uint8List body = Uint8List(0);
  bool honoursRange = true;
  int? status;
  final ranges = <String?>[];
  final paths = <String>[];
  int get asked => paths.length;

  String get url => 'http://127.0.0.1:${_server.port}/model.gguf';

  static Future<_Hub> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final hub = _Hub._(server);
    server.listen(hub._serve);
    return hub;
  }

  Future<void> _serve(HttpRequest r) async {
    try {
      await _answer(r);
    } catch (_) {
      // The client stopped reading (a fetch stopped part way) and went: nothing more to send.
    }
  }

  Future<void> _answer(HttpRequest r) async {
    final range = r.headers.value(HttpHeaders.rangeHeader);
    ranges.add(range);
    paths.add(r.uri.path);
    final res = r.response;
    if (status != null) {
      res.statusCode = status!;
      await res.close();
      return;
    }
    var from = 0;
    final m = RegExp(r'^bytes=(\d+)-$').firstMatch(range ?? '');
    if (honoursRange && m != null) {
      from = int.parse(m[1]!);
      res.statusCode = HttpStatus.partialContent;
    }
    final rest = body.sublist(from);
    res.contentLength = rest.length;
    // In pieces, as a large file comes.
    for (var i = 0; i < rest.length; i += 32 * 1024) {
      res.add(rest.sublist(i, i + 32 * 1024 > rest.length ? rest.length : i + 32 * 1024));
      await res.flush();
    }
    await res.close();
  }

  Future<void> close() => _server.close(force: true);
}
