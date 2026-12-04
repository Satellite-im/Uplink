import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/peek.dart';
import 'package:ghost_relay/relay.dart';
import 'package:test/test.dart';

/// Link previews fetched by the relay (lib/peek.dart): a page and a picture as the site gives them, redirects followed,
/// and nothing fetched from an address that isn't on the public internet.
void main() {
  late HttpServer site;
  late Relay relay;
  late int port;
  late Uri base;

  setUp(() async {
    site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    site.listen((r) async {
      switch (r.uri.path) {
        case '/page':
          r.response.headers.contentType = ContentType.html;
          r.response.write('<html><head><meta property="og:title" content="Hello"></head></html>');
        case '/moved':
          r.response.statusCode = 302;
          r.response.headers.set('location', '/page');
        case '/loop':
          r.response.statusCode = 302;
          r.response.headers.set('location', '/loop');
        case '/picture.png':
          r.response.headers.contentType = ContentType('image', 'png');
          r.response.add(List.filled(100, 7));
        case '/svg':
          r.response.headers.contentType = ContentType('image', 'svg+xml');
          r.response.write('<svg/>');
        case '/big':
          r.response.headers.contentType = ContentType.html;
          r.response.add(List.filled(Peek.pageMost + 5000, 65));
      }
      await r.response.close();
    });
    base = Uri.parse('http://127.0.0.1:${site.port}');
    relay = Relay(peek: Peek(allowPrivate: true, lookup: (h) async => [InternetAddress.loopbackIPv4]), appOrigin: 'https://app.example');
    port = await relay.start(port: 0);
  });

  tearDown(() async {
    await relay.stop();
    await site.close(force: true);
  });

  Future<({int status, String type, List<int> body, String? cors})> get(String path, String target, {String? origin}) async {
    final c = HttpClient();
    try {
      final req = await c.getUrl(Uri.parse('http://127.0.0.1:$port$path').replace(queryParameters: {'u': target}));
      if (origin != null) req.headers.set('origin', origin);
      final res = await req.close();
      final body = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      return (status: res.statusCode, type: res.headers.contentType?.mimeType ?? '', body: body, cors: res.headers.value('access-control-allow-origin'));
    } finally {
      c.close(force: true);
    }
  }

  test('the route refuses what isn\'t an address on the web, and an address inside', () async {
    expect((await get('/peek', 'ftp://example.com/x')).status, 400);
    expect((await get('/peek', 'https://user:pw@example.com/')).status, 400);
    expect((await get('/peek', 'https://example.com:8080/')).status, 400);
    expect((await get('/peek/other', 'https://example.com/')).status, 404);
    final strict = Relay(peek: Peek(lookup: (h) async => [InternetAddress('10.0.0.5')]));
    final p = await strict.start(port: 0);
    try {
      final c = HttpClient();
      final res = await (await c.getUrl(Uri.parse('http://127.0.0.1:$p/peek?u=${Uri.encodeQueryComponent('https://intranet.example/')}'))).close();
      expect(res.statusCode, 502, reason: 'a name that points inside is never fetched');
      c.close(force: true);
    } finally {
      await strict.stop();
    }
  });

  test('the app\'s page may read the answer', () async {
    final r = await get('/peek', 'https://example.com:8080/', origin: 'https://app.example');
    expect(r.cors, 'https://app.example');
  });

  test('public and private addresses', () {
    for (final a in ['8.8.8.8', '1.1.1.1', '2606:4700:4700::1111', '93.184.216.34']) {
      expect(Peek.isPublic(InternetAddress(a)), isTrue, reason: a);
    }
    for (final a in ['127.0.0.1', '10.1.2.3', '172.16.0.1', '172.31.255.255', '192.168.1.1', '169.254.169.254', '100.64.0.1', '0.0.0.0', '224.0.0.1', '255.255.255.255', '192.0.2.1', '198.18.0.1', '::1', '::', 'fc00::1', 'fd12::1', 'fe80::1', 'ff02::1', '::ffff:127.0.0.1', '::ffff:10.0.0.1', '64:ff9b::a00:1', '2001:db8::1', '2002:a00:1::1']) {
      expect(Peek.isPublic(InternetAddress(a)), isFalse, reason: a);
    }
    expect(Peek.isPublic(InternetAddress('::ffff:8.8.8.8')), isTrue);
  });

  test('each place may ask so many times a minute', () async {
    final strict = Relay(peek: Peek(lookup: (h) async => [InternetAddress('10.0.0.5')]));
    final p = await strict.start(port: 0);
    final c = HttpClient();
    Future<int> ask() async => (await (await c.getUrl(Uri.parse('http://127.0.0.1:$p/peek?u=${Uri.encodeQueryComponent('https://a.example/')}'))).close()).statusCode;
    try {
      for (var i = 0; i < Peek.mostAMinute; i++) {
        expect(await ask(), 502);
      }
      expect(await ask(), 429);
    } finally {
      c.close(force: true);
      await strict.stop();
    }
  });

  test('pages, pictures and redirects through a site on the ports a preview may use', () async {
    final peek = _Through(base);
    final page = await peek.fetch(Uri.parse('http://site.example/page'), picture: false);
    expect(page!.status, 200);
    expect(utf8.decode(page.body), contains('og:title'));
    final moved = await peek.fetch(Uri.parse('http://site.example/moved'), picture: false);
    expect(utf8.decode(moved!.body), contains('Hello'));
    expect(await peek.fetch(Uri.parse('http://site.example/loop'), picture: false), isNull);
    final pic = await peek.fetch(Uri.parse('http://site.example/picture.png'), picture: true);
    expect(pic!.type, 'image/png');
    expect(pic.body.length, 100);
    expect(await peek.fetch(Uri.parse('http://site.example/svg'), picture: true), isNull, reason: 'no SVG');
    expect(await peek.fetch(Uri.parse('http://site.example/page'), picture: true), isNull, reason: 'a page is no picture');
    final big = await peek.fetch(Uri.parse('http://site.example/big'), picture: false);
    expect(big!.body.length, Peek.pageMost);
  });
}

/// A Peek whose every connection goes to [site], whatever port the address names: the fetch as the relay makes it,
/// against a server a test can run.
class _Through extends Peek {
  _Through(this.site) : super(allowPrivate: true, lookup: (h) async => [InternetAddress.loopbackIPv4]);
  final Uri site;
  @override
  int portFor(Uri u) => site.port;
}
