import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/swipe_back.dart';

/// A page over the list, pulled right, goes back to the list (GMFB-79).
void main() {
  Future<NavigatorState> open(WidgetTester tester, {bool swipeable = true, bool holds = false}) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      home: Navigator(
        key: nav,
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('list'))),
      ),
    ));
    nav.currentState!.push(SwipeBackRoute<void>(
      swipeable: (_) => swipeable,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => PopScope(canPop: !holds, child: const ColoredBox(color: Colors.white, child: SizedBox.expand(child: Text('channel')))),
      transitionsBuilder: (_, a, _, child) => SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(a), child: child),
    ));
    await tester.pumpAndSettle();
    return nav.currentState!;
  }

  bool onChannel(WidgetTester tester) => find.text('channel').evaluate().isNotEmpty;

  testWidgets('pulled past halfway, the page goes', (tester) async {
    await open(tester);
    await tester.timedDrag(find.text('channel'), const Offset(500, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(onChannel(tester), isFalse);
    expect(find.text('list'), findsOneWidget);
  });

  testWidgets('a short pull settles back', (tester) async {
    final nav = await open(tester);
    await tester.timedDrag(find.text('channel'), const Offset(120, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(onChannel(tester), isTrue);
    expect(nav.userGestureInProgress, isFalse);
  });

  testWidgets('a short flick goes', (tester) async {
    await open(tester);
    await tester.fling(find.text('channel'), const Offset(150, 0), 1500);
    await tester.pumpAndSettle();
    expect(onChannel(tester), isFalse);
  });

  testWidgets('beside the list the page stays', (tester) async {
    await open(tester, swipeable: false);
    await tester.timedDrag(find.text('channel'), const Offset(500, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(onChannel(tester), isTrue);
  });

  testWidgets('a page that holds back stays', (tester) async {
    await open(tester, holds: true);
    await tester.timedDrag(find.text('channel'), const Offset(500, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(onChannel(tester), isTrue);
  });

  testWidgets('a mouse drag does not', (tester) async {
    await open(tester);
    final mouse = await tester.startGesture(tester.getCenter(find.text('channel')), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 10; i++) {
      await mouse.moveBy(const Offset(50, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await mouse.up();
    await tester.pumpAndSettle();
    expect(onChannel(tester), isTrue);
  });
}
