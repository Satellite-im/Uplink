// Matt, 2026-12-08: "I'd like the screen that shows the uplink logo and says "start a conversation" to have a switch on
// it that says "Enable TL;DR Dashboard" and create a dashboard with cards that summarize the last 24 hours of messages
// with anything missed in circles dms and chats highlighted first".
//
// The switch under the pane's words (lib/ui/shell.dart), the dashboard in the pane's place while it is on
// (lib/ui/tldr_dashboard.dart), and what it reads (lib/tldr.dart): texts and friends' conversations from the phone,
// another network's chats, a space of one's own and a circle's spaces. Pictures in build/tldr.

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ai/qwen.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/app_icon.dart' show AppIcon;
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/local_ai.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys, NetCrypto;
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent, KeysSigner;
import 'package:ghost_messaging/sms.dart' show Sms;
import 'package:ghost_messaging/summaries.dart';
import 'package:ghost_messaging/tldr.dart';
import 'package:ghost_messaging/ui/common.dart' show Avatar;
import 'package:ghost_messaging/ui/inbox_ui.dart' show InboxChatScreen;
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/ui/tldr_dashboard.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind, VoiceChannel, VoiceRoute;
import 'package:glacier/glacier.dart';

import 'support/drawn_ink.dart';
import 'support/list_harness.dart';

Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

final _now = DateTime.now();
int _ago(Duration d) => _now.subtract(d).millisecondsSinceEpoch;

Map<String, Object?> _text(int id, String address, String body, Duration ago, {bool outgoing = false, bool read = true}) =>
    {'id': id, 'kind': 'sms', 'address': address, 'body': body, 'date': _ago(ago), 'outgoing': outgoing, 'state': outgoing ? 'sent' : 'received', 'read': read};

Map<String, Object?> _conversation(int id, List<Map<String, Object?>> people, String snippet, Duration ago, {String? name, bool unread = false, bool muted = false}) => {
      'id': id,
      'date': _ago(ago),
      'people': people,
      'snippet': snippet,
      'unread': unread,
      'error': false,
      'archived': false,
      'muted': muted,
      'name': ?name,
    };

/// The phone: Maya's two unread texts and the person's answer before them; a group of three read hours ago; a muted
/// group with two unread; Jo's unread text from yesterday morning, older than the day; an old friend's, read and old.
ListPhone _phone() {
  final maya = ListPhone.person('+15551230001', 'Maya Chen');
  final sam = ListPhone.person('+15551230002', 'Sam Rivera');
  final jo = ListPhone.person('+15551230003', 'Jo Park');
  final old = ListPhone.person('+15551230004', 'Old Friend');
  final band = ListPhone.person('+15551230005', 'Kit Lane');
  final phone = ListPhone([
    _conversation(1, [maya], 'Still on for 7?', const Duration(minutes: 5), unread: true),
    _conversation(5, [band, sam], 'Practice moved', const Duration(hours: 1), name: 'Band', unread: true, muted: true),
    _conversation(2, [sam, jo], 'I booked the cabin', const Duration(hours: 2), name: 'Weekend trip'),
    _conversation(4, [jo], 'Call me when you can', const Duration(hours: 30), unread: true),
    _conversation(3, [old], 'Good to see you', const Duration(hours: 40)),
  ]);
  phone.messages[1] = [
    _text(13, '+15551230001', 'Still on for 7?', const Duration(minutes: 5), read: false),
    _text(12, '+15551230001', 'I found a place near the station', const Duration(minutes: 10), read: false),
    _text(11, '+15551230001', 'Dinner tonight? 🍜', const Duration(minutes: 20), outgoing: true),
  ];
  phone.messages[5] = [
    _text(52, '+15551230005', 'Practice moved to Thursday', const Duration(hours: 1), read: false),
    _text(51, '+15551230002', 'Who has the keys?', const Duration(hours: 1, minutes: 5), read: false),
  ];
  phone.messages[2] = [
    _text(24, '+15551230002', 'I booked the cabin', const Duration(hours: 2)),
    _text(23, '+15551230003', 'Saturday works for me', const Duration(hours: 2, minutes: 10)),
    _text(22, '+15551230002', 'Who is driving?', const Duration(hours: 3), outgoing: true),
    _text(21, '+15551230003', 'Trip planning thread', const Duration(hours: 3, minutes: 30)),
  ];
  phone.messages[4] = [_text(41, '+15551230003', 'Call me when you can', const Duration(hours: 30), read: false)];
  phone.messages[3] = [_text(31, '+15551230004', 'Good to see you', const Duration(hours: 40))];
  return phone;
}

/// A Telegram signed in, held in memory: Ana's chat with one unread message from a few minutes ago.
class _Telegram extends InboxNetwork {
  final reads = <String>[];

  @override
  String get id => 'telegram';
  @override
  String get name => 'Telegram';
  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => '@me';
  @override
  List<InboxChat> get chats => [InboxChat(network: 'telegram', id: 'ana', title: 'Ana Lima', date: DateTime.fromMillisecondsSinceEpoch(_ago(const Duration(minutes: 3))), snippet: 'Are the photos ready?', unread: 1)];
  @override
  List<InboxMessage> messagesOf(String chatId) => [
        InboxMessage(id: '1', text: 'Thanks for yesterday!', date: DateTime.fromMillisecondsSinceEpoch(_ago(const Duration(hours: 20))), mine: true),
        InboxMessage(id: '2', text: 'Are the photos ready?', date: DateTime.fromMillisecondsSinceEpoch(_ago(const Duration(minutes: 3))), mine: false),
      ];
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

final _circle = Circle(
  seed: '6' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '6a' * 32, name: 'general', kind: SpaceKind.text),
    CircleSpace(seed: '6b' * 32, name: 'music', kind: SpaceKind.text, order: 1),
  ]),
);

final _mine = NetKeys.generate();

/// [c]'s chat held here with [messages], none of them read.
void _hold(VoiceChannel c, List<HangoutMessage> messages) {
  final store = MemoryHangoutStore()
    ..keepRoster(c.chatRoom, Roster.first(c.owner, kind: SpaceKind.text))
    ..keepMessages(c.chatRoom, messages);
  Voice.instance.putHangout(HangoutRoom(channel: c, route: _NoRoute(_mine.id), name: 'Me', signer: KeysSigner(_mine), store: store));
}

/// The circle's #general with two unread from Maya a minute or two ago, its #music quiet since last week; a space of
/// the person's own where they and Sam talked this morning, all of it read.
VoiceChannel _seedSpaces() {
  Circles.instance.join(_circle);
  final general = _circle.channels.first, music = _circle.channels.last;
  _hold(general, [
    HangoutMessage(id: 'g1', from: 'a', name: 'Maya Chen', text: 'Anyone up for the meteor shower?', at: _ago(const Duration(minutes: 2))),
    HangoutMessage(id: 'g2', from: 'a', name: 'Maya Chen', text: 'Peak is at 2am', at: _ago(const Duration(minutes: 1))),
  ]);
  _hold(music, [HangoutMessage(id: 'm1', from: 'b', name: 'Sam Rivera', text: 'New playlist', at: _ago(const Duration(days: 6)))]);
  final hang = VoiceChannel.make('Friday hang', owner: NetCrypto.hex(_mine.public), kind: SpaceKind.text);
  Voice.instance.own = [hang];
  _hold(hang, [
    HangoutMessage(id: 'f1', from: 'b', name: 'Sam Rivera', text: 'Pizza at mine on Friday?', at: _ago(const Duration(hours: 5, minutes: 10))),
    HangoutMessage(id: 'f2', from: _mine.id, name: 'Me', text: 'I will bring drinks', at: _ago(const Duration(hours: 5))),
  ]);
  Voice.instance.markRead(hang);
  Voice.instance.markRead(music);
  return hang;
}

final _dashboard = find.byKey(const ValueKey('tldr-dashboard'));
final _switch = find.byKey(const ValueKey('tldr-switch'));
Finder _card(String key) => find.byKey(ValueKey('tldr-card-$key'));

/// The cards' keys in the order they are laid out.
List<String> _order(WidgetTester tester) => [for (final e in find.byType(TldrCardView).evaluate()) (e.widget as TldrCardView).card.key];

/// The line round [key]'s card.
BorderSide _rim(WidgetTester tester, String key) {
  final box = tester.widget<Container>(find.descendant(of: _card(key), matching: find.byType(Container)).first);
  return ((box.decoration! as BoxDecoration).border! as Border).top;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  late ListPhone phone;
  late _Telegram telegram;
  setUp(() {
    phone = _phone()..install();
    telegram = _Telegram();
    Inbox.instance = Inbox.of([telegram]);
    Voice.instance.clearRead();
    LocalAi.instance.debugReset();
  });
  tearDown(() async {
    Inbox.instance = null;
    LocalAi.debugCalls = null;
    LocalAi.instance.debugReset();
    Voice.instance.own = [];
    Voice.instance.clearHangouts();
    Voice.instance.clearRead();
    await Circles.instance.clear();
  });

  Future<AppState> open(WidgetTester tester, {Map<String, String> choices = const {}, Size size = const Size(1280, 860), TextDirection? direction}) async {
    final sheet = await loadSheet(tester);
    final state = AppState()..set(NavStyle.pref, NavStyle.classic.name);
    for (final choice in choices.entries) {
      state.set(choice.key, choice.value);
    }
    await pumpScreen(tester, sheet, const AppShell(), state, size: size, direction: direction);
    await settle(tester);
    await settle(tester);
    return state;
  }

  testWidgets('the switch is under the pane\'s words, off; on, the pane is the dashboard; off again, the logo', (tester) async {
    final state = await open(tester);
    expect(find.text('Choose a conversation'), findsOneWidget);
    expect(find.text('Enable TL;DR Dashboard'), findsOneWidget);
    expect(tester.widget<GlacierSwitch>(_switch).checked, isFalse, reason: 'off until it is turned on');
    expect(tester.getRect(_switch).top, greaterThan(tester.getRect(find.text('Or start a new chat from the bar under the list.')).bottom), reason: 'under the words');
    expect(_dashboard, findsNothing);

    await tester.tap(_switch);
    await settle(tester);
    expect(state.flag(tldrChoice, fallback: false), isTrue, reason: 'kept as the person\'s choice');
    expect(_dashboard, findsOneWidget);
    expect(find.text('Choose a conversation'), findsNothing);
    expect(find.byKey(const ValueKey('pane-logo')), findsNothing);
    expect(find.text('TL;DR'), findsOneWidget);
    expect(tester.widget<GlacierSwitch>(_switch).checked, isTrue, reason: 'the same switch at its top, to turn it off');

    await tester.tap(_switch);
    await settle(tester);
    expect(_dashboard, findsNothing);
    expect(find.text('Choose a conversation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the missed come first, each ringed, from circles, DMs and chats; then the rest of the day; nothing older read', (tester) async {
    _seedSpaces();
    await open(tester, choices: {tldrChoice: 'on', 'theme': 'dark'});
    expect(_dashboard, findsOneWidget);
    expect(find.byKey(const ValueKey('tldr-reading')), findsNothing, reason: 'every conversation read');

    // The missed, newest first: the circle's (a minute ago), Ana's on Telegram (three), Maya's texts (five), and Jo's
    // from yesterday morning, older than the day but still unread. Then the rest of the day: the muted group with
    // its unread, the group read two hours ago, the space read this morning. The old friend's, read, is not there.
    expect(_order(tester), [
      'circle:${_circle.seed}',
      'net:telegram:ana',
      'text:1',
      'text:4',
      'text:5',
      'text:2',
      'space:${Voice.instance.own.single.seed}',
    ]);
    expect(_card('text:3'), findsNothing);
    expect(tester.getRect(find.text('Missed')).bottom, lessThan(tester.getRect(_card('circle:${_circle.seed}')).top));
    expect(tester.getRect(find.text('Also in the last 24 hours')).top, greaterThan(tester.getRect(_card('text:4')).bottom));

    // Lit: a line of the page's ink round each missed one, two wide; the rest in the rule, one wide.
    final t = tester.element(_dashboard).tokens;
    for (final key in ['circle:${_circle.seed}', 'net:telegram:ana', 'text:1', 'text:4']) {
      expect(_rim(tester, key).color, t.color('app-ink'), reason: key);
      expect(_rim(tester, key).width, 2, reason: key);
    }
    for (final key in ['text:5', 'text:2']) {
      expect(_rim(tester, key).color, t.color('app-rule'), reason: key);
      expect(_rim(tester, key).width, 1, reason: key);
    }

    // A row's cards are as tall as each other, the shorter one's count at its foot level with the taller one's.
    expect(tester.getRect(_card('text:1')).height, tester.getRect(_card('text:4')).height);
    expect(tester.getRect(find.text('3 messages · Maya Chen')).bottom, tester.getRect(find.text('1 message · Jo Park')).bottom);

    // What each says: its newest lines, who wrote them, how many came.
    final maya = find.descendant(of: _card('text:1'), matching: find.byType(RichText));
    final said = [for (final e in maya.evaluate()) (e.widget as RichText).text.toPlainText()];
    expect(said, containsAll(['You: Dinner tonight? 🍜', 'Maya Chen: I found a place near the station', 'Maya Chen: Still on for 7?']));
    expect(find.descendant(of: _card('text:1'), matching: find.text('3 messages · Maya Chen')), findsOneWidget);
    expect(find.descendant(of: _card('text:1'), matching: find.text('DM')), findsOneWidget);
    expect(find.descendant(of: _card('net:telegram:ana'), matching: find.text('DM · Telegram')), findsOneWidget);
    expect(find.descendant(of: _card('circle:${_circle.seed}'), matching: find.text('Circle · #general')), findsOneWidget, reason: 'the spaces of it that spoke');
    expect(find.descendant(of: _card('text:2'), matching: find.text('Chat')), findsOneWidget);
    expect(find.descendant(of: _card('text:2'), matching: find.text('4 messages · Sam Rivera, Jo Park')), findsOneWidget);
    // How many are unread, on each that has some; the muted group's in the faint ink.
    expect(find.byKey(const ValueKey('tldr-unread-text:1')), findsOneWidget);
    expect(find.byKey(const ValueKey('tldr-unread-text:5')), findsOneWidget);
    expect(find.byKey(const ValueKey('tldr-unread-text:2')), findsNothing);

    // The tiles: what each kind missed, and how many messages came.
    Finder inTile(String kind, String words) => find.descendant(of: find.byKey(ValueKey('tldr-tile-$kind')), matching: find.text(words));
    expect(inTile('circle', '2 missed'), findsOneWidget);
    expect(inTile('circle', '2 messages'), findsOneWidget);
    expect(inTile('dm', '4 missed'), findsOneWidget, reason: 'Maya\'s two, Ana\'s one, Jo\'s one');
    expect(inTile('dm', '6 messages'), findsOneWidget, reason: 'Maya\'s three, Ana\'s two today, Jo\'s one unread');
    expect(inTile('chat', 'Nothing missed'), findsOneWidget, reason: 'the muted group\'s unread are not missed');
    expect(inTile('chat', '8 messages'), findsOneWidget);

    // Pictures, light and dark.
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    drawn.keep('build/tldr/dashboard-dark.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('in the light look, and nothing in the dashboard reads a card as read', (tester) async {
    _seedSpaces();
    await open(tester, choices: {tldrChoice: 'on', 'theme': 'light'});
    final drawn = await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single);
    drawn.keep('build/tldr/dashboard-light.png');
    expect(phone.asked.where((a) => a.startsWith('markRead')), isEmpty);
    expect(telegram.reads, isEmpty);
    expect(Circles.instance.unread(_circle), 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card pressed opens its conversation, its chat, or its circle\'s space', (tester) async {
    _seedSpaces();
    await open(tester, choices: {tldrChoice: 'on'});
    await tester.tap(_card('text:1'));
    await settle(tester);
    expect(find.byType(ThreadScreen), findsOneWidget);
    expect(tester.widget<ThreadScreen>(find.byType(ThreadScreen)).thread, 1);

    AppShellState.live!.close();
    await settle(tester);
    expect(_dashboard, findsOneWidget, reason: 'back under it when the conversation is shut');
    await tester.tap(_card('net:telegram:ana'));
    await settle(tester);
    expect(find.byType(InboxChatScreen), findsOneWidget);

    AppShellState.live!.close();
    await settle(tester);
    await tester.tap(_card('circle:${_circle.seed}'));
    await settle(tester);
    await settle(tester);
    expect(AppShellState.live!.circleOpen, isTrue, reason: 'the circle open, at its space with the unread');
    expect(tester.takeException(), isNull);
  });

  testWidgets('with the device\'s own model each card is summed up in a sentence; turned off, the newest lines', (tester) async {
    final asked = <String>[];
    LocalAi.debugCalls = (method, args) async {
      if (method == 'status') return 'available';
      if (method == 'summarize') {
        final text = args['text'] as String;
        asked.add(text);
        return text.contains('Maya Chen: Still on for 7?') ? 'Maya found a place near the station and asks if 7 still works.' : null;
      }
      return null;
    };
    await open(tester, choices: {tldrChoice: 'on'});
    await settle(tester);
    expect(find.byKey(const ValueKey('tldr-summary-text:1')), findsOneWidget);
    expect(find.descendant(of: _card('text:1'), matching: find.textContaining('Maya found a place near the station and asks if 7 still works.', findRichText: true)), findsOneWidget);
    // As the model reads a conversation, the missed before the rest of the day.
    final maya = asked.indexOf('You: Dinner tonight? 🍜\nMaya Chen: I found a place near the station\nMaya Chen: Still on for 7?');
    expect(maya, greaterThanOrEqualTo(0), reason: '$asked');
    expect(asked.indexWhere((t) => t.contains('Practice moved')), greaterThan(maya));
    expect(asked.indexWhere((t) => t.contains('I booked the cabin')), greaterThan(maya));
    expect(asked.where((t) => t.contains('Call me when you can')), isEmpty, reason: 'one line alone is shown, not summed up');
    expect(tester.takeException(), isNull);
  });

  testWidgets('where the person turned summaries off, the model is not asked', (tester) async {
    final asked = <String>[];
    LocalAi.debugCalls = (method, args) async {
      asked.add(method);
      return method == 'status' ? 'available' : 'A sentence';
    };
    await open(tester, choices: {tldrChoice: 'on', 'summaries': 'off'});
    await settle(tester);
    expect(asked, isNot(contains('summarize')));
    expect(find.byKey(const ValueKey('tldr-summary-text:1')), findsNothing);
    expect(find.descendant(of: _card('text:1'), matching: find.byType(RichText)).evaluate().length, greaterThanOrEqualTo(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the device\'s model suggests replies where someone else wrote last; one pressed opens the conversation with its words written in', (tester) async {
    final heard = <List<Object?>>[];
    LocalAi.debugCalls = (method, args) async {
      if (method == 'status') return 'available';
      if (method == 'replies') {
        final lines = args['messages'] as List;
        heard.add(lines);
        final last = lines.last as Map;
        return last['text'] == 'Still on for 7?' ? ['Yes, 7 works', 'See you there', 'Running late'] : null;
      }
      return null;
    };
    await open(tester, choices: {tldrChoice: 'on'});
    await settle(tester);
    final chips = find.byKey(const ValueKey('tldr-replies-text:1'));
    expect(chips, findsOneWidget);
    for (final r in ['Yes, 7 works', 'See you there', 'Running late']) {
      expect(find.descendant(of: chips, matching: find.text(r)), findsOneWidget);
    }
    expect(heard.any((l) => (l.last as Map)['mine'] == true), isFalse, reason: 'not asked where the person wrote last');
    if (autoUpdateGoldenFiles) await expectLater(_dashboard, matchesGoldenFile('shots/tldr-replies-light.png'));

    await tester.tap(find.descendant(of: chips, matching: find.text('See you there')));
    await settle(tester);
    expect(tester.widget<ThreadScreen>(find.byType(ThreadScreen)).thread, 1);
    final field = tester.widget<EditableText>(find.descendant(of: find.byType(ThreadScreen), matching: find.byType(EditableText)).first);
    expect(field.controller.text, 'See you there', reason: 'written in, to send or change; nothing sent');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a card over the cards says how far the device\'s model has got summing up, and goes when it is done', (tester) async {
    final hold = <Completer<String?>>[];
    LocalAi.debugCalls = (method, args) async {
      if (method == 'status') return 'available';
      if (method == 'summarize') {
        final c = Completer<String?>();
        hold.add(c);
        return c.future;
      }
      return null;
    };
    await open(tester, choices: {tldrChoice: 'on'});
    await tester.pump();
    expect(find.byKey(const ValueKey('tldr-ai-thinking')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Summarizing on this device · 1 of \d+$')), findsOneWidget);
    // Over the cards, not among them: it stays put as they scroll. A card of its own, within the page's margins.
    final bar = tester.getRect(find.byKey(const ValueKey('tldr-ai-thinking')));
    final pane = tester.getRect(_dashboard);
    expect(bar.height, lessThan(80));
    expect(bar.left, greaterThan(pane.left));
    expect(bar.right, lessThan(pane.right));
    expect(bar.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('tldr-scroll'))).top));
    // Lively while it works: the light has moved on a few frames later.
    final card = tester.state<State<TldrSummingCard>>(find.byType(TldrSummingCard));
    expect(tester.hasRunningAnimations, isTrue);
    expect(card.mounted, isTrue);
    if (autoUpdateGoldenFiles) await expectLater(_dashboard, matchesGoldenFile('shots/tldr-ai-thinking-light.png'));

    hold.first.complete('A sentence.');
    await tester.pump();
    await tester.pump();
    expect(find.textContaining(RegExp(r'^Summarizing on this device · 2 of \d+$')), findsOneWidget);
    // The rest answered at once: the bar goes.
    LocalAi.debugCalls = (method, args) async => method == 'status' ? 'available' : null;
    while (hold.any((c) => !c.isCompleted)) {
      for (final c in hold.where((c) => !c.isCompleted).toList()) {
        c.complete(null);
      }
      await tester.pump();
      await tester.pump();
    }
    await settle(tester);
    expect(find.byKey(const ValueKey('tldr-ai-thinking')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-12-09: "make sure the top titlebar on android is saved as a unified safe area the summaries and replies
  // on this device banner goes behind the android wifi and battery". A tablet or an opened fold has the pane, under
  // the phone's status bar: the bar's ground runs up behind it, its words and the page's head start below it.
  for (final direction in TextDirection.values) {
    testWidgets('under a phone\'s status bar the summarizing card starts below it, the page\'s ground behind it ($direction)', (tester) async {
      final hold = <Completer<String?>>[];
      LocalAi.debugCalls = (method, args) async {
        if (method == 'status') return 'available';
        if (method == 'summarize') {
          final c = Completer<String?>();
          hold.add(c);
          return c.future;
        }
        return null;
      };
      await open(tester, choices: {tldrChoice: 'on'}, direction: direction);
      const status = 32.0;
      tester.view.padding = FakeViewPadding(top: status * tester.view.devicePixelRatio);
      await tester.pump();
      final barFinder = find.byKey(const ValueKey('tldr-ai-thinking'));
      expect(barFinder, findsOneWidget);
      final pane = tester.getRect(_dashboard);
      final bar = tester.getRect(barFinder);
      final words = tester.getRect(find.textContaining(RegExp(r'^Summarizing on this device')));
      expect(bar.top, greaterThanOrEqualTo(pane.top + status), reason: 'the card clear of the wifi and battery, the page\'s ground behind them');
      expect(words.top, greaterThanOrEqualTo(pane.top + status), reason: 'its words clear of the wifi and battery');
      final sparkle = tester.getRect(find.descendant(of: barFinder, matching: find.byType(AppIcon)));
      if (direction == TextDirection.rtl) {
        expect(sparkle.left, greaterThan(words.right), reason: 'the sparkle at its start, which is its right');
      } else {
        expect(sparkle.right, lessThan(words.left));
      }
      expect(tester.getRect(find.byKey(const ValueKey('tldr-scroll'))).top, greaterThanOrEqualTo(bar.bottom));
      // The cards are not moved down a second time by the status bar.
      expect(tester.getRect(find.text('TL;DR')).top, lessThan(bar.bottom + status), reason: 'the inset taken once');

      // Done: the bar goes, and the page's head still starts below the status bar.
      LocalAi.debugCalls = (method, args) async => method == 'status' ? 'available' : null;
      while (hold.any((c) => !c.isCompleted)) {
        for (final c in hold.where((c) => !c.isCompleted).toList()) {
          c.complete(null);
        }
        await tester.pump();
        await tester.pump();
      }
      await settle(tester);
      expect(barFinder, findsNothing);
      expect(tester.getRect(find.byKey(const ValueKey('tldr-scroll'))).top, greaterThanOrEqualTo(pane.top + status));
      expect(tester.getRect(find.text('TL;DR')).top, greaterThan(pane.top + status));
      expect(tester.takeException(), isNull);
    });
  }

  // Matt, 2026-12-10: "Only show the summarizing bar when the messages are actually being summarized". The model's
  // Download and its progress are in Settings › Messages; TL;DR's top says nothing of them.
  testWidgets('where the device can run Qwen and hasn\'t it, or while it comes, nothing is shown at the top', (tester) async {
    if (!Qwen.deviceRunsIt) return;
    Qwen.instance.debugReset(state: QwenState.absent);
    addTearDown(Qwen.instance.debugReset);
    await open(tester, choices: {tldrChoice: 'on'});
    expect(find.byKey(const ValueKey('tldr-ai-thinking')), findsNothing);
    expect(find.textContaining('on-device model'), findsNothing);
    expect(find.text('Download'), findsNothing);

    Qwen.instance.debugReset(state: QwenState.downloading, got: 412 * 1000 * 1000);
    Qwen.instance.notifyListeners();
    await tester.pump();
    expect(find.byKey(const ValueKey('tldr-ai-thinking')), findsNothing);
    expect(find.textContaining('Downloading'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the summarizing card shows only while a sentence is being made: not while idle, making replies, or after one failed', (tester) async {
    final hold = <Completer<String?>>[];
    final replies = <Completer<List<String>?>>[];
    var summing = 0;
    LocalAi.debugCalls = (method, args) async {
      if (method == 'status') return 'available';
      if (method == 'summarize') {
        summing++;
        final c = Completer<String?>();
        hold.add(c);
        return c.future;
      }
      if (method == 'replies') {
        final c = Completer<List<String>?>();
        replies.add(c);
        return c.future;
      }
      return null;
    };
    await open(tester, choices: {tldrChoice: 'on'});
    await tester.pump();
    final card = find.byKey(const ValueKey('tldr-ai-thinking'));
    expect(card, findsOneWidget, reason: 'a sentence is being made');
    expect(replies, isEmpty, reason: 'every sentence before any replies, so the card holds while they are made');
    // The sentences answered, the first failing outright: the card stays while any is left, and goes with the last.
    var first = true;
    while (hold.any((c) => !c.isCompleted)) {
      expect(card, findsOneWidget);
      for (final c in hold.where((c) => !c.isCompleted).toList()) {
        if (first) {
          c.completeError(StateError('the model fell over'));
          first = false;
        } else {
          c.complete('A sentence.');
        }
      }
      await tester.pump();
      await tester.pump();
    }
    expect(summing, greaterThan(1));
    await tester.pump();
    expect(replies, isNotEmpty, reason: 'replies are being made now');
    expect(card, findsNothing, reason: 'making replies is not summing up');
    expect(tester.hasRunningAnimations, isFalse, reason: 'nothing left moving');
    for (final c in replies) {
      if (!c.isCompleted) c.complete(null);
    }
    await settle(tester);
    expect(card, findsNothing, reason: 'idle');
    expect(tester.takeException(), isNull);
  });

  testWidgets('with nothing to sum up, the card never shows, though replies are made', (tester) async {
    var replied = 0;
    final shown = <bool>[];
    LocalAi.debugCalls = (method, args) async {
      if (method == 'status') return 'available';
      if (method == 'replies') replied++;
      return null;
    };
    phone.messages.clear();
    for (final c in phone.conversations) {
      phone.messages[c['id'] as int] = [_text(900 + (c['id'] as int), '+15551230001', 'hi', const Duration(minutes: 3), read: false)];
    }
    Inbox.instance = Inbox.of([]);
    await open(tester, choices: {tldrChoice: 'on'});
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      shown.add(find.byKey(const ValueKey('tldr-ai-thinking')).evaluate().isNotEmpty);
    }
    expect(shown, everyElement(isFalse));
    expect(replied, greaterThan(0), reason: 'the model was at work, on replies');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a picture of the summarizing card, and still where the system asks for less motion', (tester) async {
    final sheet = await loadSheet(tester);
    Widget card(bool still) => Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: ColoredBox(
              color: context.tokens.color('glacier-bg'),
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: TldrSummingCard(key: ValueKey('summing-card'), words: 'Summarizing on this device · 3 of 8', share: 0.25),
                ),
              ),
            ),
          ),
        );
    await pumpScreen(tester, sheet, card(true), AppState(), size: const Size(520, 140));
    expect(tester.hasRunningAnimations, isFalse, reason: 'still where the system asks for less motion');
    await pumpScreen(tester, sheet, card(false), AppState(), size: const Size(520, 140));
    expect(tester.hasRunningAnimations, isTrue, reason: 'the light sweeping, the sparkle breathing');
    await tester.pump(const Duration(milliseconds: 500));
    if (autoUpdateGoldenFiles) await expectLater(find.byKey(const ValueKey('summing-card')), matchesGoldenFile('shots/tldr-summing-card-light.png'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a new text comes into a conversation: its card says so', (tester) async {
    await open(tester, choices: {tldrChoice: 'on'});
    expect(_order(tester).first, 'net:telegram:ana');
    phone.messages[2]!.insert(0, _text(25, '+15551230003', 'Leaving now', Duration.zero, read: false));
    final group = phone.conversations.firstWhere((c) => c['id'] == 2);
    group['unread'] = true;
    group['date'] = DateTime.now().millisecondsSinceEpoch;
    group['snippet'] = 'Leaving now';
    Sms.instance.changes.add(2);
    await tester.pump(TldrDay.settle);
    await settle(tester);
    expect(_order(tester).first, 'text:2', reason: 'missed now, and the newest');
    expect(_rim(tester, 'text:2').width, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing in the day: it says so', (tester) async {
    ListPhone(const []).install();
    Inbox.instance = Inbox.of(const []);
    await open(tester, choices: {tldrChoice: 'on'});
    expect(find.text('Nothing in the last 24 hours'), findsOneWidget);
    expect(find.byType(TldrCardView), findsNothing);
    expect(find.text('Nothing missed'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets('a card reads from its face ($direction)', (tester) async {
      await open(tester, choices: {tldrChoice: 'on'}, direction: direction);
      final card = tester.getRect(_card('text:1'));
      final face = tester.getRect(find.descendant(of: _card('text:1'), matching: find.byType(Avatar)));
      final name = tester.getRect(find.descendant(of: _card('text:1'), matching: find.text('Maya Chen')));
      final edge = tester.element(_card('text:1')).tokens.space(4);
      if (direction == TextDirection.rtl) {
        expect(face.right, closeTo(card.right - edge, 1), reason: 'at its start, which is its right');
        expect(name.right, lessThan(face.left));
      } else {
        expect(face.left, closeTo(card.left + edge, 1));
        expect(name.left, greaterThan(face.right));
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('the missed first, those that mention the person first among them, the newest first within each', () {
    final at = DateTime(2026, 12, 8, 12);
    TldrCard card(String key, {int unread = 0, bool mentioned = false, bool muted = false, int minutes = 0}) => TldrCard(
          key: key,
          kind: TldrKind.dm,
          title: key,
          lines: const [],
          count: 1,
          last: at.subtract(Duration(minutes: minutes)),
          opens: key,
          unread: unread,
          mentioned: mentioned,
          muted: muted,
        );
    final ordered = TldrCard.order([
      card('read new', minutes: 1),
      card('missed old', unread: 1, minutes: 50),
      card('muted unread', unread: 4, muted: true, minutes: 2),
      card('missed new', unread: 2, minutes: 5),
      card('mentioned old', unread: 1, mentioned: true, minutes: 90),
      card('read old', minutes: 60),
    ]);
    expect([for (final c in ordered) c.key], ['mentioned old', 'missed new', 'missed old', 'read new', 'muted unread', 'read old']);
  });

  test('a card\'s writers and the lines its model reads', () {
    final at = DateTime(2026, 12, 8, 12);
    final c = TldrCard(
      key: 'k',
      kind: TldrKind.chat,
      title: 'Weekend trip',
      lines: [
        (who: 'Sam', text: 'Who is driving?', at: at, mine: false),
        (who: 'You', text: 'I can', at: at, mine: true),
        (who: 'Jo', text: 'Saturday works', at: at, mine: false),
        (who: 'Sam', text: 'Booked', at: at, mine: false),
      ],
      count: 4,
      last: at,
      opens: 'k',
    );
    expect(c.writers, ['Sam', 'Jo'], reason: 'the newest first, each once, not the person');
    expect(c.transcript(), 'Sam: Who is driving?\nYou: I can\nJo: Saturday works\nSam: Booked');
    expect(c.transcript(most: 2), 'Jo: Saturday works\nSam: Booked');
    // Matt, 2026-12-10: "don't summarize messages older than 20 messages in each chat".
    final long = TldrCard(
      key: 'l',
      kind: TldrKind.chat,
      title: 'Long',
      lines: [for (var i = 1; i <= 30; i++) (who: 'Sam', text: 'm$i', at: at, mine: false)],
      count: 30,
      last: at,
      opens: 'l',
    );
    final read = long.transcript().split('\n');
    expect(read, hasLength(Summaries.most));
    expect(Summaries.most, 20);
    expect(read.first, 'Sam: m11');
    expect(read.last, 'Sam: m30');
    expect(long.transcript(most: 50).split('\n'), hasLength(20), reason: 'never more, whoever asks');
    expect(c.missed, isFalse);
  });
}
