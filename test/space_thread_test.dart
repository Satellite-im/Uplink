import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/snooze.dart';
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/circles/members_drawer.dart' show CircleMembersAside;
import 'package:ghost_messaging/ui/flat_line.dart' show FlatQuote;
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/space_thread.dart';
import 'package:ghost_messaging/ui/thread_aside.dart' show ThreadAside;
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind;

import 'support/list_harness.dart' show ListPhone, pumpScreen, settle;
import 'support/space_call_harness.dart';

/// Threads in a space's chat (GMFB-36, from the Uplink gap review): a thread's replies stay off the chat, a line under
/// the message says how many and who wrote last, and pressing it opens the thread with its replies and a box: its page on
/// a phone, a panel beside the chat in a wide window. And one message snoozed, back pinned at the top of the chat.
void main() {
  testWidgets('the chat shows a thread\'s line, not its replies; the line opens the thread', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room(threaded: true);
    expect(room.timeline.length, 4);
    await h.shoot(tester, HangoutChat(room: room), 'thread-chat', size: SpaceHarness.phone);
    expect(tester.takeException(), isNull);
    expect(find.text('Which movie?'), findsNothing, reason: 'a thread\'s reply is not in the chat');
    expect(find.text('2 replies'), findsOneWidget);
    await tester.tap(find.text('2 replies'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(SpaceThreadScreen), findsOneWidget);
    expect(find.text('Starting the movie in 10, hop in'), findsWidgets);
    expect(find.text('Which movie?'), findsOneWidget);
    expect(find.text('The new one with the robots'), findsOneWidget);
    expect(find.text('Reply in thread'), findsOneWidget, reason: 'the box');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in a wide window the thread opens as a panel beside the chat, with its replies, a box and a cross', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room(threaded: true);
    await h.shoot(tester, HangoutChat(room: room), 'thread-panel', size: SpaceHarness.computer);
    expect(tester.takeException(), isNull);
    expect(find.text('2 replies'), findsOneWidget, reason: 'the count stays under the message');
    await tester.tap(find.text('2 replies'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(SpaceThreadScreen), findsNothing, reason: 'no page over the chat');
    expect(find.byType(SpaceThreadPanel), findsOneWidget);
    expect(find.text('Which movie?'), findsOneWidget);
    expect(find.text('The new one with the robots'), findsOneWidget);
    expect(find.text('Reply in thread'), findsOneWidget, reason: 'the box');
    expect(find.text('Saving you a seat'), findsOneWidget, reason: 'the chat beside it');
    final chat = tester.getRect(find.text('Saving you a seat'));
    final panel = tester.getRect(find.byType(SpaceThreadPanel));
    expect(panel.left, greaterThan(chat.right), reason: 'at the chat\'s right');
    expect(panel.width, inInclusiveRange(300, 420));
    await h.again(tester, 'thread-panel-open');
    await tester.tap(find.byKey(const ValueKey('thread-panel-close')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(SpaceThreadPanel), findsNothing);
    expect(find.text('Which movie?'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a snoozed message comes back pinned at the top of the chat; pressed, it is shown and the pin goes (GMFB-36)', (tester) async {
    var now = DateTime(2026, 11, 22, 14);
    Snoozed.now = () => now;
    Snoozed.instance.reset();
    addTearDown(() {
      Snoozed.instance.reset();
      Snoozed.now = DateTime.now;
    });
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room(threaded: true);
    final chat = Snoozed.space(room.channel.room);
    Snoozed.instance.snoozeMessage(chat, '2', now.add(const Duration(hours: 1)), title: room.channel.name, words: 'Bring snacks 🍿');
    Snoozed.instance.snoozeMessage(chat, 't1', now.add(const Duration(hours: 1)), title: room.channel.name, words: 'Which movie?');
    await h.shoot(tester, HangoutChat(room: room), 'snoozed-message', size: SpaceHarness.phone);
    expect(find.text('Back from snooze'), findsNothing);
    now = now.add(const Duration(hours: 2));
    Snoozed.instance.wakeDue();
    await tester.pump();
    expect(find.text('Back from snooze'), findsNWidgets(2));
    expect(find.text('Bring snacks 🍿'), findsNWidgets(2), reason: 'the pin and the message');
    // A message in the chat: scrolled to, and its pin put away.
    await tester.tap(find.text('Bring snacks 🍿').first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(Snoozed.instance.remindersIn(chat).map((r) => r.id), ['t1']);
    expect(find.text('Back from snooze'), findsOneWidget);
    // A reply in a thread: its thread opens (its page on a phone).
    await tester.tap(find.text('Which movie?'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byType(SpaceThreadScreen), findsOneWidget);
    expect(Snoozed.instance.remindersIn(chat), isEmpty);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a message\'s menu has Snooze… with the conversation\'s times (GMFB-36)', (tester) async {
    Snoozed.instance.reset();
    addTearDown(Snoozed.instance.reset);
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room();
    await h.shoot(tester, HangoutChat(room: room), 'snooze-menu', size: SpaceHarness.phone);
    await tester.longPress(find.text('On my way!'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Snooze…'), findsOneWidget);
    await tester.tap(find.text('Snooze…'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Until tomorrow (9 AM)'), findsOneWidget);
    await tester.tap(find.text('Until tomorrow (9 AM)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(Snoozed.instance.messageUntil(Snoozed.space(room.channel.room), '3'), isNotNull);
    // The toast's own timer is let run out.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in the app\'s frame the thread opens in the aside at the window\'s end, as tall as the window; a circle\'s members take its place, and it theirs', (tester) async {
    final h = await SpaceHarness.load(tester);
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
    final circle = Circle(
      seed: '7' * 64,
      owner: '',
      manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', hue: 'indigo', icon: 'sparkles', spaces: [CircleSpace(seed: '7a' * 32, name: 'General', kind: SpaceKind.text)]),
    );
    Circles.instance.join(circle);
    addTearDown(Circles.instance.clear);
    final room = h.room(threaded: true);
    await pumpScreen(tester, h.sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: SpaceHarness.computer);
    await settle(tester);
    final shell = AppShellState.live!;
    shell.show(HangoutChat(room: room), showing: 'space:friday');
    await settle(tester);
    expect(tester.takeException(), isNull);
    final wide = tester.getRect(find.byType(HangoutChat)).width;

    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(find.byType(SpaceThreadScreen), findsNothing, reason: 'no page over the chat');
    expect(shell.asideOpen, spaceThreadAsideId(room, '1'));
    final aside = tester.getRect(find.byKey(const ValueKey('shell-aside')));
    expect((aside.top, aside.bottom, aside.right), (0, SpaceHarness.computer.height, SpaceHarness.computer.width), reason: 'the whole height of the window, at its end');
    expect(aside.width, inInclusiveRange(300, 420));
    final frame = find.descendant(of: find.byKey(const ValueKey('shell-aside')), matching: find.byType(ThreadAside));
    expect(frame, findsOneWidget);
    expect(find.descendant(of: frame, matching: find.text('Which movie?')), findsOneWidget);
    expect(find.descendant(of: frame, matching: find.text('The new one with the robots')), findsOneWidget);
    expect(find.descendant(of: frame, matching: find.text('Friday hang')), findsOneWidget, reason: 'the space it is in');
    final chat = tester.getRect(find.byType(HangoutChat));
    expect(chat.right, lessThanOrEqualTo(aside.left), reason: 'the chat beside it');
    expect(chat.width, lessThan(wide));
    expect(find.text('Saving you a seat'), findsOneWidget);
    // Written in the space's own composer, level with the chat's at the window's foot.
    final composers = find.byType(SpaceComposer);
    expect(composers, findsNWidgets(2));
    expect(find.descendant(of: frame, matching: composers), findsOneWidget);
    expect(tester.getRect(composers.last).bottom, moreOrLessEquals(tester.getRect(composers.first).bottom, epsilon: 1));
    expect(tester.getRect(composers.last).left, greaterThanOrEqualTo(aside.left));
    if (autoUpdateGoldenFiles) await expectLater(find.byType(AppShell), matchesGoldenFile('../build/threads/space-thread-aside.png'));
    expect(tester.widget<ThreadLine>(find.byType(ThreadLine)).open, isTrue, reason: 'the open thread\'s line is held down');

    // The aside holds one thing: the members take the thread's place, and the thread takes theirs.
    shell.toggleCircleMembers(circle);
    await settle(tester);
    expect(find.byType(CircleMembersAside), findsOneWidget);
    expect((shell.asideOpen, find.byType(ThreadAside).evaluate().length), (null, 0));
    expect(tester.widget<ThreadLine>(find.byType(ThreadLine)).open, isFalse);
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(find.byType(CircleMembersAside), findsNothing);
    expect((shell.circleMembersOpen, shell.asideOpen), (null, spaceThreadAsideId(room, '1')));

    // Its cross puts it away, and the chat has the pane again.
    await tester.tap(find.byKey(const ValueKey('thread-panel-close')));
    await settle(tester);
    expect(shell.asideOpen, isNull);
    expect(find.byType(ThreadAside), findsNothing);
    expect(tester.getRect(find.byType(HangoutChat)).width, wide);

    // "Reply in thread" from a message's menu opens it to write in: a reply sent there is in the thread, not the chat.
    await tester.longPress(find.text('On my way!'));
    await settle(tester);
    await tester.tap(find.text('Reply in thread'));
    await settle(tester);
    expect(shell.asideOpen, spaceThreadAsideId(room, '3'));
    final box = find.descendant(of: find.byType(ThreadAside), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue, reason: 'its box has the keys');
    await tester.enterText(box, 'Door is open');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(room.threadOf('3').map((m) => m.text), ['Door is open']);
    expect(find.descendant(of: find.byType(ThreadAside), matching: find.text('Door is open')), findsOneWidget);
    expect(find.descendant(of: find.byType(HangoutChat), matching: find.text('Door is open')), findsNothing);
    expect(find.text('1 reply'), findsWidgets);

    // Leaving the chat takes its thread with it.
    shell.show(const SizedBox(key: ValueKey('elsewhere')), showing: 'elsewhere');
    await settle(tester);
    expect(shell.asideOpen, isNull);
    expect(find.byType(ThreadAside), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a reply in a thread is everything it is in the chat: reacted to, changed and deleted there', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final room = h.room(threaded: true);
    await h.shoot(tester, HangoutChat(room: room), 'thread-rich', size: SpaceHarness.computer);
    await tester.tap(find.text('2 replies'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    final panel = find.byType(SpaceThreadPanel);
    // Each reply quotes the thread's first message for a build with no threads: not said again under it here.
    expect(find.descendant(of: panel, matching: find.byType(FlatQuote)), findsNothing);
    // A reaction given to a reply is drawn on it in the thread, and pressed there it is taken back.
    final t1 = room.messages.firstWhere((m) => m.id == 't1');
    room.react(t1, '🔥');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.descendant(of: panel, matching: find.byKey(const ValueKey('reactions-t1'))), findsOneWidget);
    expect(room.reactionsOn(t1).single.mine, isTrue);
    // The thread is written in the space's own composer (Matt, 2026-12-02: "the threads compose should use the same
    // one as the main chat not this custom one"): the chat's buttons in their places, each doing there what it may in
    // the chat.
    final composer = find.descendant(of: panel, matching: find.byType(SpaceComposer));
    expect(find.byType(SpaceComposer), findsNWidgets(2), reason: 'the chat\'s, and the thread\'s');
    expect(tester.widget<SpaceComposer>(composer).thread, '1');
    for (final key in ['composer-plus', 'composer-stickers', 'composer-mic']) {
      final both = find.byKey(ValueKey(key));
      expect(both, findsNWidgets(2), reason: '$key in the chat and in its thread');
      final inThread = tester.widget<IconTap>(find.descendant(of: composer, matching: both));
      expect(inThread.onPressed != null, tester.widget<IconTap>(both.first).onPressed != null, reason: '$key may be pressed in the thread where it may in the chat');
    }
    expect(tester.widget<IconTap>(find.descendant(of: composer, matching: find.byKey(const ValueKey('composer-stickers')))).onPressed, isNotNull);
    // This person's own reply, sent from the thread's box with its Send.
    final box = find.descendant(of: panel, matching: find.byType(EditableText));
    await tester.enterText(box, 'Robots it is');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.descendant(of: composer, matching: find.byKey(const ValueKey('composer-send'))));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(room.threadOf('1').map((m) => m.text), ['Which movie?', 'The new one with the robots', 'Robots it is']);
    expect(find.descendant(of: panel, matching: find.text('3 replies')), findsOneWidget);
    // Changed from its menu: its words are in the box, and what is sent is the change, not another reply.
    await tester.longPress(find.descendant(of: panel, matching: find.text('Robots it is')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.descendant(of: panel, matching: find.byKey(const ValueKey('space-editing'))), findsOneWidget, reason: 'the chat\'s own bar over the box');
    expect(tester.widget<EditableText>(box).controller.text, 'Robots it is');
    await tester.enterText(box, 'Robots it is, 8pm');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(room.threadOf('1').map((m) => m.text), ['Which movie?', 'The new one with the robots', 'Robots it is, 8pm']);
    expect(room.threadOf('1').last.edited, isNotNull);
    expect(find.byKey(const ValueKey('space-editing')), findsNothing);
    expect(tester.widget<EditableText>(box).controller.text, isEmpty);
    // Deleted from its menu: gone from the thread, and the line under the message counts one fewer.
    // (An edited message's words are drawn with their "edited" mark after them.)
    await tester.longPress(find.descendant(of: panel, matching: find.textContaining('Robots it is, 8pm', findRichText: true)).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.text('Delete for everyone'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(room.threadOf('1').map((m) => m.text), ['Which movie?', 'The new one with the robots']);
    expect(find.descendant(of: panel, matching: find.text('2 replies')), findsOneWidget);
    // The message the thread hangs from is not deleted or changed from its thread.
    await tester.longPress(find.descendant(of: panel, matching: find.text('Starting the movie in 10, hop in')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete for everyone'), findsNothing);
    expect(find.text('Reply in thread'), findsOneWidget, reason: 'the box\'s hint only: no thread is begun from inside one');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('how long ago, shortly', () {
    final now = DateTime(2026, 11, 22, 12);
    expect(ago(now.subtract(const Duration(seconds: 20)), now), 'now');
    expect(ago(now.subtract(const Duration(minutes: 5)), now), '5m');
    expect(ago(now.subtract(const Duration(hours: 3)), now), '3h');
    expect(ago(now.subtract(const Duration(days: 2)), now), '2d');
  });
}
