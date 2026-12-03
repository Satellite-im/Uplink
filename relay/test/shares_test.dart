import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/shares.dart';
import 'package:test/test.dart';

/// Someone with a key, talking to the files store as the app does (lib/files/files_api.dart in the app).
class Person {
  Person(int n) : scalar = List.generate(32, (i) => (n * 31 + i * 7 + 1) & 0xff) {
    key = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> key;
  int _nonce = 1;
  String get id => hexOf(sha256(key).sublist(0, 16));
  String get keyHex => hexOf(key);

  Map<String, String> signed(String method, String path, List<int> body, {int? at}) {
    final time = at ?? DateTime.now().millisecondsSinceEpoch;
    final words = Files.signedWords(method, path, time, hexOf(sha256(body)));
    final nonce = sha256([...scalar, ..._bytes(_nonce++), ...utf8.encode(words)]);
    return {'x-ghost-key': base64Encode(key), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(P256.sign(scalar, utf8.encode(words), nonce))};
  }

  static List<int> _bytes(int n) => [for (var i = 0; i < 8; i++) (n >> (8 * i)) & 0xff];
}

class Answer {
  Answer(this.status, this.bytes, this.headers);
  final int status;
  final List<int> bytes;
  final HttpHeaders headers;
  Map get json => jsonDecode(utf8.decode(bytes)) as Map;
}

const space = '0123456789abcdef0123456789abcdef';
final token = 'b' * 64;

void main() {
  late Directory dir;
  late Relay relay;
  late int port;
  late HttpClient http;
  var now = DateTime.now();

  Future<void> boot() async {
    final files = Files(dir: Directory('${dir.path}/files'), now: () => now);
    relay = Relay(files: files, shares: Shares(dir: Directory('${dir.path}/shares'), files: files, now: () => now));
    port = await relay.start(port: 0);
  }

  setUp(() async {
    now = DateTime.now();
    dir = await Directory.systemTemp.createTemp('ghost-shares-test');
    http = HttpClient();
    await boot();
  });
  tearDown(() async {
    http.close(force: true);
    await relay.stop();
    await dir.delete(recursive: true);
  });

  Future<Answer> call(String method, String path, {Person? as, List<int> body = const [], String? tok, Map<String, String> headers = const {}}) async {
    final req = await http.openUrl(method, Uri.parse('http://127.0.0.1:$port$path'));
    if (tok != null) req.headers.set('authorization', 'Ghost $tok');
    if (as != null) as.signed(method, path, body).forEach(req.headers.set);
    headers.forEach(req.headers.set);
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close();
    final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    return Answer(res.statusCode, bytes, res.headers);
  }

  List<int> json(Object o) => utf8.encode(jsonEncode(o));
  final maya = Person(1), sam = Person(2);

  Future<String> blob(List<int> data) async {
    await call('PUT', '/files/$space', as: maya, tok: token, body: json({}));
    final id = (await call('POST', '/files/$space/blobs', as: maya, tok: token, body: json({'size': data.length}))).json['id'] as String;
    await call('PUT', '/files/$space/blobs/$id?offset=0', as: maya, tok: token, body: data);
    await call('POST', '/files/$space/blobs/$id/done', as: maya, tok: token);
    return id;
  }

  test('a link opens its files for anyone, records views, and closes when taken back or run out', () async {
    final data = List.generate(5000, (i) => i & 0xff);
    final b = await blob(data);
    final unfinished = (await call('POST', '/files/$space/blobs', as: maya, tok: token, body: json({'size': 10}))).json['id'];

    // Made only with the space's token and a signature, naming finished blobs of it.
    final ask = {'space': space, 'blobs': [b], 'manifest': base64Encode([1, 2, 3]), 'expires': 0};
    expect((await call('POST', '/share', as: maya, tok: 'c' * 64, body: json(ask))).status, HttpStatus.forbidden);
    expect((await call('POST', '/share', tok: token, body: json(ask))).status, HttpStatus.unauthorized);
    expect((await call('POST', '/share', as: maya, tok: token, body: json({...ask, 'blobs': [unfinished]}))).status, HttpStatus.badRequest);
    final made = await call('POST', '/share', as: maya, tok: token, body: json(ask));
    expect(made.status, HttpStatus.created);
    final id = made.json['id'] as String;

    // Anyone, from any page: the manifest and the blob, with Range.
    final open = await call('GET', '/share/$id', headers: {'origin': 'https://gogho.st'});
    expect(open.json['manifest'], ask['manifest']);
    expect(open.headers.value('access-control-allow-origin'), '*');
    expect((await call('GET', '/share/$id/blob/$b')).bytes, data);
    final part = await call('GET', '/share/$id/blob/$b', headers: {'range': 'bytes=10-19'});
    expect(part.status, HttpStatus.partialContent);
    expect(part.bytes, data.sublist(10, 20));
    expect((await call('GET', '/share/$id/blob/$unfinished')).status, HttpStatus.notFound, reason: 'only the blobs it names');
    expect((await call('OPTIONS', '/share/$id')).status, HttpStatus.noContent);

    // Views: written by anyone, read by its maker only.
    expect((await call('POST', '/share/$id/view', body: json({'v': base64Encode([9, 9])}))).json['ok'], true);
    expect((await call('GET', '/share/$id/views', as: sam)).status, HttpStatus.forbidden);
    final views = (await call('GET', '/share/$id/views', as: maya)).json['views'] as List;
    expect(views.single['v'], base64Encode([9, 9]));
    final mine = (await call('GET', '/share', as: maya)).json['shares'] as List;
    expect(mine.single, containsPair('views', 1));
    expect(((await call('GET', '/share', as: sam)).json['shares'] as List), isEmpty);

    // Taken back: 410 for the manifest, the blob and a view; and opened again.
    expect((await call('PATCH', '/share/$id', as: sam, body: json({'revoked': true}))).status, HttpStatus.forbidden);
    expect((await call('PATCH', '/share/$id', as: maya, body: json({'revoked': true}))).json['gone'], 'revoked');
    final gone = await call('GET', '/share/$id');
    expect(gone.status, HttpStatus.gone);
    expect(gone.json['gone'], 'revoked');
    expect((await call('GET', '/share/$id/blob/$b')).status, HttpStatus.gone);
    expect((await call('POST', '/share/$id/view', body: json({'v': 'AA=='}))).status, HttpStatus.gone);
    await call('PATCH', '/share/$id', as: maya, body: json({'revoked': false}));
    expect((await call('GET', '/share/$id')).status, HttpStatus.ok);

    // Run out.
    await call('PATCH', '/share/$id', as: maya, body: json({'expires': now.millisecondsSinceEpoch + 60000}));
    expect((await call('GET', '/share/$id')).status, HttpStatus.ok);
    now = now.add(const Duration(minutes: 2));
    expect((await call('GET', '/share/$id')).json['gone'], 'expired');

    // Kept across a restart; and removed.
    await relay.stop();
    await boot();
    expect((await call('GET', '/share/$id')).json['gone'], 'expired');
    expect((await call('DELETE', '/share/$id', as: maya)).json['ok'], true);
    expect((await call('GET', '/share/$id')).status, HttpStatus.notFound);
  });
}
