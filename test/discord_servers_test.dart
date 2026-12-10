import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart' show GlacierSwitch;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/workspaces.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart' show networkPluginCard, workspacesSyncSection;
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
    const offered = {WorkspaceFeature.search, WorkspaceFeature.people, WorkspaceFeature.newChannel, WorkspaceFeature.topic, WorkspaceFeature.pins, WorkspaceFeature.emoji, WorkspaceFeature.chooseSynced};
    for (final f in WorkspaceFeature.values) {
      // No channels to browse and join, no "what it's for", direct messages the account's, one token every server.
      expect(d.offers(f), offered.contains(f), reason: '$f');
    }
    final s = workspacesOf(AccountHelper(slackService, link: () async => null))!;
    // Everything but choosing which are in Uplink: a Slack workspace is signed in to, or out of, alone.
    expect(WorkspaceFeature.values.every((f) => s.offers(f) == (f != WorkspaceFeature.chooseSynced)), isTrue);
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

  // What is muted in Discord is muted here (Matt, 2026-12-09: "a muted server on discord isn't muted on uplink"):
  // nothing counted on the rail, no notification (InboxChat.muted, lib/inbox/alerts.dart), the server's own mark.
  group('muted in Discord', () {
    Map<String, Object?> general({bool muted = false, int until = 0, int unread = 1, int mentions = 2}) => {
          'ev': 'chat', 'id': 'guild:100:1', 'title': 'Book Club › #general', 'group': true, 'team': '100', 'kind': 'channel', 'name': 'general', //
          'category_position': -1, 'position': 1, 'muted': muted, 'muted_until': until, 'mentions': mentions, 'unread': unread,
        };
    const sciFi = {'ev': 'chat', 'id': 'guild:100:4', 'title': 'Book Club › #sci-fi', 'group': true, 'team': '100', 'kind': 'channel', 'name': 'sci-fi', 'muted': false, 'unread': 1, 'mentions': 0};
    InboxChat chat(AccountHelper n, String id) => n.chats.firstWhere((c) => c.id == id);
    InboxWorkspace bookClub(AccountHelper n) => n.workspaces.firstWhere((w) => w.id == '100');

    test('a server muted there counts no unread, shows muted, and its chats make no notification', () async {
      final (n, helper) = await started(answer: (r) => null);
      helper.event(general());
      await settle();
      expect(workspaceCounts(n, bookClub(n)), (unread: 1, mentions: 2));
      expect(bookClub(n).mutedNow, isFalse);
      // Muted in Discord: the helper says the server muted and its chats again, muted; then `muted`.
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [chess, {...club, 'muted': true}],
            'channels' => [for (final c in channels) {...c, 'muted': true}],
            _ => null,
          };
      helper.event(general(muted: true));
      helper.event({'ev': 'muted', 'team': '100'});
      await settle();
      expect(bookClub(n).mutedNow, isTrue);
      expect(workspaceCounts(n, bookClub(n)), (unread: 0, mentions: 0));
      expect(chat(n, 'guild:100:1').muted, isTrue, reason: 'no notification from Uplink for a muted chat');
      expect(n.channelOf('guild:100:1')!.muted, isTrue);
      // A chat of the server said before the helper says it muted is muted with its server.
      helper.event({...sciFi, 'muted': null});
      await settle();
      expect(chat(n, 'guild:100:4').muted, isTrue);
      // The Chess server is not muted, nor a direct message.
      expect(n.workspaces.firstWhere((w) => w.id == '200').mutedNow, isFalse);
      expect(chat(n, '77').muted, isFalse);
      // Unmuted in Discord: counted again.
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [chess, club],
            'channels' => channels,
            _ => null,
          };
      helper.event(general());
      helper.event(sciFi);
      helper.event({'ev': 'muted', 'team': '100'});
      await settle();
      expect(bookClub(n).mutedNow, isFalse);
      expect(workspaceCounts(n, bookClub(n)), (unread: 2, mentions: 2));
    });

    test('a channel muted there counts nothing, and the rest of the server still does', () async {
      final (n, helper) = await started();
      helper.event(general(muted: true));
      helper.event(sciFi);
      await settle();
      expect(chat(n, 'guild:100:1').muted, isTrue);
      expect(chat(n, 'guild:100:4').muted, isFalse);
      expect(workspaceCounts(n, bookClub(n)), (unread: 1, mentions: 0));
      // A listed channel not yet a chat, muted by its category.
      await n.channels('100');
      expect(n.channelOf('guild:100:3')!.muted, isTrue);
    });

    test('the channels listed are listed again when what is muted changes', () async {
      final (n, helper) = await started();
      await n.channels('100');
      expect(n.channelOf('guild:100:4')!.muted, isFalse);
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [chess, club],
            'channels' => [for (final c in channels) {...c, 'muted': c['id'] == 'guild:100:4'}],
            _ => null,
          };
      final asked = helper.asked.where((r) => r['op'] == 'channels').length;
      helper.event({'ev': 'muted', 'team': '100'});
      await settle();
      expect(helper.asked.where((r) => r['op'] == 'channels').length, asked + 1);
      expect(n.channelOf('guild:100:4')!.muted, isTrue);
      expect(n.channelOf('guild:100:3')!.muted, isFalse);
    });

    test('a mute for a while ends when it runs out', () async {
      final (n, helper) = await started(answer: (r) => null);
      final soon = DateTime.now().add(const Duration(milliseconds: 300));
      helper.event(general(muted: true, until: soon.millisecondsSinceEpoch));
      await settle();
      expect(chat(n, 'guild:100:1').muted, isTrue);
      expect(workspaceCounts(n, bookClub(n)).unread, 0);
      await Future<void>.delayed(soon.difference(DateTime.now()) + const Duration(milliseconds: 50));
      // Run out, though the helper has not said so yet.
      expect(chat(n, 'guild:100:1').muted, isFalse);
      expect(n.channelOf('guild:100:1')!.muted, isFalse);
      // The helper says it again as the mute ends (sidecar/discord, armMutes): counted again.
      helper.event(general());
      await settle();
      expect(workspaceCounts(n, bookClub(n)), (unread: 1, mentions: 2));
      // A server muted until a time gone is not muted; one muted for a while yet is.
      expect(InboxWorkspace(network: 'discord', id: '1', name: 'x', muted: true, mutedUntil: DateTime.now().subtract(const Duration(minutes: 1))).mutedNow, isFalse);
      expect(InboxWorkspace(network: 'discord', id: '1', name: 'x', muted: true, mutedUntil: DateTime.now().add(const Duration(hours: 1))).mutedNow, isTrue);
      expect(WorkspaceChannel.of({'id': 'guild:100:1', 'name': 'general', 'muted': true, 'muted_until': DateTime.now().subtract(const Duration(seconds: 1)).millisecondsSinceEpoch}).muted, isFalse);
      expect(WorkspaceChannel.of({'id': 'guild:100:1', 'name': 'general', 'muted': true, 'muted_until': 0}).muted, isTrue);
    });
  });

  test('a slowmode in words', () {
    expect(slowmodeWords(1), '1 second');
    expect(slowmodeWords(10), '10 seconds');
    expect(slowmodeWords(90), '90 seconds');
    expect(slowmodeWords(300), '5 minutes');
    expect(slowmodeWords(3600), '1 hour');
    expect(slowmodeWords(21600), '6 hours');
  });

  // Which servers are in Uplink, chosen on the plugin's settings page (Matt, 2026-12-10: "allow picking and choosing
  // which discord servers to sync in uplink from the plugin settings page").
  group('servers switched on and off', () {
    Future<(AccountHelper, FakeHelper, AppState)> withApp(AppState app) async {
      final helper = FakeHelper()..linked = true;
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [chess, club],
            'chats' => [
                {'id': '77', 'title': 'Ann Lee', 'group': false, 'unread': 1},
                {'id': 'guild:100:1', 'title': 'Book Club › #general', 'group': true, 'team': '100', 'kind': 'channel', 'name': 'general', 'unread': 1, 'mentions': 2},
              ],
            'channels' => r['team'] == '100' ? channels : const [],
            _ => null,
          };
      final n = AccountHelper(discordService, link: () async => helper, folder: dir.path);
      await n.start(app);
      await settle();
      return (n, helper, app);
    }

    List<Object?> told(FakeHelper h) => [for (final r in h.asked) if (r['op'] == 'servers_off') r['teams']];

    test('a server switched off is off the rail and counts nothing; switched on it is back; the helper is told', () async {
      final (n, helper, app) = await withApp(AppState());
      expect(n.everyWorkspace.map((w) => w.name), ['Chess', 'Book Club']);
      expect(n.synced('100'), isTrue, reason: 'every server is on until switched off');
      expect(told(helper).last, isEmpty);
      n.setSynced('100', false);
      await settle();
      expect(n.synced('100'), isFalse);
      expect(n.workspaces.map((w) => w.name), ['Chess'], reason: 'off the rail at once');
      expect(n.everyWorkspace.length, 2, reason: 'still listed, to be switched on again');
      expect(n.chats.map((c) => c.id), ['77'], reason: 'none of its chats listed, counted or notified');
      expect(await n.channels('100'), isEmpty, reason: 'nothing of it loaded');
      expect(told(helper).last, ['100']);
      expect(app.choice('discord_workspaces_off', ''), '100', reason: 'kept with the app\'s choices');
      // Its chats said again by a helper from before are still left out.
      helper.event({'ev': 'chat', 'id': 'guild:100:4', 'title': 'Book Club › #sci-fi', 'group': true, 'team': '100', 'kind': 'channel', 'unread': 3});
      await settle();
      expect(n.shownChats.any((c) => c.id.startsWith('guild:100:')), isFalse);

      n.setSynced('100', true);
      await settle();
      expect(n.workspaces.map((w) => w.name), ['Chess', 'Book Club']);
      expect(workspaceCounts(n, n.workspaces.last), (unread: 2, mentions: 2));
      expect(told(helper).last, isEmpty);
      expect(app.choice('discord_workspaces_off', 'x'), '');
      n.dispose();
    });

    test('the choice is kept across a start, and is told to the helper on each connection; a new server is on', () async {
      final app = AppState()..set('discord_workspaces_off', '200');
      final (n, helper, _) = await withApp(app);
      expect(n.workspaces.map((w) => w.name), ['Book Club']);
      expect(told(helper).last, ['200']);
      final before = told(helper).length;
      helper.event({'ev': 'connected'});
      await settle();
      expect(told(helper).length, before + 1);
      // A server joined in Discord: on.
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [chess, club, {'id': '300', 'name': 'Gardening', 'domain': '', 'me': '9', 'connected': true}],
            _ => null,
          };
      helper.event({'ev': 'workspaces'});
      await settle();
      expect(n.workspaces.map((w) => w.name), ['Book Club', 'Gardening']);
      expect(n.synced('300'), isTrue);
      n.dispose();
    });

    testWidgets('the plugin\'s settings page lists the servers, each with its switch', (tester) async {
      final h = await SpaceHarness.load(tester);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
      final app = AppState();
      late AccountHelper n;
      await tester.runAsync(() async => (n, _, _) = await withApp(app));
      await h.shoot(tester, Builder(builder: (context) => SingleChildScrollView(child: networkPluginCard(context, n))), 'discord-servers-sync', dir: '../build/shots');
      expect(find.text('SERVERS'), findsOneWidget, reason: 'the section\'s heading');
      expect(find.text('Chess'), findsOneWidget);
      expect(find.text('Book Club'), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-sync-discord:100')), findsOneWidget);
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('workspace-sync-discord:100')), matching: find.byType(GlacierSwitch)));
      await tester.pump();
      expect(n.synced('100'), isFalse);
      expect(n.workspaces.map((w) => w.name), ['Chess']);
      expect(find.text('Book Club'), findsOneWidget, reason: 'still listed, to be switched on again');
      // Slack's workspaces are signed in to each alone: no list.
      expect(workspacesSyncSection(AccountHelper(slackService, link: () async => null)), isNull);
      n.dispose();
    });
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
