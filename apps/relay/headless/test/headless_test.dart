import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/manage.dart';
import 'package:ghost_messaging/relay_host/relay_stats.dart';
import 'package:ghost_relay/fed_dial.dart' show DialRefused;
import 'package:test/test.dart';
import 'package:uplink_relay_headless/headless_relay.dart';
import 'package:uplink_relay_headless/prefs.dart';
import 'package:uplink_relay_headless/service.dart';

/// Uplink Relay with no window (docs/CIRCLE_RELAYS.md, section 9): the relay run as a service on a server, paired with a
/// device by a code, and managed by that device's signed requests over the link, answered with the dashboard's stats and
/// signed by the relay. Nothing here listens; the official relay is never dialled.

class _Link implements ManageLink {
  final _in = StreamController<Map<String, Object?>>.broadcast();
  final sent = <Map<String, Object?>>[];
  @override
  Stream<Map<String, Object?>> get heard => _in.stream;
  @override
  void send(Map<String, Object?> frame) => sent.add(frame);
  void hear(Map<String, Object?> f) => _in.add(f);
}

Future<void> waitFor(bool Function() ok, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 20));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(ok(), isTrue, reason: what);
}

final _log = <String>[];

void main() {
  tearDown(() {
    if (_log.isNotEmpty) print(_log.join("\n"));
    _log.clear();
  });
  late Directory root, relayDir;
  setUp(() {
    root = Directory.systemTemp.createTempSync('uplink-relay-headless-');
    relayDir = Directory('${root.path}/Ghost Messaging/relay');
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<(HeadlessRelay, _Link)> start({List<String>? log, Map<String, String> environment = const {}}) async {
    final link = _Link();
    final relay = HeadlessRelay(
      relayDir: relayDir,
      prefs: await RelayPrefs.open(Directory('${root.path}/Uplink Relay')),
      linkOf: (_) => link,
      viaDial: (_) => Future.error(const DialRefused('a test dials no relay')),
      log: log?.add ?? (_) {},
      environment: environment,
    );
    addTearDown(relay.shutdown);
    await relay.start();
    return (relay, link);
  }

  group('the protocol', () {
    final device = NetKeys.generate(), relayKeys = NetKeys.generate(), now = DateTime.now();

    test('a request is signed by the device for one relay, fresh, and checked whole', () {
      final r = ManageRequest.make(device, relay: relayKeys.id, op: ManageOp.stats, now: now);
      expect(ManageRequest.check(r, relay: relayKeys.id, now: now), isNull);
      expect(ManageRequest.check(r, relay: 'ab' * 16, now: now), 'for another relay');
      expect(ManageRequest.check(r, relay: relayKeys.id, now: now.add(const Duration(minutes: 6))), 'stale');
      expect(
        ManageRequest.check({...r, 'op': ManageOp.pause}, relay: relayKeys.id, now: now),
        'bad signature',
        reason: 'the official relay can change nothing',
      );
      final other = NetKeys.generate();
      expect(ManageRequest.check({...r, 'by': other.id}, relay: relayKeys.id, now: now), 'key is not by');
      expect(ManageRequest.check({...r, 'op': 'shell'}, relay: relayKeys.id, now: now), 'unknown op');
    });

    test('an answer is signed by the relay\'s own key, whose name is the relay\'s', () {
      final r = ManageRequest.make(device, relay: relayKeys.id, op: ManageOp.stats, now: now);
      final a = ManageAnswer.make(relayKeys, r, body: {'x': 1});
      expect(ManageAnswer.check(a, relay: relayKeys.id, nonce: r['n'] as String), isNull);
      expect(
        ManageAnswer.check(
          {
            ...a,
            'body': {'x': 2},
          },
          relay: relayKeys.id,
          nonce: r['n'] as String,
        ),
        'bad signature',
      );
      expect(ManageAnswer.check(ManageAnswer.make(NetKeys.generate(), r), relay: relayKeys.id, nonce: r['n'] as String), 'not this answer');
    });

    test('the code and the link: Crockford letters, read forgivingly', () {
      final code = RelayPairing.newCode();
      expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$')));
      final link = RelayPairing.link(relayKeys.id, code);
      expect(RelayPairing.parse(link), (relayKeys.id, RelayPairing.normal(code)));
      expect(RelayPairing.parse('${relayKeys.id} ${code.toLowerCase()}'), (relayKeys.id, RelayPairing.normal(code)));
      expect(RelayPairing.normal('o1il-ABCD'), '0111ABCD');
      expect(RelayPairing.parse('ghostmsg://relay-pair?r=nothex&c=$code'), isNull);
    });

    test('a pairing code is spent once, and gone after five wrong tries or its time', () async {
      final slot = PairingSlot(relayDir);
      final code = await slot.open();
      expect(File('${relayDir.path}/pairing.json').readAsStringSync(), isNot(contains(RelayPairing.normal(code))), reason: 'only its salted hash is written');
      expect(await slot.take(code.toLowerCase()), isTrue);
      expect(await slot.take(code), isFalse, reason: 'spent');
      final again = await slot.open();
      for (var i = 0; i < 5; i++) {
        expect(await slot.take('0000-0000-0000'), isFalse);
      }
      expect(await slot.take(again), isFalse, reason: 'five wrong tries end it');
      final late = PairingSlot(relayDir, now: () => DateTime.now().add(const Duration(minutes: 31)));
      await PairingSlot(relayDir).open();
      expect(await late.waiting(), isFalse);
    });

    test('managers.json holds eight devices at most, each key its id\'s', () async {
      final book = ManagersBook(relayDir);
      for (var i = 0; i < 8; i++) {
        final k = NetKeys.generate();
        expect(await book.add(RelayManager(id: k.id, key: NetCrypto.hex(k.public), since: now)), isTrue);
      }
      final ninth = NetKeys.generate();
      expect(await book.add(RelayManager(id: ninth.id, key: NetCrypto.hex(ninth.public), since: now)), isFalse);
      final first = (await book.all()).first;
      expect(await book.remove(first.id.substring(0, 6)), 1);
      expect(await book.remove('ab'), 0, reason: 'six letters at least');
      expect((await book.all()).length, 7);
    });

    test('stats go as JSON and come back the same', () {
      final s = RelayStats(
        up: 5,
        down: 6,
        minute: const [(1, 2), (3, 4)],
        month: '2026-12',
        monthUp: 10,
        monthCap: 100,
        resets: DateTime.fromMillisecondsSinceEpoch(1796000000000),
        given: 8000000000000,
        diskByRoom: const {'aa': 3},
        driveFree: 7,
        diskLow: true,
        connections: 2,
      );
      final back = RelayStats.fromJson(s.toJson());
      expect(back.toJson(), s.toJson());
      expect(RelayStats.fromJson('not stats').toJson(), RelayStats.none.toJson());
    });
  });

  group('the relay on a server', () {
    test('runs on its own on a server with no Uplink, with the same key across restarts, and nothing listening', () async {
      final log = <String>[];
      final (relay, _) = await start(log: log);
      expect(relay.running, isTrue);
      final name = relay.relayId!;
      expect(await RelayHandover(folder: () async => relayDir, side: RelaySide.app).runner(), RelaySide.window);
      expect(
        await RelayHandover(folder: () async => relayDir, side: RelaySide.app).home(),
        RelaySide.window,
        reason: 'a server with no Uplink: it is this one\'s',
      );
      await relay.shutdown();
      final (again, _) = await start();
      expect(again.relayId, name);
      expect(log.first, contains('Relay $name running'));
      expect(relay.place, isNull, reason: 'its keeper said nowhere');
    });

    test('where its keeper says it is (GHOST_PLACE, GHOST_PLACE_AT), it says so as it starts', () async {
      final log = <String>[];
      final (relay, _) = await start(log: log, environment: const {'GHOST_PLACE': 'Charlotte, NC', 'GHOST_PLACE_AT': '35.2271,-80.8431'});
      expect([relay.place?.city, relay.place?.lat, relay.place?.lon], ['Charlotte, NC', 35.2271, -80.8431]);
      expect(log.first, endsWith(', saying it is in Charlotte, NC.'));
    });

    test('paired by its code, then managed over the link: limits, stats, pause and resume, every answer the relay\'s', () async {
      final (relay, link) = await start(log: _log);
      final name = relay.relayId!;
      final device = NetKeys.generate();
      final code = await PairingSlot(relayDir).open();
      var h = 0;
      Future<Map<String, Object?>> ask(String op, [Map<String, Object?> body = const {}]) async {
        final r = ManageRequest.make(device, relay: name, op: op, body: body);
        final mine = ++h;
        link.hear({'t': 'manage', 'h': mine, 'm': r});
        await waitFor(() => link.sent.any((f) => f['h'] == mine), 'answered');
        final a = (link.sent.firstWhere((f) => f['h'] == mine)['m'] as Map).cast<String, Object?>();
        expect(ManageAnswer.check(a, relay: name, nonce: r['n'] as String), isNull);
        return a;
      }

      expect((await ask(ManageOp.stats))['err'], 'not paired');
      expect((await ask(ManageOp.pair, {'code': '0000-0000-0000'}))['err'], 'wrong code');
      final paired = await ask(ManageOp.pair, {'code': code, 'name': 'Matt\'s phone'});
      expect(paired['ok'], isTrue);
      expect((await ManagersBook(relayDir).all()).single.name, 'Matt\'s phone');

      final limits = await ask(ManageOp.getLimits);
      expect((limits['body'] as Map)['limits'], isNull, reason: 'none set: the small ones');

      // An 8 TB drive, as Matt's home server has.
      const eightTb = 8000000000000;
      int runs() => _log.where((l) => l.contains('running, linked')).length;
      final before = runs();
      final set = await ask(ManageOp.setLimits, {
        'limits': {
          'v': 1,
          'disk': eightTb,
          'up': 0,
          'down': 0,
          'month': 0,
          'resetDay': 1,
          'wifiOnly': false,
          'drive': relayDir.path,
          'directWhenDown': false,
          'public': false,
        },
      });
      expect(set['ok'], isTrue, reason: '${set['err']}');
      expect(((set['body'] as Map)['limits'] as Map)['disk'], eightTb);
      // Started again a moment after its answer went out, with its new disk.
      await waitFor(() => runs() > before && relay.running, 'started again with its disk');

      final statsBody = (await ask(ManageOp.stats))['body'] as Map;
      final stats = RelayStats.fromJson(statsBody['stats']);
      expect(stats.given, eightTb, reason: 'the dashboard\'s stats, from the relay\'s own counts');
      // The drives it may keep its files on, for the device to choose from (Matt, 2026-12-07: "it's only letting me set
      // up to 100gb"): its own folder's first.
      final drives = statsBody['drives'] as List;
      expect(drives, isNotEmpty);
      expect((drives.first as Map)['own'], isTrue);
      expect((drives.first as Map)['total'], greaterThan(0));
      expect(stats.month, isNotEmpty);

      expect(
        (await ask(ManageOp.setLimits, {
          'limits': {'v': 1, 'disk': 5},
        }))['err'],
        contains('aren\'t limits'),
      );

      final paused = await ask(ManageOp.pause);
      expect((paused['body'] as Map)['paused'], isTrue);
      await waitFor(() => _log.last.contains('paused: linked'), 'paused, carrying nothing, its link kept');
      expect(relay.running, isTrue, reason: 'linked still, so the device can resume it');
      final resumed = await ask(ManageOp.resume);
      expect((resumed['body'] as Map)['paused'], isFalse);
      await waitFor(() => _log.last.contains('running, linked'), 'resumed');

      // Its circles' grants, sent by the paired device (stage 4): kept in grants.json, which the relay shows the
      // official relay it stays linked to.
      final grant = {'t': 'relay-grant', 'v': 1, 'relay': name, 'room': '1' * 64};
      final given = await ask(ManageOp.setGrants, {
        'grants': [grant],
      });
      expect(given['ok'], isTrue, reason: '${given['err']}');
      final kept = jsonDecode(File('${relayDir.path}/grants.json').readAsStringSync()) as Map;
      expect(kept['grants'], [grant]);
      expect(_log.last, contains('Holds 1 circle grant'));
      expect((await ask(ManageOp.setGrants, {'grants': 'none'}))['err'], 'no grants');
    });

    test('a request said twice is answered once, and an unpaired device\'s never', () async {
      final (relay, _) = await start();
      final device = NetKeys.generate();
      final code = await PairingSlot(relayDir).open();
      expect((await relay.manage(ManageRequest.make(device, relay: relay.relayId!, op: ManageOp.pair, body: {'code': code})))!['ok'], isTrue);
      final r = ManageRequest.make(device, relay: relay.relayId!, op: ManageOp.pause);
      expect((await relay.manage(r))!['ok'], isTrue);
      expect((await relay.manage(r))!['err'], 'replayed');
      final stranger = NetKeys.generate();
      expect((await relay.manage(ManageRequest.make(stranger, relay: relay.relayId!, op: ManageOp.resume)))!['err'], 'not paired');
      expect(relay.paused, isTrue);
    });

    test('the app\'s own signer (its key kept by the phone) pairs and reads the dashboard; the link\'s door hands each request whole', () async {
      final (relay, _) = await start();
      final device = NetKeys.generate();
      final code = await PairingSlot(relayDir).open();
      Future<Map<String, Object?>> ask(String op, [Map<String, Object?> body = const {}]) async {
        final r = await ManageRequest.makeSigned((m) async => NetCrypto.sign(device, m), id: device.id, publicKey: device.public, relay: relay.relayId!, op: op, body: body);
        return relay.overLink!(r);
      }
      expect((await ask(ManageOp.pair, {'code': code, 'name': 'Uplink'}))['ok'], isTrue);
      final stats = await ask(ManageOp.stats);
      expect([stats['ok'], (stats['body'] as Map)['state']], [true, 'up']);
      expect(ManageAnswer.check(stats, relay: relay.relayId!, nonce: '${stats['n']}'), isNull, reason: 'signed by the relay');
    });

    test('waits while Uplink on the same computer runs it, and takes it once moved here', () async {
      final app = RelayHandover(folder: () async => relayDir, side: RelaySide.app);
      await app.setHome(RelaySide.app);
      expect(await app.take(), isTrue);
      final log = <String>[];
      final (relay, _) = await start(log: log);
      expect(relay.running, isFalse);
      expect(log.last, contains('Uplink on this computer runs the relay'));
      await RelayHandover(folder: () async => relayDir, side: RelaySide.window).setHome(RelaySide.window);
      await app.give({'relay_host_port': '7790'}, 'phrase');
      await app.release();
      await waitFor(() => relay.running, 'took it over at its next look');
      expect(relay.prefs.read('relay_host_port'), '7790');
      expect(await relay.prefs.secretRead('relay_host_pass'), 'phrase');
    });
  });

  group('as a service', () {
    test('a user unit for systemd and a LaunchAgent, each running `run` with the folders given', () {
      final linux = RelayService(exe: '/opt/uplink relay/uplink_relay', args: ['--store', '/srv/uplink'], user: 'matt', home: '/home/matt', mac: false);
      expect(linux.path, '/home/matt/.config/systemd/user/uplink-relay.service');
      expect(linux.text, contains('ExecStart="/opt/uplink relay/uplink_relay" run --store /srv/uplink'));
      expect(linux.text, contains('WantedBy=default.target'));
      expect(linux.text, isNot(contains('User=')));
      expect(linux.startCommands.last, ['systemctl', '--user', 'enable', '--now', 'uplink-relay']);
      expect(linux.note, contains('enable-linger matt'));

      final system = RelayService(exe: '/usr/local/bin/uplink-relay', args: const [], user: 'matt', home: '/home/matt', system: true, mac: false);
      expect(system.path, '/etc/systemd/system/uplink-relay.service');
      expect(system.text, contains('User=matt'));
      expect(system.text, contains('WantedBy=multi-user.target'));

      final mac = RelayService(exe: '/Applications/uplink-relay', args: const [], user: 'matt', home: '/Users/matt', mac: true);
      expect(mac.path, '/Users/matt/Library/LaunchAgents/im.satellite.uplinkrelay.plist');
      expect(mac.text, contains('<string>run</string>'));
      expect(mac.text, contains('<key>KeepAlive</key>'));
      expect(RelayService(exe: 'x', args: const [], user: 'matt', home: '/Users/matt', system: true, mac: true).text, contains('<key>UserName</key>'));
    });
  });
}
