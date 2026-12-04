import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart';

import 'support/space_call_harness.dart';

/// One message pinned over a space's messages by its owner or an admin (GMFB-134; Matt: "Allow pinning a message in a
/// space to the top of the messages container so the message stays visible and doesnt get lost in history"): the
/// message's menu pins it, a bar over the chat shows who wrote it and its words, and the bar's cross unpins it.
void main() {
  testWidgets('the owner pins a message from its menu; the bar over the chat shows it; its cross unpins it', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room();
    await h.shoot(tester, HangoutChat(room: room), 'space-pin-none', size: SpaceHarness.phone);
    expect(find.byKey(const ValueKey('space-pinned')), findsNothing);
    await tester.longPress(find.text('Bring snacks 🍿'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.text('Pin to top'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(room.pinned, '2');
    expect(find.byKey(const ValueKey('space-pinned')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('space-pinned-words'))).data, 'Bring snacks 🍿');
    expect(find.text('Pinned · Maya Chen'), findsOneWidget);
    await h.shoot(tester, HangoutChat(room: room), 'space-pin-bar', size: SpaceHarness.phone);
    // Its menu now says Unpin.
    await tester.longPress(find.text('Bring snacks 🍿').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Unpin'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey('space-unpin')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(room.pinned, isNull);
    expect(find.byKey(const ValueKey('space-pinned')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
