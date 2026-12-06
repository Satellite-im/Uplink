/// Falling back to a circle's relays when none of Uplink's can be reached (docs/CIRCLE_RELAYS.md, section 6; Matt,
/// 2026-12-06: "if all the uplink relays go offline users a part of the circle can still share"). Beside the fastest
/// relay picked by itself (lib/net/auto_relay.dart), which moves between Uplink's relays, this moves off them only when
/// none answers for [CircleFallback.after], to a relay one of the person's circles has accepted, through another of that
/// circle's relays as a hop so neither end sees the other's address, and back to Uplink's as soon as one answers.
///
/// What it never does: move during a call (either way), move off a relay of the person's own or one they added by hand
/// (it leaves only Uplink's), or reach a relay kept by someone else straight from this device's address without both
/// sides agreeing. Where a circle has only one relay up there is no second hop: its host must have let their circles
/// reach them directly while Uplink's relays are down (the grant's `direct`, a Direct node id; stage 1's
/// `directWhenDown`), and the person is asked first ("Ana's relay will see your IP address. Go on?"), a no kept until
/// Uplink's relays are back. A circle whose only relay up gives no `direct` is passed over. Tor doesn't change this:
/// Direct doesn't go through it.
///
/// Stages 2 and 3 (offers and grants, hops between circle relays) are built beside this one: [CircleFallback.relaysOf]
/// and [CircleFallback.hopVia] are where they plug in. Until then a circle has no relays and nothing moves.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../circles/circles.dart';
import '../platform_info.dart';
import 'carrier.dart' show CarrierState;
import 'net.dart';
import 'official_relays.dart';
import '../relay_host/address.dart';

/// One of a circle's relays, as its grant names it (`Circles.relaysOf`, docs/CIRCLE_RELAYS.md, "Contracts").
@immutable
class CircleRelayRoute {
  const CircleRelayRoute({required this.name, required this.address, this.host = '', this.hostName = '', this.up = true, this.direct = ''});

  /// The relay's name: its federation key (relay/lib/federation.dart).
  final String name;

  /// How it is reached: the grant's `addr`, `ghost-relay://<name>?via=<official relay>`, with no Direct node id (a
  /// circle relay is reached only through hops, docs/CIRCLE_RELAYS.md, section 4). Its `via` is no use while this
  /// runs (Uplink's relays are down): [CircleFallback.hopVia] reaches it through another of the circle's relays instead.
  final String address;

  /// The hub id of whoever keeps it (the offer's `by`), and what the circle calls them.
  final String host, hostName;

  /// Whether it is up, as far as the app knows without dialling it from this device's own address.
  final bool up;

  /// The grant's `direct`: the host's device on the direct network (64 hex digits), given only where the host let
  /// their circles reach them directly while Uplink's relays are down. Empty where not.
  final String direct;

  /// Where it is dialled straight over Direct, `ghost-relay://<name>?n=<direct>`: null where the host gave no [direct]
  /// or the address isn't a hosted relay's.
  String? get directAddress {
    if (direct.isEmpty) return null;
    final a = GhostRelayAddress.parse(address);
    final n = GhostRelayAddress.parse('ghost-relay://${a?.relay ?? ''}?n=$direct')?.node;
    return a == null || n == null ? null : GhostRelayAddress(relay: a.relay, node: n).toString();
  }
}

/// Where the app is while on a circle's relays: kept, so a restart still knows to move back.
@immutable
class OnCircleRelays {
  const OnCircleRelays({required this.circle, required this.circleName, required this.from, required this.to, this.via = '', this.hostName = ''});

  /// The circle's seed and its name.
  final String circle, circleName;

  /// The relay of Uplink's it left, the circle relay it is on, and the one it hops through (empty where none: Tor, or
  /// asked first and said yes).
  final String from, to, via;

  /// Who keeps the relay it is on.
  final String hostName;

  Map<String, Object?> toJson() => {'circle': circle, 'name': circleName, 'from': from, 'to': to, if (via.isNotEmpty) 'via': via, if (hostName.isNotEmpty) 'host': hostName};

  static OnCircleRelays? fromJson(Object? j) {
    if (j is! Map) return null;
    final circle = j['circle'], name = j['name'], from = j['from'], to = j['to'];
    if (circle is! String || name is! String || from is! String || to is! String || to.isEmpty) return null;
    return OnCircleRelays(circle: circle, circleName: name, from: from, to: to, via: j['via'] is String ? j['via'] as String : '', hostName: j['host'] is String ? j['host'] as String : '');
  }
}

/// A way onto one circle's relays: [to], through [via] (null: straight over Direct, by [CircleRelayRoute.directAddress]).
@immutable
class CircleFallbackPlan {
  const CircleFallbackPlan(this.circle, this.to, this.via);
  final Circle circle;
  final CircleRelayRoute to;
  final CircleRelayRoute? via;
}

class CircleFallback extends ChangeNotifier {
  CircleFallback({
    Net? net,
    OfficialRelays? relays,
    this.circles,
    this.relaysFor,
    this.answering,
    this.answers,
    this.hubUrl,
    this.isOfficial,
    this.move,
    this.me,
    bool Function()? busy,
    DateTime Function()? now,
    Random? random,
    this.every = const Duration(seconds: 10),
  })  : _net = net,
        _relays = relays,
        _busy = busy,
        _now = now ?? DateTime.now,
        _random = random ?? Random();

  static final CircleFallback instance = CircleFallback();

  /// How long none of Uplink's relays must answer before the app moves.
  static const after = Duration(seconds: 30);

  /// Where the app keeps that it is on a circle's relays ([OnCircleRelays], JSON).
  static const kept = 'net_circle_fallback';

  /// A circle's relays: its live grants, with how each is reached. STAGE 2 SWAP: `Circles.instance.relaysOf(circle)`,
  /// mapped to [CircleRelayRoute]. Until it lands, no circle has a relay.
  static List<CircleRelayRoute> Function(Circle circle) relaysOf = (_) => const [];

  /// Readies the hop through [via] to [to] before the routes dial [to]. STAGE 3 SWAP: the hop between circle relays
  /// (`hop-open` over [via]'s link, docs/CIRCLE_RELAYS.md, section 4). Null until it lands, and then every way onto a
  /// circle with two relays up or more can't be reached at all (a hop is never assumed, and `direct` is for a circle
  /// with no second relay only).
  static Future<void> Function(CircleRelayRoute via, CircleRelayRoute to)? hopVia;

  final Net? _net;
  final OfficialRelays? _relays;
  Net get net => _net ?? Net.instance;
  OfficialRelays get relays => _relays ?? OfficialRelays.instance;

  // What a test gives in place of the app's own.
  final List<Circle> Function()? circles;
  final List<CircleRelayRoute> Function(Circle circle)? relaysFor;
  final Future<List<String>?> Function()? answering;
  final Future<bool> Function(CircleRelayRoute relay)? answers;
  final String Function()? hubUrl;
  final bool Function(String url)? isOfficial;
  final Future<void> Function(String url, {CircleRelayRoute? via})? move;
  final String? Function()? me;
  final DateTime Function() _now;
  final Random _random;

  /// How often it looks.
  final Duration every;

  /// Asked before reaching a circle's only relay up straight from this device: "Ana's relay will see your IP
  /// address. Go on?" (lib/ui/circle_fallback_ui.dart sets it). Null: nobody to ask, so it doesn't.
  Future<bool> Function(String hostName)? confirm;

  AppState? _app;
  bool Function()? _busy;
  Timer? _timer;
  bool _looking = false;
  DateTime? _downSince;

  /// Circles (by seed) whose relay the person said no to reaching straight, until Uplink's relays are back.
  final Set<String> _declined = {};

  OnCircleRelays? _on;

  /// Where the app is while on a circle's relays; null while on Uplink's (or any other).
  OnCircleRelays? get on => _on;

  /// Since when none of Uplink's relays has answered, for a test and Settings.
  DateTime? get downSince => _downSince;

  List<Circle> _circles() => circles?.call() ?? Circles.instance.all;
  List<CircleRelayRoute> _relaysOf(Circle c) => (relaysFor ?? relaysOf)(c);
  String _hubUrl() => hubUrl?.call() ?? net.hubUrl;
  bool _official(String url) => isOfficial?.call(url) ?? officialRelayAt(url) != null;
  String? _me() => me != null ? me!() : net.id;
  Future<bool> _answers(CircleRelayRoute r) => answers?.call(r) ?? Future.value(r.up);

  /// Reads where it was and looks every [every] after. [busy] says when not to move (a call going on). Once.
  void start(AppState app, {bool Function()? busy}) {
    if (_app != null) return;
    if (busy != null) _busy = busy;
    restore(app);
    // Under the tests the app's own looks at nothing; a test makes one of its own.
    if (identical(this, instance) && PlatformInfo.environment.containsKey('FLUTTER_TEST')) return;
    _timer = Timer.periodic(every, (_) => unawaited(look()));
  }

  /// Reads from [app] whether the app was on a circle's relays when it last ran, and keeps there from now on.
  void restore(AppState app) {
    _app = app;
    _on = OnCircleRelays.fromJson(_read(app.choice(kept, '')));
    if (_on != null) notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Object? _read(String s) {
    if (s.isEmpty) return null;
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  void _keep(OnCircleRelays? on) {
    _on = on;
    _app?.set(kept, on == null ? '' : jsonEncode(on.toJson()));
    notifyListeners();
  }

  /// Which of Uplink's relays answered: the one in use where the app is connected to it, else every one asked. Null
  /// where it can't tell (none was asked, as while Tor hides this device's address and the relays aren't timed).
  Future<List<String>?> _answering() async {
    final given = answering;
    if (given != null) return given();
    final hub = net.hub;
    if (hub != null && hub.state.value == CarrierState.up && _official(hub.url)) return [hub.url];
    await relays.refresh();
    final asked = [for (final r in officialRelays) (r, relays.statusOf(r))].where((e) => e.$2 != null).toList();
    if (asked.isEmpty) return null;
    return [for (final e in asked) if (e.$2!.up) e.$1.hub];
  }

  /// Looks once: moves onto a circle's relays where none of Uplink's has answered for [after], and back where one
  /// answers again. Answers where it moved to (a circle relay's address, or one of Uplink's), or null where it stayed.
  Future<String?> look() async {
    if (_looking) return null;
    _looking = true;
    try {
      final on = _on;
      // Moved by hand meanwhile (another relay chosen in Settings, or the pill): no longer on the circle's.
      if (on != null && _hubUrl() != on.to) {
        _keep(null);
        return null;
      }
      if (on == null && !_official(_hubUrl())) {
        _downSince = null;
        return null;
      }
      final up = await _answering();
      if (up == null) return null;
      if (on != null) return up.isEmpty || _isBusy() ? null : await _back(on, up);
      if (up.isNotEmpty) {
        _downSince = null;
        _declined.clear();
        return null;
      }
      final since = _downSince ??= _now();
      if (_now().difference(since) < after || _isBusy()) return null;
      return await _away();
    } catch (_) {
      return null;
    } finally {
      _looking = false;
    }
  }

  bool _isBusy() => _busy?.call() ?? false;

  Future<String?> _back(OnCircleRelays on, List<String> up) async {
    final to = up.contains(on.from) ? on.from : up.first;
    await _move(to);
    _keep(null);
    _downSince = null;
    _declined.clear();
    net.noted('Back on Uplink\'s relays${officialRelayAt(to) == null ? '' : ', in ${officialRelayAt(to)!.city}'}');
    return to;
  }

  Future<String?> _away() async {
    final from = _hubUrl();
    for (final plan in await plans()) {
      final via = plan.via;
      // Straight over Direct by the host's `direct` (plans gives no straight way without one), or, for a relay of the
      // person's own, in this app as ever.
      final mine = plan.to.host.isNotEmpty && plan.to.host == _me();
      final url = via != null || mine ? plan.to.address : plan.to.directAddress!;
      if (via == null && !mine) {
        final ask = confirm;
        if (ask == null || _declined.contains(plan.circle.seed)) continue;
        // Asked again after the asking: Uplink's relays may have come back, a call begun, or the person moved.
        final yes = await ask(plan.to.hostName.isEmpty ? plan.circle.name : plan.to.hostName);
        if (!yes) {
          _declined.add(plan.circle.seed);
          continue;
        }
        if (_isBusy() || _hubUrl() != from) return null;
      }
      if (via != null) await hopVia!(via, plan.to);
      await _move(url, via: via);
      _keep(OnCircleRelays(circle: plan.circle.seed, circleName: plan.circle.name, from: from, to: url, via: via?.address ?? '', hostName: plan.to.hostName));
      net.noted('Uplink\'s relays didn\'t answer for ${after.inSeconds} s: on ${plan.circle.name}\'s relays${via == null ? ', directly' : ', through a hop'}');
      return url;
    }
    return null;
  }

  Future<void> _move(String url, {CircleRelayRoute? via}) {
    final given = move;
    if (given != null) return given(url, via: via);
    return net.setHub(url == Net.homeHub ? '' : url);
  }

  /// The ways onto the person's circles' relays, best first: a circle with two relays up or more (one the hop, picked
  /// at random among the others, so no one sees an address) before a circle with only one, which is reached straight
  /// over Direct only where its host gave a `direct` (or it is the person's own). Passed over: a circle with only one
  /// relay up and no `direct`, and, while nothing can hop yet ([hopVia] null), a circle with two or more.
  Future<List<CircleFallbackPlan>> plans() async {
    final hopped = <CircleFallbackPlan>[], straight = <CircleFallbackPlan>[];
    for (final c in _circles()) {
      final all = _relaysOf(c);
      if (all.isEmpty) continue;
      final up = [
        for (final (r, ok) in await Future.wait(all.map((r) async => (r, await _answers(r).catchError((_) => false)))))
          if (ok) r,
      ];
      if (up.isEmpty) continue;
      if (up.length == 1) {
        final only = up.single, me = _me();
        if (only.directAddress != null || (only.host.isNotEmpty && only.host == me)) straight.add(CircleFallbackPlan(c, only, null));
        continue;
      }
      if (hopVia == null) continue;
      final to = up[_random.nextInt(up.length)];
      final others = [for (final r in up) if (r.name != to.name) r];
      hopped.add(CircleFallbackPlan(c, to, others[_random.nextInt(others.length)]));
    }
    return [...hopped, ...straight];
  }
}
