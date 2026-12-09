import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/telegram.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/group_drawer.dart';
import 'package:ghost_messaging/ui/group_members.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';

/// A Telegram group's members, from the Members button in its header (lib/ui/group_members.dart; Matt, 2026-12-09:
/// "add the ability to view a members list on telegram group chats").
class _Net extends InboxNetwork {
  _Net(this.details, {this.lists = true, this.group = true});
  GroupDetails? details;
  final bool lists;
  final bool group;
  Object? refuse;
  int asked = 0;

  @override
  String get id => 'telegram';
  @override
  String get name => 'Telegram';
  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => null;
  @override
  List<InboxChat> get chats => [InboxChat(network: 'telegram', id: 'g1', title: 'Weekend crew', date: DateTime(2026, 12, 9, 12), snippet: 'tent is packed', group: group)];
  @override
  List<InboxContact> get contacts => const [];
  @override
  List<InboxMessage> messagesOf(String chatId) => const [];
  @override
  Future<void> load(String chatId, {bool older = false}) async {}
  @override
  Future<void> send(String chatId, String text) async {}
  @override
  Future<void> markRead(String chatId) async {}
  @override
  set watching(String? chatId) {}
  @override
  Future<void> start(AppState app) async {}
  @override
  Future<void> signOut() async {}

  @override
  bool get listsGroupMembers => lists;

  @override
  Future<GroupDetails?> groupDetails(String chatId) async {
    asked++;
    if (refuse != null) throw refuse!;
    return details;
  }
}

/// The crew as Telegram gives it: an owner, an admin, this account and two more, of [total] in all.
GroupDetails _crew({int? total}) => telegramGroupDetails(
      chat: {'title': 'Weekend crew', 'permissions': {'can_invite_users': true}},
      mine: {'@type': 'chatMemberStatusMember'},
      people: [
        {'id': '1', 'name': 'Jo Park', 'number': '15550001111', 'status': 'chatMemberStatusCreator'},
        {'id': '2', 'name': 'Sam Rivera', 'status': 'chatMemberStatusAdministrator'},
        {'id': '3', 'name': 'Matt', 'status': 'chatMemberStatusMember', 'me': true},
        {'id': '4', 'name': 'Priya Shah', 'status': 'chatMemberStatusMember'},
        {'id': '5', 'name': 'Lee Chen', 'status': 'chatMemberStatusMember'},
      ],
      memberCount: total,
    );

Finder _inGroup(String title) => find.textContaining(title, findRichText: true);

void main() {
  test('the list heads its people: the owner, the admins, everyone else, each in the network\'s order', () {
    final groups = groupMemberGroups(_crew().people);
    expect([for (final g in groups) g.title], ['Owner', 'Admins', 'Members']);
    expect([for (final g in groups) [for (final p in g.people) p.name]], [
      ['Jo Park'],
      ['Sam Rivera'],
      ['Matt', 'Priya Shah', 'Lee Chen'],
    ]);
    // No heading for a group nobody is in.
    expect([for (final g in groupMemberGroups(const [GroupPerson(id: 'a', name: 'A')])) g.title], ['Members']);
  });

  test('Telegram says how many are in a supergroup where it lists only some', () {
    expect(_crew().memberCount, isNull);
    expect(_crew(total: 1200).memberCount, 1200);
  });

  testWidgets('a Telegram group\'s header has Members, which opens who is in it; a press on someone opens the group\'s drawer', (tester) async {
    final sheet = await loadSheet(tester);
    final net = _Net(_crew());
    await pumpScreen(tester, sheet, InboxChatScreen(network: net, chatId: 'g1'), AppState());

    final button = find.byKey(const ValueKey('group-members'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await settle(tester);

    expect(find.byType(GroupMembersList), findsOneWidget);
    expect(net.asked, 1);
    expect(find.text('Members'), findsWidgets);
    expect(find.text('Weekend crew'), findsWidgets);
    expect(_inGroup('OWNER — 1'), findsOneWidget);
    expect(_inGroup('ADMINS — 1'), findsOneWidget);
    expect(_inGroup('MEMBERS — 3'), findsOneWidget);
    for (final id in ['1', '2', '3', '4', '5']) {
      expect(find.byKey(ValueKey('group-member-$id')), findsOneWidget);
    }
    // One's own row says so; a shared number is shown.
    expect(find.descendant(of: find.byKey(const ValueKey('group-member-3')), matching: find.text('You')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('group-member-1')), matching: find.text('+15550001111')), findsOneWidget);
    // Everyone is listed: no "showing" line.
    expect(find.byKey(const ValueKey('group-members-shown')), findsNothing);

    // Owner first, then admins, then everyone else, down the drawer.
    double top(String id) => tester.getTopLeft(find.byKey(ValueKey('group-member-$id'))).dy;
    expect(top('1') < top('2') && top('2') < top('3') && top('3') < top('4'), isTrue);

    await tester.tap(find.byKey(const ValueKey('group-member-4')));
    await settle(tester);
    expect(find.byType(GroupMembersList), findsNothing);
    expect(find.byType(GroupDrawer), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a supergroup listed in part says how many of how many', (tester) async {
    final sheet = await loadSheet(tester);
    final net = _Net(_crew(total: 1200));
    await pumpScreen(tester, sheet, InboxChatScreen(network: net, chatId: 'g1'), AppState());
    await tester.tap(find.byKey(const ValueKey('group-members')));
    await settle(tester);
    expect(find.text('Showing 5 of 1200 members'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the network\'s reason is said where it could not list them', (tester) async {
    final sheet = await loadSheet(tester);
    final net = _Net(_crew())..refuse = StateError('CHAT_ADMIN_REQUIRED');
    await pumpScreen(tester, sheet, InboxChatScreen(network: net, chatId: 'g1'), AppState());
    await tester.tap(find.byKey(const ValueKey('group-members')));
    await settle(tester);
    expect(find.text('CHAT_ADMIN_REQUIRED'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('no Members for a chat with one person, nor on a network that lists no group\'s people', (tester) async {
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, InboxChatScreen(network: _Net(_crew(), group: false), chatId: 'g1'), AppState());
    expect(find.byKey(const ValueKey('group-members')), findsNothing);
    await pumpScreen(tester, sheet, InboxChatScreen(network: _Net(_crew(), lists: false), chatId: 'g1'), AppState());
    expect(find.byKey(const ValueKey('group-members')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('right to left, each face is at the right and its name to its left', (tester) async {
    final sheet = await loadSheet(tester);
    final net = _Net(_crew());
    await pumpScreen(tester, sheet, InboxChatScreen(network: net, chatId: 'g1'), AppState(), direction: TextDirection.rtl);
    await tester.tap(find.byKey(const ValueKey('group-members')));
    await settle(tester);
    final row = find.byKey(const ValueKey('group-member-4'));
    final name = tester.getRect(find.descendant(of: row, matching: find.text('Priya Shah')));
    final rowRect = tester.getRect(row);
    expect(rowRect.right - name.right, greaterThan(34));
    expect(name.right, lessThan(rowRect.right));
    await tester.pump(const Duration(seconds: 1));
  });

  // Drawn into test/shots/ with `--update-goldens`: a phone and a computer, light and dark, and mirrored.
  for (final (wide, size) in [(false, const Size(412, 892)), (true, const Size(1100, 760))]) {
    for (final dark in [false, true]) {
      for (final rtl in [false, true]) {
        testWidgets('members drawn, ${wide ? 'wide' : 'phone'} ${dark ? 'dark' : 'light'}${rtl ? ' rtl' : ''}', (tester) async {
          if (!autoUpdateGoldenFiles) return;
          await tester.runAsync(_fonts);
          final sheet = await loadSheet(tester);
          final state = AppState()..setTheme(dark ? 'dark' : 'light');
          tester.view.physicalSize = size * 2.0;
          tester.view.devicePixelRatio = 2.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(AppScope(
            state: state,
            child: WidgetsApp(
              color: const Color(0xFF4F5BD5),
              debugShowCheckedModeBanner: false,
              pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
              builder: (context, child) => Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: GlacierTheme(
                  sheet: sheet,
                  attrs: ghostAttrs(state, wide ? 'desktop' : 'mobile'),
                  typography: ghostTypography('noto'),
                  child: InkOverrides(child: GlacierToastProvider(child: child!)),
                ),
              ),
              home: InboxChatScreen(network: _Net(_crew(total: 1200)), chatId: 'g1'),
            ),
          ));
          await settle(tester);
          await tester.tap(find.byKey(const ValueKey('group-members')));
          await settle(tester);
          await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/group-members-${wide ? 'wide' : 'phone'}-${dark ? 'dark' : 'light'}${rtl ? '-rtl' : ''}.png'));
          await tester.pump(const Duration(seconds: 1));
        });
      }
    }
  }
}

Future<void> _fonts() async {
  for (final (name, file) in [('Inter Variable', 'assets/fonts/InterVariable-latin.ttf'), ('JetBrains Mono Variable', 'assets/fonts/JetBrainsMonoVariable-latin.ttf'), ('Arimo', 'assets/fonts/ArimoVariable.ttf'), ('Ghost Emoji Noto', 'assets/emoji/NotoColor.ttf')]) {
    await (FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)))).load();
  }
}
