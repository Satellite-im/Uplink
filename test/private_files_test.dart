import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_lock/app_lock.dart';
import 'package:ghost_messaging/desktop/private_files.dart';
import 'package:ghost_messaging/desktop/store.dart';
import 'package:ghost_messaging/standalone/store_files.dart';

/// Secrets on a computer whose Keychain doesn't hold them (Linux, Windows, a build signed for one Mac alone): written so
/// that only this account can read them, in a folder closed to every other (lib/desktop/private_files.dart; the Stage 1
/// security baseline, 2026-12-01).
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ghost-private'));
  tearDown(() => dir.deleteSync(recursive: true));

  int mode(String path) => FileStat.statSync(path).mode & 0x1ff;

  test('a secret is written 0600, over one that was open, with nothing left beside it', () {
    final f = File('${dir.path}/identity.key')..writeAsStringSync('old');
    Process.runSync('/bin/chmod', ['644', f.path]);
    expect(mode(f.path), 0x1a4);
    PrivateFiles.writeSync(f, 'ab' * 32);
    expect(f.readAsStringSync(), 'ab' * 32);
    expect(mode(f.path), 0x180, reason: 'rw------- for this account alone');
    expect(File('${f.path}.new').existsSync(), isFalse);
    PrivateFiles.writeSync(File('${dir.path}/fresh.key'), 'x');
    expect(mode('${dir.path}/fresh.key'), 0x180);
  });

  test('the app\'s folder is closed as the app opens, a first run\'s made for it', () async {
    final folder = Directory('${dir.path}/Library/Application Support/Ghost Messaging');
    await DeskStore(folder, keychain: false).closeFolder();
    expect(folder.existsSync(), isTrue);
    expect(mode(folder.path), 0x1c0, reason: 'rwx------');
  });

  test('a computer of its own keeps its identity, its secrets and its lock that way', () async {
    final files = StandaloneFiles(Directory('${dir.path}/standalone'), keychain: false);
    await files.open();
    await files.writeIdentity('cd' * 32);
    await files.writeIdentity('ef' * 32, imported: true);
    await files.writeSecret('account_words', 'one two three');
    expect(await files.readIdentity(), 'ef' * 32);
    expect(await files.readSecret('account_words'), 'one two three');
    expect(mode('${dir.path}/standalone/identity.key'), 0x180);
    expect(mode('${dir.path}/standalone/secret-account_words.key'), 0x180);
    // A write cut short is the person's too: wiped with the rest.
    File('${dir.path}/standalone/identity.key.new').writeAsStringSync('ab' * 32);
    await files.wipe();
    expect(Directory('${dir.path}/standalone').listSync(), isEmpty);

    final lock = FolderLockStore(dir, keychain: false);
    await lock.write('{"pin":"…"}');
    expect(await lock.read(), '{"pin":"…"}');
    expect(mode('${dir.path}/app-lock.json'), 0x180);
  });
}
