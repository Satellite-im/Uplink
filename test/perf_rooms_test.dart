import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys;
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner, RoomEvent;
import 'package:ghost_messaging/ui/circles/circle_list.dart' show CircleList;
import 'package:ghost_messaging/ui/circles/members_drawer.dart' show CircleMembersList;
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/nav_rail.dart' show NavRail;
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/list_harness.dart';

/// What a message in a circle's space draws again, in the app's own window (docs/performance-audit-2.md, finding 2).

/// A relay of one process: what one says, everyone else in the room hears.
class _Hub {
  final Map<String, Map<String, _Route>> rooms = {};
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
    final r = hub.rooms[room] ??= {}, others = r.keys.toList();
    r[me] = this;
    for (final o in [...r.values]) {
      if (o != this) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
    }
    return others;
  }

  @override
  void leave(String room) {
    if (hub.rooms[room]?.remove(me) == null) return;
    for (final o in [...hub.rooms[room]!.values]) {
      scheduleMicrotask(() => o._events.add(RoomEvent(room, went: me)));
    }
  }

  @override
  void send(String room, Uint8List bytes) {
    for (final o in [...?hub.rooms[room]?.values]) {
      if (o != this) scheduleMicrotask(() => o._packets.add((room: room, from: me, bytes: bytes)));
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

Circle _circle(String digit, String name, List<String> spaces) => Circle(
      seed: digit * 64,
      owner: '',
      manifest: CircleManifest(owner: '', version: 1, name: name, hue: 'indigo', icon: 'sparkles', spaces: [
        for (final (i, s) in spaces.indexed) CircleSpace(seed: '$digit${'abcdef'[i]}' * 32, name: s, kind: SpaceKind.text, order: i),
      ]),
    );

/// What was built while [during] ran: how many widgets, and under which part of the window.
Future<Map<String, int>> _built(WidgetTester tester, Future<void> Function() during) async {
  const parts = {
    'CircleMembersList', 'NavRail', 'ConversationsScreen', 'CircleScreen', 'SpaceComposer', 'HangoutChat', 'HangoutScreen', 'ProfilePanel', 'TypingLine', 'WindowTitle', 'AppShell', //
  };
  final out = <String, int>{};
  debugOnRebuildDirtyWidget = (e, once) {
    var part = parts.contains('${e.widget.runtimeType}') ? '${e.widget.runtimeType}' : '';
    if (part.isEmpty) {
      e.visitAncestorElements((a) {
        final n = '${a.widget.runtimeType}';
        if (!parts.contains(n)) return true;
        part = n;
        return false;
      });
    }
    out[part] = (out[part] ?? 0) + 1;
  };
  try {
    await during();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return out;
}

/// The app's own window with three circles, one of them a busy one whose first space twelve people have said sixty
/// things in, open beside its circle's list and members where [inSpace], else on Home.
Future<({HangoutRoom room, List<HangoutRoom> people, Circle busy})> _window(WidgetTester tester, {required bool inSpace}) async {
  ListPhone([for (var i = 1; i < 9; i++) ListPhone.conversation(i, '+1555123000$i', 'See you at $i', name: 'Friend $i')]).install();
  final hub = _Hub();
  final busy = _circle('7', 'Night Owls', ['General', 'Lounge', 'Games', 'Music', 'Pets']);
  Circles.instance.join(busy);
  Circles.instance.join(_circle('8', 'Book Club', ['General', 'Reads']));
  Circles.instance.join(_circle('9', 'Runners', ['General']));
  final me = NetKeys.generate();
  Voice.instance.testRoute = _Route(hub, me.id);
  final general = busy.channels.first;
  final people = <HangoutRoom>[];
  for (var i = 0; i < 12; i++) {
    final k = NetKeys.generate();
    people.add(HangoutRoom(channel: general, route: _Route(hub, k.id), name: 'Person $i', signer: KeysSigner(k), store: MemoryHangoutStore()));
  }
  addTearDown(() async {
    for (final p in people) {
      await p.close();
    }
    for (final c in busy.channels) {
      await Voice.instance.heldHangout(c)?.close();
    }
    Voice.instance.clearHangouts();
    Voice.instance.testRoute = null;
    await Circles.instance.clear();
  });
  final sheet = await loadSheet(tester);
  await pumpScreen(tester, sheet, const AppShell(), AppState(), size: const Size(1400, 900), platform: 'desktop');
  final room = Voice.instance.hangoutFor(general)!;
  await tester.runAsync(() async {
    await room.open();
    for (final p in people) {
      await p.open();
    }
    for (var i = 0; i < 60; i++) {
      people[i % 12].send('Message number $i');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  if (inSpace) AppShellState.live!.openCircle(busy);
  await settle(tester);
  await settle(tester);
  expect(room.messages, hasLength(60));
  expect(find.byType(HangoutChat), inSpace ? findsOneWidget : findsNothing);
  expect(find.byType(CircleMembersList), inSpace ? findsOneWidget : findsNothing);
  return (room: room, people: people, busy: busy);
}

/// [what] done by someone else, and the frames after it.
Future<void> _does(WidgetTester tester, void Function() what) async {
  await tester.runAsync(() async {
    what();
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  for (var f = 0; f < 12; f++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await loader.load();
  });

  // Before 2026-12-12 a message drew 4,701 widgets again in the space and 742 on Home.
  for (final inSpace in [true, false]) {
    testWidgets('a message draws again only what it changes, ${inSpace ? 'in its space' : 'on Home'}', (tester) async {
      final w = await _window(tester, inSpace: inSpace);
      const said = 10;
      final quiet = await _built(tester, () => settle(tester));
      final built = await _built(tester, () async {
        for (var i = 0; i < said; i++) {
          await _does(tester, () => w.people[i % 12].send('Word $i'));
        }
      });
      expect(w.room.messages, hasLength(60 + said));
      final each = {for (final e in built.entries) e.key: (e.value / said).round()};
      int of(String part) => each[part] ?? 0;
      final why = 'for each message: $each; with none: $quiet';
      expect(quiet.values.fold(0, (a, b) => a + b), lessThan(20), reason: why);
      // Who is here, the rest of the window and the box to write in have nothing to do with it.
      for (final part in ['CircleMembersList', 'AppShell', 'CircleScreen', 'HangoutScreen', 'SpaceComposer', 'ProfilePanel']) {
        expect(of(part), 0, reason: '$part, $why');
      }
      expect(of('ConversationsScreen'), lessThan(20), reason: why);
      // The circle's own ring, for its count, and no other: none where the space is being read.
      expect(of('NavRail'), inSpace ? 0 : lessThan(60), reason: why);
      // Its space's row in the circle's list, for the last line.
      expect(of('WindowTitle'), inSpace ? lessThan(120) : 0, reason: why);
      // The message, and the one before it.
      expect(of('HangoutChat'), inSpace ? lessThan(260) : 0, reason: why);
      expect(each.values.fold(0, (a, b) => a + b), lessThan(inSpace ? 400 : 80), reason: why);
    });
  }

  testWidgets('and what it does change is drawn: words, an edit, a reaction, a thread, a deletion, the counts', (tester) async {
    final w = await _window(tester, inSpace: true);
    final a = w.people[3], b = w.people[4];
    Finder inChat(String words) => find.descendant(of: find.byType(HangoutChat), matching: find.textContaining(words, findRichText: true));
    Finder inList(String words) => find.descendant(of: find.byType(CircleList), matching: find.textContaining(words, findRichText: true));
    late HangoutMessage said;
    await _does(tester, () {
      a.send('Who has the keys?');
      said = a.messages.last;
    });
    expect(inChat('Who has the keys?'), findsOneWidget);
    expect(inList('Person 3: Who has the keys?'), findsOneWidget);
    await _does(tester, () => b.react(b.messages.last, '🔑'));
    expect(inChat('🔑'), findsOneWidget);
    await _does(tester, () => a.edit(a.messages.last, 'Who took the keys?'));
    expect(inChat('Who has the keys?'), findsNothing);
    expect(inChat('Who took the keys?'), findsOneWidget);
    expect(inList('Person 3: Who took the keys?'), findsOneWidget);
    await _does(tester, () => b.send('I did', thread: said.id));
    expect(inChat('1 reply'), findsOneWidget);
    await _does(tester, () => b.send('Sorry', thread: said.id));
    expect(inChat('2 replies'), findsOneWidget);
    expect(inChat('Sorry'), findsOneWidget);
    await _does(tester, () => a.delete(a.messages.firstWhere((m) => m.id == said.id)));
    expect(inChat('Who took the keys?'), findsNothing);
    expect(inList('Who took the keys?'), findsNothing);
    // The message over it is the newest again.
    expect(inList('Message number 59'), findsOneWidget);
    expect(Circles.instance.unread(w.busy), 0);
  });

  testWidgets('on Home the circle\'s ring counts what is said in it', (tester) async {
    final w = await _window(tester, inSpace: false);
    Finder onRail(String words) => find.descendant(of: find.byType(NavRail), matching: find.text(words));
    expect(Circles.instance.unread(w.busy), 60);
    expect(onRail('60'), findsOneWidget);
    await _does(tester, () => w.people.first.send('One more'));
    expect(onRail('61'), findsOneWidget);
    expect(onRail('60'), findsNothing);
    await _does(tester, () => Circles.instance.markRead(w.busy));
    expect(onRail('61'), findsNothing);
  });

  test('a room\'s shape is told of its people and its settings, and of nobody else\'s words', () async {
    final hub = _Hub();
    final channel = _circle('6', 'Owls', ['General']).channels.first;
    HangoutRoom person(String name) {
      final k = NetKeys.generate();
      return HangoutRoom(channel: channel, route: _Route(hub, k.id), name: name, signer: KeysSigner(k), store: MemoryHangoutStore());
    }

    final me = person('Me'), maya = person('Maya'), ines = person('Ines');
    addTearDown(() async {
      for (final r in [me, maya, ines]) {
        await r.close();
      }
    });
    var all = 0, shape = 0;
    me.addListener(() => all++);
    me.shape.addListener(() => shape++);
    Future<({int all, int shape})> told(void Function() what) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final was = (all: all, shape: shape);
      what();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return (all: all - was.all, shape: shape - was.shape);
    }

    await me.open();
    await maya.open();
    expect((await told(() => unawaited(ines.open()))).shape, greaterThan(0), reason: 'someone came');
    expect((await told(() => maya.send('Hello'))).shape, greaterThan(0), reason: 'the first thing Maya says here');
    for (final (what, does) in [
      ('a message', () => maya.send('And again')),
      ('an edit', () => maya.edit(maya.messages.last, 'And once more')),
      ('a reaction', () => ines.react(ines.messages.last, '👋')),
      ('a deletion', () => maya.delete(maya.messages.last)),
    ]) {
      final n = await told(does);
      expect(n.all, greaterThan(0), reason: what);
      expect(n.shape, 0, reason: what);
    }
    expect((await told(() => me.send('Mine'))).shape, greaterThan(0), reason: 'this person\'s own, for slow mode\'s wait');
    expect((await told(() => unawaited(ines.close()))).shape, greaterThan(0), reason: 'someone left');
  });
}
