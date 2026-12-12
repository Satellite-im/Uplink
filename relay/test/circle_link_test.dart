import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/circle_link.dart';
import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/manage_link.dart';
import 'package:ghost_relay/p256.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// A circle relay's link to the official relays (lib/circle_link.dart, lib/federation.dart; docs/CIRCLE_RELAYS.md in
/// the app, section 3): a relay with no address shows its circles' grants as it dials, and an official relay with
/// circles on keeps it linked while one is good, drops it when the last runs out or is withdrawn, and links so many
/// for one circle and in all.
///
/// Grants here are checked for their shape, relay and time alone ([shapeOnlyGrants]); their signatures are stage 2's
/// verifier's, tested with it.
void main() {
  late FakeNet net;
  late Directory dir;

  setUp(() {
    net = FakeNet()..anyOwner = 'a' * 32;
    dir = Directory.systemTemp.createTempSync('circle_link_test');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// A room's hash, from one letter.
  String room(String c) => c * 64;

  /// A grant for [relay] in [roomHash], good for [days] from the test's clock.
  Map<String, Object?> grant(String relay, String roomHash, {num days = 90}) => {
        't': 'relay-grant',
        'v': 1,
        'relay': relay,
        'room': roomHash,
        'owner': 'a' * 32,
        'disk': 1 << 30,
        'up': 0,
        'down': 0,
        'until': net.clock.add(Duration(minutes: (days * 24 * 60).round())).millisecondsSinceEpoch,
        'by': 'a' * 32,
        'key': '02${'b' * 64}',
        'roster': '',
        'addr': 'ghost-relay://$relay?via=${Uri.encodeQueryComponent('wss://o.test/hub')}',
        'sig': 'c2ln',
      };

  /// A circle relay with no address, linked through [official] and keeping [keep], with its grants file at [name]
  /// (written once its name is known, by [write]).
  TestRelay circleRelay(String host, TestRelay official, {int seed = 7, List<String> keep = const []}) =>
      TestRelay(net, host, seed: seed, public: false, via: official.url, keep: keep, grantsFile: '${dir.path}/$host.json');
  void write(TestRelay c, List<Map<String, Object?>> grants) => File('${dir.path}/${c.host}.json').writeAsStringSync(jsonEncode({'grants': grants}));

  /// The official relay's answer to [c]'s hello, as [c] heard it.
  Map answerTo(TestRelay c, TestRelay official) => net.made[official.url]!.last.heard.whereType<Map>().firstWhere((m) => m.containsKey('ok'));
  Map helloOf(TestRelay c, TestRelay official) => net.made[official.url]!.last.other.heard.whereType<Map>().firstWhere((m) => m['fed'] == 1);

  TestRelay official(String host, {int seed = 1, CircleLimits limits = const CircleLimits(), GrantCheck? check = shapeOnlyGrants}) =>
      TestRelay(net, host, seed: seed, circles: true, circleLimits: limits, grantCheck: check, withdrawCheck: shapeOnlyWithdraws);

  /// Makes [c]'s grants file hold [grants] (it reads it at start), then starts it dialling.
  Future<void> start(TestRelay c, List<Map<String, Object?>> grants) async {
    write(c, grants);
    // The file is read as the relay is made; a relay made before its name was known reads it again on its next look.
    await net.pass(const Duration(seconds: 11));
    await net.settle();
  }

  group('the link', () {
    test('a circle relay\'s hello shows its grants, and the official relay keeps it as a circle relay', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      // Its first link was made before the file held anything: it dials again, now as a circle relay.
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      final hello = helloOf(c, o);
      expect(hello['stay'], true);
      expect((hello['grants'] as List).single, containsPair('room', room('1')));
      expect(answerTo(c, o), allOf(containsPair('stay', true), containsPair('standing', 'circle')));
      expect([o.fed.linkedWith(c.id), c.fed.linkedWith(o.id)], [true, true]);
      // Kept, though nothing crosses it.
      await net.pass(const Duration(hours: 3));
      expect(o.fed.linkedWith(c.id), isTrue);
    });

    test('with circles off, a circle relay\'s grants change nothing: it is linked as any relay with no address is', () async {
      final o = TestRelay(net, 'o.test', seed: 1);
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      final answer = answerTo(c, o);
      expect([answer['ok'], answer.containsKey('stay'), answer.containsKey('standing')], [true, false, false]);
    });

    test('until the real verifier is wired in, circles on links no circle relay at all', () async {
      final o = official('o.test', check: null);
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      expect(answerTo(c, o).containsKey('standing'), isFalse);
    });

    test('a grant for another relay, or one run out, is no grant', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant('f' * 32, room('1')), grant(c.id, room('2'), days: -1)]);
      await net.pass(const Duration(seconds: 10));
      expect(answerTo(c, o).containsKey('standing'), isFalse);
    });

    test('dropped when its last grant runs out, and not kept as a circle relay again', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'), days: 1)]);
      await net.pass(const Duration(seconds: 10));
      expect(answerTo(c, o)['standing'], 'circle');
      final first = net.made[o.url]!.last;
      await net.pass(const Duration(days: 1));
      expect(first.isOpen, isFalse);
      expect(first.other.code, 4403, reason: 'the official relay closed it: no grant');
      await net.pass(const Duration(minutes: 1));
      expect(answerTo(c, o).containsKey('standing'), isFalse);
    });

    test('a grant withdrawn by an app drops the link where it was the last, and the circle relay stops showing it', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1')), grant(c.id, room('2'))]);
      await net.pass(const Duration(seconds: 10));
      final link = net.made[o.url]!.last;
      final ana = Install();
      await ana.signIn(o);
      ana.say({'dir': 'relay-withdraw', 'w': {'t': 'relay-withdraw', 'v': 1, 'relay': c.id, 'room': room('1'), 'by': 'a' * 32, 'key': '02${'b' * 64}', 'at': 1, 'sig': 'c2ln'}});
      await net.settle();
      expect(ana.said.last, {'dir': 'relay-withdraw', 'ok': true});
      expect(link.heard.whereType<Map>().where((m) => m['t'] == 'withdrawn').single['room'], room('1'));
      expect(link.isOpen, isTrue, reason: 'it still has the other circle\'s');
      // The circle relay shows the rest everywhere it stays.
      final shown = link.other.heard.whereType<Map>().where((m) => m['t'] == 'grants').last['grants'] as List;
      expect(shown.map((g) => (g as Map)['room']), [room('2')]);
      ana.say({'dir': 'relay-withdraw', 'w': {'t': 'relay-withdraw', 'v': 1, 'relay': c.id, 'room': room('2'), 'by': 'a' * 32, 'key': '02${'b' * 64}', 'at': 1, 'sig': 'c2ln'}});
      await net.settle();
      expect(link.isOpen, isFalse);
    });

    test('a withdraw on a relay with circles off is not taken', () async {
      final o = TestRelay(net, 'o.test', seed: 1);
      final ana = Install();
      await ana.signIn(o);
      ana.say({'dir': 'relay-withdraw', 'w': {'t': 'relay-withdraw', 'v': 1, 'relay': 'c' * 32, 'room': room('1'), 'by': 'a' * 32, 'key': '02${'b' * 64}', 'at': 1, 'sig': 'c2ln'}});
      await net.settle();
      expect(ana.said.where((m) => m['dir'] == 'relay-withdraw'), isEmpty);
    });

    test('grants written later are shown over the link, and taking them all away drops it', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      final link = net.made[o.url]!.last;
      write(c, [grant(c.id, room('1')), grant(c.id, room('3'))]);
      // A file's time is kept to the second on some disks: written a second apart.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      write(c, [grant(c.id, room('1')), grant(c.id, room('3'))]);
      await net.pass(const Duration(seconds: 11));
      expect((link.other.heard.whereType<Map>().where((m) => m['t'] == 'grants').last['grants'] as List).length, 2);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      write(c, []);
      await net.pass(const Duration(seconds: 11));
      expect(link.isOpen, isFalse);
    });

    test('a circle relay stays with every relay it keeps, each told its grants', () async {
      final o = official('o.test');
      final p = official('p.test', seed: 2);
      final c = circleRelay('c.test', o, keep: [p.url]);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      expect([o.fed.linkedWith(c.id), p.fed.linkedWith(c.id)], [true, true]);
      expect(answerTo(c, p)['standing'], 'circle');
    });
  });

  group('behind CGNAT', () {
    test('nothing reaches in: the circle relay has no address, and only ever dials out', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      expect(net.hubs.keys, [o.url], reason: 'nobody can dial the circle relay');
      expect(net.dialled.toSet(), {o.url});
      expect(o.fed.linkedWith(c.id), isTrue);
    });

    test('its link to the official relay is pinged every 20 seconds, and answered', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      final link = net.made[o.url]!.last;
      final before = link.other.heard.whereType<Map>().where((m) => m.containsKey('ping')).length;
      for (var i = 0; i < 6; i++) {
        await net.pass(const Duration(seconds: 20));
      }
      expect(link.other.heard.whereType<Map>().where((m) => m.containsKey('ping')).length - before, inInclusiveRange(5, 6));
      expect(link.heard.whereType<Map>().where((m) => m.containsKey('pong')), isNotEmpty);
    });

    test('a link gone quiet without a word (an address changed, CGNAT forgot it) is dialled again, its grants shown again', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      final old = net.made[o.url]!.last;
      final dials = net.made[o.url]!.length;
      old.mute();
      for (var i = 0; i < 4; i++) {
        await net.pass(const Duration(seconds: 15));
      }
      expect(net.made[o.url]!.length, dials + 1, reason: 'dialled again by itself');
      expect(helloOf(c, o)['grants'], isNotEmpty);
      expect(answerTo(c, o)['standing'], 'circle');
      expect([o.fed.linkedWith(c.id), c.fed.linkedWith(o.id)], [true, true]);
    });

    test('dropped, it is dialled again as well', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      net.cut(o.url);
      await net.pass(const Duration(seconds: 6));
      expect(answerTo(c, o)['standing'], 'circle');
    });
  });

  group('managing it from another device', () {
    late TestRelay o, c;
    late Install ana;
    final device = someBytes(32);
    String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    final deviceKey = hex(P256.publicOf(device));
    var n = 0;

    /// A request signed by [scalar], as the paired device's app makes one.
    Map<String, Object?> request(String op, {List<int>? scalar, String? relay, int? at, String? nonce, Map body = const {}}) {
      final s = scalar ?? device;
      final m = <String, Object?>{'op': op, 'body': body, 'relay': relay ?? c.id, 'at': at ?? net.clock.millisecondsSinceEpoch, 'n': nonce ?? (++n).toRadixString(16).padLeft(32, '0'), 'key': hex(P256.publicOf(s))};
      return {...m, 'sig': base64Encode(P256.sign(s, utf8.encode(canonicalJson(m)), someBytes(32)))};
    }

    Future<Map> ask(Map<String, Object?> m) async {
      ana.say({'dir': 'relay-manage', 'relay': c.id, 'm': m});
      for (var i = 0; i < 10; i++) {
        await net.settle();
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return ana.said.lastWhere((x) => x['dir'] == 'relay-manage');
    }

    setUp(() async {
      o = official('o.test');
      final data = Directory('${dir.path}/c-data')..createSync();
      File('${data.path}/managers.json').writeAsStringSync(jsonEncode({'managers': [deviceKey]}));
      c = TestRelay(net, 'c.test', seed: 7, public: false, via: o.url, grantsFile: '${dir.path}/c.test.json', dataDir: data);
      c.fed.manage.handler = (op, body) async => {'ok': true, 'op': op, 'up': 1234};
      ana = Install();
      await ana.signIn(o);
      await start(c, [grant(c.id, room('1'))]);
    });

    test('a signed request goes over the link and its answer comes back, signed by the relay', () async {
      final m = request('stats');
      final back = await ask(m);
      expect(back['a'], {'ok': true, 'op': 'stats', 'up': 1234});
      final rkey = unhex(back['rkey'] as String);
      expect(Hub.nameOf(rkey), c.id, reason: 'the key is the relay\'s own');
      expect(P256.verify(rkey, ManageDoor.answerMessage(back['a'] as Map, m['n'] as String, c.id), base64Decode(back['rsig'] as String)), isTrue);
    });

    test('a key that isn\'t paired, a changed request, another relay\'s, an old one or one seen before is refused', () async {
      expect((await ask(request('stats', scalar: someBytes(32))))['a'], {'ok': false, 'err': 'not a manager'});
      expect((await ask({...request('pause'), 'op': 'resume'}))['a'], {'ok': false, 'err': 'bad signature'});
      expect((await ask(request('stats', relay: 'e' * 32)))['a'], {'ok': false, 'err': 'not this relay'});
      expect((await ask(request('stats', at: net.clock.subtract(const Duration(minutes: 6)).millisecondsSinceEpoch)))['a'], {'ok': false, 'err': 'old'});
      final once = request('stats');
      expect((await ask(once))['a'], containsPair('ok', true));
      expect((await ask(once))['a'], {'ok': false, 'err': 'seen'});
    });

    test('a relay not linked here is down', () async {
      ana.say({'dir': 'relay-manage', 'relay': 'e' * 32, 'm': request('stats')});
      await net.settle();
      expect(ana.said.last, {'dir': 'relay-manage', 'relay': 'e' * 32, 'ok': false, 'err': 'down'});
    });
  });

  group('limits', () {
    test('so many circle relays for one circle: one more is not kept for it', () async {
      final o = official('o.test', limits: const CircleLimits(each: 1));
      final c1 = circleRelay('c1.test', o, seed: 7);
      final c2 = circleRelay('c2.test', o, seed: 8);
      write(c1, [grant(c1.id, room('1'))]);
      await start(c2, [grant(c2.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      final standing = [for (final c in [c1, c2]) net.made[o.url]!.where((s) => s.other.heard.whereType<Map>().any((m) => m['fed'] == 1 && m['id'] == c.id)).last.heard.whereType<Map>().firstWhere((m) => m.containsKey('ok'))['standing']];
      expect(standing.where((s) => s == 'circle').length, 1);
    });

    test('so many circle relays in all: one more is refused', () async {
      final o = official('o.test', limits: const CircleLimits(all: 1));
      final c1 = circleRelay('c1.test', o, seed: 7);
      final c2 = circleRelay('c2.test', o, seed: 8);
      write(c1, [grant(c1.id, room('1'))]);
      await start(c2, [grant(c2.id, room('2'))]);
      await net.pass(const Duration(seconds: 10));
      final answers = net.made[o.url]!.map((s) => s.heard.whereType<Map>().where((m) => m.containsKey('ok')).firstOrNull).nonNulls.toList();
      expect(answers.where((a) => a['standing'] == 'circle').length, 1);
      expect(answers.any((a) => a['err'] == 'circles full'), isTrue);
    });

    test('so many grants from one relay are looked at, no more', () async {
      final o = official('o.test', limits: const CircleLimits(grantsEach: 2));
      final c = circleRelay('c.test', o);
      // The two it looks at are for another relay; the good one, third, is never looked at.
      await start(c, [grant('f' * 32, room('1')), grant('f' * 32, room('2')), grant(c.id, room('3'))]);
      await net.pass(const Duration(seconds: 10));
      expect(answerTo(c, o).containsKey('standing'), isFalse);
    });
  });

  group('a grant\'s shape', () {
    test('it carries the signer\'s key, and an address with no Direct node', () {
      final r = 'd' * 32;
      expect(CircleGrant.shape(grant(r, room('1'))), isNotNull);
      expect(CircleGrant.shape({...grant(r, room('1'))}..remove('key')), isNull, reason: 'no key');
      expect(CircleGrant.shape({...grant(r, room('1')), 'key': 'ab'}), isNull, reason: 'not a key');
      expect(CircleGrant.shape({...grant(r, room('1')), 'addr': 'ghost-relay://$r?n=abc&via=x'}), isNull, reason: 'a Direct node leads to a device');
      expect(CircleGrant.shape({...grant(r, room('1')), 'addr': 'ghost-relay://${'e' * 32}?via=x'}), isNull, reason: 'another relay\'s address');
      expect(CircleGrant.shape({...grant(r, room('1')), 'direct': 'node'}), isNotNull, reason: 'the fallback\'s, passed over here');
    });
  });

  group('the settings', () {
    test('nothing set: circles off, no grants file, the limits as they ship', () {
      final c = FedConfig.fromEnvironment(const {'GHOST_FED': 'open'});
      expect([c.circles, c.grantsFile, c.circleLimits.each, c.circleLimits.all, c.problems], [false, '', 8, 256, isEmpty]);
    });

    test('read from the environment', () {
      final c = FedConfig.fromEnvironment(const {'GHOST_FED': 'open', 'GHOST_FED_CIRCLES': 'on', 'GHOST_FED_CIRCLES_EACH': '3', 'GHOST_FED_CIRCLES_ALL': '40', 'GHOST_FED_GRANTS': '/data/grants.json'});
      expect([c.circles, c.grantsFile, c.circleLimits.each, c.circleLimits.all], [true, '/data/grants.json', 3, 40]);
      expect(FedConfig.fromEnvironment(const {'GHOST_FED_CIRCLES': 'yes'}).problems.single, contains('GHOST_FED_CIRCLES'));
    });
  });

  group('chunks over the link (stage 4)', () {
    /// A circle relay keeping its circles' chunks, [disk] bytes between them.
    void keepChunks(TestRelay c, {int disk = 4 << 20}) {
      c.fed.circleStore = CircleStore(dir: Directory('${dir.path}/${c.host}-chunks')..createSync(), disk: () => disk, circles: () => c.fed.ownGrantRooms);
    }

    String hashOf(List<int> b) => sha256(b).map((x) => x.toRadixString(16).padLeft(2, '0')).join();

    test('the official relay finds a circle relay by its grant, and puts, gets and deletes a chunk on it', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      keepChunks(c);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      expect(o.fed.linkedWith(c.id), isTrue);
      final offers = o.fed.circleRelaysFor(room('1'));
      expect([for (final x in offers) (x.relay, x.owner, x.disk)], [(c.id, 'a' * 32, 1 << 30)]);
      expect(o.fed.circleRelaysFor(room('2')), isEmpty);

      final link = o.fed.circleLink;
      Future<T> go<T>(Future<T> f) async {
        await net.settle();
        await net.pass(const Duration(milliseconds: 10));
        await net.settle();
        return f;
      }

      final r = await go(link.room(c.id, room('1')));
      expect([r.status, r.left, r.share], [ChunkStatus.ok, 4 << 20, 4 << 20]);
      // A chunk of a megabyte, in base64 in its frame: past what a link takes from any other relay.
      final bytes = List<int>.generate(1 << 20, (i) => i * 7 & 0xff);
      final hash = hashOf(bytes);
      expect(await go(link.put(c.id, room('1'), hash, bytes)), ChunkStatus.ok);
      expect(c.fed.circleStore!.chunksOf(room('1')), 1 << 20);
      final (s, got) = await go(link.get(c.id, room('1'), hash));
      expect([s, got?.length, got == null ? null : hashOf(got)], [ChunkStatus.ok, 1 << 20, hash]);
      // Not a circle it holds a grant for: no room.
      expect(await go(link.put(c.id, room('2'), hash, bytes)), ChunkStatus.full);
      expect(await go(link.del(c.id, room('1'), hash)), ChunkStatus.ok);
      expect(c.fed.circleStore!.chunksOf(room('1')), 0);
    });

    test('a circle relay keeping no chunks says it has no room, and one not linked here is gone', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      await start(c, [grant(c.id, room('1'))]);
      await net.pass(const Duration(seconds: 10));
      final f = o.fed.circleLink.room(c.id, room('1'));
      await net.settle();
      await net.pass(const Duration(milliseconds: 10));
      await net.settle();
      expect((await f).status, ChunkStatus.full);
      expect((await o.fed.circleLink.room('9' * 32, room('1'))).status, ChunkStatus.gone);
    });

    test('a grant withdrawn takes what was kept for that circle with it', () async {
      final o = official('o.test');
      final c = circleRelay('c.test', o);
      keepChunks(c);
      await start(c, [grant(c.id, room('1')), grant(c.id, room('2'))]);
      await net.pass(const Duration(seconds: 10));
      final bytes = List<int>.filled(1000, 3);
      final f = o.fed.circleLink.put(c.id, room('1'), hashOf(bytes), bytes);
      await net.settle();
      await net.pass(const Duration(milliseconds: 10));
      await net.settle();
      expect(await f, ChunkStatus.ok);
      expect(o.fed.withdraw({'t': 'relay-withdraw', 'v': 1, 'relay': c.id, 'room': room('1'), 'by': 'a' * 32, 'key': '02${'b' * 64}', 'at': 1, 'sig': 'c2ln'}), isTrue);
      await net.settle();
      await net.pass(const Duration(milliseconds: 10));
      await net.settle();
      expect(c.fed.circleStore!.chunksOf(room('1')), 0);
      expect(o.fed.circleRelaysFor(room('1')), isEmpty);
      expect(o.fed.circleRelaysFor(room('2')).single.relay, c.id);
    });
  });
}
