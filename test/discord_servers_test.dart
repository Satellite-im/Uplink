import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/workspaces.dart';
import 'package:ghost_messaging/ui/workspace/workspace_pages.dart' show WorkspaceChatBar, slowmodeWords, workspaceCanWrite, workspaceChatActions;
import 'package:ghost_messaging/ui/workspace/workspace_screen.dart' show WorkspaceScreen, workspaceHue;

import 'inbox_account_helper_test.dart' show FakeHelper, settle;
import 'support/space_call_harness.dart';

/// Discord's servers as workspaces (lib/inbox/workspaces.dart; Matt, 2026-12-09: "have discord servers render the same
/// way slack communities do where it's a clone of the actual server in Uplink so messages can go through the discord
/// server when not DMs leaving out voice chats for now"), tried against a stand-in for the Discord helper speaking
/// sidecar/discord/PROTOCOL.md's Servers.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    dir = Directory.systemTemp.createTempSync('ghost-discord-servers');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const club = {'id': '100', 'name': 'Book Club', 'domain': '', 'url': 'https://discord.com/channels/100', 'me': '9', 'my_name': 'Mo the reader', 'connected': true};
  const chess = {'id': '200', 'name': 'Chess', 'domain': '', 'url': 'https://discord.com/channels/200', 'me': '9', 'my_name': 'Mo', 'connected': true};

  // Book Club's channels as the helper lists them, in Discord's order: those in no category (general with a thread),
  // then the Clubs category (a forum's post last, the forum itself not listed).
  const channels = [
    {'id': 'guild:100:5', 'name': 'news', 'member': true, 'announce': true, 'can_send': false, 'category_position': -1, 'position': 0},
    {'id': 'guild:100:1', 'name': 'general', 'member': true, 'topic': 'Say hi', 'can_send': true, 'unread': 1, 'mentions': 2, 'category_position': -1, 'position': 1},
    {'id': 'guild:100:7', 'name': 'Dune spoilers', 'member': true, 'thread': true, 'parent': 'guild:100:1', 'parent_name': 'general', 'category_position': -1, 'position': 1},
    {'id': 'guild:100:3', 'name': 'mods', 'member': true, 'private': true, 'category': 'Clubs', 'category_id': '50', 'category_position': 0, 'position': 1, 'muted': true},
    {'id': 'guild:100:4', 'name': 'sci-fi', 'member': true, 'category': 'Clubs', 'category_id': '50', 'category_position': 0, 'position': 2, 'slowmode': 10, 'nsfw': true},
    {'id': 'guild:100:8', 'name': 'What next?', 'member': true, 'thread': true, 'parent': 'guild:100:6', 'parent_name': 'ideas', 'category': 'Clubs', 'category_id': '50', 'category_position': 0, 'position': 5},
  ];

  Future<(AccountHelper, FakeHelper)> started({Object? Function(Map<String, Object?> r)? answer}) async {
    final helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'workspaces' => [chess, club],
          'chats' => [
              // A direct message: the account's, of no server.
              {'id': '77', 'title': 'Ann Lee', 'group': false, 'unread': 1, 'last': 1763200000000},
            ],
          'channels' => r['team'] == '100' ? channels : const [],
          _ => answer?.call(r),
        };
    final n = AccountHelper(discordService, link: () async => helper, folder: dir.path);
    await n.start(AppState());
    await settle();
    return (n, helper);
  }

  test('Discord is a network of workspaces that offers what a server has; Slack offers everything', () {
    expect(discordService.workspaces, isTrue);
    final d = workspacesOf(AccountHelper(discordService, link: () async => null))!;
    const offered = {WorkspaceFeature.search, WorkspaceFeature.people, WorkspaceFeature.newChannel, WorkspaceFeature.topic, WorkspaceFeature.pins, WorkspaceFeature.emoji};
    for (final f in WorkspaceFeature.values) {
      // No channels to browse and join, no "what it's for", direct messages the account's, one token every server.
      expect(d.offers(f), offered.contains(f), reason: '$f');
    }
    final s = workspacesOf(AccountHelper(slackService, link: () async => null))!;
    expect(WorkspaceFeature.values.every(s.offers), isTrue);
    expect(workspaceHue('discord'), 'indigo');
    expect(workspaceHue('slack'), 'purple');
  });

  test('the servers are workspaces in the order Discord gives; a server\'s channel is of it, a direct message of none', () async {
    final (n, helper) = await started();
    expect(n.workspaces.map((w) => w.name), ['Chess', 'Book Club']);
    expect(n.workspaces.last.myName, 'Mo the reader');
    helper.event({'ev': 'chat', 'id': 'guild:100:1', 'title': 'Book Club › #general', 'group': true, 'team': '100', 'kind': 'channel', 'name': 'general', 'topic': 'Say hi', 'can_send': true, 'slowmode': 5, 'category': '', 'category_position': -1, 'position': 1, 'muted': false, 'mentions': 2, 'unread': 1});
    await settle();
    expect(n.workspaceOf('guild:100:1')?.name, 'Book Club');
    expect(n.workspaceOf('guild:200:9')?.name, 'Chess', reason: 'a server\'s channel is known by its id before the helper says it');
    expect(n.workspaceOf('77'), isNull, reason: 'a direct message is the account\'s, so it stays among the conversations');
    expect(inAWorkspace(n.chats.firstWhere((c) => c.id == '77')), isFalse);
    final general = n.channelOf('guild:100:1')!;
    expect(general.name, 'general');
    expect(general.topic, 'Say hi');
    expect(general.slowmode, 5);
    expect(general.canSend, isTrue);
    expect(workspaceCounts(n, n.workspaces.last), (unread: 1, mentions: 2));
  });

  test('a server\'s channels in Discord\'s order with their categories, what may be written and what is muted', () async {
    final (n, _) = await started();
    final list = await n.channels('100');
    const order = ['news', 'general', 'Dune spoilers', 'mods', 'sci-fi', 'What next?'];
    expect(list.map((c) => c.name), order);
    expect(WorkspaceChannel.categorised(list), isTrue);
    // A thread right after its channel, whatever its name.
    final shuffled = [list[5], list[3], list[2], list[1], list[4], list[0]]..sort(WorkspaceChannel.channelOrder);
    expect(shuffled.map((c) => c.name), order);
    expect(list[0].announce && !list[0].canSend, isTrue);
    expect(list[2].thread && list[2].parent == 'guild:100:1' && list[2].parentName == 'general', isTrue);
    expect(list[3].category, 'Clubs');
    expect(list[3].muted && list[3].private, isTrue);
    expect(list[4].slowmode, 10);
    expect(list[4].nsfw, isTrue);
    // Slack's have no categories: laid out by name.
    expect(WorkspaceChannel.categorised([const WorkspaceChannel(chatId: 'T1-C1', name: 'general')]), isFalse);
    // Listed but not yet said as a chat: still found, and its composer follows what Discord allows.
    expect(n.channelOf('guild:100:5')?.canSend, isFalse);
    expect(workspaceCanWrite(n, 'guild:100:5'), isFalse);
    expect(workspaceCanWrite(n, 'guild:100:1'), isTrue);
  });

  test('a server is not signed out of on its own; the servers are read again when Discord says they changed', () async {
    final (n, helper) = await started();
    final before = helper.asked.where((r) => r['op'] == 'workspaces').length;
    helper.event({'ev': 'workspaces'});
    await settle();
    expect(helper.asked.where((r) => r['op'] == 'workspaces').length, before + 1);
    expect(n.offers(WorkspaceFeature.signInEach), isFalse, reason: 'the menu offers no signing out of one server');
  });

  test('a direct message opened from someone in a server is the account\'s, among the conversations', () async {
    final (n, _) = await started(answer: (r) => r['op'] == 'open' ? {'id': '88', 'title': 'Ben', 'group': false, 'kind': 'dm'} : null);
    expect(await n.directWith('100', '5'), '88');
    expect(n.workspaceOf('88'), isNull);
    expect(inAWorkspace(n.chats.firstWhere((c) => c.id == '88')), isFalse);
    // Slack's stays in its workspace.
    final helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'workspaces' => [{'id': 'T1', 'name': 'Acme', 'domain': 'acme', 'connected': true}],
          'open' => {'id': 'D1', 'title': 'Ben', 'group': false},
          _ => null,
        };
    final s = AccountHelper(slackService, link: () async => helper, folder: '${dir.path}/slack');
    await s.start(AppState());
    await settle();
    expect(await s.directWith('T1', 'U5'), 'D1');
    expect(s.workspaceOf('D1')?.name, 'Acme');
  });

  test('a slowmode in words', () {
    expect(slowmodeWords(1), '1 second');
    expect(slowmodeWords(10), '10 seconds');
    expect(slowmodeWords(90), '90 seconds');
    expect(slowmodeWords(300), '5 minutes');
    expect(slowmodeWords(3600), '1 hour');
    expect(slowmodeWords(21600), '6 hours');
  });

  testWidgets('a server drawn as a Slack workspace is: its channels under their categories, a folded category, a read-only channel and slowmode', (tester) async {
    final h = await SpaceHarness.load(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    for (final dark in [false, true]) {
      final helper = FakeHelper()..linked = true;
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [club, chess],
            'chats' => [
                {'id': '77', 'title': 'Ann Lee', 'group': false, 'unread': 1},
                {'id': 'guild:100:1', 'title': 'Book Club › #general', 'group': true, 'team': '100', 'kind': 'channel', 'name': 'general', 'topic': 'Say hi', 'can_send': true, 'category_position': -1, 'position': 1, 'unread': 1, 'mentions': 2},
              ],
            'channels' => channels,
            _ => null,
          };
      final n = AccountHelper(discordService, link: () async => helper, folder: '${dir.path}/$dark');
      await tester.runAsync(() async {
        await n.start(AppState());
        await settle();
      });
      await h.shoot(tester, WorkspaceScreen(network: n, workspace: '100'), 'discord-server', dark: dark);
      await tester.runAsync(settle);
      await h.again(tester, 'discord-server', dark: dark);
      expect(find.text('Book Club'), findsWidgets);
      for (final name in ['news', 'general', 'Dune spoilers', 'mods', 'sci-fi', 'What next?']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      // A thread set in under its channel; a forum's post saying which forum.
      expect(tester.getTopLeft(find.text('Dune spoilers')).dx, greaterThan(tester.getTopLeft(find.text('general')).dx));
      expect(tester.getTopLeft(find.text('Dune spoilers')).dy, greaterThan(tester.getTopLeft(find.text('general')).dy));
      expect(find.text('#ideas'), findsOneWidget);
      expect(tester.getTopLeft(find.text('What next?')).dx, tester.getTopLeft(find.text('sci-fi')).dx);
      expect(find.text('CLUBS'), findsOneWidget, reason: 'the category\'s heading');
      expect(tester.getTopLeft(find.text('news')).dy, lessThan(tester.getTopLeft(find.text('general')).dy));
      expect(tester.getTopLeft(find.text('CLUBS')).dy, lessThan(tester.getTopLeft(find.text('mods')).dy));
      expect(find.text('Ann Lee'), findsNothing, reason: 'Discord\'s direct messages stay among the conversations');
      for (final k in ['workspace-browse', 'workspace-heading-dms']) {
        expect(find.byKey(ValueKey(k)), findsNothing, reason: '$k is not offered by Discord');
      }
      for (final k in ['workspace-search', 'workspace-people']) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
      }
      // Folding a category leaves its channels out.
      await tester.tap(find.text('CLUBS'));
      await tester.pump();
      expect(find.text('mods'), findsNothing);
      expect(find.text('sci-fi'), findsNothing);
      expect(find.text('What next?'), findsNothing);

      await h.shoot(tester, WorkspaceChatBar(network: n, chatId: 'guild:100:5', top: false), 'discord-read-only', dark: dark, dir: '../build/shots');
      expect(find.byKey(const ValueKey('workspace-read-only')), findsOneWidget);
      await h.shoot(tester, WorkspaceChatBar(network: n, chatId: 'guild:100:4', top: false), 'discord-slowmode', dark: dark, dir: '../build/shots');
      expect(find.text('Slowmode: one message every 10 seconds'), findsOneWidget);
      // A server's chat has its members and pins, as a Slack channel's.
      await h.shoot(tester, Builder(builder: (context) => Row(children: workspaceChatActions(context, n, 'guild:100:1'))), 'discord-chat-actions', dark: dark, dir: '../build/shots');
      expect(find.byKey(const ValueKey('workspace-chat-members')), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-chat-pins')), findsOneWidget);
      n.dispose();
    }
  });
}
