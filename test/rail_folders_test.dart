import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kLongPressTimeout, kSecondaryButton;
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsAction;
import 'package:flutter/services.dart' show FontLoader, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart' show GlacierContext;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys;
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent, KeysSigner;
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/ui/nav_bar.dart' show NavItem;
import 'package:ghost_messaging/ui/nav_rail.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/rail_order.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind, VoiceRoute;

import 'support/list_harness.dart';

/// The rail in the person's own order, with folders (Matt, 2026-12-10: "Sort circles, slack servers and discord
/// folders. I'd like to be able to tap hold and drag (or click and drag) servers and circles to re organize them in the
/// navigation rail, additionally I'd like to be able to create folders to place them in and out of like discord
/// does").
Circle _circle(String n, String name, String hue) => Circle(
  seed: n * 64,
  owner: '',
  manifest: CircleManifest(
    owner: '',
    version: 1,
    name: name,
    hue: hue,
    icon: 'sparkles',
    spaces: [
      CircleSpace(seed: '${n}a' * 32, name: 'General', kind: SpaceKind.text),
      CircleSpace(seed: '${n}b' * 32, name: 'Lounge', order: 1),
    ],
  ),
);

final _owls = _circle('1', 'Night Owls', 'indigo');
final _alpha = _circle('2', 'Alpha Testers', 'teal');
final _book = _circle('3', 'Book Club', 'coral');

String _k(Circle c) => RailOrder.circleKey(c.seed);
Finder _key(String k) => find.byKey(ValueKey(k));
Finder _entry(Circle c) => _key('rail-entry-${_k(c)}');

/// The circles' order down the rail, as drawn.
List<String> _drawn(WidgetTester tester) {
  final seen = [
    for (final c in [_owls, _alpha, _book])
      if (_key('rail-circle-${c.seed}').evaluate().isNotEmpty) (c.name, tester.getCenter(_key('rail-circle-${c.seed}')).dy),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final s in seen) s.$1];
}

/// [n] unread messages in [c]'s first space.
void _unread(Circle c, int n) {
  final mine = NetKeys.generate();
  final now = DateTime.now().millisecondsSinceEpoch;
  final s = c.channels.first;
  final store = MemoryHangoutStore()
    ..keepRoster(s.chatRoom, Roster.first(s.owner, kind: SpaceKind.text))
    ..keepMessages(s.chatRoom, [for (var i = 0; i < n; i++) HangoutMessage(id: '${c.seed}-$i', from: 'a', name: 'Maya Chen', text: 'Hi', at: now - 60000 + i)]);
  Voice.instance.putHangout(HangoutRoom(channel: s, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: store));
}

Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')
    ..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  late AppState state;
  setUp(() {
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
    state = AppState();
  });
  tearDown(() {
    Circles.instance.clear();
    Voice.instance.clearHangouts();
    Voice.instance.clearRead();
  });

  Future<void> frame(WidgetTester tester, {String platform = 'desktop', bool dark = false, TextDirection? direction}) async {
    for (final c in [_owls, _alpha, _book]) {
      Circles.instance.join(c);
    }
    state.set(NavStyle.pref, NavStyle.rail.name);
    if (dark) state.setTheme('dark');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), state, size: const Size(1000, 760), platform: platform, direction: direction);
  }

  /// Takes [from] with the mouse (or a held finger) and lets go at [to].
  Future<void> drag(WidgetTester tester, Offset from, Offset to, {bool touch = false}) async {
    final g = await tester.startGesture(from, kind: touch ? PointerDeviceKind.touch : PointerDeviceKind.mouse);
    if (touch) await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await g.moveBy(const Offset(0, 12));
    await tester.pump();
    await g.moveTo(to - const Offset(0, 1));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await settle(tester);
  }

  Offset top(WidgetTester tester, Finder f) => tester.getRect(f).topCenter + Offset(0, tester.getSize(f).height * 0.1);
  Offset bottom(WidgetTester tester, Finder f) => tester.getRect(f).topCenter + Offset(0, tester.getSize(f).height * 0.9);

  group('the order itself', () {
    test('a move is kept with the choices, and new things go at the end', () {
      final order = RailOrder(state);
      final present = [_k(_owls), _k(_alpha), _k(_book)];
      expect([for (final s in order.arrange(present)) (s as RailItemSlot).key], present, reason: 'as they come, at first');
      order.place(present, _k(_book), before: _k(_owls));
      final again = RailOrder(state);
      expect([for (final s in again.arrange(present)) (s as RailItemSlot).key], [_k(_book), _k(_owls), _k(_alpha)], reason: 'read back from the choices');
      expect(
        [
          for (final s in again.arrange([...present, 'w:slack:T1'])) (s as RailItemSlot).key,
        ].last,
        'w:slack:T1',
        reason: 'a new one at the end',
      );
    });

    test('dropping one onto another makes a folder; taking one out of a folder of two dissolves it', () {
      final order = RailOrder(state);
      final present = [_k(_owls), _k(_alpha), _k(_book)];
      final id = order.combine(present, _k(_book), _k(_owls))!;
      final slots = order.arrange(present);
      expect(slots.first, isA<RailFolderSlot>());
      expect((slots.first as RailFolderSlot).items, [_k(_owls), _k(_book)]);
      expect((slots[1] as RailItemSlot).key, _k(_alpha));
      order.takeOut(present, _k(_owls));
      expect(order.folder(id), isNull, reason: 'one left is no folder');
      expect([for (final s in order.arrange(present)) (s as RailItemSlot).key], [_k(_book), _k(_owls), _k(_alpha)]);
    });

    test('something not on the rail now keeps its place; a folder with one of its things here is drawn as that one', () {
      final order = RailOrder(state);
      final all = [_k(_owls), 'w:slack:T1', _k(_alpha)];
      order.combine(all, 'w:slack:T1', _k(_owls));
      final now = [_k(_owls), _k(_alpha)];
      expect([for (final s in order.arrange(now)) (s as RailItemSlot).key], now, reason: 'Slack signed out for the moment');
      expect(order.arrange(all).first, isA<RailFolderSlot>(), reason: 'and back again in its folder');
    });
  });

  testWidgets('a circle taken with the mouse and dropped above another stays there, kept with the choices', (tester) async {
    await frame(tester);
    expect(_drawn(tester), ['Night Owls', 'Alpha Testers', 'Book Club']);
    // A click is still a click: no drag for a press that doesn't move.
    await drag(tester, tester.getCenter(_entry(_book)), top(tester, _entry(_owls)));
    expect(_drawn(tester), ['Book Club', 'Night Owls', 'Alpha Testers']);
    expect(state.choice(RailOrder.pref, ''), contains(_book.seed));
    // And below another.
    await drag(tester, tester.getCenter(_entry(_book)), bottom(tester, _entry(_alpha)));
    expect(_drawn(tester), ['Night Owls', 'Alpha Testers', 'Book Club']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a held finger takes one on a phone; held and lifted without moving, it brings up the menu', (tester) async {
    await frame(tester, platform: 'mobile');
    await drag(tester, tester.getCenter(_entry(_alpha)), top(tester, _entry(_owls)), touch: true);
    expect(_drawn(tester), ['Alpha Testers', 'Night Owls', 'Book Club']);
    final g = await tester.startGesture(tester.getCenter(_entry(_book)));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await g.up();
    await settle(tester);
    expect(find.text('Mark as read'), findsOneWidget, reason: 'the circle\'s menu');
  });

  testWidgets('dropped onto another, a folder of the two; opened, its things under it; one taken out, the folder is gone', (tester) async {
    await frame(tester);
    await drag(tester, tester.getCenter(_entry(_book)), tester.getCenter(_entry(_owls)));
    final order = RailOrder.of(state);
    final f = order.folders.single;
    expect(f.items, [_k(_owls), _k(_book)]);
    expect(_key('rail-folder-${f.id}'), findsOneWidget);
    expect(_key('rail-folder-mini-${f.id}-0'), findsOneWidget);
    expect(_key('rail-folder-mini-${f.id}-1'), findsOneWidget);
    expect(_key('rail-circle-${_owls.seed}'), findsNothing, reason: 'closed, only its face of faces');

    await tester.tap(_key('rail-folder-${f.id}'));
    await settle(tester);
    expect(f.open, isTrue);
    expect(_key('rail-folder-column-${f.id}'), findsOneWidget);
    expect(_drawn(tester), ['Night Owls', 'Book Club', 'Alpha Testers']);

    // A third dropped in, onto the folder's head.
    await drag(tester, tester.getCenter(_entry(_alpha)), bottom(tester, _key('rail-entry-${f.id}')));
    expect(f.items, [_k(_alpha), _k(_owls), _k(_book)], reason: 'just under the open head: first in it');

    // Out again, one at a time, onto the plus at the end.
    await drag(tester, tester.getCenter(_entry(_alpha)), tester.getCenter(_key('rail-new')));
    expect(f.items, [_k(_owls), _k(_book)]);
    await drag(tester, tester.getCenter(_entry(_owls)), tester.getCenter(_key('rail-new')));
    expect(order.folders, isEmpty, reason: 'one left: no folder');
    expect(_key('rail-folder-${f.id}'), findsNothing);
    expect(_drawn(tester), ['Book Club', 'Alpha Testers', 'Night Owls']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a closed folder\'s count is the sum of its things\'', (tester) async {
    _unread(_owls, 2);
    _unread(_book, 3);
    await frame(tester);
    final order = RailOrder.of(state);
    order.combine([_k(_owls), _k(_alpha), _k(_book)], _k(_book), _k(_owls));
    await settle(tester);
    final f = order.folders.single;
    expect(find.descendant(of: _key('rail-folder-count-${f.id}'), matching: find.text('5')), findsOneWidget);
    order.toggle(f.id);
    await settle(tester);
    expect(_key('rail-folder-count-${f.id}'), findsNothing, reason: 'open, each wears its own');
    expect(_key('rail-unread-${_owls.seed}'), findsOneWidget);
  });

  testWidgets('a folder\'s menu renames it and gives it a colour; removed, its things stay', (tester) async {
    await frame(tester);
    final order = RailOrder.of(state);
    order.combine([_k(_owls), _k(_alpha), _k(_book)], _k(_alpha), _k(_owls));
    await settle(tester);
    final f = order.folders.single;
    final mouse = await tester.startGesture(tester.getCenter(_key('rail-folder-${f.id}')), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await mouse.up();
    await settle(tester);
    expect(find.text('Rename folder'), findsOneWidget);
    await tester.tap(find.text('Colour'));
    await settle(tester);
    await tester.tap(_key('circle-hue-coral'));
    await settle(tester);
    expect(f.hue, 'coral');
    order.rename(f.id, ' Work ');
    expect(f.name, 'Work');
    expect(RailOrder(state).folders.single.name, 'Work', reason: 'kept');
    order.dissolve(f.id);
    await settle(tester);
    expect(_drawn(tester), ['Night Owls', 'Alpha Testers', 'Book Club']);
  });

  testWidgets('a keyboard and a screen reader move one too', (tester) async {
    final semantics = tester.ensureSemantics();
    // The rail alone: in the whole app a first-run card over the page holds the screen reader there.
    final sheet = await loadSheet(tester);
    await pumpScreen(
      tester,
      sheet,
      Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Builder(
            builder: (context) => SizedBox(
              width: NavRail.width(context.tokens),
              child: NavRail(
                circles: [_owls, _alpha, _book],
                openCircle: null,
                home: const NavItem(id: 'messages', icon: Lucide.plus, label: 'Home'),
                items: const [],
                active: 'messages',
                onSelect: (_) {},
                onCircle: (_) {},
                onCircleMenu: (_) {},
                onAddCircle: () {},
                order: RailOrder.of(state),
              ),
            ),
          ),
          const Expanded(child: SizedBox()),
        ],
      ),
      state,
      size: const Size(1000, 760),
      platform: 'desktop',
    );
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^Alpha Testers')));
    final up = CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: 'Move up'));
    expect(node.getSemanticsData().customSemanticsActionIds, contains(up));
    node.owner!.performAction(node.id, SemanticsAction.customAction, up);
    await settle(tester);
    expect(_drawn(tester), ['Alpha Testers', 'Night Owls', 'Book Club']);
    // Alt and the down arrow move it a place down, once the keyboard's focus is on it, tabbed along the rail to it.
    bool onAlpha() {
      final at = FocusManager.instance.primaryFocus?.context;
      return at != null && find.descendant(of: _key('rail-circle-${_alpha.seed}'), matching: find.byElementPredicate((e) => e == at)).evaluate().isNotEmpty;
    }

    for (var i = 0; i < 12 && !onAlpha(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onAlpha(), isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await settle(tester);
    expect(_drawn(tester), ['Night Owls', 'Alpha Testers', 'Book Club']);
    semantics.dispose();
  });

  // Drawn right to left (ar, fa, he, ur) only up and down count, and the folder's faces read from the right.
  testWidgets('right to left: moved and foldered the same, the faces in a folder from the right', (tester) async {
    await frame(tester, direction: TextDirection.rtl);
    await drag(tester, tester.getCenter(_entry(_book)), top(tester, _entry(_owls)));
    expect(_drawn(tester), ['Book Club', 'Night Owls', 'Alpha Testers']);
    await drag(tester, tester.getCenter(_entry(_alpha)), tester.getCenter(_entry(_owls)));
    final f = RailOrder.of(state).folders.single;
    expect(tester.getCenter(_key('rail-folder-mini-${f.id}-0')).dx, greaterThan(tester.getCenter(_key('rail-folder-mini-${f.id}-1')).dx));
    expect(tester.takeException(), isNull);
  });

  // Pictures of the rail with a folder, closed and open, light and dark.
  for (final dark in [false, true]) {
    for (final open in [false, true]) {
      testWidgets('pictures: a folder ${open ? 'open' : 'closed'} (${dark ? 'dark' : 'light'})', (tester) async {
        _unread(_book, 2);
        await frame(tester, dark: dark);
        final order = RailOrder.of(state);
        final present = [_k(_owls), _k(_alpha), _k(_book)];
        final id = order.combine(present, _k(_book), _k(_owls))!;
        order.recolor(id, 'indigo');
        if (open) order.toggle(id);
        await settle(tester);
        await expectLater(find.byType(NavRail), matchesGoldenFile('shots/rail-folder-${open ? 'open' : 'closed'}-${dark ? 'dark' : 'light'}.png'));
      });
    }
  }
}

class _NoRoute implements VoiceRoute {
  _NoRoute(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}
