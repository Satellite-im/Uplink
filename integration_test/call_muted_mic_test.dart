import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:ghost_messaging/voice/rtc.dart';
import 'package:integration_test/integration_test.dart';

import 'core_audio_fixture.dart';

/// A call on a real Mac, muted a long while and unmuted, measured for what that does to the call's own sound (Matt,
/// 2026-12-04: "The calls are still degrading in quality while on a voice call please look into this deeper and do
/// testing on device"). From 0.13.12 a muted microphone was let go of after RtcMedia.micLetGoAfter, to free a Bluetooth
/// headset from its call mode, and letting go starts the Mac's sound again: everyone heard goes silent for a moment as
/// it is let go of, and again as it is taken back. So only a headset's is let go of.
///
/// Two calls, each between two ends in this one app and played at nothing. The first on the Mac's microphone as it is:
/// unless that is a Bluetooth headset's it must stay open through a 12 s mute, and the call's sound must not break.
/// The second with the Mac's answer stood in for, saying the microphone is a headset's: it must be let go of, and taken
/// back when unmuted.
///
/// What is measured is the call's own count. The sound an end has played is taken from its buffer only as the speaker
/// asks for it, so it stops counting for exactly as long as the speaker is not running; the packets an end has sent go
/// out one every 20 ms for as long as the microphone gives sound, muted or not. The marks give each step its time, to
/// read the system log beside (`log show`: AVAudioEngine's and coreaudiod's lines).
///
/// `flutter test integration_test/call_muted_mic_test.dart -d macos`, on a Mac whose microphone may be used and which
/// is in no other call.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void mark(String what) => debugPrint('MARK ${DateTime.now().toIso8601String()} $what');
  // Waited by the clock alone: a test's pump waits for a frame, and a window out of sight draws none.
  Future<void> wait(double seconds) => Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));

  /// One call, talked in, muted 12 s and unmuted: how much of its sound went missing in each part, when the microphone
  /// stopped and started, and how long after unmuting sound was sent again.
  Future<({double talking, double muted, double unmuting, double? idleAfter, bool idleAtUnmute, bool backAfter, double sendingAfter})> call(String name) async {
    final clock = Stopwatch()..start();
    final a = RtcMedia(), b = RtcMedia();
    mark('$name: starting; microphone running: ${CoreAudioFixture.ownMicRunning()}');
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

    /// The seconds of A's sound B has played, and the packets A has sent, with when they were read.
    Future<({double at, double played, num sent})> count() async {
      final from = clock.elapsedMicroseconds;
      num played = 0, sent = 0;
      for (final r in await pcB.getStats()) {
        if (r.type == 'inbound-rtp' && r.values['kind'] == 'audio') played = r.values['totalSamplesReceived'] as num? ?? 0;
      }
      final between = clock.elapsedMicroseconds;
      for (final r in await pcA.getStats()) {
        if (r.type == 'outbound-rtp' && r.values['kind'] == 'audio') sent = r.values['packetsSent'] as num? ?? 0;
      }
      return (at: (from + between) / 2e6, played: played / 48000, sent: sent);
    }

    /// The sound that went missing between two counts, in seconds: the time that passed, less what was played in it.
    double lost(({double at, double played, num sent}) from, ({double at, double played, num sent}) to) => (to.at - from.at) - (to.played - from.played);

    // Connected and playing: counted only from when sound comes out.
    final begun = clock.elapsedMilliseconds;
    var first = await count();
    while (true) {
      await wait(0.2);
      final now = await count();
      if (first.played > 0 && now.played > first.played && now.sent > first.sent) break;
      first = now;
      if (clock.elapsedMilliseconds - begun > 20000) fail('$name: no sound played or sent 20 s into the call');
    }
    mark('$name: connected, playing and sending; microphone running: ${CoreAudioFixture.ownMicRunning()}');
    await wait(2);

    final t0 = await count();
    await wait(4);
    final t1 = await count();
    final talking = lost(t0, t1);
    mark('$name: talked 4 s, ${(talking * 1000).round()} ms of sound missing, ${t1.sent - t0.sent} packets sent');

    mark('$name: muting');
    a.muted = true;
    b.muted = true;
    final mutedAt = clock.elapsedMilliseconds;
    double? idleAfter;
    while (clock.elapsedMilliseconds - mutedAt < 12000) {
      await wait(0.1);
      if (idleAfter == null && !CoreAudioFixture.ownMicRunning()) {
        idleAfter = (clock.elapsedMilliseconds - mutedAt) / 1000;
        mark('$name: microphone stopped ${idleAfter.toStringAsFixed(1)} s after muting');
      }
    }
    final m1 = await count();
    final idleAtUnmute = !CoreAudioFixture.ownMicRunning();
    final muted = lost(t1, m1);
    mark('$name: muted 12 s, ${(muted * 1000).round()} ms of sound missing; microphone running: ${!idleAtUnmute}');

    mark('$name: unmuting');
    a.muted = false;
    b.muted = false;
    // How long until A sends sound again: at once where the microphone was kept.
    final unmutedAt = clock.elapsedMicroseconds;
    var sendingAfter = double.nan;
    while (clock.elapsedMicroseconds - unmutedAt < 10e6) {
      final now = await count();
      if (now.sent > m1.sent) {
        sendingAfter = (clock.elapsedMicroseconds - unmutedAt) / 1e6;
        break;
      }
      await wait(0.02);
    }
    await wait(4);
    final u1 = await count();
    final unmuting = lost(m1, u1);
    final backAfter = CoreAudioFixture.ownMicRunning();
    mark('$name: unmuted, sending again after ${sendingAfter.toStringAsFixed(2)} s, ${(unmuting * 1000).round()} ms of sound missing in the 4 s after; microphone running: $backAfter');

    await a.stop();
    await b.stop();
    await wait(3);
    mark('$name: ended; microphone running: ${CoreAudioFixture.ownMicRunning()}');
    return (talking: talking, muted: muted, unmuting: unmuting, idleAfter: idleAfter, idleAtUnmute: idleAtUnmute, backAfter: backAfter, sendingAfter: sendingAfter);
  }

  testWidgets('muted a long while, a call keeps a microphone that is no headset\'s and its sound unbroken; a headset\'s is let go of and taken back', (tester) async {
    final asksTheMac = RtcMedia.headsetMic;
    addTearDown(() => RtcMedia.headsetMic = asksTheMac);
    expect(CoreAudioFixture.ownMicRunning(), isFalse, reason: 'the microphone is in use before the test: this Mac is in another call, or something is recording');

    // What the Mac says of its own microphone, and of one named that is not there (the system's own in its place).
    final headset = await RtcMedia.headsetMic('');
    mark('the Mac says its own microphone is ${headset ? 'a Bluetooth headset\'s' : 'not a headset\'s'}');
    expect(await RtcMedia.headsetMic('default'), headset);
    expect(await RtcMedia.headsetMic('no-such-microphone'), headset);

    final own = await call('own microphone');
    expect(own.talking.abs(), lessThan(0.08), reason: 'the measure itself: no sound goes missing while talking');
    if (!headset) {
      expect(own.idleAfter, isNull, reason: 'a microphone that is no headset\'s stays open while muted');
      expect(own.muted.abs(), lessThan(0.08), reason: 'nothing starts the sound again while muted');
      expect(own.unmuting.abs(), lessThan(0.08), reason: 'nor when unmuted');
      expect(own.sendingAfter, lessThan(0.25), reason: 'sound is sent at once after unmuting');
    } else {
      expect(own.idleAtUnmute, isTrue, reason: 'a headset\'s microphone is let go of while muted');
    }
    expect(own.backAfter, isTrue);

    // The same call with the microphone said to be a headset's: let go of once muted RtcMedia.micLetGoAfter.
    RtcMedia.headsetMic = (_) async => true;
    final asHeadset = await call('as a headset\'s');
    expect(asHeadset.idleAfter, isNotNull, reason: 'a headset\'s microphone is let go of while muted');
    expect(asHeadset.idleAfter!, inInclusiveRange(4.5, 8.0));
    expect(asHeadset.idleAtUnmute, isTrue);
    expect(asHeadset.backAfter, isTrue, reason: 'and taken back when unmuted');
    expect(CoreAudioFixture.ownMicRunning(), isFalse, reason: 'and closed once the call has ended');

    mark('DONE own microphone: ${(own.muted * 1000).round()} ms missing while muted, ${(own.unmuting * 1000).round()} ms on unmuting, sending after ${own.sendingAfter.toStringAsFixed(2)} s. '
        'As a headset\'s: ${(asHeadset.muted * 1000).round()} ms missing as it was let go of, ${(asHeadset.unmuting * 1000).round()} ms as it was taken back, sending after ${asHeadset.sendingAfter.toStringAsFixed(2)} s');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
