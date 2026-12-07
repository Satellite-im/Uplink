part of 'circles.dart';

/// Circle relays offered to circles and granted by them (docs/CIRCLE_RELAYS.md, section 3, and its "Contracts between
/// the stages"; Matt, 2026-12-06: "people within circles they're a part of can use to bolster the network").
///
/// **The API, for the other stages.** One of these hangs off [Circles] ([Circles.relays]).
///
/// - Stage 1 (the wizard and the dashboard): [offerRelay] offers this device's relay to a circle with the limits the
///   host chose (its Direct node id goes too only where they turned on `directWhenDown`), [withdraw] takes it back (a circle turned off), and [statuses] is each circle's answer to this
///   identity's offers, by the circle's seed: [CircleRelayStatus.offered], `accepted`, `declined` or `withdrawn`.
/// - Stages 4 and 5 (Files storage, falling back): [Circles.relaysOf] is a circle's live grants, each a [CircleRelay]
///   with the relay's name ([CircleRelay.relay], its federation name) and how it is reached ([CircleRelay.addr], its
///   `ghost-relay://<name>?via=<official relay>` address), and [CircleRelay.direct], its Direct node id where the
///   host lets its circles reach it directly while Uplink's relays are down (never shown; stage 5 uses it only after
///   the member says yes to the warning that the host will see their IP address). Listen to [Circles] (or to this) for changes: a grant comes, is withdrawn or runs out.
/// - Stage 3 (the link): the grant a relay shows the official relays is [CircleRelay.grant], exactly as signed; the
///   relay checks it with relay/lib/circle_grants.dart.
///
/// **The three messages** go in the circle's own room, sealed with the circle's seed key and kept by the hub for whoever
/// is away (CircleRoom.sayRelay), each signed by its author's identity ([NetSigner], the hub key): `relay-offer` from
/// the host, `relay-grant` from the owner or an admin who accepts, and `relay-withdraw` from the host, the owner or an
/// admin. A withdraw by the owner or an admin of an offer never granted is a decline. The signature is P-256 over the
/// UTF-8 of the canonical JSON (keys sorted, no spaces) of every field but `sig`, in base64; `key` is the signer's
/// public key (33 bytes, hex), whose hub id is `by`.
///
/// **A grant is believed** where its room is this circle's ([roomHashOf]), its `owner` the circle's owner, its `by` the
/// owner or an admin the circle's manifest names now (an admin removed since can't grant), its roster (where `by` is an
/// admin) the owner-signed admin list naming them, and its `until` ahead and no more than [grantDays] (and a day) away.
/// The signer's app signs it again when fewer than [renewUnderDays] are left, while the signer is still the owner or an
/// admin and the relay hasn't been withdrawn ([renew]).
///
/// **Who sees what.** The relay's address and limits are sealed in the circle's room; the screens name a relay by its
/// host's name, never its address. The official relays will see a grant (stage 3), which names the circle by the hash
/// of its room only.
class CircleRelays extends ChangeNotifier {
  CircleRelays._(this._c);
  final Circles _c;

  /// How long a grant lasts, and how few of its days may be left before its signer's app renews it.
  static const grantDays = 90;
  static const renewUnderDays = 30;

  /// The clock, which a test moves.
  @visibleForTesting
  DateTime Function() clock = DateTime.now;
  int get _now => clock().millisecondsSinceEpoch;

  /// What has been heard of each circle, by its seed, then by the relay's name.
  final Map<String, Map<String, _RelayRecord>> _heard = {};

  final ValueNotifier<Map<String, CircleRelayStatus>> _statuses = ValueNotifier(const {});

  /// Each circle's answer to this identity's offers, by the circle's seed: what the dashboard shows.
  ValueListenable<Map<String, CircleRelayStatus>> get statuses => _statuses;

  /// Offers [limits] of this device's relay ([relay], its federation name; [addr], its address through the official
  /// relay it stays linked to, `ghost-relay://<name>?via=…` with no node id) to [circle]: posted, signed, in the
  /// circle's room, where its owner and admins see it to accept or decline. [direct], the relay's Direct node id, goes
  /// with it only where [CircleRelayLimits.directWhenDown] is on. False where this device has no identity, isn't in
  /// the circle's room, or the address isn't one of that shape.
  Future<bool> offerRelay(Circle circle, CircleRelayLimits limits, {required String relay, required String addr, String? direct}) async {
    final s = _c.signer;
    final room = _c._rooms[circle.seed];
    if (s == null || room == null || !RelayCanon.isName(relay) || !RelayCanon.isAddr(addr, relay)) return false;
    final d = limits.directWhenDown ? direct : null;
    if (d != null && !RelayCanon.isNode(d)) return false;
    final m = await RelayCanon.sign({'t': 'relay-offer', 'v': 1, 'relay': relay, 'addr': addr, 'direct': ?d, 'room': roomHashOf(circle), 'disk': limits.disk, 'up': limits.up, 'down': limits.down, 'at': _now}, s);
    _take(circle, m);
    room.sayRelay(m);
    return true;
  }

  /// Accepts [relay]'s offer in [circle], as its owner or an admin: a grant for [grantDays], posted in the room.
  Future<bool> accept(Circle circle, String relay) async {
    final offer = _heard[circle.seed]?[relay]?.offer;
    if (offer == null) return false;
    return _grant(circle, relay, offer.addr, offer.direct, (disk: offer.disk, up: offer.up, down: offer.down));
  }

  /// Declines [relay]'s offer in [circle], as its owner or an admin.
  Future<bool> decline(Circle circle, String relay) => withdraw(circle, relay);

  /// Takes [relay] back from [circle]: the host turning the circle off, or its owner or an admin ending the grant (or
  /// declining an offer). Members' apps stop using it for the circle at once.
  Future<bool> withdraw(Circle circle, String relay) async {
    final s = _c.signer;
    final room = _c._rooms[circle.seed];
    if (s == null || room == null) return false;
    final c = _c.bySeed(circle.seed) ?? circle;
    final host = _heard[c.seed]?[relay]?.offer?.by;
    if (s.id != host && !c.manifest.canSign(s.id)) return false;
    final m = await RelayCanon.sign({'t': 'relay-withdraw', 'v': 1, 'relay': relay, 'room': roomHashOf(c), 'at': _now}, s);
    _take(c, m);
    room.sayRelay(m);
    return true;
  }

  /// Whether this device's person may accept, decline or withdraw relays in [circle]: its owner or an admin.
  bool mayGrant(Circle circle) {
    final s = _c.signer;
    return s != null && (_c.bySeed(circle.seed) ?? circle).manifest.canSign(s.id);
  }

  /// The offers in [circle] waiting for its owner or an admin, oldest first.
  List<CircleRelayOffer> waiting(Circle circle) {
    final c = _c.bySeed(circle.seed) ?? circle;
    return [
      for (final r in (_heard[c.seed] ?? const <String, _RelayRecord>{}).values)
        if (r.offer != null && _statusOf(c, r) == CircleRelayStatus.offered) r.offer!,
    ]..sort((a, b) => a.at.compareTo(b.at));
  }

  /// The relays serving [circle] now: its live grants, with each relay's host where their offer was heard.
  List<CircleRelay> liveOf(Circle circle) {
    final c = _c.bySeed(circle.seed) ?? circle;
    final out = <CircleRelay>[];
    for (final r in (_heard[c.seed] ?? const <String, _RelayRecord>{}).values) {
      final g = r.grant;
      if (g == null || _statusOf(c, r) != CircleRelayStatus.accepted) continue;
      out.add(CircleRelay(relay: g.relay, addr: g.addr, direct: g.direct, host: r.offer?.by ?? '', disk: g.disk, up: g.up, down: g.down, until: g.until, by: g.by, grant: Map.unmodifiable(g.raw)));
    }
    return out..sort((a, b) => a.relay.compareTo(b.relay));
  }

  /// The offer of [relay] heard in [circle] (this identity's own among them); null where none was.
  CircleRelayOffer? offerOf(Circle circle, String relay) => _heard[(_c.bySeed(circle.seed) ?? circle).seed]?[relay]?.offer;

  /// [relay]'s standing in [circle]; null where nothing of it was heard.
  CircleRelayStatus? statusIn(Circle circle, String relay) {
    final c = _c.bySeed(circle.seed) ?? circle;
    final r = _heard[c.seed]?[relay];
    return r == null ? null : _statusOf(c, r);
  }

  /// Signs again every grant this identity signed that has fewer than [renewUnderDays] left, while it may still grant
  /// and the relay wasn't withdrawn. Answers how many were renewed. Run as a room opens, as a grant comes, and every few
  /// hours with the circles' other looks.
  Future<int> renew() async {
    final s = _c.signer;
    if (s == null) return 0;
    var done = 0;
    for (final c in [..._c.all]) {
      if (!c.manifest.canSign(s.id) || !_c._rooms.containsKey(c.seed)) continue;
      for (final r in [...?_heard[c.seed]?.values]) {
        final g = r.grant;
        if (g == null || g.by != s.id || _statusOf(c, r) != CircleRelayStatus.accepted) continue;
        if (g.until - _now >= const Duration(days: renewUnderDays).inMilliseconds) continue;
        if (await _grant(c, g.relay, g.addr, g.direct, (disk: g.disk, up: g.up, down: g.down))) done++;
      }
    }
    return done;
  }

  Future<bool> _grant(Circle circle, String relay, String addr, String? direct, ({int disk, int up, int down}) l) async {
    final s = _c.signer;
    final c = _c.bySeed(circle.seed) ?? circle;
    final room = _c._rooms[c.seed];
    final m = c.manifest;
    if (s == null || room == null || !m.canSign(s.id)) return false;
    final owner = m.ownerId;
    final grant = await RelayCanon.sign({
      't': 'relay-grant',
      'v': 1,
      'relay': relay,
      'addr': addr,
      'direct': ?direct,
      'room': roomHashOf(c),
      'owner': owner,
      'disk': l.disk,
      'up': l.up,
      'down': l.down,
      'until': _now + const Duration(days: grantDays).inMilliseconds,
      'roster': s.id == owner ? '' : RelayCanon.rosterOf(m),
    }, s);
    if (!_take(c, grant)) return false;
    room.sayRelay(grant);
    return true;
  }

  // --- what is heard ------------------------------------------------------------------------------------------------

  /// For a test: takes [m] as if heard in [circle]'s room. Answers whether it was believed.
  @visibleForTesting
  bool hear(Circle circle, Map<String, Object?> m) => _take(circle, m);

  /// Takes [m], heard in [circle]'s room (or made here), where it checks out and is newer than what is held. Answers
  /// whether it was taken.
  bool _take(Circle circle, Map<String, Object?> m) {
    final c = _c.bySeed(circle.seed) ?? circle;
    if (!RelayCanon.checks(m) || m['room'] != roomHashOf(c) || m['v'] != 1) return false;
    final relay = m['relay'];
    if (relay is! String || !RelayCanon.isName(relay)) return false;
    // An address naming a node, or a node id that isn't one, is refused: members reach a circle relay through hops.
    if (m['t'] != 'relay-withdraw' && (m['addr'] is! String || !RelayCanon.isAddr(m['addr'] as String, relay))) return false;
    if (m['direct'] != null && (m['direct'] is! String || !RelayCanon.isNode(m['direct'] as String))) return false;
    final r = (_heard[c.seed] ??= {})[relay] ??= _RelayRecord();
    final was = r.offer == null ? null : _statusOf(c, r);
    switch (m['t']) {
      case 'relay-offer':
        final o = CircleRelayOffer._of(m);
        if (o == null || (r.offer != null && r.offer!.at >= o.at)) return false;
        // A second person can't take over a relay someone else offered: the first host's name keeps it.
        if (r.offer != null && r.offer!.by != o.by) return false;
        r.offer = o;
      case 'relay-grant':
        final g = CircleRelayGrant._of(m);
        if (g == null || !_believe(c, g) || (r.grant != null && r.grant!.until >= g.until)) return false;
        r.grant = g;
      case 'relay-withdraw':
        final w = CircleRelayWithdraw._of(m);
        if (w == null || (r.withdraw != null && r.withdraw!.at >= w.at)) return false;
        if (w.by != r.offer?.by && !c.manifest.canSign(w.by)) return false;
        r.withdraw = w;
      default:
        return false;
    }
    _noteChange(c, relay, r, was);
    _changed();
    // A grant this device signed may be due again (one heard from another of its devices, say).
    if (m['t'] == 'relay-grant') unawaited(renew());
    return true;
  }

  /// A line in [c]'s system space where [relay] now stands otherwise than it did ([was]): offered, accepted, withdrawn
  /// or declined, named by its host (Matt, 2026-12-06: "the offer isn't making it to the circle chat", then "And then
  /// release"). A grant renewed, or an offer made again with new terms while it waits, says nothing new.
  void _noteChange(Circle c, String relay, _RelayRecord r, CircleRelayStatus? was) {
    final o = r.offer;
    if (o == null) return;
    final now = _statusOf(c, r);
    if (now == was) return;
    final kind = switch (now) {
      CircleRelayStatus.offered => SystemNoteKind.relayOffered,
      CircleRelayStatus.accepted => SystemNoteKind.relayAccepted,
      CircleRelayStatus.withdrawn => SystemNoteKind.relayWithdrawn,
      CircleRelayStatus.declined => SystemNoteKind.relayDeclined,
    };
    final g = r.grant, w = r.withdraw;
    final at = switch (now) {
      CircleRelayStatus.offered => o.at,
      CircleRelayStatus.accepted => g == null ? o.at : g.until - const Duration(days: grantDays).inMilliseconds,
      CircleRelayStatus.withdrawn || CircleRelayStatus.declined => w?.at ?? o.at,
    };
    _c._note(c.seed, [CircleSystemNote(kind: kind, id: relay, name: _c._nameIn(c, o.by), at: at)]);
  }

  /// Whether [g] is a grant to believe for [c] now (the top of the file says when).
  bool _believe(Circle c, CircleRelayGrant g) {
    final m = c.manifest;
    if (g.owner.isEmpty || g.owner != m.ownerId) return false;
    if (g.until > _now + const Duration(days: grantDays + 1).inMilliseconds) return false;
    if (g.by == g.owner) return true;
    if (!m.granted(g.by)) return false;
    return RelayCanon.rosterNames(g.roster, owner: g.owner, by: g.by);
  }

  CircleRelayStatus _statusOf(Circle c, _RelayRecord r) {
    final o = r.offer, g = r.grant, w = r.withdraw;
    // A grant counts from when it was made; an admin removed since signed nothing that still holds.
    final gAt = g != null && _believe(c, g) ? g.until - const Duration(days: grantDays).inMilliseconds : null;
    final latest = [o?.at ?? -1, gAt ?? -1, w?.at ?? -1].reduce(math.max);
    if (w != null && w.at == latest) {
      if (o != null && w.by == o.by) return CircleRelayStatus.withdrawn;
      return gAt != null && gAt <= w.at ? CircleRelayStatus.withdrawn : CircleRelayStatus.declined;
    }
    if (g != null && gAt == latest && g.until > _now && _believe(c, g)) return CircleRelayStatus.accepted;
    return CircleRelayStatus.offered;
  }

  void _changed() {
    final me = _c.signer?.id;
    _statuses.value = {
      for (final c in _c.all)
        for (final r in (_heard[c.seed] ?? const <String, _RelayRecord>{}).values)
          if (me != null && r.offer?.by == me) c.seed: _statusOf(c, r),
    };
    _keep();
    notifyListeners();
    _c._changedRelays();
  }

  /// Heard in [c]'s room: one of the three messages.
  void _heardIn(Circle c, String from, Map<String, dynamic> m) {
    if (m['t'] != 'relays') {
      _take(c, m.cast<String, Object?>());
      return;
    }
    // What someone holds, said again to whoever asked: each one as it was signed.
    final to = m['to'];
    if (to is String) _answering.remove('${c.seed}|$to')?.cancel();
    final list = m['m'];
    if (list is! List) return;
    for (final x in list.take(_againMost)) {
      if (x is Map) _take(c, x.cast<String, Object?>());
    }
  }

  /// The most records said again in one `relays`.
  static const _againMost = 60;

  /// Answers to a `sync?` waiting their turn, by circle and who asked.
  final Map<String, Timer> _answering = {};

  /// Someone came into [c]'s room and asked for what they lack: told what this device holds of its relays (the hub
  /// keeps a month, and a grant lasts ninety days), the lowest id here first and the rest a step later unless they hear
  /// it said meanwhile.
  void _asked(Circle c, CircleRoom room, String from) {
    final held = [
      for (final r in (_heard[c.seed] ?? const <String, _RelayRecord>{}).values) ...[?r.offer?.raw, ?r.grant?.raw, ?r.withdraw?.raw],
    ];
    if (held.isEmpty) return;
    final ids = [room.me, ...room.present.where((id) => id != from && id != room.me)]..sort();
    final key = '${c.seed}|$from';
    _answering.remove(key)?.cancel();
    _answering[key] = Timer(CircleRoom.step * (ids.indexOf(room.me).clamp(0, 12) + 1), () {
      _answering.remove(key);
      room.sayRelay({'t': 'relays', 'to': from, 'm': held.take(_againMost).toList()}, keep: false);
    });
  }

  /// Everything forgotten (Circles.clear).
  void _clear() {
    _heard.clear();
    for (final t in _answering.values) {
      t.cancel();
    }
    _answering.clear();
    _statuses.value = const {};
  }

  /// A circle left: what was heard of its relays goes.
  void _forget(String seed) {
    if (_heard.remove(seed) != null) _changed();
  }

  // --- kept with the device's choices (`circle_relays`) -------------------------------------------------------------

  void _keep() => _c._app?.set('circle_relays', jsonEncode({
        for (final e in _heard.entries) e.key: [for (final r in e.value.values) ...[?r.offer?.raw, ?r.grant?.raw, ?r.withdraw?.raw]],
      }));

  void _load(AppState app) {
    try {
      final j = jsonDecode(app.choice('circle_relays', '{}')) as Map;
      for (final e in j.entries) {
        final c = _c.bySeed('${e.key}');
        if (c == null || e.value is! List) continue;
        for (final m in e.value as List) {
          if (m is Map) _take(c, m.cast<String, Object?>());
        }
      }
    } catch (_) {}
  }
}

/// What has been heard of one relay in one circle: its newest offer, grant and withdraw.
class _RelayRecord {
  CircleRelayOffer? offer;
  CircleRelayGrant? grant;
  CircleRelayWithdraw? withdraw;
}

/// A relay's standing in a circle, as the host's dashboard shows it.
enum CircleRelayStatus { offered, accepted, declined, withdrawn }

/// The hex SHA-256 of [c]'s room id (Circle.room, as its UTF-8): how a grant and every count name a circle.
String roomHashOf(Circle c) => NetCrypto.hex(NetCrypto.sha256(utf8.encode(c.room)));

/// What a relay offers a circle: disk in bytes, and upload and download in bytes a second, 0 for no cap (stage 1's
/// limits, `lib/relay_host/limits.dart`, of which these three go to a circle).
@immutable
class CircleRelayLimits {
  const CircleRelayLimits({required this.disk, this.up = 0, this.down = 0, this.directWhenDown = false});
  final int disk, up, down;

  /// "Let my circles reach me directly if Uplink's relays are down": the relay's Direct node id goes with its offers.
  final bool directWhenDown;

  /// From stage 1's limits as written (`{"v":1,"disk":…,"up":…,"down":…,"directWhenDown":bool,…}`).
  factory CircleRelayLimits.fromJson(Map<String, Object?> j) => CircleRelayLimits(disk: _int(j['disk']), up: _int(j['up']), down: _int(j['down']), directWhenDown: j['directWhenDown'] == true);
}

int _int(Object? v) => v is int && v >= 0 ? v : 0;

/// An offer, as heard.
@immutable
class CircleRelayOffer {
  const CircleRelayOffer._(this.relay, this.addr, this.direct, this.disk, this.up, this.down, this.by, this.at, this.raw);
  final String relay, addr;

  /// Its Direct node id, where the host lets its circles reach it directly while Uplink's relays are down.
  final String? direct;
  final int disk, up, down;

  /// The host's hub id, and when it was offered (ms).
  final String by;
  final int at;
  final Map<String, Object?> raw;

  static CircleRelayOffer? _of(Map<String, Object?> m) {
    if (m['at'] is! int) return null;
    return CircleRelayOffer._(m['relay'] as String, m['addr'] as String, m['direct'] as String?, _int(m['disk']), _int(m['up']), _int(m['down']), m['by'] as String, m['at'] as int, RelayCanon.bare(m));
  }
}

/// A grant, as heard.
@immutable
class CircleRelayGrant {
  const CircleRelayGrant._(this.relay, this.addr, this.direct, this.owner, this.disk, this.up, this.down, this.until, this.by, this.roster, this.raw);
  final String relay, addr, owner;
  final String? direct;
  final int disk, up, down, until;
  final String by, roster;
  final Map<String, Object?> raw;

  static CircleRelayGrant? _of(Map<String, Object?> m) {
    if (m['until'] is! int || m['owner'] is! String) return null;
    return CircleRelayGrant._(m['relay'] as String, m['addr'] as String, m['direct'] as String?, m['owner'] as String, _int(m['disk']), _int(m['up']), _int(m['down']), m['until'] as int, m['by'] as String, m['roster'] is String ? m['roster'] as String : '', RelayCanon.bare(m));
  }
}

/// A withdraw, as heard.
@immutable
class CircleRelayWithdraw {
  const CircleRelayWithdraw._(this.by, this.at, this.raw);
  final String by;
  final int at;
  final Map<String, Object?> raw;

  static CircleRelayWithdraw? _of(Map<String, Object?> m) => m['at'] is int ? CircleRelayWithdraw._(m['by'] as String, m['at'] as int, RelayCanon.bare(m)) : null;
}

/// A relay serving a circle ([Circles.relaysOf]).
@immutable
class CircleRelay {
  const CircleRelay({required this.relay, required this.addr, this.direct, required this.host, required this.disk, required this.up, required this.down, required this.until, required this.by, required this.grant});

  /// The relay's federation name (32 hex digits) and its `ghost-relay://<name>?via=…` address. Never shown.
  final String relay, addr;

  /// Its Direct node id (64 hex digits), only where its host lets its circles reach it directly while Uplink's relays
  /// are down; null otherwise. Never shown: it leads to the host's device and address (stage 5 asks the member first).
  final String? direct;

  /// Its host's hub id, where their offer was heard ('' where not); named on screens by who they are.
  final String host;

  /// What the grant accepted: disk in bytes, rates in bytes a second (0 no cap).
  final int disk, up, down;

  /// When the grant ends (ms), unless renewed, and who signed it.
  final int until;
  final String by;

  /// The grant as signed, for the relay to show the official relays (stage 3).
  final Map<String, Object?> grant;
}

/// Signing and checking the three messages (the top of the file says how).
abstract final class RelayCanon {
  /// A relay's federation name: 32 hex digits.
  static bool isName(String s) => RegExp(r'^[0-9a-f]{32}$').hasMatch(s);

  /// A Direct node id: 64 hex digits.
  static bool isNode(String s) => RegExp(r'^[0-9a-f]{64}$').hasMatch(s);

  /// Whether [addr] is [relay]'s address through an official relay: `ghost-relay://<relay>?via=<hub>`, with no node id.
  static bool isAddr(String addr, String relay) {
    final a = GhostRelayAddress.parse(addr);
    return a != null && a.relay == relay && a.node == null && a.via != null && !addr.contains('n=');
  }

  /// The UTF-8 of [m]'s canonical JSON: every field but `sig`, keys sorted, no spaces.
  static List<int> canonical(Map<String, Object?> m) {
    final keys = m.keys.where((k) => k != 'sig').toList()..sort();
    return utf8.encode(jsonEncode({for (final k in keys) k: m[k]}));
  }

  /// A copy of [m] as heard.
  static Map<String, Object?> bare(Map<String, Object?> m) => Map.unmodifiable(m);

  /// [body] signed by [s]: with `by`, `key` and `sig`.
  static Future<Map<String, Object?>> sign(Map<String, Object?> body, NetSigner s) async {
    final m = {...body, 'by': s.id, 'key': NetCrypto.hex(s.publicKey)};
    return {...m, 'sig': base64.encode(await s.sign(canonical(m)))};
  }

  /// Whether [m] is signed by the key it names, whose hub id is its `by`.
  static bool checks(Map<String, Object?> m) {
    final by = m['by'], key = m['key'], sig = m['sig'];
    if (by is! String || key is! String || sig is! String || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(key)) return false;
    try {
      final k = NetCrypto.unhex(key);
      return NetCrypto.idOf(k) == by && NetCrypto.verifyOnce(k, canonical(m), base64.decode(sig));
    } catch (_) {
      return false;
    }
  }

  /// The admin list of [m] as a grant carries it: base64 of the canonical JSON `{"g":…,"gs":…,"gv":…,"o":…}`, the
  /// owner's key, the list's generation, each admin's grant and the owner's signature over the generation (hex, as the
  /// manifest keeps them).
  static String rosterOf(CircleManifest m) {
    final grants = {for (final k in (m.adminGrants.keys.toList()..sort())) k: m.adminGrants[k]};
    final body = <String, Object?>{'g': grants, 'gs': m.grantsSig ?? '', 'gv': m.grantsVersion, 'o': m.owner};
    return base64.encode(utf8.encode(jsonEncode(body)));
  }

  /// Whether [roster] is an admin list the owner whose hub id is [owner] signed, naming [by] an admin with the owner's
  /// grant: what relay/lib/circle_grants.dart checks on the relay.
  static bool rosterNames(String roster, {required String owner, required String by}) {
    try {
      final j = jsonDecode(utf8.decode(base64.decode(roster)));
      if (j is! Map || j['o'] is! String || j['gv'] is! int || j['g'] is! Map) return false;
      final o = j['o'] as String;
      final ownerKey = NetCrypto.unhex(o);
      if (ownerKey.length != 33 || NetCrypto.idOf(ownerKey) != owner) return false;
      final grants = {for (final e in (j['g'] as Map).entries) '${e.key}': '${e.value}'};
      final gv = j['gv'] as int;
      if (gv > 0) {
        final gs = j['gs'];
        if (gs is! String || !NetCrypto.verifyOnce(ownerKey, CircleManifest.grantsMessage(o, gv, grants), NetCrypto.unhex(gs))) return false;
      }
      final g = grants[by];
      return g != null && NetCrypto.verifyOnce(ownerKey, CircleManifest.grantMessage(o, by), NetCrypto.unhex(g));
    } catch (_) {
      return false;
    }
  }
}
