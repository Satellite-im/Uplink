import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/rewards.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

/// A keeper, signing as the app does.
class Keeper {
  Keeper(int n) : scalar = List.generate(32, (i) => (n * 29 + i * 5 + 3) & 0xff) {
    key = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> key;
  int _n = 1;
  String get id => hexOf(sha256(key).sublist(0, 16));
  Map<String, String> signed(String method, String path, List<int> body, int time) {
    final words = Files.signedWords(method, path, time, hexOf(sha256(body)));
    final nonce = sha256([...scalar, _n++, ...utf8.encode(words)]);
    return {'x-ghost-key': base64Encode(key), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(P256.sign(scalar, utf8.encode(words), nonce))};
  }
}

void main() {
  late Directory dir;
  late Relay relay;
  late int port;
  late Rewards rewards;
  final http = HttpClient();
  var now = DateTime.utc(2026, 12, 3, 10);
  final given = <(String, int, String)>[];
  // What each relay's /reward says, by host; null: it doesn't answer.
  final cards = <String, Map<String, dynamic>?>{};

  setUp(() async {
    now = DateTime.utc(2026, 12, 3, 10);
    given.clear();
    cards.clear();
    dir = await Directory.systemTemp.createTemp('ghost-rewards-test');
    rewards = Rewards(dataDir: dir, give: (to, n, why) {
      given.add((to, n, why));
      return n;
    }, here: (r) => r == 'relayA', fetch: (url) async => cards[url.host], now: () => now);
    relay = Relay(rewards: rewards);
    port = await relay.start(port: 0);
  });
  tearDown(() async {
    await relay.stop();
    await dir.delete(recursive: true);
  });

  Future<(int, Map)> claim(Keeper k, String hub) async {
    now = now.add(const Duration(seconds: 1));
    final body = utf8.encode(jsonEncode({'hub': hub}));
    final req = await http.postUrl(Uri.parse('http://127.0.0.1:$port/rewards/claim'));
    k.signed('POST', '/rewards/claim', body, now.millisecondsSinceEpoch).forEach(req.headers.set);
    req.add(body);
    final res = await req.close();
    return (res.statusCode, jsonDecode(await res.transform(utf8.decoder).join()) as Map);
  }

  test('a relay is claimed only by the keeper it names', () async {
    final maya = Keeper(1), sam = Keeper(2);
    expect((await claim(maya, 'wss://relay.example.org/hub')).$1, HttpStatus.badRequest, reason: 'it says nothing');
    cards['relay.example.org'] = {'relay': 'relayA', 'to': maya.id};
    expect((await claim(sam, 'wss://relay.example.org/hub')).$1, HttpStatus.forbidden);
    final ok = await claim(maya, 'wss://relay.example.org/hub');
    expect(ok.$1, HttpStatus.created);
    expect(ok.$2['relay'], 'relayA');
    expect((await claim(maya, 'not a relay')).$1, HttpStatus.badRequest);
    final list = rewards.list();
    expect((list['relays'] as List).single, containsPair('host', 'relay.example.org'));
    expect((list['relays'] as List).single.containsKey('to'), isFalse, reason: 'keepers are never listed');
  });

  test('a day up and carrying is paid the next day; a day mostly down is not', () async {
    final maya = Keeper(1);
    cards['relay.example.org'] = {'relay': 'relayA', 'to': maya.id};
    await claim(maya, 'wss://relay.example.org/hub');
    for (var i = 0; i < 10; i++) {
      await rewards.tick();
    }
    // For three people on its side: 53 MB, and 1 each.
    rewards.carried('relayA', 53 << 20, 'p1');
    rewards.carried('relayA', 1 << 20, 'p2');
    rewards.carried('relayA', 1 << 20, 'p3');
    rewards.carried('nobody', 1 << 30, 'p4');
    expect(given, isEmpty);
    now = now.add(const Duration(days: 1));
    await rewards.tick();
    expect(given.single.$1, maya.id);
    expect(given.single.$2, Rewards.daily + 5, reason: '20 for the day, 1 for each 10 MB of 55');
    expect(given.single.$3, contains('relay.example.org'));
    // Down for most of the next day: nothing.
    cards['relay.example.org'] = null;
    for (var i = 0; i < 9; i++) {
      await rewards.tick();
    }
    now = now.add(const Duration(days: 1));
    await rewards.tick();
    expect(given, hasLength(1));
    expect(Rewards.due(probes: 10, up: 10, bytes: 100 << 30, people: 3), Rewards.mostADay);
    expect(Rewards.due(probes: 10, up: 10, bytes: 100 << 30, people: 2), 0, reason: 'fewer than three people: nothing');
  });

  test('bytes count only for people, each up to 100 MB, and a day for two people pays nothing', () async {
    final maya = Keeper(1);
    cards['relay.example.org'] = {'relay': 'relayA', 'to': maya.id};
    await claim(maya, 'wss://relay.example.org/hub');
    for (var i = 0; i < 10; i++) {
      await rewards.tick();
    }
    rewards.carried('relayA', 1 << 30, 'p1');
    rewards.carried('relayA', 1 << 30, 'p2');
    rewards.carried('relayA', 5 << 30);
    now = now.add(const Duration(days: 1));
    await rewards.tick();
    expect(given, isEmpty, reason: 'two people, and bytes for nobody');
    for (var i = 0; i < 10; i++) {
      await rewards.tick();
    }
    for (final p in ['p1', 'p2', 'p3']) {
      rewards.carried('relayA', 1 << 30, p);
    }
    now = now.add(const Duration(days: 1));
    await rewards.tick();
    expect(given.single.$2, Rewards.daily + 30, reason: '100 MB of each of three');
  });
}
