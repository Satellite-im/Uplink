import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/whatsapp.dart';

import 'inbox_whatsapp_test.dart' show FakeHelper, crew, drain, jo, me, sam;

/// WhatsApp's files, blocks and groups from Uplink (lib/inbox/whatsapp.dart), each through the helper as
/// sidecar/whatsapp/PROTOCOL.md has it: pictures, voice and documents sent with the type WhatsApp shows them by, a file
/// brought down once however often it is drawn, the block list kept the same as WhatsApp's, a group's drawer, and what
/// the helper says when linking fails or WhatsApp bans the account. Linking and messages are
/// test/inbox_whatsapp_test.dart's. The helper is stood in for by its [FakeHelper].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakeHelper helper;
  late WhatsApp w;
  late AppState app;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    dir = Directory.systemTemp.createTempSync('whatsapp-files-');
    helper = FakeHelper()..linked = true;
    w = WhatsApp(link: () async => helper, folder: dir.path);
    app = AppState();
    w.listStore = app;
    await w.start(app);
    await drain();
    expect(w.state, InboxState.ready);
  });

  tearDown(() {
    w.dispose();
    dir.deleteSync(recursive: true);
  });

  File made(String name) => File('${dir.path}/picked/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync([1, 2, 3, 4]);

  group('files sent', () {
    test('each goes with the type WhatsApp draws it by, the words under the last, and its bubble keeps a copy', () async {
      var n = 0;
      helper.answer = (r) => r['op'] == 'send_media' ? {'id': 'M${++n}', 'ts': 1765400000000 + n} : null;
      final photo = made('beach.JPG'), doc = made('lease.pdf'), odd = made('notes.xyz');
      await w.sendFiles(jo, [photo.path, doc.path, odd.path], caption: 'for Saturday');
      final sent = helper.asked.where((r) => r['op'] == 'send_media').toList();
      expect([for (final r in sent) (r['mime'], r['name'], r['text'])], [
        ('image/jpeg', 'beach.JPG', ''),
        ('application/pdf', 'lease.pdf', ''),
        ('application/octet-stream', 'notes.xyz', 'for Saturday'),
      ]);
      final mine = w.messagesOf(jo);
      expect([for (final m in mine) (m.id, m.mine, m.text)], [('M1', true, ''), ('M2', true, ''), ('M3', true, 'for Saturday')]);
      // The picked file can go; the bubble's copy is in WhatsApp's own folder.
      photo.deleteSync();
      final kept = await w.fileOf(mine.first.media.single.fileId);
      expect(kept, startsWith(dir.path));
      expect(kept, endsWith('.JPG'));
      expect(File(kept!).readAsBytesSync(), [1, 2, 3, 4]);
      expect(w.chats.single.id, jo);
    });

    test('a voice message is Opus in Ogg, and one through Voice changer says it is an MP3', () async {
      helper.answer = (r) => r['op'] == 'send_media' ? {'id': 'V', 'ts': 1765400000000} : null;
      await w.sendFiles(jo, [made('note.ogg').path], voice: true);
      await w.sendFiles(jo, [made('changed.mp3').path], voice: true);
      expect([for (final r in helper.asked) if (r['op'] == 'send_media') r['mime']], ['audio/ogg; codecs=opus', 'audio/mpeg']);
    });

    test('a file the helper can\'t send stops the rest, and says why', () async {
      helper.answer = (r) => r['op'] == 'send_media' ? throw StateError('unreachable') : null;
      // The helper answering with an error, as it does for a file WhatsApp refused.
      final refusing = _Refusing(helper, 'send_media', 'media upload failed');
      final w2 = WhatsApp(link: () async => refusing, folder: dir.path);
      w2.listStore = app;
      await w2.start(app);
      await drain();
      await w2.sendFiles(jo, [made('a.png').path, made('b.png').path]);
      expect(refusing.asked.where((r) => r['op'] == 'send_media'), hasLength(1));
      expect(w2.error, contains('media upload failed'));
      w2.dispose();
    });
  });

  group('files that came', () {
    Future<int> arrives(Map<String, Object?> media) async {
      helper.event({'ev': 'message', 'chat': crew, 'group': true, 'id': 'IN${media.hashCode}', 'from': sam, 'name': 'Sam', 'mine': false, 'ts': 1765400000000, 'text': '', 'media': [media]});
      await drain();
      return w.messagesOf(crew).last.media.single.fileId;
    }

    test('one is brought down once, by its pointer, to a name its type says, however often it is asked for', () async {
      final downloads = <Completer<Object?>>[];
      final waiting = _Waiting(helper, 'download', downloads);
      final w2 = WhatsApp(link: () async => waiting, folder: dir.path);
      w2.listStore = app;
      await w2.start(app);
      await drain();
      waiting.event({'ev': 'message', 'chat': crew, 'group': true, 'id': 'P1', 'from': sam, 'mine': false, 'ts': 1765400000000, 'text': '', 'media': [
        {'pointer': {'kind': 'image', 'msg': {'directPath': '/v/p1'}}, 'mime': 'image/jpeg', 'name': '', 'size': 4096},
      ]});
      await drain();
      final id = w2.messagesOf(crew).single.media.single.fileId;
      final a = w2.fileOf(id), b = w2.fileOf(id);
      // The folder is made on the disk before the helper is asked: waited for by what is asked, not by time.
      for (var i = 0; i < 500 && downloads.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      await drain();
      expect(waiting.asked.where((r) => r['op'] == 'download'), hasLength(1), reason: 'the second ask waits for the first');
      final asked = waiting.asked.lastWhere((r) => r['op'] == 'download');
      expect(asked['pointer'], {'kind': 'image', 'msg': {'directPath': '/v/p1'}});
      expect(asked['path'], '${dir.path}/files/$id.jpg');
      downloads.single.complete(null);
      expect(await a, '${dir.path}/files/$id.jpg');
      expect(await b, '${dir.path}/files/$id.jpg');
      expect(await w2.fileOf(id), '${dir.path}/files/$id.jpg', reason: 'known now: nothing asked');
      expect(waiting.asked.where((r) => r['op'] == 'download'), hasLength(1));
      w2.dispose();
    });

    test('a document is named by its own ending; one with no pointer can\'t be had', () async {
      final doc = await arrives({'pointer': {'kind': 'document', 'msg': {'directPath': '/v/d'}}, 'mime': 'application/x-thing', 'name': 'plan.key'});
      expect(await w.fileOf(doc), '${dir.path}/files/$doc.key');
      final none = await arrives({'pointer': {'msg': {}}, 'mime': 'image/png'});
      expect(await w.fileOf(none), isNull);
      expect(await w.fileOf(12345), isNull, reason: 'nothing known by that number');
    });

    test('a download the helper fails is no file, and its reason is shown', () async {
      final refusing = _Refusing(helper, 'download', 'media expired');
      final w2 = WhatsApp(link: () async => refusing, folder: dir.path);
      await w2.start(app);
      await drain();
      refusing.event({'ev': 'message', 'chat': jo, 'group': false, 'id': 'X', 'from': jo, 'mine': false, 'ts': 1765400000000, 'text': '', 'media': [
        {'pointer': {'kind': 'video', 'msg': {}}, 'mime': 'video/mp4'},
      ]});
      await drain();
      expect(await w2.fileOf(w2.messagesOf(jo).single.media.single.fileId), isNull);
      expect(w2.error, contains('media expired'));
      w2.dispose();
    });
  });

  group('blocks and groups', () {
    test('the block list is made the same as WhatsApp\'s: those it has are added by name, those it hasn\'t are taken off', () async {
      w.keepBlocked(sam, name: 'Sam');
      helper.answer = (r) => r['op'] == 'blocked'
          ? [
              {'jid': jo, 'name': 'Jo Park'},
              {'jid': '15550222@s.whatsapp.net', 'name': '', 'number': '+15550222'},
            ]
          : null;
      await w.refreshBlocked();
      expect({for (final p in w.blockedPeople) p.id: p.name}, {jo: 'Jo Park', '15550222@s.whatsapp.net': '+15550222'});
      expect(w.isBlocked(sam), isFalse);
      expect(w.isBlocked(jo), isTrue);
    });

    test('a group\'s drawer is read from the helper, and a person\'s chat has none', () async {
      helper.event({'ev': 'group', 'id': crew, 'title': 'Weekend crew', 'members': [jo, sam, me]});
      await drain();
      helper.answer = (r) => r['op'] == 'group_info'
          ? {
              'id': crew,
              'title': 'Weekend crew',
              'description': 'Camping',
              'admin': true,
              'announcements_only': true,
              'add_members': 'admins',
              'people': [
                {'jid': me, 'me': true, 'admin': true},
                {'jid': jo, 'name': 'Jo Park', 'owner': true, 'admin': true, 'number': '+15550100'},
                {'jid': sam},
              ],
            }
          : null;
      final g = (await w.groupDetails(crew))!;
      expect([g.title, g.description, g.admin, g.announcementsOnly, g.addPeopleAdminsOnly, g.editInfoAdminsOnly], ['Weekend crew', 'Camping', true, true, true, false]);
      expect([for (final p in g.people) (p.owner, p.me)], [(false, true), (true, false), (false, false)]);
      expect([g.people[1].name, g.people[1].number, g.people[2].name], ['Jo Park', '+15550100', 'Someone on WhatsApp'], reason: 'one WhatsApp gives no name or number for is still someone');
      expect(await w.groupDetails(jo), isNull);
    });

    test('a chat deleted here is gone from here only: nothing is asked of WhatsApp', () async {
      helper.event({'ev': 'message', 'chat': jo, 'group': false, 'id': 'A', 'from': jo, 'mine': false, 'ts': 1765400000000, 'text': 'hi', 'media': []});
      await drain();
      final before = helper.asked.length;
      await w.deleteChat(jo);
      expect(w.chats, isEmpty);
      expect(w.messagesOf(jo), isEmpty);
      expect(helper.asked.length, before);
    });
  });

  group('what the helper says', () {
    test('linking that didn\'t finish is signed out with its reason; a ban is said; an edit changes the words', () async {
      helper.event({'ev': 'message', 'chat': jo, 'group': false, 'id': 'E1', 'from': jo, 'mine': false, 'ts': 1765400000000, 'text': 'see you at 7', 'media': []});
      helper.event({'ev': 'edited', 'chat': jo, 'target_id': 'E1', 'text': 'see you at 8'});
      await drain();
      expect(w.messagesOf(jo).single.text, 'see you at 8');
      helper.event({'ev': 'banned'});
      await drain();
      expect(w.error, 'WhatsApp temporarily banned this account.');
      helper.event({'ev': 'link_failed'});
      await drain();
      expect(w.state, InboxState.signedOut);
      expect(w.error, 'Linking did not finish. Try again.');
    });

    test('only its own lines about requests, and warnings, reach the Developer log, shortened', () {
      expect(whatsAppLogLine('{"level":"info","message":"asked","op":"send","req":4,"text":"secret words"}'), 'info asked op=send req=4');
      expect(whatsAppLogLine('{"level":"debug","message":"sent frame"}'), isNull);
      expect(whatsAppLogLine('{"level":"warn","message":"retry","component":"socket"}'), 'warn retry component=socket');
      expect(whatsAppLogLine('   '), isNull);
      expect(whatsAppLogLine('plain ${'x' * 400}'), hasLength(300));
    });
  });
}

/// The helper, answering [op] with an error in [reason]'s words as sidecar/whatsapp does, and the rest as [inner].
class _Refusing extends FakeHelper {
  _Refusing(this.inner, this.op, this.reason) {
    linked = true;
    answer = inner.answer;
  }
  final FakeHelper inner;
  final String op, reason;
  final _events = StreamController<Map<String, Object?>>.broadcast();

  @override
  Stream<Map<String, Object?>> get heard => _events.stream;

  @override
  void event(Map<String, Object?> e) => _events.add(e);

  @override
  void say(Map<String, Object?> line) {
    asked.add(line);
    final Map<String, Object?> out;
    if (line['op'] == op) {
      out = {'id': line['id'], 'ok': false, 'error': reason};
    } else {
      out = {'id': line['id'], 'ok': true, 'result': line['op'] == 'status' ? {'linked': true, 'jid': me, 'number': '+15550100199'} : answer(line)};
    }
    scheduleMicrotask(() => _events.add(out));
  }
}

/// The helper, holding each [op] until the test answers it from [held].
class _Waiting extends FakeHelper {
  _Waiting(FakeHelper inner, this.op, this.held) {
    linked = true;
    answer = inner.answer;
  }
  final String op;
  final List<Completer<Object?>> held;
  final _events = StreamController<Map<String, Object?>>.broadcast();

  @override
  Stream<Map<String, Object?>> get heard => _events.stream;

  @override
  void event(Map<String, Object?> e) => _events.add(e);

  @override
  void say(Map<String, Object?> line) {
    asked.add(line);
    if (line['op'] == op) {
      final c = Completer<Object?>();
      held.add(c);
      c.future.then((r) => _events.add({'id': line['id'], 'ok': true, 'result': r}));
      return;
    }
    final r = line['op'] == 'status' ? {'linked': true, 'jid': me, 'number': '+15550100199'} : answer(line);
    scheduleMicrotask(() => _events.add({'id': line['id'], 'ok': true, 'result': r}));
  }
}
