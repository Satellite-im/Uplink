import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/bounty.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

/// What the audit of 2026-12-11 fixed, each held here.
void main() {
  group('M7: the address a request is counted by', () {
    late HttpServer server;
    late List<String> counted;
    setUp(() async {
      counted = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        counted.add(Files.addressOf(r));
        r.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    Future<void> ask(List<String> forwarded) async {
      final c = HttpClient();
      final q = await c.get('127.0.0.1', server.port, '/');
      for (final f in forwarded) {
        q.headers.add('x-forwarded-for', f);
      }
      await (await q.close()).drain<void>();
      c.close(force: true);
    }

    test('is the one the proxy saw (the last), not what the asker wrote before it', () async {
      await ask(['6.6.6.6, 203.0.113.9']);
      await ask(['7.7.7.7, 203.0.113.9']);
      await ask(['8.8.8.8', '203.0.113.9']);
      expect(counted, ['203.0.113.9', '203.0.113.9', '203.0.113.9']);
    });

    test('is the connection\'s own where the proxy said none, or said nothing that is an address', () async {
      await ask([]);
      await ask(['not an address']);
      expect(counted, ['127.0.0.1', '127.0.0.1']);
    });

    test('counts an IPv6 address by its first 48 bits', () async {
      await ask(['2001:db8:1:2:3:4:5:6']);
      await ask(['2001:db8:1:ffff::1']);
      expect(counted, ['2001:db8:1::/48', '2001:db8:1::/48']);
    });
  });

  test('L16: a bounty heard once is not paid again with the signature\'s twin (r, n - s)', () async {
    BigInt big(List<int> b) => b.fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x & 0xff));
    List<int> b32(BigInt v) => [for (var i = 31; i >= 0; i--) ((v >> (8 * i)) & BigInt.from(0xff)).toInt()];
    final key = List.generate(32, (i) => (29 + i * 3 + 1) & 0xff), public = P256.publicOf(key);
    final souls = <String, int>{};
    final relay = Relay(bounty: Bounty(key: hexOf(public), give: (to, n, why) => souls[to] = (souls[to] ?? 0) + n));
    final port = await relay.start(host: '127.0.0.1', port: 0);
    addTearDown(relay.stop);
    const to = 'c6e90640d7b13c1f9b3eba7399c924f8';
    final body = utf8.encode(jsonEncode({'to': to, 'souls': 500, 'why': 'GMFB-1'}));
    final time = DateTime.now().millisecondsSinceEpoch;
    final sig = P256.sign(key, utf8.encode(Bounty.signedWords(time, hexOf(sha256(body)))), sha256([...key, 1]));
    final twin = [...sig.sublist(0, 32), ...b32(P256.n - big(sig.sublist(32)))];
    expect(P256.verify(public, utf8.encode(Bounty.signedWords(time, hexOf(sha256(body)))), twin), isTrue, reason: 'the twin is a good signature');

    Future<int> post(List<int> s) async {
      final c = HttpClient();
      try {
        final req = await c.postUrl(Uri.parse('http://127.0.0.1:$port/bounty'));
        req.headers
          ..set('x-ghost-key', base64Encode(public))
          ..set('x-ghost-time', '$time')
          ..set('x-ghost-sig', base64Encode(s));
        req.add(body);
        final res = await req.close();
        await res.drain<void>();
        return res.statusCode;
      } finally {
        c.close(force: true);
      }
    }

    expect(await post(sig), 200);
    expect(await post(sig), 401);
    expect(await post(twin), 401, reason: 'what was signed was taken once already');
    expect(souls[to], 500);
  });
}
