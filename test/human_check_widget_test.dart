import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/human_check.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/plugins/ui.dart' show FilterButton;
import 'package:ghost_messaging/ui/conversations.dart';

import 'human_check_test.dart' show GateNet;
import 'support/list_harness.dart';

/// The Human check's line in Messages' filter menu and its page of held chats (lib/plugins/human_check.dart; GMFB-23,
/// Matt, Mac 0.12.6: "have new messages from that platform stay hidden from notificatoins and my messages until they
/// solve a small challenge"). The line stands where a row over Messages was (Matt, 2026-12-10: "hide the \"n held for
/// a human check\" banner move it as a filtered item").
void main() {
  tearDown(() {
    HumanCheck.instance = null;
    Inbox.instance = null;
    InboxNetwork.holding = null;
  });

  testWidgets('"Held for a human check" in the filter menu opens the held chats; Let in brings one into the list', (tester) async {
    final sheet = await loadSheet(tester);
    ListPhone(const []).install();
    final began = DateTime.now().subtract(const Duration(minutes: 10));
    final net = GateNet('signal');
    final kept = <String, String>{};
    final check = HumanCheck(choices: () => const HumanCheckChoices(networks: {'signal'}), read: (k) => kept[k] ?? '', write: (k, v) => kept[k] = v, now: () => began);
    final inbox = Inbox.of([net]);
    check.watch(inbox);
    InboxChat chat(String id, String title, int minutes) => InboxChat(network: 'signal', id: id, title: title, date: began.add(Duration(minutes: minutes)), snippet: 'WHat are you doing tonight?', unread: 1);
    await tester.runAsync(() async {
      net.set([chat('a', 'Sunny', 2), chat('b', 'Rex', 3)]);
      await pumpEventQueue();
    });
    expect(net.shownChats, isEmpty);

    HumanCheck.instance = check;
    Inbox.instance = inbox;
    await pumpScreen(tester, sheet, const ConversationsScreen(), AppState());
    expect(find.textContaining('held for a human check'), findsNothing, reason: 'no row over Messages');

    await tester.tap(find.byType(FilterButton));
    await settle(tester);
    final line = find.byKey(const ValueKey('humancheck-held-filter'));
    expect(line, findsOneWidget);
    expect(find.descendant(of: line, matching: find.text('Held for a human check')), findsOneWidget);
    expect(find.descendant(of: line, matching: find.text('2')), findsOneWidget);

    await tester.tap(line);
    await settle(tester);
    expect(find.byKey(const ValueKey('humancheck-held-signal:a')), findsOneWidget);
    expect(find.text('Asked · waiting for an answer'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('humancheck-held-signal:a')));
    await settle(tester);
    expect(find.text('Block'), findsOneWidget);
    await tester.tap(find.text('Let in'));
    await settle(tester);
    expect(find.byKey(const ValueKey('humancheck-held-signal:a')), findsNothing);
    expect(find.byKey(const ValueKey('humancheck-held-signal:b')), findsOneWidget);
    expect(net.shownChats.map((c) => c.id), ['a']);
    expect(check.recordOf('signal', 'a')!.state, HoldState.released);
  });

  testWidgets('nothing held: no line in the filter menu', (tester) async {
    final sheet = await loadSheet(tester);
    ListPhone([ListPhone.conversation(1, '+15551230001', 'Sounds good, see you at 7', name: 'Maya Chen', minutes: 4)]).install();
    HumanCheck.instance = HumanCheck(choices: () => const HumanCheckChoices(networks: {'signal'}), read: (_) => '', write: (_, _) {});
    Inbox.instance = Inbox.of([GateNet('signal')]);
    await pumpScreen(tester, sheet, const ConversationsScreen(), AppState());
    await tester.tap(find.byType(FilterButton));
    await settle(tester);
    expect(find.byKey(const ValueKey('humancheck-held-filter')), findsNothing);
  });
}
