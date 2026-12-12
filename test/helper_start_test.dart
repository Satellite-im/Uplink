import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/inbox/helper_start.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/platform_info.dart';

/// Where a helper is found, and the key its session is sealed with (lib/inbox/helper_start.dart; the audit of the
/// bridges, 2026-12-11).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final secrets = <String, String>{};
  setUp(() {
    dir = Directory.systemTemp.createTempSync('helper_start');
    secrets.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      final a = (call.arguments as Map?) ?? const {};
      if (call.method == 'secretRead') return secrets[a['name']];
      if (call.method == 'secretKeep') secrets['${a['name']}'] = '${a['value']}';
      return null;
    });
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('where a helper is', () {
    final os = PlatformInfo.isWindows ? 'windows' : (PlatformInfo.isLinux ? 'linux' : 'mac');
    late String program, own, named, built;
    String touch(String path) => (File(path)..createSync(recursive: true)).path;
    setUp(() {
      program = '${dir.path}/App.app/Contents/MacOS/App';
      own = PlatformInfo.isMacOS ? '${dir.path}/App.app/Contents/MacOS/../Helpers/signal-sidecar' : '${dir.path}/App.app/Contents/MacOS/signal-sidecar';
      Directory('${dir.path}/App.app/Contents/MacOS').createSync(recursive: true);
      named = touch('${dir.path}/elsewhere/mine');
      built = touch('${dir.path}/cwd/build/signal-sidecar/$os/signal-sidecar');
    });
    String? place({required bool released}) =>
        helperPlace('signal-sidecar', env: 'GHOST_SIGNALSIDECAR', released: released, environment: {'GHOST_SIGNALSIDECAR': named}, program: program, folder: '${dir.path}/cwd');

    test('a released app runs its own and nothing else', () {
      expect(place(released: true), isNull, reason: 'neither the variable nor the folder it was started in');
      touch(own);
      expect(place(released: true), own);
    });
    test('a build of one\'s own looks where it is told, then beside it, then in the checkout', () {
      expect(place(released: false), named);
      File(named).deleteSync();
      expect(place(released: false), built);
      touch(own);
      expect(place(released: false), own);
    });
  }, skip: PlatformInfo.isWindows);

  group('the session\'s key', () {
    // The same bytes as the helpers' own test (uplink-bridges, seal_test.go): key 32 x 7, nonce 12 x 3.
    final vector = NetCrypto.unhex('75706c696e6b2d7365616c65642d310a0303030303030303030303035edcd76c314d30604062377e96a286a445da4c166265067de7187c8785');
    final seven = Uint8List.fromList(List.filled(32, 7));

    test('opens what a helper sealed, and nothing under another name or key', () {
      expect(HelperSeal.open(vector, name: 'session.json', key: seven), '{"token":"t"}');
      expect(HelperSeal.open(vector, name: 'sessions.json', key: seven), isNull);
      expect(HelperSeal.open(vector, name: 'session.json', key: Uint8List(32)), isNull);
      expect(HelperSeal.open(vector, name: 'session.json'), isNull);
      expect(HelperSeal.open(Uint8List.fromList(utf8.encode('{"a":1}')), name: 'session.json', key: seven), '{"a":1}', reason: 'one from before');
    });

    test('is made once for each network, and kept', () async {
      final a = await HelperSeal.keyFor('discord', dir.path);
      expect(a, hasLength(32));
      expect(await HelperSeal.keyFor('discord', dir.path), a);
      expect(await HelperSeal.keyFor('slack', dir.path), isNot(a));
      expect(secrets.keys, {'helper_seal_discord', 'helper_seal_slack'});
    });

    test('is not made anew over a session sealed with one that can\'t be read now', () async {
      File('${dir.path}/session.json').writeAsBytesSync(vector);
      expect(await HelperSeal.keyFor('discord', dir.path), isNull);
      expect(secrets, isEmpty);
    });

    test('reaches the helper on its input, never its arguments or its environment', () async {
      final sh = File('${dir.path}/helper')..writeAsStringSync('#!/bin/sh\nread line\necho "\$line"\necho "\$*"\nenv\n');
      Process.runSync('chmod', ['755', sh.path]);
      final p = await HelperSeal.start(sh.path, dir.path, key: seven);
      final said = await p.stdout.transform(utf8.decoder).transform(const LineSplitter()).toList();
      final key = base64Encode(seven);
      expect(jsonDecode(said.first), {'op': 'seal_key', 'key': key});
      expect(said.skip(1).join('\n'), allOf(contains('UPLINK_SEAL=stdin'), isNot(contains(key))));
    }, skip: PlatformInfo.isWindows);
  });

  test('signing out deletes what was brought down and the copies of what was sent', () async {
    File('${dir.path}/files/1.jpg').createSync(recursive: true);
    File('${dir.path}/chats.json').createSync();
    await forgetHelperFiles(dir.path);
    expect(Directory('${dir.path}/files').existsSync(), isFalse);
    expect(File('${dir.path}/chats.json').existsSync(), isTrue);
    await forgetHelperFiles(dir.path);
  });
}
