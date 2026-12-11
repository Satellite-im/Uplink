/// Recording a call (Matt, 2026-11-19: "I'd like to have a "record call" plugin where it records the call to an MP4
/// with multiple named audio tracks"): one MP4 per recording, its first track everyone mixed (what a player plays by
/// itself), then one track per person, each named for them.
///
/// **Whose voice.** A call is a mesh, so each other person's sound already comes to this device on its own; the native
/// half (android CallRecorder.kt, macos and ios CallRecorder.swift, windows/runner/call_recorder.cpp) taps it after WebRTC has decoded it, before this
/// device's volume for them. Only someone whose own device said yes to this recording is tapped ('ry' in their state,
/// VoiceSession): an older build, the browser page or the Discord bridge can't say yes and is never recorded. This
/// device's own voice is in it as sent (after the noise removal), silence while muted.
///
/// **Everyone is told.** The recording's id goes in this device's state ('r'), so every member's app shows that the
/// call is being recorded and asks whether their voice may be in it; a line in the space's chat says it too, for the
/// builds that show nothing else.
///
/// **On the device.** While the call runs each voice goes to a file of its own, kept in step with the others by the
/// clock (silence where someone came late, left or dropped out), so a crash loses only the file at the end. Stopping
/// mixes them, has the platform encode each as AAC into one MP4, and names the tracks (lib/voice/mp4_names.dart). The
/// recording stays on the device ([CallRecorder.folder]) until its maker shares it.
///
/// **With video** (GMFB-42, lib/voice/recording_video.dart), on a Mac or a Windows PC, where its maker chose so at the start: one track
/// of video after the voices, the cameras and shared screens of those who said yes to voice and video. The native half
/// encodes it to a file of its own while the call runs (the frames can't be kept as they are, as the voices are), and
/// the stop copies it into the MP4 beside the voices without encoding it again.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../analytics/analytics.dart';
import '../platform_info.dart';
import '../aside.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uplink_voice/recording.dart';

import '../desktop/store.dart' show DeskStore;
import 'channels.dart';
import '../plugins/record_call.dart' show RecordCallPlugin;
import '../plugins/scribe.dart' show ScribePlugin;
import 'mp4_merge.dart';
import 'mp4_names.dart';
import 'plugin_note.dart';
import 'recording_video.dart';
import 'scribe.dart';
import 'voice.dart';

// What a recording is, its meter and mixer, and the mix (Recording, RecordingMeter, RecordingMix, RecordingDesk, mixPcm):
// in the uplink_voice package since 2026-12-10, and still answered here for the app's own imports.
export 'package:uplink_voice/recording.dart';

/// What is being recorded now.
class _Taking {
  _Taking(this.id, this.dir, this.space, this.seed, this.started);
  final String id;
  final String seed;
  final String dir;
  final String space;
  final DateTime started;

  /// Each voice's file key (`me`, or a member's id) and the name to give its track.
  final Map<String, String> names = {};

  /// The members tapped now.
  final Set<String> tapped = {};

  /// The track each is tapped on: a connection started over (through the relay, or again directly) brings their
  /// sound on a new one, which is tapped in its place.
  final Map<String, String> trackOf = {};

  /// The moments marked, in seconds from the start.
  final List<double> markers = [];

  /// It takes video too (GMFB-42): the native half is encoding the call's picture beside the voices.
  bool video = false;

  /// The picture's file while it is made: video alone, put into the MP4 at the stop. An MP4 on Windows, where Media
  /// Foundation's writer goes by the name's ending and lib/voice/mp4_merge.dart reads it.
  String get videoPart => !kIsWeb && PlatformInfo.isWindows ? '$dir/video.mp4' : '$dir/video.mov';

  /// What the native half was last told to draw ([VideoLayout.signature]), and the telling still on its way.
  String pictureSaid = '';
  Future<void> picturing = Future.value();
}

class CallRecorder extends ChangeNotifier implements RecordingDesk {
  CallRecorder._();
  static final CallRecorder instance = CallRecorder._();

  /// Recording as given, for a picture of the recording's panel: [names] by key ('me' first), those in [left] no
  /// longer taken. It takes nothing and writes nothing.
  @visibleForTesting
  CallRecorder.standing({required Map<String, String> names, required DateTime since, Set<String> left = const {}, List<double> markers = const []}) {
    final t = _now = _Taking('rec-standing', Directory.systemTemp.path, 'general', 'standing', since);
    t.names.addAll(names);
    t.tapped.addAll(names.keys.where((k) => k != 'me' && !left.contains(k)));
    t.markers.addAll(markers);
  }

  /// For a test: the standing recording over, as a Stop or the call's end leaves it.
  @visibleForTesting
  void endForTest() {
    _now = null;
    notifyListeners();
  }

  static const _channel = MethodChannel('ghost/recorder');

  /// Whether this platform records calls: a phone, a Mac or iPhone, and Windows (windows/runner/call_recorder.cpp;
  /// Matt, 2026-11-21: "my friend is not able to see plugins added for recording calls on his pc"); not a browser.
  static bool get supported => !kIsWeb && (PlatformInfo.isAndroid || PlatformInfo.isMacOS || PlatformInfo.isIOS || PlatformInfo.isWindows);

  /// Whether this device can put the call's cameras and shared screens in a recording: a Mac (GMFB-42,
  /// lib/voice/recording_video.dart). Everywhere else a recording is the voices, as before.
  static bool get videoSupported => supported && RecordingVideo.supported;

  /// Whether the recording being made takes video.
  bool get recordingVideo => _now?.video ?? false;

  _Taking? _now;

  /// Each voice's loudness as it is recorded (RecordingMeter), read every tenth of a second while recording.
  @override
  final RecordingMeter meter = RecordingMeter();
  Timer? _metering;

  /// The recording's mixer: each voice's fader, mute and solo in the mix (RecordingMix).
  @override
  final RecordingMix mix = RecordingMix();

  /// Where the recording is now, in samples from its start (the voices' files are kept in step by the clock).
  int get position {
    final t = _now;
    // 48 samples a millisecond (48 kHz).
    return t == null ? 0 : (DateTime.now().difference(t.started).inMicroseconds * 48 ~/ 1000);
  }

  /// The keys of the voices there are, for a solo, which moves every one of them.
  Iterable<String> get _keys => _now?.names.keys ?? const <String>[];

  @override
  void setFader(String key, double value) => mix.setFader(key, value, position);
  @override
  void setMuted(String key, bool on) => mix.setMuted(key, on, position, among: _keys);
  @override
  void setSolo(String key, bool on) => mix.setSolo(key, on, position, among: _keys);

  /// The moments marked so far, in seconds from the start.
  @override
  List<double> get markers => List.unmodifiable(_now?.markers ?? const <double>[]);

  /// Marks this moment of the recording, to find again afterwards; the second marked, or null where nothing records.
  double? mark() {
    final t = _now;
    if (t == null) return null;
    final at = DateTime.now().difference(t.started).inMilliseconds / 1000;
    t.markers.add(at);
    notifyListeners();
    return at;
  }

  /// The tracks being recorded, 'me' first: each voice's key, its name, and whether it is being taken now (false for
  /// someone who left or took back their yes; their track keeps what it has).
  @override
  List<({String key, String name, bool live})> get tracks {
    final t = _now;
    if (t == null) return const [];
    return [
      for (final k in t.names.keys)
        if (k == 'me' || t.tapped.contains(k) || meter.levels.containsKey(k)) (key: k, name: t.names[k]!, live: k == 'me' || t.tapped.contains(k)),
    ];
  }

  /// Each voice's key and the raw sound file the native half writes for it.
  Map<String, String> _files(_Taking t) => {for (final k in t.names.keys) k: '${t.dir}/${_safe(k)}.pcm'};

  /// Being made into a file after stopping.
  bool finishing = false;

  /// Where the last recording went beyond this device, or why it didn't: a circle's Files space (Record call's choice,
  /// lib/plugins/record_call.dart); null outside a circle.
  String? savedTo;

  /// The recording being made now, by its id.
  String? get recording => _now?.id;
  DateTime? get since => _now?.started;

  /// Whose voices are being recorded now, by name ('You' first).
  List<String> get recordedNames => [for (final k in _now?.names.keys ?? const <String>[]) if (k == 'me' || (_now?.tapped.contains(k) ?? false)) _now!.names[k]!];

  /// For a test: where recordings are kept instead, so one that records writes nothing in the app's own folder.
  @visibleForTesting
  static Directory? folderForTest;

  /// Where recordings are kept: the app's own folder (a phone's is cleared only with the app).
  static Directory folder() {
    final given = folderForTest;
    if (given != null) return given;
    if (!kIsWeb && PlatformInfo.isAndroid) return Directory('${Directory.systemTemp.parent.path}/files/recordings');
    return Directory('${DeskStore.defaultDir().path}/recordings');
  }

  final List<Recording> _kept = [];
  bool _read = false;

  /// The recordings kept here, the newest first.
  List<Recording> get kept {
    _readKept();
    return List.unmodifiable(_kept);
  }

  /// The list of kept recordings, as JSON in the recordings folder.
  File get _index => File('${folder().path}/recordings.json');

  /// Reads the list once, leaving out any recording whose MP4 is gone.
  void _readKept() {
    if (_read) return;
    _read = true;
    try {
      final list = jsonDecode(_index.readAsStringSync()) as List;
      _kept
        ..clear()
        ..addAll([for (final j in list) ?Recording.fromJson(j)].where((r) => File(r.path).existsSync()));
    } catch (_) {}
  }

  void _writeKept() {
    try {
      folder().createSync(recursive: true);
      _index.writeAsStringSync(jsonEncode([for (final r in _kept) r.toJson()]));
    } catch (_) {}
  }

  /// Deletes [r] from this device.
  void delete(Recording r) {
    CallScribe.instance.forget(r);
    _readKept();
    _kept.removeWhere((k) => k.id == r.id);
    try {
      File(r.path).deleteSync();
    } catch (_) {}
    // Its voices as the mixer decoded them (lib/voice/recording_playback.dart).
    try {
      Directory('${folder().path}/opened/${r.id}').deleteSync(recursive: true);
    } catch (_) {}
    _writeKept();
    notifyListeners();
  }

  StreamSubscription<void>? _watch;

  /// Starts recording the call [Voice] is in; the reason in words where it can't. [video]: with the call's cameras
  /// and shared screens too, where this device can ([videoSupported]) and the picture's file can be begun; otherwise
  /// the voices alone, and [recordingVideo] says which it was.
  Future<String?> start({bool video = false}) async {
    final v = Voice.instance;
    final s = v.session;
    if (s == null) return 'There is no call to record.';
    if (!supported) return 'Calls can\'t be recorded on this device yet.';
    if (_now != null || finishing) return 'A recording is already being made.';
    final id = _hexId();
    final dir = Directory('${folder().path}/$id.parts');
    try {
      dir.createSync(recursive: true);
      await _channel.invokeMethod('start', {'mic': '${dir.path}/me.pcm', 'muted': s.muted || s.deafened});
    } catch (e) {
      return 'The recording couldn\'t start: $e';
    }
    final t = _now = _Taking(id, dir.path, s.channel.name, s.channel.seed, DateTime.now());
    t.names['me'] = s.name.isEmpty ? 'You' : s.name;
    // The picture's file begun before anyone is asked: what they are asked ("voice and video", or the voice alone) is
    // what is then taken, for the recording's whole length.
    if (video && videoSupported) {
      try {
        t.video = await _channel.invokeMethod<bool>('video.start', {'path': t.videoPart, 'width': RecordingVideo.width, 'height': RecordingVideo.height, 'fps': RecordingVideo.fps, 'bitrate': RecordingVideo.bitrate}) ?? false;
      } catch (e) {
        debugPrint('recorder: no video: $e');
      }
    }
    s.setRecording(id, video: t.video);
    s.answerRecording(id, true);
    // A line every build shows, the browser page and older apps among them.
    // With Record call's note, which draws it as a card with its icon (lib/plugins/record_call.dart); the words are what
    // a build without it shows.
    v.hangoutFor(s.channel)?.sendWith(
      text: t.video
          ? '🔴 ${t.names['me']} started recording this call, with video. Only people who say yes are in it.'
          : '🔴 ${t.names['me']} started recording this call. Only the voices of people who say yes are in it.',
      note: PluginChatNote('recordcall', 'started', {'by': t.names['me']!, if (t.video) 'video': '1'}),
    );
    _watch = _changes(s).listen((_) => _follow(s));
    _follow(s);
    meter.clear();
    mix.clear();
    // Twenty times a second: the meters move as the voices do.
    _metering = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final now = _now;
      if (now != null) meter.read(_files(now));
    });
    notifyListeners();
    return null;
  }

  /// Ticks whenever the session changes (someone's answer, mute, coming or going) or someone's sound arrives or goes.
  Stream<void> _changes(VoiceSession s) {
    final c = StreamController<void>();
    void tell() => c.add(null);
    s.addListener(tell);
    final media = s.media;
    final sounds = media is SoundMedia ? (media as SoundMedia).sounds : null;
    sounds?.addListener(tell);
    // And whenever a picture comes, goes or changes, for a recording that draws them (GMFB-42).
    final pictures = media is PictureMedia ? (media as PictureMedia).pictureChanges : null;
    pictures?.addListener(tell);
    c.onCancel = () {
      s.removeListener(tell);
      sounds?.removeListener(tell);
      pictures?.removeListener(tell);
    };
    return c.stream;
  }

  /// Follows once more in a second, where someone's sound was announced before the native half held it.
  Timer? _again;

  /// Taps whoever has said yes and whose sound has come; lets go of whoever has said no or gone; says this device's mute.
  Future<void> _follow(VoiceSession s) async {
    final t = _now;
    if (t == null) return;
    // The call ended or was left: the recording ends with it.
    if (Voice.instance.session != s || !s.joined) {
      unawaited(stop());
      return;
    }
    unawaited(_channel.invokeMethod('muted', {'on': s.muted || s.deafened}).catchError((_) {}));
    // Each one's sound as the call's media says it (GMFB-52: "After a user says include me I expect them to show up in
    // the mixer and their audio to be recorded"). It was looked for in the streams the tiles draw, which have held
    // pictures only since video was mended, so nobody who said yes was ever tapped.
    final media = s.media;
    final sounds = media is SoundMedia ? (media as SoundMedia).sounds.value : const <String, VoiceSound>{};
    for (final m in s.members.values.toList()) {
      final yes = m.agreed.contains(t.id) && !m.declined.contains(t.id);
      final sound = sounds[m.id];
      // Which track on which connection: a connection made again mid-call (VoiceSession mends a broken one) brings
      // their sound under the same track id, and it is the new one that has to be tapped.
      final mark = sound == null ? null : '${sound.link}/${sound.track}';
      // Tapped where they said yes and their sound has come, and again whenever it comes on another track (Matt,
      // 2026-11-21: "recording is only recording my audio and not everyones audio tracks": since calls start through
      // the relay and may start over, a voice's first track can end while the call goes on). The native half keeps
      // writing the same file.
      if (yes && sound != null && (!t.tapped.contains(m.id) || t.trackOf[m.id] != mark)) {
        final id = sound.track;
        t.tapped.add(m.id);
        t.trackOf[m.id] = mark!;
        t.names[m.id] = Voice.instance.nameOf(m.id);
        try {
          final ok = await _channel.invokeMethod<bool>('add', {'key': m.id, 'track': id, 'path': '${t.dir}/${_safe(m.id)}.pcm'});
          // Not found yet (the track is announced before the native side holds it): tried again in a second.
          if (ok == false) {
            if (t.trackOf[m.id] == mark) t.trackOf.remove(m.id);
            _again?.cancel();
            _again = Timer(const Duration(seconds: 1), () => unawaited(_follow(s)));
          }
        } catch (_) {
          t.tapped.remove(m.id);
          t.trackOf.remove(m.id);
        }
      } else if (!yes && t.tapped.contains(m.id)) {
        t.tapped.remove(m.id);
        t.trackOf.remove(m.id);
        unawaited(_channel.invokeMethod('remove', {'key': m.id}).catchError((_) {}));
      }
      if (yes) t.names[m.id] = Voice.instance.nameOf(m.id);
    }
    for (final gone in t.tapped.where((k) => !s.members.containsKey(k)).toList()) {
      t.tapped.remove(gone);
      t.trackOf.remove(gone);
      unawaited(_channel.invokeMethod('remove', {'key': gone}).catchError((_) {}));
    }
    if (t.video) _picture(s, t);
    notifyListeners();
  }

  /// Tells the native half what the recording's picture is made of now, where that has changed: who has a tile, whose
  /// camera or screen may be drawn in it (only with their yes to voice and video), and where each goes
  /// (lib/voice/recording_video.dart). The tiles' backs and names go as a picture painted here.
  void _picture(VoiceSession s, _Taking t) {
    final media = s.media;
    final pictures = media is PictureMedia ? media as PictureMedia : null;
    final layout = RecordingVideo.layout(RecordingVideo.faces(
      recording: t.id,
      myName: t.names['me']!,
      members: s.members.values,
      nameOf: Voice.instance.nameOf,
      own: pictures?.ownPicture,
      pictures: pictures?.pictures ?? const {},
    ));
    final said = layout.signature;
    if (said == t.pictureSaid) return;
    t.pictureSaid = said;
    // One at a time, in order; one that a newer has overtaken while it waited is not sent.
    t.picturing = t.picturing.then((_) async {
      if (_now != t || t.pictureSaid != said) return;
      try {
        final plate = await RecordingVideo.plate(layout);
        if (_now != t) return;
        final missing = await _channel.invokeMethod<Object?>('video.layout', {'plate': plate, 'width': layout.width, 'height': layout.height, 'tiles': layout.toNative()});
        // A track said here before the native half holds it: told again in a second, as a voice's is.
        if (missing is List && missing.isNotEmpty && _now == t && t.pictureSaid == said) {
          t.pictureSaid = '';
          _again?.cancel();
          _again = Timer(const Duration(seconds: 1), () => unawaited(_follow(s)));
        }
      } catch (e) {
        debugPrint('recorder: the picture was not laid out: $e');
      }
    });
  }

  /// Stops the recording and makes its MP4; the recording, or null where nothing could be made.
  Future<Recording?> stop() async {
    final t = _now;
    if (t == null) return null;
    _now = null;
    savedTo = null;
    _metering?.cancel();
    _metering = null;
    meter.clear();
    await _watch?.cancel();
    _watch = null;
    final s = Voice.instance.session;
    if (s != null && s.recording == t.id) s.setRecording(null);
    finishing = true;
    notifyListeners();
    // What the "stopped" card says (lib/plugins/record_call.dart): how long, how many voices, where it went.
    var seconds = DateTime.now().difference(t.started).inSeconds;
    Analytics.instance.capture(UsageEvent.recordingStopped, {'seconds': seconds, 'video': t.video});
    var voices = 0;
    var pictured = false;
    try {
      // The picture's file is closed first, where one was made and has any frames.
      String? picture;
      if (t.video) {
        try {
          await t.picturing;
          final got = await _channel.invokeMethod<Object?>('video.stop');
          if (got is Map && ((got['frames'] as num?)?.toInt() ?? 0) > 0) picture = t.videoPart;
        } catch (e) {
          debugPrint('recorder: the video was not closed: $e');
        }
      }
      final counts = ((await _channel.invokeMethod<Map>('stop')) ?? const {}).map((k, v) => MapEntry('$k', (v as num).toInt()));
      // Every voice that has any sound, 'me' first, in the order they came.
      final keys = [for (final k in t.names.keys) if ((counts[k] ?? 0) > 0) k];
      if (keys.isEmpty) return null;
      final paths = [for (final k in keys) '${t.dir}/${_safe(k)}.pcm'];
      final mix = '${t.dir}/mix.pcm';
      // The mix as its faders, mutes and solos were moved while it recorded; each voice's own track as recorded.
      final moved = [for (final k in keys) this.mix.points(k)];
      await runAside(() => mixPcm(paths, mix, gains: moved));
      final out = '${folder().path}/${t.id}.mp4';
      final names = ['Everyone', for (final k in keys) t.names[k]!];
      pictured = await makeMp4([mix, ...paths], out, names, work: t.dir, video: picture);
      seconds = (counts.values.fold<int>(0, (a, b) => a > b ? a : b) / 48000).round();
      voices = keys.length;
      final r = Recording(id: t.id, path: out, space: t.space, at: t.started, seconds: seconds, people: names.skip(1).toList(), by: t.names['me']!, seed: t.seed, markers: List.of(t.markers), video: pictured);
      _readKept();
      _kept.insert(0, r);
      _writeKept();
      try {
        Directory(t.dir).deleteSync(recursive: true);
      } catch (_) {}
      // Into its circle's Files space, in the folder the circle chose (lib/plugins/record_call.dart).
      try {
        savedTo = RecordCallPlugin.saveInCircle(r);
      } catch (e) {
        savedTo = 'Kept on this device: it couldn\'t be saved to the circle ($e)';
      }
      // Written out at once where Scribe is on for it and says so (lib/plugins/scribe.dart).
      if (ScribePlugin.autoFor(r)) unawaited(CallScribe.instance.transcribe(r));
      return r;
    } catch (e) {
      debugPrint('recorder: $e');
      return null;
    } finally {
      finishing = false;
      mix.clear();
      notifyListeners();
      final room = s == null ? null : Voice.instance.hangoutFor(s.channel);
      room?.sendWith(
        text: '⏹ ${t.names['me']} stopped recording.',
        note: PluginChatNote('recordcall', 'stopped', {
          'by': t.names['me']!,
          'seconds': '$seconds',
          if (voices > 0) 'voices': '$voices',
          if (pictured) 'video': '1',
          'savedTo': ?savedTo,
        }),
      );
    }
  }

  /// Makes [out], an MP4 with a track of AAC for each of [inputs] (48 kHz mono 16-bit files, the mix first), named
  /// [names]; [work] is a folder for what is made on the way. Also what a recording mixed again in the mixer is saved
  /// as (lib/voice/recording_playback.dart).
  ///
  /// [video] is a file of video alone to put in as the last track, as it is (GMFB-42; made on a Mac and on Windows). After the voices, so every voice keeps its place in the file and a reader that counts tracks finds them
  /// where they were. True where the file made has it.
  static Future<bool> makeMp4(List<String> inputs, String out, List<String> names, {required String work, String? video}) async {
    var pictured = false;
    if (!kIsWeb && PlatformInfo.isWindows) {
      // Windows makes each voice an AAC file of its own; they are put together here (lib/voice/mp4_merge.dart).
      final parts = <String>[];
      for (final (i, p) in inputs.indexed) {
        final part = '$work/track$i.m4a';
        await _channel.invokeMethod('encode', {'in': p, 'out': part});
        parts.add(part);
      }
      // The picture's file, where one was made (windows/runner/call_video.cpp), goes in after them as it is.
      pictured = await Mp4Merge.merge(parts, out, video: video);
    } else {
      // With a picture asked for, the answer says whether it went in; without, it is the file's path, as it was.
      final made = await _channel.invokeMethod<Object?>('mux', {'out': out, 'inputs': inputs, 'video': ?video});
      pictured = made is Map && made['video'] == true;
    }
    await Mp4Names.apply(out, names);
    return pictured;
  }

  /// Keeps [r] in the list of recordings on this device, the newest first (a recording mixed again in the mixer).
  void keep(Recording r) {
    _readKept();
    _kept.insert(0, r);
    _writeKept();
    notifyListeners();
  }

  /// A file name for a member's key: their id is hex already; 'me' is 'me'.
  static String _safe(String key) => key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// A new recording's id: `rec` and the time now in hex.
  static String _hexId() {
    final r = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    return 'rec$r';
  }
}
