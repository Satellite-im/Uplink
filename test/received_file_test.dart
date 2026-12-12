import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/desktop/link/link.dart';
import 'package:ghost_messaging/desktop/remote.dart';
import 'package:ghost_messaging/desktop/store.dart';
import 'package:ghost_messaging/files/file_platform.dart';
import 'package:ghost_messaging/files/received_file.dart';
import 'package:ghost_messaging/inbox/account_helper.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/inbox/matrix.dart';
import 'package:ghost_messaging/inbox/signal.dart';
import 'package:ghost_messaging/inbox/telegram.dart';
import 'package:ghost_messaging/inbox/whatsapp.dart';
import 'package:ghost_messaging/ui/inbox_ui.dart' show InboxMediaView;

import 'desk_link_test.dart' show MemoryStore;
import 'inbox_account_helper_test.dart' as helper;
import 'inbox_matrix_test.dart' as matrix;
import 'inbox_signal_test.dart' as signal;
import 'inbox_telegram_test.dart' as telegram;
import 'inbox_whatsapp_test.dart' as whatsapp;
import 'support/list_harness.dart';

/// What was run, as one line.
String _line((String, List<String>) r) => [r.$1, ...r.$2].join(' ');

/// A network whose one file is at [at].
class _Net extends InboxNetwork {
  _Net(this.at);
  final String at;
  @override
  String get id => 'discord';
  @override
  String get name => 'Discord';
  @override
  Future<String?> fileOf(int fileId) async => at;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// A file somebody sent never runs as it is opened, and is marked as come from the internet (lib/files/received_file.dart;
/// Matt, 2026-12-12: "Fix now, release 0.13.63").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final ran = <(String, List<String>)>[];
  final marked = <String>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('received');
    ran.clear();
    marked.clear();
    FilePlatform.run = (program, args) async {
      ran.add((program, args));
      return 0;
    };
    markedForTest = marked.add;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() {
    FilePlatform.run = FilePlatform.started;
    markedForTest = null;
    dir.deleteSync(recursive: true);
  });

  String file(String name) => (File('${dir.path}/$name')..writeAsStringSync('x')).path;

  group('what runs when opened, by its ending', () {
    test('on Windows', () {
      for (final e in ['exe', 'com', 'scr', 'pif', 'bat', 'cmd', 'msi', 'msix', 'appx', 'appinstaller', 'application', 'msixbundle', 'appxbundle', 'ws', 'wsc', 'sct', 'vbscript', 'searchconnector-ms', 'pyz', 'ps1xml', 'inf', 'msu', 'cab', 'theme', 'themepack', 'docm', 'xlsm', 'pptm', 'vbs', 'js', 'wsf', 'hta', 'ps1', 'lnk', 'url', 'scf', 'reg', 'cpl', 'msc', 'chm', 'settingcontent-ms', 'library-ms', 'search-ms', 'diagcab', 'rdp', 'wsb', 'xll', 'iso', 'vhd', 'jar', 'jnlp', 'py', 'pyw']) {
        expect(programEnding('a.$e'), e, reason: e);
      }
    });
    test('on a Mac', () {
      for (final e in ['app', 'command', 'tool', 'terminal', 'workflow', 'scpt', 'applescript', 'pkg', 'mpkg', 'dmg', 'sparseimage', 'webloc', 'inetloc', 'fileloc', 'mobileconfig', 'prefpane', 'saver', 'shortcut', 'afploc', 'ftploc', 'vncloc', 'xip']) {
        expect(programEnding('a.$e'), e, reason: e);
      }
    });
    test('on Linux', () {
      for (final e in ['desktop', 'run', 'bin', 'appimage', 'sh', 'bash', 'fish', 'deb', 'rpm', 'snap', 'flatpakref', 'flatpakrepo', 'pl', 'rb']) {
        expect(programEnding('a.$e'), e, reason: e);
      }
    });
    test('what people send each other is not stopped', () {
      for (final n in ['report.pdf', 'photo.jpg', 'notes.txt', 'letter.docx', 'sums.xlsx', 'talk.pptx', 'sheet.csv', 'trip.zip', 'song.mp3', 'clip.mp4', 'me.vcf', 'dinner.ics', 'page.html', 'README', 'Smith, Jo. CV.pdf', 'REPORT~1.DOC', 'v1.2 final.pdf', '.hidden']) {
        expect(programEnding(n), isNull, reason: n);
      }
    });
  });

  group('an ending that hides', () {
    test('in capitals, or behind another', () {
      expect(programEnding('Setup.EXE'), 'exe');
      expect(programEnding('invoice.pdf.exe'), 'exe');
    });
    test('before dots and spaces, which Windows drops', () {
      for (final n in ['setup.exe.', 'setup.exe ', 'setup.exe. . .', 'setup.exe\u00a0', 'setup.exe\u200b', 'setup.exe\u202e']) {
        expect(programEnding(n), 'exe', reason: n);
      }
    });
    test('before a line\'s end, or the stream that is the file itself', () {
      expect(programEnding('setup.exe\n'), 'exe');
      expect(programEnding(r'setup.exe::$DATA'), 'exe');
    });
    test('and none of it is kept in the file\'s own name here', () {
      expect(keptEnding('menu.PDF'), '.PDF');
      for (final n in ['a.exe ', 'a.exe.', 'a.exe\u00a0', 'a.exe\n', r'a.exe::$DATA', 'a.{3050f4d8}', 'a.exe/x', 'a', 'a.settingcontent-ms']) {
        expect(keptEnding(n), '', reason: n);
      }
    });
    test('with a mark inside it that is drawn as nothing', () => expect(programEnding('setup.e\u200bxe'), 'exe'));
    test('before a stream\'s name, or a comma', () {
      expect(programEnding('setup.exe:notes.txt'), 'exe');
      expect(programEnding('setup.exe,notes.txt'), 'exe');
    });
    test('as a shell class', () => expect(programEnding('notes.{3050f4d8-98b5-11cf-bb82-00aa00bdce0b}'), isNotNull));
    test('shortened to 8.3', () {
      expect(programEnding(r'C:\x\SETTIN~1.SET'), 'set');
      expect(programEnding(r'C:\x\SETUP~1.APP'), 'app');
      expect(programEnding(r'C:\x\SETUP~1.EXE'), 'exe');
    });
  });

  group('opened, never run', () {
    test('a document is handed to the system', () async {
      final path = file('report.pdf');
      expect(await FilePlatform.open(path, 'report.pdf'), isTrue);
      expect(ran.single.$2, [path]);
    });
    test('a program by its shown name is not', () async {
      expect(await FilePlatform.open(file('1.pdf'), 'setup.exe'), isFalse);
      expect(ran, isEmpty);
    });
    test('a program by its real ending is not, whatever it is shown as', () async {
      expect(await FilePlatform.open(file('1.command'), 'Holiday.mp4'), isFalse);
      expect(ran, isEmpty);
    });
    test('a link to a program is not', () async {
      final link = Link('${dir.path}/notes.txt')..createSync(file('setup.command'));
      expect(await FilePlatform.open(link.path, 'notes.txt'), isFalse);
      expect(ran, isEmpty);
    });
    test('a folder, an address or nothing at all is not', () async {
      final folder = Directory('${dir.path}/things')..createSync();
      for (final p in [folder.path, 'https://example.com/a.pdf', 'file:///a.pdf', '${dir.path}/gone.pdf']) {
        expect(await FilePlatform.open(p, 'a.pdf'), isFalse, reason: p);
      }
      expect(ran, isEmpty);
    });
    test('each system\'s own opener, Windows\' with its own slashes', () {
      expect(_line(FilePlatform.opening('/a/b.pdf')), 'open /a/b.pdf');
      expect(_line(FilePlatform.opening('/a/b.pdf', linux: true)), 'xdg-open /a/b.pdf');
      final (opener, args) = FilePlatform.opening(r'C:\Users\Jo\discord/files/7.pdf', windows: true);
      expect(opener, 'explorer');
      expect(args, [r'C:\Users\Jo\discord\files\7.pdf']);
    });
  });

  test('asked of the computer itself (openFile), a program is not opened either, named or not', () async {
    final calls = LinkCalls(PhoneLink(store: MemoryStore(), name: 'A Mac', app: '0.13.63'), DeskStore(dir, keychain: false));
    final program = file('9.command'), document = file('9.pdf');
    await calls.invokeMethod('openFile', {'path': program, 'name': 'notes.txt'});
    await calls.invokeMethod('openFile', {'path': program, 'name': null});
    await calls.invokeMethod('openFile', {'path': document, 'name': 'setup.exe'});
    expect(ran, isEmpty);
    await calls.invokeMethod('openFile', {'path': document, 'name': null});
    expect(ran.single.$2, [document]);
  });

  test('shown in its folder, on each computer: selected, never opened', () async {
    expect(_line(FilePlatform.revealing('/a/b.command').single), 'open -R /a/b.command');
    final (w, wargs) = FilePlatform.revealing(r'C:\Jo\discord/files/7.exe', windows: true).single;
    expect(w, 'explorer');
    expect(wargs, ['/select,', r'C:\Jo\discord\files\7.exe']);
    final linux = FilePlatform.revealing('/home/jo/a b,c.run', linux: true);
    expect(linux.first.$1, 'dbus-send');
    expect(linux.first.$2, contains('array:string:file:///home/jo/a%20b%2Cc.run'));
    expect(_line(linux.last), 'xdg-open /home/jo/', reason: 'the folder, where the file manager can\'t be asked');
    if (Platform.isMacOS) {
      final path = file('setup.command');
      await FilePlatform.reveal(path);
      expect(_line(ran.single), 'open -R $path');
    }
  });

  testWidgets('a program pressed in a network\'s chat says why it isn\'t opened, and is shown in its folder', (tester) async {
    final path = file('7.command');
    await pumpScreen(tester, await loadSheet(tester), Center(child: InboxMediaView(network: _Net(path), media: InboxMedia(kind: 'file', fileId: 7, path: path, name: 'Holiday.pdf'), ink: const Color(0xFF111111))), AppState());
    await tester.runAsync(() async {
      await tester.tap(find.text('Holiday.pdf'));
      for (var i = 0; i < 400 && marked.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await settle(tester);
    expect(ran, isEmpty);
    expect(find.textContaining('A .command file can run a program'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
    await tester.tap(find.text(Platform.isMacOS ? 'Show in Finder' : 'Show in folder'));
    await settle(tester);
    if (Platform.isMacOS) expect(_line(ran.single), 'open -R $path');
  });

  testWidgets('a document pressed in a network\'s chat is opened', (tester) async {
    final path = file('7.pdf');
    await pumpScreen(tester, await loadSheet(tester), Center(child: InboxMediaView(network: _Net(path), media: InboxMedia(kind: 'file', fileId: 7, path: path, name: 'menu.pdf'), ink: const Color(0xFF111111))), AppState());
    await tester.runAsync(() async {
      await tester.tap(find.text('menu.pdf'));
      for (var i = 0; i < 400 && ran.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(ran.single.$2, [path]);
    expect(marked, [path], reason: 'marked as it is opened: one fetched before 0.13.63 was not');
  });

  group('marked as from the internet, whichever way it came', () {
    Object? Function(Map<String, Object?>) writes([Object? Function(Map<String, Object?>)? other]) => (r) {
          if (r['op'] != 'download') return other?.call(r);
          File('${r['path']}').writeAsBytesSync([1, 2, 3]);
          return null;
        };

    test('by the shared helper (Discord, Slack, Instagram, Messenger, X); and one found from before, but not a picture', () async {
      final link = helper.FakeHelper()..linked = true;
      final n = AccountHelper(discordService, link: () async => link, folder: dir.path);
      await n.start(AppState());
      await helper.settle();
      link.answer = writes();
      link.event(helper.msg('t', 'm', '', media: [
        {'pointer': {'url': 'u1'}, 'mime': 'application/zip', 'name': 'a.zip', 'size': 3},
        {'pointer': {'url': 'u2'}, 'mime': 'image/png', 'name': 'p.png', 'size': 3},
      ]));
      await helper.settle();
      final ids = [for (final m in n.messagesOf('t').single.media) m.fileId];
      final paths = [for (final id in ids) (await n.fileOf(id))!];
      expect(marked, paths);
      if (Platform.isMacOS) expect((await Process.run('xattr', ['-p', 'com.apple.quarantine', paths.first])).stdout, contains('Uplink'));
      n.flush();
      n.dispose();

      marked.clear();
      final again = AccountHelper(discordService, link: () async => helper.FakeHelper()..linked = true, folder: dir.path);
      await again.start(AppState());
      await helper.settle();
      expect(again.messagesOf('t').single.media, hasLength(2));
      for (final id in ids) {
        await again.fileOf(id);
      }
      expect(marked, [paths.first]);
      again.dispose();
    });

    test('by Matrix\'s', () async {
      final link = matrix.FakeHelper()..status = matrix.signedIn;
      link.answer = writes((r) => r['op'] == 'rooms' ? [matrix.dm()] : null);
      final m = Matrix(link: () async => link, folder: dir.path);
      await m.start(AppState());
      await matrix.settle();
      link.event(matrix.msg('!dm:matrix.org', 'x', media: [{'mxc': 'mxc://a/b', 'name': 'a.zip', 'mime': 'application/zip', 'size': 3}]));
      await matrix.settle();
      expect(marked, [await m.fileOf(m.messagesOf('!dm:matrix.org').single.media.single.fileId)]);
      m.dispose();
    });

    test('by Signal\'s, once it has its own name', () async {
      final link = signal.FakeHelper()..linked = true;
      final s = Signal(link: () async => link, folder: dir.path);
      await s.start(AppState());
      await signal.settle();
      link.event({'ev': 'message', 'chat': 'j', 'group': false, 'from': 'j', 'mine': false, 'ts': 1763200100000, 'text': '', 'media': [{'pointer': {'cdnKey': 'k', 'key': 'a2V5'}, 'mime': 'application/zip', 'name': 'a.zip', 'size': 3}]});
      await signal.settle();
      final path = await s.fileOf(s.messagesOf('j').single.media.single.fileId);
      expect(path, endsWith('.zip'));
      expect(marked, [path]);
      s.dispose();
    });

    test('by WhatsApp\'s', () async {
      final link = whatsapp.FakeHelper()..linked = true;
      link.answer = writes();
      final w = WhatsApp(link: () async => link, folder: dir.path);
      await w.start(AppState());
      await whatsapp.drain();
      link.event({'ev': 'message', 'chat': whatsapp.jo, 'id': 'A', 'from': whatsapp.jo, 'mine': false, 'ts': 1763200100000, 'text': '', 'media': [{'pointer': {'kind': 'document', 'msg': {'directPath': '/v/x'}}, 'mime': 'application/zip', 'name': 'a.zip', 'size': 3}]});
      await whatsapp.drain();
      expect(marked, [await w.fileOf(w.messagesOf(whatsapp.jo).single.media.single.fileId)]);
      w.dispose();
    });

    test('by Telegram, in its own folder; one sent from where the person has it is left as it is', () async {
      final td = telegram.FakeTd();
      final tg = Telegram(apiId: 1, apiHash: 'h', folder: dir.path, transport: () async => td);
      await tg.start(AppState());
      await tg.begin();
      td.auth('authorizationStateReady');
      await telegram.settle();
      Map<String, Object?> at(int id, String path) => {'@type': 'updateFile', 'file': {'id': id, 'local': {'path': path, 'is_downloading_completed': true}}};
      final came = '${dir.path}/files/documents/a.zip';
      td.say(at(1, came));
      td.say(at(1, came));
      td.say(at(2, '/Users/jo/Documents/mine.zip'));
      await telegram.settle();
      await telegram.settle();
      expect(marked, [came], reason: 'once');
      tg.dispose();
    });
  });
}
