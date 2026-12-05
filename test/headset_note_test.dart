import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent;
import 'package:ghost_messaging/ui/headset_line.dart';
import 'package:ghost_messaging/looks.dart' show ghostPlatformOverride;
import 'package:ghost_messaging/ui/settings.dart' show SettingsSectionScreen;
import 'package:ghost_messaging/ui/space_designs/telegram.dart';
import 'package:ghost_messaging/ui/voice_pane.dart';
import 'package:ghost_messaging/voice/channels.dart';
import 'package:ghost_messaging/voice/ducking.dart';
import 'package:ghost_messaging/voice/headset_note.dart';
import 'package:ghost_messaging/voice/music_sink.dart';
import 'package:ghost_messaging/voice/rtc.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:ghost_messaging/voice/voice_settings.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// Matt, 2026-12-04: "When I listen to spotify while in a voice call on uplink on mac and windows it makes the audio
/// quieter still it's also lower quality almost like it's sending over different channels". A Bluetooth headset whose
/// microphone is in use plays everything at a call's quality, and the call says so, with one press to make this
/// computer's own microphone the system's, which the call follows (lib/voice/headset_note.dart,
/// lib/ui/headset_line.dart); and on Windows, whose other apps follow a setting of Windows' own that no call app can
/// change, Settings says so and opens it (lib/voice/ducking.dart).

/// Stands in for flutter_webrtc's sound devices, writing down each thing asked of it in order.
class _Sound implements SoundDevices {
  _Sound(this.there);
  final List<MediaDeviceInfo> there;
  final asked = <String>[];
  final opened = <Map<String, dynamic>>[];
  final streams = <_Stream>[];

  @override
  Future<void> ready() async {}
  @override
  Future<List<MediaDeviceInfo>> list() async => there;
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
  Future<void> speakerphone(bool on) async {}
  // Windows can't say: asked on Windows alone (lib/voice/rtc.dart).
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

class _NoRoute implements VoiceRoute {
  @override
  String get me => 'me-id';
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

MediaDeviceInfo _d(String kind, String id, String label) => MediaDeviceInfo(kind: kind, deviceId: id, label: label);

/// A MacBook Air with AirPods in: the system's own is the AirPods, both ways.
final _mac = [
  _d('audioinput', 'default', 'AirPods Pro'),
  _d('audioinput', 'BuiltInMicrophoneDevice', 'MacBook Air Microphone'),
  _d('audioinput', '70-A7-41-00-00-01:input', 'AirPods Pro'),
  _d('audiooutput', 'default', 'AirPods Pro'),
  _d('audiooutput', 'BuiltInSpeakerDevice', 'MacBook Air Speakers'),
  _d('audiooutput', '70-A7-41-00-00-01:output', 'AirPods Pro'),
];

const _airPods = '70-A7-41-00-00-01:output';

/// The MacBook Air's own microphone, the system's own being the AirPods'.
const _ownMic = OwnMic('BuiltInMicrophoneDevice', 'MacBook Air Microphone', bluetoothOwn: true);

/// What a Mac answers where there is no such device: kAudioHardwareBadDeviceError, '!dev'.
const _badDevice = 0x21646576;

/// The AirPods with their microphone in use: 24 kHz, as a Mac says of them then.
const _inCall = MusicWay(MusicTo.callHeadset, 24000, _airPods);
const _asMusic = MusicWay(MusicTo.headphones, 48000, _airPods);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Sound sound;
  late MusicWay way;
  late OwnMic? mic;
  late List<String> askedOf;
  late List<OwnMic> used;
  late int useAnswer;

  setUp(() {
    sound = _Sound(_mac);
    RtcMedia.sound = sound;
    RtcMedia.platformForTest = 'macos';
    way = _inCall;
    mic = _ownMic;
    askedOf = [];
    used = [];
    useAnswer = 0;
    HeadsetNote.hereForTest = true;
    HeadsetNote.wayForTest = (speaker) async {
      askedOf.add(speaker);
      return way;
    };
    HeadsetNote.micForTest = () async => mic;
    // As the system does: where it takes the microphone, it is its own from then on.
    HeadsetNote.useForTest = (m) async {
      used.add(m);
      if (useAnswer == 0) mic = OwnMic(m.id, m.name, systemOwn: true);
      return useAnswer;
    };
  });
  tearDown(() {
    RtcMedia.sound = const SoundDevices();
    RtcMedia.platformForTest = null;
    RtcMedia.connect = null;
    RtcMedia.enumerate = null;
    HeadsetNote.hereForTest = null;
    HeadsetNote.wayForTest = null;
    HeadsetNote.micForTest = null;
    HeadsetNote.useForTest = null;
    Ducking.platformForTest = null;
    Ducking.openForTest = null;
    Voice.instance.session = null;
    Voice.instance.media = null;
    Voice.instance.testApp = null;
  });

  /// The native half's voice processing and its lowering of other sounds answered at once (lib/voice/voice_fx.dart,
  /// lib/voice/ducking.dart), as a microphone changed in a call tells both again, and WebRTC's events listened to with
  /// nothing to say, as call_float_test.dart does: a widget test keeps a clock of its own, and a channel left to the
  /// engine answers outside it, so a call's media is started and stopped beside it (runAsync) and what the line does in
  /// the call is answered here.
  void answerChannels() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['ghost/voicefx', 'ghost/ducking']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
    }
    messenger.setMockStreamHandler(const EventChannel('FlutterWebRTC.Event'), MockStreamHandler.inline(onListen: (_, _) {}));
    addTearDown(() => messenger.setMockStreamHandler(const EventChannel('FlutterWebRTC.Event'), null));
  }

  group('when the call says so', () {
    test('a call through a Bluetooth headset in call mode is offered this computer\'s microphone, the call\'s speaker asked about', () async {
      // With Apple's voice processing ("Lower other sounds in calls") the speaker chosen is the call's; without it a
      // Mac's call plays to the system's own whatever is chosen (lib/voice/rtc.dart), and that is what is asked about.
      for (final (settings, speaker) in const [(VoiceSettings(output: _airPods, duckOthers: true), _airPods), (VoiceSettings(output: _airPods), '')]) {
        askedOf = [];
        final m = RtcMedia(settings: settings, light: true);
        await m.start();
        final offer = await HeadsetNote.look(m);
        expect(offer?.headset, _airPods);
        expect(offer?.mic, _ownMic);
        expect(askedOf, [speaker], reason: 'where the call\'s own sound goes');
        await m.stop();
      }
    });

    test('nothing where the headset plays as it should, or the sound goes to something that is not one', () async {
      final m = RtcMedia(light: true);
      await m.start();
      for (final w in const [_asMusic, MusicWay(MusicTo.speakers, 48000, 'BuiltInSpeakerDevice'), MusicWay(MusicTo.unknown, 48000, 'usb'), MusicWay(MusicTo.none, 0)]) {
        way = w;
        expect(await HeadsetNote.look(m), isNull, reason: '${w.to}');
      }
      await m.stop();
    });

    test('nothing where the call talks through a microphone chosen, or the system\'s own is this computer\'s or no headset\'s', () async {
      for (final (id, name) in const [('BuiltInMicrophoneDevice', 'MacBook Air Microphone'), ('70-A7-41-00-00-01:input', 'AirPods Pro')]) {
        // A microphone chosen is a Mac call's only with Apple's voice processing (lib/voice/rtc.dart).
        final chosen = RtcMedia(settings: VoiceSettings(input: id, inputName: name, duckOthers: true), light: true);
        await chosen.start();
        expect(chosen.input, id);
        expect(await HeadsetNote.look(chosen), isNull, reason: 'the press changes the system\'s own, which a call with $name chosen does not follow');
        await chosen.stop();
        // Without it the choice is left behind and the call talks through the system's own, which the press changes.
        final left = RtcMedia(settings: VoiceSettings(input: id, inputName: name), light: true);
        await left.start();
        expect(left.input, isEmpty);
        expect(await HeadsetNote.look(left), isNotNull, reason: 'a Mac call without Apple\'s voice processing follows the system\'s own, $name chosen or not');
        await left.stop();
      }

      final systemOwn = RtcMedia(light: true);
      await systemOwn.start();
      expect(systemOwn.input, isEmpty);
      mic = const OwnMic('BuiltInMicrophoneDevice', 'MacBook Air Microphone', systemOwn: true);
      expect(await HeadsetNote.look(systemOwn), isNull, reason: 'the headset\'s microphone is some other app\'s');
      mic = const OwnMic('BuiltInMicrophoneDevice', 'MacBook Air Microphone');
      expect(await HeadsetNote.look(systemOwn), isNull, reason: 'the system\'s own is no headset\'s (a USB microphone): the person\'s choice is left as it is');
      mic = _ownMic;
      expect(await HeadsetNote.look(systemOwn), isNotNull, reason: 'the system\'s own is the headset\'s');
      await systemOwn.stop();
    });

    test('the native half\'s answers are read: the system\'s own a headset\'s, and the switch done or not', () async {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var status = 0;
      messenger.setMockMethodCallHandler(ChannelSink.channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'mic' => {'id': 'BuiltInMicrophoneDevice', 'name': 'MacBook Air Microphone', 'own': false, 'bluetooth': true},
          'useMic' => status,
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(ChannelSink.channel, null));
      HeadsetNote.micForTest = null;
      HeadsetNote.useForTest = null;
      final m = RtcMedia(light: true);
      await m.start();
      final offer = await HeadsetNote.look(m);
      expect(offer?.mic, _ownMic);
      await HeadsetNote.use(offer!.mic);
      expect(calls.last.method, 'useMic');
      expect(calls.last.arguments, {'device': 'BuiltInMicrophoneDevice'});
      status = _badDevice;
      await expectLater(HeadsetNote.use(offer.mic), throwsA(isA<MicNotSwitched>().having((e) => e.status, 'status', _badDevice)));
      await m.stop();
    });

    test('nothing on a computer with no microphone of its own, or on a device that can\'t tell', () async {
      final m = RtcMedia(light: true);
      await m.start();
      mic = null;
      expect(await HeadsetNote.look(m), isNull, reason: 'a Mac mini or a Studio');
      mic = _ownMic;
      askedOf.clear();
      HeadsetNote.hereForTest = false;
      expect(await HeadsetNote.look(m), isNull);
      expect(askedOf, isEmpty, reason: 'nothing asked of a device that can\'t tell');
      await m.stop();
    });

    test('put away for one headset, it is still said for another', () async {
      final app = AppState();
      final m = RtcMedia(light: true);
      await m.start();
      HeadsetNote.putAwayFor(app, _airPods);
      expect(await HeadsetNote.look(m, app: app), isNull);
      way = const MusicWay(MusicTo.callHeadset, 16000, 'jabra-uid');
      expect((await HeadsetNote.look(m, app: app))?.headset, 'jabra-uid');
      HeadsetNote.putAwayFor(app, 'jabra-uid');
      expect(HeadsetNote.putAway(app), {_airPods, 'jabra-uid'});
      await m.stop();
    });
  });

  group('in the call', () {
    setUp(answerChannels);

    /// A call with this device in it, its sound [m]; kept choices in [app].
    void inCall(RtcMedia m, AppState app) {
      Voice.instance
        ..session = VoiceSession(channel: VoiceChannel.make('Friday hang'), route: _NoRoute(), media: m, name: 'Me')
        ..media = m
        ..testApp = app;
    }

    Future<void> done(WidgetTester tester, RtcMedia m) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
      await tester.runAsync(m.stop);
    }

    testWidgets('the line shows while the call\'s headset is in call mode, and goes when it plays as it should', (tester) async {
      final app = AppState();
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      inCall(m, app);
      way = _asMusic;
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine()]), app, size: const Size(420, 400));
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      // The microphone opens and the headset changes over: said at the next look.
      way = _inCall;
      await tester.pump(HeadsetNote.lookEvery);
      await settle(tester);
      expect(find.byKey(const ValueKey('headset-note')), findsOneWidget);
      expect(find.text('Your Bluetooth headset plays everything at a call\'s quality while its microphone is in use.'), findsOneWidget);
      expect(find.text('Use this computer\'s microphone'), findsOneWidget);
      // Muted long enough that the Mac lets go of the microphone: the headset plays as it should again.
      way = _asMusic;
      await tester.pump(HeadsetNote.lookEvery);
      await settle(tester);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      // The call ends: nothing more is asked.
      Voice.instance
        ..session = null
        ..media = null
        // Voice tells its listeners as a call ends; a look's change does the same here.
        ..putLook('ended', const []);
      await settle(tester);
      final asked = askedOf.length;
      way = _inCall;
      await tester.pump(HeadsetNote.lookEvery * 3);
      expect(askedOf.length, asked);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      await done(tester, m);
    });

    testWidgets('nothing on a device that can\'t tell, or without a call', (tester) async {
      final app = AppState();
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine()]), app, size: const Size(420, 400));
      expect(find.byKey(const ValueKey('headset-note')), findsNothing, reason: 'no call');
      inCall(m, app);
      HeadsetNote.hereForTest = false;
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine(key: ValueKey('again'))]), app, size: const Size(420, 400));
      await tester.pump(HeadsetNote.lookEvery);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing, reason: 'not a computer that can tell');
      expect(askedOf, isEmpty);
      await done(tester, m);
    });

    testWidgets('the press makes this computer\'s microphone the system\'s, and tells the call\'s WebRTC nothing', (tester) async {
      final app = AppState();
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      final first = sound.streams.single;
      inCall(m, app);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine()]), app, size: const Size(420, 400));
      expect(find.byKey(const ValueKey('headset-note')), findsOneWidget);
      sound.asked.clear();
      await tester.tap(find.byKey(const ValueKey('headset-note-use')));
      await settle(tester);
      expect(used, [_ownMic], reason: 'the system asked to make it its own');
      // A microphone chosen in a Mac call without Apple's voice processing stops the call's sound until it ends
      // (lib/voice/rtc.dart): none is chosen there, and no other is opened.
      expect(sound.asked, isEmpty);
      expect(first.track.stopped, isFalse, reason: 'the call goes on with its own microphone, which follows the system\'s');
      expect(m.input, isEmpty);
      expect(app.choice('voice_input', ''), isEmpty, reason: 'nothing is kept in Settings › Voice and video');
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      expect(find.text('Your Mac now uses its own microphone. Change it back in System Settings › Sound.'), findsOneWidget);
      // The headset still in call mode (another app has its microphone): not said again, as the system's own is this
      // computer's now.
      await tester.pump(HeadsetNote.lookEvery);
      await settle(tester);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      expect(used, hasLength(1));
      await done(tester, m);
    });

    testWidgets('where the system won\'t take it, the press says so and the line stays', (tester) async {
      useAnswer = _badDevice;
      final app = AppState();
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      inCall(m, app);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine()]), app, size: const Size(420, 400));
      await tester.tap(find.byKey(const ValueKey('headset-note-use')));
      await settle(tester);
      expect(used, [_ownMic]);
      expect(find.text('The microphone couldn\'t be opened: OSStatus $_badDevice'), findsOneWidget);
      expect(find.byKey(const ValueKey('headset-note')), findsOneWidget);
      expect(sound.asked.where((a) => a.startsWith('input:BuiltIn')), isEmpty);
      await done(tester, m);
    });

    testWidgets('its cross puts it away for that headset, and it stays away', (tester) async {
      final app = AppState();
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      inCall(m, app);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const Column(children: [HeadsetLine()]), app, size: const Size(420, 400));
      expect(find.byKey(const ValueKey('headset-note')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('headset-note-away')));
      await settle(tester);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      expect(HeadsetNote.putAway(app), {_airPods});
      expect(used, isEmpty, reason: 'the microphone is left as it was');
      await tester.pump(HeadsetNote.lookEvery);
      await settle(tester);
      expect(find.byKey(const ValueKey('headset-note')), findsNothing);
      await done(tester, m);
    });
  });

  group('Settings › Voice and video', () {
    Future<void> pane(WidgetTester tester, String platform) async {
      Ducking.platformForTest = platform;
      RtcMedia.enumerate = () async => _mac;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(const MethodChannel('ghost/voicefx'), (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('ghost/voicefx'), null));
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const SingleChildScrollView(child: VoicePane()), AppState(), size: const Size(900, 2400));
    }

    const windowsHint = 'Windows turns other apps down in calls by its own setting. Off keeps Uplink\'s own sounds as loud as they were.';
    const macHint = 'Your Mac turns other apps down while you\'re in a call. Off keeps music, games and videos close to as loud as they were.';

    testWidgets('on Windows the switch says what it can do, and Windows\' own setting is a press away', (tester) async {
      var opened = 0;
      Ducking.openForTest = () async => opened++;
      await pane(tester, 'windows');
      expect(find.byKey(const ValueKey('duck-others')), findsOneWidget);
      expect(find.text(windowsHint), findsOneWidget);
      expect(find.text(macHint), findsNothing);
      expect(find.byKey(const ValueKey('windows-sound-settings')), findsOneWidget);
      expect(find.text('Open Windows\' sound settings'), findsOneWidget);
      expect(find.text('On the Communications tab, "Do nothing" keeps music, games and videos as loud as they were.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('windows-sound-settings')));
      await tester.tap(find.byKey(const ValueKey('windows-sound-settings')));
      await settle(tester);
      expect(opened, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('on a Mac its own hint, and no button for Windows\' setting', (tester) async {
      await pane(tester, 'macos');
      expect(find.byKey(const ValueKey('duck-others')), findsOneWidget);
      expect(find.text(macHint), findsOneWidget);
      expect(find.text(windowsHint), findsNothing);
      expect(find.byKey(const ValueKey('windows-sound-settings')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('elsewhere neither the switch nor the button', (tester) async {
      await pane(tester, 'linux');
      expect(find.byKey(const ValueKey('duck-others')), findsNothing);
      expect(find.byKey(const ValueKey('windows-sound-settings')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
  // The pictures (test/shots), written with --update-goldens and never compared: a computer's call through AirPods in
  // call mode, light and dark, and Settings › Voice and video on Windows.
  group('pictures', () {
    setUp(answerChannels);

    testWidgets('a call through a headset in call mode, and Windows\' own setting in Settings', (tester) async {
      ghostPlatformOverride = 'desktop';
      addTearDown(() => ghostPlatformOverride = null);
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      final m = RtcMedia(light: true);
      await tester.runAsync(m.start);
      Voice.instance
        ..session = VoiceSession(channel: VoiceChannel.make('Friday hang'), route: _NoRoute(), media: m, name: 'Me')
        ..media = m;
      for (final dark in [false, true]) {
        await h.shoot(tester, TelegramCall(call: h.call(people: 3, video: const {})), 'call-headset-note', size: SpaceHarness.computer, dark: dark);
        expect(find.byKey(const ValueKey('headset-note')), findsOneWidget);
      }
      Voice.instance
        ..session = null
        ..media = null;
      Ducking.platformForTest = 'windows';
      RtcMedia.enumerate = () async => _mac;
      for (final dark in [false, true]) {
        await h.shoot(tester, const SettingsSectionScreen('voice'), 'voice-settings-windows', size: const Size(760, 1600), dark: dark);
        expect(find.byKey(const ValueKey('windows-sound-settings')), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
      await tester.runAsync(m.stop);
    });
  });
}
