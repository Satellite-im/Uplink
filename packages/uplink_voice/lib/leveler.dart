import 'dart:math' as math;

/// The auto leveler (Matt, 2026-11-20: "build the auto leveler plugin that levels everyone's voice levels"): in a call,
/// each person is turned up or down on this device so everyone is heard at about the same loudness: the quiet friend
/// brought up, the one shouting into their microphone brought down. Nothing is sent and nobody else's call changes;
/// it is this device's playback, on top of each person's own volume and the output volume (RtcMedia._apply).
///
/// How loud someone is comes from WebRTC's own reading of what arrives from them (the audio level the screens'
/// ripples already use), which is measured before this device's volume: turning someone up does not make them read
/// louder, so the leveler cannot chase itself.
///
/// [LevelerCore] is the arithmetic, kept apart so it can be tested on numbers alone; the app's AutoLeveler runs it on
/// the call there is while its plugin is on.
class LevelerCore {
  LevelerCore({this.targetDb = -22, this.mostUp = 9.5, this.mostDown = 9});

  /// The loudness everyone is brought to, in dB below full scale while speaking.
  final double targetDb;

  /// How far anyone is turned up or down at most, in dB: past that a voice is left as it is (a whisper stays a
  /// whisper; nobody is boosted into noise).
  final double mostUp, mostDown;

  /// A reading over this is speech; under it, silence or breath, which says nothing about how loud someone talks.
  static const speaking = 0.03;

  /// How quickly a voice's loudness is learned and a gain follows it, per reading (about every 150 ms): a few seconds
  /// of talk to settle, so a laugh or a cough does not swing anyone.
  static const learn = 0.06, follow = 0.12;

  // By person: how loud they are while speaking, as learned so far (dB), and the gain they are played at now.
  final Map<String, double> _heardDb = {};
  final Map<String, double> _gain = {};

  /// Each person's gain now: 1 is as they arrive.
  Map<String, double> get gains => Map.unmodifiable(_gain);

  /// What has been learned of [id]'s voice, in dB while speaking; null until they have spoken.
  double? heardDb(String id) => _heardDb[id];

  /// One reading of everyone's level (0 to 1, as WebRTC gives it; "me" is this device and is never levelled). Returns
  /// the gains after it.
  Map<String, double> feed(Map<String, double> levels) {
    for (final e in levels.entries) {
      if (e.key == 'me') continue;
      final level = e.value;
      if (level > speaking) {
        final db = 20 * math.log(level) / math.ln10;
        final was = _heardDb[e.key];
        _heardDb[e.key] = was == null ? db : was + (db - was) * learn;
      }
      final heard = _heardDb[e.key];
      if (heard == null) continue;
      final wantDb = (targetDb - heard).clamp(-mostDown, mostUp);
      final want = math.pow(10, wantDb / 20).toDouble();
      final g = _gain[e.key] ?? 1.0;
      _gain[e.key] = g + (want - g) * follow;
    }
    // Whoever left the call is forgotten.
    _gain.removeWhere((id, _) => !levels.containsKey(id));
    _heardDb.removeWhere((id, _) => !levels.containsKey(id));
    return gains;
  }

  /// Forgets everyone: the call was left, or the plugin switched off.
  void reset() {
    _gain.clear();
    _heardDb.clear();
  }
}
