import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/signal.dart';

import 'inbox_signal_test.dart' show FakeHelper, settle;

/// What is done on Signal from Uplink once linked (lib/inbox/signal.dart), each through the helper as
/// sidecar/signal/PROTOCOL.md has it: a reaction (one a person, as Signal has them), a reply quoting a message, a message
/// taken back, and a group's drawer read and changed. Linking, messages and files are
/// test/inbox_signal_test.dart's. The helper is stood in for by its [FakeHelper].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakeHelper helper;
  late Signal s;
  const me = 'aci-me', jo = 'aci-jo', sam = 'aci-sam', crew = 'grp1';

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    dir = Directory.systemTemp.createTempSync('signal-actions-');
    helper = FakeHelper()..linked = true;
    helper.answer = (r) => switch (r['op']) {
          'whoami' => {'aci': me, 'number': '+15550100199'},
          'groups' => [{'id': crew, 'title': 'Weekend crew', 'members': [jo, sam, me]}],
          _ => null,
        };
    s = Signal(link: () async => helper, folder: dir.path);
    await s.start(AppState());
    await settle();
    expect(s.state, InboxState.ready);
    // Linked as this account: what the helper says as it links (sidecar/signal's "linked" event).
    helper.event({'ev': 'linked', 'number': '+15550100199', 'aci': me});
    helper.event({'ev': 'group', 'id': crew, 'title': 'Weekend crew', 'members': [jo, sam, me]});
    await settle();
  });

  tearDown(() {
    s.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> comes(String chat, int ts, {String from = jo, bool mine = false, String text = 'hi', bool group = false}) async {
    helper.event({'ev': 'message', 'chat': chat, 'group': group, 'from': from, 'mine': mine, 'ts': ts, 'text': text, 'media': []});
    await settle();
  }

  InboxMessage at(String chat, int ts) => s.messagesOf(chat).firstWhere((m) => m.id == '$ts');

  group('reactions', () {
    test('one is put on the message by its author and time, and shows at once as yours', () async {
      await comes(jo, 1000);
      await s.react(jo, '1000', '❤️');
      final asked = helper.asked.lastWhere((r) => r['op'] == 'react');
      expect([asked['to'], asked['author'], asked['ts'], asked['emoji'], asked['remove']], [jo, jo, 1000, '❤️', false]);
      expect(at(jo, 1000).reactions.single.emoji, '❤️');
      expect(at(jo, 1000).reactions.single.mine, isTrue);
      await s.react(jo, '1000', '❤️', remove: true);
      expect(at(jo, 1000).reactions, isEmpty);
    });

    test('one on your own message names you as its author; one on a message not here can\'t be put', () async {
      await comes(jo, 2000, from: '', mine: true);
      await s.react(jo, '2000', '👍');
      expect(helper.asked.lastWhere((r) => r['op'] == 'react')['author'], me);
      await expectLater(s.react(jo, '9999', '👍'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'That message isn\'t one Signal can react to')));
    });

    test('each person has one reaction on a message: a new one replaces theirs, and taking off another emoji takes off nothing', () async {
      await comes(crew, 3000, group: true);
      for (final e in [
        {'from': sam, 'emoji': '😂'},
        {'from': jo, 'emoji': '👍'},
        {'from': sam, 'emoji': '🔥'},
        {'from': jo, 'emoji': '😂', 'remove': true},
      ]) {
        helper.event({'ev': 'reaction', 'chat': crew, 'target_ts': 3000, ...e});
      }
      helper.event({'ev': 'reaction', 'chat': crew, 'target_ts': 4242, 'from': jo, 'emoji': '👀'});
      await settle();
      expect({for (final r in at(crew, 3000).reactions) r.emoji: r.count}, {'🔥': 1, '👍': 1});
    });
  });

  group('replies', () {
    test('a reply quotes the message by its time, its author and words, and is sent once the helper says so', () async {
      await comes(crew, 5000, text: 'who has the tent?', group: true);
      helper.answer = (r) => r['op'] == 'send' ? {'ts': 5100} : null;
      await s.reply(crew, '5000', '  I do ');
      final sent = helper.asked.lastWhere((r) => r['op'] == 'send');
      expect(sent['text'], 'I do');
      expect(sent['quote'], {'ts': 5000, 'author': jo});
      final mine = s.messagesOf(crew).last;
      expect([mine.id, mine.text, mine.mine, mine.state, mine.replyTo, mine.replyText], ['5100', 'I do', true, 'sent', '5000', 'who has the tent?']);
    });

    test('a reply Signal refused stays, marked failed, with the reason shown; nothing to say sends nothing', () async {
      await comes(jo, 6000);
      final refusing = _Refusing(helper, 'send', 'untrusted identity');
      final s2 = Signal(link: () async => refusing, folder: dir.path);
      await s2.start(AppState());
      await settle();
      refusing.event({'ev': 'message', 'chat': jo, 'group': false, 'from': jo, 'mine': false, 'ts': 6000, 'text': 'hi', 'media': []});
      await settle();
      await s2.reply(jo, '6000', 'ok');
      expect(s2.messagesOf(jo).last.state, 'failed');
      expect(s2.error, contains('untrusted identity'));
      final before = refusing.asked.length;
      await s2.reply(jo, '6000', '   ');
      expect(refusing.asked.length, before);
      s2.dispose();
    });
  });

  group('what Signal says', () {
    test('a message taken back is gone; linking that failed, or the device removed, signs out with the reason', () async {
      await comes(jo, 8000);
      await comes(jo, 8001);
      helper.event({'ev': 'deleted', 'chat': jo, 'target_ts': 8000});
      await settle();
      expect([for (final m in s.messagesOf(jo)) m.id], ['8001']);
      helper.event({'ev': 'link_failed', 'error': 'The QR code ran out'});
      await settle();
      expect([s.state, s.error], [InboxState.signedOut, 'The QR code ran out']);
      helper.event({'ev': 'unlinked'});
      await settle();
      expect(s.error, 'Signal removed this device. Link it again to carry on.');
    });
  });

  group('a group\'s drawer', () {
    Map<String, Object?> info({String title = 'Weekend crew'}) => {
          'id': crew,
          'title': title,
          'description': 'Camping',
          'timer': 3600,
          'admin': true,
          'edit_info': 'admins',
          'add_members': 'members',
          'people': [
            {'aci': me, 'me': true, 'admin': true},
            {'aci': jo, 'name': 'Jo Park', 'admin': true},
            {'aci': sam, 'number': '+15550111'},
          ],
        };

    test('read from the helper for a group, and none for a person', () async {
      helper.answer = (r) => r['op'] == 'group_info' ? info() : null;
      final g = (await s.groupDetails(crew))!;
      expect([g.title, g.description, g.timer, g.admin, g.editInfoAdminsOnly, g.addPeopleAdminsOnly], ['Weekend crew', 'Camping', 3600, true, true, false]);
      expect(g.people, hasLength(3));
      expect(await s.groupDetails(jo), isNull);
    });

    test('a change goes as one group_update with only what changed, the rules in Signal\'s words', () async {
      helper.answer = (r) => r['op'] == 'group_update' ? info(title: 'Crew') : null;
      final g = await s.changeGroup(crew, const GroupChange(title: 'Crew', timer: 0, add: [sam], admin: [jo], editInfoAdminsOnly: false, addPeopleAdminsOnly: true));
      final asked = helper.asked.lastWhere((r) => r['op'] == 'group_update');
      expect(asked['to'], crew);
      expect(asked['change'], {'title': 'Crew', 'timer': 0, 'add': [sam], 'admin': [jo], 'edit_info': 'members', 'add_members': 'admins'});
      expect(g!.title, 'Crew');
    });

    test('nothing to change asks nothing but the drawer again; leaving takes the chat off this device', () async {
      await comes(crew, 9000, group: true);
      helper.answer = (r) => switch (r['op']) {
            'group_info' => info(),
            'group_update' => {'left': true},
            _ => null,
          };
      await s.changeGroup(crew, const GroupChange());
      expect(helper.asked.where((r) => r['op'] == 'group_update'), isEmpty);
      expect(await s.changeGroup(crew, const GroupChange(leave: true)), isNull);
      expect((helper.asked.lastWhere((r) => r['op'] == 'group_update')['change'] as Map)['leave'], isTrue);
      expect(s.chats.where((c) => c.id == crew), isEmpty);
      expect(s.messagesOf(crew), isEmpty);
    });
  });
}

/// The helper, answering [op] with an error in [reason]'s words as sidecar/signal does, and the rest as [inner].
class _Refusing extends FakeHelper {
  _Refusing(FakeHelper inner, this.op, this.reason) {
    linked = true;
    answer = inner.answer;
  }
  final String op, reason;
  final _events = StreamController<Map<String, Object?>>.broadcast();

  @override
  Stream<Map<String, Object?>> get heard => _events.stream;

  @override
  void event(Map<String, Object?> e) => _events.add(e);

  @override
  void say(Map<String, Object?> line) {
    asked.add(line);
    final out = line['op'] == op
        ? {'id': line['id'], 'ok': false, 'error': reason}
        : {'id': line['id'], 'ok': true, 'result': line['op'] == 'status' ? {'linked': true, 'number': '+15550100199'} : answer(line)};
    scheduleMicrotask(() => _events.add(out));
  }
}
