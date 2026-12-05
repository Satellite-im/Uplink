/// A Bluetooth headset in call mode, said in the call (the 2026-12-04 deep dive; Matt: "When I listen to spotify while
/// in a voice call on uplink on mac and windows it makes the audio quieter still it's also lower quality almost like
/// it's sending over different channels"). A classic Bluetooth headset whose microphone is in use plays everything, the
/// call, music and every other app, as a phone call: mono, at 16 or 24 kHz, and quieter, until its microphone is let go
/// of. The system and the headset do that, not Uplink, and the one whole cure is another microphone. So while a call
/// plays to such a headset and talks through it, the call says so, with one press to make this computer's own
/// microphone the system's, which the call follows (lib/ui/headset_line.dart).
///
/// - **Mac**: the call's speaker is a Bluetooth device running below 44.1 kHz (MusicOut.way in
///   macos/Runner/MusicSink.swift, which the music without loss already asks: LosslessWhy.callHeadset), the call talks
///   through the system's own microphone and that is a Bluetooth device's, and the Mac has a microphone of its own
///   (MusicOut.ownMic): a mini or a Studio has none, and is told nothing.
/// - **Windows**: not said, as Windows can't be asked. Windows 11 makes a headset one speaker that changes to its call
///   mode by itself and goes on saying it runs at music's rate (learn.microsoft.com, "Bluetooth classic audio": it
///   "resamples audio as needed"); Windows 10 makes it two, music's always at music's rate and the call's always at a
///   call's. windows/runner/music_sink.cpp's rate check therefore never sees the change. Telling would mean watching
///   for sessions on the headset's own microphone, natively, which nothing here does yet.
/// - **Elsewhere**: nothing is asked. A phone in a call through a headset is as a phone should be.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../platform_info.dart';
import 'music_sink.dart';
import 'rtc.dart';

/// This computer's own microphone, as the system names it: by its UID ([id]), which the call's WebRTC lists it by too,
/// and its name ([name]).
@immutable
class OwnMic {
  const OwnMic(this.id, this.name, {this.systemOwn = false, this.bluetoothOwn = false});
  final String id, name;

  /// It is the system's own microphone now: what a call talks through where it is told none ([RtcMedia.input]).
  final bool systemOwn;

  /// The system's own microphone now is a Bluetooth device's, as a headset's is: the one its call mode comes from.
  final bool bluetoothOwn;

  @override
  bool operator ==(Object other) => other is OwnMic && other.id == id && other.name == name && other.systemOwn == systemOwn && other.bluetoothOwn == bluetoothOwn;
  @override
  int get hashCode => Object.hash(id, name, systemOwn, bluetoothOwn);
}

/// The system kept its own microphone as it was ([HeadsetNote.use]): what it answered.
class MicNotSwitched implements Exception {
  const MicNotSwitched(this.status);
  final int status;

  @override
  String toString() => 'OSStatus $status';
}

/// What a call has to say of its headset: which headset it is, as the system names it, and the microphone to use in
/// its place.
typedef HeadsetOffer = ({String headset, OwnMic mic});

abstract final class HeadsetNote {
  /// How often a call looks again: a headset is put on, or its microphone let go of (lib/voice/rtc.dart lets go of a
  /// headset's after a while muted), at any time. A look opens nothing: it reads what the system says of two devices.
  static const lookEvery = Duration(seconds: 2);

  /// The headsets whose notice was put away with its cross, one to a line: it is not said for them again.
  static const putAwayKey = 'voice_headset_note_off';

  /// Whether this device can tell, and so says anything at all.
  static bool get here => hereForTest ?? (!kIsWeb && PlatformInfo.isMacOS);

  /// Stand-ins for a test: whether this device can tell; where a speaker's sound goes; this computer's microphone.
  @visibleForTesting
  static bool? hereForTest;
  @visibleForTesting
  static Future<MusicWay> Function(String speaker)? wayForTest;
  @visibleForTesting
  static Future<OwnMic?> Function()? micForTest;

  /// Stands in for making a microphone the system's own, in a test: the system's answer, 0 where it was done.
  @visibleForTesting
  static Future<int> Function(OwnMic mic)? useForTest;

  static Future<MusicWay> _way(String speaker) => (wayForTest ?? ChannelSink().way)(speaker);

  /// Asked of the native half beside where the sound goes (MusicOut.ownMic): none where there is none, or no answer.
  static Future<OwnMic?> _mic() async {
    final test = micForTest;
    if (test != null) return test();
    try {
      final m = await ChannelSink.channel.invokeMapMethod<String, Object?>('mic');
      final id = m?['id'];
      if (id is! String || id.isEmpty) return null;
      return OwnMic(id, '${m?['name'] ?? ''}', systemOwn: m?['own'] == true, bluetoothOwn: m?['bluetooth'] == true);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// The headsets put away in [app].
  static Set<String> putAway(AppState? app) => app == null ? const {} : {for (final l in app.choice(putAwayKey, '').split('\n')) if (l.isNotEmpty) l};

  /// Puts the notice away for [headset]: its cross.
  static void putAwayFor(AppState app, String headset) => app.set(putAwayKey, {...putAway(app), headset}.join('\n'));

  /// What to say in the call [media] is now: the headset it plays to is in call mode, the call talks through the
  /// system's own microphone and that is a Bluetooth device's, and this computer has a microphone of its own. Null for
  /// nothing: no such headset, no such microphone, the notice put away for this headset, or this device unable to tell.
  ///
  /// The press changes the system's own microphone, which a call follows where it is told none ([RtcMedia.input]
  /// empty): none chosen in Settings › Voice and video, or a Mac's call without Apple's voice processing, which is told
  /// the system's own alone (lib/voice/rtc.dart). Where it talks through one chosen, nothing is said. Where the system's
  /// own is this computer's already, or another that is no headset's (a USB microphone), the headset's microphone is
  /// some other app's: changing the system's would change only what the person chose.
  static Future<HeadsetOffer?> look(RtcMedia media, {AppState? app}) async {
    if (!here) return null;
    final way = await _way(media.speaker.value).catchError((_) => const MusicWay(MusicTo.none, 0));
    if (way.to != MusicTo.callHeadset || putAway(app).contains(way.device) || media.input.isNotEmpty) return null;
    final mic = await _mic();
    if (mic == null || mic.systemOwn || !mic.bluetoothOwn) return null;
    return (headset: way.device, mic: mic);
  }

  /// Makes [mic] the system's own microphone, for every app on this computer, as System Settings › Sound does
  /// (MusicOut.useMic): the call, talking through the system's own, follows it, and the headset, its microphone let go
  /// of, plays as it should again. The call's WebRTC is not told a microphone, and nothing is kept in Settings › Voice
  /// and video: a Mac's call without Apple's voice processing, as a call is unless "Lower other sounds in calls" is on,
  /// can be told no microphone but the system's own (lib/voice/rtc.dart: one chosen in it stopped the call's sound
  /// until it ended, measured 2026-12-04). Throws [MicNotSwitched] where the system would not.
  static Future<void> use(OwnMic mic) async {
    final test = useForTest;
    final status = test != null ? await test(mic) : await ChannelSink.channel.invokeMethod<int>('useMic', {'device': mic.id}) ?? -1;
    if (status != 0) throw MicNotSwitched(status);
  }
}
