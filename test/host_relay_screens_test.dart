import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/hosting.dart';
import 'package:ghost_messaging/relay_host/limits.dart';
import 'package:ghost_messaging/relay_host/relay_stats.dart';
import 'package:ghost_messaging/kit/settings_kit.dart' show PaneBody;
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/host_relay.dart';
import 'package:ghost_messaging/relay_host/remote_relay.dart';
import 'package:ghost_messaging/ui/remote_relay_ui.dart';
import 'package:ghost_messaging/ui/uplink_relay_section.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:glacier/glacier.dart' show GlacierSwitch;

import '../tool/l10n.dart' as l10n;
import 'support/space_call_harness.dart';

/// Settings › Host Relay on the screen (lib/ui/host_relay.dart, docs/CIRCLE_RELAYS.md section 1): the wizard's five
/// steps and the dashboard of a relay that has run a while, light and dark, on a phone and a Mac, and in Arabic, drawn
/// right to left (the test's fonts have no Arabic letters: the picture is of where things go). What a host sees never names a member or an address. Pictures, with --update-goldens:
/// build/host_relay/*.png.

const _gb = 1000000000, _mb = 1000000;
const _dir = '../build/host_relay';
final _at = DateTime(2026, 12, 6, 15, 30);

class _Host extends ChangeNotifier implements RelayHosting {
  _Host({this.limits, this.on = false, RelayStats stats = RelayStats.none, this.activity = const [], Set<String> chosen = const {}})
      : stats = ValueNotifier(stats),
        circlesChosen = {...chosen};

  @override
  HostLimits? limits;
  @override
  bool on;
  @override
  final ValueNotifier<RelayStats> stats;
  @override
  final List<RelayActivity> activity;
  @override
  final Set<String> circlesChosen;

  @override
  HostState get state => on ? HostState.up : HostState.off;
  @override
  String? get problem => null;
  @override
  int get connections => stats.value.connections;
  @override
  bool get phone => false;
  @override
  DateTime? get runningSince => on ? _at.subtract(const Duration(days: 3, hours: 4)) : null;
  @override
  ViaLink get viaLink => const ViaLink(ViaKind.stays);
  @override
  String get via => 'wss://satellite.im/hub';
  @override
  String? get placeCity => 'New York';
  @override
  bool placeShown = true;
  @override
  Future<void> setPlaceShown(bool on) async {
    placeShown = on;
    notifyListeners();
  }
  @override
  bool get setUp => limits != null || on;
  @override
  Future<HostLimits?> loadLimits() async => limits;
  @override
  Future<String?> setLimits(HostLimits l) async {
    limits = l;
    notifyListeners();
    return null;
  }

  @override
  Future<List<DriveChoice>> drives() async => driveList;
  @override
  void chooseCircle(String room, bool on, {required String name}) => on ? circlesChosen.add(room) : circlesChosen.remove(room);
  @override
  HostCircleState circleState(String room) => switch (room) {
        'b' => HostCircleState.accepted,
        'c' => HostCircleState.waiting,
        _ => HostCircleState.chosen,
      };

  @override
  bool get remote => false;
  Map<String, Set<String>> rooms = const {};
  @override
  void circleRooms(Map<String, Set<String>> byCircle) => rooms = byCircle;
  List<DriveChoice> driveList = const [
    DriveChoice(mount: '/', path: '/Users/me/Library/Uplink/relay', total: 994 * _gb, free: 412 * _gb, own: true),
    DriveChoice(mount: '/Volumes/Archive', path: '/Volumes/Archive/Uplink Relay', total: 4000 * _gb, free: 2710 * _gb),
  ];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _circles = [
  const HostCircle(room: 'a', name: 'Book club', members: 9, owner: 'You', rooms: {'a', 'a1'}, mine: true),
  const HostCircle(room: 'b', name: 'Night Owls', members: 24, owner: 'Maya Chen', rooms: {'b', 'b1', 'b2'}),
  const HostCircle(room: 'c', name: 'Climbing crew', members: 6, owner: 'Riley', rooms: {'c'}),
];

/// A relay that has run three days: traffic each step with a busy evening, a third of the month's cap, storage by kind
/// and by circle, two hops now.
RelayStats _stats() {
  List<(int, int)> wave(int n, int base, int seed) => [
        for (var i = 0; i < n; i++) (base + ((i * 37 + seed) % 11) * base ~/ 6 + (i > n * 2 ~/ 3 ? base : 0), base ~/ 2 + ((i * 53 + seed) % 7) * base ~/ 9),
      ];
  return RelayStats(
    up: 412000,
    down: 168000,
    minute: wave(60, 300000, 3),
    hour: wave(60, 18 * _mb, 5),
    day: wave(96, 270 * _mb, 7),
    month: '2026-12',
    monthUp: 118 * _gb,
    monthDown: 49 * _gb,
    monthCap: 500 * _gb,
    resets: DateTime(2027, 1, 1),
    messages: 31 * _gb,
    files: 104 * _gb,
    hops: 21 * _gb,
    history: 11 * _gb,
    given: 40 * _gb,
    historyBytes: 2600 * _mb,
    filesBytes: 17400 * _mb,
    heldBytes: 310 * _mb,
    oldestKept: DateTime(2026, 11, 8),
    diskByRoom: {'a': 1200 * _mb, 'a1': 3400 * _mb, 'b': 4100 * _mb, 'b1': 9800 * _mb, 'b2': 700 * _mb, 'c': 900 * _mb},
    trafficByRoom: {'a': 9 * _gb, 'a1': 22 * _gb, 'b': 31 * _gb, 'b1': 70 * _gb, 'b2': 4 * _gb, 'c': 12 * _gb},
    hopsNow: 2,
    hopsAll: 318,
    driveFree: 412 * _gb,
    driveTotal: 994 * _gb,
    connections: 27,
  );
}

_Host _running() => _Host(
      limits: const HostLimits(disk: 40 * _gb, up: 5 * _mb, down: 0, month: 500 * _gb, resetDay: 1),
      on: true,
      stats: _stats(),
      chosen: {'a', 'b', 'c'},
      activity: [
        RelayActivity(_at.subtract(const Duration(minutes: 40)), RelayEvent.circleOn, 'Climbing crew'),
        RelayActivity(_at.subtract(const Duration(hours: 6)), RelayEvent.limitsChanged),
        RelayActivity(_at.subtract(const Duration(days: 1, hours: 2)), RelayEvent.backOnNetwork),
        RelayActivity(_at.subtract(const Duration(days: 1, hours: 3)), RelayEvent.offNetwork),
        RelayActivity(_at.subtract(const Duration(days: 3, hours: 4)), RelayEvent.started),
      ],
    );

/// The relay on this Mac, which Uplink Relay can run instead (lib/relay_host/handover.dart).
class _Shared extends _Host implements SharedWithUplinkRelay {
  _Shared() : super(on: true);
  final moves = <bool>[];
  @override
  bool get mayHandOver => true;
  @override
  bool handedAway = false;
  @override
  bool otherSideRuns = false;
  @override
  Future<void> runIn({required bool uplinkRelay}) async {
    moves.add(uplinkRelay);
    handedAway = uplinkRelay;
    notifyListeners();
  }

  @override
  void noteCircles(List<HostCircle> circles) {}
  @override
  List<HostCircle> notedCircles() => const [];
}

Widget _page(Widget body) => GhostPage(
      title: 'Host Relay',
      body: ListView(padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 48), children: [PaneBody(children: [body])]),
    );

void main() {
  setUp(() => Words.instance.setForTest('en', const {}));
  tearDown(() => Words.instance.setForTest('en', const {}));

  Future<void> wizard(WidgetTester tester, SpaceHarness h, String name, {required int step, Size size = SpaceHarness.phone, bool dark = false, Set<String> chosen = const {}}) async {
    final host = _Host(chosen: chosen);
    await h.shoot(tester, _page(HostRelayWizard(host: host, circles: _circles, step: step)), name, size: size, dark: dark, dir: _dir);
    expect(find.byKey(const ValueKey('host-step-count')), findsOneWidget);
  }

  testWidgets('the wizard, step by step, on a phone, light and dark', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final dark in [false, true]) {
      for (var step = 0; step < 5; step++) {
        await wizard(tester, h, 'host-wizard-$step', step: step, dark: dark);
      }
    }
    // Storage offers each drive and what the disk given holds; traffic, each cap; circles, a switch for each.
    await wizard(tester, h, 'host-wizard-1', step: 1);
    expect(find.byKey(const ValueKey('host-drive-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('host-disk-holds')), findsOneWidget);
    await wizard(tester, h, 'host-wizard-3', step: 3);
    expect(find.text('Maya Chen'), findsNothing, reason: 'a circle\'s owner is named only where it is listed, never a member');
    // Reaching this device directly while Uplink's relays are down: off unless chosen.
    expect(find.byKey(const ValueKey('host-direct-when-down')), findsOneWidget);
    expect(tester.widget<GlacierSwitch>(find.descendant(of: find.byKey(const ValueKey('host-direct-when-down')), matching: find.byType(GlacierSwitch))).checked, isFalse);
    expect(find.textContaining('CGNAT'), findsOneWidget, reason: 'it says it can\'t work behind CGNAT');
    expect(find.byKey(const ValueKey('host-shares')), findsNothing, reason: 'no circle chosen, not shared with everyone: nothing to divide');
    // Two circles chosen: the disk divided between them, evenly unless the host chooses.
    for (final dark in [false, true]) {
      await wizard(tester, h, 'host-wizard-3-shares', step: 3, chosen: {'a', 'b'}, dark: dark, size: const Size(412, 1400));
    }
    String sizeOf(String key) => tester.widget<Text>(find.byKey(ValueKey('host-share-size-$key'))).data!;
    expect([sizeOf('a'), sizeOf('b')], ['10 GB', '10 GB']);
    expect(find.byKey(const ValueKey('host-share-c')), findsNothing);
  });

  testWidgets('the wizard on a Mac', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final step in [1, 2]) {
      await wizard(tester, h, 'host-wizard-$step-mac', step: step, size: SpaceHarness.computer);
    }
  });

  testWidgets('the dashboard of a relay that has run three days: phone and Mac, light and dark', (tester) async {
    final h = await SpaceHarness.load(tester);
    for (final dark in [false, true]) {
      await h.shoot(tester, _page(HostRelayDashboard(host: _running(), circles: _circles, now: () => _at, reach: false)), 'host-dashboard', size: const Size(412, 2600), dark: dark, dir: _dir);
      await h.shoot(tester, _page(HostRelayDashboard(host: _running(), circles: _circles, now: () => _at, reach: false)), 'host-dashboard-mac', size: const Size(1280, 2200), dark: dark, dir: _dir);
    }
    expect(find.byKey(const ValueKey('host-chart')), findsOneWidget);
    expect(find.byKey(const ValueKey('host-month-used')), findsOneWidget);
    expect(find.byKey(const ValueKey('host-hops-now')), findsOneWidget);
    // Reaching this device directly while Uplink's relays are down, turned on from the dashboard: kept in its limits.
    final host = _running();
    await h.shoot(tester, _page(HostRelayDashboard(host: host, circles: _circles, now: () => _at, reach: false)), 'host-dashboard-mac', size: const Size(1280, 2200), dir: _dir);
    final direct = find.descendant(of: find.byKey(const ValueKey('host-direct-when-down')), matching: find.byType(GlacierSwitch));
    await tester.ensureVisible(direct);
    await tester.tap(direct);
    await tester.pump();
    expect(host.limits!.directWhenDown, isTrue);
    // The hour's traffic, as the segmented control shows it.
    await tester.tap(find.text('Hour'));
    await h.again(tester, 'host-dashboard-mac-hour', dir: _dir);
  });

  testWidgets('a home server with an 8 TB drive, shared with everyone: no ceiling below the drive, the disk divided', (tester) async {
    final h = await SpaceHarness.load(tester);
    final host = _running()
      ..limits = const HostLimits(disk: 6000 * _gb, public: true, shares: {'public': 2})
      ..driveList = const [DriveChoice(mount: '/srv', path: '/srv/uplink-relay', total: 8000 * _gb, free: 7900 * _gb, own: true)];
    await h.shoot(tester, _page(HostRelayDashboard(host: host, circles: _circles, now: () => _at, reach: false)), 'host-dashboard-8tb-mac', size: const Size(1280, 3000), dir: _dir);
    // The limits as a line until Edit opens them.
    expect(find.byKey(const ValueKey('host-shares')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('host-limits-edit')));
    await h.again(tester, 'host-dashboard-8tb-mac-limits', dir: _dir);
    expect(find.text('of 7.9 TB'), findsOneWidget, reason: 'all that is free and what it keeps there, the 20 GB it keeps');
    String sizeOf(String key) => tester.widget<Text>(find.byKey(ValueKey('host-share-size-$key'))).data!;
    // Everyone 2, three circles 1 each: 6 TB in fifths.
    expect(sizeOf('public'), '{used} of {share}'.tf({'used': '0 B', 'share': '2.4 TB'}));
    expect(sizeOf('b'), contains('1.2 TB'));
    expect(host.rooms, isEmpty, reason: 'a dashboard alone: the pane gives the circles\' rooms');
  });

  testWidgets('a relay on another device: paired by its code, then the same dashboard over the link', (tester) async {
    final h = await SpaceHarness.load(tester);
    final kept = <String, String>{};
    final relays = RemoteRelays(read: (k) => kept[k] ?? '', write: (k, v) => kept[k] = v)..link = null;
    expect(await tester.runAsync(() => relays.pair('ABCD-1234')), 'This build can\'t pair with a relay on another device yet.');
    final link = _Link();
    relays.link = link;
    await h.shoot(tester, _page(RemoteRelaysSection(relays: relays, circles: () => _circles)), 'host-other-devices', size: const Size(412, 600), dir: _dir);
    await tester.tap(find.byKey(const ValueKey('host-manage-other')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await h.again(tester, 'host-remote-pair', dir: _dir);
    await tester.enterText(find.byKey(const ValueKey('host-pair-code')), 'WRONG');
    await tester.tap(find.byKey(const ValueKey('host-pair')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(find.text('That code isn\'t one your relay printed.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('host-pair-code')), 'ABCD-1234');
    await tester.tap(find.byKey(const ValueKey('host-pair')));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(relays.all.single.label, 'Home server');
    expect(find.byKey(const ValueKey('host-dashboard')), findsOneWidget);
    expect(link.asked, containsAll(['stats', 'get-limits']));
    expect(find.byKey(const ValueKey('host-wizard-pass')), findsNothing);
    await h.again(tester, 'host-remote-dashboard', dir: _dir);
    // Paused from here: asked of the relay.
    await tester.tap(find.byKey(const ValueKey('host-pause')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(link.asked, contains('pause'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Uplink Relay from Settings › Host Relay: downloaded where it isn\'t installed, then the relay moved to it and back', (tester) async {
    final h = await SpaceHarness.load(tester);
    final host = _Shared();
    var installed = false, opened = 0;
    final links = <String>[];
    Widget section() => _page(UplinkRelaySection(host: host, installed: () => installed, open: () async => opened++, openLink: (u) async {
      links.add(u);
      return true;
    }));
    await h.shoot(tester, section(), 'host-uplink-relay-download', size: const Size(412, 420), dir: _dir);
    // Uplink Relay is a Mac's app: anywhere else, Linux in CI (tool/ci/messaging-tests.yml), the section says it isn't
    // out there yet and offers a server alone, whatever is installed.
    if (!Platform.isMacOS) {
      expect(find.text('Uplink Relay isn\'t out for this computer yet. On a computer that stays on, run the server program instead.'), findsOneWidget);
      for (final mac in ['uplink-relay-download', 'uplink-relay-move', 'uplink-relay-runs']) {
        expect(find.byKey(ValueKey(mac)), findsNothing, reason: mac);
      }
      await tester.tap(find.byKey(const ValueKey('uplink-relay-server')));
      expect(links, [uplinkRelayServerDocs]);
      await tester.pumpWidget(const SizedBox());
      return;
    }
    await tester.tap(find.byKey(const ValueKey('uplink-relay-download')));
    await tester.tap(find.byKey(const ValueKey('uplink-relay-server')));
    expect(links, [uplinkRelayDownload, uplinkRelayServerDocs]);
    expect(find.byKey(const ValueKey('uplink-relay-move')), findsNothing);

    installed = true;
    await tester.pumpWidget(const SizedBox());
    await h.shoot(tester, section(), 'host-uplink-relay-move', size: const Size(412, 420), dir: _dir);
    await tester.tap(find.byKey(const ValueKey('uplink-relay-move')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect([host.moves, opened], [[true], 1], reason: 'handed over, then Uplink Relay opened to take it');
    await h.again(tester, 'host-uplink-relay-runs', dir: _dir);
    expect(find.byKey(const ValueKey('uplink-relay-runs')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('uplink-relay-back')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(host.moves, [true, false]);
    expect(find.byKey(const ValueKey('uplink-relay-move')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in Arabic, drawn right to left: the wizard\'s storage and the dashboard', (tester) async {
    final h = await SpaceHarness.load(tester);
    final en = l10n.readArb(File('assets/l10n/app_en.arb')), ar = l10n.readArb(File('assets/l10n/app_ar.arb'));
    Words.instance.setForTest('ar', {for (final e in en.entries) e.value: ar[e.key] ?? e.value});
    Widget rtl(Widget w) => Directionality(textDirection: TextDirection.rtl, child: w);
    await h.shoot(tester, rtl(_page(HostRelayWizard(host: _Host(), circles: _circles, step: 1))), 'host-wizard-1-ar', dir: _dir);
    await h.shoot(tester, rtl(_page(HostRelayDashboard(host: _running(), circles: _circles, now: () => _at, reach: false))), 'host-dashboard-ar', size: const Size(412, 2600), dir: _dir);
    expect(find.text('Storage'), findsNothing, reason: 'its words are Arabic');
  });
}

/// Stage 6's link as a test has it: a relay on a home server, paired by ABCD-1234.
class _Link implements RelayManageLink {
  final asked = <String>[];
  var limits = const HostLimits(disk: 6000 * _gb, month: 0, public: true);
  bool on = true;

  @override
  Future<({String relay, String label})> pair(String code) async {
    if (code != 'ABCD-1234') throw const RelayManageError('That code isn\'t one your relay printed.');
    return (relay: 'f00dfeed' * 4, label: 'Home server');
  }

  @override
  Future<Map<String, Object?>> manage(String relay, String op, [Map<String, Object?> body = const {}, String via = '']) async {
    asked.add(op);
    switch (op) {
      case 'get-limits':
        return {'limits': limits.toJson()};
      case 'set-limits':
        limits = HostLimits.fromJson(body['limits'])!;
        return {};
      case 'pause' || 'resume':
        on = op == 'resume';
        return {};
      default:
        return {
          'on': on,
          'state': on ? 'up' : 'off',
          'since': _at.subtract(const Duration(days: 12)).millisecondsSinceEpoch,
          'via': 'stays',
          'stats': _stats().toJson(),
          'activity': [RelayActivity(_at.subtract(const Duration(days: 12)), RelayEvent.started).toJson()],
          'drive': {'mount': '/srv', 'total': 8000 * _gb, 'free': 7900 * _gb},
        };
    }
  }
}
