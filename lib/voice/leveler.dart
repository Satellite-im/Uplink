import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uplink_voice/leveler.dart';

import '../plugins/auto_leveler.dart';
import 'channels.dart';
import 'rtc.dart';

// The leveler's arithmetic (LevelerCore): in the uplink_voice package since 2026-12-10, and still answered here for the
// app's own imports.
export 'package:uplink_voice/leveler.dart';

/// The auto leveler (Matt, 2026-11-20: "build the auto leveler plugin that levels everyone's voice levels") on the call
/// there is, while the plugin is on in it (lib/plugins/auto_leveler.dart): LevelerCore's arithmetic (packages/uplink_voice)
/// fed the call's levels, and the gains it gives told to the call's player (RtcMedia.setLevelGain).
class AutoLeveler extends ChangeNotifier {
  AutoLeveler._();
  static final AutoLeveler instance = AutoLeveler._();

  /// Whether the plugin is on in the call there is (AutoLevelerPlugin.onInCall), asked at every reading so turning it
  /// off in the middle of a call puts everyone back at once.
  bool Function() isOn = AutoLevelerPlugin.onInCall;

  final LevelerCore core = LevelerCore();

  // The call's levels being followed, and its player where it is one that can be told a gain (WebRTC's).
  ValueListenable<Map<String, double>>? _levels;
  RtcMedia? _media;

  /// The gain the player was last told for each person ([_heard]).
  final Map<String, double> _told = {};
  void Function(String id, double gain)? _toldForTest;

  /// What [id] is turned by now, in dB; 0 where nothing is done.
  double dbOf(String id) {
    final g = core.gains[id];
    return g == null || g <= 0 ? 0 : 20 * math.log(g) / math.ln10;
  }

  /// Levelling now: in a call, with the plugin on in it.
  bool get active => _levels != null && isOn();

  /// Follows the call there is (called as one is joined and left, as the soundboard is).
  void follow() {
    final media = Voice.instance.media;
    final levels = media?.levels;
    if (identical(levels, _levels)) return;
    _levels?.removeListener(_heard);
    _clear();
    _levels = levels;
    _media = media is RtcMedia ? media : null;
    _levels?.addListener(_heard);
  }

  /// For a test: follows [levels] as it would a call's, with no player to tell; [told] hears what a player would be.
  @visibleForTesting
  void attachForTest(ValueListenable<Map<String, double>>? levels, {void Function(String id, double gain)? told}) {
    _levels?.removeListener(_heard);
    _clear();
    _media = null;
    _toldForTest = told;
    _levels = levels;
    _levels?.addListener(_heard);
  }

  /// A reading of the call's levels: fed to [core], and the gains that moved told to the player.
  void _heard() {
    final levels = _levels;
    if (levels == null) return;
    if (!isOn()) {
      if (core.gains.isNotEmpty) _clear();
      return;
    }
    final after = core.feed(levels.value);
    _told.removeWhere((id, _) => !after.containsKey(id));
    var moved = false;
    for (final e in after.entries) {
      // Told to the player only when it has moved enough to hear: not 7 times a second for every person. Measured
      // from what the player was last told, not from the reading before: a gain easing in moves less than this at
      // each reading, and would else be left well short of where it settles.
      final told = _told[e.key];
      if (told != null && (told - e.value).abs() < 0.03) continue;
      _told[e.key] = e.value;
      _media?.setLevelGain(e.key, e.value);
      _toldForTest?.call(e.key, e.value);
      moved = true;
    }
    if (moved) notifyListeners();
  }

  /// Puts everyone back as they arrive and forgets what was learned.
  void _clear() {
    for (final id in core.gains.keys) {
      _media?.setLevelGain(id, 1);
    }
    core.reset();
    _told.clear();
    notifyListeners();
  }
}
