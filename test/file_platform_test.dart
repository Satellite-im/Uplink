import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/file_platform.dart';

/// A computer's own ways in and out for a file (lib/files/file_platform.dart): the Open panel (and a build without
/// it falling back to the picture panel), "Save to" copying the file where the person chose and saying where, the
/// clipboard and the share menu, and files dragged onto the window while a Files space shows. And a file that runs
/// something when opened is never opened from here, whoever added it. Run on a Mac, whose channels are answered here;
/// elsewhere the Mac's own are skipped.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const system = MethodChannel('ghost_desktop/system');
  const drop = MethodChannel('ghost_desktop/drop');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final mac = Platform.isMacOS ? null : 'the Mac\'s own channels';
  late Directory dir;
  late List<MethodCall> asked;
  late Object? Function(MethodCall call) answer;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('file-platform-');
    asked = [];
    answer = (_) => null;
    messenger.setMockMethodCallHandler(system, (call) async {
      asked.add(call);
      final a = answer(call);
      if (a is Exception) throw a;
      return a;
    });
    messenger.setMockMethodCallHandler(drop, (call) async {
      asked.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(system, null);
    messenger.setMockMethodCallHandler(drop, null);
    dir.deleteSync(recursive: true);
  });

  test('the Open panel\'s paths, as many as asked for; a build without it uses the picture panel; put away, none', () async {
    answer = (c) => c.method == 'pickFiles' ? ['/Users/me/a.pdf', '/Users/me/b.zip'] : null;
    expect(await FilePlatform.pickPaths(most: 3), ['/Users/me/a.pdf', '/Users/me/b.zip']);
    expect(asked.single.arguments, {'most': 3});
    expect(await FilePlatform.pick(most: 2), [(path: '/Users/me/a.pdf', owned: false), (path: '/Users/me/b.zip', owned: false)], reason: 'the person\'s own files: never deleted once sent');
    answer = (c) => switch (c.method) { 'pickFiles' => MissingPluginException(), 'pickPictures' => ['/Users/me/c.png'], _ => null };
    expect(await FilePlatform.pickPaths(), ['/Users/me/c.png']);
    answer = (c) => PlatformException(code: 'busy');
    expect(await FilePlatform.pickPaths(), isEmpty);
    answer = (_) => null;
    expect(await FilePlatform.pickPaths(), isEmpty);
  }, skip: mac);

  test('Save to copies the file where the person chose, and says which folder; put away, nothing is written', () async {
    final source = File('${dir.path}/in.txt')..writeAsStringSync('the minutes');
    final to = '${dir.path}/Reports/minutes.txt';
    Directory('${dir.path}/Reports').createSync();
    answer = (c) => c.method == 'saveFile' ? to : null;
    expect(await FilePlatform.save(source.path, 'minutes.txt', 'text/plain'), 'Saved to Reports');
    expect(asked.single.arguments, {'name': 'minutes.txt'});
    expect(File(to).readAsStringSync(), 'the minutes');
    answer = (_) => null;
    expect(await FilePlatform.save(source.path, 'other.txt', 'text/plain'), isNull);
    expect(File('${dir.path}/Reports/other.txt').existsSync(), isFalse);
  }, skip: mac);

  test('a picture onto the clipboard, and a file to the share menu, each by its path', () async {
    answer = (c) => c.method == 'copyImage' ? true : null;
    expect(FilePlatform.canCopyPicture, isTrue);
    expect(await FilePlatform.copyPicture('/tmp/p.png', 'p.png'), isTrue);
    answer = (c) => PlatformException(code: 'no');
    expect(await FilePlatform.copyPicture('/tmp/p.png', 'p.png'), isFalse);
    answer = (_) => null;
    await FilePlatform.share('/tmp/p.png', 'p.png', 'image/png');
    expect([for (final c in asked) '${c.method} ${c.arguments}'], ['copyImage {path: /tmp/p.png}', 'copyImage {path: /tmp/p.png}', 'shareFile {path: /tmp/p.png}']);
  }, skip: mac);

  test('files dragged over the window with a Files space showing are told of, and the window takes drops while one does', () async {
    final got = <List<String>>[];
    final sub = FilePlatform.dropped.listen(got.add);
    addTearDown(sub.cancel);
    FilePlatform.dropTarget(true);
    FilePlatform.dropTarget(true);
    FilePlatform.dropTarget(false);
    await Future<void>.delayed(Duration.zero);
    expect([for (final c in asked) c.arguments], [{'on': true}, {'on': true}, {'on': true}], reason: 'one space still showing');
    Future<void> say(String method, Object args) => messenger.handlePlatformMessage(drop.name, const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)), (_) {});
    await say('over', {'on': true});
    expect(FilePlatform.over.value, isTrue);
    await say('dropped', {'paths': ['/Users/me/a.pdf', '/Users/me/b.png']});
    await say('over', {'on': false});
    await Future<void>.delayed(Duration.zero);
    expect(got, [['/Users/me/a.pdf', '/Users/me/b.png']]);
    expect(FilePlatform.over.value, isFalse);
    FilePlatform.dropTarget(false);
    FilePlatform.dropTarget(false);
    await Future<void>.delayed(Duration.zero);
    expect(asked.last.arguments, {'on': false}, reason: 'never fewer than none');
  }, skip: mac);

  // Windows' own app packages, and the files that send Windows' App Installer or ClickOnce to fetch and install one,
  // install and run a program as .msi does, which is on the list; malware has been sent as each (Microsoft turned off
  // the ms-appinstaller link for that, 2023-12). A space's member could add one named "Invoice.msix".
  test('a Windows app package, or a file that has Windows fetch and install one, is a program too', () {
    for (final name in ['Invoice.msix', 'app.MSIXBUNDLE', 'tool.appx', 'tool.appxbundle', 'get.appinstaller', 'setup.application']) {
      expect(FilePlatform.runsCode(name), isTrue, reason: name);
    }
  });

  // Not opened here to see: were the list wrong, a test that opened one would run it on the computer running the tests.
  test('a file that runs something when opened is never opened from here, whatever case its ending is in', () {
    for (final name in ['Setup.EXE', 'invoice.pdf.app', 'run.sh', 'Installer.pkg', 'x.APK', 'link.webloc', 'tool.ps1']) {
      expect(FilePlatform.runsCode(name), isTrue, reason: name);
    }
    for (final name in ['photo.jpg', 'minutes.pdf', 'Makefile', 'archive.tar.gz', 'apps', 'notes.md']) {
      expect(FilePlatform.runsCode(name), isFalse, reason: name);
    }
  });
}
