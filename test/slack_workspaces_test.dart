import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/workspaces.dart';
import 'package:ghost_messaging/plugins/plugin.dart';
import 'package:ghost_messaging/ui/workspace/workspace_pages.dart' show slackChannelName, localTimeIn;
import 'package:ghost_messaging/ui/workspace/workspace_screen.dart' show WorkspaceFace;

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/ui/workspace/workspace_pages.dart' show WorkspaceChannelsPage, WorkspaceProfilePage, WorkspaceChatBar;
import 'package:ghost_messaging/ui/workspace/workspace_screen.dart' show WorkspaceScreen;

import 'inbox_account_helper_test.dart' show FakeHelper, settle;
import 'support/list_harness.dart' show ListPhone, loadSheet, pumpScreen;
import 'support/space_call_harness.dart';
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/inbox_cards.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart' show InboxChatScreen;

/// Slack's workspaces (lib/inbox/workspaces.dart; Matt, 2026-12-08: "make it so slack workspaces show on the navigation
/// rail and replicate a slack workspace as a circle layout"), tried against a stand-in for the Slack helper speaking
/// sidecar/slack/PROTOCOL.md's Workspaces.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    dir = Directory.systemTemp.createTempSync('ghost-slack-ws');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const acme = {'id': 'T1', 'name': 'Acme', 'domain': 'acme', 'url': 'https://acme.slack.com/', 'me': 'U1', 'my_name': 'Matt', 'connected': true};
  const beta = {'id': 'T2', 'name': 'Beta Club', 'domain': 'beta', 'url': 'https://beta.slack.com/', 'me': 'U9', 'my_name': 'Matt', 'connected': true};

  Future<(AccountHelper, FakeHelper)> started({Object? Function(Map<String, Object?> r)? answer}) async {
    final helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'workspaces' => [acme, beta],
          'chats' => [
              {'id': 'T1-C1', 'title': '#general', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'general', 'topic': 'Company news', 'member': true, 'unread': 2, 'mentions': 1, 'last': 1763200000000},
              {'id': 'T1-G1', 'title': '#secret', 'group': true, 'team': 'T1', 'kind': 'private', 'name': 'secret', 'member': true},
              {'id': 'T1-D1', 'title': 'Jo', 'group': false, 'team': 'T1', 'kind': 'dm', 'unread': 3},
              {'id': 'T2-C5', 'title': '#random', 'group': true, 'team': 'T2', 'kind': 'channel', 'name': 'random', 'member': true},
            ],
          _ => answer?.call(r),
        };
    final n = AccountHelper(slackService, link: () async => helper, folder: dir.path);
    await n.start(AppState());
    await settle();
    return (n, helper);
  }

  test('Slack is a network of workspaces; the others are not', () {
    expect(slackService.workspaces, isTrue);
    expect(workspacesOf(AccountHelper(slackService, link: () async => null)), isNotNull);
    expect(workspacesOf(AccountHelper(xService, link: () async => null)), isNull, reason: 'X keeps no workspaces');
  });

  test('each chat knows its workspace and its kind; the counts are per workspace, a direct message counting as a mention', () async {
    final (n, _) = await started();
    expect(n.workspaces.map((w) => w.name), ['Acme', 'Beta Club']);
    expect(n.workspaceOf('T1-C1')?.id, 'T1');
    expect(n.workspaceOf('T2-C5')?.name, 'Beta Club');
    expect(n.kindOf('T1-C1'), WorkspaceChatKind.channel);
    expect(n.kindOf('T1-G1'), WorkspaceChatKind.private);
    expect(n.kindOf('T1-D1'), WorkspaceChatKind.dm);
    final general = n.channelOf('T1-C1')!;
    expect(general.name, 'general');
    expect(general.topic, 'Company news');
    expect(general.member, isTrue);
    expect(n.channelOf('T1-D1'), isNull, reason: 'a direct message is no channel');
    final counts = workspaceCounts(n, n.workspaces.first);
    expect(counts.unread, 2, reason: 'two chats of Acme are unread');
    expect(counts.mentions, 1 + 3, reason: '#general names this account once, and each of Jo\'s three is said to it');
    expect(workspaceCounts(n, n.workspaces.last).unread, 0);
  });

  test('channels are listed once in a while, every one when asked; joining and leaving change what this account is in', () async {
    final (n, helper) = await started(
      answer: (r) => switch (r['op']) {
        'channels' => [
            {'id': 'T1-C1', 'name': 'general', 'member': true, 'members': 40},
            if (r['all'] == true) {'id': 'T1-C2', 'name': 'design', 'member': false, 'members': 7, 'purpose': 'Pictures'},
            if (r['all'] == true) {'id': 'T1-C3', 'name': 'old', 'member': false, 'archived': true},
          ],
        'join' => {'id': 'T1-C2', 'title': '#design', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'design'},
        'leave' => null,
        _ => null,
      },
    );
    final mine = await n.channels('T1');
    expect(mine.map((c) => c.name), ['general']);
    expect(helper.asked.last, containsPair('team', 'T1'));
    final all = await n.channels('T1', all: true);
    expect(all.map((c) => c.name), ['general', 'design', 'old']);
    expect(all[1].members, 7);
    expect(n.channelOf('T1-C2')?.member, isFalse, reason: 'a channel listed but not joined is still found');
    await n.join('T1-C2');
    expect(n.channelOf('T1-C2')?.member, isTrue);
    expect(n.chats.any((c) => c.id == 'T1-C2'), isTrue);
    await n.leave('T1-C2');
    expect(n.channelOf('T1-C2')?.member, isFalse);
    helper.event({'ev': 'left', 'chat': 'T1-C1'});
    await settle();
    expect(n.channelOf('T1-C1')?.member, isFalse, reason: 'removed from a channel on Slack itself');
  });

  test('making a channel, its topic and purpose, pins, search, profiles, presence and who is typing', () async {
    final (n, helper) = await started(
      answer: (r) => switch (r['op']) {
        'create_channel' => {'id': 'T1-C9', 'title': '#launch', 'group': true, 'team': 'T1', 'kind': r['private'] == true ? 'private' : 'channel', 'name': r['name']},
        'topic' || 'purpose' || 'pin' || 'typing' || 'edit' => null,
        'pins' => {'messages': [{'id': '1.0', 'from': 'U2', 'name': 'Jo', 'text': 'Read this', 'ts': 1763200000000}]},
        'search' => {'messages': [{'chat': 'T1-C1', 'id': '2.0', 'from': 'U2', 'name': 'Jo', 'text': 'the plan', 'ts': 1763200000000}, {'id': 'no-chat'}]},
        'profile' => {'id': 'U2', 'name': 'Jo Bloggs', 'handle': 'jo', 'title': 'Designer', 'status_text': 'Out', 'status_emoji': ':palm_tree:', 'tz': 'Europe/London', 'presence': 'away', 'admin': true},
        'presence' => {'U2': 'active', 'U3': 'away'},
        'people' => [{'id': 'U2', 'name': 'Jo Bloggs', 'handle': 'jo'}],
        'open' => {'id': 'T1-D2', 'kind': 'dm'},
        _ => null,
      },
    );
    final id = await n.createChannel('T1', 'launch', private: true);
    expect(id, 'T1-C9');
    expect(n.kindOf('T1-C9'), WorkspaceChatKind.private);
    expect(helper.asked.last, allOf(containsPair('op', 'create_channel'), containsPair('team', 'T1'), containsPair('private', true)));

    await n.setTopic('T1-C1', 'Launch week');
    expect(n.channelOf('T1-C1')!.topic, 'Launch week');
    await n.setPurpose('T1-C1', 'Everyone');
    expect(n.channelOf('T1-C1')!.purpose, 'Everyone');

    final pins = await n.pins('T1-C1');
    expect(pins.single.text, 'Read this');
    expect(pins.single.sender, 'Jo');
    await n.pinMessage('T1-C1', '1.0', remove: true);
    expect(helper.asked.last, allOf(containsPair('op', 'pin'), containsPair('target', '1.0'), containsPair('remove', true)));

    final found = await n.search('T1', 'plan');
    expect(found.map((f) => f.chatId), ['T1-C1'], reason: 'a message without its chat is left out');
    expect(found.single.message.text, 'the plan');
    expect(await n.search('T1', '  '), isEmpty, reason: 'nothing asked for nothing typed');

    final p = (await n.profile('T1', 'U2'))!;
    expect((p.name, p.title, p.statusEmoji, p.admin, p.presence), ('Jo Bloggs', 'Designer', ':palm_tree:', true, 'away'));
    final on = await n.presence('T1', ['U2', 'U3']);
    expect(on, {'U2': 'active', 'U3': 'away'});
    expect(n.memberPresence('U2'), 'active');
    helper.event({'ev': 'presence', 'id': 'U3', 'presence': 'active'});
    await settle();
    expect(n.memberPresence('U3'), 'active');

    expect((await n.members('T1', query: 'jo')).single.handle, 'jo');
    expect(await n.directWith('T1', 'U2'), 'T1-D2');
    expect(helper.asked.last, allOf(containsPair('op', 'open'), containsPair('team', 'T1')));

    helper.event({'ev': 'typing', 'chat': 'T1-C1', 'from': 'U2'});
    await settle();
    expect(n.typingIn('T1-C1'), ['Jo Bloggs']);
    helper.event({'ev': 'typing', 'chat': 'T1-C1', 'from': 'me-1'});
    await settle();
    expect(n.typingIn('T1-C1'), hasLength(1), reason: 'this account\'s own typing is not said back to it');
    await n.typing('T1-C1');
    await n.typing('T1-C1');
    expect(helper.ops.where((o) => o == 'typing'), hasLength(1), reason: 'once in a few seconds at most');
  });

  test('a message of this account\'s is changed on Slack and here', () async {
    final (n, helper) = await started(answer: (r) => null);
    helper.event({'ev': 'message', 'chat': 'T1-C1', 'id': '5.0', 'from': 'me-1', 'mine': true, 'ts': 1763200000000, 'text': 'helo', 'media': const []});
    await settle();
    final m = n.messagesOf('T1-C1').single;
    expect(n.canEdit('T1-C1', m), isTrue);
    await n.editMessage('T1-C1', '5.0', 'hello');
    expect(helper.asked.last, allOf(containsPair('op', 'edit'), containsPair('target', '5.0'), containsPair('text', 'hello')));
    expect(n.messagesOf('T1-C1').single.text, 'hello');
    expect(n.messagesOf('T1-C1').single.edited, isTrue);
    expect(AccountHelper(discordService, link: () async => null).canEdit('x', m), isTrue, reason: 'Discord\'s helper edits too');
    expect(AccountHelper(xService, link: () async => null).canEdit('x', m), isFalse);
  });

  test('one workspace signed out leaves the others; the last one signs the network out', () async {
    final (n, helper) = await started(answer: (r) => null);
    await n.removeWorkspace('T2');
    expect(helper.asked.last, allOf(containsPair('op', 'unlink'), containsPair('team', 'T2')));
    expect(n.workspaces.map((w) => w.id), ['T1']);
    expect(n.chats.any((c) => c.id == 'T2-C5'), isFalse, reason: 'its chats go with it');
    expect(n.state, InboxState.ready);
    // Ended by Slack itself, the one left: the network is signed out.
    helper.event({'ev': 'unlinked', 'team': 'T1', 'error': 'Signed out by an admin'});
    await settle();
    expect(n.state, isNot(InboxState.ready));
  });

  test('a workspace ended by Slack while others are signed in goes alone', () async {
    final (n, helper) = await started(answer: (r) => null);
    helper.event({'ev': 'unlinked', 'team': 'T1', 'error': 'Signed out by an admin'});
    await settle();
    expect(n.state, InboxState.ready);
    expect(n.workspaces.map((w) => w.id), ['T2']);
    expect(n.error, 'Signed out by an admin');
  });

  test('another workspace is added beside those signed in, and a failure leaves them signed in', () async {
    var fail = true;
    final (n, _) = await started(
      answer: (r) => switch (r['op']) {
        'sign_in' => fail ? throw StateError('That token is for a workspace already signed in') : {'team': 'T3', 'team_name': 'Gamma', 'team_domain': 'gamma', 'me': 'U5', 'name': 'Matt'},
        _ => null,
      },
    );
    const curl = "curl 'https://gamma.slack.com/api/x' -H 'cookie: d=xoxd-abc' --data-raw 'token=xoxc-1-2-3-ff'";
    expect(await n.addWorkspace(curl), isFalse);
    expect(n.state, InboxState.ready, reason: 'the workspaces signed in stay signed in');
    expect(n.error, contains('already signed in'));
    fail = false;
    expect(await n.addWorkspace(curl), isTrue);
    expect(n.workspaces.map((w) => w.id), contains('T3'));
  });

  test('the workspaces are kept with the chats, so the rail has them before the helper answers', () async {
    final (n, _) = await started(answer: (r) => null);
    n.flush();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final again = AccountHelper(slackService, link: () async => null, folder: dir.path);
    await again.start(AppState());
    final kept = File('${dir.path}/chats.json').existsSync() ? File('${dir.path}/chats.json').readAsStringSync() : Directory(dir.path).listSync().whereType<File>().map((f) => f.readAsStringSync()).join();
    expect(kept, contains('"workspaces"'));
    expect(kept, contains('Beta Club'));
  });

  test('the sign-in shared to the account\'s other devices is the first of the workspaces kept', () async {
    final (n, _) = await started(answer: (r) => null);
    File('${dir.path}/sessions.json').writeAsStringSync('[{"team":"T1","token":"xoxc-1","cookies":{"d":"xoxd-1"}},{"team":"T2","token":"xoxc-2","cookies":{"d":"xoxd-2"}}]');
    expect(await n.heldSignIn(), {'d': 'xoxd-1', 'token': 'xoxc-1'});
  });

  test('a channel\'s name as Slack takes it, a face\'s letters, the time where someone is', () {
    expect(slackChannelName('  Launch Week!! '), 'launch-week');
    expect(slackChannelName('#design_team'), 'design_team');
    expect(slackChannelName('a' * 100).length, 80);
    expect(WorkspaceFace.initials('Acme Corp'), 'AC');
    expect(WorkspaceFace.initials('acme'), 'A');
    expect(WorkspaceFace.initials(' '), '?');
    expect(localTimeIn('Europe/London'), matches(RegExp(r'^\d\d:\d\d, London$')));
    expect(localTimeIn('Mars/Olympus'), isNull);
    expect(localTimeIn(''), isNull);
  });

  test('plugins have places in a workspace, each with a name of its own', () {
    final names = Slots.all.map((s) => s.name).toSet();
    expect(names, containsAll(['workspace.menu', 'workspace.sidebar', 'workspace.chat.header', 'workspace.chat.above', 'workspace.message.menu']));
    const place = WorkspaceChatPlace(network: 'slack', workspace: 'T1', chat: 'T1-C1', name: '#general', topic: 'News', members: 40);
    expect((place.kind, place.member), ('channel', true));
  });

  testWidgets('a workspace drawn as a circle is: its channels and direct messages, every channel to join, a profile', (tester) async {
    final h = await SpaceHarness.load(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    for (final dark in [false, true]) {
      final helper = FakeHelper()..linked = true;
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [acme, beta],
            'chats' => [
                {'id': 'T1-C1', 'title': '#general', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'general', 'topic': 'Company news', 'member': true, 'unread': 2, 'mentions': 1},
                {'id': 'T1-C4', 'title': '#design', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'design', 'member': true},
                {'id': 'T1-G1', 'title': '#leads', 'group': true, 'team': 'T1', 'kind': 'private', 'name': 'leads', 'member': true},
                {'id': 'T1-D1', 'title': 'Jo Bloggs', 'group': false, 'team': 'T1', 'kind': 'dm', 'unread': 1},
                {'id': 'T1-D2', 'title': 'Sam Lee', 'group': false, 'team': 'T1', 'kind': 'dm'},
              ],
            'channels' => [
                {'id': 'T1-C1', 'name': 'general', 'member': true, 'members': 48, 'topic': 'Company news'},
                {'id': 'T1-C4', 'name': 'design', 'member': true, 'members': 9},
                if (r['all'] == true) {'id': 'T1-C7', 'name': 'launch', 'member': false, 'members': 21, 'purpose': 'Getting 2.0 out the door'},
                if (r['all'] == true) {'id': 'T1-C8', 'name': 'random', 'member': false, 'members': 46},
              ],
            'profile' => {'id': 'U2', 'name': 'Jo Bloggs', 'handle': 'jo', 'title': 'Product designer', 'status_text': 'On holiday', 'status_emoji': ':palm_tree:', 'tz': 'Europe/London', 'presence': 'active', 'email': 'jo@acme.test'},
            'join' => {'id': r['to'], 'team': 'T1', 'kind': 'channel', 'name': 'launch', 'title': '#launch', 'group': true},
            _ => null,
          };
      final n = AccountHelper(slackService, link: () async => helper, folder: '${dir.path}/$dark');
      await tester.runAsync(() async {
        await n.start(AppState());
        await settle();
      });
      await h.shoot(tester, WorkspaceScreen(network: n, workspace: 'T1'), 'workspace-list', dark: dark);
      expect(find.text('Acme'), findsWidgets);
      expect(find.text('general'), findsOneWidget);
      expect(find.text('leads'), findsOneWidget);
      expect(find.text('Jo Bloggs'), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-chat-T1-C1')), findsOneWidget);
      expect(find.text('Sam Lee'), findsOneWidget);

      await h.shoot(tester, WorkspaceChannelsPage(network: n, workspace: 'T1'), 'workspace-channels', dark: dark);
      await tester.runAsync(settle);
      await h.again(tester, 'workspace-channels', dark: dark);
      expect(find.text('launch'), findsOneWidget);
      expect(find.byKey(const ValueKey('channels-join-T1-C7')), findsOneWidget);
      expect(find.byKey(const ValueKey('channels-join-T1-C1')), findsNothing, reason: 'joined already');
      await tester.tap(find.byKey(const ValueKey('channels-join-T1-C7')));
      await tester.runAsync(settle);
      await tester.pump();
      expect(helper.asked.where((r) => r['op'] == 'join').single['to'], 'T1-C7');

      await h.shoot(tester, WorkspaceProfilePage(network: n, workspace: 'T1', member: const WorkspaceMember(id: 'U2', name: 'Jo Bloggs')), 'workspace-profile', dark: dark);
      await tester.runAsync(settle);
      await h.again(tester, 'workspace-profile', dark: dark);
      expect(find.text('Product designer'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-message')), findsOneWidget);

      // A channel not joined: Join over the place to write.
      await h.shoot(tester, WorkspaceChatBar(network: n, chatId: 'T1-C8', top: false), 'workspace-join-bar', dark: dark);
      expect(find.byKey(const ValueKey('workspace-join')), findsOneWidget);
      n.dispose();
    }
  });

  testWidgets('a workspace\'s chats are under its face on the rail, not among the conversations, but a search finds them', (tester) async {
    final helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'workspaces' => [acme],
          'chats' => [
              {'id': 'T1-C1', 'title': '#general', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'general', 'member': true, 'unread': 4, 'last': 1763200000000},
              {'id': 'T1-D1', 'title': 'Jo Bloggs', 'group': false, 'team': 'T1', 'kind': 'dm', 'unread': 1, 'last': 1763200000000},
            ],
          _ => null,
        };
    final n = AccountHelper(slackService, link: () async => helper, folder: '${dir.path}/list');
    await tester.runAsync(() async {
      await n.start(AppState());
      await settle();
    });
    final was = Inbox.instance;
    Inbox.instance = Inbox.of([n]);
    addTearDown(() => Inbox.instance = was);
    expect(inAWorkspace(n.chats.firstWhere((c) => c.id == 'T1-C1')), isTrue);
    ListPhone(const [])..install();
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const ConversationsScreen(), AppState());
    expect(find.text('#general'), findsNothing);
    expect(find.text('Jo Bloggs'), findsNothing);
    await tester.enterText(find.byType(EditableText).first, 'gen');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('#general'), findsOneWidget, reason: 'a search still finds a workspace\'s chats');
    n.dispose();
  });

  testWidgets('an app\'s message has its cards under it: an alert\'s colour, title, fields and links, and a resolved one changes in place', (tester) async {
    final h = await SpaceHarness.load(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    for (final dark in [false, true]) {
      final helper = FakeHelper()..linked = true;
      helper.answer = (r) => switch (r['op']) {
            'workspaces' => [acme],
            'chats' => [{'id': 'T1-C9', 'title': '#staging-alerts', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'staging-alerts', 'member': true}],
            _ => null,
          };
      final n = AccountHelper(slackService, link: () async => helper, folder: '${dir.path}/cards-$dark');
      await tester.runAsync(() async {
        await n.start(AppState());
        await settle();
        helper.event({
          'ev': 'message', 'chat': 'T1-C9', 'group': true, 'id': '1700000100.000000', 'from': 'B9', 'name': 'Staging alerts', 'mine': false,
          'ts': 1765290000000, 'text': 'P1 ALARM: Mark Divergence', 'media': [], 'cards_only': true,
          'cards': [
            {
              'color': '#e01e5a', 'pretext': 'P1 ALARM', 'title': 'Mark Divergence', 'link': 'https://grafana.example/d/1',
              'text': 'Mark price diverged from index by 2.4% for 5 minutes.',
              'fields': [{'title': 'Market', 'value': 'BTC-PERP', 'short': true}, {'title': 'Env', 'value': 'staging', 'short': true}, {'title': 'Threshold', 'value': '1.5%', 'short': true}],
              'footer': 'Grafana', 'ts': 1765289990000,
              'buttons': [{'text': 'Runbook', 'url': 'https://wiki.example/rb'}, {'text': 'Dashboard', 'url': 'https://grafana.example/d/1'}],
            },
          ],
        });
        helper.event({
          'ev': 'message', 'chat': 'T1-C9', 'group': true, 'id': '1700000200.000000', 'from': 'B9', 'name': 'Staging alerts', 'mine': false,
          'ts': 1765290060000, 'text': '⚠️ P1 ALARM: Relayer Contract Error', 'media': [],
          'cards': [
            {'title': 'Relayer Contract Error', 'text': 'Reverts on submitBatch since 14:02', 'fields': [{'title': 'Severity', 'value': 'P1', 'short': true}, {'title': 'Chain', 'value': 'Monad testnet', 'short': true}], 'footer': 'staging  ·  alertmanager'},
          ],
        });
        await settle();
      });
      final m = n.messagesOf('T1-C9');
      expect(m.first.cards.single.fields.length, 3);
      expect(m.first.shownText, '', reason: 'the fallback is for the preview; the card says it');
      expect(m.last.shownText, '⚠️ P1 ALARM: Relayer Contract Error');
      expect(n.chats.single.snippet, contains('Relayer Contract Error'));

      await h.shoot(tester, InboxChatScreen(network: n, chatId: 'T1-C9'), 'slack-alert-cards', dark: dark);
      expect(find.byType(InboxCardView), findsNWidgets(2));
      expect(find.text('Mark Divergence'), findsOneWidget);
      expect(find.text('BTC-PERP'), findsOneWidget);
      expect(find.text('Runbook'), findsOneWidget);
      expect(find.text('P1 ALARM: Mark Divergence'), findsNothing, reason: 'not said twice');

      // Resolved: the app rewrites its card, and the one on screen changes.
      await tester.runAsync(() async {
        helper.event({'ev': 'cards', 'chat': 'T1-C9', 'target': '1700000100.000000', 'cards_only': true,
          'cards': [{'color': '#2eb67d', 'title': 'Resolved: Mark Divergence', 'footer': 'Grafana'}]});
        await settle();
      });
      await tester.pump();
      expect(find.text('Resolved: Mark Divergence'), findsOneWidget);
      expect(find.text('BTC-PERP'), findsNothing);
      n.dispose();
    }
  });

  test('online in Uplink is online in Slack: the helper is told as the person comes and goes', () async {
    final helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) { 'workspaces' => [acme], 'chats' => const [], _ => null };
    onlineInUplink.value = true;
    final n = AccountHelper(slackService, link: () async => helper, folder: '${dir.path}/online');
    await n.start(AppState());
    await settle();
    List<Object?> said() => [for (final r in helper.asked) if (r['op'] == 'active') r['on']];
    expect(said(), [true], reason: 'said once signed in');
    onlineInUplink.value = false;
    await settle();
    onlineInUplink.value = true;
    await settle();
    expect(said(), [true, false, true]);
    n.dispose();
    onlineInUplink.value = false;
    await settle();
    expect(said(), [true, false, true], reason: 'nothing once gone');
    onlineInUplink.value = true;
  });
}
