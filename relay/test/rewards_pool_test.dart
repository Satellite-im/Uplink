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

/// A relay somewhere: its federation key, the name made from it, its keeper, and the network it is on.
class Far {
  Far(int n, this.keeper, this.net) : scalar = List.generate(32, (i) => (n * 53 + i * 3 + 1) & 0xff) {
    key = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> key;
  final Keeper keeper;
  final String net;
  int _n = 1;
  String get name => hexOf(sha256(key).sublist(0, 16));

  /// What its `/reward?c=` says: signed, or (a file) not.
  Map<String, dynamic> card(String? c, {bool signs = true}) {
    if (!signs || c == null) return {'relay': name, 'to': keeper.id};
    final sig = P256.sign(scalar, utf8.encode(RewardCard.words(c, name, keeper.id)), sha256([...scalar, _n++]));
    return {'relay': name, 'to': keeper.id, 'c': c, 'key': base64Encode(key), 'sig': base64Encode(sig)};
  }
}

void main() {
  late Directory dir;
  late DateTime now;
  final http = HttpClient();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ghost-rewards-pool-test');
    now = DateTime.utc(2026, 12, 8, 1);
  });
  tearDown(() => dir.delete(recursive: true));

  test('a relay\'s card is signed over the asker\'s number by the key its name is made from', () async {
    final scalar = List.generate(32, (i) => i + 9);
    final key = P256.publicOf(scalar);
    final name = hexOf(sha256(key).sublist(0, 16));
    final to = 'ab' * 16;
    final card = RewardCard(relayOf: () => name, to: to, key: () => key, sign: (c, to) => P256.sign(scalar, utf8.encode(RewardCard.words(c, name, to)), sha256([...scalar, ...utf8.encode(c)])));
    final relay = Relay(rewardCard: card);
    final port = await relay.start(port: 0);
    try {
      Future<Map<String, dynamic>> ask(String q) async {
        final res = await (await http.getUrl(Uri.parse('http://127.0.0.1:$port/reward$q'))).close();
        return (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, dynamic>();
      }

      final c = 'cd' * 16;
      final signed = await ask('?c=$c');
      expect(RewardCard.check(signed, c), isTrue);
      expect(RewardCard.check(signed, 'ef' * 16), isFalse, reason: 'another asker\'s number');
      expect(RewardCard.check({...signed, 'to': 'ff' * 16}, c), isFalse, reason: 'another keeper');
      final plain = await ask('');
      expect(plain, {'relay': name, 'to': to});
      expect(RewardCard.check(plain, c), isFalse);
      // Signed by some other key than the one its name is made from.
      final other = P256.publicOf(List.generate(32, (i) => i + 77));
      expect(RewardCard.check({...signed, 'key': base64Encode(other)}, c), isFalse);
    } finally {
      await relay.stop();
    }
  });

  group('the pool', () {
    final maya = Keeper(1), sam = Keeper(2), kim = Keeper(3), ours = Keeper(4);
    late List<Far> fars;
    late Map<String, Far> byHost;
    final given = <(String, int, String, String)>[];
    final files = <String>{};

    Future<(Rewards, Relay, int)> open({
      int? pool,
      bool signedOnly = false,
      Set<String> unpaid = const {},
      String? Function(String id)? personOf,
      bool nets = true,
    }) async {
      final rewards = Rewards(
        dataDir: dir,
        give: (to, n, why) => throw StateError('earn is set'),
        earn: (to, n, why, ref) {
          given.add((to, n, why, ref));
          return n;
        },
        here: (_) => true,
        pool: pool,
        signedOnly: signedOnly,
        unpaid: unpaid,
        personOf: personOf,
        fetch: (url) async {
          final f = byHost[url.host];
          return f?.card(url.queryParameters['c'], signs: !files.contains(url.host));
        },
        netOf: (host) async => nets ? byHost[host.split(':').first]?.net : null,
        now: () => now,
      );
      final relay = Relay(rewards: rewards);
      final port = await relay.start(port: 0);
      return (rewards, relay, port);
    }

    Future<int> claim(int port, Keeper k, String host) async {
      now = now.add(const Duration(seconds: 1));
      final body = utf8.encode(jsonEncode({'hub': 'wss://$host/hub'}));
      final req = await http.postUrl(Uri.parse('http://127.0.0.1:$port/rewards/claim'));
      k.signed('POST', '/rewards/claim', body, now.millisecondsSinceEpoch).forEach(req.headers.set);
      req.add(body);
      return (await req.close()).statusCode;
    }

    setUp(() {
      given.clear();
      files.clear();
      fars = [
        Far(1, maya, '4:0a0001'),
        Far(2, sam, '4:0a0002'),
        Far(3, sam, '4:0a0003'),
        Far(4, sam, '4:0a0004'),
        Far(5, kim, '4:0a0005'),
        Far(6, kim, '4:0a0005'),
        Far(7, ours, '4:0a0007'),
      ];
      byHost = {for (var i = 0; i < fars.length; i++) 'r$i.example.org': fars[i]};
    });

    /// Every claimed relay looked at all day, carrying [mb] MB each for ten people of its own, and the day closed.
    Future<void> day(Rewards rewards, {int mb = 0}) async {
      for (var i = 0; i < 6; i++) {
        await rewards.tick();
      }
      for (final f in fars) {
        for (var p = 0; p < 10; p++) {
          rewards.carried(f.name, (mb << 20) ~/ 10, '${f.name}-$p');
        }
      }
      now = DateTime.utc(now.year, now.month, now.day + 1, 1);
      await rewards.tick();
    }

    test('one network counts once, a keeper\'s relays by halves, ours never; held under the relay\'s name', () async {
      final (rewards, relay, port) = await open(pool: 1000000, unpaid: {fars[6].name});
      try {
        for (final e in byHost.entries) {
          expect(await claim(port, e.value.keeper, e.key), HttpStatus.created);
        }
        await day(rewards, mb: 1000);
        // Each relay's day is worth 20 + 100 = 120 in full.
        final paid = {for (final g in given) g.$4.split(':')[1]: g.$2};
        expect(paid[fars[0].name], 120);
        expect([paid[fars[1].name], paid[fars[2].name], paid[fars[3].name]]..sort(), [30, 60, 120]);
        expect([paid[fars[4].name], paid[fars[5].name]].whereType<int>().toList(), [120], reason: 'two on one /24: the best one');
        expect(paid.containsKey(fars[6].name), isFalse);
        expect(given.first.$4, startsWith('relay:'));
        expect(given.first.$4, endsWith(':2026-12-08'));
      } finally {
        await relay.stop();
      }
    });

    test('more relays than the pool pays share it, none paid more than its own weight', () async {
      final (rewards, relay, port) = await open(pool: 300);
      try {
        for (final e in byHost.entries) {
          await claim(port, e.value.keeper, e.key);
        }
        await day(rewards, mb: 1000);
        final total = given.fold<int>(0, (a, g) => a + g.$2);
        // Weights: 120 (maya) + 210 (sam's three) + 120 (kim's best) + 120 (ours, not excluded here) = 570.
        expect(total, lessThanOrEqualTo(300));
        expect(total, greaterThan(290));
        expect(given.every((g) => g.$2 <= 120), isTrue);
      } finally {
        await relay.stop();
      }
    });

    test('with signed answers only, a relay answered by a file is not up, and earns nothing', () async {
      final (rewards, relay, port) = await open(pool: 1000000, signedOnly: true);
      try {
        await claim(port, maya, 'r0.example.org');
        await claim(port, sam, 'r1.example.org');
        files.add('r1.example.org');
        await day(rewards);
        expect(given.map((g) => g.$1), [maya.id]);
      } finally {
        await relay.stop();
      }
    });

    test('relays whose network can\'t be found count as one network', () async {
      final (rewards, relay, port) = await open(pool: 1000000, nets: false);
      try {
        await claim(port, maya, 'r0.example.org');
        await claim(port, kim, 'r4.example.org');
        await day(rewards, mb: 1000);
        expect(given, hasLength(1));
      } finally {
        await relay.stop();
      }
    });

    test('a keeper is a person: one who isn\'t can\'t claim, and one person\'s keys share the halves', () async {
      // sam and kim are one person; maya is not established. Those carried for ('<relay>-<n>') are each a person.
      final people = {sam.id: 'phone|s', kim.id: 'phone|s', ours.id: 'phone|o'};
      final (rewards, relay, port) = await open(pool: 1000000, personOf: (id) => people[id] ?? (id.contains('-') ? id : null));
      try {
        expect(await claim(port, maya, 'r0.example.org'), HttpStatus.forbidden);
        for (final h in ['r1.example.org', 'r2.example.org', 'r3.example.org', 'r4.example.org']) {
          expect(await claim(port, byHost[h]!.keeper, h), HttpStatus.created);
        }
        expect(await claim(port, kim, 'r5.example.org'), HttpStatus.created);
        expect(await claim(port, ours, 'r6.example.org'), HttpStatus.created);
        // Sam's and kim's five relays are one person's: the most a person claims.
        people[fars[0].keeper.id] = 'phone|s';
        expect(await claim(port, maya, 'r0.example.org'), HttpStatus.tooManyRequests);
        await day(rewards, mb: 1000);
        final paid = [
          for (final g in given)
            if (g.$1 != ours.id) g.$2,
        ]..sort();
        // Four networks among sam's and kim's (r4 and r5 share one): 120, 60, 30, 15.
        expect(paid, [15, 30, 60, 120]);
      } finally {
        await relay.stop();
      }
    });

    test('a person carried for counts for one relay a day', () async {
      final (rewards, relay, port) = await open(pool: 1000000);
      try {
        await claim(port, maya, 'r0.example.org');
        await claim(port, sam, 'r1.example.org');
        for (var i = 0; i < 6; i++) {
          await rewards.tick();
        }
        for (final p in ['a', 'b', 'c']) {
          rewards.carried(fars[0].name, 1 << 20, p);
          rewards.carried(fars[1].name, 1 << 20, p);
        }
        now = DateTime.utc(now.year, now.month, now.day + 1, 1);
        await rewards.tick();
        expect(given.map((g) => g.$1), [maya.id]);
      } finally {
        await relay.stop();
      }
    });

    test('without a pool, each relay is paid in full as before', () async {
      final (rewards, relay, port) = await open();
      try {
        await claim(port, sam, 'r1.example.org');
        await claim(port, sam, 'r2.example.org');
        await day(rewards, mb: 1000);
        expect(given.map((g) => g.$2), [120, 120]);
      } finally {
        await relay.stop();
      }
    });
  });
}
