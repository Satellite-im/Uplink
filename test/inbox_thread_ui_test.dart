import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/flat_line.dart';
import 'package:ghost_messaging/ui/inbox_thread.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/split_handle.dart' show PaneWidth;
import 'package:ghost_messaging/ui/thread_aside.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart' show SpaceHarness;

/// Threads of a chat on another network (Matt, 2026-12-02: "make threads have an aside when clicking on them to view
/// them, and support threads from other app integrations like slack"): a thread's replies are off the chat with a line
/// under the message it hangs from; the line opens the thread in the aside at the window's end in a wide window, in a
/// panel beside the chat where there is no shell, as a page on a phone; and what is written there goes into the thread
/// on the network itself.
class _Net extends InboxNetwork {
  _Net(this._messages, {this.threads = true, this.group = true, this.both = false});
  final List<InboxMessage> _messages;
  final bool threads;
  final bool group;

  /// A reply and a thread are two things here, as on Matrix.
  final bool both;
  @override
  bool get replyIsThread => !both;

  /// What was sent into which thread, what was reacted to, replied to with a quote, and deleted.
  final threaded = <(String, String)>[];
  final reacted = <(String, String, bool)>[];
  final quoted = <(String, String)>[];
  final deleted = <(String, bool)>[];

  /// The network refuses what is sent into a thread.
  bool refuse = false;
  int _n = 0;

  @override
  String get id => 'slack';
  @override
  String get name => 'Slack';
  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => '@matt';
  @override
  List<InboxChat> get chats => [
        InboxChat(network: 'slack', id: 'c', title: group ? '#general' : 'Maya Chen', date: _at(90), group: group),
        InboxChat(network: 'slack', id: 'd', title: '#random', date: _at(1), group: true),
      ];
  @override
  List<InboxMessage> messagesOf(String chatId) => chatId == 'c' ? List.of(_messages) : const [];
  @override
  Future<void> load(String chatId, {bool older = false}) async {}
  @override
  Future<void> send(String chatId, String text) async {}
  @override
  bool get canReact => true;
  @override
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) async => reacted.add((messageId, emoji, remove));
  @override
  bool get canReply => true;
  @override
  Future<void> reply(String chatId, String messageId, String text) async => quoted.add((messageId, text));
  @override
  bool get hasThreads => threads;
  @override
  Future<void> replyInThread(String chatId, String rootId, String text) async {
    if (refuse) throw StateError('restricted_action');
    threaded.add((rootId, text));
    said(InboxMessage(id: 'sent-${_n++}', text: text, date: _at(200 + _n), mine: true, senderId: 'U9', thread: rootId));
  }

  /// A message arrives.
  void said(InboxMessage m) {
    _messages.add(m);
    notifyListeners();
  }

  @override
  bool canDeleteForEveryone(String chatId, InboxMessage message) => message.mine;
  @override
  Future<void> deleteMessage(String chatId, String messageId, {bool forEveryone = false}) async {
    deleted.add((messageId, forEveryone));
    _messages.removeWhere((m) => m.id == messageId);
    notifyListeners();
  }

  @override
  Future<void> markRead(String chatId) async {}
  @override
  set watching(String? chatId) {}
  @override
  Future<void> start(AppState app) async {}
  @override
  Future<void> signOut() async {}
}

final _day = DateTime(2026, 12, 1, 9);
DateTime _at(int min) => _day.add(Duration(minutes: min));

/// A channel: Maya's first message has a thread of two replies, Kevin's a thread of one; a reply to a message from
/// before what is held; and the chat's own messages between them.
List<InboxMessage> _channel() => [
      InboxMessage(id: '1', text: 'Standup notes are up', date: _at(0), mine: false, sender: 'Maya Chen', senderId: 'U1'),
      InboxMessage(id: '2', text: 'Lunch at noon?', date: _at(10), mine: false, sender: 'Kevin Moss', senderId: 'U2'),
      InboxMessage(id: '3', text: 'Shipping the build now', date: _at(20), mine: true, senderId: 'U9'),
      InboxMessage(id: '1a', text: 'Thanks, reading them', date: _at(3), mine: false, sender: 'Kevin Moss', senderId: 'U2', thread: '1', replyTo: '1', replySender: 'Maya Chen', replyText: 'Standup notes are up'),
      InboxMessage(id: '1b', text: 'Added my part', date: _at(30), mine: false, sender: 'Priya Shah', senderId: 'U3', thread: '1', replyTo: '1', replySender: 'Maya Chen', replyText: 'Standup notes are up',
          reactions: const [InboxReaction(emoji: '👍', count: 1)]),
      InboxMessage(id: '2a', text: 'Yes, the usual place', date: _at(12), mine: true, senderId: 'U9', thread: '2', replyTo: '2', replySender: 'Kevin Moss', replyText: 'Lunch at noon?'),
      InboxMessage(id: 'x', text: 'Still on for that', date: _at(40), mine: false, sender: 'Priya Shah', senderId: 'U3', thread: 'old', replyTo: 'old', replySender: 'Maya Chen', replyText: 'Offsite in March'),
    ];

Future<void> _page(WidgetTester tester, _Net net, {Size size = const Size(412, 892)}) async {
  final sheet = await loadSheet(tester);
  await pumpScreen(tester, sheet, InboxChatScreen(network: net, chatId: 'c'), AppState(), size: size);
  await settle(tester);
}

/// The chat in the app's own frame, in the pane beside the list. With the app's fonts, for its picture
/// (build/threads/*.png, written with --update-goldens and never compared).
Future<AppShellState> _framed(WidgetTester tester, _Net net, {Size size = const Size(1280, 832), AppState? app, TextDirection? direction}) async {
  final sheet = (await SpaceHarness.load(tester)).sheet;
  ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
  await pumpScreen(tester, sheet, const AppShell(), app ?? (AppState()..set(NavStyle.pref, NavStyle.classic.name)), size: size, platform: 'desktop', direction: direction);
  await settle(tester);
  final shell = AppShellState.live!;
  shell.show(InboxChatScreen(network: net, chatId: 'c'), showing: 'inbox:slack:c');
  await settle(tester);
  return shell;
}

Future<void> _menu(WidgetTester tester, String words) async {
  await tester.longPress(find.text(words).first);
  await settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a channel: a thread\'s replies are off the chat, with a line under the message it hangs from; on a phone the line opens the thread\'s page', (tester) async {
    final net = _Net(_channel());
    await _page(tester, net);
    expect(tester.takeException(), isNull);
    expect(find.text('Standup notes are up'), findsOneWidget);
    expect(find.text('Thanks, reading them'), findsNothing, reason: 'a reply in a thread is not in the chat');
    // The newest reply only on the thread's card under its message (GMFB-135).
    expect(find.descendant(of: find.byKey(const ValueKey('thread-card')), matching: find.text('Added my part')), findsOneWidget, reason: 'the newest reply, on the card');
    expect(find.text('Added my part'), findsOneWidget, reason: 'and nowhere else in the chat');
    expect(find.text('Yes, the usual place'), findsOneWidget, reason: 'the newest reply of the other thread, on its card');
    expect(find.text('2 replies'), findsOneWidget);
    expect(find.text('1 reply'), findsOneWidget);
    // Who wrote last in each: Priya, and yourself.
    final who = [for (final e in find.byKey(const ValueKey('thread-who')).evaluate()) (e.widget as Text).data];
    expect(who, unorderedEquals(['Priya Shah', 'You']));
    // The line is under its message and over the next one.
    final line = tester.getRect(find.byKey(const ValueKey('thread-line-1')));
    expect(line.top, greaterThanOrEqualTo(tester.getRect(find.text('Standup notes are up')).bottom - 0.01));
    expect(line.bottom, lessThanOrEqualTo(tester.getRect(find.text('Lunch at noon?')).top));

    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(find.byType(InboxThreadScreen), findsOneWidget);
    expect(find.byType(InboxThreadPanel), findsNothing);
    final view = find.byType(InboxThreadView);
    expect(find.descendant(of: view, matching: find.text('Standup notes are up')), findsOneWidget, reason: 'the message it hangs from, at its top');
    expect(find.descendant(of: view, matching: find.text('Thanks, reading them')), findsOneWidget);
    expect(find.descendant(of: view, matching: find.text('Added my part')), findsOneWidget);
    expect(find.descendant(of: view, matching: find.text('2 replies')), findsOneWidget);
    expect(find.descendant(of: view, matching: find.text('Yes, the usual place')), findsNothing, reason: 'another thread\'s');
    expect(find.descendant(of: view, matching: find.text('Reply in thread')), findsOneWidget, reason: 'the box');
    // Each reply quotes the thread's first message for an app with no threads: not said again under it here.
    expect(find.descendant(of: view, matching: find.byType(FlatQuote)), findsNothing);
    // Oldest first.
    expect(tester.getRect(find.descendant(of: view, matching: find.text('Thanks, reading them'))).top, lessThan(tester.getRect(find.descendant(of: view, matching: find.text('Added my part'))).top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a wide window with no shell the thread is a panel beside the chat, and its cross puts it away', (tester) async {
    final net = _Net(_channel());
    await _page(tester, net, size: const Size(1280, 832));
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(find.byType(InboxThreadScreen), findsNothing, reason: 'no page over the chat');
    final panel = find.byType(InboxThreadPanel);
    expect(panel, findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Thread')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('#general')), findsOneWidget, reason: 'the chat it is in');
    expect(find.descendant(of: panel, matching: find.text('Added my part')), findsOneWidget);
    expect(find.text('Shipping the build now'), findsOneWidget, reason: 'the chat beside it');
    final rect = tester.getRect(panel);
    expect(rect.left, greaterThan(tester.getRect(find.text('Shipping the build now')).right));
    expect(rect.width, inInclusiveRange(300, 420));
    // The other thread's line opens it in the same place.
    await tester.tap(find.text('1 reply'));
    await settle(tester);
    expect(find.byType(InboxThreadPanel), findsOneWidget);
    expect(find.descendant(of: find.byType(InboxThreadPanel), matching: find.text('Yes, the usual place')), findsOneWidget);
    expect(find.descendant(of: find.byType(InboxThreadPanel), matching: find.text('Added my part')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('thread-panel-close')));
    await settle(tester);
    expect(find.byType(InboxThreadPanel), findsNothing);
    expect(find.text('Shipping the build now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in the app\'s frame the thread is in the aside at the window\'s end, as tall as the window, the chat beside it', (tester) async {
    final net = _Net(_channel());
    final shell = await _framed(tester, net);
    expect(shell.asideOpen, isNull);
    final chatWide = tester.getRect(find.byType(InboxChatScreen));
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(InboxThreadScreen), findsNothing);
    expect(shell.asideOpen, 'inbox:slack:c:1');
    final aside = tester.getRect(find.byKey(const ValueKey('shell-aside')));
    expect((aside.top, aside.bottom, aside.right), (0, 832, 1280), reason: 'the window\'s whole height, at its end');
    expect(aside.width, inInclusiveRange(300, 420));
    final panel = find.byType(InboxThreadPanel);
    expect(find.descendant(of: find.byKey(const ValueKey('shell-aside')), matching: panel), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Added my part')), findsOneWidget);
    // The chat gives it the room: it ends where the aside begins.
    final chat = tester.getRect(find.byType(InboxChatScreen));
    expect(chat.right, lessThanOrEqualTo(aside.left));
    expect(chat.width, lessThan(chatWide.width));
    expect(find.text('Shipping the build now'), findsOneWidget);
    // The line of the thread that is open is drawn held down: found again by the eye.
    expect(tester.widget<ThreadLine>(find.byKey(const ValueKey('thread-line-1'))).open, isTrue);
    expect(tester.widget<ThreadLine>(find.byKey(const ValueKey('thread-line-2'))).open, isFalse);
    // Its head is as tall as the chat's, the rules under the two one line across the window (Matt, 2026-12-10: "make
    // the thread aside top header the same height as the header on the main chat so they line up when on desktop view").
    final chatRule = tester.getRect(find.descendant(of: find.byType(InboxChatScreen), matching: find.byKey(const ValueKey('page-rule'))));
    final threadRule = tester.getRect(find.byKey(const ValueKey('thread-rule')));
    expect((threadRule.top, threadRule.bottom), (chatRule.top, chatRule.bottom));
    if (autoUpdateGoldenFiles) await expectLater(find.byType(AppShell), matchesGoldenFile('../build/threads/slack-thread-aside.png'));

    // Another thread takes its place; the cross puts the aside away and the chat has its room back.
    await tester.tap(find.text('1 reply'));
    await settle(tester);
    expect(shell.asideOpen, 'inbox:slack:c:2');
    expect(find.descendant(of: find.byType(InboxThreadPanel), matching: find.text('Yes, the usual place')), findsOneWidget);
    expect(tester.widget<ThreadLine>(find.byKey(const ValueKey('thread-line-2'))).open, isTrue);
    await tester.tap(find.byKey(const ValueKey('thread-panel-close')));
    await settle(tester);
    expect(shell.asideOpen, isNull);
    expect(find.byType(InboxThreadPanel), findsNothing);
    expect(tester.getRect(find.byType(InboxChatScreen)).width, chatWide.width);
    expect(tester.widget<ThreadLine>(find.byKey(const ValueKey('thread-line-2'))).open, isFalse);

    // Open again, and another chat opened in the pane takes the thread with the chat it was of.
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(shell.asideOpen, isNotNull);
    shell.show(InboxChatScreen(network: net, chatId: 'd'), showing: 'inbox:slack:d');
    await settle(tester);
    expect(shell.asideOpen, isNull);
    expect(find.byType(InboxThreadPanel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-12-10: "make the thread aside resizable like the member list".
  for (final rtl in [false, true]) {
    testWidgets('the line between the chat and its thread is dragged to make the thread wider or narrower, kept, and put back with a double tap${rtl ? ' (mirrored)' : ''}', (tester) async {
      final app = AppState()..set(NavStyle.pref, NavStyle.classic.name);
      final shell = await _framed(tester, _Net(_channel()), app: app, direction: rtl ? TextDirection.rtl : TextDirection.ltr);
      await tester.tap(find.text('2 replies'));
      await settle(tester);
      final aside = find.byKey(const ValueKey('shell-aside'));
      final pane = find.byKey(const ValueKey('shell-pane'));
      final split = find.byKey(const ValueKey('thread-split'));
      expect(split, findsOneWidget);
      final made = tester.getRect(aside).width;
      // The aside at the window's end: its start is the side toward the chat.
      double start() => rtl ? tester.getRect(aside).right : tester.getRect(aside).left;
      final toChat = rtl ? 1.0 : -1.0;
      expect(tester.getCenter(split).dx, closeTo(start(), 1));
      expect(PaneWidth.of(app, 'thread'), isNull);
      // Toward the chat it is wider, the chat giving up the room, and the line goes with it.
      await tester.drag(split, Offset(60 * toChat, 0));
      await tester.pump();
      expect(tester.getRect(aside).width, closeTo(made + 60, 1));
      expect(rtl ? tester.getRect(aside).left : tester.getRect(aside).right, rtl ? 0 : 1280);
      expect(tester.getCenter(split).dx, closeTo(start(), 1));
      expect(PaneWidth.of(app, 'thread'), closeTo(made + 60, 1));
      // No wider than leaves the chat 360.
      await tester.drag(split, Offset(1200 * toChat, 0));
      await tester.pump();
      expect(tester.getRect(pane).width, closeTo(360, 1));
      // No narrower than it is ever made.
      await tester.drag(split, Offset(-1200 * toChat, 0));
      await tester.pump();
      expect(tester.getRect(aside).width, ShellAside.least);
      // Put away and opened again, it is as it was left.
      shell.closeAside();
      await settle(tester);
      expect(split, findsNothing);
      await tester.tap(find.text('2 replies'));
      await settle(tester);
      expect(tester.getRect(aside).width, ShellAside.least);
      // A double tap on the line: as it was made, and nothing kept.
      await tester.tap(split);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(split);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getRect(aside).width, made);
      expect(PaneWidth.of(app, 'thread'), isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Reply in thread, from a message\'s menu, opens its thread to write in; what is sent goes into the thread on the network and is shown there', (tester) async {
    final net = _Net(_channel());
    await _page(tester, net, size: const Size(1280, 832));
    // A message with no thread yet: one is begun under it.
    await _menu(tester, 'Shipping the build now');
    expect(find.text('Reply in thread'), findsOneWidget);
    expect(find.text('Reply'), findsNothing, reason: 'where the chat has threads a reply goes into one');
    await tester.tap(find.text('Reply in thread'));
    await settle(tester);
    final panel = find.byType(InboxThreadPanel);
    expect(panel, findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Shipping the build now')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('No replies yet')), findsOneWidget);
    final box = find.descendant(of: panel, matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(box).focusNode.hasFocus, isTrue, reason: 'opened to write in: its box has the keys');
    // Written in the chat's own composer (Matt, 2026-12-02: "the threads compose should use the same one as the main
    // chat not this custom one"): the same buttons in the same places, greyed out where a thread takes words alone.
    final composer = find.descendant(of: panel, matching: find.byType(InboxComposer));
    expect(find.byType(InboxComposer), findsNWidgets(2), reason: 'the chat\'s, and the thread\'s');
    expect(tester.widget<InboxComposer>(composer).thread, '3');
    for (final key in ['composer-plus', 'composer-stickers', 'composer-mic']) {
      expect(find.byKey(ValueKey(key)), findsNWidgets(2), reason: '$key in the chat and in its thread');
      expect(tester.widget<IconTap>(find.descendant(of: composer, matching: find.byKey(ValueKey(key)))).onPressed, isNull, reason: 'no files into a thread from here');
    }
    await tester.enterText(box, 'Nice, thanks');
    await settle(tester);
    final send = find.descendant(of: composer, matching: find.byKey(const ValueKey('composer-send')));
    expect(send, findsOneWidget, reason: 'Send where the microphone was, as in the chat');
    await tester.tap(send);
    await settle(tester);
    expect(net.threaded, [('3', 'Nice, thanks')]);
    expect(net.quoted, isEmpty);
    expect(tester.widget<EditableText>(box).controller.text, isEmpty);
    expect(find.descendant(of: panel, matching: find.text('Nice, thanks')), findsOneWidget, reason: 'in the thread');
    expect(find.descendant(of: panel, matching: find.text('1 reply')), findsOneWidget);
    // And in the chat only as the message's line.
    expect(find.byKey(const ValueKey('thread-line-3')), findsOneWidget);
    final card = find.descendant(of: find.byKey(const ValueKey('thread-line-3')), matching: find.text('Nice, thanks'));
    expect(card, findsOneWidget, reason: 'the newest reply, on the card (GMFB-135)');
    expect(find.descendant(of: find.byType(InboxChatScreen), matching: find.text('Nice, thanks')).evaluate().where((e) => find.descendant(of: panel, matching: find.byWidget(e.widget)).evaluate().isEmpty && !card.evaluate().contains(e)), isEmpty);

    // Someone else's reply arrives while it is open.
    net.said(InboxMessage(id: '3b', text: 'What changed?', date: _at(300), mine: false, sender: 'Maya Chen', senderId: 'U1', thread: '3'));
    await settle(tester);
    expect(find.descendant(of: panel, matching: find.text('What changed?')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('2 replies')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('where the network refuses what is sent into a thread, the words stay in the box and its reason is said', (tester) async {
    final net = _Net(_channel())..refuse = true;
    await _page(tester, net, size: const Size(1280, 832));
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    final box = find.descendant(of: find.byType(InboxThreadPanel), matching: find.byType(EditableText));
    await tester.enterText(box, 'Can I add one?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(net.threaded, isEmpty);
    expect(tester.widget<EditableText>(box).controller.text, 'Can I add one?');
    expect(find.textContaining('Couldn\'t send: restricted_action'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The toast goes in its own time.
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
  });

  testWidgets('a reply whose thread began before what is held stays in the chat, saying what it answers; its menu opens that thread', (tester) async {
    final net = _Net(_channel());
    await _page(tester, net, size: const Size(1280, 832));
    expect(find.text('Still on for that'), findsOneWidget, reason: 'never out of sight');
    expect(find.text('Offsite in March'), findsOneWidget, reason: 'what it answers, quoted');
    await _menu(tester, 'Still on for that');
    await tester.tap(find.text('Reply in thread'));
    await settle(tester);
    final panel = find.byType(InboxThreadPanel);
    expect(find.descendant(of: panel, matching: find.text('Offsite in March')), findsOneWidget, reason: 'as much of the first message as the reply says');
    expect(find.descendant(of: panel, matching: find.text('Still on for that')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('1 reply')), findsOneWidget);
    await tester.enterText(find.descendant(of: panel, matching: find.byType(EditableText)), 'Me too');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(net.threaded, [('old', 'Me too')], reason: 'into the thread it is in');
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a thread a reaction pressed is given on the network, and a reply deleted there is gone from it', (tester) async {
    final net = _Net(_channel());
    await _page(tester, net, size: const Size(1280, 832));
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    final panel = find.byType(InboxThreadPanel);
    // Its pill pressed gives one (pills again since 2026-12-03, after a while as stickers, GMFB-91).
    await tester.tap(find.descendant(of: find.descendant(of: panel, matching: find.byKey(const ValueKey('reactions-1b'))), matching: find.text('👍')).first);
    await settle(tester);
    expect(net.reacted, isNotEmpty);
    expect((net.reacted.single.$1, net.reacted.single.$2), ('1b', '👍'));
    // A reply's menu has no Reply (the box below is the reply), and Delete takes it out of the thread.
    await _menu(tester, 'Thanks, reading them');
    expect(find.text('Reply in thread'), findsOneWidget, reason: 'the box\'s hint only');
    expect(find.text('Reply'), findsNothing);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(net.deleted, [('1a', false)]);
    expect(find.descendant(of: panel, matching: find.text('Thanks, reading them')), findsNothing);
    expect(find.descendant(of: panel, matching: find.text('1 reply')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with one person the line is under the bubble, at its side', (tester) async {
    final net = _Net(_channel(), group: false);
    await _page(tester, net);
    expect(find.text('Thanks, reading them'), findsNothing);
    final theirs = tester.getRect(find.byKey(const ValueKey('thread-line-1')));
    final mine = _Net(_channel()..add(InboxMessage(id: '3a', text: 'Done', date: _at(22), mine: false, sender: 'Maya Chen', senderId: 'U1', thread: '3')), group: false);
    expect(theirs.top, greaterThanOrEqualTo(tester.getRect(find.text('Standup notes are up')).bottom));
    await _page(tester, mine);
    final bubble = tester.getRect(find.text('Shipping the build now'));
    final line = tester.getRect(find.descendant(of: find.byKey(const ValueKey('thread-line-3')), matching: find.byKey(const ValueKey('thread-card'))));
    expect(line.top, greaterThanOrEqualTo(bubble.bottom));
    expect((line.right - bubble.right).abs(), lessThan(32), reason: 'under this person\'s own bubble, ending where it ends');
    expect(line.right, greaterThan(300));
    // With one person, whoever the network gives no name is the chat's: in the line, and in the thread's lines.
    final nameless = _Net([
      InboxMessage(id: '1', text: 'Are you around?', date: _at(0), mine: true, senderId: 'U9'),
      InboxMessage(id: '1a', text: 'In an hour', date: _at(5), mine: false, senderId: 'U1', thread: '1'),
    ], group: false);
    await _page(tester, nameless);
    expect(tester.widget<Text>(find.byKey(const ValueKey('thread-who'))).data, 'Maya Chen');
    expect(find.textContaining('Someone'), findsNothing);
    await tester.tap(find.text('1 reply'));
    await settle(tester);
    expect(find.descendant(of: find.byType(InboxThreadView), matching: find.text('Maya Chen')), findsOneWidget);
    expect(find.text('Someone'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('where a reply and a thread are two things (Matrix) the menu offers both, and Reply opens no thread', (tester) async {
    final net = _Net(_channel(), both: true);
    await _page(tester, net, size: const Size(1280, 832));
    await _menu(tester, 'Shipping the build now');
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Reply in thread'), findsOneWidget);
    await tester.tap(find.text('Reply'));
    await settle(tester);
    expect(find.byType(InboxThreadPanel), findsNothing);
    await _menu(tester, 'Shipping the build now');
    await tester.tap(find.text('Reply in thread'));
    await settle(tester);
    expect(find.byType(InboxThreadPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a network with no threads is as it was: every message in the chat, and Reply in its menu', (tester) async {
    final net = _Net(_channel(), threads: false);
    await _page(tester, net);
    // Its messages name no thread: a quote is a quote.
    final plain = _Net([for (final m in _channel()) InboxMessage(id: m.id, text: m.text, date: m.date, mine: m.mine, sender: m.sender, senderId: m.senderId, replyTo: m.replyTo, replyText: m.replyText, replySender: m.replySender)], threads: false);
    await _page(tester, plain);
    expect(find.text('Thanks, reading them'), findsOneWidget);
    expect(find.text('Yes, the usual place'), findsOneWidget);
    expect(find.byType(ThreadLine), findsNothing);
    await _menu(tester, 'Shipping the build now');
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Reply in thread'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a window made too narrow for both: the thread stands in the chat\'s place, and back puts it away', (tester) async {
    final net = _Net(_channel());
    final shell = await _framed(tester, net);
    await tester.tap(find.text('2 replies'));
    await settle(tester);
    expect(shell.asideOpen, 'inbox:slack:c:1');
    // Narrower: still the list and the pane side by side, the pane too narrow for a chat and a thread.
    tester.view.physicalSize = const Size(760, 832) * 2;
    await settle(tester);
    expect(tester.takeException(), isNull);
    final aside = tester.getRect(find.byKey(const ValueKey('shell-aside')));
    final pane = tester.getRect(find.byKey(const ValueKey('shell-pane')));
    expect((aside.left, aside.right), (pane.left, 760), reason: 'all of the pane');
    expect(find.descendant(of: find.byType(InboxThreadPanel), matching: find.text('Added my part')), findsOneWidget);
    // Back (a phone's, a mouse's side button) closes the thread before anything else.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(shell.asideOpen, isNull);
    expect(find.byType(InboxThreadPanel), findsNothing);
    expect(find.byType(InboxChatScreen), findsOneWidget, reason: 'the chat is still open');
    expect(tester.takeException(), isNull);
  });
}
