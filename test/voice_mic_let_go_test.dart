import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:ghost_messaging/voice/rtc.dart';

/// Matt, 2026-12-04: "When I listen to spotify while in a voice call on uplink on mac and windows it makes the audio
/// quieter still it's also lower quality almost like it's sending over different channels". A Bluetooth headset plays
/// everything as a phone call while its microphone is open, and a Mac kept a call's microphone open while muted. Muted
/// for RtcMedia.micLetGoAfter, a Mac's microphone is let go of until unmuted (WebRTC's Mac sound told to mute by
/// starting again without it), never under push to talk, and not on Windows, whose WebRTC already stops recording when
/// muted. And WebRTC's sound is made before anything is told to it, so the first call after the app opens doesn't open
/// the microphone with Apple's voice processing, which turns other apps down, still allowed.

/// Stands in for flutter_webrtc's sound devices, writing down each thing asked of it in order.
class _Sound implements SoundDevices {
  _Sound(this.there);
  final List<MediaDeviceInfo> there;
  final asked = <String>[];
  final streams = <_Stream>[];

  @override
  Future<void> ready() async => asked.add('ready');

  @override
  Future<List<MediaDeviceInfo>> list() async {
    asked.add('list');
    return there;
  }

  @override
  Future<MediaStream> open(Map<String, dynamic> constraints) async {
    asked.add('open');
    final s = _Stream('mic-${streams.length}');
    streams.add(s);
    return s;
  }

  @override
  Future<void> selectInput(String id) async => asked.add('input:$id');

  @override
  Future<void> selectOutput(String id) async => asked.add('output:$id');

  @override
  Future<void> speakerphone(bool on) async => asked.add('speakerphone:$on');

  // Windows not saying which devices it uses for calls: the first listed (audio_devices_test.dart has the rest).
  @override
  Future<({String input, String output})> defaults() async => (input: '', output: '');
}

class _Track implements MediaStreamTrack {
  _Track(this.id);
  @override
  final String id;
  @override
  bool enabled = true;
  bool stopped = false;
  @override
  String get kind => 'audio';
  @override
  Future<void> stop() async => stopped = true;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Stream implements MediaStream {
  _Stream(this.name) : track = _Track('$name-track');
  final String name;
  final _Track track;
  @override
  String get id => name;
  @override
  List<MediaStreamTrack> getAudioTracks() => [track];
  @override
  List<MediaStreamTrack> getTracks() => [track];
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

MediaDeviceInfo _d(String kind, String id, String label) => MediaDeviceInfo(kind: kind, deviceId: id, label: label);

final _mac = [
  _d('audioinput', 'default', 'AirPods Pro'),
  _d('audioinput', 'BuiltInMicrophoneDevice', 'MacBook Air Microphone'),
  _d('audioinput', 'airpods-uid', 'AirPods Pro'),
  _d('audiooutput', 'default', 'AirPods Pro'),
  _d('audiooutput', 'airpods-uid', 'AirPods Pro'),
];

final _windows = [
  _d('audioinput', '{mic-1}', 'Headset (WH-1000XM5)'),
  _d('audiooutput', '{out-1}', 'Headphones (WH-1000XM5)'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late _Sound sound;
  late List<MicrophoneMuteMode> told;
  // Whether the call's microphone was already closed each time WebRTC's sound was told how to mute.
  late List<bool> closedWhenTold;

  setUp(() {
    sound = _Sound(_mac);
    told = [];
    closedWhenTold = [];
    RtcMedia.sound = sound;
    RtcMedia.platformForTest = 'macos';
    RtcMedia.muteMode = (mode) async {
      told.add(mode);
      closedWhenTold.add(sound.streams.isNotEmpty && sound.streams.last.track.stopped);
    };
    // What is told to the native processing and the ducking, in the same list as the devices, to see the order.
    for (final name in ['ghost/voicefx', 'ghost/ducking']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        sound.asked.add('$name:${call.method}');
        return null;
      });
    }
  });
  tearDown(() {
    for (final name in ['ghost/voicefx', 'ghost/ducking']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), null);
    }
    RtcMedia.sound = const SoundDevices();
    RtcMedia.platformForTest = null;
    RtcMedia.connect = null;
    RtcMedia.muteMode = Helper.setMicrophoneMuteMode;
  });

  /// A call's media, started, and stopped at the end of the test whatever happens in it.
  Future<RtcMedia> started({bool Function()? pushToTalk}) async {
    final m = pushToTalk == null ? RtcMedia(light: true) : RtcMedia(light: true, keepsMicMuted: pushToTalk);
    await m.start();
    addTearDown(m.stop);
    return m;
  }

  test('a Mac lets go of a microphone muted five seconds, and takes it back when unmuted', () async {
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(RtcMedia.micLetGoAfter - const Duration(milliseconds: 1));
    expect(told, isEmpty, reason: 'kept open until the five seconds are up');
    time.elapse(const Duration(milliseconds: 1));
    expect(told, [MicrophoneMuteMode.restartEngine]);
    expect(sound.streams.single.track.enabled, isFalse, reason: 'still muted in the call as ever');
    time.elapse(const Duration(minutes: 5));
    expect(told, [MicrophoneMuteMode.restartEngine], reason: 'told once');
    time.run((_) => m.muted = false);
    expect(told, [MicrophoneMuteMode.restartEngine, MicrophoneMuteMode.voiceProcessing]);
    expect(sound.streams.single.track.enabled, isTrue);
    await m.stop();
    expect(told, hasLength(2), reason: 'nothing left to tell as the call ends');
  });

  test('a quick mute and unmute leaves the microphone open', () async {
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 3));
    time.run((_) => m.muted = false);
    time.elapse(const Duration(seconds: 10));
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 4));
    time.run((_) => m.muted = false);
    time.elapse(const Duration(minutes: 1));
    expect(told, isEmpty);
  });

  test('muted again while waiting (deafened, say) does not start the wait over', () async {
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 3));
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 2));
    expect(told, [MicrophoneMuteMode.restartEngine], reason: 'five seconds from the first mute');
    time.run((_) => m.muted = true);
    time.elapse(const Duration(minutes: 1));
    expect(told, [MicrophoneMuteMode.restartEngine]);
  });

  test('under push to talk the microphone stays open, its key pressed too often to start the sound again each time', () async {
    var pushToTalk = true;
    final m = await started(pushToTalk: () => pushToTalk);
    final time = FakeAsync();
    for (var i = 0; i < 3; i++) {
      time.run((_) => m.muted = true);
      time.elapse(const Duration(minutes: 1));
      time.run((_) => m.muted = false);
      time.elapse(const Duration(seconds: 2));
    }
    // Switched on while a mute was waiting: not let go of either.
    pushToTalk = false;
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 2));
    pushToTalk = true;
    time.elapse(const Duration(minutes: 1));
    expect(told, isEmpty);
  });

  test('Windows is left as it is: its WebRTC already stops recording when muted', () async {
    RtcMedia.platformForTest = 'windows';
    sound = _Sound(_windows);
    RtcMedia.sound = sound;
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(const Duration(minutes: 1));
    time.run((_) => m.muted = false);
    expect(told, isEmpty);
  });

  test('a call ended while its microphone is let go of tells WebRTC back once the microphone is closed', () async {
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(RtcMedia.micLetGoAfter);
    expect(told, [MicrophoneMuteMode.restartEngine]);
    await m.stop();
    expect(told, [MicrophoneMuteMode.restartEngine, MicrophoneMuteMode.voiceProcessing]);
    expect(closedWhenTold.last, isTrue, reason: 'not opened again for the moment the call takes to end');

    // The next call starts with nothing left to tell.
    final next = await started();
    expect(told, hasLength(2));
    await next.stop();
  });

  test('a call ended while waiting to let go is not let go of afterwards', () async {
    final m = await started();
    final time = FakeAsync();
    time.run((_) => m.muted = true);
    time.elapse(const Duration(seconds: 2));
    await m.stop();
    time.elapse(const Duration(minutes: 1));
    expect(told, isEmpty);
  });

  test('WebRTC\'s sound is made before the native processing and the ducking are told anything, and before the microphone opens', () async {
    await started();
    expect(sound.asked.first, 'ready');
    final configured = sound.asked.indexOf('ghost/voicefx:configure');
    expect(configured, greaterThan(0), reason: 'the native processing is told before the microphone opens');
    expect(configured, lessThan(sound.asked.indexOf('open')));
    // The ducking is told only where the tests run on a computer that has it (Ducking.here); after the sound is made.
    final ducking = sound.asked.indexOf('ghost/ducking:set');
    if (ducking >= 0) expect(ducking, allOf(greaterThan(0), lessThan(sound.asked.indexOf('open'))));
  });
}
