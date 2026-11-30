import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';

/// The app's interface sounds: the Satellite HUD set (Matt, 2026-11-30: "I'd like you to generate sounds with
/// elevenlabs ... I want the sounds to have a similar prompt so they all maintain the same kind of themes and general
/// vibe"), one sound for each thing he listed and nothing else ("remove sounds that we don't have listed"). Made with
/// ElevenLabs' sound effects (v3), every prompt starting "Minimal UI sound for a futuristic messaging app called
/// Uplink. Sleek sci-fi interface, a spacecraft heads-up display...", and picked by him take by take. Some were then cut
/// from his picks: unmute is mute's two notes the other way round at twice the speed, undeafen and stream ended are
/// deafen and stream started turned around, push to talk on and off are the two tones of one take, and a notification
/// is one of the new-message takes.
///
/// Everything but ringing and a new message plays at a third of its loudness unless changed ("for most UI sounds
/// (outside of calling and new messages) play them at 33% volume by default"): Settings › Sounds.
///
/// The files are WAV in assets/sounds/, scaled here to the loudness wanted and handed to the device's own player on
/// "ghost/sound" (android Sounds.kt, macos Sounds.swift, windows sounds.cpp), so the phone, the Mac and Windows play
/// them alike. On Android a notification's sound is its channel's (Notifier.kt, notify_message_hud.ogg, the new
/// message sound).
enum UiSound {
  // Calls
  ringIn('incoming-call'),
  ringOut('outgoing-call'),
  mute('mute'),
  unmute('unmute'),
  deafen('deafen'),
  undeafen('undeafen'),
  userJoined('user-joined'),
  connected('connected'),
  disconnected('disconnected'),
  userMoved('user-moved'),
  pushToTalkOn('ptt-on'),
  pushToTalkOff('ptt-off'),
  streamStarted('stream-started'),
  streamEnded('stream-ended'),
  // Messages
  messageIn('new-message'),
  messageFailed('error'),
  notification('notification');

  const UiSound(this.file);

  /// Its file's name in assets/sounds/, without the ending.
  final String file;

  /// Ringing and a new message: at their full loudness.
  bool get loud => this == messageIn || this == ringIn;
}

/// Plays the interface sounds, and holds the person's choices about them (on or off, how loud the quieter ones are).
class Sounds {
  Sounds._();
  static final Sounds instance = Sounds._();

  static const _channel = MethodChannel('ghost/sound');

  /// The loudness of every sound but ringing and a new message, unless changed: a third.
  static const quietDefault = 33;

  AppState? _app;

  /// The sound files read so far, by name, as they are in the app's assets.
  final Map<String, Uint8List> _files = {};

  /// The sound playing over and over now, where one is.
  UiSound? _looping;

  /// Given the app's choices, once they are read. Until then every sound is on, at its defaults.
  void start(AppState app) => _app = app;

  // None in a browser (lib/web), which has nothing behind the sounds' channel yet: no file is fetched for one there,
  // and Settings has no Sounds page.
  bool get on => !kIsWeb && (_app?.flag('sounds', fallback: true) ?? true);
  void setOn(bool v) => _app?.setFlag('sounds', v);

  /// The loudness of the quieter sounds, 0 to 100.
  int get quiet => int.tryParse(_app?.choice('sound_quiet', '$quietDefault') ?? '') ?? quietDefault;

  void setQuiet(int v) => _app?.set('sound_quiet', '${v.clamp(0, 100)}');

  /// Played once, at its loudness.
  void play(UiSound s) {
    if (!on) return;
    unawaited(_play(s.file, s.loud ? 1 : quiet / 100, loop: false));
  }

  /// Played over and over until [stopLoop] (ringing, in and out).
  void loop(UiSound s) {
    if (!on || _looping == s) return;
    _looping = s;
    unawaited(_play(s.file, s.loud ? 1 : quiet / 100, loop: true));
  }

  /// Stops what is playing over and over; with [only], just where it is that sound.
  void stopLoop([UiSound? only]) {
    if (_looping == null || (only != null && _looping != only)) return;
    _looping = null;
    unawaited(_channel.invokeMethod<void>('stop').catchError((_) {}));
  }

  /// The speaker or headset chosen for calls (Settings › Voice and video), which the ring and every other sound play
  /// through too; empty for the system's own. The Mac's player plays through it (Sounds.swift); the others' through
  /// the system's own.
  String get output => _app?.choice('voice_output', '') ?? '';

  /// Reads the file (once), scales it to [volume] (0 to 1) and hands it to the device's player.
  Future<void> _play(String name, double volume, {required bool loop}) async {
    if (volume <= 0) return;
    try {
      final wav = _files[name] ??= (await rootBundle.load('assets/sounds/$name.wav')).buffer.asUint8List();
      await _channel.invokeMethod<void>('play', {'name': name, 'bytes': scaled(wav, volume), 'loop': loop, 'output': output});
    } catch (_) {
      // No player on this device, or no file: the app goes on quietly.
    }
  }

  /// [wav] (16-bit PCM) at [volume] of its loudness: the samples multiplied, so every device plays it alike.
  @visibleForTesting
  static Uint8List scaled(Uint8List wav, double volume) {
    if (volume >= 0.999) return wav;
    final out = Uint8List.fromList(wav);
    final data = ByteData.sublistView(out);
    // The chunks after the header: scale only what is in "data".
    var at = 12;
    while (at + 8 <= out.length) {
      final id = String.fromCharCodes(out.sublist(at, at + 4));
      final size = data.getUint32(at + 4, Endian.little);
      if (id == 'data') {
        final end = (at + 8 + size).clamp(0, out.length);
        for (var i = at + 8; i + 1 < end; i += 2) {
          data.setInt16(i, (data.getInt16(i, Endian.little) * volume).round().clamp(-32768, 32767), Endian.little);
        }
        break;
      }
      // A chunk of odd length has a byte of padding after it.
      at += 8 + size + (size & 1);
    }
    return out;
  }
}
