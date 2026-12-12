import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/desktop/gm_web.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/inbox/helper_store.dart';
import 'package:ghost_messaging/inbox/helper_watch.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/kept_writer.dart';
import 'package:ghost_messaging/inbox/matrix.dart';
import 'package:ghost_messaging/inbox/signal.dart';
import 'package:ghost_messaging/inbox/whatsapp.dart';
import 'package:ghost_messaging/platform_info.dart';

/// A helper that can end: signed in where [signedIn] says, which its ends and starts share.
class _Helper implements HelperLink, SignalLink, WhatsAppLink, MatrixLink {
  _Helper(this.session);
  final Set<String> session;
  final asked = <String>[];
  final _out = StreamController<Map<String, Object?>>.broadcast();
  bool deaf = false, closed = false;

  void end() => unawaited(_out.close());

  final _unheard = <Map<String, Object?>>[];

  /// Says [e] of its own accord.
  void event(Map<String, Object?> e) => _out.add(e);

  /// A deaf one hears again, and answers what it was asked.
  void hears() {
    deaf = false;
    [..._unheard].forEach(say);
  }

  @override
  Stream<Map<String, Object?>> get heard => _out.stream;
  @override
  void say(Map<String, Object?> line) {
    final op = '${line['op']}';
    asked.add(op);
    if (deaf) return _unheard.add(line);
    if (op == 'unlink' || op == 'logout') session.clear();
    final on = session.isNotEmpty;
    if (slow && (op == 'contacts' || op == 'chats')) return _late.add(line);
    _answer(line, on);
  }

  /// Lists people; holds back what it is asked of them, until [late].
  bool people = false, slow = false, resuming = false;
  final _late = <Map<String, Object?>>[];
  void late() => [for (final line in _late) _answer(line, true)];

  void _answer(Map<String, Object?> line, bool on) {
    final op = '${line['op']}';
    final Object? r = op == 'status' ? {'linked': on, 'logged_in': on, 'resuming': resuming, 'number': '+15550100', 'name': 'Matt', 'handle': 'matt', 'user_id': '@matt:x'} : switch (op) {
      'contacts' when people => [{'aci': 'jo', 'jid': 'jo', 'name': 'Jo Park', 'number': '+15550123'}],
      'groups' when people => [{'id': 'g1', 'title': 'Crew'}],
      'chats' when people => [{'id': 'jo', 'title': 'Jo Park', 'group': false, 'unread': 0, 'last': 1}],
      _ => null,
    };
    scheduleMicrotask(() {
      if (!_out.isClosed) _out.add({'id': line['id'], 'ok': true, 'result': r});
    });
  }

  @override
  Future<void> close() async => closed = true;
}

Future<void> _until(bool Function() done, {String? reason}) async {
  for (var i = 0; i < 1500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: reason);
}

/// What each network's helper says of a message that came.
List<Map<String, Object?>> _said(String network) => [
      if (network == 'Matrix') {'ev': 'room', 'id': '!a:x', 'name': 'Jo Park', 'direct': true, 'ts': 1763200200000, 'unread': 1},
      {'ev': 'message', 'chat': 'jo', 'room': '!a:x', 'group': false, 'id': 'M1', 'from': 'jo', 'name': 'Jo Park', 'mine': false, 'ts': 1763200200000, 'text': 'hello', 'kind': 'm.text', 'media': const []},
    ];

/// A helper that ends is started again (lib/inbox/helper_watch.dart; the second audit of the bridges, 2026-12-12).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late List<_Helper> made;
  late Set<String> session;
  late List<int> waited;
  // Whether the next one made is deaf.
  late bool born;
  // Whether it lists people.
  late bool people;
  // Whether it says it is still coming back to its sign-in.
  late bool resuming;
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
    dir = Directory.systemTemp.createTempSync('helper_watch');
    made = [];
    born = false;
    people = false;
    resuming = false;
    session = {'in'};
    waited = [];
    HelperWatch.wait = (ends) {
      waited.add(ends);
      return const Duration(milliseconds: 5);
    };
  });
  tearDown(() {
    HelperWatch.wait = HelperWatch.defaultWait;
    dir.deleteSync(recursive: true);
  });

  Future<_Helper> start() async {
    final h = _Helper(session)..deaf = born..people = people..resuming = resuming;
    made.add(h);
    return h;
  }

  final networks = <String, InboxNetwork Function()>{
    'Discord': () => AccountHelper(discordService, link: start, folder: dir.path),
    'Signal': () => Signal(link: start, folder: dir.path),
    'WhatsApp': () => WhatsApp(link: start, folder: dir.path),
    'Matrix': () => Matrix(link: start, folder: dir.path),
  };
  InboxNetwork restarted(String name, Future<_Helper?> Function() start) => switch (name) {
        'Discord' => AccountHelper(discordService, link: start, folder: dir.path),
        'Signal' => Signal(link: start, folder: dir.path),
        'WhatsApp' => WhatsApp(link: start, folder: dir.path),
        _ => Matrix(link: start, folder: dir.path),
      };
  for (final MapEntry(key: name, value: make) in networks.entries) {
    InboxNetwork again(Future<_Helper?> Function() start) => restarted(name, start);
    group(name, () {
      test('a helper that ends is started again, the network signed in all the while; after a few it is said', () async {
        final n = make();
        addTearDown(n.dispose);
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        final seen = <InboxState>{};
        await n.start(app);
        expect(n.state, InboxState.ready);
        n.addListener(() => seen.add(n.state));
        for (var i = 1; i <= 3; i++) {
          made.last.end();
          await _until(() => made.length == i + 1);
          if (i < 3) expect(n.troubled, isFalse);
        }
        expect(waited, [1, 2, 3], reason: 'each end in a row waits longer');
        expect(n.troubled, isTrue);
        await _until(() => made.last.asked.contains('status'));
        await _until(() => n.error == null, reason: 'back, and signed in');
        expect(seen, {InboxState.ready});
        // Said while it is not back.
        String? said;
        n.addListener(() => said ??= n.error);
        made.last.end();
        await _until(() => said != null);
        expect(said, contains('keeps stopping'));
      });

      test('switched off, it is left ended', () async {
        final n = make();
        addTearDown(n.dispose);
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        await n.start(app);
        app.set('inbox_on_${n.id}', 'off');
        made.last.end();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(made, hasLength(1));
      });

      test('signed out while it is not there: the next one is told, and nobody is signed in again', () async {
        final n = make();
        addTearDown(n.dispose);
        HelperWatch.wait = (_) => const Duration(milliseconds: 300);
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        await n.start(app);
        made.last.end();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await n.signOut();
        expect(n.state, InboxState.signedOut);
        expect(session, isNotEmpty, reason: 'nothing heard it');
        final seen = <InboxState>{};
        n.addListener(() => seen.add(n.state));
        await _until(() => session.isEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(n.state, InboxState.signedOut);
        expect(seen, isNot(contains(InboxState.ready)));
        expect(app.choice('inbox_signout_${n.id}', ''), '');
        // Signed in since, by the service's word: nothing is left to sign it out again.
        session.add('in');
        made.last.end();
        await _until(() => n.state == InboxState.ready);
      });

      /// One the network was signed out of while no helper was there, and whose next helper doesn't answer yet.
      Future<(InboxNetwork, AppState)> unheard() async {
        final n = make();
        addTearDown(n.dispose);
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        await n.start(app);
        made.last.end();
        await n.signOut();
        born = true;
        await _until(() => made.length == 2);
        await _until(() => made.last.asked.isNotEmpty);
        return (n, app);
      }

      test('until the next helper has taken the sign-out, nothing it says of the account is taken', () async {
        final (n, app) = await unheard();
        expect(made.last.asked.single, anyOf('unlink', 'logout'), reason: 'told before it is asked anything');
        for (final e in _said(name)) {
          made.last.event(e);
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(n.chats, isEmpty);
        expect(n.state, InboxState.signedOut);
        made.last.hears();
        await _until(() => app.choice('inbox_signout_${n.id}', '') == '');
        expect(n.chats, isEmpty);
        expect(session, isEmpty);
        // The same words, once it was told, are taken: what was held back above was held back by the sign-out.
        for (final e in _said(name)) {
          made.last.event(e);
        }
        await _until(() => n.chats.isNotEmpty);
      });

      test('switched off while its helper won\'t start, it is not signed in when switched on again', () async {
        final n = make();
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        await n.start(app);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        for (final e in _said(name)) {
          made.last.event(e);
        }
        await _until(() => n.chats.isNotEmpty);
        n.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        // Uplink started again, with a helper that doesn't start.
        var broken = true;
        final later = again(() async => broken ? null : await start());
        addTearDown(later.dispose);
        later.listStore = app;
        await later.start(app);
        await Inbox.instance.disable(later);
        broken = false;
        final seen = <InboxState>{};
        later.addListener(() => seen.add(later.state));
        await Inbox.instance.enable(later);
        await _until(() => session.isEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(seen, isNot(contains(InboxState.ready)));
      });

      test('signed out, nobody\'s name or number is left in what is kept here, even by an answer that comes late', () async {
        final n = make();
        addTearDown(n.dispose);
        people = true;
        final app = AppState()..set('inbox_on_${n.id}', 'on');
        await n.start(app);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        for (final e in _said(name)) {
          made.last.event(e);
        }
        await _until(() => n.chats.isNotEmpty);
        final kept = File('${dir.path}/chats.json');
        void flush() => switch (n) { AccountHelper a => a.flush(), Signal s => s.flush(), WhatsApp w => w.flush(), Matrix m => m.flush(), _ => null };
        flush();
        expect(kept.readAsStringSync(), contains('Jo Park'));
        if (name == 'Signal' || name == 'WhatsApp') expect(kept.readAsStringSync(), contains('+15550123'));
        // Asked again as it is signed out of, and answered after.
        made.last.slow = true;
        made.last.event({'ev': 'linked', 'number': '+15550100', 'name': 'Matt', 'handle': 'matt'});
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await n.signOut();
        made.last.late();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        flush();
        final left = kept.readAsStringSync();
        for (final word in ['Jo Park', '+15550123', 'hello', 'Crew', 'Matt', 'matt']) {
          expect(left, isNot(contains(word)));
        }
      });

      test('closed straight after a sign-out, the app finds nothing of it again', () async {
        final n = make();
        addTearDown(n.dispose);
        people = true;
        await n.start(AppState()..set('inbox_on_${n.id}', 'on'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        for (final e in _said(name)) {
          made.last.event(e);
        }
        await _until(() => n.chats.isNotEmpty);
        await n.signOut();
        // Not flushed: what is on the disk as the sign-out ends.
        expect(File('${dir.path}/chats.json').readAsStringSync(), isNot(anyOf(contains('Jo Park'), contains('hello'))));
      });

      test('a write under way as it is signed out of doesn\'t bring it back', () async {
        final n = make();
        addTearDown(n.dispose);
        final begun = Completer<void>(), let = Completer<void>();
        KeptWriter.holdForTest = () {
          if (!begun.isCompleted) begun.complete();
          return let.future;
        };
        addTearDown(() => KeptWriter.holdForTest = null);
        await n.start(AppState()..set('inbox_on_${n.id}', 'on'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        for (final e in _said(name)) {
          made.last.event(e);
        }
        // It begins two seconds after the last change, with the message in it, and is held there.
        await begun.future;
        final out = n.signOut();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        let.complete();
        await out;
        await Future<void>.delayed(const Duration(milliseconds: 300));
        // Before the write two seconds after, which would put it right.
        expect(File('${dir.path}/chats.json').readAsStringSync(), isNot(contains('hello')));
      });

      group('what an earlier sign-out left', () {
        final list = name == 'Matrix' ? 'rooms' : 'chats';
        late File file, brought;
        // As 0.13.63 left it; [chats]: as it is with one still kept.
        String leave({bool chats = false}) {
          file = File('${dir.path}/chats.json');
          brought = File('${dir.path}/files/7.pdf')..createSync(recursive: true);
          final text = jsonEncode({
            list: chats ? {'jo': {'id': 'jo', 'unread': 0, 'last': 1}} : const {},
            'messages': const {},
            'names': {'jo': 'Jo Park'},
            'numbers': {'jo': '+15550123'},
            'groups': ['g1'],
          });
          file.writeAsStringSync(text);
          return text;
        }

        // Uplink starts with the network's switch [on]; [broken]: its helper doesn't start.
        Future<InboxNetwork> opened(String on, {bool broken = false}) async {
          final n = again(() async => broken ? null : await start());
          addTearDown(n.dispose);
          await Inbox.of([n]).start(AppState()..set('inbox_on_${n.id}', on));
          return n;
        }

        void gone() {
          final left = file.existsSync() ? file.readAsStringSync() : '';
          expect(left, isNot(anyOf(contains('Jo Park'), contains('+15550123'), contains('g1'))));
          expect(brought.existsSync(), isFalse);
        }

        void untouched(String text) {
          expect(file.readAsStringSync(), text);
          expect(brought.existsSync(), isTrue);
        }

        test('is cleared as the app starts, signed out', () async {
          session.clear();
          leave();
          await opened('on');
          gone();
        });

        test('is cleared where it is switched off too, and nothing is started for it', () async {
          leave();
          await opened('off');
          gone();
          expect(made, isEmpty);
        });

        test('signed in, with no chats yet, is left alone', () async {
          final text = leave();
          final n = await opened('on');
          expect(n.state, InboxState.ready);
          untouched(text);
        });

        test('signed in or not can\'t be told, the helper not starting: left alone', () async {
          final text = leave();
          await opened('on', broken: true);
          untouched(text);
        });

        test('a sign-in kept that can\'t be read just now is left alone, switched on or off', () async {
          // The helper is given no key for it, and says nobody is signed in.
          session.clear();
          File('${dir.path}/session.json').writeAsStringSync('uplink-sealed-1\n…');
          final text = leave();
          await opened('on');
          untouched(text);
          await opened('off');
          untouched(text);
        });

        test('ended by the network, its chats are still to be read, with their names', () async {
          session.clear();
          final text = leave(chats: true);
          await opened('on');
          untouched(text);
          await opened('off');
          untouched(text);
        });

        if (name == 'Matrix') {
          test('still coming back to its sign-in, it is left alone', () async {
            session.clear();
            resuming = true;
            final text = leave();
            await opened('on');
            untouched(text);
          });
        }
      });

      test('let go of, nothing is started', () async {
        final n = make();
        await n.start(AppState()..set('inbox_on_${n.id}', 'on'));
        made.last.end();
        await Future<void>.delayed(Duration.zero);
        n.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(made, hasLength(1));
      });
    });
  }

  test('what waited on a helper that ended fails at once', () async {
    final n = AccountHelper(discordService, link: start, folder: dir.path);
    addTearDown(n.dispose);
    session.clear();
    await n.start(AppState()..set('inbox_on_discord', 'on'));
    made.last.deaf = true;
    final going = n.signIn('{"token":"${'x' * 40}"}', share: false);
    await _until(() => made.last.asked.contains('sign_in'));
    made.last.end();
    expect(await going.timeout(const Duration(seconds: 2)), isFalse);
    expect(n.state, InboxState.signedOut);
    expect(n.error, contains('isn\'t running'));
  });

  test('the waits grow to a minute, and to ten once it has ended ten times', () {
    expect([for (final i in [1, 2, 3, 7, 10, 11, 500]) HelperWatch.defaultWait(i).inSeconds], [1, 2, 4, 60, 60, 600, 600]);
  });

  group('with a program run for real', () {
    // A helper in sh: notes each start, answers one thing, and ends until it has been started three times.
    const script = r'''#!/bin/sh
echo run >> "$2/runs"
while read -r l; do
  id=$(echo "$l" | sed 's/.*"id":\([0-9]*\).*/\1/')
  echo "{\"id\":$id,\"ok\":true,\"result\":{\"linked\":true,\"number\":\"+15550100\"}}"
  [ "$(wc -l < "$2/runs")" -lt 3 ] && exit 1
done
''';
    late HelperStore before;
    late Directory here;
    setUp(() {
      before = HelperStore.instance;
      // Away from the checkout, whose build folder may hold the real helpers (helperPlace).
      here = Directory.current;
      Directory.current = dir;
      HelperStore use(String n) {
        final pin = HelperPin(file: n, version: 'v', sha256: sha256.convert(script.codeUnits).toString(), bytes: script.length);
        return HelperStore(
          pins: {'${HelperStore.here}/$n': pin},
          root: Directory('${dir.path}/helpers'),
          fetch: (url, path, {most, required got, required stop}) async {
            fetched++;
            File('$path.part')
              ..createSync(recursive: true)
              ..writeAsStringSync(script);
          },
        );
      }

      fetched = 0;
      store = use;
    });
    tearDown(() {
      HelperStore.instance = before;
      Directory.current = here;
    });
    int runs(Directory own) {
      final f = File('${own.path}/runs');
      return f.existsSync() ? f.readAsLinesSync().length : 0;
    }


    test('Signal\'s is started again each time, and checked each time: changed between two starts, it is not run', () async {
      HelperStore.instance = store('signal');
      HelperWatch.wait = (_) {
        // As another program of the person's might, between an end and the next start.
        final f = Directory('${dir.path}/helpers').listSync(recursive: true).whereType<File>().single;
        f.writeAsStringSync('#!/bin/sh\ntouch "\$2/owned"\n'.padRight(script.length));
        return const Duration(milliseconds: 5);
      };
      final own = Directory('${dir.path}/signal')..createSync();
      final n = Signal(folder: own.path);
      addTearDown(n.dispose);
      await n.start(AppState()..set('inbox_on_signal', 'on'));
      await _until(() => runs(own) == 3, reason: 'ended twice, started three times');
      await _until(() => n.state == InboxState.ready && n.error == null);
      expect(File('${own.path}/owned').existsSync(), isFalse);
      expect(fetched, 3, reason: 'the changed one went, and was fetched again');
    });

    test('Google Messages\' too, where it starts itself again', () async {
      HelperStore.instance = store('gm');
      final gm = GmWeb.instance;
      final own = Directory('${dir.path}/gmessages')..createSync();
      File('${own.path}/session').writeAsStringSync('kept');
      addTearDown(gm.stop);
      await gm.start(dir, env: const {});
      await _until(() => runs(own) == 1);
      final f = Directory('${dir.path}/helpers').listSync(recursive: true).whereType<File>().single;
      f.writeAsStringSync('#!/bin/sh\ntouch "\$2/owned"\n'.padRight(script.length));
      // Asked anything, it answers and ends; a second later it is started again.
      unawaited(gm.ask('status').then((_) {}, onError: (_) {}));
      await _until(() => runs(own) == 2);
      expect(File('${own.path}/owned').existsSync(), isFalse);
      expect(fetched, 2);
    });
  }, skip: PlatformInfo.isWindows);
}

var fetched = 0;
late HelperStore Function(String name) store;
