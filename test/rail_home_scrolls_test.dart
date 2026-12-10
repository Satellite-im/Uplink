import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart' show GlacierContext;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/ui/nav_bar.dart' show NavItem;
import 'package:ghost_messaging/ui/nav_rail.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind;

import 'support/list_harness.dart';

/// Home, at the rail's head, scrolls with the circles under it, where it had stood still above them (Matt,
/// 2026-12-10: "Scroll the uplink home button in the navigation rail with the rest of the items in the navigation
/// rail").
Circle _circle(int n) => Circle(
  seed: '$n'.padLeft(2, '0') * 32,
  owner: '',
  manifest: CircleManifest(
    owner: '',
    version: 1,
    name: 'Circle $n',
    hue: 'teal',
    icon: 'sparkles',
    spaces: [CircleSpace(seed: '${n}a'.padLeft(4, '0') * 16, name: 'General', kind: SpaceKind.text)],
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState state;
  setUp(() {
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
    state = AppState();
  });
  tearDown(Circles.instance.clear);

  final circles = [for (var i = 1; i <= 14; i++) _circle(i)];
  final home = find.byKey(const ValueKey('rail-home'), skipOffstage: false);
  Finder face(Circle c) => find.byKey(ValueKey('rail-circle-${c.seed}'), skipOffstage: false);

  for (final direction in TextDirection.values) {
    for (final ordered in [false, true]) {
      testWidgets('Home scrolls away with the circles (${ordered ? 'in their own order' : 'as they came'}, ${direction.name})', (tester) async {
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
                    circles: circles,
                    openCircle: null,
                    home: const NavItem(id: 'messages', icon: Lucide.plus, label: 'Home'),
                    items: const [],
                    active: 'messages',
                    onSelect: (_) {},
                    onCircle: (_) {},
                    onCircleMenu: (_) {},
                    onAddCircle: () {},
                    order: ordered ? RailOrder.of(state) : null,
                  ),
                ),
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
          state,
          size: const Size(1000, 420),
          platform: 'desktop',
          direction: direction,
        );
        expect(home, findsOneWidget);
        final rail = find.byType(NavRail);
        // Home at the rail's head and in its middle, the first circle under it.
        expect(tester.getCenter(home).dx, moreOrLessEquals(tester.getCenter(rail).dx, epsilon: 0.5));
        expect(tester.getCenter(home).dy, lessThan(tester.getCenter(face(circles.first)).dy));
        final homeAt = tester.getCenter(home).dy, firstAt = tester.getCenter(face(circles.first)).dy;
        final list = tester.state<ScrollableState>(find.descendant(of: find.byKey(const PageStorageKey('rail-circles')), matching: find.byType(Scrollable)).first);
        list.position.jumpTo(16);
        await tester.pump();
        // Both up by the same: Home is in the list, not over it.
        expect(tester.getCenter(home).dy, moreOrLessEquals(homeAt - 16, epsilon: 0.01));
        expect(tester.getCenter(face(circles.first)).dy, moreOrLessEquals(firstAt - 16, epsilon: 0.01));
        // Scrolled far enough, it is gone off the top, as the circles are.
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pump();
        expect(list.position.maxScrollExtent, greaterThan(200));
        expect(home.hitTestable(), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
