/// Where the relays the person's circles have taken in are, for the relay map (Matt, 2026-12-07: "Add our custom relays
/// to the relay map but show them up as a different icon than a dot", of a home server hosting a circle's relay). A
/// hosted relay has no address of its own to add by hand: it is reached through the official relay it stays linked to
/// (`ghost-relay://<name>?via=…`, the grant's `addr`), and that is where it is greeted. Its keeper says where it is
/// (GHOST_PLACE and GHOST_PLACE_AT, relay/lib/place.dart), and the greeting carries it; nothing is looked up.
///
/// Asked only while something listens (the map is open), every [CircleRelayPlaces.every]; one that says no place, or
/// doesn't answer, is not on the map. The address is never shown: a relay is named by its circle.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../circles/circles.dart';
import '../platform_info.dart';
import 'relay_choice.dart';

/// One of the person's circles' relays that says where it is: its federation [name], the [circle] that took it in (the
/// first, where more than one did), its [place], and how it answered.
@immutable
class CircleRelayPlace {
  const CircleRelayPlace({required this.name, required this.circle, required this.place, required this.up, this.ms, required this.at});
  final String name, circle;
  final RelayPlace place;
  final bool up;
  final int? ms;
  final DateTime at;
}

typedef CircleRelaysNow = List<({String name, String addr, String circle})> Function();

class CircleRelayPlaces extends ChangeNotifier {
  CircleRelayPlaces({CircleRelaysNow? relays, Future<RelayCheck> Function(String addr)? check, this.every = const Duration(seconds: 60)})
      : _relays = relays ?? _granted,
        _check = check ?? ((a) => checkRelay(a));

  /// The app's own. Under the tests it asks nothing (a test makes its own): no test dials out.
  static final CircleRelayPlaces instance = CircleRelayPlaces(
    check: PlatformInfo.environment.containsKey('FLUTTER_TEST') ? (_) async => const RelayCheck.failed('Not asked under the tests.') : null,
  );

  /// Every live grant in every circle, each relay once.
  static List<({String name, String addr, String circle})> _granted() {
    final seen = <String>{};
    return [
      for (final c in Circles.instance.all)
        for (final r in Circles.instance.relaysOf(c))
          if (seen.add(r.relay)) (name: r.relay, addr: r.addr, circle: c.name),
    ];
  }

  final CircleRelaysNow _relays;
  final Future<RelayCheck> Function(String addr) _check;
  final Duration every;
  Timer? _timer;
  int _listeners = 0;
  bool _asking = false;
  final Map<String, CircleRelayPlace> _placed = {};

  /// Those that said where they are, as last heard; one that stopped answering keeps its place, said down.
  List<CircleRelayPlace> get placed {
    final now = {for (final r in _relays()) r.name};
    return [for (final p in _placed.values) if (now.contains(p.name)) p];
  }

  /// Greets each relay once: its place and ping kept, where it says one.
  Future<void> refresh() async {
    if (_asking) return;
    _asking = true;
    try {
      final list = _relays();
      final answers = await Future.wait(list.map((r) => _check(r.addr).catchError((Object _) => const RelayCheck.failed(''))));
      var changed = false;
      for (var i = 0; i < list.length; i++) {
        final r = list[i], a = answers[i], was = _placed[r.name];
        final place = a.ok ? a.place : was?.place;
        if (place == null) {
          changed |= _placed.remove(r.name) != null;
          continue;
        }
        _placed[r.name] = CircleRelayPlace(name: r.name, circle: r.circle, place: place, up: a.ok, ms: a.took?.inMilliseconds, at: DateTime.now());
        changed = true;
      }
      if (changed) notifyListeners();
    } finally {
      _asking = false;
    }
  }

  @visibleForTesting
  void debugSay(CircleRelayPlace p) {
    _placed[p.name] = p;
    notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_listeners++ == 0) {
      unawaited(refresh());
      _timer = Timer.periodic(every, (_) => unawaited(refresh()));
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_listeners > 0 && --_listeners == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
