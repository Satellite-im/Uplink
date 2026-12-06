/// The fastest of Uplink's relays, used by itself (Matt, 2026-12-06: "Add the functionality to auto connect to the fastest
/// relay nearby"). Every official relay is asked how far it is (OfficialRelays, the same pings the title bar's pill and
/// the map show), and where one is clearly nearer than the relay in use, the app moves there: a little after it starts,
/// and every [AutoRelay.every] after.
///
/// What it never does: move someone who chose a relay themselves (pressing one on the map, typing an address, a relay
/// of their own; [Net.useRelay] turns this off), move to a relay whose link to the box is down (its circles' rooms are
/// the box's, so it would hear no one), move during a call, or move for a few milliseconds (a relay must be a quarter
/// nearer, and 25 ms at least, so two relays at much the same distance don't trade places). Not in a browser, which
/// can't time the relays.
library;

import 'dart:async';
import 'dart:math' as math;

import '../app_state.dart';
import '../platform_info.dart';
import 'net.dart';
import 'official_relays.dart';

/// The relay to move to from the one at [hubUrl], or null to stay: the nearest official relay that answered and is
/// linked to the box, where it is nearer than the one in use by [margin] (or the one in use didn't answer). Null for a
/// relay that is not one of Uplink's.
OfficialRelay? fasterRelay(String hubUrl, RelayStatus? Function(OfficialRelay relay) statusOf) {
  final here = officialRelayAt(hubUrl);
  if (here == null) return null;
  final home = officialRelays.first;
  OfficialRelay? best;
  int? bestMs;
  for (final r in officialRelays) {
    final s = statusOf(r);
    final ms = s?.ms;
    if (s == null || !s.up || ms == null) continue;
    // Linked to the box, as the relay itself says: its rooms are there.
    if (r != home && !(s.links[home.code]?.up ?? false)) continue;
    if (bestMs == null || ms < bestMs) {
      best = r;
      bestMs = ms;
    }
  }
  if (best == null || best == here) return null;
  final now = statusOf(here);
  final nowMs = now?.ms;
  if (now == null || !now.up || nowMs == null) return best;
  return bestMs! + margin(nowMs) < nowMs ? best : null;
}

/// How much nearer another relay must be than one [ms] away to be moved to: a quarter, and 25 ms at least.
int margin(int ms) => math.max(25, ms ~/ 4);

class AutoRelay {
  AutoRelay({Net? net, OfficialRelays? relays, this.first = const Duration(seconds: 8), this.every = const Duration(minutes: 15)})
      : _net = net,
        _relays = relays;

  static final AutoRelay instance = AutoRelay();

  /// Where it is kept whether the app picks the relay itself: on unless someone chose one (Settings › Routes › Relay
  /// server turns it on again).
  static const choice = 'net_hub_auto';

  /// Whether the app picks the fastest relay itself, where [app] keeps it.
  static bool onIn(AppState? app) => !PlatformInfo.isWeb && (app?.flag(choice) ?? true);

  final Net? _net;
  final OfficialRelays? _relays;
  Net get net => _net ?? Net.instance;
  OfficialRelays get relays => _relays ?? OfficialRelays.instance;

  /// How long after it starts the first look is, and how often after.
  final Duration first, every;

  AppState? _app;
  bool Function()? _busy;
  Timer? _timer;
  bool _looking = false;

  /// The relay it last moved to, for a test and for Settings.
  OfficialRelay? moved;

  /// Looks a little after now and every [every] after. [busy] says when not to move (a call going on). Once.
  void start(AppState app, {bool Function()? busy}) {
    // Under the tests, the app's own looks at nothing (no test reaches the relays); a test makes one of its own.
    if (_app != null || (identical(this, instance) && PlatformInfo.environment.containsKey('FLUTTER_TEST'))) return;
    _app = app;
    _busy = busy;
    _timer = Timer(first, () {
      unawaited(look());
      _timer = Timer.periodic(every, (_) => unawaited(look()));
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Asks every relay how far it is, and moves to a clearly nearer one where it may: answers the relay moved to, or
  /// null where it stayed.
  Future<OfficialRelay?> look() async {
    if (_looking || !onIn(_app ?? net.app) || net.hub == null || (_busy?.call() ?? false)) return null;
    _looking = true;
    try {
      await relays.refresh();
      // Asked again after the asking: someone may have chosen a relay, or a call begun, meanwhile.
      if (!onIn(_app ?? net.app) || net.hub == null || (_busy?.call() ?? false)) return null;
      final to = fasterRelay(net.hubUrl, relays.statusOf);
      if (to == null) return null;
      final from = officialRelayAt(net.hubUrl);
      await net.setHub(to.home ? '' : to.hub);
      net.noted('Moved to the relay in ${to.city}, the fastest from here (${relays.statusOf(to)?.ms} ms${from == null ? '' : ', ${from.city} ${relays.statusOf(from)?.ms ?? '–'} ms'})');
      return moved = to;
    } catch (_) {
      return null;
    } finally {
      _looking = false;
    }
  }
}
