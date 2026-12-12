import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/platform.dart';
import 'package:ghost_messaging/files/file_sink.dart';
import 'package:ghost_messaging/files/file_stream.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/files/media_inside.dart';
import 'package:ghost_messaging/files/video_frame.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/file_seal.dart';
import 'package:ghost_messaging/ui/video_engine.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_video.dart';
import 'support/media_tricks.dart';

/// A platform's player that counts what it is given.
class _Given extends FakeVideoPlayer {
  final given = <String?>[];
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) {
    given.add(options.dataSource.uri);
    return super.createWithOptions(options);
  }

  @override
  Future<int?> create(DataSource dataSource) {
    given.add(dataSource.uri);
    return super.create(dataSource);
  }
}

/// [data], served as a file of a Files space is while it comes down.
FileStream _served(Directory dir, String name, Uint8List data, {String mime = 'video/mp4'}) {
  final key = NetCrypto.randomBytes(32), prefix = NetCrypto.randomBytes(8);
  final id = NetCrypto.hex(NetCrypto.randomBytes(16));
  final sealed = FileSeal.sealRun(SealRun(key: key, prefix: prefix, fileId: id, size: data.length, first: 0, plain: data));
  return FileStream(
    file: SpaceFile(id: id, name: name, size: data.length, mime: mime, sha: NetCrypto.hex(NetCrypto.sha256(data)), key: key, prefix: prefix, by: 'x', byName: 'x', at: 0),
    cacheDir: Directory('${dir.path}/cache'),
    assembledPath: '${dir.path}/cache/$id/$name',
    readAhead: 0,
    runChunks: 1,
    read: (a, z) async => Stream.value(Uint8List.sublistView(sealed, a, z + 1)),
  );
}

/// What a file is inside that begins with [first] and has [then] at [at], too far on to make here.
Future<MediaInside> _far(List<int> first, int at, List<int> then) => mediaInside((from, most) async {
      List<int> part(List<int> of, int a, int z) => a >= of.length || z <= 0 ? const [] : of.sublist(a < 0 ? 0 : a, z > of.length ? of.length : z);
      if (from >= at + then.length) return const [];
      // Noughts between the two.
      if (from + most <= at) return [...part(first, from, from + most), ...Uint8List(most - part(first, from, from + most).length)];
      return from >= at ? part(then, from - at, from - at + most) : [...Uint8List(at - from), ...part(then, 0, from + most - at)];
    });

/// A file somebody sent is given to a player only where it is a video or a sound inside (lib/files/media_inside.dart,
/// 2026-12-12). What the real player does with them is in media_player_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String nowhere(String name) => 'http://127.0.0.1:9/$name';
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('media-inside'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('inside', () {
    test('a true file of each kind is played', () async {
      for (final name in trueMedia) {
        final inside = await mediaInBytes(mediaFixture(name));
        expect(inside, name.endsWith('.mkv') || name.endsWith('.webm') ? MediaInside.matroska : MediaInside.media, reason: name);
        expect(await mediaAt('test/fixtures/media/$name'), inside, reason: '$name, from the disk');
      }
    });

    test('so is one known by its first bytes alone', () async {
      Uint8List of(List<int> start) => Uint8List.fromList([...start, ...List.generate(64, (i) => i)]);
      for (final start in [
        'RIFF\x24\x00\x00\x00WAVEfmt ', 'RF64\xff\xff\xff\xffWAVEds64', 'FORM\x00\x00\x3e\xa8AIFF', 'fLaC\x00', 'OggS\x00', 'caff\x00\x01', '.snd\x00', 'wvpk\x00', '#!AMR\n\x3c', '#!AMR-WB\n\x04', 'GIF89a\x01\x00', '\x00\x00\x01\xba', '\x0b\x77', 'GIF89a \n\x00\x01', //
      ]) {
        expect(await mediaInBytes(of(start.codeUnits)), MediaInside.media, reason: start);
      }
      expect(await mediaInBytes(dtsSound()), MediaInside.media);
      // A camera's stream: each packet four bytes further on.
      final camera = Uint8List(192 * 4);
      for (var i = 4; i < camera.length; i += 192) {
        camera[i] = 0x47;
      }
      expect(await mediaInBytes(camera), MediaInside.media);
    });

    test('a song with a big cover in its tag, with room after it, or cut from a longer one', () async {
      final song = mediaFixture('bare.mp3');
      expect(await mediaInBytes(Uint8List.fromList([...id3Tag(400000), ...song])), MediaInside.media);
      expect(await mediaInBytes(Uint8List.fromList([...id3Tag(), ...Uint8List(5000), ...song])), MediaInside.media);
      expect(await mediaInBytes(song.sublist(50)), MediaInside.media, reason: 'from the middle of a frame');
    });

    test('a song with room before it and no tag', () async {
      for (final room in [20, 3000, 4090, 9000]) {
        expect(await mediaInBytes(Uint8List.fromList([...Uint8List(room), ...mediaFixture('bare.mp3')])), MediaInside.media, reason: '$room');
      }
    });

    test('a film too long to make here, whose length reads as words', () async {
      // Its pictures first, 630 MB of them by the length it says, then its header.
      final first = [0x25, 0x65, 0x43, 0x21, ...'mdatpicture\n'.codeUnits, ...Uint8List(5000)];
      expect(await _far(first, 0x25654321, mediaBox('moov', [mediaBox('mvhd', [Uint8List(100)])])), MediaInside.media);
    });

    test('a film that leads elsewhere is found behind anything', () async {
      final song = mediaFixture('bare.mp3'), film = choiceAfter(const [], nowhere('far'));
      // What begins other kinds reads as a box too, as long as its mark: 1.2 GB for a song's tag, 440 MB for an MKV.
      for (final (name, first) in [('a tag', [...id3Tag(20), ...song]), ('an MKV', [0x1a, 0x45, 0xdf, 0xa3, ...Uint8List(40)]), ('a WAV', [...'RIFF\x24\x00\x00\x00WAVEfmt '.codeUnits, ...Uint8List(40)])]) {
        final at = ByteData.sublistView(Uint8List.fromList(first)).getUint32(0);
        expect(await _far(first, at, film), MediaInside.elsewhere, reason: name);
        expect(await _far(first, at, Uint8List(50)), name == 'an MKV' ? MediaInside.matroska : MediaInside.media, reason: '$name, and no film after it');
      }
      // More boxes before it than are looked at, and one whose length can't be: not played.
      for (final before in [
        [for (var i = 0; i < 70; i++) mediaBox('junk', [if (i == 0) song])],
        [[0, 0, 0, 4, ...'junk'.codeUnits], song],
      ]) {
        expect(await mediaInBytes(choiceAfter(before, nowhere('many'))), MediaInside.unknown, reason: '${before.length}');
      }
    });

    test('a header with a box whose length makes no sense is not read past, so not played', () async {
      Uint8List film(List<int> box) => Uint8List.fromList([...mediaBox('ftyp', ['isom'.codeUnits, Uint8List(4)]), ...mediaBox('moov', [mediaBox('mvhd', [Uint8List(100)]), box, mediaBox('rmra', [Uint8List(8)])])]);
      for (final length in [2, 7]) {
        expect(await mediaInBytes(film([0, 0, 0, length, ...'free'.codeUnits])), MediaInside.unknown, reason: '$length');
      }
      expect(await mediaInBytes(film([0, 0, 0, 1, ...'free'.codeUnits, 0xff, 0, 0, 0, 0, 0, 0, 0])), MediaInside.unknown, reason: 'longer than any file');
      expect(await mediaInBytes(film([0, 0, 0, 1, ...'free'.codeUnits, 0, 0, 0, 0, 0, 0, 0, 4])), MediaInside.unknown, reason: 'shorter than itself');
      // Noughts at the end of one are ordinary.
      expect(await mediaInBytes(Uint8List.fromList([...mediaBox('ftyp', [Uint8List(8)]), ...mediaBox('moov', [mediaBox('mvhd', [Uint8List(100)]), Uint8List(12)])])), MediaInside.media);
    });

    test('a film whose header comes last, or that says in words that its tracks are its own', () async {
      final film = mediaFixture('true.mp4');
      final text = String.fromCharCodes(film);
      expect(text.indexOf('moov'), greaterThan(text.indexOf('mdat')), reason: 'this one\'s does');
      expect(await mediaInBytes(film), MediaInside.media);
      // An odd program's: not marked as in the file, and no other place named.
      final odd = Uint8List.fromList(film);
      final mark = text.indexOf('url ') + 7;
      expect(odd[mark], 1);
      odd[mark] = 0;
      expect(await mediaInBytes(odd), MediaInside.media);
    });

    test('one that leads to another file or an address is not, whatever it is named', () async {
      for (final MapEntry(key: name, value: bytes) in leadingElsewhere(nowhere).entries) {
        expect(await mediaInBytes(bytes), MediaInside.elsewhere, reason: name);
      }
    });

    test('nor is one with nothing known in it', () async {
      expect(await mediaInBytes(Uint8List(0)), MediaInside.unknown);
      expect(await mediaInBytes(Uint8List(5000)), MediaInside.unknown);
      expect(await mediaInBytes(Uint8List.fromList('MZ\x90\x00\x03\x00\x00\x00'.codeUnits)), MediaInside.unknown);
      // A film cut off before its header, and one whose boxes go round for ever.
      expect(await mediaInBytes(mediaFixture('true.mp4').sublist(0, 600)), MediaInside.unknown);
      expect(await mediaInBytes(Uint8List.fromList([0, 0, 0, 1, ...'free'.codeUnits, 0, 0, 0, 0, 0, 0, 0, 0])), MediaInside.unknown);
      // A tag said to be longer than the file.
      expect(await mediaInBytes(id3Tag(1 << 20).sublist(0, 2000)), MediaInside.unknown);
    });

    test('a header that is nothing but boxes is given up on, not read for ever', () async {
      var boxes = mediaBox('dinf', []);
      for (var i = 0; i < 15; i++) {
        boxes = mediaBox('trak', [boxes, boxes]);
      }
      expect(await mediaInBytes(Uint8List.fromList([...mediaBox('ftyp', [Uint8List(8)]), ...mediaBox('moov', [boxes])])), MediaInside.elsewhere);
    });
  });

  group('what is given to a player', () {
    late _Given player;
    setUp(() => VideoPlayerPlatform.instance = player = _Given());

    test('an iPhone\'s is given a true film, and never one that leads elsewhere', () async {
      final engine = VideoPlayerEngine();
      await engine.open('test/fixtures/media/true.mp4');
      expect(player.given, hasLength(1));
      expect(engine.value.error, isNull);
      await engine.release();
      player.given.clear();
      for (final MapEntry(key: name, value: bytes) in leadingElsewhere(nowhere).entries) {
        final file = File('${dir.path}/$name')..writeAsBytesSync(bytes);
        final refused = VideoPlayerEngine();
        await refused.open(file.path);
        expect(refused.value.error, NotPlayable.leads, reason: name);
        expect(refused.value.ready, isFalse);
        await refused.release();
      }
      expect(player.given, isEmpty);
    });

    test('so it is of one played as it comes down, which is looked into first', () async {
      // The test's own stand-in for http answers everything with 400.
      await HttpOverrides.runZoned(() async {
        final film = _served(dir, 'film.mp4', mediaFixture('true.mp4'));
        final engine = VideoPlayerEngine();
        await engine.open(await film.open());
        expect(engine.value.error, isNull);
        expect(player.given, hasLength(1));
        await engine.release();
        film.close();
        player.given.clear();
        for (final MapEntry(key: name, value: bytes) in leadingElsewhere(nowhere).entries) {
          final s = _served(dir, name, bytes);
          final refused = VideoPlayerEngine();
          await refused.open(await s.open());
          expect(refused.value.error, NotPlayable.leads, reason: name);
          await refused.release();
          s.close();
        }
        expect(player.given, isEmpty);
      }, createHttpClient: (context) => _real.createHttpClient(context));
    });

    test('a long film is looked into with its first piece and its header\'s alone', () async {
      await HttpOverrides.runZoned(() async {
        // Its pictures a few megabytes, its header after them.
        final film = mediaFixture('true.mp4'), at = String.fromCharCodes(film).indexOf('moov') - 4;
        final s = _served(dir, 'long.mp4', Uint8List.fromList([...film.sublist(0, at), ...mediaBox('free', [Uint8List(6 << 20)]), ...film.sublist(at)]));
        expect(await mediaAt(await s.open()), MediaInside.media);
        expect(s.fetches, lessThanOrEqualTo(3), reason: 'of ${FileSeal.chunks(s.file.size)} pieces');
        s.close();
      }, createHttpClient: (context) => _real.createHttpClient(context));
    });

    test('no preview is made of one that leads elsewhere', () async {
      final asked = <String>[];
      final bin = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final channel in const ['ghost_messaging/sms', 'ghost_desktop/system']) {
        bin.setMockMethodCallHandler(MethodChannel(channel), (call) async {
          asked.add(call.method);
          return call.method == 'videoFrame' ? Uint8List(1) : {'millis': 1};
        });
        addTearDown(() => bin.setMockMethodCallHandler(MethodChannel(channel), null));
      }
      for (final MapEntry(key: name, value: bytes) in leadingElsewhere(nowhere).entries) {
        final file = File('${dir.path}/$name')..writeAsBytesSync(bytes);
        expect(await videoFrame(file.path), isNull, reason: name);
        expect(await mediaKitFrame(file.path), isNull, reason: '$name, by libmpv');
        expect(await MacPlatform.videoPreview(1, bytes, 'mp4'), isNull, reason: '$name, of a text');
      }
      expect(asked, isEmpty);
      await MacPlatform.videoPreview(1, mediaFixture('true.mp4'), 'mp4');
      expect(asked, ['videoPreview']);
    });
  });

  test('a file is never said to be a playlist, which an iPhone\'s player goes by', () async {
    for (final m in ['audio/mpegurl', 'audio/x-mpegurl', 'video/vnd.mpegurl', 'application/vnd.apple.mpegurl', 'application/dash+xml', 'audio/x-scpls', 'video/x-ms-asx', 'video/x-ms-wvx', 'audio/x-ms-wax', 'audio/x-pn-realaudio', 'AUDIO/MPEGURL']) {
      expect(heldType(m), 'application/octet-stream', reason: m);
    }
    for (final m in ['video/mp4', 'video/x-matroska', 'video/x-ms-wmv', 'audio/x-ms-wma', 'audio/mpeg', 'audio/ogg', 'video/quicktime']) {
      expect(heldType(m), m);
    }
    await HttpOverrides.runZoned(() async {
      final s = _served(dir, 'a.mp4', mediaFixture('true.mp4'), mime: 'application/vnd.apple.mpegurl');
      final client = HttpClient();
      final answer = await (await client.getUrl(Uri.parse(await s.open()))).close();
      await answer.drain<void>();
      expect(answer.headers.contentType?.mimeType, 'application/octet-stream');
      client.close(force: true);
      s.close();
    }, createHttpClient: (context) => _real.createHttpClient(context));
  });

  test('a part of a file held in a browser\'s tab is read as one on the disk is', () async {
    final sink = HeldFiles.sink()..add(Uint8List.fromList([1, 2, 3, 4, 5]));
    final url = sink.finish('video/mp4');
    expect(await HeldFiles.part(url, 1, 3), [2, 3, 4]);
    expect(await HeldFiles.part(url, 4, 9), [5]);
    expect(await HeldFiles.part(url, 9, 9), isEmpty);
    HeldFiles.release(url);
    expect(await HeldFiles.part(url, 0, 1), isNull);
  });

  test('every player of media_kit\'s is made and opened in held_player.dart', () {
    final made = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final text = f.readAsStringSync();
      if (!text.contains('package:media_kit/')) continue;
      if (RegExp(r'mk\.(Player|Media|Playlist)\(').hasMatch(text)) made.add(f.path.replaceAll(r'\', '/'));
    }
    expect(made, ['lib/files/held_player.dart']);
    // And the platform's own, by the engine that looks first and by a recording's own voices.
    final own = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && RegExp(r'VideoPlayerController\.\w+\(').hasMatch(f.readAsStringSync())) f.path.replaceAll(r'\', '/'),
    ]..sort();
    expect(own, ['lib/ui/video_engine.dart', 'lib/voice/recording_playback.dart']);
  });
}

/// Http as it is, for the app's own address on this computer.
final _real = _RealHttp();

class _RealHttp extends HttpOverrides {}
