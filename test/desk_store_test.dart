import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/link/link.dart';
import 'package:ghost_messaging/desktop/store.dart';

/// Where a computer keeps its pairing with the phone and its choices between runs (lib/desktop/store.dart): the
/// pairing's keys in the Keychain where it takes them, and in the file only where it doesn't; the file and the folder
/// the person's alone; what was written read back the same; the choices written once for a run of changes, the newest
/// kept. Losing a pairing here means pairing the phone again, and a key left readable is a pairing anyone could copy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const system = MethodChannel('ghost_desktop/system');
  late Directory dir;
  late Map<String, String> keychain;
  late bool keychainTakes;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('desk-store-');
    keychain = {};
    keychainTakes = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(system, (call) async {
      final a = (call.arguments as Map?)?.cast<String, Object?>() ?? const {};
      switch (call.method) {
        case 'keyRead':
          return keychain[a['account']];
        case 'keyWrite':
          if (!keychainTakes) return false;
          keychain['${a['account']}'] = '${a['value']}';
          return true;
        case 'keyDelete':
          return keychain.remove(a['account']) != null;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(system, null);
    dir.deleteSync(recursive: true);
  });

  final key = Uint8List.fromList(List.generate(32, (i) => i));
  final link = Uint8List.fromList(List.generate(32, (i) => 255 - i));
  PairedPhone phone({Uint8List? withLink}) => PairedPhone(
        id: 'pair-1',
        name: 'Pixel 9',
        key: key,
        mode: 'both',
        relay: 'wss://relay.example/ws',
        since: DateTime.fromMillisecondsSinceEpoch(1765400000000),
        host: '192.168.1.20',
        port: 8765,
        link: withLink,
      );

  Map<String, Object?> file() => jsonDecode(File('${dir.path}/pairing.json').readAsStringSync()) as Map<String, Object?>;

  test('kept in the Keychain, the keys are nowhere in the file, and the pairing reads back whole', () async {
    final s = DeskStore(dir);
    await s.save(phone(withLink: link));
    expect(file().containsKey('key'), isFalse);
    expect(file().containsKey('link'), isFalse);
    expect(file()['linked'], isTrue);
    expect(keychain, {'pairing-key': base64.encode(key), 'pairing-link': base64.encode(link)});
    final back = (await DeskStore(dir).load())!;
    expect([back.id, back.name, back.mode, back.relay, back.since.millisecondsSinceEpoch, back.host, back.port], ['pair-1', 'Pixel 9', 'both', 'wss://relay.example/ws', 1765400000000, '192.168.1.20', 8765]);
    expect(back.key, key);
    expect(back.link, link);
  });

  test('where the Keychain won\'t take them, they are in the file, which only the person can read', () async {
    keychainTakes = false;
    final s = DeskStore(dir);
    await s.save(phone(withLink: link));
    expect(file()['key'], base64.encode(key));
    expect(file()['link'], base64.encode(link));
    expect(file().containsKey('linked'), isFalse);
    if (!Platform.isWindows) {
      expect(File('${dir.path}/pairing.json').statSync().mode & 0x1ff, 0x180, reason: 'rw------- (600)');
      expect(dir.statSync().mode & 0x1ff, 0x1c0, reason: 'rwx------ (700)');
    }
    final back = (await DeskStore(dir).load())!;
    expect(back.key, key);
    expect(back.link, link);
    // A build with no Keychain at all reads its own file the same.
    expect((await DeskStore(dir, keychain: false).load())!.key, key);
  });

  test('a pairing with no link key yet has none read back; a key the Keychain lost is no pairing', () async {
    final s = DeskStore(dir);
    await s.save(phone());
    expect(file().containsKey('linked'), isFalse);
    expect((await s.load())!.link, isNull);
    keychain.clear();
    expect(await s.load(), isNull, reason: 'paired again, rather than a pairing with no key');
  });

  test('nothing kept, or a file that isn\'t a pairing, is no pairing', () async {
    expect(await DeskStore(dir).load(), isNull);
    File('${dir.path}/pairing.json').writeAsStringSync('{not json');
    expect(await DeskStore(dir).load(), isNull);
  });

  test('forgetting the phone takes the keys out of the Keychain and deletes the file', () async {
    final s = DeskStore(dir);
    await s.save(phone(withLink: link));
    await s.clear();
    expect(keychain, isEmpty);
    expect(File('${dir.path}/pairing.json').existsSync(), isFalse);
    expect(await s.load(), isNull);
    await s.clear();
  });

  test('two saves at once are written one after the other: the later is what is kept, and no part file is left', () async {
    final s = DeskStore(dir, keychain: false);
    final a = phone()..name = 'First';
    final b = phone()..name = 'Second';
    await Future.wait([s.save(a), s.save(b)]);
    expect((await s.load())!.name, 'Second');
    expect(dir.listSync().map((e) => e.path.split('/').last).where((n) => n.endsWith('.tmp')), isEmpty);
  });

  test('choices changed together are one write of the newest, read as they will be before it is written', () async {
    final s = DeskStore(dir);
    expect(await s.prefs(), isEmpty);
    final first = s.savePrefs({'theme': 'dark'});
    final second = s.savePrefs({'theme': 'light', 'relay': 'wss://r'});
    expect(identical(first, second), isTrue, reason: 'one write for both');
    expect(await s.prefs(), {'theme': 'light', 'relay': 'wss://r'});
    expect(File('${dir.path}/prefs.json').existsSync(), isFalse, reason: 'not written yet');
    await second;
    expect(jsonDecode(File('${dir.path}/prefs.json').readAsStringSync()), {'theme': 'light', 'relay': 'wss://r'});
    expect(await DeskStore(dir).prefs(), {'theme': 'light', 'relay': 'wss://r'});
    File('${dir.path}/prefs.json').writeAsStringSync('[]');
    expect(await DeskStore(dir).prefs(), isEmpty, reason: 'a file that isn\'t choices is none');
  });

  test('the folder is closed to other accounts before anything is written in it', () async {
    if (Platform.isWindows) return;
    final fresh = Directory('${dir.path}/fresh');
    await DeskStore(fresh).closeFolder();
    expect(fresh.existsSync(), isTrue);
    expect(fresh.statSync().mode & 0x1ff, 0x1c0);
  });
}
