import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/ui/workspace/workspace_pages.dart';

import 'inbox_account_helper_test.dart' show FakeHelper, settle;
import 'support/space_call_harness.dart';

/// A Slack workspace's own pages (lib/ui/workspace/workspace_pages.dart; Matt, 2026-12-08: "replicate a slack
/// workspace as a circle layout"): searching its messages, a channel's pins (and taking one off), its people (found as a
/// name is typed, and a channel's members page by page), and its custom emoji, found and copied by name. Each is asked
/// of a stand-in for the Slack helper speaking sidecar/slack/PROTOCOL.md; the channels page, a profile and the list are
/// test/slack_workspaces_test.dart's.
void main() {
  late Directory dir;
  late FakeHelper helper;
  late AccountHelper n;
  late List<String> copied;
  Object? Function(Map<String, Object?> r) answer = (_) => null;

  const acme = {'id': 'T1', 'name': 'Acme', 'domain': 'acme', 'url': 'https://acme.slack.com/', 'me': 'U1', 'my_name': 'Matt', 'connected': true};

  setUp(() => dir = Directory.systemTemp.createTempSync('workspace-pages-'));
  tearDown(() {
    n.dispose();
    dir.deleteSync(recursive: true);
  });

  /// The app's screens with Slack signed in to Acme, its helper answering [answer] beside what every start asks.
  Future<SpaceHarness> started(WidgetTester tester) async {
    final h = await SpaceHarness.load(tester);
    copied = [];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add('${(call.arguments as Map)['text']}');
      return null;
    });
    helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'workspaces' => [acme],
          'chats' => [
              {'id': 'T1-C1', 'title': '#general', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'general', 'member': true},
              {'id': 'T1-C4', 'title': '#design', 'group': true, 'team': 'T1', 'kind': 'channel', 'name': 'design', 'member': true},
            ],
          _ => answer(r),
        };
    n = AccountHelper(slackService, link: () async => helper, folder: dir.path);
    await tester.runAsync(() async {
      await n.start(AppState());
      await settle();
    });
    return h;
  }

  Future<void> heard(WidgetTester tester) async {
    await tester.runAsync(settle);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('search: nothing asked before words, each message found with who, where and when; none found is said', (tester) async {
    final today = DateTime.now();
    answer = (r) => switch (r['op']) {
          'search' => {
              'messages': r['query'] == 'plan'
                  ? [
                      {'chat': 'T1-C1', 'id': '2.0', 'from': 'U2', 'name': 'Jo', 'text': 'the plan for launch', 'ts': DateTime(today.year, today.month, today.day, 9, 5).millisecondsSinceEpoch},
                      {'chat': 'T1-C4', 'id': '3.0', 'from': 'U3', 'name': 'Sam', 'text': 'plan B', 'ts': DateTime(2025, 3, 4).millisecondsSinceEpoch},
                    ]
                  : [],
            },
          _ => null,
        };
    final h = await started(tester);
    await h.shoot(tester, WorkspaceSearchPage(network: n, workspace: 'T1'), 'workspace-search', dir: '../build/test-shots');
    expect(find.textContaining('"in:#channel" and "from:@someone" narrow it'), findsOneWidget);
    expect(helper.ops, isNot(contains('search')));
    await tester.enterText(find.byKey(const ValueKey('workspace-search-field')).last, ' plan ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await heard(tester);
    expect(helper.asked.lastWhere((r) => r['op'] == 'search')['query'], 'plan');
    expect(find.text('Jo · #general · 09:05'), findsOneWidget);
    expect(find.text('the plan for launch'), findsOneWidget);
    expect(find.text('Sam · #design · 4 Mar 2025'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('workspace-search-field')).last, 'zebra');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await heard(tester);
    expect(find.text('Nothing found'), findsOneWidget);
  });

  testWidgets('search opened with words asks at once; what Slack refuses is said plainly', (tester) async {
    answer = (r) => r['op'] == 'search' ? throw StateError('not_allowed_token_type') : null;
    final h = await started(tester);
    await h.shoot(tester, WorkspaceSearchPage(network: n, workspace: 'T1', initial: 'launch'), 'workspace-search', dir: '../build/test-shots');
    await heard(tester);
    expect(helper.asked.lastWhere((r) => r['op'] == 'search')['query'], 'launch');
    expect(find.text('not_allowed_token_type'), findsOneWidget, reason: 'no "Bad state:" before Slack\'s own words');
  });

  testWidgets('a channel\'s pins: each with its menu to copy or take it off, and the list read again after', (tester) async {
    var pinned = [
      {'id': '1.0', 'from': 'U2', 'name': 'Jo', 'text': 'Read this first', 'ts': 1763200000000},
    ];
    answer = (r) => switch (r['op']) {
          'pins' => {'messages': pinned},
          'pin' => () {
              pinned = [];
              return null;
            }(),
          _ => null,
        };
    final h = await started(tester);
    await h.shoot(tester, WorkspacePinsPage(network: n, chatId: 'T1-C1'), 'workspace-pins', dir: '../build/test-shots');
    await heard(tester);
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.text('Read this first'), findsOneWidget);
    await tester.longPress(find.byKey(const ValueKey('pin-1.0')));
    await heard(tester);
    await tester.tap(find.text('Copy'));
    await heard(tester);
    expect(copied, ['Read this first']);
    await tester.longPress(find.byKey(const ValueKey('pin-1.0')));
    await heard(tester);
    await tester.tap(find.text('Unpin'));
    await heard(tester);
    final unpin = helper.asked.lastWhere((r) => r['op'] == 'pin');
    expect([unpin['to'], unpin['target'], unpin['remove']], ['T1-C1', '1.0', true]);
    expect(find.text('Nothing is pinned here. Pin a message from its menu.'), findsOneWidget);
  });

  testWidgets('people are found as a name is typed, once the typing stops, and asked whether they are on', (tester) async {
    answer = (r) => switch (r['op']) {
          'people' => [
              for (final p in [
                {'id': 'U2', 'name': 'Jo Bloggs', 'handle': 'jo'},
                {'id': 'U3', 'name': 'Sam Lee', 'handle': 'sam'},
                {'id': 'B1', 'name': 'Deploy bot', 'handle': 'deploy', 'bot': true},
              ])
                if ('${p['name']}'.toLowerCase().contains('${r['query']}'.toLowerCase())) p,
            ],
          'presence' => {for (final w in r['who'] as List) '$w': w == 'U2' ? 'active' : 'away'},
          _ => null,
        };
    final h = await started(tester);
    await h.shoot(tester, WorkspaceMembersPage(network: n, workspace: 'T1'), 'workspace-people', dir: '../build/test-shots');
    await heard(tester);
    for (final who in ['U2', 'U3', 'B1']) {
      expect(find.byKey(ValueKey('people-row-$who')), findsOneWidget);
    }
    expect(helper.asked.lastWhere((r) => r['op'] == 'presence')['who'], ['U2', 'U3'], reason: 'a bot is never asked about');
    expect(n.memberPresence('U2'), 'active');

    final asked = helper.ops.where((o) => o == 'people').length;
    await tester.enterText(find.byKey(const ValueKey('people-search')).last, 'j');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byKey(const ValueKey('people-search')).last, 'jo');
    await tester.pump(const Duration(milliseconds: 350));
    await heard(tester);
    expect(helper.ops.where((o) => o == 'people').length, asked + 1, reason: 'one ask for what was typed, once it stopped');
    expect(helper.asked.lastWhere((r) => r['op'] == 'people')['query'], 'jo');
    expect(find.byKey(const ValueKey('people-row-U2')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-row-U3')), findsNothing);
  });

  testWidgets('a channel\'s members come a page at a time, filtered here as a name is typed', (tester) async {
    answer = (r) => switch (r['op']) {
          'channel_members' => r['cursor'] == null
              ? {'members': [{'id': 'U2', 'name': 'Jo Bloggs', 'handle': 'jo', 'presence': 'active'}], 'next': 'c2'}
              : {'members': [{'id': 'U3', 'name': 'Sam Lee', 'handle': 'sam', 'presence': 'away'}], 'next': ''},
          _ => null,
        };
    final h = await started(tester);
    await h.shoot(tester, WorkspaceMembersPage(network: n, workspace: 'T1', channel: 'T1-C1'), 'workspace-members', dir: '../build/test-shots');
    await heard(tester);
    expect(find.text('Members of #general'), findsOneWidget);
    expect(find.byKey(const ValueKey('people-row-U2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('people-more')));
    await heard(tester);
    expect(helper.asked.lastWhere((r) => r['op'] == 'channel_members')['cursor'], 'c2');
    expect(find.byKey(const ValueKey('people-row-U3')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-more')), findsNothing, reason: 'nothing more to show');
    expect(helper.ops, isNot(contains('presence')), reason: 'each said whether they were on with the page');
    final pages = helper.ops.where((o) => o == 'channel_members').length;
    await tester.enterText(find.byKey(const ValueKey('people-search')).last, 'sam');
    await tester.pump(const Duration(milliseconds: 400));
    await heard(tester);
    expect(find.byKey(const ValueKey('people-row-U3')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-row-U2')), findsNothing);
    expect(helper.ops.where((o) => o == 'channel_members').length, pages, reason: 'a channel\'s members are filtered here, not asked again');
  });

  testWidgets('custom emoji: found by name with or without colons, and copied as Slack writes them', (tester) async {
    answer = (r) => switch (r['op']) {
          'emoji' => [
              {'name': 'partyparrot', 'url': ''},
              {'name': 'shipit', 'url': ''},
              {'name': 'parrotdad', 'url': '', 'alias': 'partyparrot'},
            ],
          _ => null,
        };
    final h = await started(tester);
    await h.shoot(tester, WorkspaceEmojiPage(network: n, workspace: 'T1'), 'workspace-emoji', dir: '../build/test-shots');
    await heard(tester);
    for (final e in ['partyparrot', 'shipit', 'parrotdad']) {
      expect(find.byKey(ValueKey('emoji-$e')), findsOneWidget);
    }
    await tester.enterText(find.byKey(const ValueKey('emoji-search')).last, ':parrot');
    await tester.pump();
    expect(find.byKey(const ValueKey('emoji-partyparrot')), findsOneWidget);
    expect(find.byKey(const ValueKey('emoji-parrotdad')), findsOneWidget);
    expect(find.byKey(const ValueKey('emoji-shipit')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('emoji-partyparrot')));
    await heard(tester);
    expect(copied, [':partyparrot:']);
    await tester.enterText(find.byKey(const ValueKey('emoji-search')).last, 'zzz');
    await tester.pump();
    expect(find.text('No custom emoji'), findsOneWidget);
  });
}
