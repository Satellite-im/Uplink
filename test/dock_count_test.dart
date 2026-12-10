import 'dart:io';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';

import 'support/list_harness.dart';

/// Matt, 2026-12-07: "For some reason I have two stuck notifications in uplink all is marked as read but i still see
/// two notifications". The Mac's dock said 2: two archived texts nobody had read. Beside the rail, which has no
/// Archive ring, nothing showed them but the Archived row under the last conversation of Messages, and Mark all read
/// is Messages' own. The dock now adds up the numbers the navigation wears (AppShellState.dockCount): Messages' and
/// each circle's, and the archive's only where an Archive ring wears it.
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Friends by username with nobody to reach: the list kept here, a directory that knows each one asking, and the
/// greetings in the clear a request comes in as.
class _Port implements BuddiesPort {
  _Port(this.list);

  String list;
  final Map<String, ({String id, String key})> directory = {};
  final hellos = StreamController<({String from, Envelope envelope})>.broadcast();

  @override
  Future<({String id, String key})> me() async => (id: 'a' * 32, key: 'me');
  @override
  String? get username => 'riley';
  @override
  String get displayName => 'Riley';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => directory[username];
  @override
  Future<void> keep(String json) async => list = json;
  @override
  Future<String> kept() async => list;
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => true;
  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => hellos.stream;
}

void main() {
  group('friend requests', _requestsMain);
  _unreadMain();
}

/// Matt, 2026-12-10: "New friend requests don't update notification badge on the dock icon or on the contacts /
/// friends page button". The requests waiting for an answer are on the Contacts ring and on the dock, paired with a
/// phone as here or not, as they come and as they are answered; those this person sent are not.
void _requestsMain() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  late List<int> docked;
  late Buddies was;

  setUp(() {
    ListPhone([ListPhone.conversation(1, '+15550001', 'hey', name: 'Maya')]).install();
    docked = [];
    was = Buddies.instance;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/system'), (call) async {
      if (call.method == 'badge') docked.add(((call.arguments as Map)['count'] as num).toInt());
      return null;
    });
  });
  tearDown(() {
    Buddies.instance = was;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/system'), null);
  });

  for (final style in [NavStyle.rail, NavStyle.dock]) {
    testWidgets('a friend request waiting is on the Contacts ring and the dock, as it comes and goes (${style.name})', (tester) async {
      final sam = NetKeys.generate(), theo = NetKeys.generate();
      // One request asked of this person, kept from before, and one this person sent, which waits on someone else.
      final port = _Port(jsonEncode([
        Buddy(username: 'sam', id: sam.id, key: base64Encode(sam.public), name: 'Sam', state: 'invited', at: 1).toJson(),
        Buddy(username: 'jo', id: 'b' * 32, key: 'jo', name: 'Jo', state: 'asked', at: 2).toJson(),
      ]));
      final b = Buddies(port);
      Buddies.instance = b;
      await tester.runAsync(b.start);

      final sheet = await loadSheet(tester);
      final app = AppState()..set(NavStyle.pref, style.name);
      await pumpScreen(tester, sheet, const AppShell(), app, platform: 'desktop', size: const Size(1100, 800));
      await later(tester);
      final shell = tester.state<AppShellState>(find.byType(AppShell));
      final ring = _key(style == NavStyle.rail ? 'rail-contacts' : 'nav-contacts');
      expect(ring, findsOneWidget);

      // On start: Sam's, not the one sent to Jo.
      expect(find.descendant(of: ring, matching: find.text('1')), findsOneWidget, reason: 'the ring wears the request waiting');
      expect(shell.dockCount, 1);
      if (Platform.isMacOS) expect(docked.last, 1);

      // A request comes: on the ring and the dock at once.
      port.directory['theo'] = (id: theo.id, key: base64Encode(theo.public));
      await tester.runAsync(() async {
        port.hellos.add((from: theo.id, envelope: Envelope(kind: 'hello', body: {'buddy': 'ask', 'k': base64Encode(theo.public), 'u': 'theo', 'n': 'Theo'})));
        for (var i = 0; i < 50 && b.waiting < 2; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await later(tester);
      expect(b.waiting, 2);
      expect(find.descendant(of: ring, matching: find.text('2')), findsOneWidget);
      expect(shell.dockCount, 2);
      if (Platform.isMacOS) expect(docked.last, 2);

      // Declined, then accepted: nothing waits, nothing on the ring or the dock.
      await tester.runAsync(() => b.decline(b.requests.firstWhere((r) => r.username == 'sam')));
      await later(tester);
      expect(find.descendant(of: ring, matching: find.text('1')), findsOneWidget);
      expect(shell.dockCount, 1);
      await tester.runAsync(() => b.accept(b.requests.single));
      await later(tester);
      expect(b.waiting, 0);
      expect(find.descendant(of: ring, matching: find.text('1')), findsNothing);
      expect(shell.dockCount, 0);
      if (Platform.isMacOS) expect(docked.last, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      b.dispose();
    });
  }
}

void _unreadMain() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  late ListPhone phone;

  /// What was put on the dock icon, in order: on a Mac, where the tests' device is one (PlatformInfo is `dart:io`'s).
  late List<int> docked;

  setUp(() {
    // As it was: nothing unread in Messages, and two archived conversations, days old, that are.
    phone = ListPhone([
      ListPhone.conversation(1, '+15550001', 'hey', name: 'Maya'),
      ListPhone.conversation(2, '+15550002', 'see you then', name: 'Sam'),
      ListPhone.conversation(3, '+15550003', 'Your order has shipped', name: 'Riley', archived: true, unread: true, minutes: 2900),
      ListPhone.conversation(4, '+15550004', 'Your order has shipped', name: 'Jo', archived: true, unread: true, minutes: 2900),
    ])..install();
    docked = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/system'), (call) async {
      if (call.method == 'badge') docked.add(((call.arguments as Map)['count'] as num).toInt());
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/system'), null));

  Future<AppState> frame(WidgetTester tester, NavStyle style) async {
    final sheet = await loadSheet(tester);
    final app = AppState()..set(NavStyle.pref, style.name);
    await pumpScreen(tester, sheet, const AppShell(), app, platform: 'desktop', size: const Size(1100, 800));
    await later(tester);
    return app;
  }

  AppShellState shell(WidgetTester tester) => tester.state<AppShellState>(find.byType(AppShell));

  testWidgets('beside the rail, archived conversations nobody has read are not on the dock', (tester) async {
    await frame(tester, NavStyle.rail);
    // They are still said where the archive is: the row at the foot of Messages, two archived and two of them unread.
    expect(find.descendant(of: _key('archived-row'), matching: find.text(' (2)')), findsOneWidget);
    expect(find.descendant(of: _key('archived-row-unread'), matching: find.text('2')), findsOneWidget);
    expect(shell(tester).archiveUnread, 2);
    // No ring wears them, and the dock counts what the rings wear.
    expect(_key('rail-archive'), findsNothing);
    expect(shell(tester).messagesUnread.value, 0);
    expect(shell(tester).dockCount, 0, reason: 'everything the rail shows is read');
    if (Platform.isMacOS) expect(docked.where((n) => n != 0), isEmpty, reason: 'the dock icon never wore them: $docked');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mark all read leaves the dock with nothing, the archive unread or not', (tester) async {
    phone.conversations.firstWhere((c) => c['id'] == 1)['unread'] = true;
    await frame(tester, NavStyle.rail);
    expect(shell(tester).messagesUnread.value, 1);
    expect(shell(tester).dockCount, 1, reason: 'Maya\'s, in Messages');

    await tester.tap(find.text('Mark all read'));
    await later(tester);
    expect(phone.asked, contains('markRead 1'));
    expect(phone.asked.where((a) => a == 'markRead 3' || a == 'markRead 4'), isEmpty, reason: 'the archive is not Messages\' to read');
    expect(shell(tester).messagesUnread.value, 0);
    expect(shell(tester).archiveUnread, 2);
    expect(shell(tester).dockCount, 0, reason: 'all of Messages is read, so the dock says nothing');
    if (Platform.isMacOS) expect(docked.last, 0);
    if (Platform.isMacOS) expect(docked.where((n) => n > 1), isEmpty, reason: 'never Messages\' one and the archive\'s two: $docked');
    expect(tester.takeException(), isNull);
  });

  for (final style in [NavStyle.dock, NavStyle.classic]) {
    testWidgets('under the pills the Archive ring wears them, and so does the dock (${style.name})', (tester) async {
      await frame(tester, style);
      final ring = _key('nav-archive');
      expect(ring, findsOneWidget);
      expect(find.descendant(of: ring, matching: find.text('2')), findsOneWidget);
      expect(shell(tester).dockCount, 2, reason: 'what the Archive ring says');
      if (Platform.isMacOS) expect(docked.last, 2);

      // Read (in the archive, or on the phone): off the ring and off the dock.
      for (final c in phone.conversations) {
        c['unread'] = false;
      }
      await shell(tester).countArchivedUnread();
      await later(tester);
      expect(shell(tester).dockCount, 0);
      if (Platform.isMacOS) expect(docked.last, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the navigation changed for the rail, the dock lets the archive go with the ring', (tester) async {
    final app = await frame(tester, NavStyle.dock);
    expect(shell(tester).dockCount, 2);
    app.set(NavStyle.pref, NavStyle.rail.name);
    await later(tester);
    expect(_key('nav-archive'), findsNothing);
    expect(shell(tester).dockCount, 0);
    if (Platform.isMacOS) expect(docked.last, 0, reason: 'told as the navigation changed, not at the next message: $docked');

    // And back: the ring is there again, and its number is the dock's.
    app.set(NavStyle.pref, NavStyle.dock.name);
    await later(tester);
    expect(shell(tester).dockCount, 2);
    if (Platform.isMacOS) expect(docked.last, 2);
    expect(tester.takeException(), isNull);
  });
}

/// Long enough for the list to read a change again (ConversationFeed's settle and settleMost) and for the archive to
/// be counted after it.
Future<void> later(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
