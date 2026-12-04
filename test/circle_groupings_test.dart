import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circle.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner;
import 'package:ghost_messaging/ui/circles/circle_list.dart' show CircleSpaceList;
import 'package:ghost_messaging/ui/circles/circle_view.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind;

import 'circle_sample.dart';
import 'support/space_call_harness.dart';

/// Groupings in a circle's list (GMFB-139, Matt: "I'd like to be able to click and drag to reorganize channels and have
/// a right click menu on the sidebar in circles to be able to create headings, also change headings to
/// \"Groupings\""; his answer: groupings can stand empty). lib/circles/circle.dart groupings, lib/circles/circles.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(Circles, Circle Function())> made() async {
    final circles = Circles.forTest(signer: KeysSigner(NetKeys.generate()));
    addTearDown(circles.clear);
    final c = (await circles.make(name: 'Book club'))!;
    return (circles, () => circles.bySeed(c.seed)!);
  }

  List<String> names(Circle c, String? grouping) => [for (final s in c.spaces) if (s.section == grouping) s.name];

  test('a grouping stands empty, keeps its place, and older manifests\' headings still count', () async {
    final (circles, c) = await made();
    await circles.addSpace(c(), 'Lounge', kind: SpaceKind.voice, section: 'Hangout');
    expect(c().groupings, ['Hangout'], reason: 'a heading from a space, as before');
    expect(await circles.addGrouping(c(), 'Events'), isTrue);
    expect(await circles.addGrouping(c(), 'Events'), isFalse, reason: 'one by that name already');
    expect(c().groupings, ['Hangout', 'Events']);
    expect(names(c(), 'Events'), isEmpty);

    // A manifest made by an app that knows nothing of groupings carries them on untouched.
    final next = c().manifest.next(name: 'Book club!');
    expect(next.groupings, ['Hangout', 'Events']);
  });

  test('a space dragged into a grouping, before another or at its end; the grouping it left stays', () async {
    final (circles, c) = await made();
    for (final n in ['A', 'B', 'C']) {
      await circles.addSpace(c(), n, kind: SpaceKind.text);
    }
    await circles.addGrouping(c(), 'Events');
    final a = c().spaces.firstWhere((s) => s.name == 'A').seed, b = c().spaces.firstWhere((s) => s.name == 'B').seed;
    final first = names(c(), null);

    await circles.placeSpace(c(), a, 'Events');
    expect(names(c(), 'Events'), ['A']);
    await circles.placeSpace(c(), b, 'Events', before: a);
    expect(names(c(), 'Events'), ['B', 'A']);
    expect(names(c(), null), [for (final n in first) if (n != 'A' && n != 'B') n]);

    // Out again, to the top of the ungrouped.
    await circles.placeSpace(c(), a, null, before: c().spaces.firstWhere((s) => s.section == null).seed);
    expect(names(c(), null).first, 'A');
    await circles.placeSpace(c(), b, null);
    expect(names(c(), 'Events'), isEmpty);
    expect(c().groupings, ['Events'], reason: 'emptied, it stays');
  });

  test('a grouping moved, renamed with its spaces, and removed with its spaces left ungrouped', () async {
    final (circles, c) = await made();
    await circles.addSpace(c(), 'Lounge', kind: SpaceKind.voice, section: 'Hangout');
    await circles.addGrouping(c(), 'Events');
    await circles.addGrouping(c(), 'Archive');
    await circles.moveGrouping(c(), 'Archive', 0);
    expect(c().groupings, ['Archive', 'Hangout', 'Events']);

    expect(await circles.renameGrouping(c(), 'Hangout', 'Events'), isFalse, reason: 'that name is taken');
    await circles.renameGrouping(c(), 'Hangout', 'Living room');
    expect(c().groupings, ['Archive', 'Living room', 'Events']);
    expect(names(c(), 'Living room'), ['Lounge']);

    await circles.removeGrouping(c(), 'Living room');
    expect(c().groupings, ['Archive', 'Events']);
    expect(names(c(), null), contains('Lounge'));
  });

  group('in the list', () {
    // The sample circle with an empty grouping after its two.
    final m = sampleCircle.manifest;
    final circle = sampleCircle.copyWith(manifest: m.next(extra: m.withGroupings([...m.groupings, 'Events'])));
    String seedOf(String name) => circle.spaces.firstWhere((s) => s.name == name).seed;

    Future<List<String>> drawList(WidgetTester tester, {bool canEdit = true}) async {
      final done = <String>[];
      final v = sampleCircleView(circle: circle, wide: true, canEdit: canEdit);
      final view = CircleView(
        circle: v.circle,
        spaces: v.spaces,
        wide: true,
        canEdit: canEdit,
        onOpen: (s) => done.add('open ${s.name}'),
        onSpaceMenu: (s) => done.add('menu ${s.name}'),
        onNewSpace: ({String? section}) {},
        onSettings: () {},
        onInvite: () {},
        onBack: () {},
        onMenu: () {},
        onPlaceSpace: canEdit ? (seed, grouping, {before}) => done.add('place ${circle.space(seed)!.name} in $grouping before ${before == null ? '-' : circle.space(before)!.name}') : null,
        onMoveGrouping: canEdit ? (name, index) => done.add('move $name to $index') : null,
        onGroupingMenu: canEdit ? (name) => done.add('grouping menu $name') : null,
        onListMenu: canEdit ? () => done.add('list menu') : null,
      );
      final h = await SpaceHarness.load(tester);
      await h.shoot(tester, Align(alignment: Alignment.topLeft, child: SizedBox(width: 320, height: 760, child: CircleSpaceList(view: view))), 'circle-groupings', size: const Size(320, 760));
      return done;
    }

    Future<void> mouseDrag(WidgetTester tester, Finder from, Offset to) async {
      final g = await tester.startGesture(tester.getCenter(from), kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 6; i++) {
        await g.moveTo(Offset.lerp(tester.getCenter(from), to, i / 6)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('an empty grouping is drawn; a space dragged onto its heading goes into it', (tester) async {
      final done = await drawList(tester);
      expect(find.byKey(const ValueKey('circle-grouping-Events')), findsOneWidget, reason: 'with no space in it');
      await mouseDrag(tester, find.byKey(ValueKey('circle-space-${seedOf('Lounge')}')), tester.getCenter(find.byKey(const ValueKey('circle-grouping-Events'))));
      expect(done, ['place Lounge in Events before -']);
    });

    testWidgets('a space dropped on the upper half of another goes before it, on the lower half after it', (tester) async {
      final done = await drawList(tester);
      final movie = tester.getRect(find.byKey(ValueKey('circle-space-${seedOf('Movie night')}')));
      await mouseDrag(tester, find.byKey(ValueKey('circle-space-${seedOf('General')}')), Offset(movie.center.dx, movie.top + 4));
      await mouseDrag(tester, find.byKey(ValueKey('circle-space-${seedOf('General')}')), Offset(movie.center.dx, movie.bottom - 4));
      expect(done, ['place General in Rooms before Movie night', 'place General in Rooms before -']);
    });

    testWidgets('a grouping dragged above another moves there', (tester) async {
      final done = await drawList(tester);
      final rooms = tester.getRect(find.byKey(const ValueKey('circle-grouping-Rooms')));
      await mouseDrag(tester, find.byKey(const ValueKey('circle-grouping-Events')), Offset(rooms.center.dx, rooms.top + 2));
      expect(done, ['move Events to 0']);
    });

    testWidgets('a finger never drags, and a click still opens; the other button opens the menus', (tester) async {
      final done = await drawList(tester);
      final lounge = find.byKey(ValueKey('circle-space-${seedOf('Lounge')}'));
      await tester.dragFrom(tester.getCenter(lounge), const Offset(0, 300));
      await tester.pump(const Duration(milliseconds: 100));
      expect(done.where((d) => d.startsWith('place')), isEmpty);
      await tester.tap(lounge, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(done.last, 'open Lounge');
      await tester.tap(find.byKey(const ValueKey('circle-grouping-Events')), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(done.last, 'grouping menu Events');
      await tester.tapAt(const Offset(160, 740), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(done.last, 'list menu');
      await tester.tap(lounge, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(done.last, 'menu Lounge', reason: 'a space\'s own menu, not the list\'s');
    });

    testWidgets('nothing is dragged by someone who may not arrange the circle', (tester) async {
      final done = await drawList(tester, canEdit: false);
      await mouseDrag(tester, find.byKey(ValueKey('circle-space-${seedOf('Lounge')}')), tester.getCenter(find.byKey(const ValueKey('circle-grouping-Events'))));
      expect(done.where((d) => d.startsWith('place')), isEmpty);
    });
  });
}
