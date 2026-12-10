import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/claude/claude_agent.dart';
import 'package:ghost_messaging/claude/claude_dm.dart';
import 'package:ghost_messaging/claude/claude_network.dart';
import 'package:ghost_messaging/claude/claude_runner.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/ui/claude_settings.dart';
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/inbox_thread.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart';
import 'package:ghost_messaging/ui/settings.dart';

import 'support/list_harness.dart';

/// The Claude chat's screens (lib/claude/claude_network.dart, lib/ui/claude_settings.dart): its row in Messages only
/// while the plugin is on, a task's card and thread, Stop, and Settings › Claude. Anthropic and the shell are stood in for.
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

void main() {
  setUpAll(_fonts);
  late AppState app;
  late List<({Map<String, Object?> body, Completer<({int status, String body})> answer})> asked;
  late List<FakeClaudeShell> shells;

  void answer(String text) => asked.last.answer.complete((
        status: 200,
        body: jsonEncode({
          'content': [
            {'type': 'text', 'text': text},
          ],
          'stop_reason': 'end_turn',
          'usage': {'input_tokens': 50000, 'output_tokens': 10000},
        }),
      ));

  setUp(() {
    ListPhone(const []).install();
    Inbox.instance = Inbox.of(const []);
    app = AppState();
    asked = [];
    shells = [];
    ClaudeNetwork.debugReset();
    ClaudeNetwork.forTest = (
      send: (method, url, headers, body) {
        final c = Completer<({int status, String body})>();
        asked.add((body: (jsonDecode(body!) as Map).cast<String, Object?>(), answer: c));
        return c.future;
      },
      log: ClaudeTaskMemory(),
      shell: (dir) {
        final s = FakeClaudeShell((c) async => (code: 0, out: 'ok'));
        shells.add(s);
        return s;
      },
      key: 'sk-ant-test-0123456789abcdefWXYZ',
    );
    ClaudeNetwork.startApp(app);
  });
  tearDown(() {
    ClaudeNetwork.debugReset();
    ClaudeNetwork.forTest = null;
    Inbox.instance = null;
  });

  void pluginOn(bool on) => app.set('plugin_claude', on ? 'on' : 'off');

  testWidgets('Claude is in Messages only while its plugin is on, pinned, saying what it is doing', (tester) async {
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const ConversationsScreen(), app);
    expect(find.text('Claude'), findsNothing, reason: 'off by default');

    pluginOn(true);
    await settle(tester);
    expect(find.text('Claude'), findsOneWidget);
    expect(find.textContaining('Give Claude a task', findRichText: true), findsOneWidget);
    // Its own mark for a face, not a "C" (Matt, 2026-12-10: "Claude does not show it's correct logo for the avatar
    // image"), and online: this computer is ready for tasks, with a key ("it doesn't show as online when the computer
    // is available and ready to work").
    expect(find.byKey(const ValueKey('claude-face')), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(ClaudeNetwork.instance.presenceOf(ClaudeNetwork.chatId)?.online, isTrue);
    expect(Inbox.instance.presenceOfAddress(ClaudeNetwork.address)?.online, isTrue);

    ClaudeNetwork.instance.dm.write('Fix the TL;DR crash');
    await settle(tester);
    expect(find.textContaining('Working on 1 task', findRichText: true), findsOneWidget);

    pluginOn(false);
    await settle(tester);
    expect(find.text('Claude'), findsNothing);
    // The runner's wait before it takes the task (up to ClaudeRunner.claimWait, chosen at random) runs out, so no timer
    // is left behind: it failed about one run in five.
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat is pinned until unpinned from its menu, as any chat is; unpinned it stands by its date, and it is kept (GMFB-154)', (tester) async {
    // GMFB-154: "Claude DM cannot be pinned or unpinned."
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
    final sheet = await loadSheet(tester);
    pluginOn(true);
    await pumpScreen(tester, sheet, const ConversationsScreen(), app);
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    final n = ClaudeNetwork.instance;
    expect(n.isPinned(n.chats.single), isTrue, reason: 'pinned for anyone who never chose');
    expect(top('Claude'), lessThan(top('Maya Chen')), reason: 'pinned, it heads the list');

    // The same menu as any other chat's: its other button, then Unpin.
    await tester.tap(find.text('Claude'), buttons: kSecondaryMouseButton);
    await settle(tester);
    await tester.tap(find.text('Unpin'));
    await settle(tester);
    expect(n.isPinned(n.chats.single), isFalse);
    expect(top('Claude'), greaterThan(top('Maya Chen')), reason: 'unpinned, it stands by its date: nothing written yet');

    // Kept: the app started again has it as it was left.
    ClaudeNetwork.debugReset();
    ClaudeNetwork.startApp(app);
    expect(ClaudeNetwork.instance.isPinned(ClaudeNetwork.instance.chats.single), isFalse);
    await pumpScreen(tester, sheet, const ConversationsScreen(), app);
    expect(top('Claude'), greaterThan(top('Maya Chen')));

    // And pinned again, from the same menu.
    await tester.tap(find.text('Claude'), buttons: kSecondaryMouseButton);
    await settle(tester);
    await tester.tap(find.text('Pin'));
    await settle(tester);
    expect(ClaudeNetwork.instance.isPinned(ClaudeNetwork.instance.chats.single), isTrue);
    expect(top('Claude'), lessThan(top('Maya Chen')));
    ClaudeNetwork.debugReset();
    ClaudeNetwork.startApp(app);
    expect(ClaudeNetwork.instance.isPinned(ClaudeNetwork.instance.chats.single), isTrue);
  });

  test("a pin put in Uplink's own list before the chat had its own is let go by Unpin (GMFB-154)", () async {
    final n = ClaudeNetwork.instance;
    n.setLocal('pinned', ClaudeNetwork.chatId, true);
    await n.pin(ClaudeNetwork.chatId, false);
    expect(n.isPinned(n.chats.single), isFalse);
    expect(app.choice('claude_dm_pinned', ''), '0');
  });

  testWidgets('a task written in the chat runs here, with its card; its answer is in its thread; Stop stops one', (tester) async {
    pluginOn(true);
    final sheet = await loadSheet(tester);
    final n = ClaudeNetwork.instance;
    await pumpScreen(tester, sheet, InboxChatScreen(network: n, chatId: ClaudeNetwork.chatId), app);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(find.byKey(const ValueKey('claude-face')), findsOneWidget, reason: 'its mark in the header, with no network mark on it');
    expect(find.text('Claude · online'), findsOneWidget, reason: 'this computer is ready for tasks');
    await n.send(ClaudeNetwork.chatId, 'Release Uplink');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(asked, hasLength(1), reason: 'this computer takes it up, asking Anthropic');
    expect(find.text('Release Uplink'), findsOneWidget);
    expect(find.text('Working'), findsNWidgets(2), reason: 'the card says where it stands, beside the filter of tasks at work');
    expect(find.text('Stop'), findsOneWidget);

    // 50,000 in and 10,000 out on Opus 5.5: $0.40.
    answer('Tests pass.\nQuestion: release 0.13.52 now?');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    final task = n.dm.tasks.single.id;
    expect(n.dm.stateOf(task).status, ClaudeTaskStatus.asking);
    expect(find.text('Waiting for your answer · \$0.40'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(n.messagesOf(ClaudeNetwork.chatId).where((m) => m.thread == task).single.text, 'Tests pass.\nQuestion: release 0.13.52 now?');

    // The answer, in the thread, runs it again; Stop on its card stops it.
    await n.replyInThread(ClaudeNetwork.chatId, task, 'Yes');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(asked, hasLength(2));
    expect(asked.last.body['messages'], hasLength(3), reason: 'the same conversation, carried on');
    await tester.tap(find.text('Stop'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(n.dm.stateOf(task).status, ClaudeTaskStatus.stopped);
    answer('Released.');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect(n.dm.threadOf(task).last.text, 'Stopped.', reason: 'what came after Stop is not taken as its answer');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a task\'s thread says Claude is at work on it, what on, or its place in line', (tester) async {
    pluginOn(true);
    app.set('claude_desk', jsonEncode(const ClaudeDeskSetup(runHere: false).toJson()));
    final n = ClaudeNetwork.instance;
    final dm = n.dm;
    final a = dm.write('Fix the TL;DR crash'), b = dm.write('Open a PR in the relay');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, InboxThreadView(network: n, chatId: ClaudeNetwork.chatId, root: n.messageOf(dm.message(b)!)), app);
    final line = find.byKey(const ValueKey('busy-words'));
    expect(tester.widget<Text>(line).data, 'In line behind 1 other task', reason: 'one written before it waits too');

    dm.say(dm.stateOf(a).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Starting'));
    dm.say(dm.stateOf(b).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Thinking'));
    await settle(tester);
    expect(tester.widget<Text>(line).data, 'Claude is thinking…');
    dm.say(dm.stateOf(b).copyWith(doing: 'Running dart test test/link_test.dart'));
    await settle(tester);
    expect(tester.widget<Text>(line).data, 'Claude is working · Running dart test test/link_test.dart');


    dm.say(dm.stateOf(b).copyWith(status: ClaudeTaskStatus.asking, doing: ''));
    await settle(tester);
    expect(line, findsNothing, reason: 'nothing at work: nothing said');

    await pumpScreen(tester, sheet, InboxChatScreen(network: n, chatId: ClaudeNetwork.chatId), app);
    expect(find.descendant(of: find.byKey(const ValueKey('busy-line')), matching: find.text('Working on 1 task')), findsOneWidget, reason: 'the chat says how many it works on');
    await pumpScreen(tester, sheet, const SizedBox(), app);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the thread\'s box: Stop in Send\'s place while it works, the model and effort over it, no emoji, stickers or voice', (tester) async {
    pluginOn(true);
    app.set('claude_desk', jsonEncode(const ClaudeDeskSetup(runHere: false).toJson()));
    final n = ClaudeNetwork.instance;
    final dm = n.dm;
    final task = dm.write('Fix the TL;DR crash');
    dm.say(dm.stateOf(task).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Thinking'));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, InboxThreadView(network: n, chatId: ClaudeNetwork.chatId, root: n.messageOf(dm.message(task)!)), app);
    for (final k in ['composer-emoji', 'composer-stickers', 'composer-mic']) {
      expect(find.byKey(ValueKey(k)), findsNothing, reason: k);
    }
    expect(find.byKey(const ValueKey('composer-stop')), findsOneWidget);
    expect(find.byKey(const ValueKey('busy-stop')), findsNothing, reason: 'Stop is in the box, not on the line too');

    // The model, chosen over the box, goes with what is written next.
    await tester.tap(find.byKey(const ValueKey('pick-model')));
    await settle(tester);
    await tester.tap(find.text('Sonnet 5.5').last);
    await settle(tester);
    expect(n.pickedModel, 'sonnet');
    expect(find.descendant(of: find.byKey(const ValueKey('pick-model')), matching: find.text('Sonnet 5.5')), findsOneWidget);
    await n.replyInThread(ClaudeNetwork.chatId, task, 'Use the old layout');
    expect(dm.threadOf(task).last.model, 'sonnet');

    await tester.tap(find.byKey(const ValueKey('composer-stop')));
    await settle(tester);
    expect(dm.stateOf(task).status, ClaudeTaskStatus.stopped);
    expect(find.byKey(const ValueKey('composer-stop')), findsNothing, reason: 'nothing at work: Send again');
    await pumpScreen(tester, sheet, const SizedBox(), app);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat\'s tasks by where they stand, and one put away and back', (tester) async {
    pluginOn(true);
    app.set('claude_desk', jsonEncode(const ClaudeDeskSetup(runHere: false).toJson()));
    final n = ClaudeNetwork.instance;
    final dm = n.dm;
    final a = dm.write('Fix the TL;DR crash'), b = dm.write('Open a PR in the relay');
    dm.say(dm.stateOf(a).copyWith(status: ClaudeTaskStatus.asking));
    dm.say(dm.stateOf(b).copyWith(status: ClaudeTaskStatus.done));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, InboxChatScreen(network: n, chatId: ClaudeNetwork.chatId), app);
    expect(find.text('Fix the TL;DR crash'), findsOneWidget);
    expect(find.text('Open a PR in the relay'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-you')));
    await settle(tester);
    expect(find.text('Open a PR in the relay'), findsNothing, reason: 'done: it doesn\'t need you');
    expect(find.text('Fix the TL;DR crash'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-done')));
    await settle(tester);
    await tester.tap(find.text('Archive'));
    await settle(tester);
    expect(dm.archived(b), isTrue);
    expect(find.text('Nothing here'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-archived')));
    await settle(tester);
    expect(find.text('Open a PR in the relay'), findsOneWidget);
    await tester.tap(find.text('Unarchive'));
    await settle(tester);
    expect(dm.archived(b), isFalse);
    await tester.tap(find.byKey(const ValueKey('filter-all')));
    await settle(tester);
    await pumpScreen(tester, sheet, const SizedBox(), app);
    expect(tester.takeException(), isNull);
  });

  test('a task whose computer went quiet says so, without the quill, and how to carry it on', () {
    var now = 1000000;
    final dm = ClaudeDm(_ClockPort(() => now));
    final n = ClaudeNetwork.over(dm);
    final task = dm.write('Release it');
    dm.say(dm.stateOf(task).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s Mac', doing: 'Running make'));
    expect(n.busyIn(ClaudeNetwork.chatId, thread: task), (words: 'Claude is working · Running make', live: true));
    now += const Duration(minutes: 4).inMilliseconds;
    expect(n.busyIn(ClaudeNetwork.chatId, thread: task), (words: 'No word from Matt\'s Mac for 4 min · reply to carry it on', live: false));
    expect(n.busyIn('elsewhere'), isNull);
  });

  testWidgets('pictures: the chat with tasks in each state, and Settings › Claude', (tester) async {
    if (!autoUpdateGoldenFiles) return;
    pluginOn(true);
    app.set('claude_desk', jsonEncode(const ClaudeDeskSetup(folder: '/Users/matt/Development').toJson()));
    final dm = ClaudeNetwork.instance.dm;
    final a = dm.write('Fix the crash when opening TL;DR with no messages, then release it');
    dm.write('Found it: an empty day made the summary bar divide by zero. Fixed on branch claude/fix-tldr-empty with a test; all 4,880 tests pass.\n\nRelease 0.13.52 now, or wait for the paid circles review?', root: a, by: ClaudeBy.claude);
    dm.say(dm.stateOf(a).copyWith(status: ClaudeTaskStatus.asking, runner: 'Matt\'s MacBook Pro', cost: 1.84));
    final b = dm.write('Open a PR in uplink-relay that raises the link limit to 1 MB');
    dm.say(dm.stateOf(b).copyWith(status: ClaudeTaskStatus.running, runner: 'Matt\'s MacBook Pro', doing: 'Running dart test test/link_test.dart', cost: 0.31));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, InboxChatScreen(network: ClaudeNetwork.instance, chatId: ClaudeNetwork.chatId), app);
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/claude-chat-light.png'));
    addClaudeSettings();
    addTearDown(() => SettingsSources.remove(claudeSettingsSections));
    await pumpScreen(tester, sheet, const SettingsSectionScreen('claude'), app, size: const Size(412, 1500));
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/claude-settings-light.png'));
  });

  testWidgets('Settings › Claude is there only while the plugin is on, and keeps what is chosen', (tester) async {
    addClaudeSettings();
    addTearDown(() => SettingsSources.remove(claudeSettingsSections));
    final sheet = await loadSheet(tester);
    pluginOn(true);
    await pumpScreen(tester, sheet, const SettingsSectionScreen('claude'), app, size: const Size(412, 1600));
    expect(find.text('Run tasks on this computer'), findsOneWidget);
    expect(find.text('…WXYZ'), findsOneWidget, reason: 'the key kept here, by its end');
    expect(find.text('What Claude may do'.toUpperCase()), findsOneWidget);
    await tester.tap(find.text('Sonnet'));
    await settle(tester);
    expect(ClaudeNetwork.instance.setup.model, 'sonnet');
    expect(ClaudeNetwork.instance.setup.release, isTrue);
    expect(tester.takeException(), isNull);
  });
}

/// The chat kept nowhere and sent nowhere, on a clock the test moves.
class _ClockPort implements ClaudeDmPort {
  _ClockPort(this.clock);
  final int Function() clock;
  @override
  String read() => '';
  @override
  void write(String json) {}
  @override
  int now() => clock();
  @override
  Future<bool> send(Map<String, Object?> body, {required bool keep}) async => true;
}
