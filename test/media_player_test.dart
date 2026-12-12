// The real player, libmpv, given files that lead elsewhere (lib/files/held_player.dart, 2026-12-12): everything on this
// computer, the addresses in them its own. It runs where a libmpv is: in the Uplink installed on a Mac, or where LIBMPV
// says (a Linux computer's is found by its name). Nothing is heard: the player has no sound or picture out.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/desk_player.dart';
import 'package:ghost_messaging/files/held_player.dart';
import 'package:ghost_messaging/files/media_inside.dart';
import 'package:ghost_messaging/ui/video_engine.dart';
import 'package:ghost_messaging/voice/mpv_property.dart';
import 'package:media_kit/media_kit.dart' as mk;

import 'support/media_tricks.dart';

/// Where a libmpv is on this computer, or null.
String? _libmpv() {
  final said = Platform.environment['LIBMPV'];
  if (said != null) return said;
  if (Platform.isMacOS) {
    const frameworks = '/Applications/Uplink.app/Contents/Frameworks';
    if (!File('$frameworks/Mpv.framework/Mpv').existsSync()) return null;
    // What it is built on first, each once those it needs are there: they name each other by a place only the app has.
    final left = [for (final name in const ['Mbedcrypto', 'Mbedx509', 'Mbedtls', 'Xml2', 'Png16', 'Freetype', 'Fribidi', 'Harfbuzz', 'Dav1d', 'Uchardet', 'Avutil', 'Swresample', 'Swscale', 'Avcodec', 'Avformat', 'Ass', 'Avfilter', 'Mpv']) '$frameworks/$name.framework/Versions/A/$name'];
    for (var round = 0; round < 4 && left.isNotEmpty; round++) {
      left.removeWhere((path) {
        try {
          DynamicLibrary.open(path);
          return true;
        } catch (_) {
          return false;
        }
      });
    }
    return left.isEmpty ? '$frameworks/Mpv.framework/Versions/A/Mpv' : null;
  }
  for (final name in const ['libmpv.so.2', 'libmpv.so.1', 'libmpv.so']) {
    try {
      DynamicLibrary.open(name);
      return name;
    } catch (_) {}
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Http as it is: the test's own stand-in answers everything with 400.
  HttpOverrides.global = null;
  // What the engine's picture is drawn on, which a test has none of: it says it is there, and no more.
  const drawn = MethodChannel('com.alexmercerind/media_kit_video');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(drawn, (call) async {
    if (call.method == 'VideoOutputManager.Create') {
      final ready = MethodCall('VideoOutput.Resize', {
        'handle': int.parse((call.arguments as Map)['handle'] as String),
        'id': 1,
        'rect': {'left': 0, 'top': 0, 'width': 32, 'height': 32},
      });
      unawaited(messenger.handlePlatformMessage(drawn.name, drawn.codec.encodeMethodCall(ready), null));
    }
    return null;
  });
  final lib = _libmpv();
  final skip = lib == null ? 'no libmpv on this computer (LIBMPV=/path/to/it)' : null;

  late Directory dir;
  late HttpServer web;
  final asked = <String>[];
  final served = <String, Uint8List>{};
  String at(String name) => 'http://127.0.0.1:${web.port}/asked/$name';

  setUpAll(() {
    if (lib == null) return;
    mk.NativePlayer.test = true;
    mk.MediaKit.ensureInitialized(libmpv: lib);
  });

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('media-player');
    asked.clear();
    served.clear();
    // Serves what it is given, by parts; anything else asked of it is what a file led to.
    web = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    web.listen((r) async {
      try {
        final bytes = served[r.uri.pathSegments.last];
        if (r.uri.path.startsWith('/asked/') || bytes == null) {
          asked.add(r.uri.path);
          r.response.statusCode = HttpStatus.notFound;
        } else {
          final range = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(r.headers.value(HttpHeaders.rangeHeader) ?? '');
          final from = int.parse(range?[1] ?? '0'), to = (int.tryParse(range?[2] ?? '') ?? bytes.length - 1).clamp(0, bytes.length - 1);
          r.response.statusCode = from >= bytes.length ? 416 : (range == null ? 200 : 206);
          r.response.headers
            ..set(HttpHeaders.acceptRangesHeader, 'bytes')
            ..set(HttpHeaders.contentRangeHeader, 'bytes $from-$to/${bytes.length}');
          if (from < bytes.length) r.response.add(bytes.sublist(from, to + 1));
        }
        await r.response.close();
      } catch (_) {}
    });
  });

  tearDown(() async {
    await web.close(force: true);
    dir.deleteSync(recursive: true);
  });

  /// Plays with [open] and says how long it found the file to be (zero: it didn't play), with how many subtitles.
  Future<(Duration, int)> played(Future<void> Function(mk.Player player) open, {mk.Player Function()? make, bool untilAsked = false, Duration most = const Duration(milliseconds: 900)}) async {
    final player = (make ?? heldPlayer)();
    try {
      var length = Duration.zero;
      final sub = player.stream.duration.listen((d) => length = d > Duration.zero ? d : length);
      await open(player);
      final until = DateTime.now().add(untilAsked ? const Duration(seconds: 6) : most);
      while (DateTime.now().isBefore(until) && !(untilAsked && asked.isNotEmpty)) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      final subtitles = player.state.tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no').length;
      await sub.cancel();
      return (length, subtitles);
    } finally {
      await player.dispose();
    }
  }

  Future<void> raw(mk.Player p, String path) => p.open(mk.Media(path.startsWith('http') ? path : Uri.file(path).toString()), play: false);

  /// Each of [files] in a folder of its own, the first one's path.
  String put(String folder, Map<String, Uint8List> files) {
    final d = Directory('${dir.path}/$folder')..createSync();
    files.forEach((name, bytes) => File('${d.path}/$name').writeAsBytesSync(bytes));
    return '${d.path}/${files.keys.first}';
  }

  test('the player by itself asks for what a file leads to', () async {
    final tricks = leadingElsewhere(at);
    for (final name in ['hls.mp4', 'marked-hls.mp4', 'tagged-hls.mp3', 'm3u.mp4', 'pls.mp4', 'reference.wmv', 'shortcut.mp4', 'edits.mp4', 'dash.mp4', 'wide-hls.mp4', 'wide-m3u.mp4', 'wide-pls.mp4']) {
      asked.clear();
      await played((p) => raw(p, put(name, {name: tricks[name]!})), make: mk.Player.new, untilAsked: true);
      expect(asked, isNotEmpty, reason: '$name: this test sees nothing');
    }
    for (final MapEntry(:key, :value) in leadingBeside(at).entries) {
      asked.clear();
      await played((p) => raw(p, put(key, value)), make: mk.Player.new, untilAsked: true);
      expect(asked, isNotEmpty, reason: '$key: this test sees nothing');
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('the app\'s never does: the file is not given to it', () async {
    for (final MapEntry(key: name, value: bytes) in leadingElsewhere(at).entries) {
      served[name] = bytes;
      for (final path in [put(name, {name: bytes}), 'http://127.0.0.1:${web.port}/$name']) {
        await played((p) => expectLater(openHeld(p, path, play: false), throwsA(isA<NotPlayable>().having((e) => e.inside, 'inside', MediaInside.elsewhere)), reason: path), most: Duration.zero);
      }
    }
    expect(asked, isEmpty);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('and would not if it were', () async {
    for (final MapEntry(key: name, value: bytes) in leadingElsewhere(at).entries) {
      served[name] = bytes;
      for (final path in [put(name, {name: bytes}), 'http://127.0.0.1:${web.port}/$name']) {
        for (final taken in [MediaInside.media, MediaInside.matroska]) {
          await played((p) async {
            for (final s in heldTo(path, taken).entries) {
              await setMpvProperty(p, s.key, s.value);
            }
            await raw(p, path);
          }, most: const Duration(milliseconds: 500));
          expect(asked, isEmpty, reason: '$path as $taken');
        }
      }
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 4)));

  test('nor for what lies beside a true one, which plays', () async {
    for (final MapEntry(:key, :value) in leadingBeside(at).entries) {
      final (length, _) = await played((p) => openHeld(p, put(key, value), play: false), most: const Duration(seconds: 2));
      expect(length, greaterThan(Duration.zero), reason: key);
      expect(asked, isEmpty, reason: key);
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('true files play, from the disk and from an address', () async {
    final song = mediaFixture('bare.mp3');
    final files = {
      for (final name in trueMedia) name: mediaFixture(name),
      'sound.dts': dtsSound(),
      'room.mp3': Uint8List.fromList([...Uint8List(3000), ...song]),
      'much-room.mp3': Uint8List.fromList([...Uint8List(9000), ...song]),
    };
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      served[name] = bytes;
      for (final path in [put(name, {name: bytes}), 'http://127.0.0.1:${web.port}/$name']) {
        final (length, _) = await played((p) => openHeld(p, path, play: false));
        expect(length.inMilliseconds, inInclusiveRange(200, 1600), reason: path);
      }
    }
    expect(asked, isEmpty);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

  test('true subtitles beside a film are there', () async {
    final words = Uint8List.fromList('1\n00:00:00,000 --> 00:00:00,900\nHello\n'.codeUnits);
    for (final film in ['true.mp4', 'true.mkv']) {
      final path = put('with subtitles $film', {'film.${film.split('.').last}': mediaFixture(film), 'film.en.srt': words});
      final (length, subtitles) = await played((p) => openHeld(p, path, play: false));
      expect((length > Duration.zero, subtitles), (true, 1), reason: film);
    }
  }, skip: skip);

  test('the player keeps to what it is told', () async {
    final player = heldPlayer();
    final path = put('settings', {'film.mp4': mediaFixture('true.mp4')});
    await openHeld(player, path, play: false);
    final native = player.platform! as mk.NativePlayer;
    for (final MapEntry(:key, :value) in heldTo(path, MediaInside.media).entries) {
      final held = await native.getProperty(key);
      if (key == 'demuxer-lavf-o') {
        expect(held, allOf(contains('protocol_whitelist='), contains('format_whitelist='), contains('enable_drefs=0')));
        expect(held, isNot(contains('http')));
      } else {
        expect(held.replaceAll(',', ''), value, reason: key);
      }
    }
    await player.dispose();
  }, skip: skip);

  testWidgets('the video engine says why, and asks for nothing', (tester) async {
    await tester.runAsync(() async {
      /// Opened by the engine, with the frame drawn that its picture waits for.
      Future<VideoNow> open(String path) async {
        final engine = MediaKitEngine();
        final opening = engine.open(path);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        tester.binding.scheduleFrame();
        await tester.pump();
        await opening;
        final now = engine.value;
        await engine.release();
        engine.dispose();
        return now;
      }

      for (final MapEntry(key: name, value: bytes) in leadingElsewhere(at).entries) {
        final now = await open(put(name, {name: bytes}));
        expect((now.error, now.ready), (NotPlayable.leads, false), reason: name);
      }
      expect(asked, isEmpty);
      final now = await open(put('true', {'film.mp4': mediaFixture('true.mp4')}));
      expect((now.error, now.ready), (null, true));
      expect(now.duration.inMilliseconds, closeTo(1000, 200));
    });
  }, skip: skip != null, timeout: const Timeout(Duration(minutes: 1)));

  test('a voice message that leads elsewhere is not played', () async {
    for (final MapEntry(key: name, value: bytes) in leadingElsewhere(at).entries) {
      expect(await DeskPlayer.play(7, bytes), contains('can\'t play it'), reason: name);
    }
    expect(asked, isEmpty);
    expect(await DeskPlayer.play(7, mediaFixture('true.m4a')), isNull);
    await DeskPlayer.halt();
  }, skip: skip);
}
