import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/link/link.dart' show Peer;
import 'package:ghost_messaging/desktop/linux_voice.dart' show linuxVoiceBytesPerSecond, wavFile;
import 'package:ghost_messaging/desktop/platform.dart';
import 'package:ghost_messaging/platform_info.dart';
import 'package:image/image.dart' as img;

/// What a computer's app asks of the system it runs on (lib/desktop/platform.dart), over the `ghost_desktop/system`
/// channel that macos/Runner/DeskChannels.swift and windows/runner answer: that each ask is quiet where the system
/// has no such thing (an older build, Linux), what the native side tells back reaches whoever listens, a copied
/// picture Windows hands over as a BMP is made a PNG a phone can send, and the phones Bonjour finds are the ones that
/// can be dialled. The native halves themselves can't run here; their channel is stood in for.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const system = MethodChannel('ghost_desktop/system');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final asked = <MethodCall>[];

  /// The native side answering each call by [answer]; null takes the channel away, as a build without it is.
  void native(Object? Function(MethodCall call)? answer) {
    asked.clear();
    messenger.setMockMethodCallHandler(system, answer == null ? null : (call) async {
      asked.add(call);
      return answer(call);
    });
  }

  /// The native side telling the app [method] with [args], as DeskChannels.swift's invokeMethod does.
  Future<void> tells(String method, Object? args) async {
    await messenger.handlePlatformMessage(system.name, const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)), (_) {});
  }

  tearDown(() => native(null));

  group('quiet where the system has none', () {
    test('a build whose native side has no such call answers nothing, false or empty, and never throws', () async {
      native(null);
      expect(await MacPlatform.notice('k', title: 't', body: 'b'), isFalse);
      expect(await MacPlatform.keyRead('account'), isNull);
      expect(await MacPlatform.keyWrite('account', 'v'), isFalse);
      expect(await MacPlatform.pasteImage(), isNull);
      expect(await MacPlatform.pushRegister((_, _) {}), isFalse);
      expect(await MacPlatform.videoPreview(1, Uint8List(4), 'mp4'), isNull);
      expect(await MacPlatform.voiceLevel(), isEmpty);
      expect(await MacPlatform.voiceStop(), isNull);
      // Nothing to wait for, and nothing thrown.
      await MacPlatform.setBadge(3);
      await MacPlatform.noticeClear('k');
      await MacPlatform.emoji();
      await MacPlatform.voiceCancel();
      await MacPlatform.keyDelete('account');
    });

    test('with no recorder or player in this copy, a voice message says so in words', () async {
      if (PlatformInfo.isLinux || PlatformInfo.isWindows) return; // Those record and play in Dart (lib/desktop/linux_voice.dart, desk_player.dart).
      native(null);
      expect(await MacPlatform.voiceStart(1000), {'ok': false, 'error': 'This copy of the app has no recorder'});
      expect(await MacPlatform.voicePlay(1, Uint8List.fromList([1, 2, 3, 4])), 'this copy of the app has no player');
    });

    test('a refusal from the native side is as quiet as no native side', () async {
      native((_) => throw PlatformException(code: 'denied'));
      expect(await MacPlatform.keyRead('account'), isNull);
      expect(await MacPlatform.notice('k', title: 't', body: 'b'), isFalse);
      expect(await MacPlatform.noticesReady((_) {}), isNull);
    });
  });

  group('asked and answered', () {
    test('a notification is shown under its key, and taken away by it', () async {
      native((c) => c.method == 'notice');
      expect(await MacPlatform.notice('chat:4', title: 'Maya', body: 'Still on for 7?'), isTrue);
      expect(asked.single.arguments, {'key': 'chat:4', 'title': 'Maya', 'body': 'Still on for 7?'});
      await MacPlatform.noticeClear('chat:4');
      expect(asked.last.arguments, {'key': 'chat:4'});
    });

    test('the Keychain keeps under an account, and reads it back', () async {
      final kept = <String, String>{};
      native((c) {
        final a = c.arguments as Map;
        return switch (c.method) {
          'keyWrite' => (kept[a['account'] as String] = a['value'] as String).isNotEmpty,
          'keyRead' => kept[a['account']],
          'keyDelete' => kept.remove(a['account']) != null,
          _ => null,
        };
      });
      expect(await MacPlatform.keyWrite('identity', 'secret'), isTrue);
      expect(await MacPlatform.keyRead('identity'), 'secret');
      await MacPlatform.keyDelete('identity');
      expect(await MacPlatform.keyRead('identity'), isNull);
    });

    test('the computer\'s name as the system says it, trimmed; its host name, tidied, where it says none', () async {
      native((_) => '  Matt\'s MacBook Pro \n');
      expect(await MacPlatform.computerName(), 'Matt\'s MacBook Pro');
      native((_) => '   ');
      final fallback = await MacPlatform.computerName();
      expect(fallback, PlatformInfo.localHostname.replaceAll(RegExp(r'\.local\.?$'), '').replaceAll('-', ' '));
      expect(fallback, isNot(contains('-')));
      expect(fallback, isNot(endsWith('.local')));
    });

    test('pictures chosen in the system\'s panel, at most as many as asked', () async {
      if (PlatformInfo.isLinux) return; // The desktop's own chooser there (lib/desktop/linux_dialogs.dart).
      native((_) => ['/a.png', '/b.jpg']);
      expect(await MacPlatform.pickPictures(most: 2), ['/a.png', '/b.jpg']);
      expect(asked.single.arguments, {'most': 2});
      native((_) => null);
      expect(await MacPlatform.pickPictures(), isEmpty, reason: 'the panel put away');
    });
  });

  group('a picture pasted', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('desk-paste-'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('a BMP, as Windows hands a copied picture over, is made a PNG beside it, the same picture', () async {
      final picture = img.Image(width: 7, height: 5, numChannels: 3);
      for (var y = 0; y < 5; y++) {
        for (var x = 0; x < 7; x++) {
          picture.setPixelRgb(x, y, x * 30, y * 50, 200);
        }
      }
      final bmp = File('${dir.path}/clip.BMP')..writeAsBytesSync(img.encodeBmp(picture));
      native((_) => bmp.path);
      final path = await MacPlatform.pasteImage();
      expect(path, '${dir.path}/clip.png');
      final png = File(path!).readAsBytesSync();
      expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], reason: 'a PNG\'s signature');
      final back = img.decodePng(png)!;
      expect((back.width, back.height), (7, 5));
      final p = back.getPixel(6, 4);
      expect([p.r, p.g, p.b], [180, 200, 200]);
    });

    test('a PNG or a file is handed on as it is; a BMP that isn\'t one is no picture', () async {
      native((_) => '${dir.path}/copied.png');
      expect(await MacPlatform.pasteImage(), '${dir.path}/copied.png');
      native((_) => null);
      expect(await MacPlatform.pasteImage(), isNull);
      final broken = File('${dir.path}/broken.bmp')..writeAsBytesSync([1, 2, 3, 4]);
      native((_) => broken.path);
      expect(await MacPlatform.pasteImage(), isNull);
    });
  });

  group('told by the native side', () {
    test('a notification pressed reaches whoever listens, and the one that opened the app is said at once', () async {
      native((c) => c.method == 'noticesReady' ? 'chat:9' : null);
      final pressed = <String>[];
      expect(await MacPlatform.noticesReady(pressed.add), 'chat:9');
      await tells('noticeOpened', {'key': 'chat:4'});
      await tells('noticeOpened', {'key': 7}); // Not a key: nothing.
      expect(pressed, ['chat:4']);
    });

    test('an iPhone\'s push token comes when iOS gives it, sandboxed unless said otherwise', () async {
      native((c) => c.method == 'pushRegister');
      final tokens = <(String?, bool)>[];
      expect(await MacPlatform.pushRegister((t, sandbox) => tokens.add((t, sandbox))), isTrue);
      await tells('pushToken', {'token': 'abc', 'sandbox': false});
      await tells('pushToken', {'token': null});
      expect(tokens, [('abc', false), (null, true)]);
    });

    test('where the sound playing has got to reaches the player', () async {
      native((_) => null);
      final heard = <Map>[];
      MacPlatform.listenToVoice(heard.add);
      await tells('voice', {'part': 3, 'position': 1200, 'playing': true});
      await tells('voice', 'not a map');
      expect(heard, [{'part': 3, 'position': 1200, 'playing': true}]);
    });
  });

  group('how long a sound runs', () {
    test('a WAV says so in its header, with nothing asked of the system', () async {
      native((_) => 999999);
      final wav = wavFile(Uint8List(linuxVoiceBytesPerSecond * 2));
      expect(await MacPlatform.voiceLength(wav), 2000);
      expect(asked, isEmpty);
    });

    test('anything else is asked of the Mac\'s own player, and nothing it can say is 0', () async {
      if (!PlatformInfo.isMacOS) return; // Windows and Linux read an .m4a themselves (lib/desktop/desk_voice.dart).
      native((_) => 4321);
      expect(await MacPlatform.voiceLength(Uint8List.fromList([0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70])), 4321);
      expect(asked.single.method, 'voiceLength');
      native(null);
      expect(await MacPlatform.voiceLength(Uint8List(8)), 0);
    });
  });

  group('phones Bonjour finds', () {
    const bonjour = EventChannel('ghost_desktop/bonjour');

    test('each address that can be dialled, IPv4 first; link-local IPv6 and no port left out', () async {
      native((_) => null);
      late MockStreamHandlerEventSink sink;
      messenger.setMockStreamHandler(bonjour, MockStreamHandler.inline(onListen: (_, s) => sink = s));
      addTearDown(() => messenger.setMockStreamHandler(bonjour, null));
      final finder = BonjourFinder();
      var changes = 0;
      finder.onChange = () => changes++;
      finder.start();
      await Future<void>.delayed(Duration.zero);
      expect(asked.map((c) => c.method), ['browse']);

      sink.success([
        {'port': 47811, 'addresses': ['fe80::1c2f', '2001:db8::5', '192.168.1.20']},
        {'port': 0, 'addresses': ['10.0.0.9']},
        {'port': 47812},
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(finder.current, [const Peer('192.168.1.20', 47811), const Peer('2001:db8::5', 47811)]);
      expect(changes, 1);

      sink.success(null);
      await Future<void>.delayed(Duration.zero);
      expect(finder.current, isEmpty, reason: 'none found any more');
      expect(changes, 2);

      finder.stop();
      await Future<void>.delayed(Duration.zero);
      expect(asked.last.method, 'stopBrowsing');
    });
  });

  test('only a web address with a host is handed to the system to open (which opener is test/link_opener_test.dart\'s)', () async {
    for (final bad in ['file:///etc/passwd', 'javascript:alert(1)', ' https://example.com', 'https://', 'not a link']) {
      expect(await MacPlatform.openLink(bad), isFalse, reason: bad);
    }
  });
}
