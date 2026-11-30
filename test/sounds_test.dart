import 'dart:io';

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/sounds.dart';

/// The interface sounds (lib/sounds.dart): the Satellite HUD set Matt picked (2026-11-30), one for each thing, a new
/// message and ringing at full loudness and everything else at a third unless changed.
Uint8List _wav(List<int> samples) {
  final data = ByteData(44 + samples.length * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 44100, Endian.little);
  data.setUint32(28, 88200, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final played = <MethodCall>[];
  setUp(() {
    played.clear();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost/sound'), (call) async {
      played.add(call);
      return null;
    });
  });

  test('a sound is scaled to its loudness in its samples, and nothing else in the file changes', () {
    final wav = _wav([10000, -10000, 32767, -32768]);
    final third = Sounds.scaled(wav, 0.33);
    final d = ByteData.sublistView(third);
    expect([for (var i = 0; i < 4; i++) d.getInt16(44 + i * 2, Endian.little)], [3300, -3300, 10813, -10813]);
    expect(third.sublist(0, 44), wav.sublist(0, 44));
    expect(Sounds.scaled(wav, 1), same(wav));
  });

  test('every sound is in the app, and nothing that is not one of them', () async {
    for (final s in UiSound.values) {
      expect((await rootBundle.load('assets/sounds/${s.file}.wav')).lengthInBytes, greaterThan(1000), reason: s.file);
    }
    // Matt, 2026-11-30: "remove sounds that we don't have listed if they exist in the app".
    final files = {for (final f in Directory('assets/sounds').listSync()) f.uri.pathSegments.last};
    expect(files, {for (final s in UiSound.values) '${s.file}.wav'});
    expect(UiSound.values.length, 17);
  });

  test('a new message and ringing at full loudness, the rest at a third; off is silent', () async {
    final app = AppState();
    final s = Sounds.instance..start(app);
    expect((s.quiet, s.on), (33, true));
    s.play(UiSound.mute);
    s.play(UiSound.messageIn);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect([for (final c in played) (c.arguments as Map)['name']], ['mute', 'new-message']);
    final mute = await rootBundle.load('assets/sounds/mute.wav');
    expect((played.first.arguments as Map)['bytes'], isNot(mute.buffer.asUint8List()), reason: 'scaled down');
    final message = await rootBundle.load('assets/sounds/new-message.wav');
    expect((played.last.arguments as Map)['bytes'], message.buffer.asUint8List(), reason: 'as it is');

    played.clear();
    s.loop(UiSound.ringIn);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect([for (final c in played) (c.arguments as Map)['name']], ['incoming-call']);
    expect((played.last.arguments as Map)['loop'], isTrue);
    s.stopLoop(UiSound.ringIn);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(played.last.method, 'stop');

    played.clear();
    s.setOn(false);
    s.play(UiSound.notification);
    s.loop(UiSound.ringIn);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(played, isEmpty);
    s.setOn(true);
  });

  test('a notification on Android sounds as a new message does', () {
    expect(File('android/app/src/main/res/raw/notify_message_hud.ogg').lengthSync(), greaterThan(1000));
    expect(Directory('android/app/src/main/res/raw').listSync().map((f) => f.uri.pathSegments.last).where((n) => n.startsWith('notify_message')), ['notify_message_hud.ogg']);
  });
}
