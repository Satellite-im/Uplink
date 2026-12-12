import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'dart:convert';
import 'dart:io' show Directory;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/chat_links.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/merged_chats.dart';
import 'package:ghost_messaging/sms.dart' show Conversation;
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart';
import 'package:ghost_messaging/ui/me.dart' show NetworkMark;

import 'support/list_harness.dart';

/// A network signed in, held in memory, keeping what was asked of it.
class _Net extends InboxNetwork {
  _Net(this.id, this.name, this._chats, this._messages);
  @override
  final String id;
  @override
  final String name;
  final List<InboxChat> _chats;
  final Map<String, List<InboxMessage>> _messages;
  final sent = <(String, String)>[];
  final read = <String>[];
  final reacted = <(String, String, String)>[];
  final replied = <(String, String, String)>[];
  final archivedHere = <(String, bool)>[];
  String? watched;

  @override
  InboxState get state => InboxState.ready;
  @override
  String? get error => null;
  @override
  String? get account => '@matt';
  @override
  List<InboxChat> get chats => _chats;
  @override
  bool get canReact => true;
  @override
  bool get canReply => true;
  @override
  List<InboxMessage> messagesOf(String chatId) => _messages[chatId] ?? const [];
  @override
  Future<void> load(String chatId, {bool older = false}) async {}
  @override
  Future<void> send(String chatId, String text) async {
    sent.add((chatId, text));
    final now = DateTime.now();
    _messages[chatId] = [...messagesOf(chatId), InboxMessage(id: 'n${sent.length}', text: text, date: now, mine: true)];
    final i = _chats.indexWhere((c) => c.id == chatId);
    if (i >= 0) _chats[i] = _chats[i].copyWith(date: now, snippet: text, lastFromMe: true);
    notifyListeners();
  }

  /// [chatId] hears [text] now.
  void hear(String chatId, String text, {DateTime? at}) {
    final when = at ?? DateTime.now();
    _messages[chatId] = [...messagesOf(chatId), InboxMessage(id: 'h${when.microsecondsSinceEpoch}', text: text, date: when, mine: false)];
    final i = _chats.indexWhere((c) => c.id == chatId);
    _chats[i] = _chats[i].copyWith(date: when, snippet: text, lastFromMe: false, unread: _chats[i].unread + 1);
    notifyListeners();
  }

  @override
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) async => reacted.add((chatId, messageId, emoji));
  @override
  Future<void> reply(String chatId, String messageId, String text) async => replied.add((chatId, messageId, text));
  @override
  Future<void> archive(String chatId, bool archived) async {
    archivedHere.add((chatId, archived));
    await super.archive(chatId, archived);
  }

  @override
  Future<void> markRead(String chatId) async => read.add(chatId);
  @override
  set watching(String? chatId) => watched = chatId;
  @override
  Future<void> start(AppState app) async {}
  @override
  Future<void> signOut() async {}
}

void main() {
  late _Net telegram, discord;
  late AppState app;
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));

  setUp(() {
    app = AppState();
    ChatLinks.reset(app);
    MergedChats.reset();
    MergedChats.isFriend = (address) => address == 'kevin';
    MergedChats.readPart = (id) async => null;
    telegram = _Net('telegram', 'Telegram', [
      InboxChat(network: 'telegram', id: 't-kev', title: 'Kevin Ortiz', date: ago(30), snippet: 'see you there', unread: 1),
      InboxChat(network: 'telegram', id: 't-jo', title: 'Jo Park', date: ago(50), snippet: 'ok'),
      InboxChat(network: 'telegram', id: 't-crew', title: 'Weekend crew', date: ago(60), snippet: 'tent', group: true),
    ], {
      't-kev': [
        InboxMessage(id: '1', text: 'on telegram now', date: ago(40), mine: false),
        InboxMessage(id: '2', text: 'see you there', date: ago(30), mine: false),
      ],
    })
      ..listStore = app;
    discord = _Net('discord', 'Discord', [
      InboxChat(network: 'discord', id: 'd-kev', title: 'kevo', date: ago(10), snippet: 'gg', unread: 2),
    ], {
      'd-kev': [
        InboxMessage(id: '1', text: 'that game though', date: ago(35), mine: false),
        InboxMessage(id: '2', text: 'gg', date: ago(10), mine: false),
      ],
    })
      ..listStore = app;
    Inbox.instance = Inbox.of([telegram, discord]);
  });

  tearDown(() {
    Inbox.instance = null;
    ChatLinks.reset();
    MergedChats.reset();
  });

  group('links', () {
    test('linked chats are one person; another link joins them; unlinking the last but one lets the person go', () {
      final links = ChatLinks.instance;
      final p = links.link('telegram:t-kev', 'discord:d-kev');
      expect(links.personOf('telegram:t-kev'), p);
      expect(links.membersOf(p), ['telegram:t-kev', 'discord:d-kev']);
      // A third, linked to one already linked, is the same person.
      expect(links.link('text:kevin', 'discord:d-kev'), p);
      expect(links.membersOf(p), hasLength(3));
      links.unlink('text:kevin');
      expect(links.personOf('text:kevin'), isNull);
      expect(links.membersOf(p), hasLength(2));
      links.unlink('discord:d-kev');
      expect(links.people, isEmpty, reason: 'a person with one chat left has no one else to be');
    });

    test('kept in one choice under inbox_ (the account keeps those), and a list joined from two devices settles on the newest of each', () async {
      final links = ChatLinks.instance;
      final p = links.link('telegram:t-kev', 'discord:d-kev');
      final first = app.choice(ChatLinks.key, '');
      expect(ChatLinks.key, startsWith('inbox_'));
      // Later, on this device, Discord's is let go.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      links.unlink('discord:d-kev');
      final later = app.choice(ChatLinks.key, '');
      // Another device still holds the first list. Joined as lib/kept_lists.dart joins them, both ways: by adding what
      // one side lacks. Either way the unlink, being newer, stands.
      Set<String> items(String s) => s.split('\u001f').where((x) => x.isNotEmpty).toSet();
      final joined = items(first).union(items(later)).join('\u001f');
      for (final kept in [joined]) {
        final other = AppState()..set(ChatLinks.key, kept);
        ChatLinks.reset(other);
        expect(ChatLinks.instance.personOf('discord:d-kev'), isNull);
        expect(ChatLinks.instance.personOf('telegram:t-kev'), isNull);
        expect(ChatLinks.instance.people, isEmpty);
      }
      expect(p, isNotEmpty);
    });

    test('a chat chosen to write on is kept with when it was chosen', () {
      final links = ChatLinks.instance;
      final p = links.link('telegram:t-kev', 'discord:d-kev');
      expect(links.chosen(p), isNull);
      links.choose(p, 'telegram:t-kev');
      expect(links.chosen(p)!.address, 'telegram:t-kev');
    });
  });

  group('the merged chat', () {
    test('one chat for the person: the first linked one\'s name, the newest words, the unread summed; the rest stand alone', () {
      ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      final merged = MergedChats.instance;
      final chats = merged.chats;
      expect(chats, hasLength(1));
      expect(chats.single.title, 'Kevin Ortiz');
      expect(chats.single.snippet, 'gg');
      expect(chats.single.unread, 3);
      expect(merged.folds(telegram.chats.first), isTrue);
      expect(merged.folds(telegram.chats[1]), isFalse);
      expect(Inbox.instance.named('linked'), same(merged), reason: 'found by its id, as every chat\'s network is');
      expect(Inbox.instance.networks, isNot(contains(merged)), reason: 'never listed with the networks (Settings)');
    });

    test('found by the name they have on any of their chats', () {
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      expect(MergedChats.instance.answers(p, 'kevo'), isTrue);
      expect(MergedChats.instance.answers(p, 'ortiz'), isTrue);
      expect(MergedChats.instance.answers(p, 'jo park'), isFalse);
    });

    test('a person with only one chat signed in here is not merged: that chat stands as itself', () {
      ChatLinks.instance.link('telegram:t-kev', 'instagram:i-kev');
      expect(MergedChats.instance.chats, isEmpty);
      expect(MergedChats.instance.folds(telegram.chats.first), isFalse);
    });

    test('its history is every chat\'s, oldest first by time, each message marked with where it was', () {
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      final list = MergedChats.instance.messagesOf(p);
      expect([for (final m in list) (m.text, m.via)], [
        ('on telegram now', 'telegram'),
        ('that game though', 'discord'),
        ('see you there', 'telegram'),
        ('gg', 'discord'),
      ]);
    });

    test('the next message goes where the conversation last was, unless another was chosen since; it follows a newer message elsewhere', () async {
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      final merged = MergedChats.instance;
      expect(merged.target(p), 'discord:d-kev', reason: 'Discord had the newest message');
      await merged.send(p, 'yo');
      expect(discord.sent.last, ('d-kev', 'yo'));

      merged.choose(p, 'telegram:t-kev');
      expect(merged.target(p), 'telegram:t-kev');
      await merged.send(p, 'switching to telegram');
      expect(telegram.sent.last, ('t-kev', 'switching to telegram'));

      // Kevin answers on Discord afterwards: the conversation is there now.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      discord.hear('d-kev', 'nah, here');
      expect(merged.target(p), 'discord:d-kev');
    });

    test('a reaction and a reply go to the network of the message they are on', () async {
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      final merged = MergedChats.instance;
      final onTelegram = merged.messagesOf(p).firstWhere((m) => m.via == 'telegram');
      final onDiscord = merged.messagesOf(p).firstWhere((m) => m.via == 'discord');
      await merged.react(p, onTelegram.id, '👍');
      expect(telegram.reacted.single, ('t-kev', '1', '👍'));
      await merged.reply(p, onDiscord.id, 'lol');
      expect(discord.replied.single, ('d-kev', '1', 'lol'));
      expect(telegram.replied, isEmpty);
    });

    test('read, archived and pinned together; archived whole, it is in the Archive', () async {
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      final merged = MergedChats.instance;
      await merged.markRead(p);
      expect(telegram.read, ['t-kev']);
      expect(discord.read, ['d-kev']);
      await merged.archive(p, true);
      expect(telegram.archivedHere, [('t-kev', true)]);
      expect(discord.archivedHere, [('d-kev', true)]);
      expect(merged.chats, isEmpty);
      expect(merged.archivedChats.single.id, p);
      await merged.archive(p, false);
      expect(merged.chats.single.id, p);
    });

    test('a conversation kept with the phone\'s messages (an Uplink friend\'s) is one of the person\'s chats; words go to it over Uplink', () async {
      final phone = ListPhone([ListPhone.conversation(7, 'kevin', 'You: later', name: 'Kevin', minutes: 1)])..install();
      phone.messages[7] = [
        {'id': 2, 'kind': 'net', 'address': 'kevin', 'body': 'later', 'date': ago(1).millisecondsSinceEpoch, 'outgoing': true, 'state': 'delivered'},
        {'id': 1, 'kind': 'net', 'address': 'kevin', 'body': 'hi on uplink', 'date': ago(45).millisecondsSinceEpoch, 'outgoing': false},
      ];
      final sentWords = <(String, String)>[];
      MergedChats.sendWords = (a, w) async => sentWords.add((a, w));
      addTearDown(() => MergedChats.sendWords = (a, w) async {});
      final p = ChatLinks.instance.link('text:kevin', 'telegram:t-kev');
      final merged = MergedChats.instance;
      expect(merged.chats, isEmpty, reason: 'the conversation is not known until the list tells of it');
      final convs = [ListPhone.conversation(7, 'kevin', 'You: later', name: 'Kevin', minutes: 1)];
      merged.noteTexts([for (final c in convs) _conversation(c)]);
      expect(merged.chats.single.title, 'Kevin', reason: 'named as the first linked');
      expect(merged.chats.single.snippet, 'later');
      expect(merged.foldsText(_conversation(convs.first)), isTrue);
      await merged.load(p);
      final list = merged.messagesOf(p);
      expect([for (final m in list) (m.text, m.via)], [('hi on uplink', 'uplink'), ('on telegram now', 'telegram'), ('see you there', 'telegram'), ('later', 'uplink')]);
      expect(merged.target(p), 'text:kevin');
      await merged.send(p, 'sup');
      expect(sentWords, [('kevin', 'sup')]);
    });

    // A ticket: "Can't switch to 'message on uplink' ... I have to click something else then click uplink again for it
    // to work." Uplink had been chosen once; a newer message elsewhere took the next one there; choosing Uplink again
    // was the same choice as kept, so it was let go and the newer message still won.
    test('a chat chosen again after a newer message elsewhere is chosen at once, Uplink too', () async {
      ListPhone(const []).install();
      final sentWords = <(String, String)>[];
      MergedChats.sendWords = (a, w) async => sentWords.add((a, w));
      addTearDown(() => MergedChats.sendWords = (a, w) async {});
      final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      ChatLinks.instance.link('text:kevin', 'telegram:t-kev');
      final merged = MergedChats.instance;
      merged.noteTexts([_conversation(ListPhone.conversation(7, 'kevin', 'hi on uplink', name: 'Kevin', minutes: 45))]);
      expect(merged.target(p), 'discord:d-kev', reason: 'Discord had the newest message');

      merged.choose(p, 'text:kevin');
      expect(merged.target(p), 'text:kevin');

      await Future<void>.delayed(const Duration(milliseconds: 2));
      discord.hear('d-kev', 'over here now');
      expect(merged.target(p), 'discord:d-kev');

      // Uplink, chosen straight away again: no other first.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      merged.choose(p, 'text:kevin');
      expect(merged.target(p), 'text:kevin');
      await merged.send(p, 'on uplink');
      expect(sentWords, [('kevin', 'on uplink')]);
      expect(discord.sent, isEmpty);
    });
  });

  group('files', () {
    setUp(() {
      MergedChats.isFriend = (address) => address == '@kevin';
    });

    test('with Uplink chosen, files go to the friend as a card, then the words; to a number, as a picture message', () async {
      ListPhone(const []).install();
      final friendFiles = <(String, List<String>)>[];
      final words = <(String, String)>[];
      final texted = <(String, String, List<String>)>[];
      MergedChats.sendFriendFiles = (a, paths) async => friendFiles.add((a, paths));
      MergedChats.sendWords = (a, w) async => words.add((a, w));
      MergedChats.sendTextFiles = (a, caption, paths) async => texted.add((a, caption, paths));
      final merged = MergedChats.instance;
      final p = ChatLinks.instance.link('text:@kevin', 'telegram:t-kev');
      merged.noteTexts([_conversation(ListPhone.conversation(7, '@kevin', 'later', name: 'Kevin', minutes: 1))]);
      merged.watching = p;
      expect(merged.target(p), 'text:@kevin');
      expect(merged.canSendFiles, isTrue, reason: 'the + is offered with Uplink chosen');
      await merged.sendFiles(p, ['/tmp/a.jpg'], caption: 'look');
      expect(friendFiles.single.$1, '@kevin');
      expect(friendFiles.single.$2, ['/tmp/a.jpg']);
      expect(words, [('@kevin', 'look')]);

      final q = ChatLinks.instance.link('text:+15550001', 'discord:d-kev');
      merged.noteTexts([_conversation(ListPhone.conversation(8, '+15550001', 'hey', name: 'Kev', minutes: 0))]);
      merged.choose(q, 'text:+15550001');
      await merged.sendFiles(q, ['/tmp/b.png'], caption: 'pic');
      expect(texted.single.$1, '+15550001');
      expect(texted.single.$2, 'pic');
      expect(texted.single.$3, ['/tmp/b.png']);
      merged.watching = null;
    });

    test('a text\'s picture is drawn as a picture, read from the phone when wanted; a friend\'s card of files as its files', () async {
      final phone = ListPhone(const [])..install();
      final cardWords = '📎 tickets.pdf (240 KB)\nGhost file: {"s":"${'a' * 64}","a":[{"id":"${'b' * 32}","k":"${base64.encode(List.filled(32, 1))}","p":"${base64.encode(List.filled(8, 2))}","n":"tickets.pdf","z":245760,"c":262144,"m":"application/pdf"}]}';
      phone.messages[7] = [
        {'id': 3, 'kind': 'net', 'address': '@kevin', 'body': cardWords, 'date': ago(2).millisecondsSinceEpoch, 'outgoing': false},
        {'id': 2, 'kind': 'mms', 'address': '@kevin', 'body': '', 'date': ago(5).millisecondsSinceEpoch, 'outgoing': false, 'parts': [{'id': 987650055, 'type': 'image/jpeg', 'name': 'beach.jpg'}]},
      ];
      // Brought fresh from the phone, whatever an earlier run left.
      final kept = Directory('${Directory.systemTemp.path}/ghost-text-files/987650055');
      if (kept.existsSync()) kept.deleteSync(recursive: true);
      final read = <int>[];
      MergedChats.readPart = (id) async {
        read.add(id);
        return Uint8List.fromList([1, 2, 3]);
      };
      final merged = MergedChats.instance;
      final p = ChatLinks.instance.link('text:@kevin', 'telegram:t-kev');
      merged.noteTexts([_conversation(ListPhone.conversation(7, '@kevin', 'later', name: 'Kevin', minutes: 1))]);
      await merged.load(p);
      final texts = merged.messagesOf(p).where((m) => m.via == 'uplink').toList();
      final picture = texts.firstWhere((m) => m.media.isNotEmpty && m.media.first.kind == 'photo');
      expect(picture.media.single.name, 'beach.jpg');
      expect(picture.media.single.path, isNull);
      final files = texts.firstWhere((m) => m.media.isNotEmpty && m.media.first.kind == 'file');
      expect(files.text, isEmpty, reason: 'the card\'s words are not shown: its files are');
      expect(files.media.single.name, 'tickets.pdf');

      merged.wantFile(picture.media.single.fileId);
      // Until it is written, however long the machine's disk takes: 50 ms was too short on a busy Linux runner in CI
      // (2026-12-11).
      String? path() => merged.messagesOf(p).firstWhere((m) => m.id == picture.id).media.single.path;
      for (var i = 0; i < 800 && path() == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(path(), isNotNull, reason: 'drawn once it is on this device');
      expect(read, [987650055]);
    });
  });

  group('screens', () {
    Future<void> showList(WidgetTester tester, {TextDirection? direction}) async {
      ListPhone([ListPhone.conversation(1, '+15551230001', 'Sounds good', name: 'Maya Chen', minutes: 4)]).install();
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ConversationsScreen(), app, direction: direction);
    }

    for (final direction in TextDirection.values) {
      testWidgets('one row for the person in Messages; opened, every message marked with where, and a dropdown that chooses where the next goes (${direction.name})', (tester) async {
        final p = ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
        await showList(tester, direction: direction);
        expect(find.text('Kevin Ortiz'), findsOneWidget);
        expect(find.text('kevo'), findsNothing, reason: 'Discord\'s chat is in Kevin\'s row');
        expect(find.text('Jo Park'), findsOneWidget);
        // The row wears the mark of where the next message goes: Discord, with the newest.
        final row = find.ancestor(of: find.text('Kevin Ortiz'), matching: find.byType(InboxChatRow));
        expect(tester.widget<NetworkMark>(find.descendant(of: row, matching: find.byType(NetworkMark))).network.id, 'discord');

        await tester.tap(find.text('Kevin Ortiz'));
        await settle(tester);
        expect(find.text('on telegram now'), findsOneWidget);
        expect(find.text('that game though'), findsOneWidget);
        expect(telegram.watched, 't-kev');
        expect(discord.watched, 'd-kev');
        expect(telegram.read, contains('t-kev'));
        expect(discord.read, contains('d-kev'));
        expect(find.text('Telegram · Discord'), findsOneWidget, reason: 'the header says where the chat is');
        // Each run says where: the last of each has its network's mark by its time.
        expect(find.byKey(ValueKey('via-discord:d-kev\u001e2')), findsOneWidget);
        expect(find.byKey(ValueKey('via-telegram:t-kev\u001e2')), findsOneWidget);

        // Where the next goes: Discord, with the newest message; the same box as every chat's.
        final sendOn = find.byKey(const ValueKey('send-on'));
        expect(find.descendant(of: sendOn, matching: find.text('Discord')), findsOneWidget);
        expect(find.byType(InboxComposer), findsOneWidget);
        expect(find.text('Message on Discord'), findsOneWidget);
        // Laid along the line as it reads: "Send on" before the pill, on the right in a mirrored language.
        final label = tester.getCenter(find.text('Send on')).dx, pill = tester.getCenter(sendOn).dx;
        expect(direction == TextDirection.rtl ? label > pill : label < pill, isTrue);

        await tester.tap(sendOn);
        await settle(tester);
        await tester.tap(find.text('Telegram').last);
        await settle(tester);
        expect(ChatLinks.instance.chosen(p)!.address, 'telegram:t-kev');
        expect(find.text('Message on Telegram'), findsOneWidget);
        await tester.enterText(find.byType(EditableText).last, 'over here');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        expect(telegram.sent.last, ('t-kev', 'over here'));
        expect(discord.sent, isEmpty);
      });
    }

    testWidgets('a chat\'s menu links it to another of the same person\'s, and the merged chat\'s menu separates them', (tester) async {
      tester.view.physicalSize = const Size(412, 892) * 2.0;
      await showList(tester);
      expect(find.text('kevo'), findsOneWidget);
      // The menu of Kevin's Telegram chat, from a mouse's other button.
      await tester.tap(find.text('Kevin Ortiz'), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Same person as…'));
      await settle(tester);
      // The picker: chats with one person, the group not among them, the chat itself not either.
      expect(find.text('Weekend crew'), findsNothing);
      expect(find.byKey(const ValueKey('combine-telegram:t-kev')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('combine-discord:d-kev')));
      await settle(tester);
      final p = ChatLinks.instance.personOf('telegram:t-kev');
      expect(p, isNotNull);
      expect(ChatLinks.instance.personOf('discord:d-kev'), p);
      expect(find.text('kevo'), findsNothing, reason: 'one row now');
      // The toast that said so goes before the menu is opened over where it was.
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);

      await tester.tap(find.text('Kevin Ortiz'), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Linked chats…'));
      await settle(tester);
      await tester.tap(find.text('Separate all'));
      await settle(tester);
      expect(ChatLinks.instance.people, isEmpty);
      expect(find.text('kevo'), findsOneWidget);
    });

    testWidgets('the person is counted once among what is unread', (tester) async {
      ChatLinks.instance.link('telegram:t-kev', 'discord:d-kev');
      await showList(tester);
      expect(MergedChats.instance.unreadChats, 1);
      expect(find.byType(InboxChatRow), findsNWidgets(3), reason: 'Kevin, Jo and the crew: Kevin once');
    });
  });
}

Conversation _conversation(Map<String, Object?> m) => Conversation.from(m);
