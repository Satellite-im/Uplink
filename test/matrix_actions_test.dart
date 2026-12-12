import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/matrix.dart';

import 'inbox_matrix_test.dart' show FakeHelper, dm, me, msg, settle, signedIn;
import 'inbox_matrix_test.dart' as matrix show group;

/// What is done on Matrix from Uplink once signed in (lib/inbox/matrix.dart), each through the helper as
/// sidecar/matrix/PROTOCOL.md has it: files sent with the type a Matrix client shows them by, a file brought down once
/// however often it is drawn, invites taken or turned down, your own message taken back for everyone, and a room's
/// drawer, from which a room can only be left (its settings stay in Element). Signing in and messages are
/// test/inbox_matrix_test.dart's; the helper is stood in for by its [FakeHelper].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakeHelper helper;
  late Matrix m;
  const room = '!dm:matrix.org', crew = '!crew:matrix.org';

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('matrix-actions-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    helper = FakeHelper()..status = signedIn;
    helper.answer = (r) => switch (r['op']) {
          'rooms' => [matrix.group(), dm(), {...dm(invite: true), 'id': '!invite:matrix.org', 'title': 'Book club'}],
          _ => null,
        };
    m = Matrix(link: () async => helper, folder: dir.path);
    await m.start(AppState());
    await settle();
    expect(m.state, InboxState.ready);
  });

  tearDown(() {
    m.dispose();
    dir.deleteSync(recursive: true);
  });

  File made(String name) => File('${dir.path}/picked/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync([5, 6, 7]);

  group('files sent', () {
    test('each with the type a Matrix client draws it by, the words under the last, its bubble from a copy kept here', () async {
      var n = 0;
      helper.answer = (r) => r['op'] == 'send_media' ? {'id': '\$file${++n}', 'media': {'mxc': 'mxc://matrix.org/f$n', 'name': r['name'], 'mime': r['mime']}} : null;
      final photo = made('Beach.JPG'), doc = made('lease.pdf'), odd = made('notes.xyz');
      await m.sendFiles(room, [photo.path, doc.path, odd.path], caption: 'for Saturday');
      expect([for (final r in helper.all('send_media')) (r['mime'], r['name'], r['text'])], [
        ('image/jpeg', 'Beach.JPG', ''),
        ('application/pdf', 'lease.pdf', ''),
        ('application/octet-stream', 'notes.xyz', 'for Saturday'),
      ]);
      final mine = m.messagesOf(room).where((x) => x.mine).toList();
      expect([for (final x in mine) (x.id, x.text)], [(r'$file1', ''), (r'$file2', ''), (r'$file3', 'for Saturday')]);
      photo.deleteSync();
      final kept = await m.fileOf(mine.first.media.single.fileId);
      expect(kept, startsWith('${dir.path}/files/sent-'));
      expect(File(kept!).readAsBytesSync(), [5, 6, 7]);
      expect(helper.all('download'), isEmpty, reason: 'the copy here is used, not fetched again');
    });

    test('a voice message is MP4 audio, one through Voice changer says MP3; the sync\'s echo of a file is the same bubble', () async {
      helper.answer = (r) => r['op'] == 'send_media' ? {'id': r'$v1', 'media': {'mxc': 'mxc://matrix.org/v1'}} : null;
      helper.event(msg(room, r'$v1', from: me, name: 'Matt', text: '', ts: 1763300300000));
      await settle();
      await m.sendFiles(room, [made('note.ogg').path], voice: true);
      await m.sendFiles(room, [made('changed.mp3').path], voice: true);
      expect([for (final r in helper.all('send_media')) r['mime']], ['audio/mp4', 'audio/mpeg']);
      expect(m.messagesOf(room).where((x) => x.id == r'$v1'), hasLength(1));
      expect(m.messagesOf(room).firstWhere((x) => x.id == r'$v1').media, hasLength(1));
    });

    test('a file the homeserver refuses stops the rest, and says why', () async {
      helper.answer = (r) => r['op'] == 'send_media' ? throw StateError('M_TOO_LARGE') : null;
      await m.sendFiles(room, [made('a.png').path, made('b.png').path]);
      expect(helper.all('send_media'), hasLength(1));
      expect(m.error, contains('M_TOO_LARGE'));
    });
  });

  group('files that came', () {
    Future<int> arrives(Map<String, Object?> media, {String id = r'$in'}) async {
      helper.event(msg(crew, id, from: '@sam:matrix.org', name: 'Sam', text: '', media: [media]));
      await settle();
      return m.messagesOf(crew).firstWhere((x) => x.id == id).media.single.fileId;
    }

    test('one is brought down once by its address and key, to a name its ending gives, however often it is asked for', () async {
      final held = Completer<Object?>();
      helper.answer = (r) => r['op'] == 'download' ? held.future : null;
      final id = await arrives({'mxc': 'mxc://matrix.org/p1', 'name': 'tent.png', 'mime': 'image/png', 'file': {'key': 'k'}});
      final a = m.fileOf(id), b = m.fileOf(id);
      // The folder is made on the disk before the helper is asked: waited for by what is asked, not by time.
      for (var i = 0; i < 2000 && helper.all('download').isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      expect(helper.all('download'), hasLength(1), reason: 'the second ask waits for the first');
      final asked = helper.last('download');
      expect([asked['mxc'], asked['file'], asked['path']], ['mxc://matrix.org/p1', {'key': 'k'}, '${dir.path}/files/$id.png']);
      File('${dir.path}/files/$id.png').writeAsBytesSync([1]);
      held.complete(null);
      expect(await a, '${dir.path}/files/$id.png');
      expect(await b, '${dir.path}/files/$id.png');
      expect(await m.fileOf(id), '${dir.path}/files/$id.png');
      expect(helper.all('download'), hasLength(1), reason: 'known now: nothing asked');
    });

    test('one with no address can\'t be had; a download the helper fails is no file, and says why', () async {
      final none = await arrives({'name': 'x.png', 'mime': 'image/png'}, id: r'$none');
      expect(await m.fileOf(none), isNull);
      expect(await m.fileOf(424242), isNull, reason: 'nothing known by that number');
      helper.answer = (r) => r['op'] == 'download' ? throw StateError('M_NOT_FOUND') : null;
      final gone = await arrives({'mxc': 'mxc://matrix.org/gone', 'name': 'gone.pdf'}, id: r'$gone');
      expect(await m.fileOf(gone), isNull);
      expect(m.error, contains('M_NOT_FOUND'));
    });
  });

  group('rooms', () {
    test('an invite taken is joined and read; one turned down is left and gone', () async {
      expect(m.isInvite('!invite:matrix.org'), isTrue);
      await m.acceptInvite('!invite:matrix.org');
      expect(helper.last('join')['room'], '!invite:matrix.org');
      expect(m.isInvite('!invite:matrix.org'), isFalse);
      await m.declineInvite(room);
      expect(helper.last('leave')['room'], room);
      expect(m.chats.where((c) => c.id == room), isEmpty);
    });

    test('a room\'s drawer: you first, then its people by the names their messages gave; a direct chat has none', () async {
      helper.event(msg(crew, r'$s1', from: '@sam:matrix.org', name: 'Sam Rivera', text: 'tent is packed'));
      await settle();
      final g = (await m.groupDetails(crew))!;
      expect(g.title, 'Weekend crew');
      expect(g.photo, '/tmp/crew.img');
      expect([for (final p in g.people) (p.id, p.me)], [(me, true), ('@jo:matrix.org', false), ('@sam:matrix.org', false)]);
      expect(g.people.last.name, 'Sam Rivera');
      expect(g.supports, {GroupFeature.leave});
      expect(await m.groupDetails(room), isNull);
      expect(await m.groupDetails('!unknown:matrix.org'), isNull);
    });

    test('a room can only be left from here: anything else is Element\'s', () async {
      await expectLater(m.changeGroup(crew, const GroupChange(title: 'Crew')), throwsA(isA<UnsupportedError>()));
      expect(helper.all('leave'), isEmpty);
      expect(await m.changeGroup(crew, const GroupChange(leave: true)), isNull);
      expect(helper.last('leave')['room'], crew);
      expect(m.chats.where((c) => c.id == crew), isEmpty);
      expect(m.messagesOf(crew), isEmpty);
    });

    test('your own message is taken back for everyone; anyone else\'s, or one not sent yet, only here', () async {
      helper.event(msg(room, r'$mine', from: me, name: 'Matt', text: 'oops'));
      helper.event(msg(room, r'$theirs', text: 'hello'));
      await settle();
      final mine = m.messagesOf(room).firstWhere((x) => x.id == r'$mine');
      final theirs = m.messagesOf(room).firstWhere((x) => x.id == r'$theirs');
      expect(m.canDeleteForEveryone(room, mine), isTrue);
      expect(m.canDeleteForEveryone(room, theirs), isFalse);
      await m.deleteMessage(room, r'$mine', forEveryone: true);
      expect([helper.last('redact')['room'], helper.last('redact')['event']], [room, r'$mine']);
      expect(m.messagesOf(room).where((x) => x.id == r'$mine' && x.text == 'oops'), isEmpty);
      helper.answer = (r) => r['op'] == 'redact' ? throw StateError('M_FORBIDDEN') : null;
      await m.deleteMessage(room, r'$theirs', forEveryone: true);
      expect(m.error, contains('M_FORBIDDEN'));
    });
  });
}
