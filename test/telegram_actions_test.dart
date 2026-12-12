import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/telegram.dart';

import 'inbox_telegram_test.dart' show FakeTd, settle;

/// What is done on Telegram from Uplink once signed in (lib/inbox/telegram.dart), each as the TDLib request Telegram's
/// own apps send: a reaction put on and taken off, a reply quoting a message, the card a tapped name opens, and a
/// group's drawer read and changed. Signing in and the chat list are test/inbox_telegram_test.dart's; the drawer's
/// words from what TDLib says are test/group_members_test.dart's. TDLib is stood in for by [FakeTd].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tg-actions-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Telegram signed in, TDLib answering by [answers] first and by the usual answers where that gives none.
  Future<(Telegram, FakeTd)> ready(Map<String, Object?>? Function(Map<String, Object?> r) answers) async {
    final td = FakeTd();
    td.answer = (r) =>
        answers(r) ??
        switch (r['@type']) {
          'getMe' => {'@type': 'user', 'id': 1, 'first_name': 'Matt'},
          'loadChats' => {'@type': 'error', 'code': 404, 'message': 'Not Found'},
          _ => {'@type': 'ok'},
        };
    final tg = Telegram(apiId: 1, apiHash: 'h', folder: dir.path, transport: () async => td);
    await tg.start(AppState());
    await tg.begin();
    td.auth('authorizationStateReady');
    for (var i = 0; i < 8; i++) {
      await settle();
    }
    expect(tg.state, InboxState.ready);
    addTearDown(tg.dispose);
    return (tg, td);
  }

  Map<String, Object?> lastOf(FakeTd td, String type) => td.sent.lastWhere((r) => r['@type'] == type);

  group('reactions', () {
    test('one is put on as an emoji reaction to the message, and taken off again', () async {
      final (tg, td) = await ready((_) => null);
      await tg.react('-100200', '4096', '🔥');
      expect(lastOf(td, 'addMessageReaction'), containsPair('chat_id', -100200));
      expect(lastOf(td, 'addMessageReaction'), allOf(containsPair('message_id', 4096), containsPair('reaction_type', {'@type': 'reactionTypeEmoji', 'emoji': '🔥'}), containsPair('is_big', false)));
      await tg.react('-100200', '4096', '🔥', remove: true);
      final off = lastOf(td, 'removeMessageReaction');
      expect([off['chat_id'], off['message_id'], off.containsKey('is_big')], [-100200, 4096, false]);
    });

    test('one the chat doesn\'t take is said so in words, and any other refusal in Telegram\'s', () async {
      final (tg, td) = await ready((r) => r['@type'] == 'addMessageReaction' ? {'@type': 'error', 'code': 400, 'message': (r['reaction_type'] as Map)['emoji'] == '🦄' ? 'REACTION_INVALID' : 'CHAT_WRITE_FORBIDDEN'} : null);
      await expectLater(tg.react('5', '6', '🦄'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'This chat doesn\'t take 🦄 as a reaction')));
      await expectLater(tg.react('5', '6', '👍'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'You can\'t write in this chat.')));
    });

    test('Telegram\'s own choices are offered, its 🤣 for a laugh', () async {
      final tg = Telegram(apiId: 1, apiHash: 'h', folder: dir.path, transport: () async => FakeTd());
      expect(tg.canReact, isTrue);
      expect(tg.reactionChoices, contains('🤣'));
      expect(tg.reactionChoices, isNot(contains('😂')));
      await expectLater(tg.react('5', '6', '👍'), throwsStateError, reason: 'not signed in');
    });
  });

  group('replies', () {
    test('a reply quotes the message it answers, and is in the chat as Telegram sent it', () async {
      final (tg, td) = await ready((r) => r['@type'] == 'sendMessage'
          ? {'@type': 'message', 'id': 9001, 'chat_id': 77, 'is_outgoing': true, 'date': 1765400000, 'content': {'@type': 'messageText', 'text': {'text': 'On my way'}}}
          : null);
      await tg.reply('77', '9000', '  On my way ');
      final sent = lastOf(td, 'sendMessage');
      expect(sent['reply_to'], {'@type': 'inputMessageReplyToMessage', 'message_id': 9000});
      expect(((sent['input_message_content'] as Map)['text'] as Map)['text'], 'On my way', reason: 'trimmed');
      final m = tg.messagesOf('77').singleWhere((m) => m.id == '9001');
      expect([m.text, m.mine], ['On my way', isTrue]);
    });

    test('nothing to say sends nothing; a refusal is the network\'s error in words', () async {
      final (tg, td) = await ready((r) => r['@type'] == 'sendMessage' ? {'@type': 'error', 'code': 403, 'message': 'CHAT_WRITE_FORBIDDEN'} : null);
      await tg.reply('77', '9000', '   ');
      expect(td.types, isNot(contains('sendMessage')));
      await tg.reply('77', '9000', 'hello');
      expect(tg.error, 'You can\'t write in this chat.');
    });
  });

  group('the card a tapped name opens', () {
    Map<String, Object?>? jo(Map<String, Object?> r) => switch (r['@type']) {
          'getUser' when r['user_id'] == 7 => {
              '@type': 'user',
              'id': 7,
              'first_name': 'Jo',
              'last_name': 'Park',
              'phone_number': '1 555 000 1111',
              'usernames': {'active_usernames': ['jopark', 'jo2']},
              'status': {'@type': 'userStatusOnline', 'expires': 1},
            },
          'getUser' => {'@type': 'error', 'code': 404, 'message': 'User not found'},
          'getUserFullInfo' => {'@type': 'userFullInfo', 'bio': {'text': '  Climber. Coffee.  '}},
          'searchPublicChat' when r['username'] == 'jopark' => {'@type': 'chat', 'id': 7, 'type': {'@type': 'chatTypePrivate', 'user_id': 7}},
          'searchPublicChat' when r['username'] == 'news' => {'@type': 'chat', 'id': -1009, 'title': 'News', 'type': {'@type': 'chatTypeSupergroup', 'is_channel': true}},
          'searchPublicChat' => {'@type': 'error', 'code': 400, 'message': 'USERNAME_NOT_OCCUPIED'},
          _ => null,
        };

    test('a person by their id: name, first username, bio, number and whether they are on', () async {
      final (tg, td) = await ready(jo);
      final p = (await tg.profileOf(user: '7'))!;
      expect([p.network, p.id, p.name, p.username, p.bio, p.number, p.bot], ['telegram', '7', 'Jo Park', 'jopark', 'Climber. Coffee.', '+15550001111', false]);
      expect(p.seen, isNotEmpty);
      // Opened again at once: nothing more asked of Telegram, by the id or by the username it now knows.
      final asked = td.sent.length;
      expect((await tg.profileOf(user: '7'))!.name, 'Jo Park');
      expect((await tg.profileOf(username: '@JoPark'))!.id, '7');
      expect(td.sent.length, asked);
    });

    test('a username names a person, or a channel by its title; one nobody has is no card', () async {
      final (tg, _) = await ready(jo);
      expect((await tg.profileOf(username: '@jopark'))!.name, 'Jo Park');
      final news = (await tg.profileOf(username: 'news'))!;
      expect([news.id, news.name, news.username], ['-1009', 'News', 'news']);
      expect(await tg.profileOf(username: '@nobody_here'), isNull);
      expect(await tg.profileOf(user: '404'), isNull);
      expect(await tg.profileOf(), isNull, reason: 'neither an id nor a username');
    });

    test('a bot\'s card has its short description for a bio, and no last seen', () async {
      final (tg, _) = await ready((r) => switch (r['@type']) {
            'getUser' => {'@type': 'user', 'id': 50, 'first_name': 'Weather', 'type': {'@type': 'userTypeBot'}},
            'getUserFullInfo' => {'@type': 'userFullInfo', 'bio': {'text': ''}, 'bot_info': {'short_description': 'Forecasts on request'}},
            _ => null,
          });
      final bot = (await tg.profileOf(user: '50'))!;
      expect([bot.bot, bot.bio, bot.seen], [true, 'Forecasts on request', '']);
    });

    test('your own card is the account signed in', () async {
      final (tg, _) = await ready((r) => switch (r['@type']) {
            'getUser' when r['user_id'] == 1 => {'@type': 'user', 'id': 1, 'first_name': 'Matt', 'last_name': ''},
            'getUserFullInfo' => {'@type': 'userFullInfo'},
            _ => null,
          });
      expect((await tg.ownProfile())!.name, 'Matt');
    });
  });

  group('a group\'s drawer', () {
    final basicChat = {
      '@type': 'chat',
      'id': -42,
      'title': 'Weekend crew',
      'type': {'@type': 'chatTypeBasicGroup', 'basic_group_id': 42},
      'permissions': {'can_send_basic_messages': true, 'can_send_photos': true, 'can_change_info': true, 'can_invite_users': true},
    };
    Map<String, Object?> member(int id, String status) => {'member_id': {'@type': 'messageSenderUser', 'user_id': id}, 'status': {'@type': status}};

    Map<String, Object?>? crew(Map<String, Object?> r) => switch (r['@type']) {
          'getChat' when r['chat_id'] == -42 => basicChat,
          'getChat' when r['chat_id'] == -100 => {'@type': 'chat', 'id': -100, 'title': 'Big', 'type': {'@type': 'chatTypeSupergroup', 'supergroup_id': 100}},
          'getChat' when r['chat_id'] == -7 => {'@type': 'chat', 'id': -7, 'title': 'News', 'type': {'@type': 'chatTypeSupergroup', 'supergroup_id': 7, 'is_channel': true}},
          'getChat' => {'@type': 'error', 'code': 400, 'message': 'Chat not found'},
          'getChatMember' => {'@type': 'chatMember', 'status': {'@type': 'chatMemberStatusCreator'}},
          'getBasicGroupFullInfo' => {
              '@type': 'basicGroupFullInfo',
              'description': 'Camping, mostly',
              'invite_link': {'invite_link': 'https://t.me/+abc'},
              'members': [member(1, 'chatMemberStatusCreator'), member(7, 'chatMemberStatusAdministrator'), member(8, 'chatMemberStatusLeft'), member(9, 'chatMemberStatusBanned'), member(10, 'chatMemberStatusMember')],
            },
          'getSupergroupFullInfo' => {'@type': 'supergroupFullInfo', 'member_count': 950},
          'getSupergroupMembers' => {'@type': 'chatMembers', 'total_count': 950, 'members': [member(1, 'chatMemberStatusMember'), member(7, 'chatMemberStatusMember')]},
          'getUser' => switch (r['user_id']) {
              1 => {'@type': 'user', 'id': 1, 'first_name': 'Matt', 'last_name': ''},
              7 => {'@type': 'user', 'id': 7, 'first_name': 'Jo', 'last_name': 'Park', 'phone_number': '15550001111'},
              _ => {'@type': 'error', 'code': 404, 'message': 'User not found'},
            },
          _ => null,
        };

    test('a basic group in full: its words, link, and the people still in it, you among them', () async {
      final (tg, td) = await ready(crew);
      final g = (await tg.groupDetails('-42'))!;
      expect([g.title, g.description, g.inviteLink], ['Weekend crew', 'Camping, mostly', 'https://t.me/+abc']);
      expect([for (final p in g.people) (p.id, p.name, p.owner, p.admin, p.me)], [
        ('1', 'Matt', true, true, true),
        ('7', 'Jo Park', false, true, false),
        ('10', 'Someone', false, false, false),
      ], reason: 'those who left or were banned are not in it');
      expect(g.memberCount, isNull, reason: 'everyone is listed');
      expect(lastOf(td, 'getChatMember')['member_id'], {'@type': 'messageSenderUser', 'user_id': 1});
    });

    test('a supergroup lists its 200 most recent, and says how many there are in all', () async {
      final (tg, td) = await ready(crew);
      final g = (await tg.groupDetails('-100'))!;
      expect(g.people, hasLength(2));
      expect(g.memberCount, 950);
      expect(lastOf(td, 'getSupergroupMembers'), allOf(containsPair('limit', 200), containsPair('filter', {'@type': 'supergroupMembersFilterRecent'})));
    });

    test('a channel is not a group, a chat id that isn\'t one is nothing, and a chat Telegram can\'t find is its error', () async {
      final (tg, _) = await ready(crew);
      expect(await tg.groupDetails('-7'), isNull);
      expect(await tg.groupDetails('weekend'), isNull);
      await expectLater(tg.groupDetails('-5'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'Chat not found')));
    });

    test('every kind of change is the request Telegram\'s apps send, in order, and the group is read again after', () async {
      final (tg, td) = await ready(crew);
      td.sent.clear();
      final after = await tg.changeGroup('-42', const GroupChange(title: ' Crew ', description: 'Hiking', timer: 86400, add: ['11'], remove: ['10'], admin: ['7'], unadmin: ['12'], announcementsOnly: true));
      expect(td.types.takeWhile((t) => t != 'getChat'), [
        'setChatTitle',
        'setChatDescription',
        'setChatMessageAutoDeleteTime',
        'addChatMember',
        'setChatMemberStatus',
        'setChatMemberStatus',
        'setChatMemberStatus',
      ]);
      expect(lastOf(td, 'setChatTitle')['title'], 'Crew');
      final statuses = [for (final r in td.sent) if (r['@type'] == 'setChatMemberStatus') ((r['member_id'] as Map)['user_id'], (r['status'] as Map)['@type'])];
      expect(statuses, [(10, 'chatMemberStatusLeft'), (7, 'chatMemberStatusAdministrator'), (12, 'chatMemberStatusMember')]);
      final admin = td.sent.firstWhere((r) => r['@type'] == 'setChatMemberStatus' && (r['status'] as Map)['@type'] == 'chatMemberStatusAdministrator');
      expect(((admin['status'] as Map)['rights'] as Map)['can_promote_members'], isFalse, reason: 'an admin made here can\'t make more admins');
      // Only admins write: every way of sending turned off for members, the rest of the rules as they were.
      final perms = lastOf(td, 'setChatPermissions')['permissions'] as Map;
      expect([perms['can_send_basic_messages'], perms['can_send_photos'], perms['can_change_info'], perms['can_invite_users']], [false, false, true, true]);
      expect(after!.title, 'Weekend crew', reason: 'read again from Telegram');
    });

    test('a change Telegram refuses stops there, said in its words; leaving is the one request', () async {
      final (tg, td) = await ready((r) => r['@type'] == 'setChatDescription' ? {'@type': 'error', 'code': 400, 'message': 'CHAT_ADMIN_REQUIRED'} : crew(r));
      td.sent.clear();
      await expectLater(tg.changeGroup('-42', const GroupChange(title: 'A', description: 'B', timer: 60)), throwsA(isA<StateError>().having((e) => e.message, 'message', 'CHAT_ADMIN_REQUIRED')));
      expect(td.types, ['setChatTitle', 'setChatDescription'], reason: 'the timer was never asked for');
      td.sent.clear();
      expect(await tg.changeGroup('-42', const GroupChange(leave: true)), isNull);
      expect(td.types, ['leaveChat']);
    });
  });
}
