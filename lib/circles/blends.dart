part of 'circles.dart';

/// What the app does with blends (lib/circles/blend.dart says what one is): making a space one, inviting and taking out
/// circles, accepting an invite and leaving, the key and the list said in the blend's room, the tag a message carries,
/// and who may moderate whom. One of these hangs off [Circles] ([Circles.blends]); it keeps the lists heard and the
/// keys held with the device's choices (`circles_blends`).
///
/// **Invites** (Matt, 2026-11-29: "find ways to make it more intuitive to use and ways to send blend invites cleanly").
/// Each invite is for one circle, and is made as it is sent, never ahead: to a friend in the app ([sendInvites], which
/// reaches their device as a [BlendOffer], as a circle's invite does), to another circle of this device's at once
/// ([bringIn], with no code at all), or as a link, a QR code or the share sheet ([invite]). The host's record says who
/// each went to and when; one nobody took up in [blendInviteLasts] is taken back ([sweepLapsed]).
///
/// In the blend's room (the space's chat room) four words go sealed with the seed's key alone, since a device without
/// the blend's key has to read them (HangoutRoom.blendWords):
///
/// - `blend`: the list ([BlendRoster]), said by a host admin's device whenever it changes, kept by the hub;
/// - `blend?`: a device lacking the key asks for it, and a host device that has the list says it again to them;
/// - `blend-hi`: a guest circle's owner or admin saying it has come in, its name, colour and moderators, sealed under
///   its secret and signed, so the host fills in its place in the list;
/// - `blend-bye`: the same, saying it has gone, so the host takes it out and makes a new key.
class CircleBlends {
  CircleBlends._(this._c);
  final Circles _c;

  /// The newest list heard for each blend, by the space's seed.
  final Map<String, BlendRoster> _rosters = {};

  /// What this device last said in each blend as a guest's `blend-hi`, and the list it last said as a host's: said again
  /// only when it changes.
  final Map<String, String> _said = {};

  /// When the list was last asked for in each blend (ms): at most once in [_askEvery].
  final Map<String, int> _asked = {};
  static const _askEvery = Duration(seconds: 20);

  /// What each blend's chat is told of its circles coming and going, oldest first, by the space's seed: written here as
  /// the list changes, as a circle's system space is of its people (lib/circles/welcome.dart).
  final Map<String, List<CircleSystemNote>> _notes = {};
  static const _notesKept = 60;

  /// The circle of this device's that it speaks from in a blend more than one of them is in, by the space's seed: the
  /// one whose list the blend was last opened from, or the one chosen beside the composer ([speakFrom]).
  final Map<String, String> _as = {};

  /// Blend invites offered to this device and not yet answered, the newest first: a friend's ([sendInvites]) and links
  /// opened from outside the app, until each is taken up by one of this device's circles ([accept]) or dismissed.
  List<BlendOffer> offers = [];
  static const _offersKept = 12;

  /// Told when a circle comes into a blend this device may manage, as it does: the frame says so.
  void Function(String seed, String circle, String space)? onCame;

  /// For a test: how an invite is handed to a friend, in place of the network.
  @visibleForTesting
  Future<bool> Function(Buddy friend, Map<String, Object?> body)? sendOverride;

  BlendKeys get keys => BlendKeys.app;

  void _load(AppState app) {
    try {
      final j = jsonDecode(app.choice('circles_blends', '{}'));
      if (j is! Map) return;
      for (final e in ((j['r'] as Map?) ?? const {}).entries) {
        final r = BlendRoster.fromJson(e.value);
        if (r != null && r.seed == e.key) _rosters['${e.key}'] = r;
      }
      _said.addAll(((j['s'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')));
      keys.load(j['k']);
      for (final e in ((j['n'] as Map?) ?? const {}).entries) {
        _notes['${e.key}'] = [for (final n in (e.value is List ? e.value as List : const [])) ?CircleSystemNote.fromJson(n)];
      }
      _as.addAll(((j['a'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')));
      offers = [for (final o in (j['o'] is List ? j['o'] as List : const [])) ?BlendOffer.fromJson(o)];
    } catch (_) {}
    keys.onChange = _keep;
  }

  void _keep() {
    _c._app?.set(
      'circles_blends',
      jsonEncode({
        'r': {for (final e in _rosters.entries) e.key: e.value.toJson()},
        's': _said,
        'k': keys.toJson(),
        'n': {for (final e in _notes.entries) if (e.value.isNotEmpty) e.key: [for (final n in e.value) n.toJson()]},
        'a': _as,
        'o': [for (final o in offers) o.toJson()],
      }),
    );
  }

  /// Everything held of the blend [seed] let go: no circle of this device's is in it any more.
  void _forget(String seed) {
    _rosters.remove(seed);
    _said.removeWhere((k, _) => k == seed || k == 'r:$seed' || k.startsWith('h:$seed:'));
    _notes.remove(seed);
    _as.remove(seed);
    keys.forget(seed);
    _keep();
  }

  // --- what a space is in a blend -----------------------------------------------------------------------------------

  /// The circle of this device's that hosts the blend [seed], with its record; null where none does.
  ({Circle circle, CircleSpace space, BlendHost host})? hostOf(String seed) {
    for (final c in _c.all) {
      final s = c.space(seed);
      final h = s?.blendHost;
      if (s != null && h != null) return (circle: c, space: s, host: h);
    }
    return null;
  }

  /// The circles of this device's that are guests in the blend [seed], with their records.
  List<({Circle circle, CircleSpace space, BlendGuest guest})> guestsOf(String seed) => [
        for (final c in _c.all)
          if (c.space(seed) case final s? when s.blendGuest != null) (circle: c, space: s, guest: s.blendGuest!),
      ];

  /// The host circle's owner key for [seed]: whose list to believe. Empty where this device isn't in it.
  String hostOwnerOf(String seed) => hostOf(seed)?.circle.owner ?? guestsOf(seed).firstOrNull?.guest.hostOwner ?? '';

  /// The list this device holds for [seed].
  BlendRoster? rosterOf(String seed) => _rosters[seed];

  /// The circles in the blend [seed], the host first: as the list says, or, on a host device before any list, as its
  /// record does.
  List<BlendMember> membersOf(String seed) {
    final r = _rosters[seed];
    if (r != null) return r.members;
    final h = hostOf(seed);
    if (h != null) {
      return [
        BlendMember(id: blendHostId, name: h.circle.name, hue: h.circle.hue, mods: _modsOf(h.circle.manifest)),
        for (final g in h.host.joined) BlendMember(id: g.id, name: g.name.isEmpty ? 'Circle' : g.name, hue: g.hue, mods: g.mods, joined: g.joined),
      ];
    }
    final g = guestsOf(seed).firstOrNull;
    return g == null ? const [] : [BlendMember(id: blendHostId, name: g.guest.hostName, hue: g.guest.hostHue)];
  }

  /// Whether another circle shares the blend [seed] yet: a guest's always, a host's once a circle has accepted. A space
  /// only opened to blend, with nobody else in it, is not drawn as one (Matt, 2026-11-29).
  bool blended(String seed) => guestsOf(seed).isNotEmpty || (hostOf(seed)?.host.joined.isNotEmpty ?? false);

  /// What the blend [seed]'s chat is told of its circles coming and going, oldest first.
  List<CircleSystemNote> notesIn(String seed) => List.unmodifiable(_notes[seed] ?? const <CircleSystemNote>[]);

  // --- which circle this device speaks from --------------------------------------------------------------------------

  /// The circles of this device's that are in the blend [seed], the host first.
  List<Circle> circlesHere(String seed) => [if (hostOf(seed) case final h?) h.circle, for (final g in guestsOf(seed)) g.circle];

  /// The circle this device speaks from in the blend [seed]: the one last chosen ([speakFrom]) or come in by ([cameBy])
  /// where it is still in the blend, else the first of [circlesHere]. Null where none of its circles is in it.
  Circle? speaksFrom(String seed) {
    final here = circlesHere(seed);
    final chosen = _as[seed];
    return here.where((c) => c.seed == chosen).firstOrNull ?? here.firstOrNull;
  }

  /// [space] as the circle this device speaks from there has it: what its room is held with (Voice.hangoutFor), so the
  /// tag on what is written and the roles that bind it are that circle's, whichever circle's list asked for the room.
  VoiceChannel channelAs(VoiceChannel space) {
    if (!space.blend) return space;
    final from = speaksFrom(space.seed);
    final s = from?.space(space.seed);
    return from == null || s == null ? space : from.channelOf(s);
  }

  /// The blend [seed] is spoken from [c] from now on: chosen beside the composer by someone in more than one of its
  /// circles. Its room, where it is held, turns to that circle.
  void speakFrom(Circle c, String seed) {
    final s = c.space(seed);
    if (s == null || !s.isBlend || _as[seed] == c.seed) return;
    _as[seed] = c.seed;
    _keep();
    final ch = c.channelOf(s);
    final room = Voice.instance.heldHangout(ch);
    if (room != null && room.channel.circle != ch.circle) room.updateChannel(ch);
    _c._tell();
  }

  /// [space] was opened from its circle's list: in a blend, that is the circle spoken from.
  void cameBy(VoiceChannel space) {
    final c = space.blend ? _c.circleOf(space) : null;
    if (c != null) speakFrom(c, space.seed);
  }

  /// The circle this device speaks from in [space], a blend: the one it came in by ([VoiceChannel.circle]).
  BlendTag? tagFor(VoiceChannel space) {
    final c = _c.circleOf(space);
    final s = c?.space(space.seed);
    if (c == null || s == null) return null;
    if (s.blendHost != null) return BlendTag(id: blendHostId, name: c.name, hue: c.hue);
    final g = s.blendGuest;
    return g == null ? null : BlendTag(id: g.id, name: c.name, hue: c.hue);
  }

  /// How [said] is drawn in the blend [seed]: as the list names its circle where it names it, else as it was said.
  BlendTag shown(String seed, BlendTag said) => membersOf(seed).where((m) => m.id == said.id).firstOrNull?.tag ?? said;

  /// Whether this device's circle was taken out of the blend [seed] (or the blend ended): a list newer than any key
  /// held names no box for it.
  bool outOf(String seed) {
    final r = _rosters[seed];
    if (r == null || hostOf(seed) != null) return false;
    final mine = guestsOf(seed);
    return mine.isNotEmpty && mine.every((g) => !r.boxes.containsKey(g.guest.id)) && r.epoch >= keys.newest(seed);
  }

  /// The ids that may moderate a circle: its owner and the admins the owner granted.
  static List<String> _modsOf(CircleManifest m) => [if (m.ownerId.isNotEmpty) m.ownerId, for (final id in m.adminGrants.keys.toList()..sort()) if (m.granted(id)) id];

  /// Whether [by] may moderate [target] in the blend [space] (delete what they wrote, mute them, put them out of the
  /// call): the host circle's owner and admins anyone; a guest circle's owner and admins their own circle's people, by
  /// the circle [tag] they speak from. Nobody but themselves the host circle's owner.
  bool mayModerate(VoiceChannel space, String by, String target, BlendTag? tag) {
    if (!space.blend || by.isEmpty) return false;
    final members = membersOf(space.seed);
    if (members.isEmpty) return false;
    bool isIn(List<String> ids, String id) => ids.contains(id) || ids.contains(_c.sameAs(id));
    final owner = hostOwnerOf(space.seed);
    if (owner.isNotEmpty && isIn([NetCrypto.idOf(NetCrypto.unhex(owner))], target) && !isIn([target], by)) return false;
    if (isIn(members.first.mods, by)) return true;
    if (tag == null || tag.id == blendHostId) return false;
    final circle = members.where((m) => m.id == tag.id).firstOrNull;
    return circle != null && isIn(circle.mods, by);
  }

  // --- changing a blend ---------------------------------------------------------------------------------------------

  /// [c]'s next manifest with the space [seed] changed by [change].
  Future<bool> _setSpace(Circle c, String seed, CircleSpace Function(CircleSpace s) change) {
    if (c.space(seed) == null) return Future.value(false);
    return _c._publish(c, (m) => m.next(spaces: [for (final s in m.spaces) s.seed == seed ? change(s) : s]));
  }

  /// Makes [seed], a space of [c], a blend: its first key, said in its room. Whoever may manage [c]'s spaces.
  Future<bool> enable(Circle c, String seed) async {
    final s = c.space(seed);
    if (s == null || s.isBlend || !_c.can(c, CirclePerm.spaces)) return false;
    if (!await _setSpace(c, seed, (s) => s.withBlendHost(BlendHost.fresh()))) return false;
    await _queued();
    return true;
  }

  /// Ends the blend [seed] of [c]: every guest circle taken out (a last list with no box for any), then the space is
  /// [c]'s alone again, sealed as its other spaces are.
  Future<bool> disable(Circle c, String seed) async {
    final h = hostOf(seed);
    if (h == null || h.circle.seed != c.seed || !_c.can(c, CirclePerm.spaces)) return false;
    if (h.host.circles.isNotEmpty) {
      if (!await _setSpace(c, seed, (s) => s.withBlendHost(h.host.rotated(circles: const [])))) return false;
      await _queued();
    }
    final ok = await _setSpace(_c.bySeed(c.seed) ?? c, seed, (s) => s.withBlendHost(null));
    if (ok && guestsOf(seed).isEmpty) _forget(seed);
    return ok;
  }

  /// An invite for one more circle into the blend [seed] of [c]: a secret made for it, kept in [c]'s record, its box in
  /// the list said at once (so the circle reads the blend as soon as it accepts, whether or not a host admin is about
  /// then). Null where there is no room for more ([blendCirclesMax]) or this device may not.
  ///
  /// [to] says who it is for, as the host's admins will see it among the invites waiting: a friend's name, a circle's,
  /// or nothing for a link.
  Future<BlendInvite?> invite(Circle c, String seed, {String to = ''}) async {
    final h = hostOf(seed);
    if (h == null || h.circle.seed != c.seed || !h.host.roomForMore || !_c.can(c, CirclePerm.spaces)) return null;
    final fresh = BlendCircle.invite(to: to);
    if (!await _setHost(c, seed, (host) => host.roomForMore ? host.withCircles([...host.circles, fresh]) : null)) return null;
    await _queued();
    final now = _c.bySeed(c.seed) ?? c;
    return BlendInvite(seed: seed, secret: fresh.secret, hostOwner: now.owner, hostName: now.name, hostHue: now.hue, name: h.space.name, kind: h.space.kind, made: fresh.made);
  }

  /// The invite already made for the circle [id] of the blend [seed], to give again; null where there is none.
  BlendInvite? inviteOf(String seed, String id) {
    final h = hostOf(seed);
    final g = h?.host.byId(id);
    if (h == null || g == null) return null;
    return BlendInvite(seed: seed, secret: g.secret, hostOwner: h.circle.owner, hostName: h.circle.name, hostHue: h.circle.hue, name: h.space.name, kind: h.space.kind, made: g.made);
  }

  /// [c]'s next manifest with the host's record of the blend [seed] changed by [change], which is given the record as
  /// the manifest then has it (not as it was when the change was asked for) and gives null to leave it be.
  Future<bool> _setHost(Circle c, String seed, BlendHost? Function(BlendHost host) change) async {
    final have = _c.bySeed(c.seed) ?? c;
    final now = have.space(seed)?.blendHost;
    // Nothing to change: no manifest is made for it.
    if (now == null || change(now) == null) return false;
    var changed = false;
    final ok = await _setSpace(have, seed, (s) {
      final host = s.blendHost;
      final next = host == null ? null : change(host);
      if (next == null) return s;
      changed = true;
      return s.withBlendHost(next);
    });
    return ok && changed;
  }

  /// Takes back the invite [id] of the blend [seed] where nobody took it up, with no new key: for one that never left
  /// this device (the friend it was for could not be reached).
  Future<void> _dropInvite(Circle c, String seed, String id) async {
    if (await _setHost(c, seed, (host) => host.byId(id)?.pending == true ? host.withCircles([for (final g in host.circles) if (g.id != id) g]) : null)) await _queued();
  }

  /// Sends each of [friends] an invite of their own into the blend [seed] of [c], in the app: it reaches their device as
  /// an offer ([BlendOffer]) to bring one of their circles in, as a circle's invite reaches it. Gives back those who
  /// could not be reached, and those there was no room left for.
  Future<List<Buddy>> sendInvites(Circle c, String seed, List<Buddy> friends) async {
    final missed = <Buddy>[];
    final by = Me.instance.shownName.isEmpty ? 'Someone' : Me.instance.shownName;
    for (final f in friends) {
      if (sendOverride == null && Net.instance.byId(f.id) == null) {
        missed.add(f);
        continue;
      }
      final inv = await invite(_c.bySeed(c.seed) ?? c, seed, to: f.shown);
      if (inv == null) {
        missed.add(f);
        continue;
      }
      if (!await _sendTo(f, {'t': 'blend-invite', 'l': inv.link, 'by': by})) {
        await _dropInvite(_c.bySeed(c.seed) ?? c, seed, inv.id);
        missed.add(f);
      }
    }
    return missed;
  }

  Future<bool> _sendTo(Buddy f, Map<String, Object?> body) async {
    final o = sendOverride;
    if (o != null) return o(f, body);
    final peer = Net.instance.byId(f.id);
    if (peer == null) return false;
    try {
      return (await Net.instance.send(peer, Envelope(kind: 'voice', body: body))).sent;
    } catch (_) {
      return false;
    }
  }

  /// Brings [guest], another circle of this device's whose spaces it may manage, into the blend [seed] that [c] hosts,
  /// at once: the invite made and taken up here, with no code to pass on. False where either circle may not be changed
  /// from here, or there is no room.
  Future<bool> bringIn(Circle c, String seed, Circle guest) async {
    if (guest.seed == c.seed || guest.space(seed) != null || !_c.can(guest, CirclePerm.spaces)) return false;
    final inv = await invite(_c.bySeed(c.seed) ?? c, seed, to: guest.name);
    if (inv == null) return false;
    if (!await accept(_c.bySeed(guest.seed) ?? guest, inv)) {
      await _dropInvite(_c.bySeed(c.seed) ?? c, seed, inv.id);
      return false;
    }
    return true;
  }

  /// Invites nobody took up in [blendInviteLasts] are taken back from the blends this device may manage, and a new key
  /// made for each blend that had one: whoever holds a lapsed invite could have read the blend with it.
  ///
  /// [only]: the one blend to look at. A blend's room has to have been heard first (a circle saying it came in, kept by
  /// the hub, makes its invite no longer one), so the sweep that follows a room opening is of that room's blend alone.
  Future<void> sweepLapsed({int? now, String? only}) async {
    final at = now ?? DateTime.now().millisecondsSinceEpoch;
    for (final c in [..._c.all]) {
      if (!_c.can(c, CirclePerm.spaces)) continue;
      for (final s in c.manifest.spaces) {
        if (only != null && s.seed != only) continue;
        if (!(s.blendHost?.circles.any((g) => g.lapsed(at)) ?? false)) continue;
        final ok = await _setHost(_c.bySeed(c.seed) ?? c, s.seed, (host) => host.circles.any((g) => g.lapsed(at)) ? host.rotated(circles: [for (final g in host.circles) if (!g.lapsed(at)) g]) : null);
        if (ok) await _queued();
      }
    }
  }

  // --- invites offered to this device ----------------------------------------------------------------------------------

  /// The newest offer that came since the app started and wasn't answered: the banner over everything says it.
  BlendOffer? get offerNow => offers.where((o) => o.fresh && !o.later).firstOrNull;

  BlendOffer? offerOf(String id) => offers.where((o) => o.id == id).firstOrNull;

  /// The invite in [link] offered by [from] (a friend's name, or empty for a link opened): waiting among [offers] until
  /// one of this device's circles takes it up or it is dismissed. Offered again, it comes back to the top as new. Null
  /// where [link] holds no invite, or a circle of this device's took this very one up already.
  BlendOffer? offer(String link, {String from = ''}) {
    final inv = BlendInvite.parse(link);
    if (inv == null) return null;
    if (guestsOf(inv.seed).any((g) => g.guest.id == inv.id)) return null;
    final had = offerOf(inv.id);
    // The link alone, where it came among other words.
    final kept = BlendInvite.linkIn(link) ?? link.trim();
    final o = BlendOffer(link: kept, invite: inv, from: from.isNotEmpty ? from : (had?.from ?? ''), at: DateTime.now(), fresh: true);
    _setOffers([o, ...offers.where((x) => x.id != inv.id).take(_offersKept - 1)]);
    return o;
  }

  /// Not now: put off, kept under Invites in the Circles tab until it is taken up or dismissed.
  void laterOffer(String id) {
    if (offerOf(id) == null) return;
    _setOffers([for (final o in offers) o.id == id ? o.copyWith(later: true, fresh: false) : o]);
  }

  /// Put away for good. A friend sending it again brings it back.
  void dismissOffer(String id) {
    if (offerOf(id) == null) return;
    _setOffers([for (final o in offers) if (o.id != id) o]);
  }

  /// Seen where it waits (its banner pressed): no banner for it any more, its card stays.
  void seenOffer(String id) {
    if (offerOf(id)?.fresh != true) return;
    _setOffers([for (final o in offers) o.id == id ? o.copyWith(fresh: false) : o]);
  }

  void _setOffers(List<BlendOffer> next) {
    offers = next;
    _keep();
    _c._tell();
  }

  /// An envelope from the network: a friend's blend invite is put among [offers]; anything else is passed over.
  void _received(Received r) {
    if (r.envelope.kind != 'voice' || r.envelope.body['t'] != 'blend-invite') return;
    // Only from a friend, as a circle's invite is.
    final friend = Buddies.instance.byId(r.peer.id);
    if (friend?.state != 'yes') return;
    final link = r.envelope.body['l'];
    if (link is! String || link.length > 2000) return;
    offer(link, from: friend?.shown ?? '${r.envelope.body['by'] ?? 'A friend'}');
  }

  /// Takes the circle [id] out of the blend [seed] (or calls back its invite): a new key, said to the circles still in.
  Future<bool> removeCircle(Circle c, String seed, String id) async {
    final h = hostOf(seed);
    if (h == null || h.circle.seed != c.seed || h.host.byId(id) == null || !_c.can(c, CirclePerm.spaces)) return false;
    final ok = await _setSpace(c, seed, (s) => s.withBlendHost(h.host.rotated(circles: [for (final g in h.host.circles) if (g.id != id) g])));
    if (ok) await _queued();
    return ok;
  }

  /// Why [guest] can't take [inv] up, in words; null where it can.
  String? whyNot(Circle guest, BlendInvite inv) {
    if (inv.lapsed(DateTime.now().millisecondsSinceEpoch)) return 'This invite has lapsed. Ask ${inv.hostName} for a new one.';
    // Its host first: the space is its own, which "already in it" would say less well.
    if (guest.owner == inv.hostOwner && hostOf(inv.seed)?.circle.seed == guest.seed) return '${guest.name} hosts this blend.';
    if (guest.space(inv.seed) != null) return '${inv.name} is already in ${guest.name}.';
    if (!_c.can(guest, CirclePerm.spaces)) return 'Only people who can manage ${guest.name}\'s spaces can add a blend to it.';
    return null;
  }

  /// [guest] (whose spaces this device may manage) takes [inv] up: the blend is listed among its spaces, and the host
  /// told it has come in.
  Future<bool> accept(Circle guest, BlendInvite inv, {String? section}) async {
    if (whyNot(guest, inv) != null) return false;
    Analytics.instance.capture(UsageEvent.circleJoined, {'via': 'blend'});
    final last = guest.manifest.spaces.fold(-1, (n, s) => s.order > n ? s.order : n);
    final space = CircleSpace(seed: inv.seed, name: inv.name, kind: inv.kind, order: last + 1, section: section)
        .withBlendGuest(BlendGuest(secret: inv.secret, hostOwner: inv.hostOwner, hostName: inv.hostName, hostHue: inv.hostHue));
    final ok = await _c._publish(guest, (m) => m.next(spaces: [...m.spaces, space]));
    if (ok) {
      // Its offer here is answered.
      if (offerOf(inv.id) != null) _setOffers([for (final o in offers) if (o.id != inv.id) o]);
      await _queued();
    }
    return ok;
  }

  /// [guest] leaves the blend [seed]: the host told (so it makes a new key the circle won't have), and the space taken
  /// out of [guest]'s list.
  Future<bool> leave(Circle guest, String seed) async {
    final g = guest.space(seed)?.blendGuest;
    if (g == null || !_c.can(guest, CirclePerm.spaces)) return false;
    final ch = guest.channelOf(guest.space(seed)!);
    final room = Voice.instance.heldHangout(ch) ?? Voice.instance.hangoutFor(ch);
    final s = _c.signer;
    if (room != null && s != null) {
      final said = await _signedWords(guest.manifest, s, 'bye', seed, g.id, {'bye': 1, 'at': DateTime.now().millisecondsSinceEpoch});
      room.sayPlain({'t': 'blend-bye', 'i': g.id, 'b': _sealFor(g.secret, seed, 'bye', said)}, keep: true);
    }
    final ok = await _c.removeSpace(guest, seed);
    if (ok && hostOf(seed) == null && guestsOf(seed).isEmpty) _forget(seed);
    return ok;
  }

  // --- the words in the room ----------------------------------------------------------------------------------------

  static Uint8List _wordsKey(String secret, String seed, String what) => NetCrypto.hkdf(salt: NetCrypto.unhex(secret), ikm: utf8.encode('ghost-blend words'), info: utf8.encode('ghost-blend $what v1|$seed'));

  /// [clear] sealed under a guest circle's [secret], for [what] ('hi', 'bye') in [seed], in hex.
  static String _sealFor(String secret, String seed, String what, Map<String, Object?> clear) {
    final nonce = NetCrypto.randomBytes(12);
    return NetCrypto.hex([...nonce, ...FastGcm(_wordsKey(secret, seed, what)).seal(nonce, Uint8List.fromList(utf8.encode(seed)), Uint8List.fromList(utf8.encode(jsonEncode(clear))))]);
  }

  static Map<String, dynamic>? _openFor(String secret, String seed, String what, Object? sealed) {
    if (sealed is! String || sealed.length < 60 || sealed.length > 20000 || !RegExp(r'^[0-9a-f]+$').hasMatch(sealed)) return null;
    try {
      final b = NetCrypto.unhex(sealed);
      final clear = FastGcm(_wordsKey(secret, seed, what)).open(Uint8List.sublistView(b, 0, 12), Uint8List.fromList(utf8.encode(seed)), Uint8List.sublistView(b, 12));
      if (clear == null) return null;
      final j = jsonDecode(utf8.decode(clear));
      return j is Map ? j.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  /// What a guest's owner or admin signs, saying [what] of its circle [id] in [seed].
  static List<int> _wordsMessage(String what, String seed, String id, Map<String, Object?> body) => utf8.encode('ghost-blend $what v1|$seed|$id|${jsonEncode(body)}');

  /// [body] signed by [s] for the guest circle whose manifest is [m]: with the owner's grant where [s] is an admin.
  static Future<Map<String, Object?>> _signedWords(CircleManifest m, NetSigner s, String what, String seed, String id, Map<String, Object?> body) async {
    final sig = await s.sign(_wordsMessage(what, seed, id, body));
    return {'w': body, 'by': s.id, 'k': NetCrypto.hex(s.publicKey), 'o': m.owner, if (s.id != m.ownerId) 'g': ?m.adminGrants[s.id], 's': NetCrypto.hex(sig)};
  }

  /// The body of [said] where it is signed by the owner of the guest circle (whose key is [owner], or the one it names
  /// where none is known yet) or an admin the owner granted; null where it isn't.
  static ({Map<String, dynamic> body, String owner})? _checked(Map<String, dynamic> said, String what, String seed, String id, String owner) {
    final body = said['w'], by = said['by'], k = said['k'], sig = said['s'], o = said['o'];
    if (body is! Map || by is! String || k is! String || sig is! String || o is! String || !RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(o)) return null;
    final theOwner = owner.isEmpty ? o : owner;
    if (theOwner != o) return null;
    try {
      final key = NetCrypto.unhex(k);
      if (NetCrypto.idOf(key) != by || !NetCrypto.verify(key, _wordsMessage(what, seed, id, body.cast<String, Object?>()), NetCrypto.unhex(sig))) return null;
      final ownerId = NetCrypto.idOf(NetCrypto.unhex(theOwner));
      if (by != ownerId) {
        final g = said['g'];
        if (g is! String || !NetCrypto.verifyOnce(NetCrypto.unhex(theOwner), CircleManifest.grantMessage(theOwner, by), NetCrypto.unhex(g))) return null;
      }
    } catch (_) {
      return null;
    }
    return (body: body.cast<String, dynamic>(), owner: theOwner);
  }

  /// One of the blend's words heard in [room] (HangoutRoom.onBlend).
  void heard(HangoutRoom room, String from, Map<String, dynamic> m) {
    final seed = room.channel.seed;
    switch (m['t']) {
      case 'blend':
        final r = BlendRoster.fromJson(m['r']);
        if (r != null) _take(r);
      case 'blend?':
        // Said again by a host device, to the one asking: it is signed, so whoever says it changes nothing.
        final r = _rosters[seed];
        if (r != null && hostOf(seed) != null) room.sayPlain({'t': 'blend', 'to': from, 'r': r.toJson()});
      case 'blend-hi':
        unawaited(_heardHi(seed, m));
      case 'blend-bye':
        unawaited(_heardBye(seed, m));
    }
  }

  /// A list heard: taken where it is the host's and newer than the one held; a guest's box in it opened for the key.
  void _take(BlendRoster r) {
    final owner = hostOwnerOf(r.seed);
    if (owner.isEmpty || !r.trustedFor(owner)) return;
    final held = _rosters[r.seed];
    if (held != null && !held.olderThan(r)) return;
    _hold(r);
    for (final g in guestsOf(r.seed)) {
      final k = r.keyFor(g.guest.secret);
      // A device of the host circle goes by its circle's record alone ([_sync]); a guest's by the newest list.
      if (k != null) keys.take(r.seed, r.epoch, k, settle: hostOf(r.seed) == null);
    }
    _keep();
    _c._tell();
  }

  /// [r] held as its blend's list, and what it changes of who is in the blend noted for the chat.
  void _hold(BlendRoster r) {
    final was = _rosters[r.seed];
    _rosters[r.seed] = r;
    final list = _notes.putIfAbsent(r.seed, () => []);
    // The last thing noted of a circle: in ([SystemNoteKind.blendIn]) or out.
    SystemNoteKind? last(String id) => list.where((n) => n.id == id).lastOrNull?.kind;
    final fresh = <CircleSystemNote>[];
    for (final m in r.members.skip(1)) {
      if (last(m.id) == SystemNoteKind.blendIn) continue;
      // When the host noted it came in, where the list says; else when this device first saw it there.
      if (m.joined > 0) {
        fresh.add(CircleSystemNote(kind: SystemNoteKind.blendIn, id: m.id, name: m.name, at: m.joined));
      } else if (was != null && was.member(m.id) == null) {
        fresh.add(CircleSystemNote(kind: SystemNoteKind.blendIn, id: m.id, name: m.name, at: r.at));
      }
    }
    // A circle out of the list only where the key changed with it: a circle that goes, or is taken out, always makes a
    // new key (the epoch goes up). One missing from a list of the same key was left out by a device that hadn't heard of
    // it coming in yet, and noting it gone had it join and leave over and over (GMFB-84).
    if (was != null && r.epoch > was.epoch) {
      for (final m in was.members.skip(1)) {
        if (r.member(m.id) == null && last(m.id) != SystemNoteKind.blendOut) fresh.add(CircleSystemNote(kind: SystemNoteKind.blendOut, id: m.id, name: m.name, at: r.at));
      }
    }
    if (fresh.isEmpty) return;
    list
      ..addAll(fresh)
      ..sort((a, b) => a.at.compareTo(b.at));
    while (list.length > _notesKept) {
      list.removeAt(0);
    }
    // A circle that came in just now, where this device may manage the blend: said on screen.
    final h = hostOf(r.seed);
    if (h == null || !_c.can(h.circle, CirclePerm.spaces)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final n in fresh) {
      if (n.kind == SystemNoteKind.blendIn && now - n.at < 120000) onCame?.call(r.seed, n.name, h.space.name);
    }
  }

  /// A guest circle saying it came in, or changed: its place in the host's record filled in, where this device may.
  Future<void> _heardHi(String seed, Map<String, dynamic> m) async {
    final h = hostOf(seed);
    final id = m['i'];
    if (h == null || id is! String || !_c.can(h.circle, CirclePerm.spaces)) return;
    final g = h.host.byId(id);
    if (g == null) return;
    final said = _openFor(g.secret, seed, 'hi', m['b']);
    if (said == null) return;
    final ok = _checked(said, 'hi', seed, id, g.owner);
    if (ok == null) return;
    final b = ok.body;
    final name = b['n'] is String ? (b['n'] as String).trim() : '';
    final next = g.copyWith(
      name: name.isEmpty ? null : (name.length > 100 ? name.substring(0, 100) : name),
      hue: b['h'] is String && circleHues.contains(b['h']) ? b['h'] as String : null,
      owner: ok.owner,
      joined: g.joined == 0 ? DateTime.now().millisecondsSinceEpoch : null,
      mods: [for (final x in (b['m'] is List ? b['m'] as List : const []).take(40)) if (x is String && x.length <= 64) x],
    );
    if (next == g) return;
    if (await _setSpace(h.circle, seed, (s) => s.withBlendHost(h.host.withCircles([for (final x in h.host.circles) x.id == id ? next : x])))) await _queued();
  }

  /// A guest circle saying it left: taken out, and a new key made.
  Future<void> _heardBye(String seed, Map<String, dynamic> m) async {
    final h = hostOf(seed);
    final id = m['i'];
    if (h == null || id is! String || !_c.can(h.circle, CirclePerm.spaces)) return;
    final g = h.host.byId(id);
    if (g == null) return;
    final said = _openFor(g.secret, seed, 'bye', m['b']);
    if (said == null || _checked(said, 'bye', seed, id, g.owner) == null) return;
    await removeCircle(h.circle, seed, id);
  }

  /// Asks in [room] for the blend's list (a key this device lacks): at most once in a while.
  void askFor(HangoutRoom room) {
    final seed = room.channel.seed;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_asked[seed] ?? 0) < _askEvery.inMilliseconds) return;
    _asked[seed] = now;
    room.sayPlain({'t': 'blend?'});
  }

  // --- keeping everything in step -----------------------------------------------------------------------------------

  /// After any change to this device's circles: a host's key taken from its record; a host admin's device says a new
  /// list where its record has changed since the last said; a guest admin's device says its circle's name, colour and
  /// moderators where they changed; and keys of blends no circle here is in any more are let go.
  Future<void> _sync() async {
    final seeds = <String>{};
    for (final c in _c.all) {
      for (final s in c.manifest.spaces) {
        final host = s.blendHost, guest = s.blendGuest;
        if (host == null && guest == null) continue;
        seeds.add(s.seed);
        if (host != null) {
          keys.take(s.seed, host.epoch, NetCrypto.unhex(host.key), settle: true);
          await _sayRoster(c, s, host);
        } else if (guest != null) {
          await _sayHi(c, s, guest);
          await _fillOwn(c, s, guest);
        }
      }
    }
    for (final seed in {..._rosters.keys, ..._notes.keys, ..._as.keys}) {
      if (!seeds.contains(seed)) _forget(seed);
    }
  }

  /// Where this device is in the blend's host circle too and may manage its spaces: [c]'s place in the host's record is
  /// filled in here, as a `blend-hi` heard would fill it (a device does not hear what it says itself, so a circle
  /// brought in from the host's own device, [bringIn], would wait for another admin's).
  Future<void> _fillOwn(Circle c, CircleSpace s, BlendGuest g) async {
    final h = hostOf(s.seed);
    final signer = _c.signer;
    if (h == null || signer == null || !_c.can(h.circle, CirclePerm.spaces) || !c.manifest.isSigned || !c.manifest.canSign(signer.id)) return;
    final mods = _modsOf(c.manifest);
    final ok = await _setHost(h.circle, s.seed, (host) {
      final had = host.byId(g.id);
      if (had == null) return null;
      final next = had.copyWith(name: c.name, hue: c.hue, owner: c.owner, joined: had.joined == 0 ? DateTime.now().millisecondsSinceEpoch : null, mods: mods);
      return next == had ? null : host.withCircles([for (final x in host.circles) x.id == g.id ? next : x]);
    });
    if (ok) unawaited(_queued());
  }

  /// The list for [c]'s blend [s], said where this device may sign [c]'s manifest and it differs from the last said.
  Future<void> _sayRoster(Circle c, CircleSpace s, BlendHost host) async {
    final signer = _c.signer;
    if (signer == null || !c.manifest.isSigned || !c.manifest.canSign(signer.id)) return;
    final mods = _modsOf(c.manifest);
    final mark = jsonEncode([host.toJson(), c.name, c.hue, mods]);
    if (_said['r:${s.seed}'] == mark) return;
    // A list held already, of the same key, made from a newer manifest than this device holds (another device of the
    // host, ahead of this one): this device's would be older, so it says nothing until it catches up (GMFB-84).
    final held = _rosters[s.seed];
    if (held != null && held.epoch == host.epoch && held.version > c.manifest.version) return;
    // The room as it is held: never one made or turned to this circle for the asking (a device in two of the blend's
    // circles keeps speaking from the one it came in by).
    final room = Voice.instance.heldHangout(c.channelOf(s));
    if (room == null || !room.opened) return;
    final r = await BlendRoster.make(
      seed: s.seed,
      host: host,
      hostTag: BlendTag(id: blendHostId, name: c.name, hue: c.hue),
      hostMods: mods,
      signerId: signer.id,
      publicKey: signer.publicKey,
      sign: signer.sign,
      grant: signer.id == c.manifest.ownerId ? null : c.manifest.adminGrants[signer.id],
      version: c.manifest.version,
    );
    _hold(r);
    _said['r:${s.seed}'] = mark;
    _keep();
    room.sayPlain({'t': 'blend', 'r': r.toJson()}, keep: true);
    _c._tell();
  }

  /// A guest circle's `blend-hi` for [s], said where this device may sign [c]'s manifest and what it says changed.
  Future<void> _sayHi(Circle c, CircleSpace s, BlendGuest g) async {
    final signer = _c.signer;
    if (signer == null || !c.manifest.isSigned || !c.manifest.canSign(signer.id)) return;
    final body = {'n': c.name, 'h': c.hue, 'm': _modsOf(c.manifest)};
    final mark = jsonEncode(body);
    if (_said['h:${s.seed}:${c.seed}'] == mark) return;
    final room = Voice.instance.heldHangout(c.channelOf(s));
    if (room == null || !room.opened) return;
    final words = await _hiWords(c, s.seed, g, signer, body);
    _said['h:${s.seed}:${c.seed}'] = mark;
    _keep();
    room.sayPlain(words, keep: true);
  }

  Future<Map<String, Object?>> _hiWords(Circle c, String seed, BlendGuest g, NetSigner signer, Map<String, Object?> body) async {
    final said = await _signedWords(c.manifest, signer, 'hi', seed, g.id, body);
    return {'t': 'blend-hi', 'i': g.id, 'b': _sealFor(g.secret, seed, 'hi', said)};
  }

  /// For a test: the `blend-hi` this device would say for its circle [c] in the blend [seed].
  @visibleForTesting
  Future<Map<String, Object?>?> hiFor(Circle c, String seed) async {
    final g = c.space(seed)?.blendGuest, signer = _c.signer;
    if (g == null || signer == null) return null;
    return _hiWords(c, seed, g, signer, {'n': c.name, 'h': c.hue, 'm': _modsOf(c.manifest)});
  }

  /// For a test: the list this device would say now for its circle [c]'s blend [seed].
  @visibleForTesting
  Future<BlendRoster?> rosterFor(Circle c, String seed) async {
    final h = c.space(seed)?.blendHost, signer = _c.signer;
    if (h == null || signer == null) return null;
    return BlendRoster.make(seed: seed, host: h, hostTag: BlendTag(id: blendHostId, name: c.name, hue: c.hue), hostMods: _modsOf(c.manifest), signerId: signer.id, publicKey: signer.publicKey, sign: signer.sign, version: c.manifest.version);
  }

  /// [room], a blend's chat, wired to what this does: its words, its key, its tag and its moderators.
  void wire(HangoutRoom room) {
    room.onBlend = (from, m) => heard(room, from, m);
    room.onBlendKeyMissing = () => askFor(room);
    room.blendTag = () => tagFor(room.channel);
    room.mayModerate = (by, target, tag) => mayModerate(room.channel, by, target, tag);
    room.blendOut = () => outOf(room.channel.seed);
  }

  /// The room [room] opened (or came back): what this device has to say there is said.
  void opened(HangoutRoom room) {
    if (!room.channel.blend) return;
    if (!keys.has(room.channel.seed)) askFor(room);
    unawaited(_queued());
    // Invites nobody took up in time are taken back, once what the hub kept here (a circle saying it came in, which
    // makes its invite no longer one) has been heard.
    final h = hostOf(room.channel.seed);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (h != null && _c.can(h.circle, CirclePerm.spaces) && h.host.circles.any((g) => g.lapsed(now))) {
      final seed = room.channel.seed;
      Timer(_sweepAfter, () => unawaited(sweepLapsed(only: seed)));
    }
  }

  static const _sweepAfter = Duration(seconds: 12);

  /// [_sync] after whatever is keeping the blends in step already, never beside it.
  Future<void> _queued() => _c._blendSync = _c._blendSync.then((_) => _sync()).catchError((_) {});

  /// For a test: everything forgotten.
  void _clear() {
    _rosters.clear();
    _said.clear();
    _asked.clear();
    _notes.clear();
    _as.clear();
    offers = [];
    keys.clear();
  }
}
