import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:ghost_messaging/voice/rtc.dart';
import 'package:ghost_messaging/voice/voice_settings.dart';
import 'package:integration_test/integration_test.dart';

import 'processing_rate_fixture.dart';

/// Calls on a real Mac, for what only a real one shows of a call's sound (Matt, 2026-12-04: "The calls are still
/// degrading in quality while on a voice call please look into this deeper and do testing on device"). Three things
/// were wrong there from 0.13.11, when Apple's voice processing stopped being used unless "Lower other sounds in
/// calls" is on, and none of them shows in a test that stands in for the plugin:
///
/// - Nothing cancelled echo. flutter_webrtc's Mac half reads a microphone's processing from the `mandatory` map alone,
///   and Uplink's choices sat beside it, so WebRTC's own echo canceller was never switched on in Apple's place.
/// - A microphone or speaker chosen in a call silenced it until it ended. Without Apple's processing a Mac's sound is
///   one unit on macOS's own pair of the system's microphone and speaker, and Core Audio refuses a one-way device for
///   it; WebRTC then leaves its sound stopped and counts choosing again as no change.
/// - With WebRTC's echo canceller on, everything played and sent would lose all above 16 kHz: its processing works at
///   32 kHz at most unless told otherwise (macos/Runner/VoiceFx.swift, fullBand).
///
/// Each call is between two ends in this one app, played at nothing, and both ends are given the same settings: they
/// share the one sound device, and an end with other settings would tell it otherwise. What is counted is the call's
/// own: the packets an end has sent (one every 20 ms while the microphone gives sound) and the seconds of sound the
/// other has played (taken from its buffer only as the speaker asks for it), so either stops counting when the Mac's
/// sound has stopped.
///
/// `flutter test integration_test/call_devices_and_echo_test.dart -d macos`, on a Mac whose microphone may be used and
/// which is in no other call. The calls with "Lower other sounds in calls" on do lower every other app while they last.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void mark(String what) => debugPrint('MARK ${DateTime.now().toIso8601String()} $what');
  // Waited by the clock alone: a test's pump waits for a frame, and a window out of sight draws none.
  Future<void> wait(double seconds) => Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));

  /// One call with [settings] at both ends. [during] is handed the end that talks, a count of what was sent and played
  /// since it was last asked, and the talking end's echo statistic (null where no canceller has run in this app).
  Future<void> call(
    String name,
    VoiceSettings settings,
    Future<void> Function(RtcMedia a, Future<({int sent, double played})> Function() count, Future<Object?> Function() echo) during,
  ) async {
    ProcessingRateFixture.forget();
    final a = RtcMedia(settings: settings), b = RtcMedia(settings: settings);
    mark('$name: starting');
    await a.start();
    await b.start();
    late final dynamic toB, toA;
    toA = a.peer('b', onCandidate: (c) => unawaited(toB.addCandidate(c)));
    toB = b.peer('a', onCandidate: (c) => unawaited(toA.addCandidate(c)));
    await toA.takeAnswer(await toB.takeOffer(await toA.makeOffer()));
    // Each end played at nothing: the room does not hear itself, and the speaker runs as in any call.
    a.setPeerVolume('b', 0);
    b.setPeerVolume('a', 0);
    final RTCPeerConnection pcA = await toA.pc, pcB = await toB.pc;
    var lastSent = 0, lastPlayed = 0.0;
    Future<({int sent, double played})> count() async {
      var sent = 0, played = 0.0;
      for (final r in await pcA.getStats()) {
        if (r.type == 'outbound-rtp' && r.values['kind'] == 'audio') sent = (r.values['packetsSent'] as num? ?? 0).toInt();
      }
      for (final r in await pcB.getStats()) {
        if (r.type == 'inbound-rtp' && r.values['kind'] == 'audio') played = (r.values['totalSamplesReceived'] as num? ?? 0) / 48000;
      }
      final since = (sent: sent - lastSent, played: played - lastPlayed);
      lastSent = sent;
      lastPlayed = played;
      return since;
    }

    Future<Object?> echo() async {
      for (final r in await pcA.getStats()) {
        if (r.type == 'media-source' && r.values['kind'] == 'audio') return r.values['echoReturnLoss'];
      }
      return null;
    }

    try {
      await during(a, count, echo);
    } finally {
      await a.stop();
      await b.stop();
      // The Mac's sound is let wind down before the next call starts it again.
      await wait(2);
      mark('$name: ended');
    }
  }

  /// Two seconds of the call, [times] over, each of which must have been sent and played nearly whole.
  Future<void> whole(String name, String when, Future<({int sent, double played})> Function() count, {int times = 2}) async {
    await count();
    for (var i = 0; i < times; i++) {
      await wait(2);
      final c = await count();
      mark('$name: $when, ${2 * i}-${2 * (i + 1)} s: sent ${c.sent}, played ${c.played.toStringAsFixed(2)} s');
      expect(c.sent, greaterThan(85), reason: '$name, $when: the microphone\'s sound stopped being sent (a packet goes out every 20 ms)');
      expect(c.played, greaterThan(1.7), reason: '$name, $when: the call stopped being played');
    }
  }

  Future<bool> applesProcessing() async => !((await WebRTC.invokeMethod('isVoiceProcessingBypassed')) as bool? ?? true);

  // The first call this app makes, and it must be: a canceller that has run once leaves its last figures in the
  // statistic for good, so only before any has run does their absence say there is none.
  testWidgets('echo is cancelled by WebRTC when the setting is on, and only then, at 48 kHz', (tester) async {
    ProcessingRateFixture.attach();
    await call('echo cancelling off', const VoiceSettings(echo: false), (a, count, echo) async {
      await whole('echo cancelling off', 'at the start', count);
      expect(await echo(), isNull, reason: 'with echo cancelling off no canceller is to run');
      expect(await applesProcessing(), isFalse, reason: 'Apple\'s voice processing is not used unless other sounds are to be lowered');
      expect(ProcessingRateFixture.playout, 48000);
    });
    await call('as it comes', const VoiceSettings(), (a, count, echo) async {
      await whole('as it comes', 'at the start', count);
      expect(await echo(), isNotNull, reason: 'a call as it comes cancels echo: WebRTC\'s canceller is to run where Apple\'s is not used');
      expect(await applesProcessing(), isFalse);
      expect(ProcessingRateFixture.playout, 48000, reason: 'what a call plays is to pass WebRTC\'s processing at 48 kHz, echo canceller or not: at 32 kHz it has lost all above 16 kHz');
      expect(ProcessingRateFixture.microphone, 48000);
    });
  }, skip: !Platform.isMacOS, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('Apple\'s voice processing is used where other sounds are to be lowered, and let go of after', (tester) async {
    ProcessingRateFixture.attach();
    await call('lower other sounds on', const VoiceSettings(duckOthers: true), (a, count, echo) async {
      await whole('lower other sounds on', 'at the start', count);
      expect(await applesProcessing(), isTrue, reason: '"Lower other sounds in calls" is Apple\'s voice processing on a Mac');
      expect(ProcessingRateFixture.playout, 48000);
    });
    await call('as it comes, after', const VoiceSettings(), (a, count, echo) async {
      await whole('as it comes, after', 'at the start', count);
      expect(await applesProcessing(), isFalse, reason: 'a call after one with Apple\'s voice processing is not left with it');
    });
  }, skip: !Platform.isMacOS, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('a call stays whole whatever microphone and speaker are chosen, at its start and in it', (tester) async {
    final inputs = await RtcMedia.devices('audioinput'), outputs = await RtcMedia.devices('audiooutput');
    mark('devices: in ${[for (final d in inputs) '${d.deviceId} (${d.label})']}, out ${[for (final d in outputs) '${d.deviceId} (${d.label})']}');
    final mic = inputs.where((d) => d.deviceId != 'default').first, speaker = outputs.where((d) => d.deviceId != 'default').first;
    VoiceSettings chosen({bool lowerOthers = false}) => VoiceSettings(input: mic.deviceId, inputName: mic.label, output: speaker.deviceId, outputName: speaker.label, duckOthers: lowerOthers);

    await call('both chosen', chosen(), (a, count, echo) => whole('both chosen', 'at the start', count));
    await call('chosen in the call', const VoiceSettings(), (a, count, echo) async {
      await whole('chosen in the call', 'at the start', count, times: 1);
      await a.setInput(mic.deviceId, name: mic.label);
      await whole('chosen in the call', 'the microphone chosen', count);
      await a.setOutput(speaker.deviceId, name: speaker.label);
      await whole('chosen in the call', 'the speaker chosen', count);
      await a.setInput('');
      await whole('chosen in the call', 'back to the system\'s microphone', count);
      await a.setOutput('');
      await whole('chosen in the call', 'back to the system\'s speaker', count);
    });
    // With Apple's voice processing the choice is really made (each takes the Mac some seconds), and must not end the
    // call either.
    await call('both chosen, lowering other sounds', chosen(lowerOthers: true), (a, count, echo) => whole('both chosen, lowering other sounds', 'at the start', count));
    await call('chosen in the call, lowering other sounds', const VoiceSettings(duckOthers: true), (a, count, echo) async {
      await whole('chosen in the call, lowering other sounds', 'at the start', count, times: 1);
      await a.setInput(mic.deviceId, name: mic.label);
      await whole('chosen in the call, lowering other sounds', 'the microphone chosen', count);
      await a.setOutput(speaker.deviceId, name: speaker.label);
      await whole('chosen in the call, lowering other sounds', 'the speaker chosen', count);
      await a.setInput('');
      await whole('chosen in the call, lowering other sounds', 'back to the system\'s microphone', count);
    });
    // "Lower other sounds in calls" switched off and on in a call with both chosen: the microphone opened again each
    // time, the devices let go of before Apple's processing is left (RtcMedia._retake, VoiceFx.swift's "set").
    await call('lowering switched in the call', chosen(lowerOthers: true), (a, count, echo) async {
      await whole('lowering switched in the call', 'at the start', count, times: 1);
      await a.applyLive(chosen());
      await whole('lowering switched in the call', 'switched off', count);
      expect(await applesProcessing(), isFalse);
      expect(await echo(), isNotNull, reason: 'switched off, WebRTC\'s own canceller takes over');
      await a.applyLive(chosen(lowerOthers: true));
      await whole('lowering switched in the call', 'switched on again', count);
      expect(await applesProcessing(), isTrue);
    });
    await call('as it comes, at the end', const VoiceSettings(), (a, count, echo) => whole('as it comes, at the end', 'at the start', count));
  }, skip: !Platform.isMacOS, timeout: const Timeout(Duration(minutes: 6)));
}
