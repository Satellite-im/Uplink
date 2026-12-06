import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/hosting.dart';
import 'package:ghost_messaging/relay_host/relay_host_io.dart';
import 'package:uplink_relay_headless/one_copy.dart';
import 'package:uplink_relay/shell/places.dart';
import 'package:uplink_relay/shell/relay_shell.dart';

/// Uplink Relay's shell (apps/relay/lib/shell): its relay run here or in Uplink as the person chooses, paused and
/// resumed, its choices kept in its own folder, and one copy at a time. The handover itself is
/// test/relay_handover_test.dart's, in the app.

class _Autostart implements Autostart {
  bool on = false;
  @override
  Future<bool> enabled() async => on;
  @override
  Future<void> set(bool v) async => on = v;
}

/// Uplink's relay host, as Uplink makes one, on the same folder.
RelayHost uplinkHost(Directory relay, Map<String, String> kept) => RelayHost(
      read: (k) => kept[k] ?? '',
      write: (k, v) => kept[k] = v,
      secretRead: (n) async => kept['secret:$n'],
      secretKeep: (n, v) async => kept['secret:$n'] = v,
      folder: () async => relay,
      p2p: () => null,
      hubUrl: () => '',
      useRelay: (_) async => null,
      moveBack: (_) async {},
      forgetHub: (_) {},
      passChanged: () {},
      routesDirect: () => false,
      handover: RelayHandover(folder: () async => relay, side: RelaySide.app),
    );

Future<void> waitFor(bool Function() ok, String what, {Duration most = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(most);
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(ok(), isTrue, reason: what);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => HttpOverrides.global = null);

  late Directory root;
  late RelayPlaces places;
  setUp(() {
    root = Directory.systemTemp.createTempSync('uplink-relay-');
    places = RelayPlaces(store: Directory('${root.path}/Ghost Messaging'), own: Directory('${root.path}/Uplink Relay'));
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<RelayShell> open() async {
    final shell = RelayShell(places: places, prefs: await RelayPrefs.open(places.own), autostart: _Autostart());
    addTearDown(shell.stop);
    await shell.start();
    return shell;
  }

  test('the relay\'s folder is Uplink\'s own, and its choices are in a folder of its own', () {
    expect(places.relay.path, '${root.path}/Ghost Messaging/relay');
    final here = RelayPlaces.here();
    expect(here.relay.path, endsWith('${Platform.pathSeparator}relay'));
    expect(here.own.path, isNot(here.store.path));
  });

  test('not running anywhere, run here, paused, resumed, and given back to Uplink', () async {
    final shell = await open();
    expect(shell.state, ShellState.nowhere);
    expect(shell.here, isFalse);

    await shell.moveHere();
    expect(shell.state, ShellState.running);
    expect(shell.here, isTrue);
    expect(File('${places.relay.path}/relay-key.json').existsSync(), isTrue, reason: 'the key is kept in the folder Uplink uses');
    final name = shell.relayId;

    await shell.pause();
    expect(shell.state, ShellState.paused);
    expect(await RelayHandover(folder: () async => places.relay, side: RelaySide.app).free(), isTrue, reason: 'paused, the lock is let go');
    await shell.resume();
    expect(shell.state, ShellState.running);
    expect(shell.relayId, name);

    await shell.moveBack();
    expect(shell.state, ShellState.nowhere, reason: 'Uplink isn\'t open to take it');
    expect(await shell.handover.home(), RelaySide.app);
  });

  test('taken over from Uplink and given back while Uplink is open, with the same name', () async {
    final kept = <String, String>{};
    final uplink = uplinkHost(places.relay, kept);
    addTearDown(uplink.shutdown);
    await uplink.setOn(true);
    await uplink.setPass('our circle');
    final name = uplink.relayId;

    final shell = await open();
    await waitFor(() => shell.state == ShellState.inUplink, 'the window sees Uplink runs it');

    await shell.moveHere();
    expect(shell.state, ShellState.running);
    expect(uplink.state, HostState.off);
    expect(uplink.handedAway, isTrue);
    expect(shell.relayId, name);
    expect(shell.host.ownPass, 'our circle');

    await shell.moveBack();
    await waitFor(() => uplink.state == HostState.up, 'Uplink took it back at its next look');
    await waitFor(() => shell.state == ShellState.inUplink, 'and the window says so');
    expect(uplink.relayId, name);
  });

  test('choosing to start with the computer', () async {
    final shell = await open();
    expect(shell.startsWithComputer, isFalse);
    await shell.setStartsWithComputer(true);
    expect(shell.startsWithComputer, isTrue);
  });

  test('its choices and pass phrase are kept between runs', () async {
    final prefs = await RelayPrefs.open(places.own);
    prefs.write(RelayHost.portKey, '7799');
    await prefs.secretKeep(RelayHost.passKey, 'kept');
    await prefs.flush();
    final again = await RelayPrefs.open(places.own);
    expect(again.read(RelayHost.portKey), '7799');
    expect(await again.secretRead(RelayHost.passKey), 'kept');
    await again.secretKeep(RelayHost.passKey, '');
    await again.flush();
    expect(await (await RelayPrefs.open(places.own)).secretRead(RelayHost.passKey), isNull);
  });

  test('a second copy asks the first to open its window', () async {
    final first = OneCopy(places.own);
    addTearDown(first.release);
    expect(await first.claim(), isTrue);
    var shown = 0;
    first.listen(() => shown++, every: const Duration(milliseconds: 20));
    await OneCopy(places.own).askToShow();
    await waitFor(() => shown == 1, 'the first copy opened its window');
  });
}
