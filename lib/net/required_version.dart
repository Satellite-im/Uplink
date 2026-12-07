/// The oldest version of Uplink still let on (Matt, 2026-12-07: "Is there a way to force update all users", of a friend
/// whose app said every relay was down while the relays stood): each update feed (apk.json, mac.json, windows.json,
/// linux.json) may carry `minVersion`, set by tool/require-version.mjs and kept by each release after. A copy older than
/// it covers itself with [RequiredVersionGate] (lib/ui/required_version_gate.dart) until the update is in.
///
/// A feed's minimum is taken only where that same feed offers a version that meets it: a platform whose release has
/// not gone out yet is never left with nothing to update to.
library;

import 'package:flutter/foundation.dart';

import '../ui/settings_panes.dart' show appVersion;

class RequiredVersion extends ChangeNotifier {
  RequiredVersion({this.installed = appVersion});
  static final instance = RequiredVersion();

  /// The version this copy is.
  final String installed;

  /// The least version the feed asks for, once one that can be met has been heard.
  String? get minimum => _minimum;
  String? _minimum;

  /// Whether this copy is older than [minimum]: it may not go on until it is updated.
  bool get behind => _minimum != null && _older(installed, _minimum!);

  /// What a feed said: its least version [min] (null where it says none) and the version it [offers].
  void heard(String? min, {required String? offers}) {
    String? next;
    if (min != null && offers != null && _isVersion(min) && _isVersion(offers) && !_older(offers, min)) next = min;
    if (next == _minimum) return;
    _minimum = next;
    notifyListeners();
  }

  static final _version = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');
  static bool _isVersion(String v) => _version.hasMatch(v);

  /// Whether [a] is an older version than [b], part by part as numbers; false where either is not a version.
  static bool _older(String a, String b) {
    final x = _version.firstMatch(a), y = _version.firstMatch(b);
    if (x == null || y == null) return false;
    for (var i = 1; i <= 3; i++) {
      final p = int.parse(x.group(i)!), q = int.parse(y.group(i)!);
      if (p != q) return p < q;
    }
    return false;
  }
}
