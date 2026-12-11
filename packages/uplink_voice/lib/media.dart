/// What a call's media is to the call that uses it, and what it says it needs: the connection to each other person
/// ([VoicePeer]), the microphone, camera and screen ([VoiceMedia], [ScreenMedia], [CameraMedia]), the sound of a shared
/// screen ([ShareSoundSource]), and how each sound and picture arrives ([SoundMedia], [PictureMedia]). rtc.dart's
/// RtcMedia is all of them; the app's call (its lib/voice/voice.dart, VoiceSession) asks them, and a test's stand-in
/// may be any. With how Opus and the picture are asked for at their best ([highestOpus], [videoFor]).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show MediaStream;

/// One other person's connection in a call: what WebRTC needs said between the two, said through the channel.
abstract class VoicePeer {
  /// This side's offer, as SDP.
  Future<String> makeOffer();

  /// Takes their offer; this side's answer, as SDP.
  Future<String> takeOffer(String sdp);
  Future<void> takeAnswer(String sdp);
  Future<void> addCandidate(Map<String, dynamic> candidate);
  Future<void> close();
}

/// Media whose connections say when they fail, and can be made to go through the relay alone (lib/voice/rtc.dart).
///
/// Matt, 2026-11-21: "Sometimes calls are not negotiating in voice chats and I can't connect to another person, if p2p
/// fails please connect over voice through the relay", then "Try to negotiate over the relay first". Where the hub
/// handed out a relay (relay/lib/turn.dart), a connection starts through it alone ([relayOnly]): that connects
/// wherever the relay itself can be reached, whatever the routers between the two. Where that fails ([onFailed]: no
/// way through, or not connected in time), the side that offered starts over once trying every path at once (direct,
/// and the relay too) (VoiceSession._failed). With no relay handed out it is the other way round: every path first,
/// then the relay alone if one has been handed out since.
abstract class FallbackMedia implements VoiceMedia {
  /// The connection to [id], made anew: [onCandidate] is told each way to connect it finds, to pass on to them.
  VoicePeer peerWith(String id, {required void Function(Map<String, dynamic> candidate) onCandidate, required void Function() onFailed, bool relayOnly = false});

  /// Whether a relay for calls was handed out (no point starting over through it otherwise).
  bool get hasRelay;
}

/// The screens and windows a computer last listed for sharing, as they stand now (GMFB-103, tintin, Windows 0.13.7:
/// "preview isn't instant it takes 4-5 seconds"): Windows sends each one's picture a moment after the list, so the
/// picker (lib/ui/screen_share.dart) is told the moment one comes, or a window comes or goes, and draws them from
/// [held] then, not at its next asking. Set by the media that lists them (lib/voice/rtc.dart).
abstract final class ScreenList {
  /// Told as a picture, a window or a screen comes or goes.
  static final changed = ValueNotifier<int>(0);

  /// What is held now; null where nothing lists screens (a phone, a test).
  static List<ScreenSource> Function()? held;
}

/// Media that can share this device's screen in a call (GMFB-27; lib/voice/rtc.dart). Apart from [VoiceMedia] so the
/// stand-ins in tests need not.
abstract class ScreenMedia {
  /// This device can capture its screen: a computer, or Android.
  bool get screenSupported;

  /// What can be shared on a computer: each screen and window, with a picture of it. Empty on a phone, where the
  /// system asks what to share itself.
  Future<List<ScreenSource>> screenSources();

  /// Starts sharing [source] (a screen or window from [screenSources]; the system's choice on a phone), or stops.
  /// [onEnded] is told if it stops from outside the app. False when nothing was started.
  Future<bool> setScreen(bool on, {String? source, void Function()? onEnded});

  /// The screen this device is sending while it shares, for its own preview.
  ValueListenable<MediaStream?> get localScreen;
}

/// The sound of what this device shares (GMFB-63), and the connections that send it: one to each viewer who asked
/// (lib/voice/screen_sound.dart says how it is asked for and by whom).
abstract class ShareSoundSource {
  /// A connection to [id], made anew, and its offer; null where it could not be made.
  Future<String?> offer(String id, {required List<Map<String, Object>> servers, required bool relayOnly});
  Future<bool> answer(String id, String sdp);
  Future<void> candidate(String id, Map<String, dynamic> c);
  Future<void> close(String id);

  /// Ends all of it: no connection left. The sound itself is the share's, and ends with it.
  Future<void> end();

  void Function(String id, Map<String, dynamic> candidate)? onCandidate;

  /// How a connection stands: `connected`, `failed`, `closed`, or anything between.
  void Function(String id, String state)? onState;
}

/// Media that can send what the computer plays with its shared screen (GMFB-63; lib/voice/screen_sound.dart). Apart
/// from [ScreenMedia] so the stand-ins in tests, and the builds from before it, need not.
abstract class ScreenSoundMedia {
  /// Whether this device can: a PC, and a Mac from macOS 14.4.
  Future<bool> screenSoundSupported();

  /// Whether the next share is to take the computer's sound too. Set before [ScreenMedia.setScreen] starts one.
  set screenWithSound(bool on);

  /// The sound of the share there is, and the connections that send it; null while it shares none.
  ShareSoundSource? get screenSound;
}

/// A screen or window that can be shared, as a computer lists them.
@immutable
class ScreenSource {
  const ScreenSource({required this.id, required this.name, required this.window, this.thumbnail});
  final String id;
  final String name;

  /// A window, not a whole screen.
  final bool window;

  /// A JPEG of it, where the system gave one.
  final Uint8List? thumbnail;
}

/// Media whose camera can be turned to the other side of a phone (GMFB-57, Kevin: "Add a button to flip camera on
/// mobile versions"; lib/voice/rtc.dart). Apart from [VoiceMedia] so the stand-ins in tests need not.
abstract class CameraMedia {
  /// This device has a front and a back camera to change between: an Android phone or an iPhone.
  bool get canFlipCamera;

  /// The camera is, or will next be, the one on the back: what it sees is not drawn mirrored. Kept while video is off,
  /// so turning video on again in the same call opens the camera it was.
  bool get backCamera;

  /// Changes to the other camera. The picture each connection sends stays the one it is, so nothing is asked of them.
  Future<void> flipCamera();
}

/// This device's microphone and camera, and the connections to the others (lib/voice/rtc.dart).
abstract class VoiceMedia {
  /// How loud each one is now, 0 to 1: `me` for this device's microphone, and each other member by id. What the
  /// call's faces ripple with while someone talks.
  ValueListenable<Map<String, double>> get levels;
  Future<void> start();
  Future<void> stop();
  set muted(bool on);
  set deafened(bool on);
  Future<void> setVideo(bool on);

  /// How loud [id] is played on this device, 0 to 2 (1 as they send it), and whether they are silenced for this
  /// device alone (Matt, 2026-11-15: "press and hold on a user to habe options like muting changing volume levels for
  /// that user").
  void setPeerVolume(String id, double volume);
  void setPeerMuted(String id, bool muted);
  VoicePeer peer(String id, {required void Function(Map<String, dynamic> candidate) onCandidate});
}

/// every few seconds). lib/voice/rtc.dart's is one; a test's may be.
abstract class LinkedMedia {
  /// true: through. false: not through yet, or lost and trying by itself. null: no connection, or one that failed.
  bool? linkUp(String id);
}

/// Media that can play each person at a gain for where they stand in an open space, under their own volume
/// (lib/voice/open_space.dart). lib/voice/rtc.dart's is one; a test's may be.
abstract class PlacedMedia {
  /// 0 to 1; 1 takes it away.
  void setPlaceGain(String id, double gain);
}

/// Someone's sound as it arrives on this device: the received track carrying it, and a mark of the connection it came
/// on. A connection made again brings a track with the same id (the id is their microphone's), so the mark is what
/// says it is a new one.
typedef VoiceSound = ({String track, int link});

/// Media that can say which track each other member's sound arrives on, for a recording to tap
/// (lib/voice/recorder.dart; GMFB-52). lib/voice/rtc.dart's is one; a test's may be.
abstract class SoundMedia {
  /// Each other member's sound by their id, while there is a connection that has brought one.
  ValueListenable<Map<String, VoiceSound>> get sounds;
}

/// Media that can say which track each picture in the call is on, for a recording that takes video to draw
/// (lib/voice/recording_video.dart; GMFB-42). lib/voice/rtc.dart's is one; a test's may be.
abstract class PictureMedia {
  /// Each other member's picture by their id, their camera or their screen: the received track and its connection's
  /// mark, as [SoundMedia.sounds] says their sound. There from when their connection brings one, whether or not they
  /// are sending anything on it.
  Map<String, VoiceSound> get pictures;

  /// What this device sends as its picture now: its screen while it shares, else its camera while video is on; null
  /// while it sends none.
  ({String track, bool screen})? get ownPicture;

  /// Tells when [pictures] or [ownPicture] may have changed.
  Listenable get pictureChanges;
}

/// How each copy of this device's picture is sent, by how many others are in the call (tool/voicebench, 2026-11-15:
/// each connection encodes its own copy, so at 1080p for everyone three or more people fell to a frame a second).
/// Alone with one other it is the camera's full 1080p at up to 12 Mb/s; with more, a smaller copy to each, and under
/// load a little resolution goes before the frame rate does. Sound is always Opus at 510 kb/s.
({double scale, int bitrate, String preference}) videoFor(int others) => switch (others) {
      <= 1 => (scale: 1.0, bitrate: 12000000, preference: 'balanced'),
      2 => (scale: 1.5, bitrate: 4000000, preference: 'balanced'),
      3 || 4 => (scale: 2.0, bitrate: 2000000, preference: 'balanced'),
      _ => (scale: 3.0, bitrate: 1000000, preference: 'balanced'),
    };

/// [sdp] with Opus asked for at its highest: full band at 48 kHz, stereo both ways, 510 kb/s, constant bit rate,
/// no discontinuous transmission, with forward error correction kept for lost packets.
String highestOpus(String sdp, {int kbps = 510, bool stereo = true, bool fec = true}) {
  final lines = sdp.split('\r\n');
  final opus = RegExp(r'^a=rtpmap:(\d+) opus/48000', caseSensitive: false);
  final payloads = {for (final l in lines) if (opus.hasMatch(l)) opus.firstMatch(l)!.group(1)!};
  if (payloads.isEmpty) return sdp;
  final want = {'minptime': '10', 'useinbandfec': fec ? '1' : '0', 'stereo': stereo ? '1' : '0', 'sprop-stereo': stereo ? '1' : '0', 'maxaveragebitrate': '${kbps * 1000}', 'maxplaybackrate': '48000', 'cbr': '1', 'usedtx': '0'};
  final out = <String>[];
  final fmtpDone = <String>{};
  // Each Opus payload's fmtp line is rewritten with these on top of what it had; a payload with no fmtp line gets one
  // straight after its rtpmap.
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    final fmtp = RegExp(r'^a=fmtp:(\d+) (.*)$').firstMatch(l);
    if (fmtp != null && payloads.contains(fmtp.group(1))) {
      final params = <String, String>{};
      for (final kv in fmtp.group(2)!.split(';')) {
        final at = kv.indexOf('=');
        if (at > 0) params[kv.substring(0, at).trim()] = kv.substring(at + 1).trim();
      }
      params.addAll(want);
      out.add('a=fmtp:${fmtp.group(1)} ${params.entries.map((e) => '${e.key}=${e.value}').join(';')}');
      fmtpDone.add(fmtp.group(1)!);
      continue;
    }
    out.add(l);
    final rtp = opus.firstMatch(l);
    if (rtp != null && !lines.any((x) => x.startsWith('a=fmtp:${rtp.group(1)} '))) {
      out.add('a=fmtp:${rtp.group(1)} ${want.entries.map((e) => '${e.key}=${e.value}').join(';')}');
      fmtpDone.add(rtp.group(1)!);
    }
  }
  return out.join('\r\n');
}
