/// A call's recording as the recorder and its mixer work on it: what one kept on the device is ([Recording]), each
/// voice's waveform and level as it is written ([RecordingMeter]), the mixer's faders, mutes and solos and every move
/// made to them ([RecordingMix]), what the timeline and mixer draw from ([RecordingDesk]), and the mix itself
/// ([mixPcm]). The recorder that taps a call (the app's CallRecorder, lib/voice/recorder.dart) and the player of a
/// kept one (its RecordingPlayback) are the app's.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// One recording kept on this device.
@immutable
class Recording {
  const Recording({required this.id, required this.path, required this.space, required this.at, required this.seconds, required this.people, this.by = '', this.seed = '', this.markers = const [], this.mixedFrom, this.video = false});

  final String id;

  /// The MP4.
  final String path;

  /// The space's name, as it was.
  final String space;
  final DateTime at;
  final int seconds;

  /// Whose voices are in it, by name, in the file's track order (after the mix).
  final List<String> people;

  /// Who made it.
  final String by;

  /// The space's seed, to send it to that space's chat.
  final String seed;

  /// The moments its maker marked while recording, in seconds from its start.
  final List<double> markers;

  /// The recording this one was mixed again from in the mixer (lib/voice/recording_playback.dart); null for one made
  /// in a call.
  final String? mixedFrom;

  /// It has a track of video after its voices: the call's cameras and shared screens (GMFB-42).
  final bool video;

  Map<String, Object?> toJson() => {'id': id, 'path': path, 'space': space, 'at': at.millisecondsSinceEpoch, 'seconds': seconds, 'people': people, 'by': by, 'seed': seed, if (markers.isNotEmpty) 'markers': markers, 'from': ?mixedFrom, if (video) 'video': true};

  static Recording? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['path'] is! String || j['at'] is! int) return null;
    return Recording(
      id: j['id'] as String,
      path: j['path'] as String,
      space: '${j['space'] ?? ''}',
      at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      seconds: (j['seconds'] as num?)?.toInt() ?? 0,
      people: [for (final p in (j['people'] as List? ?? const [])) '$p'],
      by: '${j['by'] ?? ''}',
      seed: '${j['seed'] ?? ''}',
      markers: [for (final m in (j['markers'] as List? ?? const [])) if (m is num) m.toDouble()],
      mixedFrom: j['from'] is String ? j['from'] as String : null,
      video: j['video'] == true,
    );
  }
}

/// How loud each voice is as it is recorded, a tenth of a second at a time: read from the files the native half
/// writes (48 kHz mono 16-bit, kept in step by the clock), so the recording's panel can draw each track's waveform as
/// it grows (lib/ui/recording_float.dart; Matt, 2026-11-20: "show the different audio tracks being recorded and the
/// sound waves from each audio track").
class RecordingMeter extends ChangeNotifier {
  /// Samples in one step of the waveform: a tenth of a second.
  static const step = 4800;

  /// Steps a second.
  static const perSecond = 10;

  /// Samples in what a meter shows as "now": a twentieth of a second, so a meter moves as the voice does.
  static const window = 2400;

  /// At or over this a sample is at the top of what the file holds: the voice is clipping.
  static const clipAt = 0.985;

  /// Each voice's loudness by step, 0 to 1 (the loudest sample in it), from the recording's start.
  final Map<String, List<double>> levels = {};

  /// How many bytes of each voice's file have gone into [levels] already.
  final Map<String, int> _read = {};

  /// Each voice now (Matt, 2026-11-20: "show audio tracks being recorded in real time with meters and whatnot as well
  /// as voice level changing"): the loudest sample and the average power (RMS) of the newest twentieth of a second
  /// written, both 0 to 1 as the file holds them, before any fader. Zero for a voice that has stopped being written.
  final Map<String, ({double peak, double rms})> now = {};

  /// Each file's length at the last look: one that hasn't grown since has stopped being written.
  final Map<String, int> _length = {};

  /// Voices that have clipped since the lamp was last cleared ([clearClip]).
  final Set<String> clipped = {};

  /// Forgets everything read, for a new recording or after one stops.
  void clear() {
    levels.clear();
    _read.clear();
    now.clear();
    _length.clear();
    clipped.clear();
    notifyListeners();
  }

  /// Puts a voice's clip lamp out (all of them where [key] is null).
  void clearClip([String? key]) {
    if (key == null ? clipped.isEmpty : !clipped.remove(key)) return;
    if (key == null) clipped.clear();
    notifyListeners();
  }

  /// Reads what has been written to each of [files] (a voice's key and its file) since the last look: whole steps
  /// for the waveform, and the newest [window] for the meters.
  void read(Map<String, String> files) {
    var any = false;
    for (final e in files.entries) {
      final f = File(e.value);
      if (!f.existsSync()) continue;
      final length = f.lengthSync();
      final from = _read[e.key] ?? 0;
      final grew = length != (_length[e.key] ?? -1);
      _length[e.key] = length;
      RandomAccessFile? raf;
      try {
        // Now: the newest window, or silence where nothing has been written since the last look.
        final was = now[e.key];
        if (grew && length >= 2) {
          raf = f.openSync();
          // Two bytes a sample; `& ~1` keeps the read on a whole sample where the file ends mid-write.
          final take = (length < window * 2 ? length : window * 2) & ~1;
          raf.setPositionSync((length - take) & ~1);
          final d = ByteData.sublistView(raf.readSync(take));
          var peak = 0;
          var sum = 0.0;
          final n = d.lengthInBytes ~/ 2;
          for (var i = 0; i < n; i++) {
            final v = d.getInt16(i * 2, Endian.little);
            final a = v.abs();
            if (a > peak) peak = a;
            sum += v * v;
          }
          final level = (peak: peak / 32768, rms: n == 0 ? 0.0 : math.sqrt(sum / n) / 32768);
          now[e.key] = level;
          if (level.peak >= clipAt && clipped.add(e.key)) any = true;
          if (was != level) any = true;
        } else if (was != null && (was.peak != 0 || was.rms != 0)) {
          now[e.key] = (peak: 0, rms: 0);
          any = true;
        }
        // Whole steps only: what is past the last whole one is read next time.
        final whole = ((length - from) ~/ (step * 2)) * step * 2;
        if (whole <= 0) continue;
        raf ??= f.openSync();
        raf.setPositionSync(from);
        final bytes = raf.readSync(whole);
        final d = ByteData.sublistView(bytes);
        final out = levels.putIfAbsent(e.key, () => <double>[]);
        for (var at = 0; at + step * 2 <= bytes.length; at += step * 2) {
          var peak = 0;
          for (var i = at; i < at + step * 2; i += 2) {
            final v = d.getInt16(i, Endian.little).abs();
            if (v > peak) peak = v;
          }
          out.add(peak / 32768);
        }
        _read[e.key] = from + bytes.length;
        any = true;
      } finally {
        raf?.closeSync();
      }
    }
    if (any) notifyListeners();
  }

  /// A recording opened again (lib/voice/recording_playback.dart): every voice's whole waveform at once.
  void load(Map<String, List<double>> all) {
    clear();
    levels.addAll(all);
    notifyListeners();
  }

  /// Each voice's level at the playhead of a recording opened again; a voice at the top lights its clip lamp.
  void at(Map<String, ({double peak, double rms})> given) {
    var any = false;
    for (final e in given.entries) {
      if (now[e.key] != e.value) any = true;
      now[e.key] = e.value;
      if (e.value.peak >= clipAt && clipped.add(e.key)) any = true;
    }
    if (any) notifyListeners();
  }

  /// [levels] as given, for a picture or a test; [live] is each voice now where it is not its last step.
  @visibleForTesting
  void seed(Map<String, List<double>> given, {Map<String, ({double peak, double rms})>? live, Set<String> clipping = const {}}) {
    levels
      ..clear()
      ..addAll(given);
    now
      ..clear()
      ..addAll(live ?? {for (final e in given.entries) e.key: (peak: e.value.isEmpty ? 0.0 : e.value.last, rms: e.value.isEmpty ? 0.0 : e.value.last * 0.6)});
    clipped
      ..clear()
      ..addAll(clipping);
    notifyListeners();
  }
}

/// A point where a voice's loudness in the mix changes: from [sample] of the recording on it is [gain] (0 silent, 1
/// as recorded, up to [RecordingMix.most]).
typedef GainPoint = ({int sample, double gain});

/// The recording's mixer (Matt, 2026-11-20: "voice level changing and more"): how loud each voice is in the track of
/// everyone mixed, its fader, and whether it is muted or soloed there. Moved while recording, the mix follows as it
/// was moved: each change is kept with the moment it was made and played back into the mix when the recording stops
/// ([mixPcm]). Each person's own track is left as it was recorded, so the recording can always be mixed again.
class RecordingMix extends ChangeNotifier {
  /// The most a fader gives: twice as loud, +6 dB.
  static const most = 2.0;

  final Map<String, double> _fader = {};
  final Set<String> _muted = {};
  final Set<String> _solo = {};

  /// Each voice's changes of loudness in the mix, in order of sample.
  final Map<String, List<GainPoint>> _points = {};

  /// Goes up with every change, for whoever keeps something worked out from the points.
  int revision = 0;

  /// How loud [key] was in the mix at [sample] of the recording.
  double gainAt(String key, int sample) {
    var g = 1.0;
    for (final p in _points[key] ?? const <GainPoint>[]) {
      if (p.sample > sample) break;
      g = p.gain;
    }
    return g;
  }

  /// A voice's fader, 0 to [most]; 1 where it has not been moved.
  double fader(String key) => _fader[key] ?? 1;
  bool muted(String key) => _muted.contains(key);
  bool soloed(String key) => _solo.contains(key);
  bool get anySolo => _solo.isNotEmpty;

  /// How loud a voice is in the mix now: its fader, or nothing while it is muted or another voice is soloed.
  double gain(String key) => _muted.contains(key) || (_solo.isNotEmpty && !_solo.contains(key)) ? 0 : fader(key);

  /// Every change made to [key]'s loudness in the mix, in order; empty where it was never other than as recorded.
  List<GainPoint> points(String key) => List.unmodifiable(_points[key] ?? const <GainPoint>[]);

  /// Back to every voice as recorded, with no changes kept.
  void clear() {
    _fader.clear();
    _muted.clear();
    _solo.clear();
    _points.clear();
    revision++;
    notifyListeners();
  }

  /// Sets [key]'s fader at [sample] of the recording.
  void setFader(String key, double value, int sample, {Iterable<String> among = const []}) {
    final v = value.clamp(0.0, most).toDouble();
    if (v == fader(key)) return;
    _change(sample, [key, ...among], () => v == 1 ? _fader.remove(key) : _fader[key] = v);
  }

  /// Mutes or unmutes [key] in the mix at [sample].
  void setMuted(String key, bool on, int sample, {Iterable<String> among = const []}) {
    if (on == muted(key)) return;
    _change(sample, [key, ...among], () => on ? _muted.add(key) : _muted.remove(key));
  }

  /// Solos [key] at [sample]: while any voice is soloed only the soloed are in the mix, so every one of [among] (the
  /// voices there are) may change.
  void setSolo(String key, bool on, int sample, {Iterable<String> among = const []}) {
    if (on == soloed(key)) return;
    _change(sample, [key, ...among], () => on ? _solo.add(key) : _solo.remove(key));
  }

  /// Makes a change and writes down each of [keys] whose loudness in the mix it moved.
  void _change(int sample, Iterable<String> keys, void Function() make) {
    final all = keys.toSet();
    final before = {for (final k in all) k: gain(k)};
    make();
    for (final k in all) {
      final g = gain(k);
      if (g == before[k]) continue;
      final list = _points.putIfAbsent(k, () => <GainPoint>[]);
      final at = sample < 0 ? 0 : sample;
      // A fader dragged makes many changes in a moment: one at the same place replaces the last.
      if (list.isNotEmpty && list.last.sample >= at) {
        list[list.length - 1] = (sample: list.last.sample, gain: g);
      } else {
        list.add((sample: at, gain: g));
      }
    }
    revision++;
    notifyListeners();
  }
}

/// What the recording's timeline and mixer draw from and move (lib/ui/recording_float.dart): the recording being made
/// ([CallRecorder]), or one kept on this device opened again to play and mix ([RecordingPlayback]).
abstract interface class RecordingDesk implements Listenable {
  /// Each voice's waveform, and its level now (live: as it is written; played: at the playhead).
  RecordingMeter get meter;

  /// Each voice's fader, mute and solo in the mix.
  RecordingMix get mix;

  /// The voices, in the file's order after the mix.
  List<({String key, String name, bool live})> get tracks;

  /// The moments marked, in seconds from the start.
  List<double> get markers;

  /// Moves the voice [key]'s fader, mutes it, or solos it, from now on in the mix.
  void setFader(String key, double value);
  void setMuted(String key, bool on);
  void setSolo(String key, bool on);
}

/// Mixes [inputs] (48 kHz mono 16-bit files, the shorter ones read as silence past their end) into [out], each voice at
/// its own loudness and the sum held under clipping.
///
/// [gains] gives, for each input in order, the changes made to its loudness while it was recorded (RecordingMix): it
/// is as recorded until its first point, then each point's gain from that sample on, reached over a hundredth of a
/// second so a mute or a fader's move is never a click. An input with no points, or no [gains] at all, is as recorded.
void mixPcm(List<String> inputs, String out, {List<List<GainPoint>>? gains}) {
  final files = [for (final p in inputs) File(p).openSync()];
  final sink = File(out).openSync(mode: FileMode.write);
  // Where each input is in its points, and how loud it is and is heading.
  // Samples a full swing of gain takes: a hundredth of a second.
  const ramp = 480;
  final next = List<int>.filled(inputs.length, 0);
  final at = List<double>.filled(inputs.length, 1);
  final goal = List<double>.filled(inputs.length, 1);
  try {
    const block = 48000; // A second at a time.
    var done = 0;
    while (true) {
      final reads = [for (final f in files) f.readSync(block * 2)];
      final longest = reads.fold<int>(0, (n, b) => b.length > n ? b.length : n);
      if (longest == 0) break;
      final n = longest ~/ 2;
      final sum = Float64List(n);
      for (var f = 0; f < reads.length; f++) {
        final b = reads[f];
        final d = ByteData.sublistView(b);
        final points = gains != null && f < gains.length ? gains[f] : const <GainPoint>[];
        final has = b.length ~/ 2;
        if (points.isEmpty) {
          for (var i = 0; i < has; i++) {
            sum[i] += d.getInt16(i * 2, Endian.little);
          }
          continue;
        }
        var g = at[f], to = goal[f], k = next[f];
        const stepBy = 1 / ramp;
        // Past this input's end too: its points still pass, so a later block starts from the right loudness.
        for (var i = 0; i < n; i++) {
          while (k < points.length && points[k].sample <= done + i) {
            to = points[k].gain;
            k++;
          }
          if (g != to) g = g < to ? math.min(to, g + stepBy * RecordingMix.most) : math.max(to, g - stepBy * RecordingMix.most);
          if (i < has) sum[i] += d.getInt16(i * 2, Endian.little) * g;
        }
        at[f] = g;
        goal[f] = to;
        next[f] = k;
      }
      final o = ByteData(n * 2);
      for (var i = 0; i < n; i++) {
        o.setInt16(i * 2, sum[i].round().clamp(-32768, 32767), Endian.little);
      }
      sink.writeFromSync(o.buffer.asUint8List());
      done += n;
    }
  } finally {
    for (final f in files) {
      f.closeSync();
    }
    sink.closeSync();
  }
}
