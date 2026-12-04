import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/ui/circles/circle_screen.dart' show showCircleSpaceMenu;
import 'package:ghost_messaging/ui/common.dart';

import 'circle_sample.dart';
import 'support/space_call_harness.dart';

/// A right click's menu beside the pointer (GMFB-140, Matt: "Move the right click context menus from the drawer to a
/// actual context menu near the mouse when on desktop, also add mark as read to specific spaces in a circle"; right
/// clicks only, his answer). lib/ui/common.dart showChoices, RightClick.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(RightClick.watch);

  /// A page with a box the size of the window that opens a menu by either button; [menu] says which.
  Widget page(void Function(BuildContext context) menu) => Builder(
        builder: (context) => GestureDetector(
          key: const ValueKey('box'),
          behavior: HitTestBehavior.opaque,
          onTap: () => menu(context),
          onSecondaryTap: () => menu(context),
          child: const SizedBox.expand(),
        ),
      );

  final picked = <String>[];
  void menu(BuildContext context) => showChoices(context, title: 'Lounge', choices: [
        Choice('Open', Lucide.messageSquare, () => picked.add('open')),
        Choice('Mark as read', Lucide.checkCheck, () => picked.add('read'), hint: 'Every message in it'),
        Choice('Delete space', Lucide.trash2, () => picked.add('delete'), danger: true),
      ]);

  testWidgets('a right click opens the menu at the pointer; a choice in it does what it says and closes it', (tester) async {
    picked.clear();
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, page(menu), 'context-menu', size: const Size(900, 640));
    await tester.tapAt(const Offset(200, 150), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final card = find.byKey(const ValueKey('choice-menu'));
    expect(card, findsOneWidget);
    final at = tester.getRect(card);
    expect(at.topLeft, const Offset(200, 150), reason: 'its corner at the pointer');
    expect(at.width, lessThan(400), reason: 'a menu, not a sheet across the window');
    await h.again(tester, 'context-menu');
    await tester.tap(find.byKey(const ValueKey('choice-Mark as read')), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    expect(picked, ['read']);
    expect(card, findsNothing);
  });

  testWidgets('near the window\'s corner it opens back from the edge, inside the window', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, page(menu), 'context-menu-corner', size: const Size(900, 640));
    await tester.tapAt(const Offset(890, 630), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final at = tester.getRect(find.byKey(const ValueKey('choice-menu')));
    expect(at.right, lessThanOrEqualTo(890));
    expect(at.bottom, lessThanOrEqualTo(630));
    expect(at.left, greaterThan(0));
  });

  testWidgets('a click with the main button, or a finger, still raises the sheet', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, page(menu), 'context-menu-sheet', size: const Size(900, 640));
    await tester.tapAt(const Offset(200, 150), kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('choice-menu')), findsNothing);
    expect(find.text('Mark as read'), findsOneWidget, reason: 'the sheet, from the foot');
  });

  testWidgets('a circle\'s space has Mark as read in its menu', (tester) async {
    final h = await SpaceHarness.load(tester);
    final view = sampleCircleView();
    await h.shoot(tester, Builder(builder: (context) => GestureDetector(key: const ValueKey('box'), behavior: HitTestBehavior.opaque, onTap: () => showCircleSpaceMenu(context, sampleCircle, view.spaces.first), child: const SizedBox.expand())), 'space-menu');
    await tester.tap(find.byKey(const ValueKey('box')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mark as read'), findsOneWidget);
  });
}
