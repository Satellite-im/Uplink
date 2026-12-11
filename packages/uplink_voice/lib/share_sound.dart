/// The sound of a shared screen as this device takes and sends it (GMFB-63): a PC's, a track flutter_webrtc makes
/// beside the screen's own ([TrackShareSound]); a Mac's, a Core Audio tap of the app's own making
/// ([MacShareSound], macos/Runner/ScreenSound.swift on `ghost/screen_sound`). Each viewer who asks gets a connection
/// that only sends it. Who asks, and the viewer's side, are the app's (its lib/voice/screen_sound.dart).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'media.dart';
import 'rtc.dart';

/// How a share's sound is sent: Opus in stereo, with none of its bits spent on saying things twice.
const shareSoundKbps = 256;
String shareSoundOpus(String sdp) => highestOpus(sdp, kbps: shareSoundKbps, fec: false);

/// A sound that flutter_webrtc made a track of (a PC's, with its screen): each viewer gets a connection that only
/// sends it. Nothing native of this app's: the track is the plugin's own, and so are the connections.
class TrackShareSound implements ShareSoundSource {
  TrackShareSound(this.track);
  final MediaStreamTrack track;

  @override
  void Function(String id, Map<String, dynamic> candidate)? onCandidate;
  @override
  void Function(String id, String state)? onState;

  final Map<String, RTCPeerConnection> _links = {};
  bool _ended = false;

  @override
  Future<String?> offer(String id, {required List<Map<String, Object>> servers, required bool relayOnly}) async {
    if (_ended) return null;
    await close(id);
    final pc = await RtcMedia.make({'iceServers': servers, 'sdpSemantics': 'unified-plan', if (relayOnly) 'iceTransportPolicy': 'relay'});
    // Ended while it was being made.
    if (_ended) {
      await pc.close();
      return null;
    }
    _links[id] = pc;
    pc.onIceCandidate = (c) {
      if (c.candidate != null && identical(_links[id], pc)) onCandidate?.call(id, {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex});
    };
    pc.onConnectionState = (s) {
      if (!identical(_links[id], pc)) return;
      onState?.call(id, switch (s) {
        RTCPeerConnectionState.RTCPeerConnectionStateConnected => 'connected',
        RTCPeerConnectionState.RTCPeerConnectionStateFailed => 'failed',
        RTCPeerConnectionState.RTCPeerConnectionStateClosed => 'closed',
        _ => 'connecting',
      });
    };
    try {
      final way = await pc.addTransceiver(
        track: track,
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendOnly, streams: const [], sendEncodings: [RTCRtpEncoding(maxBitrate: shareSoundKbps * 1000)]),
      );
      RtcMedia.note(pc, way.sender);
      final made = await pc.createOffer();
      final sdp = shareSoundOpus(made.sdp ?? '');
      await pc.setLocalDescription(RTCSessionDescription(sdp, 'offer'));
      return sdp;
    } catch (e) {
      debugPrint('screen sound: no connection to $id: $e');
      await close(id);
      return null;
    }
  }

  @override
  Future<bool> answer(String id, String sdp) async {
    final pc = _links[id];
    if (pc == null) return false;
    try {
      await pc.setRemoteDescription(RTCSessionDescription(shareSoundOpus(sdp), 'answer'));
      return true;
    } catch (e) {
      debugPrint('screen sound: $id\'s answer not taken: $e');
      return false;
    }
  }

  @override
  Future<void> candidate(String id, Map<String, dynamic> c) async {
    try {
      await _links[id]?.addCandidate(RTCIceCandidate(c['candidate'] as String?, c['sdpMid'] as String?, (c['sdpMLineIndex'] as num?)?.toInt()));
    } catch (_) {}
  }

  @override
  Future<void> close(String id) async {
    final pc = _links.remove(id);
    if (pc == null) return;
    await RtcMedia.closeConnection(pc).catchError((_) {});
    await pc.dispose().catchError((_) {});
  }

  @override
  Future<void> end() async {
    _ended = true;
    for (final id in _links.keys.toList()) {
      await close(id);
    }
  }
}

/// A Mac's: its native half takes what the Mac plays (a Core Audio tap of everything but this app's own sound) and makes
/// the connections, as it does for a call's music (macos/Runner/ScreenSound.swift, the `ghost/screen_sound` channel).
/// flutter_webrtc gives a Mac no sound with a captured screen.
class MacShareSound implements ShareSoundSource {
  MacShareSound._();
  static const channel = MethodChannel('ghost/screen_sound');

  /// The one there is: what the native half says is for it.
  static MacShareSound? _now;

  /// Whether this Mac can (macOS 14.4 or later).
  static Future<bool> able() async {
    try {
      return await channel.invokeMethod<bool>('able') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Begins taking what the Mac plays; null where it could not be (the native half says why, in the log).
  static Future<MacShareSound?> begin() async {
    try {
      final why = await channel.invokeMethod<String>('begin');
      if (why != null) {
        debugPrint('screen sound: $why');
        return null;
      }
    } catch (e) {
      debugPrint('screen sound: not begun: $e');
      return null;
    }
    final made = _now = MacShareSound._();
    channel.setMethodCallHandler((call) async {
      final now = _now;
      final a = call.arguments is Map ? (call.arguments as Map).cast<String, Object?>() : const <String, Object?>{};
      if (now == null) return;
      switch (call.method) {
        case 'ice':
          now.onCandidate?.call('${a['id']}', {'candidate': a['candidate'], 'sdpMid': a['sdpMid'], 'sdpMLineIndex': a['sdpMLineIndex']});
        case 'link':
          now.onState?.call('${a['id']}', '${a['state']}');
      }
    });
    return made;
  }

  @override
  void Function(String id, Map<String, dynamic> candidate)? onCandidate;
  @override
  void Function(String id, String state)? onState;

  bool get _mine => identical(_now, this);

  @override
  Future<String?> offer(String id, {required List<Map<String, Object>> servers, required bool relayOnly}) async {
    if (!_mine) return null;
    try {
      return await channel.invokeMethod<String>('offer', {'id': id, 'servers': servers, 'relay': relayOnly});
    } catch (e) {
      debugPrint('screen sound: no connection to $id: $e');
      return null;
    }
  }

  @override
  Future<bool> answer(String id, String sdp) async {
    if (!_mine) return false;
    try {
      return await channel.invokeMethod<bool>('answer', {'id': id, 'sdp': sdp}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> candidate(String id, Map<String, dynamic> c) async {
    if (!_mine) return;
    try {
      await channel.invokeMethod<void>('ice', {'id': id, ...c});
    } catch (_) {}
  }

  @override
  Future<void> close(String id) async {
    if (!_mine) return;
    try {
      await channel.invokeMethod<void>('close', {'id': id});
    } catch (_) {}
  }

  /// Ends the tap and every connection. Another begun since is not this one's to end.
  @override
  Future<void> end() async {
    if (!_mine) return;
    _now = null;
    try {
      await channel.invokeMethod<void>('end');
    } catch (_) {}
  }
}
