import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/ui/blocking.dart';

import 'support/space_call_harness.dart';

/// Blocking and unblocking someone, the same for texts, Telegram and Signal (lib/ui/blocking.dart; Matt, 2026-11-17:
/// "Make sure the UIs are unified across SMS Telegram and Signal"): asked first, then blocked where they are (the
/// phone for a number, the network for its person) and the chat with them archived, then said. Unblocking archives
/// nothing. A network that refuses says why, in its own words. Being able to block someone abusive in one step is App
/// Review 1.2's. The Blocked list itself is drawn by test/blocking_screens_test.dart.
void main() {
  late List<MethodCall> phone;
  late List<Map<String, Object?>> blockedOnPhone;
  late _Net net;

  setUp(() {
    phone = [];
    blockedOnPhone = [];
    net = _Net()..listStore = AppState();
    Inbox.instance = Inbox.of([net]);
  });

  tearDown(() => Inbox.instance = Inbox.of(const []));

  /// The app's screens with nothing on them, and the context a menu is opened from.
  Future<BuildContext> screens(WidgetTester tester) async {
    final h = await SpaceHarness.load(tester);
    // The phone, answered here once the harness has put in its own answer of nothing.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      phone.add(call);
      return switch (call.method) {
        'blockedNumbers' => blockedOnPhone,
        'searchContacts' => const [],
        _ => null,
      };
    });
    late BuildContext context;
    await h.shoot(tester, Builder(builder: (c) => const SizedBox.expand()), 'block-flows', dir: '../build/test-shots');
    context = tester.element(find.byType(SizedBox).last);
    return context;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// What the phone was asked to block, unblock or archive (its choices being kept, and its lists read, are not that).
  List<String> calls() => [for (final c in phone) if (c.method == 'setBlocked' || c.method == 'archive') '${c.method} ${c.arguments}'];

  testWidgets('a network\'s person: asked, blocked on the network, the chat archived, and said', (tester) async {
    final context = await screens(tester);
    var done = 0;
    confirmBlock(context, BlockTarget.network(net, 'c7', 'Jo Park'), done: () => done++);
    await settle(tester);
    expect(find.text('Block Jo Park? Telegram will stop their messages and calls, on all your devices.'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await settle(tester);
    expect(net.done, ['block c7 Jo Park true', 'archive c7 true']);
    expect(net.isBlocked('c7'), isTrue);
    expect(find.text('Blocked and archived'), findsOneWidget);
    expect(done, 1);
    expect(calls(), isEmpty, reason: 'the phone has nothing to do with a Telegram person');
  });

  testWidgets('unblocked: off the network\'s list, nothing archived or brought back', (tester) async {
    final context = await screens(tester);
    net.keepBlocked('c7', name: 'Jo Park');
    confirmUnblock(context, BlockTarget.network(net, 'c7', 'Jo Park'));
    await settle(tester);
    expect(find.text('Unblock Jo Park? Their messages and calls will reach you again.'), findsOneWidget);
    await tester.tap(find.text('Unblock'));
    await settle(tester);
    expect(net.done, ['block c7 Jo Park false']);
    expect(net.isBlocked('c7'), isFalse);
    expect(find.text('Unblocked'), findsOneWidget);
  });

  testWidgets('a network that refuses says why in its own words, and the person stays as they were', (tester) async {
    final context = await screens(tester);
    net.refuse = 'PEER_ID_INVALID';
    await setBlock(context, BlockTarget.network(net, 'c7', 'Jo Park'), true);
    await settle(tester);
    expect(find.text('Couldn\'t block: PEER_ID_INVALID'), findsOneWidget);
    expect(net.done, isEmpty, reason: 'not archived either');
    expect(net.isBlocked('c7'), isFalse);
  });

  testWidgets('a number is blocked by the phone and its conversation archived; without a conversation, only blocked', (tester) async {
    final context = await screens(tester);
    await setBlock(context, const BlockTarget.number('+15550100123', 'Unknown caller', thread: 42), true);
    await settle(tester);
    expect(calls(), ['setBlocked {address: +15550100123, blocked: true}', 'archive {thread: 42, archived: true}']);
    phone.clear();
    await setBlock(context, const BlockTarget.number('+15550100456', '+15550100456'), true);
    await setBlock(context, const BlockTarget.number('+15550100123', 'Unknown caller', thread: 42), false);
    await settle(tester);
    expect(calls(), ['setBlocked {address: +15550100456, blocked: true}', 'setBlocked {address: +15550100123, blocked: false}']);
  });

  test('each kind says what blocking does there', () {
    String does(String id) => BlockTarget.network(_Net(id: id, name: id), 'x', 'Jo').does;
    expect(does('signal'), 'Signal will stop their messages and calls, on your phone too.');
    expect(does('matrix'), 'Uplink will hide them here; Matrix itself is not told.');
    expect(does('slack'), 'Their messages won\'t show here.');
    expect(const BlockTarget.number('+1555', 'Jo').does, 'Android will stop their texts and calls before they reach you.');
    expect(const BlockTarget.number('+1555', 'Jo').where, 'Texts');
    expect(BlockTarget.network(net, 'x', 'Jo').where, 'Telegram');
  });

  testWidgets('a long press on a number already blocked on the phone offers Unblock: the same number however it is written', (tester) async {
    final context = await screens(tester);
    blockedOnPhone = [
      {'address': '(555) 010-0123'},
    ];
    await showPersonBlock(context, const BlockTarget.number('+1 555 010 0123', 'Unknown caller'));
    await settle(tester);
    expect(find.text('Unknown caller · Texts'), findsOneWidget);
    expect(find.text('Unblock'), findsOneWidget);
    expect(find.text('Block'), findsNothing);
  });

  testWidgets('a long press on a network\'s person offers Block until they are, then Unblock', (tester) async {
    final context = await screens(tester);
    await showPersonBlock(context, BlockTarget.network(net, 'c7', 'Jo Park'));
    await settle(tester);
    expect(find.text('Jo Park · Telegram'), findsOneWidget);
    expect(find.text('Block'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await settle(tester);
    await tester.tap(find.text('Block'));
    await settle(tester);
    expect(net.isBlocked('c7'), isTrue);
    await showPersonBlock(context, BlockTarget.network(net, 'c7', 'Jo Park'));
    await settle(tester);
    expect(find.text('Unblock'), findsOneWidget);
  });
}

/// A network that blocks people itself, keeping what it was asked to do.
class _Net extends InboxNetwork {
  _Net({this.id = 'telegram', this.name = 'Telegram'});
  @override
  final String id;
  @override
  final String name;
  final done = <String>[];

  /// The network's reason for refusing a block, where it does.
  String? refuse;

  @override
  bool get canBlock => true;

  @override
  Future<void> block(String chatId, {required String name, bool on = true}) async {
    if (refuse != null) throw StateError(refuse!);
    done.add('block $chatId $name $on');
    await super.block(chatId, name: name, on: on);
  }

  @override
  Future<void> archive(String chatId, bool archived) async {
    done.add('archive $chatId $archived');
    await super.archive(chatId, archived);
  }

  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => '@me';
  @override
  List<InboxChat> get chats => const [];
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
}
