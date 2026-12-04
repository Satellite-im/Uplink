import 'package:flutter/services.dart' show MethodChannel, MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:ghost_messaging/voice/rtc.dart';
import 'package:ghost_messaging/voice/voice_settings.dart';

/// Matt, 2026-11-23: "switching input and output devices doesn't work we have to switch them on the physical settings
/// on the operating system for them to change, it seems to only use the default device". The microphone and the
/// speaker chosen are told to WebRTC when a call starts and when changed in one, the new microphone's track takes the
/// old one's place in every connection, a device that is not connected gives way to the system's own (and says so),
/// and going back to the system's own is told to WebRTC too. The real devices on a Mac: integration_test/audio_devices_test.dart.

/// Stands in for flutter_webrtc's sound devices, writing down each thing asked of it in order.
class _Sound implements SoundDevices {
  _Sound(this.there);
  List<MediaDeviceInfo> there;
  final asked = <String>[];
  final opened = <Map<String, dynamic>>[];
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
    opened.add(constraints);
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

  /// What Windows says it uses for talking to people (SoundDevices.defaults), or what asking it throws.
  Object windows = (input: '', output: '');

  @override
  Future<({String input, String output})> defaults() async {
    asked.add('defaults');
    final w = windows;
    if (w is ({String input, String output})) return w;
    throw w;
  }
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

class _Sender implements RTCRtpSender {
  _Sender(this._track);
  MediaStreamTrack? _track;
  final replaced = <MediaStreamTrack?>[];
  @override
  MediaStreamTrack? get track => _track;
  @override
  Future<void> replaceTrack(MediaStreamTrack? t) async {
    replaced.add(t);
    _track = t;
  }

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Connection implements RTCPeerConnection {
  _Connection(this._senders);
  final List<_Sender> _senders;
  @override
  Future<List<RTCRtpSender>> getSenders() async => _senders;
  @override
  Future<void> close() async {}
  // A closed connection is also let go of by the platform (rtc.dart's close, GMFB-52).
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

MediaDeviceInfo _d(String kind, String id, String label) => MediaDeviceInfo(kind: kind, deviceId: id, label: label);

/// The Mac's devices once WebRTC's sound has started: the system's own as "default", then each one.
final _mac = [
  _d('audioinput', 'default', 'MacBook Air Microphone'),
  _d('audioinput', 'BuiltInMicrophoneDevice', 'MacBook Air Microphone'),
  _d('audioinput', 'usb-mic-uid', 'USB Microphone'),
  _d('audiooutput', 'default', 'MacBook Air Speakers'),
  _d('audiooutput', 'BuiltInSpeakerDevice', 'MacBook Air Speakers'),
  _d('audiooutput', 'headset-uid', 'USB Headset'),
];

/// Windows' devices as flutter_webrtc lists them: in Windows' own order, each by Windows' own id for it
/// (IMMDevice::GetId). A paired Bluetooth headset comes first; a USB microphone and the PC's speakers after it.
const _headsetMic = '{0.0.1.00000000}.{4f9a6c1e-2b7d-4e0a-9c35-1d8e7b2a6f01}';
const _usbMic = '{0.0.1.00000000}.{a3c2e8d4-5f61-4b9e-8a07-6e2d9c1b3f42}';
const _headset = '{0.0.0.00000000}.{7d2b9e3a-1c48-4f6d-b0e5-9a3c8f2d1e63}';
const _speakers = '{0.0.0.00000000}.{c81f4a6b-3e9d-42a7-9b15-2f7e6d8c4a90}';
final _windows = [
  _d('audioinput', _headsetMic, 'Headset (Bluetooth Headset)'),
  _d('audioinput', _usbMic, 'Microphone (USB Microphone)'),
  _d('audiooutput', _headset, 'Headphones (Bluetooth Headset)'),
  _d('audiooutput', _speakers, 'Speakers (Realtek(R) Audio)'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Sound sound;
  setUp(() {
    sound = _Sound(_mac);
    RtcMedia.sound = sound;
    RtcMedia.platformForTest = 'macos';
  });
  tearDown(() {
    RtcMedia.sound = const SoundDevices();
    RtcMedia.platformForTest = null;
    RtcMedia.connect = null;
  });

  test('a call starts with the microphone and the speaker chosen, each told to WebRTC once it knows every device', () async {
    final m = RtcMedia(settings: const VoiceSettings(input: 'usb-mic-uid', output: 'headset-uid'), light: true);
    await m.start();
    expect(sound.asked, containsAllInOrder(['list', 'input:usb-mic-uid', 'open', 'list', 'output:headset-uid']));
    expect((sound.opened.single['audio'] as Map)['deviceId'], 'usb-mic-uid');
    expect(m.inputMissing, isFalse);
    expect(m.outputMissing, isFalse);
    await m.stop();
  });

  test('the system\'s own is chosen as the Mac\'s "default", so it follows System Settings, and nothing is asked of the track', () async {
    final m = RtcMedia(settings: const VoiceSettings(), light: true);
    await m.start();
    expect(sound.asked, containsAllInOrder(['input:default', 'open', 'output:default']));
    expect((sound.opened.single['audio'] as Map).containsKey('deviceId'), isFalse);
    await m.stop();
  });

  test('a device that is not connected gives way to the system\'s own, and says so', () async {
    final m = RtcMedia(settings: const VoiceSettings(input: 'gone-mic', inputName: 'Old Mic', output: 'gone-out'), light: true);
    await m.start();
    expect(sound.asked, containsAllInOrder(['input:default', 'open', 'output:default']));
    expect(sound.asked, isNot(contains('input:gone-mic')));
    expect(m.inputMissing, isTrue);
    expect(m.outputMissing, isTrue);
    await m.stop();
  });

  test('a device whose id changed is found again by its name', () {
    final there = [_d('audioinput', '17', 'Blue Yeti'), _d('audioinput', 'microphone-bottom', 'Built-in Microphone (bottom)')];
    expect(DeviceChoice.resolve('12', 'Blue Yeti', there).id, '17');
    expect(DeviceChoice.resolve('12', 'Blue Yeti', there).missing, isFalse);
    expect(DeviceChoice.resolve('12', 'Nothing here', there).missing, isTrue);
    expect(DeviceChoice.resolve('', '', there).id, '');
    // The Mac's "default" carries the name of the device it is now: never taken for the one chosen.
    expect(DeviceChoice.resolve('old', 'MacBook Air Microphone', _mac).id, 'BuiltInMicrophoneDevice');
  });

  test('a microphone chosen in a call takes the old one\'s place in every connection, without leaving the call', () async {
    final senders = <_Sender>[];
    RtcMedia.connect = (config) async {
      final s = _Sender(_Track('old-track'));
      senders.add(s);
      return _Connection([s]);
    };
    final m = RtcMedia(settings: const VoiceSettings(), light: true);
    await m.start();
    final first = sound.streams.single;
    first.track.enabled = false; // muted: stays muted on the new microphone
    for (final id in ['a', 'b']) {
      await (m.peer(id, onCandidate: (_) {}) as dynamic).pc;
    }
    sound.asked.clear();
    await m.setInput('usb-mic-uid', name: 'USB Microphone');
    expect(sound.asked, containsAllInOrder(['list', 'input:usb-mic-uid', 'open']));
    expect((sound.opened.last['audio'] as Map)['deviceId'], 'usb-mic-uid');
    final fresh = sound.streams.last.track;
    expect(senders, hasLength(2));
    for (final s in senders) {
      expect(s.replaced, [fresh], reason: 'each connection sends the new microphone');
    }
    expect(fresh.enabled, isFalse, reason: 'muted stays muted');
    expect(first.track.stopped, isTrue, reason: 'the old microphone is let go');
    expect(m.settings.inputName, 'USB Microphone');

    // Back to the system's own, in the call.
    sound.asked.clear();
    await m.setInput('');
    expect(sound.asked, containsAllInOrder(['input:default', 'open']));
    await m.stop();
  });

  test('a speaker chosen in a call is told to WebRTC at once, and so is going back to the system\'s own', () async {
    final m = RtcMedia(settings: const VoiceSettings(), light: true);
    await m.start();
    sound.asked.clear();
    await m.setOutput('headset-uid', name: 'USB Headset');
    expect(sound.asked, ['list', 'output:headset-uid']);
    sound.asked.clear();
    await m.setOutput('');
    expect(sound.asked, ['list', 'output:default']);
    await m.stop();
  });

  test('Windows: the microphone by sourceId and the speaker by deviceId', () async {
    RtcMedia.platformForTest = 'windows';
    sound.there = _windows;
    final m = RtcMedia(settings: const VoiceSettings(input: _usbMic, output: _speakers), light: true);
    await m.start();
    final audio = sound.opened.single['audio'] as Map;
    expect(audio['optional'], [
      {'sourceId': _usbMic},
    ]);
    expect(audio['deviceId'], _speakers);
    expect(sound.asked, containsAllInOrder(['input:$_usbMic', 'output:$_speakers', 'open']));
    expect(sound.asked, isNot(contains('defaults')), reason: 'Windows is asked only for the system\'s own');
    await m.stop();
  });

  test('Windows: the system\'s own is the microphone and the speaker Windows uses for talking to people, not the first listed', () async {
    // 2026-12-04: a Bluetooth headset listed first while Windows' default is another microphone. Opening the
    // headset's would put it in its call mode, mono and quieter, for everything it plays.
    RtcMedia.platformForTest = 'windows';
    sound.there = _windows;
    sound.windows = (input: _usbMic, output: _speakers);
    final m = RtcMedia(settings: const VoiceSettings(), light: true);
    await m.start();
    expect(sound.asked, containsAllInOrder(['defaults', 'input:$_usbMic', 'defaults', 'output:$_speakers', 'open']));
    expect(sound.asked, isNot(contains('input:$_headsetMic')));
    // Asked of the track by its id too: flutter_webrtc opens the first listed for a track that asks for none.
    final audio = sound.opened.single['audio'] as Map;
    expect(audio['optional'], [
      {'sourceId': _usbMic},
    ]);
    expect(audio.containsKey('deviceId'), isFalse, reason: 'the speaker stays where WebRTC was told');
    expect(m.speaker.value, _speakers, reason: 'what is played beside WebRTC goes where it plays');

    // Back to the system's own in the call, from one chosen: Windows' again, and the new track asks for it.
    await m.setInput(_headsetMic, name: 'Headset (Bluetooth Headset)');
    sound.asked.clear();
    await m.setInput('');
    expect(sound.asked, containsAllInOrder(['list', 'defaults', 'input:$_usbMic', 'open']));
    expect((sound.opened.last['audio'] as Map)['optional'], [
      {'sourceId': _usbMic},
    ]);
    await m.setOutput(_headset, name: 'Headphones (Bluetooth Headset)');
    expect(m.speaker.value, _headset);
    sound.asked.clear();
    await m.setOutput('');
    expect(sound.asked, ['list', 'defaults', 'output:$_speakers']);
    expect(m.speaker.value, _speakers);
    await m.stop();
  });

  test('Windows: where Windows cannot say (a build from before it could, no default, one not listed), the system\'s own is the first listed', () async {
    RtcMedia.platformForTest = 'windows';
    sound.there = _windows;
    final cannot = <Object>[
      MissingPluginException(),
      (input: '', output: ''),
      (input: '{0.0.1.00000000}.{gone}', output: '{0.0.0.00000000}.{gone}'),
    ];
    for (final said in cannot) {
      sound.windows = said;
      sound.asked.clear();
      sound.opened.clear();
      final m = RtcMedia(settings: const VoiceSettings(), light: true);
      await m.start();
      expect(sound.asked, containsAllInOrder(['defaults', 'input:$_headsetMic', 'defaults', 'output:$_headset', 'open']), reason: '$said');
      expect((sound.opened.single['audio'] as Map)['optional'], [
        {'sourceId': _headsetMic},
      ], reason: '$said');
      expect(m.speaker.value, _headset, reason: '$said');
      await m.stop();
    }
  });

  test('Linux: the system\'s own is the first listed, as its WebRTC opens for a track that asks for none; Windows\' half is not asked', () async {
    RtcMedia.platformForTest = 'linux';
    sound.there = [
      _d('audioinput', 'alsa_input.usb-headset', 'Headset Microphone'),
      _d('audioinput', 'alsa_input.pci-analog', 'Built-in Audio Analog Stereo'),
      _d('audiooutput', 'alsa_output.usb-headset', 'Headset'),
      _d('audiooutput', 'alsa_output.pci-analog', 'Built-in Audio Analog Stereo'),
    ];
    final m = RtcMedia(settings: const VoiceSettings(), light: true);
    await m.start();
    expect(sound.asked, isNot(contains('defaults')));
    expect(sound.asked, containsAllInOrder(['input:alsa_input.usb-headset', 'output:alsa_output.usb-headset', 'open']));
    expect((sound.opened.single['audio'] as Map).containsKey('optional'), isFalse);
    expect(m.speaker.value, 'alsa_output.usb-headset');
    await m.stop();
  });

  test('Windows\' own devices are asked on ghost/default_devices: one it has none of is empty, a build that cannot answer throws', () async {
    const channel = MethodChannel('ghost/default_devices');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final asked = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return {'input': _usbMic, 'output': _speakers};
    });
    expect(await const SoundDevices().defaults(), (input: _usbMic, output: _speakers));
    expect(asked, ['get']);
    messenger.setMockMethodCallHandler(channel, (call) async => {'output': _speakers});
    expect(await const SoundDevices().defaults(), (input: '', output: _speakers));
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(const SoundDevices().defaults(), throwsA(isA<MissingPluginException>()));
  });

  test('Android: the chosen microphone is told to WebRTC (a track\'s deviceId is not read there), the system\'s own speaker is the loudspeaker', () async {
    RtcMedia.platformForTest = 'android';
    sound.there = [
      _d('audioinput', 'audio-1', 'Audio'),
      _d('audioinput', 'microphone-bottom', 'Built-in Microphone (bottom)'),
      _d('audioinput', '23', 'USB Audio'),
      _d('audiooutput', 'speaker', 'Speakerphone'),
      _d('audiooutput', 'wired-headset', 'Wired headset'),
    ];
    final m = RtcMedia(settings: const VoiceSettings(input: '23'), light: true);
    await m.start();
    expect(sound.asked, containsAllInOrder(['input:23', 'open', 'speakerphone:true']));
    sound.asked.clear();
    await m.setOutput('wired-headset', name: 'Wired headset');
    expect(sound.asked, ['list', 'output:wired-headset']);
    sound.asked.clear();
    // Back to the system's own after one was chosen: the built-in microphone, as WebRTC keeps the one it was told.
    await m.setInput('');
    expect(sound.asked, containsAllInOrder(['input:microphone-bottom', 'open']));
    await m.stop();
  });
}
