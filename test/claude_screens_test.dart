import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

    ClaudeNetwork.instance.dm.write('Fix the TL;DR crash');
    await settle(tester);
    expect(find.textContaining('Working on 1 task', findRichText: true), findsOneWidget);

    pluginOn(false);
    await settle(tester);
    expect(find.text('Claude'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a task written in the chat runs here, with its card; its answer is in its thread; Stop stops one', (tester) async {
    pluginOn(true);
    final sheet = await loadSheet(tester);
    final n = ClaudeNetwork.instance;
    await pumpScreen(tester, sheet, InboxChatScreen(network: n, chatId: ClaudeNetwork.chatId), app);
    await n.send(ClaudeNetwork.chatId, 'Release Uplink');
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(asked, hasLength(1), reason: 'this computer takes it up, asking Anthropic');
    expect(find.text('Release Uplink'), findsOneWidget);
    expect(find.text('Working'), findsOneWidget, reason: 'the card says where it stands');
    expect(find.text('Stop'), findsOneWidget);

    // 50,000 in and 10,000 out on Opus 5.5: $0.40.
    answer('Tests pass. Release 0.13.52 now?');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    final task = n.dm.tasks.single.id;
    expect(n.dm.stateOf(task).status, ClaudeTaskStatus.asking);
    expect(find.text('Waiting for your answer · \$0.40'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(n.messagesOf(ClaudeNetwork.chatId).where((m) => m.thread == task).single.text, 'Tests pass. Release 0.13.52 now?');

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

  testWidgets('pictures: the chat with tasks in each state, and Settings › Claude', (tester) async {
    if (!autoUpdateGoldenFiles) return;
    pluginOn(true);
    app.set('claude_desk', jsonEncode(const ClaudeDeskSetup(runHere: false, folder: '/Users/matt/Development').toJson()));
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
