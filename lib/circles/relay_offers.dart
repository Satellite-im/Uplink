import 'dart:async';

import '../net/home_record.dart' show canonicalHub;
import '../relay_host/address.dart';
import '../relay_host/hosting.dart';
import '../relay_host/relay_stats.dart' show HostCircleState;
import '../relay_host/remote_relay.dart';
import 'circles.dart';

/// The host's choice of circles in Settings › Host Relay, put into the circles themselves (Matt, 2026-12-06: "I'm
/// running a test relay and I'd like to open it up to a few circles but I can't see how to link them in the app"; the
/// choice was kept on this device and nothing was ever posted). For a relay hosted here and one on another device
/// alike:
///
/// - a circle turned on gets an offer ([CircleRelays.offerRelay]) with its share of the disk and the host's speeds,
///   offered again where the share or the address changed while it waits, never after a circle declined;
/// - where the host may grant relays in that circle (its owner or an admin), the offer is accepted at once: nobody
///   else need say yes to their own relay;
/// - a circle turned off has the relay withdrawn ([CircleRelays.withdraw]);
/// - [stateOf] is how each circle stands, for the dashboard's pills.
///
/// [sync] is cheap where there is nothing to do (no message is sent), so the pane calls it as it draws.
class RelayOffers {
  RelayOffers(this.circles);

  static final RelayOffers instance = RelayOffers(Circles.instance);

  final Circles circles;

  /// The relay's name and its address through the official relay it stays linked to, as its offers carry them; null
  /// while it has no name yet (never started) or names no official relay.
  static GhostRelayAddress? addressOf(ManagedRelay host) {
    String? name;
    String via;
    if (host is RemoteRelay) {
      name = host.paired.relay;
      via = host.paired.via;
    } else if (host is RelayHosting) {
      name = host.relayId;
      via = host.via;
    } else {
      return null;
    }
    if (name == null || !RelayCanon.isName(name)) return null;
    final v = canonicalHub(via);
    if (v == null || !v.endsWith('/hub')) return null;
    return GhostRelayAddress(relay: name, via: v);
  }

  /// What [host] offers the circle [room]: its share of the disk (the host's weights, evenly by default, everyone on
  /// Uplink counted where it is shared with them), and its speeds.
  static CircleRelayLimits limitsFor(ManagedRelay host, String room) {
    final l = host.limits!;
    final keys = [...host.circlesChosen, if (l.public) 'public'];
    final all = keys.fold<int>(0, (n, k) => n + l.weightOf(k));
    final disk = all == 0 ? l.disk : (l.disk * l.weightOf(room) / all).floor();
    return CircleRelayLimits(disk: disk, up: l.up, down: l.down, directWhenDown: l.directWhenDown);
  }

  final Set<ManagedRelay> _busy = {};
  final Set<ManagedRelay> _again = {};

  /// Puts [host]'s choice into its circles. Answers how many offers and withdrawals were posted.
  Future<int> sync(ManagedRelay host) async {
    if (_busy.contains(host)) {
      _again.add(host);
      return 0;
    }
    _busy.add(host);
    try {
      var done = 0;
      do {
        _again.remove(host);
        done += await _syncNow(host);
      } while (_again.contains(host));
      return done;
    } finally {
      _busy.remove(host);
    }
  }

  Future<int> _syncNow(ManagedRelay host) async {
    final a = addressOf(host);
    final me = circles.signer?.id;
    if (a == null || host.limits == null || me == null) return 0;
    final relays = circles.relays;
    final addr = '$a';
    final direct = host is RelayHosting ? GhostRelayAddress.parse(host.directUrl ?? '')?.node : null;
    final chosen = host.circlesChosen;
    var done = 0;
    for (final c in [...circles.all]) {
      final room = roomHashOf(c);
      final status = relays.statusIn(c, a.relay);
      final offer = relays.offerOf(c, a.relay);
      if (offer != null && offer.by != me) continue;
      if (chosen.contains(room)) {
        if (status == CircleRelayStatus.declined) continue;
        final want = limitsFor(host, room);
        final same = offer != null && offer.addr == addr && offer.disk == want.disk && offer.up == want.up && offer.down == want.down;
        // Offered again where nothing holds, or where it waits with other terms; once accepted, only a new address
        // (the grant keeps the terms it was given).
        final again = switch (status) {
          null || CircleRelayStatus.withdrawn => true,
          CircleRelayStatus.offered => !same,
          CircleRelayStatus.accepted => offer?.addr != addr,
          CircleRelayStatus.declined => false,
        };
        if (again && await relays.offerRelay(c, want, relay: a.relay, addr: addr, direct: direct)) done++;
        if (relays.statusIn(c, a.relay) == CircleRelayStatus.offered && relays.mayGrant(c) && await relays.accept(c, a.relay)) done++;
      } else if (status == CircleRelayStatus.offered || status == CircleRelayStatus.accepted) {
        if (await relays.withdraw(c, a.relay)) done++;
      }
    }
    // The grants its circles signed for it, where the relay on this device reads them (stage 4): it shows them to the
    // official relay it stays linked to, which places those circles' Files chunks on it and counts its room in their
    // spaces' limits.
    final grants = [
      for (final c in circles.all)
        for (final r in relays.liveOf(c))
          if (r.relay == a.relay) r.grant,
    ];
    if (host is RelayHosting) await host.setGrants(grants);
    if (host is RemoteRelay) await host.setGrants(grants);
    return done;
  }

  /// How the circle [room] stands with [host]: not offered yet, waiting for its owner or an admin, accepted, or
  /// declined.
  HostCircleState stateOf(ManagedRelay host, String room) {
    final a = addressOf(host);
    if (a == null) return HostCircleState.chosen;
    final c = circles.all.where((c) => roomHashOf(c) == room).firstOrNull;
    if (c == null) return HostCircleState.chosen;
    return switch (circles.relays.statusIn(c, a.relay)) {
      null || CircleRelayStatus.withdrawn => HostCircleState.chosen,
      CircleRelayStatus.offered => HostCircleState.waiting,
      CircleRelayStatus.accepted => HostCircleState.accepted,
      CircleRelayStatus.declined => HostCircleState.declined,
    };
  }
}
