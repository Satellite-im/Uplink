// Matt, 2026-12-02: "Please rework the sidebar with recent messages and how messages are marked as read and sorted in
// the sidebar, on some devices read messages that were sent days ago remain on the top among other issues, do deep
// testing on this and get it enterprise ready".
//
// What is open is read only while the app is in front of the person (lib/app_seen.dart, AppSeen.inFront). A
// conversation left open in a window behind others, or on a phone in a pocket, marked everything that came into it
// read as it came, with nobody looking; and now that what is read on one device is read on all of them
// (test/read_sync_test.dart), it would have been read everywhere. Here: a conversation of texts, a network's chat and a
// space's chat, each with the app in front, behind, and back; and a space's read mark as another device moves it.

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/mentions.dart' show Mention;
import 'package:ghost_messaging/net/crypto.dart' show NetKeys, NetCrypto;
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent, KeysSigner;
import 'package:ghost_messaging/sms.dart' show Person, Sms;
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/mention_alerts.dart';
import 'package:ghost_messaging/voice/channels.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/fake_friends.dart';
import 'support/list_harness.dart';

/// The phone, answering for one conversation of texts, with what the conversation's page asked of it in [asked]:
/// `open n` (the conversation in front, -1 for none) and `read n`.
class _Phone {
  final asked = <String>[];
  final texts = <Map<String, Object?>>[
    {'id': 1, 'kind': 'sms', 'address': '+15551230004', 'body': 'See you at 7', 'date': DateTime(2026, 12, 2, 9).millisecondsSinceEpoch, 'outgoing': false, 'state': 'received', 'read': true},
  ];

  void arrive(String body) => texts.insert(0, {'id': texts.length + 1, 'kind': 'sms', 'address': '+15551230004', 'body': body, 'date': DateTime(2026, 12, 2, 9, texts.length).millisecondsSinceEpoch, 'outgoing': false, 'state': 'received', 'read': false});

  void install() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      final args = (call.arguments as Map?) ?? const {};
      switch (call.method) {
        case 'status':
          return const {'isDefault': true, 'contacts': true, 'notifications': true, 'phone': true};
        case 'messages':
          return texts;
        case 'markRead':
          asked.add('read ${args['thread']}');
          return null;
        case 'setOpenThread':
          asked.add('open ${args['thread']}');
          return null;
        case 'e2e':
          return {'address': args['address'], 'state': 'none', 'verified': false, 'changed': false};
        case 'prefs':
          return <String, String>{};
        case 'ghostPeers':
        case 'netSmsAvailable':
          return false;
        default:
          return null;
      }
    });
  }
}

/// A Telegram signed in, held in memory, with each time a chat was marked read in [reads].
class _Network extends InboxNetwork {
  final reads = <String>[];
  final _messages = <InboxMessage>[InboxMessage(id: 'a-0', text: 'See you at 7', date: DateTime(2026, 12, 2, 9), mine: false)];

  void arrive(String text) {
    _messages.add(InboxMessage(id: 'a-${_messages.length}', text: text, date: DateTime(2026, 12, 2, 9, _messages.length), mine: false));
    notifyListeners();
  }

  @override
  String get id => 'telegram';
  @override
  String get name => 'Telegram';
  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => '@matt';
  @override
  List<InboxChat> get chats => [InboxChat(network: 'telegram', id: 'a', title: 'Maya', date: DateTime(2026, 12, 2, 9), snippet: '')];
  @override
  List<InboxMessage> messagesOf(String chatId) => _messages;
  @override
  Future<void> load(String chatId, {bool older = false}) async {}
  @override
  Future<void> send(String chatId, String text) async {}
  @override
  Future<void> markRead(String chatId) async => reads.add(chatId);
  @override
  set watching(String? chatId) {}
  @override
  Future<void> start(AppState app) async {}
  @override
  Future<void> signOut() async {}
}

class _NoRoute implements VoiceRoute {
  _NoRoute(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

final _base = DateTime(2026, 12, 2, 9).millisecondsSinceEpoch;

/// A space with ten messages in its chat, a minute apart, every other one Maya's; this device in it.
HangoutRoom _room(String name) {
  final keys = NetKeys.generate();
  final channel = VoiceChannel.make(name, owner: NetCrypto.hex(keys.public));
  final store = MemoryHangoutStore();
  store.keepMessages(channel.chatRoom, [
    for (var i = 0; i < 10; i++) HangoutMessage(id: '$i', from: i.isOdd ? keys.id : 'a', name: i.isOdd ? 'Me' : 'Maya', text: 'Line $i in $name', at: _base + i * 60000),
  ]);
  store.keepRoster(channel.chatRoom, Roster.first(channel.owner));
  return HangoutRoom(channel: channel, route: _NoRoute(keys.id), name: 'Me', signer: KeysSigner(keys), store: store);
}

/// Maya writes in [room], as its chat takes what comes.
void _says(HangoutRoom room, String words, int at) {
  room.messages = [...room.messages, HangoutMessage(id: 'new-$at', from: 'a', name: 'Maya', text: words, at: at)];
  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  room.notifyListeners();
}

/// Where the app is, moved only as an app can move (in front, on the screen without the keys, hidden, put away).
AppLifecycleState? _at;
void _go(WidgetTester tester, List<AppLifecycleState> path) {
  for (final s in path) {
    if (s == _at) continue;
    tester.binding.handleAppLifecycleStateChanged(s);
    _at = s;
  }
}

/// In front of the person; behind another window (or a phone's shade pulled down); put away altogether.
void _front(WidgetTester tester) => _go(tester, switch (_at) {
      AppLifecycleState.paused => const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed],
      AppLifecycleState.hidden => const [AppLifecycleState.inactive, AppLifecycleState.resumed],
      _ => const [AppLifecycleState.resumed],
    });
void _behind(WidgetTester tester) => _go(tester, const [AppLifecycleState.inactive]);
void _away(WidgetTester tester) => _go(tester, const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a conversation of texts is read while the app is in front, not behind another window, and on coming back', (tester) async {
    final sheet = await loadSheet(tester);
    final phone = _Phone()..install();
    _front(tester);
    addTearDown(() => _front(tester));
    await pumpScreen(tester, sheet, const ThreadScreen(key: ValueKey('t'), thread: 4, people: [Person(address: '+15551230004', name: 'Maya')]), AppState());
    expect(phone.asked, containsAll(['open 4', 'read 4']));

    // Another window takes the keys; the conversation stays on the screen behind it.
    phone.asked.clear();
    _behind(tester);
    await settle(tester);
    expect(phone.asked, ['open -1'], reason: 'the phone is told nothing is in front: what comes is unread, and notified');
    phone.asked.clear();
    phone.arrive('Are you there?');
    Sms.instance.changes.add(4);
    await settle(tester);
    expect(find.text('Are you there?'), findsOneWidget, reason: 'drawn, as the window can still be seen');
    expect(phone.asked.where((a) => a.startsWith('read')), isEmpty, reason: 'and read by nobody');

    // Back in front: read now.
    _front(tester);
    await settle(tester);
    expect(phone.asked, containsAll(['open 4', 'read 4']));

    // Put away altogether (a phone in a pocket), and back.
    phone.asked.clear();
    _away(tester);
    await settle(tester);
    phone.arrive('Hello?');
    Sms.instance.changes.add(4);
    await settle(tester);
    expect(phone.asked.where((a) => a.startsWith('read')), isEmpty);
    expect(phone.asked.where((a) => a == 'open 4'), isEmpty);
    _front(tester);
    await settle(tester);
    expect(phone.asked, containsAll(['open 4', 'read 4']));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a conversation opened with the app behind another window is not read until the app is in front', (tester) async {
    final sheet = await loadSheet(tester);
    final phone = _Phone()..install();
    _front(tester);
    addTearDown(() => _front(tester));
    _behind(tester);
    await pumpScreen(tester, sheet, const ThreadScreen(key: ValueKey('t2'), thread: 4, people: [Person(address: '+15551230004', name: 'Maya')]), AppState());
    expect(phone.asked.where((a) => a.startsWith('read')), isEmpty);
    expect(phone.asked.where((a) => a == 'open 4'), isEmpty);
    _front(tester);
    await settle(tester);
    expect(phone.asked, containsAll(['open 4', 'read 4']));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a network\'s chat is read while the app is in front, not behind another window, and on coming back', (tester) async {
    final sheet = await loadSheet(tester);
    _Phone().install();
    _front(tester);
    addTearDown(() => _front(tester));
    final n = _Network();
    await pumpScreen(tester, sheet, InboxChatScreen(network: n, chatId: 'a'), AppState());
    expect(n.reads, isNotEmpty, reason: 'read as it opens');
    n.arrive('And bring the notes');
    await settle(tester);
    final inFront = n.reads.length;
    expect(inFront, greaterThan(1), reason: 'and as each message comes');

    _behind(tester);
    await settle(tester);
    n.arrive('Are you there?');
    n.arrive('Hello?');
    await settle(tester);
    expect(find.text('Hello?'), findsOneWidget);
    expect(n.reads.length, inFront, reason: 'nobody is looking');

    _front(tester);
    await settle(tester);
    expect(n.reads.length, inFront + 1, reason: 'read once, on coming back');
    await tester.pumpWidget(const SizedBox());

    // Opened behind another window: nothing read until it is in front.
    final m = _Network();
    _behind(tester);
    await pumpScreen(tester, sheet, InboxChatScreen(key: const ValueKey('behind'), network: m, chatId: 'a'), AppState());
    expect(m.reads, isEmpty);
    _front(tester);
    await settle(tester);
    expect(m.reads.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a space\'s chat is read while the app is in front, not behind another window, and on coming back', (tester) async {
    final sheet = await loadSheet(tester);
    _Phone().install();
    _front(tester);
    addTearDown(() => _front(tester));
    final room = _room('Book club');
    final v = Voice.instance;
    v.own = [room.channel];
    v.putHangout(room);
    v.clearRead();
    addTearDown(() {
      v.own = [];
      v.clearHangouts();
      v.clearRead();
    });
    expect(v.unreadIn(room.channel), 5);
    await pumpScreen(tester, sheet, HangoutChat(room: room), AppState());
    expect(v.unreadIn(room.channel), 0, reason: 'read as it opens');
    _says(room, 'Chapter 4 tonight?', _base + 20 * 60000);
    await settle(tester);
    expect(v.unreadIn(room.channel), 0, reason: 'and as each message comes');

    _behind(tester);
    await settle(tester);
    _says(room, 'Are you there?', _base + 21 * 60000);
    _says(room, 'Hello?', _base + 22 * 60000);
    await settle(tester);
    expect(find.text('Hello?'), findsOneWidget);
    expect(v.unreadIn(room.channel), 2, reason: 'nobody is looking');

    _front(tester);
    expect(v.unreadIn(room.channel), 0, reason: 'read on coming back, at once: nothing need draw for it');
    await tester.pumpWidget(const SizedBox());
  });

  group('a space read on another device of the account', () {
    late HangoutRoom room;
    late Voice v;
    setUp(() {
      room = _room('Book club');
      v = Voice.instance;
      v.own = [room.channel];
      v.putHangout(room);
      v.clearRead();
    });
    tearDown(() async {
      v.own = [];
      v.clearHangouts();
      v.clearRead();
      await Friends.instance.shutdown();
      Friends.instance = null;
    });

    test('its mark here moves forward to the one that came, never back, and the list is told', () {
      final seed = room.channel.seed;
      var told = 0;
      void count() => told++;
      v.addListener(count);
      addTearDown(() => v.removeListener(count));
      expect(v.unreadIn(room.channel), 5);
      // Read there up to Maya's third message (0, 2, 4): two of hers left.
      expect(v.readUpTo(seed, _base + 5 * 60000), isTrue);
      expect(v.unreadIn(room.channel), 2);
      expect(told, 1);
      // An older mark, late; the same one again: nothing, and nothing drawn again.
      expect(v.readUpTo(seed, _base + 60000), isFalse);
      expect(v.readUpTo(seed, _base + 5 * 60000), isFalse);
      expect(v.unreadIn(room.channel), 2);
      expect(told, 1);
      // A space this device does not hold.
      expect(v.readUpTo('f' * 64, _base + 9 * 60000), isFalse);
      expect(v.readMarks.containsKey('f' * 64), isFalse);
      expect(v.readUpTo(seed, _base + 9 * 60000), isTrue);
      expect(v.unreadIn(room.channel), 0);
      expect(v.readMarks, {seed: _base + 9 * 60000});
      // Read here after that: its own newest is no further on, so nothing changes.
      v.markRead(room.channel);
      expect(v.readMarks, {seed: _base + 9 * 60000});
      expect(told, 2);
    });

    // Matt, 2026-12-04: "One of the pings from the threads I can't mark as read it's always showing as unread on all
    // devices". A space was read up to its chat's newest message, which leaves its threads' replies out (GMFB-102),
    // while its unread count counts them: a reply newer than the chat's own newest message was unread for good, and
    // the mark the other devices were told stopped short of it too.
    test('a reply in one of its threads, newer than its chat\'s newest message, is read with it here and on the account\'s other devices', () {
      final seed = room.channel.seed;
      final cancelled = <String>[];
      final was = MentionAlerts.instance;
      MentionAlerts.instance = MentionAlerts(notify: (_) {}, cancel: cancelled.add, inFront: () => true, on: () => true);
      addTearDown(() => MentionAlerts.instance = was);
      // Maya answers in the thread of her first message after the chat's newest (this device's, at 9), naming it.
      final at = _base + 12 * 60000;
      room.messages = [...room.messages, HangoutMessage(id: 'reply', from: 'a', name: 'Maya', text: '@Me which chapter?', at: at, thread: '0', mentions: [Mention(0, 3, room.me)])];
      expect(v.lastMessage(room.channel)?.id, '9', reason: 'the space still says its chat\'s newest, not a thread\'s (GMFB-102)');
      expect(v.unreadIn(room.channel), 6);
      expect(v.mentionsIn(room.channel), 1);

      v.markRead(room.channel);
      expect(v.unreadIn(room.channel), 0, reason: 'the thread\'s reply is read with the space');
      expect(v.mentionsIn(room.channel), 0, reason: 'no "@" left on its mark');
      expect(cancelled, [MentionAlerts.keyOf(room.channel)], reason: 'the mention\'s notification goes');
      expect(v.readMarks, {seed: at}, reason: 'the mark the other devices are told is the reply\'s');

      // On another device of the account, holding the same: the mark it is told reads the reply there too. The mark
      // a build before this told (the chat's newest) leaves it unread, and the one after it reads it.
      v.clearRead();
      expect(v.readUpTo(seed, _base + 9 * 60000), isTrue);
      expect(v.unreadIn(room.channel), 1);
      expect(v.readUpTo(seed, at), isTrue);
      expect(v.unreadIn(room.channel), 0);
      expect(v.mentionsIn(room.channel), 0);
    });

    test('read here, the account\'s other devices are told its mark', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
      final port = FakePort('@matt')..twin = FakePort('@matt');
      final friends = Friends(port);
      Friends.instance = friends;
      await friends.start();
      v.markRead(room.channel);
      expect(v.unreadIn(room.channel), 0);
      for (var i = 0; i < 200 && !port.mineSent.any((e) => e.kind == Friends.readKind); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(port.mineSent.where((e) => e.kind == Friends.readKind).single.body['r'], {'s:${room.channel.seed}': _base + 9 * 60000});
      // Read again with nothing new: nothing more is said.
      v.markRead(room.channel);
      await Future<void>.delayed(Friends.readSettle * 2);
      expect(port.mineSent.where((e) => e.kind == Friends.readKind).length, 1);
    });
  });
}
