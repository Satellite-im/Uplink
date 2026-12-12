// How much work the app does for the things people do most, counted, for tool/ci/messaging-builds.yml to follow from
// one release to the next:
//
//     SPEED_OUT=speed.json flutter test --enable-vmservice tool/ci/builds/speed_test.dart
//
// The computer's whole window (AppShell) is drawn at a fixed size with a made-up circle of two dozen people in it, and
// each step counts the widgets built for the first time, the widgets built again and the render objects painted; then
// the app is gone round ten times, and what that left in memory is counted too. Counts, never times: a shared runner's times say more of its neighbours than of the app, and a
// count is the same on every machine. docs/performance-audit-2.md is where these steps come from: its findings 2
// (a message rebuilds the window) and 5 (opening things rebuilds three times what it builds) are still open, so their
// counts are here to fall, and anything here that rises by itself is what this is for.
//
// Nothing is reached: the people talk over a route made here. Not in test/, because it passes whatever the counts are:
// tool/ci/builds/report.py compares them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys;
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner, RoomEvent;
import 'package:ghost_messaging/net/net.dart' show Net;
import 'package:ghost_messaging/ui/composer_box.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:ghost_messaging/wallet/chains.dart' show OwnChain;

import '../../../test/support/list_harness.dart';
import '../../perf/probe.dart';

/// Fewer than a device keeps of a space (lib/voice/hangout.dart, keepFew), so each one that arrives makes the list longer.
const _history = 200, _people = 24, _chats = 60, _burst = 10;

/// What was built and painted since [reset], by type. The framework tells of both inside asserts, so a debug build's
/// (a test's) alone; perf_app_test counts the real app the same way.
class _Counts {
  final built = <String, int>{}, again = <String, int>{}, painted = <String, int>{};
  final _seen = Expando<bool>();

  void on() {
    debugOnRebuildDirtyWidget = (e, _) {
      final type = '${e.widget.runtimeType}';
      final into = _seen[e] == null ? built : again;
      _seen[e] = true;
      into[type] = (into[type] ?? 0) + 1;
    };
    debugOnProfilePaint = (o) => painted['${o.runtimeType}'] = (painted['${o.runtimeType}'] ?? 0) + 1;
    reset();
  }

  void off() {
    debugOnRebuildDirtyWidget = null;
    debugOnProfilePaint = null;
  }

  void reset() {
    built.clear();
    again.clear();
    painted.clear();
  }

  static int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

  Map<String, Object> said() => {
        'built': _sum(built),
        'rebuilt': _sum(again),
        'painted': _sum(painted),
        // The commonest, so a rise says what rose.
        'most rebuilt': {for (final e in (again.entries.toList()..sort((a, b) => b.value != a.value ? b.value - a.value : a.key.compareTo(b.key))).take(12)) e.key: e.value},
      };
}

/// The relay's rooms, held here: what one person sends, everyone else in the room hears.
class _Hub {
  final rooms = <String, Set<_Route>>{};
}

class _Route implements VoiceRoute {
  _Route(this.hub, this.me);
  final _Hub hub;
  @override
  final String me;
  final _events = StreamController<RoomEvent>.broadcast(sync: true);
  final _packets = StreamController<({String room, String from, Uint8List bytes})>.broadcast(sync: true);
  @override
  Future<List<String>> join(String room, String token) async {
    final there = hub.rooms[room] ??= {};
    final others = [for (final r in there) r.me];
    for (final r in [...there]) {
      r._events.add(RoomEvent(room, came: me));
    }
    there.add(this);
    return others;
  }

  @override
  void leave(String room) => hub.rooms[room]?.remove(this);
  @override
  void send(String room, Uint8List bytes) {
    for (final r in [...?hub.rooms[room]]) {
      if (r != this) r._packets.add((room: room, from: me, bytes: bytes));
    }
  }

  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => _events.stream;
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => _packets.stream;
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

final _circle = Circle(
  seed: '7' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '7a' * 32, name: 'Welcome', kind: SpaceKind.text),
    CircleSpace(seed: '7b' * 32, name: 'General', kind: SpaceKind.text, order: 1),
    for (var i = 2; i < 10; i++) CircleSpace(seed: '7$i' * 32, name: 'Room $i', kind: i.isEven ? SpaceKind.text : SpaceKind.voice, order: i),
  ]),
);

VoiceChannel _space(String name) => _circle.channels.firstWhere((c) => c.name == name);

void main() {
  testWidgets('what the window does, counted', (tester) async {
    Net.debugDirectByDefault = false;
    OwnChain.names = null;
    final phone = ListPhone([
      for (var i = 0; i < _chats; i++) ListPhone.conversation(i + 1, '+1555010${i.toString().padLeft(4, '0')}', 'Message number $i, about nothing much', name: 'Person $i', minutes: i * 7 + 1, unread: i % 9 == 0),
    ])
      ..install();
    expect(phone.conversations, hasLength(_chats));
    for (final name in ['ghost/voicefx', 'ghost/sound']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
    }

    // The people, and what General holds of what they said.
    final hub = _Hub();
    final me = NetKeys.generate();
    final others = [for (var i = 0; i < _people; i++) NetKeys.generate()];
    final app = AppState();
    final general = _space('General');
    final start = DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    app.keep(
      'hangout_${general.chatRoom}_m',
      jsonEncode([
        for (var i = 0; i < _history; i++)
          HangoutMessage(id: i.toRadixString(16).padLeft(16, '0'), from: others[i % _people].id, name: 'Person ${i % _people}', text: 'Line $i of a conversation that went on for a while, as they do.', at: start + i * 60000).toStored(),
      ]),
    );
    Circles.instance.signerOverride = KeysSigner(me);
    Circles.instance.join(_circle);
    Voice.instance
      ..testApp = app
      ..testRoute = _Route(hub, me.id);

    final counts = _Counts();
    final said = <String, Map<String, Object>>{};
    Future<void> step(String name, FutureOr<void> Function() work) async {
      await settle(tester);
      counts.reset();
      await work();
      said[name] = counts.said();
      // Said as it goes: where this stops, the log says after what.
      stderr.writeln('$name: ${said[name]}');
    }

    Map<String, int> tree() {
      var elements = 0, renders = 0;
      void visit(Element e) {
        elements++;
        if (e is RenderObjectElement) renders++;
        e.visitChildren(visit);
      }

      tester.binding.rootElement!.visitChildren(visit);
      return {'elements': elements, 'render objects': renders};
    }

    final sheet = await loadSheet(tester);
    counts.on();
    try {
      await step('Open the window, $_chats conversations', () => pumpScreen(tester, sheet, const AppShell(), app, size: const Size(1280, 800), platform: 'desktop'));
      final home = tree();
      final shell = AppShellState.live!;

      // In every space's room from the start, as the running app is (Voice._listenAll): a message is heard, and what it
      // changes drawn, whether or not its space is on the screen.
      unawaited(Voice.instance.hold(general));
      await settle(tester);
      await step('Open a circle', () async {
        shell.openCircle(_circle);
        await settle(tester);
      });
      Future<void> openGeneral() async {
        await tester.tap(find.byKey(ValueKey('circle-space-${general.seed}')));
        await settle(tester);
      }

      await step('Open a space, $_history messages', openGeneral);

      // Everyone there, as a room in use has them: said once, before anything is counted.
      final rooms = [
        for (var i = 0; i < _people; i++) HangoutRoom(channel: general, route: _Route(hub, others[i].id), name: 'Person $i', signer: KeysSigner(others[i])),
      ];
      for (final r in rooms) {
        await r.open();
      }
      await settle(tester);
      Future<void> talk() async {
        for (var i = 0; i < _burst; i++) {
          expect(rooms[i].send('A new line, number $i'), isTrue);
          // A message to itself: heard, then drawn, then whatever it set moving.
          for (var f = 0; f < 8; f++) {
            await tester.pump(const Duration(milliseconds: 50));
          }
        }
      }

      final held = Voice.instance.heldHangout(general)!;
      final had = held.messages.length;
      await step('$_burst messages arrive in the open space', talk);
      expect(held.messages.length, had + _burst, reason: 'every message was heard, or the count is of nothing');

      await step('Type 20 letters', () async {
        final box = find.descendant(of: find.byType(ComposerBox), matching: find.byType(EditableText));
        await tester.showKeyboard(box);
        for (var i = 1; i <= 20; i++) {
          final words = 'abcdefghijklmnopqrst'.substring(0, i);
          tester.testTextInput.updateEditingValue(TextEditingValue(text: words, selection: TextSelection.collapsed(offset: i)));
          await tester.pump(const Duration(milliseconds: 50));
        }
        tester.testTextInput.updateEditingValue(TextEditingValue.empty);
        await tester.pump();
      });

      await step('The open space, left alone for 10 seconds', () async {
        for (var f = 0; f < 100; f++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      said['The open space, left alone for 10 seconds']!['animations running'] = SchedulerBinding.instance.transientCallbackCount;

      await step('Go home', () async {
        shell.goHome();
        await settle(tester);
      });
      await step('$_burst messages arrive, home on screen', talk);
      expect(held.messages.length, had + 2 * _burst, reason: 'heard with home on the screen');
      await step('Open Settings', () async {
        shell.settings();
        await settle(tester);
      });

      // Round and back: what a visit leaves behind. The first goes uncounted, since it makes what is kept on purpose.
      // The VM is asked over its own web socket, which a widget test's stand-in for the network would refuse. What it
      // says is left is not a leak by itself: a test build's engine and its debugging records keep pages the real app
      // lets go (docs/performance-audit-2.md found none left in it), as many every time. A page the app itself begins to
      // hold on to comes on top of those.
      Future<Map<String, (int, int)>> alive() async =>
          await tester.runAsync(() async {
            final overrides = HttpOverrides.current;
            HttpOverrides.global = null;
            try {
              final probe = await PerfProbe.start().timeout(const Duration(seconds: 30));
              final all = await probe?.instances().timeout(const Duration(seconds: 60));
              await probe?.stop();
              return all ?? const <String, (int, int)>{};
            } on TimeoutException {
              stderr.writeln('what is in memory: the VM did not say in time');
              return const <String, (int, int)>{};
            } finally {
              HttpOverrides.global = overrides;
            }
          }) ??
          const {};
      Future<void> round() async {
        shell.goHome();
        await settle(tester);
        shell.openCircle(_circle);
        await settle(tester);
        await openGeneral();
        shell.settings();
        await settle(tester);
        stderr.writeln('once round');
      }

      await round();
      final before = await alive();
      for (var i = 0; i < 10; i++) {
        await round();
      }
      final after = await alive();
      shell.goHome();
      await settle(tester);
      final left = tree();
      bool ours(String name) => name.contains('(package:ghost_messaging/') || name.contains('(package:glacier/') || name.contains('(package:uplink_');
      int own(Map<String, (int, int)> m) => m.entries.where((e) => ours(e.key)).fold(0, (a, e) => a + e.value.$1);
      int bytes(Map<String, (int, int)> m) => m.values.fold(0, (a, v) => a + v.$2);
      said['Go round the app 10 times'] = {
        'widgets left behind': left['elements']! - home['elements']!,
        if (before.isNotEmpty && after.isNotEmpty) ...{
          'objects of the app\'s own left in memory': own(after) - own(before),
          'MB left in memory': ((bytes(after) - bytes(before)) / 1048576).round(),
          'most left': {
            for (final e in ([for (final e in after.entries) if (ours(e.key)) (e.key, e.value.$1 - (before[e.key]?.$1 ?? 0))]..sort((a, b) => b.$2 != a.$2 ? b.$2 - a.$2 : a.$1.compareTo(b.$1))).take(12)) e.$1: e.$2,
          },
        },
      };
      for (final r in rooms) {
        unawaited(r.close());
      }
    } finally {
      counts.off();
      Voice.instance
        ..testRoute = null
        ..testApp = null
        ..clearHangouts();
      Circles.instance.signerOverride = null;
      // Not waited for: what closing a room waits on is done only as the next frame is.
      unawaited(Circles.instance.clear());
    }

    final out = Platform.environment['SPEED_OUT'];
    final words = const JsonEncoder.withIndent(' ').convert({'steps': said});
    if (out != null) File(out).writeAsStringSync(words);
    // ignore: avoid_print
    print(words);
    // Let what the last page set going end.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, timeout: const Timeout(Duration(minutes: 6)));
}
