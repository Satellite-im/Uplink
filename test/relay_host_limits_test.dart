import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/hosting.dart';
import 'package:ghost_messaging/relay_host/limits.dart';
import 'package:ghost_messaging/relay_host/relay_host_io.dart';
import 'package:ghost_messaging/relay_host/relay_stats.dart';
import 'package:ghost_relay/host_limits.dart' as relay;

/// A circle relay on this device (docs/CIRCLE_RELAYS.md, sections 1 and 2): its limits kept as limits.json in its
/// folder exactly as the relay reads them, the hub started with them (history and held DMs on disk, Files spaces at its
/// door, every connection through its caps), its counts as the dashboard's stats, its circles chosen and what happened
/// in its activity log. Without limits it is the relay it always was.

const _gb = 1000000000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('limits.json: the app writes what the relay reads, key for key; the room hash is the relay\'s', () {
    const l = HostLimits(disk: 40 * _gb, up: 5000000, down: 0, month: 500 * _gb, resetDay: 14, wifiOnly: true, drive: '/Volumes/Big/Uplink Relay', directWhenDown: true, public: true, shares: {'public': 2, 'ab': 3});
    final r = relay.HostLimits.decode(l.encode())!;
    expect(r.encode(), l.encode());
    expect([r.historyBytes, r.filesBytes, r.heldBytes], [l.historyBytes, l.filesBytes, l.heldBytes]);
    expect(HostLimits.decode(r.encode()), l);
    expect((jsonDecode(l.encode()) as Map).keys, ['v', 'disk', 'up', 'down', 'month', 'resetDay', 'wifiOnly', 'drive', 'directWhenDown', 'public', 'shares']);
    const room = '0123456789abcdef0123456789abcdef';
    expect(roomHashOf(room), relay.roomHashOf(room));
    expect(l.shareBytes(['public', 'ab', 'cd']), r.shareBytes(['public', 'ab', 'cd']), reason: 'the disk divided alike');
    expect(l.shareBytes(['public', 'ab', 'cd']).values.fold<int>(0, (a, b) => a + b), l.disk);
    expect(HostLimits.decode(''), isNull);
    expect(HostLimits.decode('{"v":1,"disk":5}'), isNull, reason: 'less than a gigabyte');
  });

  group('the relay on this device', () {
    late Directory dir;
    late Map<String, String> kept;
    late RelayHost host;

    setUp(() {
      HttpOverrides.global = null;
      dir = Directory.systemTemp.createTempSync('ghost-circle-relay');
      kept = {};
      host = RelayHost(
        read: (k) => kept[k] ?? '',
        write: (k, v) => kept[k] = v,
        secretRead: (_) async => null,
        secretKeep: (_, _) async {},
        folder: () async => dir,
        p2p: () => null,
        hubUrl: () => 'wss://satellite.im/hub',
        useRelay: (_) async => null,
        moveBack: (_) async {},
        forgetHub: (_) {},
        passChanged: () {},
        routesDirect: () => false,
        drives: () async => const [DriveChoice(mount: '/', path: '/tmp/relay', total: 500 * _gb, free: 200 * _gb, own: true)],
      );
    });
    tearDown(() async {
      await host.shutdown();
      dir.deleteSync(recursive: true);
    });

    test('not set up until limits are chosen; then they are kept in its folder, and the hub runs with them', () async {
      expect(await host.loadLimits(), isNull);
      expect(host.setUp, isFalse);
      const l = HostLimits(disk: 2 * _gb, up: 4000000, month: 100 * _gb, resetDay: 3);
      expect(await host.setLimits(l), isNull);
      expect(host.setUp, isTrue);
      expect(relayLimitsFile(dir).readAsStringSync(), l.encode());
      expect(readRelayLimits(dir), l);

      await host.setOn(true);
      expect(host.state, HostState.up, reason: host.problem ?? '');
      final traffic = host.traffic!;
      expect([traffic.limits.disk, traffic.limits.up, traffic.limits.month, traffic.limits.resetDay], [2 * _gb, 4000000, 100 * _gb, 3]);
      expect(host.hub!.heldBytes, l.heldBytes);
      expect(host.hub!.heldStore, isNotNull, reason: 'history and held DMs on disk');
      expect(host.hub!.wire.traffic, same(traffic), reason: 'every connection through its caps');
      expect(host.files, isNotNull);
      expect(host.files!.config.total, l.filesBytes);

      // Its Files spaces at the local network's door.
      final url = Uri.parse(host.lanUrls.single.replaceFirst('ws://', 'http://').replaceFirst('/hub', '/files/abcdef0123456789abcdef0123456789'));
      final http = HttpClient();
      final res = await (await http.getUrl(url)).close();
      final body = await utf8.decodeStream(res);
      http.close(force: true);
      expect(body, isNot(contains('hosted from an app')), reason: 'Files answered, not the door\'s own line');

      host.lookAtStats();
      final s = host.stats.value;
      expect([s.given, s.monthCap], [2 * _gb, 100 * _gb]);
      expect(s.resets, DateTime(DateTime.now().day < 3 ? DateTime.now().year : (DateTime.now().month == 12 ? DateTime.now().year + 1 : DateTime.now().year), DateTime.now().day < 3 ? DateTime.now().month : (DateTime.now().month % 12) + 1, 3));
      expect(host.runningSince, isNotNull);
      expect(host.activity.first.event, RelayEvent.started);
    });

    test('rates change in place; a new disk starts it again; forgotten, it is not set up', () async {
      await host.setLimits(const HostLimits(disk: 2 * _gb));
      await host.setOn(true);
      final hub = host.hub;
      await host.setLimits(const HostLimits(disk: 2 * _gb, down: 1000000));
      expect(host.hub, same(hub), reason: 'the same hub, its buckets changed');
      expect(host.traffic!.limits.down, 1000000);
      expect(host.activity.first.event, RelayEvent.limitsChanged);
      await host.setLimits(const HostLimits(disk: 3 * _gb, down: 1000000));
      expect(host.hub, isNot(same(hub)));
      expect(host.hub!.heldBytes, const HostLimits(disk: 3 * _gb).heldBytes);
      await host.forgetLimits();
      expect([host.setUp, host.on, relayLimitsFile(dir).existsSync()], [false, false, false]);
    });

    test('circles chosen are kept by room hash, and each choice is in the activity log by the circle\'s name only', () async {
      final room = roomHashOf('0123456789abcdef0123456789abcdef');
      host.chooseCircle(room, true, name: 'Book club');
      expect(host.circlesChosen, {room});
      expect(host.circleState(room), HostCircleState.chosen);
      host.chooseCircle(room, false, name: 'Book club');
      expect(host.circlesChosen, isEmpty);
      expect([for (final a in host.activity) (a.event, a.circle)], [(RelayEvent.circleOff, 'Book club'), (RelayEvent.circleOn, 'Book club')]);
      expect(jsonDecode(kept[RelayHost.circlesKey]!), isEmpty);
      // Read back as written.
      expect(RelayActivity.readAll(kept[RelayHost.activityKey]!).map((a) => a.event), [RelayEvent.circleOff, RelayEvent.circleOn]);
    });

    test('a chosen circle\'s rooms are counted under its share, given by the screens', () async {
      await host.setLimits(const HostLimits(disk: 2 * _gb, public: true));
      await host.setOn(true);
      final circle = roomHashOf('circle-room'), space = roomHashOf('space-room');
      host.circleRooms({circle: {circle, space}});
      expect(host.traffic!.keyOf('space-room'), circle);
      expect(host.traffic!.keyOf('stranger'), 'public');
      expect(host.traffic!.shares, {circle: _gb, 'public': _gb});
      expect(host.remote, isFalse);
    });

    test('without limits it is the relay it always was: small, in memory, no caps', () async {
      await host.setOn(true);
      expect(host.state, HostState.up);
      expect(host.traffic, isNull);
      expect(host.hub!.wire.traffic, isNull);
      expect(host.hub!.heldStore, isNull);
      expect(host.hub!.heldBytes, RelayHost.heldBytes);
      expect(host.files, isNull);
      expect(host.setUp, isTrue, reason: 'switched on before it had limits: the dashboard, which offers to set them');
    });
  });
}
