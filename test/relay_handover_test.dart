import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/handover.dart';
import 'package:ghost_messaging/relay_host/hosting.dart';
import 'package:ghost_messaging/relay_host/relay_host_io.dart';
import 'package:ghost_messaging/relay_host/relay_stats.dart';

import 'support/host_support.dart';

/// One relay shared by Uplink and Uplink Relay, the relay with a window of its own (docs/CIRCLE_RELAYS.md, section 7;
/// lib/relay_host/handover.dart): the same key and folder whichever runs it, never both at once, and moving it from one
/// to the other carries its choices and its pass phrase, so nothing changes for its circles.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => HttpOverrides.global = null);

  Directory folder() {
    final d = Directory.systemTemp.createTempSync('relay-handover-');
    addTearDown(() => d.deleteSync(recursive: true));
    return d;
  }

  RelayHandover seat(Directory d, RelaySide side) {
    final s = RelayHandover(folder: () async => d, side: side);
    addTearDown(s.release);
    return s;
  }

  group('the lock and the files', () {
    test('Uplink is home until the person chooses; the choice is when they made it', () async {
      final d = folder();
      final app = seat(d, RelaySide.app), window = seat(d, RelaySide.window);
      expect(await app.home(), RelaySide.app);
      expect(await app.homeAt(), 0);
      await window.setHome(RelaySide.window);
      expect(await app.home(), RelaySide.window);
      expect(await app.homeAt(), greaterThan(0));
    });

    test('one side at a time holds it, and the other knows which', () async {
      final d = folder();
      final app = seat(d, RelaySide.app), window = seat(d, RelaySide.window);
      expect(await window.runner(), isNull);
      expect(await app.take(), isTrue);
      expect(await app.take(), isTrue, reason: 'taken again by its holder');
      expect(await window.take(), isFalse);
      expect(await window.free(), isFalse);
      expect(await window.runner(), RelaySide.app);
      expect(jsonDecode(File('${d.path}/runner.json').readAsStringSync())['pid'], pid);
      await app.release();
      expect(File('${d.path}/runner.json').existsSync(), isFalse);
      expect(await window.free(), isTrue);
      expect(await window.take(), isTrue);
      expect(await app.runner(), RelaySide.window);
    });

    test('only the home side may run it, waiting for the other to let it go', () async {
      final d = folder();
      final app = seat(d, RelaySide.app), window = seat(d, RelaySide.window);
      expect(await window.mayRun(), isFalse, reason: 'Uplink is home');
      expect(await app.mayRun(), isTrue);
      await window.setHome(RelaySide.window);
      expect(await window.mayRun(), isFalse, reason: 'Uplink holds it still');
      final waiting = window.mayRun(wait: const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await app.release();
      expect(await waiting, isTrue);
      expect(window.holding, isTrue);
    });

    test('what is handed over is for the other side only, read once', () async {
      final d = folder();
      final app = seat(d, RelaySide.app), window = seat(d, RelaySide.window);
      await app.give({'relay_host_port': '7790'}, 'a phrase');
      expect(await app.receive(), isNull, reason: 'not handed to itself');
      expect(File('${d.path}/handover.json').existsSync(), isTrue);
      final h = await window.receive();
      expect(h!.from, RelaySide.app);
      expect(h.settings, {'relay_host_port': '7790'});
      expect(h.pass, 'a phrase');
      expect(await window.receive(), isNull);
      expect(File('${d.path}/handover.json').existsSync(), isFalse);
      await window.give(const {}, '');
      expect((await app.receive())!.pass, isNull, reason: 'no phrase is none');
    });

    test('with no folder there is nothing to share: it always runs', () async {
      final none = RelayHandover(folder: () async => null, side: RelaySide.window);
      expect(await none.take(), isTrue);
      expect(await none.free(), isFalse);
      await none.release();
      expect(await none.free(), isTrue);
    });

    test('held by another program, it is let go when that program ends, however it ends', () async {
      final dart = [
        '${File(Platform.resolvedExecutable).parent.parent.parent.parent.path}/dart-sdk/bin/dart',
        '/opt/homebrew/bin/dart',
        '/usr/local/bin/dart',
        '/usr/bin/dart',
      ].where((p) => File(p).existsSync()).firstOrNull;
      if (dart == null) {
        markTestSkipped('no dart to run a second program with');
        return;
      }
      final d = folder();
      final script = File('${d.path}/hold.dart')
        ..writeAsStringSync('''
import 'dart:io';
Future<void> main(List<String> a) async {
  final f = await File(a[0]).open(mode: FileMode.append);
  await f.lock(FileLock.exclusive);
  print('held');
  await stdin.first;
}
''');
      final other = await Process.start(dart, [script.path, '${d.path}/${RelayHandover.lockName}']);
      final said = other.stdout.transform(utf8.decoder).transform(const LineSplitter());
      expect(await said.first.timeout(const Duration(seconds: 60)), 'held');
      final window = seat(d, RelaySide.window);
      expect(await window.take(), isFalse);
      expect(await window.runner(), RelaySide.app, reason: 'no runner.json: the other side, a moment from writing it');
      other.kill(ProcessSignal.sigkill);
      await other.exitCode;
      expect(await window.takeWithin(const Duration(seconds: 5)), isTrue);
    });
  });

  group('the relay moved between Uplink and Uplink Relay', () {
    test('moved to its own window and back: same name, choices and phrase, never both running', () async {
      final d = folder();
      final ka = Kept(), kw = Kept();
      final app = makeHost(ka, folder: d, handover: seat(d, RelaySide.app));
      final window = makeHost(kw, folder: d, handover: seat(d, RelaySide.window));
      addTearDown(app.shutdown);
      addTearDown(window.shutdown);

      await app.setOn(true);
      await app.setPass('the circle phrase');
      ka.choices[RelayHost.viaKey] = 'wss://relay.example.com/hub';
      expect(app.state, HostState.up);
      final name = app.relayId!;

      // Uplink Relay opened before the person moved it: it doesn't take it.
      await window.setOn(true);
      expect(window.state, HostState.off);
      expect(window.handedAway, isTrue);
      expect(app.state, HostState.up);

      // Moved: Uplink sees it at its next look, hands it over and stops; Uplink Relay starts it with the same key.
      await window.handover!.setHome(RelaySide.window);
      await window.startIfOn();
      expect(window.state, HostState.up);
      expect(app.state, HostState.off);
      expect(app.handedAway, isTrue);
      expect(app.on, isTrue, reason: 'Uplink keeps the person\'s choice: it runs it again if moved back');
      expect(window.relayId, name, reason: 'the same key, so the same relay to its circles');
      expect(window.ownPass, 'the circle phrase');
      expect(kw.secrets[RelayHost.passKey], 'the circle phrase');
      expect(kw.choices[RelayHost.viaKey], 'wss://relay.example.com/hub');
      expect(File('${d.path}/handover.json').existsSync(), isFalse);

      // Uplink opened again meanwhile: it leaves it be.
      await app.startIfOn();
      expect(app.state, HostState.off);
      expect(app.handedAway, isTrue);

      // And back, from the window: Uplink Relay lets it go at its next look, and Uplink, open, starts it at its own.
      await window.handover!.setHome(RelaySide.app);
      await waitFor(() => window.state == HostState.off, 'Uplink Relay let it go at its next look');
      expect(window.handedAway, isTrue);
      await waitFor(() => app.state == HostState.up, 'Uplink took it back by itself');
      expect(app.handedAway, isFalse);
      expect(app.relayId, name);
    });

    test('moved from Uplink\'s Settings › Host Relay › Uplink Relay and back; the window lists the circles Uplink named', () async {
      final d = folder();
      final ka = Kept(), kw = Kept();
      final app = makeHost(ka, folder: d, handover: seat(d, RelaySide.app));
      final window = makeHost(kw, folder: d, handover: seat(d, RelaySide.window));
      addTearDown(app.shutdown);
      addTearDown(window.shutdown);
      expect([app.mayHandOver, window.mayHandOver], [true, false], reason: 'only Uplink offers the move');

      await app.setOn(true);
      expect(app.state, HostState.up);
      final name = app.relayId!;
      app.chooseCircle('a' * 64, true, name: 'Book Club');
      // The screens give every circle; only the chosen one is left for the window, and only once as they redraw.
      final circles = [
        HostCircle(room: 'a' * 64, name: 'Book Club', members: 12, owner: 'Maya', rooms: {'a' * 64, 'b' * 64}),
        HostCircle(room: 'c' * 64, name: 'Not offered', members: 3, owner: 'Sam'),
      ];
      app.noteCircles(circles);
      app.noteCircles(circles);
      await waitFor(() => File('${d.path}/circles.json').existsSync(), 'the circles named in the relay\'s folder');
      expect(window.notedCircles(), isEmpty, reason: 'its folder not known yet: never waited for as it draws');
      await waitFor(() => window.notedCircles().isNotEmpty, 'read once its folder is known');
      final listed = window.notedCircles().single;
      expect([listed.room, listed.name, listed.members, listed.owner, listed.rooms], ['a' * 64, 'Book Club', 12, 'Maya', {'a' * 64, 'b' * 64}]);

      // Run it in Uplink Relay: Uplink hands over and stops at once, and Uplink Relay, opened, starts it.
      await app.runIn(uplinkRelay: true);
      expect(app.state, HostState.off);
      expect(app.handedAway, isTrue);
      await window.setOn(true);
      expect(window.state, HostState.up);
      expect(window.relayId, name);

      // Run it in Uplink instead, from Uplink: the window lets it go at its next look, and Uplink takes it.
      await app.runIn(uplinkRelay: false);
      await waitFor(() => window.state == HostState.off, 'Uplink Relay let it go');
      await waitFor(() => app.state == HostState.up, 'Uplink took it back');
      expect(app.handedAway, isFalse);
    });

    test('a side that wasn\'t running it hands its choices over once, and the runner starts again with them', () async {
      final d = folder();
      final ka = Kept(), kw = Kept();
      final app = makeHost(ka, folder: d, handover: seat(d, RelaySide.app));
      final window = makeHost(kw, folder: d, handover: seat(d, RelaySide.window));
      addTearDown(app.shutdown);
      addTearDown(window.shutdown);
      ka.choices[RelayHost.onKey] = 'on';
      ka.secrets[RelayHost.passKey] = 'set in Uplink';

      // Uplink Relay opened for the first time, never having run it, with Uplink home: it hands nothing over.
      await window.startIfOn();
      expect(File('${d.path}/handover.json').existsSync(), isFalse, reason: 'a side that never ran it would reset the other\'s choices');

      // Uplink has run it before (its name kept).
      await app.setOn(true);
      await app.shutdown();
      expect(ka.choices[RelayHost.idKey], isNotEmpty);

      // Moved to the window while Uplink was closed: it starts with no phrase.
      await window.handover!.setHome(RelaySide.window);
      await window.setOn(true);
      expect(window.state, HostState.up);
      expect(window.hasPass, isFalse);

      // Uplink opens, doesn't run it, and hands its choices over; the window takes them at its next look.
      await app.startIfOn();
      expect(app.state, HostState.off);
      expect(ka.choices[RelayHost.givenKey], '${await app.handover!.homeAt()}');
      await waitFor(() => window.state == HostState.up && window.ownPass == 'set in Uplink', 'started again with Uplink\'s phrase');

      // Once for each move: opened again, it hands nothing more over.
      await app.shutdown();
      await app.startIfOn();
      expect(File('${d.path}/handover.json').existsSync(), isFalse);
    });

    test('paused or quit in the window, the lock is let go and Uplink doesn\'t take it while the window is home', () async {
      final d = folder();
      final app = makeHost(Kept(), folder: d, handover: seat(d, RelaySide.app));
      final window = makeHost(Kept(), folder: d, handover: seat(d, RelaySide.window));
      addTearDown(app.shutdown);
      addTearDown(window.shutdown);
      await window.handover!.setHome(RelaySide.window);
      await window.setOn(true);
      expect(window.handover!.holding, isTrue);
      await window.shutdown();
      expect(window.handover!.holding, isFalse);
      expect(await app.handover!.free(), isTrue);
      await app.setOn(true);
      expect(app.state, HostState.off);
      expect(await app.handover!.free(), isTrue);
    });
  });
}
