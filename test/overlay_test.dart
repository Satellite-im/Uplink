import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/chat_notice.dart';
import 'package:ghost_messaging/standalone/overlay.dart';

/// The phone's own channel, as a test holds it: a texts conversation (id 7) and a contact, and every call it is asked.
class _Phone implements SmsCalls {
  final asked = <String>[];

  /// What each friend's notification was told to say (`notifyChat`, android Notifier.chat).
  final notices = <Map>[];
  String buddies = jsonEncode([
    {'u': 'bee', 'i': 'b' * 32, 'k': 'x', 'n': 'Bee', 'b': '', 's': 'yes', 'a': 0},
  ]);

  /// The phone's encryption records (android E2e.list).
  List<Object?> records = [
    {'address': '+15551234567', 'state': 'on', 'friend': 'yes'},
  ];

  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) async {
    asked.add(method);
    if (method == 'notifyChat') notices.add(arguments as Map);
    final Object? answer = switch (method) {
      'buddiesKept' => buddies,
      'conversationsPage' => {
          'items': [
            {'id': 7, 'date': 5000, 'people': [{'address': '+15551234567', 'name': 'Sam'}], 'snippet': 'a text', 'unread': false, 'error': false, 'archived': false},
          ],
          'next': null,
        },
      'messages' => [
          {'id': 1, 'kind': 'sms', 'address': '+15551234567', 'body': 'a text', 'date': 5000, 'outgoing': false, 'state': 'received'},
        ],
      'e2eList' => records,
      'searchContacts' => [
          {'name': 'Sam', 'address': '+15551234567'},
        ],
      'archivedCount' => 2,
      _ => null,
    };
    return answer as T?;
  }
}

/// On the Android phone, friends by username kept in Dart beside its texts (lib/standalone/overlay.dart; Matt,
/// 2026-11-15: "Yes, Android next").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Phone phone;
  late OverlayCalls calls;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('overlay');
    phone = _Phone();
    calls = OverlayCalls(phone, File('${root.path}/chats.json'));
    await calls.load();
    // A notification is said as its message comes, not a moment after (a run of them said once has its own test).
    ChatNotice.after = Duration.zero;
  });
  tearDown(() async {
    await calls.flushed();
    root.deleteSync(recursive: true);
    ChatNotice.resetTiming();
    UsernameOverlay.replyEvery = const Duration(seconds: 1);
  });

  test('it stands on the phone: the phone\'s screens stay the phone\'s', () {
    final before = Sms.calls;
    Sms.calls = calls;
    addTearDown(() => Sms.calls = before);
    expect(Sms.remote, isFalse);
    expect(Sms.paired, isFalse);
    // Everything the phone can do is still offered: pictures, stickers, voice, deleting (Matt, 2026-11-15: "Im missing
    // the button to send picture and videos to people").
    for (final what in ['sendPictures', 'sendSticker', 'sendVoice', 'deleteThreads', 'deleteMessage', 'editMessage', 'e2eOffer']) {
      expect(Sms.can(what), isTrue, reason: what);
    }
  });

  test('a friend by username\'s words are kept here, and the list is the phone\'s with them', () async {
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'hi from an iPhone', 'at': 9000});
    expect(phone.asked, isNot(contains('netTextIn')), reason: 'Android has no room for someone with no number');
    final page = (await calls.invokeMethod<Map>('conversationsPage', {'limit': 30, 'offset': 0, 'pinned': true}))!;
    final items = [for (final c in page['items'] as List) Conversation.from(c as Map)];
    expect(items.map((c) => c.people.single.address), containsAll(['+15551234567', '@bee']));
    final bee = items.firstWhere((c) => c.people.single.address == '@bee');
    expect(bee.id, greaterThanOrEqualTo(OverlayCalls.base));
    expect(bee.title, 'Bee');
    expect(bee.unread, isTrue);
    // Its messages are kept here; the phone's conversation is the phone's.
    final mine = [for (final m in (await calls.invokeMethod<List>('messages', {'thread': bee.id, 'limit': 50}))!) Message.from(m as Map)];
    expect(mine.single.body, 'hi from an iPhone');
    phone.asked.clear();
    final theirs = (await calls.invokeMethod<List>('messages', {'thread': 7, 'limit': 50}))!;
    expect((theirs.single as Map)['body'], 'a text');
    expect(phone.asked, ['messages']);
    // A later lot is the phone's alone: these come once.
    final later = (await calls.invokeMethod<Map>('conversationsPage', {'limit': 30, 'offset': 30}))!;
    expect([for (final c in later['items'] as List) (c as Map)['id']], isNot(contains(bee.id)));
  });

  // Matt, 2026-11-20: "rework the onboarding on mobile so that SMS is not required and you can 'skip this step'".
  test('with texts off, Android is asked for no conversations; friends\' chats go on; a number says why it can\'t', () async {
    Sms.textsOff = true;
    addTearDown(() => Sms.textsOff = false);
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'hi', 'at': 9000});
    phone.asked.clear();
    final page = (await calls.invokeMethod<Map>('conversationsPage', {'limit': 30, 'offset': 0, 'pinned': true}))!;
    expect([for (final c in page['items'] as List) Conversation.from(c as Map).people.single.address], ['@bee']);
    expect(await calls.invokeMethod('archivedCount', const {}), 0);
    expect(phone.asked, isNot(anyOf(contains('conversationsPage'), contains('archivedCount'))));
    expect(() => calls.invokeMethod('threadFor', {'addresses': ['+15551234567']}), throwsA(isA<StateError>().having((e) => e.message, 'says', textsOffWords)));
    expect(() => calls.invokeMethod('send', {'addresses': ['+15551234567'], 'body': 'x'}), throwsA(isA<StateError>()));
  });

  test('sending, where things stand, contacts: friends by username added to the phone\'s', () async {
    final row = (await calls.invokeMethod<int>('netTextOut', {'address': '@bee', 'body': 'going'}))!;
    await calls.invokeMethod('netTextState', {'id': row, 'state': 'delivered'});
    expect(phone.asked, isNot(contains('netTextState')));
    // A phone row's state is the phone's.
    await calls.invokeMethod('netTextState', {'id': 3, 'state': 'sent'});
    expect(phone.asked, contains('netTextState'));

    final states = [for (final s in (await calls.invokeMethod<List>('e2eList'))!) E2eState.from(s as Map)];
    expect(states.map((s) => s.address), ['+15551234567', '@bee']);
    expect(states.last.isFriend, isTrue);
    final found = (await calls.invokeMethod<List>('searchContacts', {'query': 'be'}))!;
    expect(found.map((c) => (c as Map)['address']), containsAll(['+15551234567', '@bee']));
    expect((await calls.invokeMethod<Map>('contact', {'address': '@bee'}))!['name'], 'Bee');
    expect(await calls.invokeMethod<int>('threadFor', {'addresses': ['@bee']}), greaterThanOrEqualTo(OverlayCalls.base));
    phone.asked.clear();
    await calls.invokeMethod('threadFor', {'addresses': ['+15551234567']});
    expect(phone.asked, ['threadFor']);
  });

  test('a new friend by username is read as the phone keeps the list', () async {
    expect(await calls.invokeMethod('contact', {'address': '@cee'}), {'address': '@cee', 'name': null});
    phone.buddies = jsonEncode([
      {'u': 'cee', 'i': 'c' * 32, 'k': 'x', 'n': 'Cee', 'b': '', 's': 'yes', 'a': 0},
    ]);
    await calls.invokeMethod('buddiesKeep', {'json': phone.buddies});
    expect(phone.asked, contains('buddiesKeep'), reason: 'the phone works out the sealing keys from it');
    expect((await calls.invokeMethod<Map>('contact', {'address': '@cee'}))!['name'], 'Cee');
  });

  // Found in review, 2026-11-23: who sent a friend's words, and where they go, is decided by the ids the records name
  // (lib/friends/friends.dart), so a friend by username's record names them, and nothing else can be one.
  test('friends by username are one record each, naming the install their username stands for and their others; a phone record under a username is no one\'s', () async {
    phone.buddies = jsonEncode([
      {'u': 'bee', 'i': 'b' * 32, 'k': 'x', 'n': 'Bee', 's': 'yes', 'a': 1},
      // The same username again, an install of theirs that came with a new key: the newest stands for them.
      {'u': 'bee', 'i': 'd' * 32, 'k': 'x', 'n': 'Bee', 's': 'yes', 'a': 2},
      {'u': 'cee', 'i': 'c' * 32, 'k': 'x', 'n': 'Cee', 's': 'invited', 'a': 3},
    ]);
    await calls.invokeMethod('buddiesKeep', {'json': phone.buddies});
    phone.records = [
      {'address': '+15551234567', 'state': 'on', 'friend': 'yes', 'id': 'a' * 32},
      // A text from a sender that named itself "@bee" (some networks let it): an encryption record under a username.
      {'address': '@bee', 'state': 'on', 'friend': 'yes', 'id': 'e' * 32},
    ];
    final states = [for (final s in (await calls.invokeMethod<List>('e2eList'))!) E2eState.from(s as Map)];
    expect(states.map((s) => s.address), ['+15551234567', '@bee']);
    expect(states.map((s) => s.id), ['a' * 32, 'd' * 32]);
    expect(states.last.otherIds, ['b' * 32]);
    expect(states.last.isFriend, isTrue);
    // The conversation's own word on where things stand is that one record too.
    expect(E2eState.from((await calls.invokeMethod<Map>('e2e', {'address': '@bee'}))!).id, 'd' * 32);
  });

  test('deleting several: each kept where it is', () async {
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'x', 'at': 1});
    final bee = (await calls.invokeMethod<int>('threadFor', {'addresses': ['@bee']}))!;
    phone.asked.clear();
    await calls.invokeMethod('deleteThreads', {'threads': [7, bee]});
    expect(calls.chats.threads, isEmpty);
    expect(phone.asked, ['deleteThreads']);
    expect(await calls.invokeMethod('archivedCount'), 2);
  });

  test('kept across a restart', () async {
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'stays', 'at': 1});
    await calls.flushed();
    final again = OverlayCalls(phone, File('${root.path}/chats.json'));
    await again.load();
    expect(again.chats.threads.values.single.rows.single.body, 'stays');
  });
  // GMFB-133: a friend's notification's Mark as read and Mute (android Notifier.chat) act on the conversation kept here.
  test('a friend\'s notification\'s Mark as read reads the conversation, and Mute mutes it', () async {
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9000});
    final t = calls.chats.threadWith('@bee');
    expect(t.unread, isTrue);
    await calls.chatAction('read', t.id, '');
    expect(t.unread, isFalse);
    expect(t.muted, isFalse);
    await calls.chatAction('mute', t.id, '');
    expect(t.muted, isTrue);
    // A conversation not kept here, and a reply with no words: nothing.
    await calls.chatAction('mute', 7, '');
    await calls.chatAction('reply', t.id, '  ');
    expect(t.rows.where((r) => r.out), isEmpty);
  });

  // Matt, 2026-12-07: "I don't see stuff like "new message from tintin" with a mesasge preview or anything I'd like to
  // have better notifications in the app".
  test('a friend\'s notification names them and lists every line still unread, oldest first', () async {
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9000});
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'call me', 'at': 9500});
    expect(phone.notices, hasLength(2));
    final t = calls.chats.threadWith('@bee');
    final n = phone.notices.last;
    expect(n['thread'], t.id);
    expect(n['who'], 'Bee');
    expect(n['body'], 'call me', reason: 'what has just come');
    expect(n['lines'], [
      {'body': 'are you up', 'at': 9000},
      {'body': 'call me', 'at': 9500},
    ], reason: 'the first is still unread: it used to be gone from the notification once the second came');
    expect(n['unread'], 2);
    expect(n.containsKey('picture'), isFalse, reason: 'no picture of theirs: their letter');
    // Read, and then another: only what is unread now.
    await calls.invokeMethod('markRead', {'thread': t.id});
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'never mind', 'at': 9900});
    expect(phone.notices.last['lines'], [
      {'body': 'never mind', 'at': 9900},
    ]);
    expect(phone.notices.last['unread'], 1);
    // An answer reads what came before it, and is never a line itself; a muted conversation says nothing.
    await calls.invokeMethod('netTextOut', {'address': '@bee', 'body': 'ok', 'at': 9950});
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'good', 'at': 9990});
    expect([for (final l in phone.notices.last['lines'] as List) (l as Map)['body']], ['good']);
    final said = phone.notices.length;
    await calls.chatAction('mute', t.id, '');
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'hello?', 'at': 9999});
    expect(phone.notices, hasLength(said));
  });

  test('a friend\'s notification lists no more than the newest eight, and counts them all', () async {
    for (var i = 1; i <= 11; i++) {
      await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'line $i', 'at': 9000 + i});
    }
    final n = phone.notices.last;
    expect([for (final l in n['lines'] as List) (l as Map)['body']], [for (var i = 4; i <= 11; i++) 'line $i']);
    expect(n['unread'], 11);
  });

  test('a friend\'s notification says a message as the list does', () async {
    // A reply by its answer, a reaction in the list's words, a card without the line that is for the app.
    expect(ChatNotice.words('> are you coming?\nYes, at 7'), 'Yes, at 7');
    expect(ChatNotice.words('Loved “See you at 7”'), 'Reacted ❤️ to “See you at 7”');
    expect(ChatNotice.words('I sent you 5 Souls.\nSouls receipt: 0123456789abcdef0123456789abcdef'), 'I sent you 5 Souls.');
    expect(ChatNotice.words('just words'), 'just words');
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': '> are you coming?\nYes, at 7', 'at': 9000});
    expect(phone.notices.last['body'], 'Yes, at 7');
    expect(phone.notices.last['lines'], [
      {'body': 'Yes, at 7', 'at': 9000},
    ]);
  });

  // What the relay held for a closed phone comes all at once (android HubPeek.kt): the phone rang for each message, and
  // Android drops changes to a notification made faster than five a second, the newest among them.
  test('a run of a friend\'s messages is one notification, said a moment after the last', () async {
    ChatNotice.after = const Duration(milliseconds: 150);
    for (var i = 1; i <= 5; i++) {
      await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'line $i', 'at': 9000 + i});
    }
    expect(phone.notices, isEmpty, reason: 'waiting for another');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(phone.notices, hasLength(1));
    expect([for (final l in phone.notices.single['lines'] as List) (l as Map)['body']], [for (var i = 1; i <= 5; i++) 'line $i']);
    expect(phone.notices.single['body'], 'line 5');
    expect(phone.notices.single['unread'], 5);
    // Read while it waited (on another of the account's devices, or opened): nothing to say.
    final t = calls.chats.threadWith('@bee');
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'line 6', 'at': 9010});
    await calls.invokeMethod('markRead', {'thread': t.id});
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(phone.notices, hasLength(1));
  });

  test('a run of messages that goes on is said before it ends', () async {
    ChatNotice.after = const Duration(milliseconds: 150);
    ChatNotice.most = const Duration(milliseconds: 400);
    // One every 60 ms for most of a second: each comes before the last one's moment is up.
    for (var i = 1; i <= 15; i++) {
      await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'line $i', 'at': 9000 + i});
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    expect(phone.notices, isNotEmpty, reason: 'the first did not wait for the fifteenth');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(phone.notices.length, lessThan(15));
    expect(phone.notices.last['unread'], 15);
    expect(phone.notices.last['body'], 'line 15');
  });

  // Seen on the emulator, 2026-12-07: a reply written on the notification of an app Android had cut off was kept as
  // "Not sent", a second before the relay was reached again.
  test('a reply written on a notification is offered until a route takes it', () async {
    UsernameOverlay.replyEvery = Duration.zero;
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'are you up', 'at': 9000});
    final t = calls.chats.threadWith('@bee');
    // The relay is reached by the third offer: the app was cut off, or only just started, as the reply was written.
    var offers = 0;
    calls.chats.sendBy = (address, body) async {
      expect((address, body), ('@bee', 'yes'), reason: 'the words without the space around them');
      return ++offers == 3;
    };
    await calls.chatAction('reply', t.id, ' yes ');
    expect(offers, 3);
    expect(t.unread, isFalse, reason: 'answered is read');
    expect(t.rows.where((r) => r.out), isEmpty, reason: 'taken by a route, which keeps it as it goes: nothing kept as not sent');
    // Never reached: offered its thirty times, and then kept as not sent, once.
    offers = 0;
    calls.chats.sendBy = (_, _) async {
      offers++;
      return false;
    };
    await calls.chatAction('reply', t.id, 'again');
    expect(offers, UsernameOverlay.replyTries);
    expect([for (final r in t.rows.where((r) => r.out)) (r.body, r.state)], [('again', 'failed')]);
    // Sent from the conversation itself, it is offered once, as ever: the person is looking at it.
    offers = 0;
    await calls.chats.send('@bee', 'from the page');
    expect(offers, 1);
  });

  test('a friend\'s notification carries their own picture where they have one', () async {
    // A picture as friends send it (lib/me/pictures.dart): base64, here of four bytes.
    final picture = base64Encode([1, 2, 3, 4]);
    calls.keepBuddies(jsonEncode([
      {'u': 'bee', 'i': 'b' * 32, 'k': 'x', 'n': 'Bee', 'b': '', 's': 'yes', 'a': 0, 'p': picture},
    ]));
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'look', 'at': 9000});
    expect(phone.notices.last['picture'], [1, 2, 3, 4]);
    // One that can't be read is left out, and the notification is still told.
    calls.keepBuddies(jsonEncode([
      {'u': 'bee', 'i': 'b' * 32, 'k': 'x', 'n': 'Bee', 'b': '', 's': 'yes', 'a': 0, 'p': '%%%'},
    ]));
    await calls.invokeMethod('netTextIn', {'address': '@bee', 'body': 'again', 'at': 9100});
    expect(phone.notices.last['body'], 'again');
    expect(phone.notices.last.containsKey('picture'), isFalse);
  });
}
