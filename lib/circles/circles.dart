/// The circles this device is in, kept, gossiped and shared (lib/circles/circle.dart says what a circle is).
///
/// - **Kept** with the device's choices (`circles`), and the seeds of circles left (`circles_gone`) so the phone and
///   its computer don't hand one back to each other.
/// - **Gossiped** in each circle's own room on the hub ([CircleRoom]): coming in, a device asks for a newer manifest
///   than its own, and whoever has one says it; a change is said to everyone there. Each device keeps the newest one
///   that checks out (signed by the owner or an admin the owner granted).
/// - **Shared** with friends (an envelope of kind `voice`, `t: circle`, as a space is: lib/voice/channels.dart) or by
///   a link (Circle.link; site/join explains it in a browser).
/// - **The phone and its computer** keep the same circles: the phone's list goes with its spaces when the computer
///   asks (Voice.syncNow), and a circle made or changed on the computer goes to the phone (`op: circle`).
///
/// A circle's spaces are handed to Voice ([Voice.setCircled]), which holds each one's chat room as it does a space of
/// one's own, for previews and unread counts; they are listed in their circle, not in Messages.
library;

import '../automod/automod.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../friends/buddies.dart';
import '../me/me.dart';
import '../net/crypto.dart';
import '../net/fast_gcm.dart';
import '../net/forward_secrecy.dart' show FsStore;
import '../net/hub_carrier.dart';
import '../net/move_statement.dart';
import '../net/moves.dart';
import '../net/net.dart';
import '../net/packet.dart';
import '../net/switchboard.dart';
import '../relay_host/address.dart' show GhostRelayAddress;
import '../sms.dart';
import '../voice/channels.dart';
import '../voice/hangout.dart' show HangoutRoom;
import '../voice/voice.dart';
import '../wallet/wallet.dart' show Wallet;
import 'blend.dart';
import 'circle.dart';
import 'circle_keys.dart';
import 'invite_word.dart';
import 'paid_circle.dart';
import 'slow_mode.dart';
import 'welcome.dart';
import '../invites/link_relay.dart';
import '../analytics/analytics.dart';
import '../site.dart';

export 'slow_mode.dart';
export 'welcome.dart';

export 'blend.dart';
export 'circle.dart';
export 'circle_keys.dart';

part 'blends.dart';
part 'circle_relays.dart';

/// Someone who has come into a circle (Circles.joined): its id, and the name they gave ('' where none).
@immutable
class CircleJoin {
  const CircleJoin(this.circle, this.id, this.name);
  final Circle circle;
  final String id;
  final String name;

  /// "Maya joined Night Owls".
  String get line => '${name.isNotEmpty ? name : 'Someone new'} joined ${circle.name}';
}

/// A circle offered to this device and not yet taken up: a friend's invite (Circles.share), or a circle's link opened
/// from outside the app. It waits, with Join and Not now, until it is joined or dismissed (Matt, 2026-11-17: "Finish the
/// missing pieces that went unfinished", of Circles: until then a friend's invite joined the circle at once, unasked,
/// and was never shown).
@immutable
class CircleInvite {
  const CircleInvite(this.circle, this.from, this.at, {this.later = false, this.link = false, this.fresh = false});

  /// The circle as the invite or link gave it: a link's has only its name until it is joined.
  final Circle circle;

  /// Who invited this device, as it knows them; empty for a link.
  final String from;
  final DateTime at;

  /// Not now was pressed: kept under Invites in the Circles tab, without the card or the banner.
  final bool later;

  /// The circle (its owner above all) came from a link, which a friend's invite for the same circle doesn't override.
  final bool link;

  /// Came since the app started, and not yet answered: the banner over everything says it. Not kept.
  final bool fresh;

  String get seed => circle.seed;

  /// How many spaces the circle has, where that is known: a link says only its name until the circle is joined.
  int? get spaceCount => circle.manifest.isSigned || circle.spaces.isNotEmpty ? circle.spaces.length : null;

  CircleInvite copyWith({Circle? circle, String? from, bool? later, bool? link, bool? fresh}) =>
      CircleInvite(circle ?? this.circle, from ?? this.from, at, later: later ?? this.later, link: link ?? this.link, fresh: fresh ?? this.fresh);

  /// As kept in `circle_invites`. [fresh] is left out, so no invite is new again after a restart.
  Map<String, Object?> toJson() => {'c': circle.toJson(), 'f': from, 'at': at.millisecondsSinceEpoch, if (later) 'l': 1, if (link) 'k': 1};

  static CircleInvite? fromJson(Object? j) {
    if (j is! Map) return null;
    final c = Circle.fromJson(j['c']);
    if (c == null) return null;
    return CircleInvite(c, j['f'] is String ? j['f'] as String : '', DateTime.fromMillisecondsSinceEpoch(j['at'] is int ? j['at'] as int : 0), later: j['l'] == 1, link: j['k'] == 1);
  }
}

/// [words] trimmed and cut to 100 characters, as a circle's, a space's or a heading's name is kept: a pasted page of
/// text as a name would make the manifest too big to pass on. Null stays null.
String? capName(String? words) {
  final w = words?.trim();
  if (w == null || w.length <= 100) return w;
  return w.substring(0, 100).trim();
}

/// The app's circles: those held, the invites waiting, each circle's room, and every change made to one (the top of
/// this file says how they are kept, gossiped and shared). Listeners are told when any of it changes.
/// A moved admin waiting for the owner's word (docs/COMPROMISE_RECOVERY.md, section 6, "A circle the person
/// administers"): [old] was an admin of the circle with [seed] and started over as [now]; [roles] are the roles of
/// theirs that change the circle, held back with the grant. Until the owner gives it ([Circles.giveAdminRole]), [now] is
/// an ordinary member.
@immutable
class CircleAdminAsk {
  const CircleAdminAsk({required this.seed, required this.old, required this.now, this.roles = const []});
  final String seed, old, now;
  final List<String> roles;

  Map<String, Object> toJson() => {'s': seed, 'o': old, 'n': now, if (roles.isNotEmpty) 'r': roles};

  static CircleAdminAsk? fromJson(Object? j) {
    if (j is! Map || j['s'] is! String || j['o'] is! String || j['n'] is! String) return null;
    return CircleAdminAsk(seed: j['s'] as String, old: j['o'] as String, now: j['n'] as String, roles: [for (final r in (j['r'] is List ? j['r'] as List : const [])) if (r is String) r]);
  }

  @override
  bool operator ==(Object other) => other is CircleAdminAsk && other.seed == seed && other.old == old && other.now == now;
  @override
  int get hashCode => Object.hash(seed, old, now);
}

/// What this device has taken of a circle's owner starting over (CircleManifest.ownerMoves): the owner's moves it
/// went by (the `om` hops, oldest first), other new owners claimed for a key in them, each with the manifest that
/// claimed it where one came (null where only Moves heard of it), and owner keys this device's person turned down.
class _OwnerMoves {
  final List<Map<String, Object?>> hops = [];
  final Map<String, Object?> others = {};
  final Set<String> refused = {};

  /// Each moved owner key to the one it went to, as the hops this device went by say.
  Map<String, String> get path {
    final far = DateTime.utc(9999);
    return {for (final h in hops) if (MoveStatement.check(h['mv'], now: far) case final m?) m.oldKeyHex: m.newKeyHex};
  }

  Map<String, Object> toJson() => {'h': hops, if (others.isNotEmpty) 'x': others, if (refused.isNotEmpty) 'r': [...refused]};

  static _OwnerMoves fromJson(Object? j) {
    final o = _OwnerMoves();
    if (j is! Map) return o;
    for (final h in (j['h'] is List ? j['h'] as List : const [])) {
      if (h is Map) o.hops.add(h.cast<String, Object?>());
    }
    if (j['x'] is Map) o.others.addAll((j['x'] as Map).map((k, v) => MapEntry('$k', v)));
    o.refused.addAll((j['r'] is List ? j['r'] as List : const []).whereType<String>());
    return o;
  }
}

class Circles extends ChangeNotifier {
  Circles._();
  static final Circles instance = Circles._();

  /// For a test: a manager of its own, with no device choices. [keys] kept where a test keeps them (the live relay
  /// check's users, test/live_alpha_test.dart, who keep the circle keys they were handed between runs), fresh ones
  /// otherwise; [name] what it says it is called as it comes into a circle, the app's own name otherwise.
  @visibleForTesting
  factory Circles.forTest({NetSigner? signer, VoiceRoute? route, AppState? app, CircleKeys? keys, String? name}) {
    final c = Circles._()
      ..signerOverride = signer
      .._nameOverride = name
      .._route = route;
    if (CircleKeys.enabled) c._wireKeys(keys ?? CircleKeys.fresh());
    if (app != null) {
      c._app = app;
      c._load(app);
    }
    c._listenMoves();
    return c;
  }

  AppState? _app;
  VoiceRoute? _route;

  /// For a test: the name said as this comes into a circle ([Circles.forTest]); the app's own where null.
  String? _nameOverride;

  /// Blends: spaces shared with other circles (lib/circles/blends.dart).
  late final CircleBlends blends = CircleBlends._(this);

  /// Circle relays offered and granted (lib/circles/circle_relays.dart).
  late final CircleRelays relays = CircleRelays._(this);

  /// The relays serving [circle] now: its live grants, each with the relay's name and address
  /// (docs/CIRCLE_RELAYS.md, "Circle relay list"). For Files storage and falling back (stages 4 and 5).
  List<CircleRelay> relaysOf(Circle circle) => relays.liveOf(circle);

  /// A relay was offered, granted or withdrawn in one of the circles.
  void _changedRelays() => notifyListeners();

  /// The circles this device is in, in the order they were joined.
  List<Circle> all = [];

  /// The seeds of circles left here or on the phone or computer, the newest [_goneKept].
  final List<String> _gone = [];
  static const _goneKept = 300;

  final Map<String, CircleRoom> _rooms = {};

  /// Circles offered to this device and not yet joined, the newest first: friends' invites and links opened from
  /// outside the app, until each is joined ([acceptInvite]) or dismissed ([dismissInvite]). Kept (`circle_invites`), so
  /// Not now keeps one for later, across launches.
  List<CircleInvite> invites = [];
  static const _invitesKept = 20;

  /// The invite the banner over everything shows: the newest that came since the app started and hasn't been answered.
  CircleInvite? get invite => invites.where((i) => i.fresh && !i.later).firstOrNull;

  /// The invite waiting for [seed]'s circle, where there is one.
  CircleInvite? inviteFor(String seed) => invites.where((i) => i.seed == seed).firstOrNull;

  /// For a test: what signs manifests in place of Voice's signer.
  @visibleForTesting
  NetSigner? signerOverride;

  NetSigner? get signer => signerOverride ?? Voice.instance.signer;

  /// This device's circle keys (GMFB-26, circle_keys.dart): kept in the secret store beside the account's words. Null
  /// where that store can't be read: every circle is then sealed with its seed's keys, as before.
  CircleKeys? keys;

  /// Makes [k] this device's keys, asking in a circle's room for the key a space of it couldn't open with. (A header
  /// is judged against the circle's manifest as it is taken, CircleKeys.take, which is handed the circle.)
  CircleKeys _wireKeys(CircleKeys k) {
    k.onMissing = (seed) => unawaited(_rooms[seed]?.askKey());
    // A new inbox (CircleKeys.renewInbox, weekly): said in every circle's room at once, so keys made after are boxed to
    // it and not to the one before, which a copy of this device would hold.
    _renewedSub?.cancel();
    _renewedSub = k.renewed.listen((_) {
      for (final r in _rooms.values) {
        unawaited(r.sayInbox());
      }
    });
    return keys = k;
  }

  StreamSubscription<void>? _renewedSub;

  /// Looks every [renewLookEvery] whether this device's circle inbox is due to be made anew (CircleKeys.renewInbox).
  Timer? _renewLook;
  static const renewLookEvery = Duration(hours: 6);

  /// Looks every [renewKeysLookEvery] whether a circle this device may change is due a new key (CircleKeys.renews).
  Timer? _renewKeysLook;
  Timer? _renewRelaysLook;
  static const renewKeysLookEvery = Duration(minutes: 30);

  /// How much later than the one before it each owner or admin in a circle's room makes its new key, by their ids'
  /// order, so one of them does and the rest hear it: the next is [renewTurn] behind, and each device of one identity a
  /// part of half an hour behind by its own name.
  static const renewTurn = Duration(hours: 1);

  /// The circles a new key is being made for on the schedule just now.
  final Set<String> _renewing = {};

  /// Gives each circle this device may change (its owner or an admin, its room open) a new key where one is due
  /// (CircleKeys.renewDue: [CircleKeys.renews] on, something said under the newest since it was made, and it is a week
  /// old, or more in a large circle). The owner and admins here take turns ([renewTurn]); the boxes are made on an
  /// isolate of their own (CircleKeys.rotate), not the screens'. Answers how many were begun.
  int lookRenewKeys() {
    final k = keys, s = signer;
    if (k == null || s == null || !CircleKeys.renews) return 0;
    var begun = 0;
    for (final c in [...all]) {
      final room = _rooms[c.seed];
      if (room == null || !c.manifest.canSign(s.id) || _renewing.contains(c.seed)) continue;
      final signers = {s.id, ...room.present}.where(c.manifest.canSign).toList()..sort();
      final mine = int.tryParse(k.device.substring(0, 4), radix: 16) ?? 0;
      final wait = renewTurn * signers.indexOf(s.id) + Duration(minutes: mine % 30);
      if (!k.renewDue(c.seed, devices: room.inboxes.length, wait: wait) && !paidLapsed(c)) continue;
      _renewing.add(c.seed);
      begun++;
      unawaited(rotateKey(c).whenComplete(() => _renewing.remove(c.seed)));
    }
    return begun;
  }

  /// Whether this device may give [c] a new key now, pressed ("Renew this circle's key", B6): it makes circle keys
  /// (CircleKeys.makes), holds the circle's keys and an identity, and is the circle's owner or an admin. Not tied to
  /// [CircleKeys.renews], which is only the schedule: a press always makes one.
  bool mayRenewKey(Circle c) {
    final s = signer;
    return keys != null && s != null && CircleKeys.makes && (bySeed(c.seed) ?? c).manifest.canSign(s.id);
  }

  /// Whether a new key is being made for [c] just now, on the schedule or pressed.
  bool renewingKey(Circle c) => _renewing.contains(c.seed);

  /// Gives [c] a new key now, as its owner or an admin pressed (B6, Matt, 2026-12-06, of "Keys heal after a device is
  /// broken into"): the same as the schedule's ([lookRenewKeys]), handed sealed to each member's device that may have
  /// it ([mayHaveKey]), so a device copied or taken, or anyone removed, holds only keys from before. False where this
  /// device may not ([mayRenewKey]), one is being made already, or it could not be made.
  Future<bool> renewKeyNow(Circle c) async {
    if (!mayRenewKey(c) || !_renewing.add(c.seed)) return false;
    notifyListeners();
    try {
      return await rotateKey(bySeed(c.seed) ?? c);
    } finally {
      _renewing.remove(c.seed);
      notifyListeners();
    }
  }

  bool removed(String seed) => _gone.contains(seed);

  /// Reads what was kept, listens for friends' invites and follows Voice's relay. Once: later calls do nothing.
  Future<void> start(AppState app) async {
    if (_app != null) return;
    _app = app;
    _load(app);
    // Who paid for a paid circle, as the chain answers: the screens drawn again (a card to pay, or not).
    PaidAccess.instance.addListener(notifyListeners);
    try {
      // Off as a whole where CircleKeys.enabled is: circles are then sealed with their seeds' keys, as before.
      if (CircleKeys.enabled) {
        final k = CircleKeys(secrets: _CircleSecrets(), device: HubCarrier.device);
        await k.load();
        CircleKeys.app = _wireKeys(k);
        // Made anew before any room is joined where it is due, so the new one is what each room is told as it opens.
        k.renewInbox();
        _renewLook ??= Timer.periodic(renewLookEvery, (_) => keys?.renewInbox());
        // A circle's key made anew on a schedule, where this device is its owner or an admin (CircleKeys.renews).
        _renewKeysLook ??= Timer.periodic(renewKeysLookEvery, (_) => lookRenewKeys());
      }
      // Grants this identity signed, signed again before they run out (CircleRelays.renew).
      _renewRelaysLook ??= Timer.periodic(renewLookEvery, (_) => unawaited(relays.renew()));
    } catch (_) {}
    // Who a message's writer is now, for an edit to be theirs from any of their devices (lib/voice/hangout.dart).
    HangoutRoom.sameAs = sameAs;
    _listenMoves();
    unawaited(foldMoves());
    Net.instance.listen(_received);
    Voice.instance.addListener(_follow);
    _changed(keep: false);
    _follow();
  }

  /// Reads the device's choices: the circles, those left, who was seen, the joins, the system notes and the invites.
  /// Each group is read on its own, so one that can't be read doesn't lose the rest.
  void _load(AppState app) {
    try {
      all = [for (final j in jsonDecode(app.choice('circles', '[]')) as List) ?Circle.fromJson(j)];
      _gone.addAll((jsonDecode(app.choice('circles_gone', '[]')) as List).whereType<String>());
      // The totals this identity signed for posts in paid circles, so the next is higher (lib/circles/paid_circle.dart).
      PaidPosts.instance.load((jsonDecode(app.choice('circles_paid_spent', '{}')) as Map).map((k, v) => MapEntry('$k', '$v')));
      PaidPosts.instance.onSpent = (spent) => app.set('circles_paid_spent', jsonEncode(spent));
      // The newest receipt of each poster, for an owner to collect.
      PaidPosts.instance.loadReceipts((jsonDecode(app.choice('circles_paid_receipts', '{}')) as Map).cast<String, Object?>());
      PaidPosts.instance.onReceipts = (r) => app.set('circles_paid_receipts', jsonEncode(r));
      // Which payment paid for which post, so none pays for another after a restart.
      PaidPosts.instance.loadSeen((jsonDecode(app.choice('circles_paid_seen', '{}')) as Map).cast<String, Object?>());
      PaidPosts.instance.onSeen = (s) => app.set('circles_paid_seen', jsonEncode(s));
      final seen = jsonDecode(app.choice('circles_seen', '{}')) as Map;
      for (final e in seen.entries) {
        _seen['${e.key}'] = {for (final p in ((e.value as Map?) ?? const {}).entries) '${p.key}': '${p.value}'};
      }
      _was.addAll((jsonDecode(app.choice('circles_was', '{}')) as Map).map((k, v) => MapEntry('$k', '$v')));
      for (final e in (jsonDecode(app.choice('circles_last_join', '{}')) as Map).entries) {
        _lastJoin['${e.key}'] = {for (final p in ((e.value as Map?) ?? const {}).entries) if (p.value is int) '${p.key}': p.value as int};
      }
    } catch (_) {}
    try {
      _joinedAt.addAll((jsonDecode(app.choice('circles_joined_at', '{}')) as Map).map((k, v) => MapEntry('$k', v is int ? v : 0)));
      for (final e in (jsonDecode(app.choice('circles_joins', '{}')) as Map).entries) {
        _joins['${e.key}'] = {for (final p in ((e.value as Map?) ?? const {}).entries) '${p.key}': p.value is int ? p.value as int : 0};
      }
      _announce.addAll((jsonDecode(app.choice('circles_announce', '[]')) as List).whereType<String>());
    } catch (_) {}
    try {
      _movesDone.addAll((jsonDecode(app.choice('circles_moves_done', '[]')) as List).whereType<String>());
      adminAsks.value = [for (final j in jsonDecode(app.choice('circles_admin_asks', '[]')) as List) ?CircleAdminAsk.fromJson(j)];
      for (final e in (jsonDecode(app.choice('circles_owner_moves', '{}')) as Map).entries) {
        _ownerMoves['${e.key}'] = _OwnerMoves.fromJson(e.value);
      }
    } catch (_) {}
    blends._load(app);
    relays._load(app);
    try {
      for (final e in (jsonDecode(app.choice('circles_system', '{}')) as Map).entries) {
        _notes['${e.key}'] = [for (final j in (e.value is List ? e.value as List : const [])) ?CircleSystemNote.fromJson(j)];
      }
    } catch (_) {}
    // A circle held from before joins were said: when this device came in is taken as now, so whoever came before is
    // not told of as coming now.
    final now = DateTime.now().millisecondsSinceEpoch;
    var dated = false;
    for (final c in all) {
      if (_joinedAt.containsKey(c.seed)) continue;
      _joinedAt[c.seed] = now;
      dated = true;
    }
    if (dated) app.set('circles_joined_at', jsonEncode(_joinedAt));
    try {
      // One for a circle joined meanwhile (on the phone or computer) has been answered.
      invites = [for (final j in jsonDecode(app.choice('circle_invites', '[]')) as List) ?CircleInvite.fromJson(j)].where((i) => bySeed(i.seed) == null).toList();
    } catch (_) {}
  }

  Circle? bySeed(String seed) => all.where((c) => c.seed == seed).firstOrNull;

  /// The circle [space] is a space of, where it is one.
  Circle? circleOf(VoiceChannel space) => space.circle == null ? null : bySeed(space.circle!);

  // --- what the lists show ------------------------------------------------------------------------------------------

  /// How many messages from others in [c]'s spaces came after this device last read each.
  int unread(Circle c) => c.channels.fold(0, (n, s) => n + Voice.instance.unreadIn(s));

  /// Every space of [c] is read to its newest message (Matt, 2026-11-23: "add a \"mark as read\" to the context menu for
  /// circles").
  void markRead(Circle c) {
    for (final s in c.channels) {
      Voice.instance.markRead(s);
    }
  }

  /// How many of those mention this device (Voice.mentionsIn).
  int mentions(Circle c) => c.channels.fold(0, (n, s) => n + Voice.instance.mentionsIn(s));

  /// Who is in a call in [c] now, by id, each once.
  List<String> inVoice(Circle c) => {for (final s in c.channels) if (s.hasVoice) ...Voice.instance.inChannel(s)}.toList();

  /// Ids that were someone's before they spoke as their identity, to the id they are now: a paired computer's key of its
  /// own ([carryOver]; Matt, 2026-11-19: each computer had been "a new matt" in every circle), said in each circle's
  /// room signed by that key, so every device lists the two as one person. Kept (`circles_was`).
  final Map<String, String> _was = {};

  /// The id [id] stands for now: itself, or the identity it was carried over to ([_was]), and on from there where that
  /// one was carried over in turn.
  String sameAs(String id) {
    var at = id;
    for (var hops = 0; hops < 8; hops++) {
      final next = _was[at];
      if (next == null || next == at || next == id) break;
      at = next;
    }
    return at;
  }

  /// A 'was' heard in [seed]'s circle: taken only for an id that means something there (seen in it, its owner or an
  /// admin), so nobody can fill this device with ids of keys made for the purpose; and at most [_wasKept] in all.
  void _heardWas(String seed, String old, String now) {
    // An id that started over is no one now, whatever its old key signs (docs/COMPROMISE_RECOVERY.md, section 2: "A
    // move is final"): a copy of it can't say it is someone else's here.
    if (Moves.instance.retired(old)) return;
    final c = bySeed(seed);
    final known = (_seen[seed]?.containsKey(old) ?? false) || (c != null && (c.manifest.ownerId == old || c.manifest.granted(old)));
    if (!known || (_was.length >= _wasKept && !_was.containsKey(old))) return;
    _takeWas(old, now);
  }

  static const _wasKept = 500;

  /// Takes [old] as [now]'s from here on: out of every circle's members seen, its rows folded into [now]'s.
  void _takeWas(String old, String now) {
    if (old.isEmpty || now.isEmpty || old == now || _was[old] == now) return;
    _was[old] = now;
    var seen = false;
    for (final people in _seen.values) {
      if (people.remove(old) != null) seen = true;
    }
    _app?.set('circles_was', jsonEncode(_was));
    if (seen) _app?.keep('circles_seen', jsonEncode(_seen));
    notifyListeners();
  }

  /// Everyone this device has seen in each circle, by circle seed, then id, with the name they gave: who was here, wrote
  /// in a space or added a file, kept so they are still among its members once they have gone (Matt, 2026-11-18: "I
  /// still don't see memebers i added in the members list on mobile even though they are posting files").
  final Map<String, Map<String, String>> _seen = {};

  /// Who has been seen in [c], by id, with their name ('' where none was given).
  Map<String, String> seenIn(Circle c) => {for (final e in (_seen[c.seed] ?? const <String, String>{}).entries) e.key: bareName(e.value)};

  /// Keeps [people] (id to name) as seen in [c]; a name is kept over none, a newer over an older. Saved only where
  /// something is new, and told no one: it is asked while the members list is drawn.
  void noteSeen(Circle c, Map<String, String> people) {
    final have = _seen.putIfAbsent(c.seed, () => {});
    var changed = false;
    for (final e in people.entries) {
      if (e.key.isEmpty) continue;
      final had = have[e.key];
      final name = bareName(e.value);
      if (had == null || (name.isNotEmpty && name != had)) {
        have[e.key] = name.isNotEmpty ? name : (had ?? '');
        changed = true;
      }
    }
    if (changed) _app?.keep('circles_seen', jsonEncode(_seen));
  }

  /// Takes [ids] out of who has been seen in [c]: people of another circle, seen only in a blend [c] is or was in, whom
  /// earlier builds kept as its members once the blend had ended. Not its owner, an admin, anyone given a role,
  /// or anyone heard come into [c]'s own room, who are its own whatever circle they spoke from in the blend.
  void forgetSeen(Circle c, Iterable<String> ids) {
    final have = _seen[c.seed];
    if (have == null || have.isEmpty) return;
    final m = (bySeed(c.seed) ?? c).manifest;
    var changed = false;
    for (final id in ids) {
      for (final x in {id, sameAs(id)}) {
        if (x.isEmpty || m.canSign(x) || m.roleAssignments.containsKey(x) || (_joins[c.seed]?.containsKey(x) ?? false) || (_lastJoin[c.seed]?.containsKey(x) ?? false)) continue;
        if (have.remove(x) != null) changed = true;
      }
    }
    if (changed) _app?.keep('circles_seen', jsonEncode(_seen));
  }

  /// How many are in [c]'s room now, this device among them; 0 before it is joined.
  int onlineIn(Circle c) {
    final r = _rooms[c.seed];
    return r == null || !r.opened ? 0 : r.present.length + 1;
  }

  /// Who else is in [c]'s room now, by id: the circle's settings list them among its people.
  Set<String> presentIn(Circle c) {
    final r = _rooms[c.seed];
    return r == null || !r.opened ? const {} : {...r.present};
  }

  /// [c]'s voice spaces with anyone in them now.
  List<VoiceChannel> liveSpaces(Circle c) => [for (final s in c.channels) if (s.hasVoice && Voice.instance.live(s)) s];

  // --- making and changing ------------------------------------------------------------------------------------------

  /// Whether this install may change [c]: its owner, or an admin the owner granted.
  bool canEdit(Circle c) {
    final s = signer;
    return s != null && c.manifest.canSign(s.id);
  }

  /// Makes a circle named [name] in [hue] with [icon], owned by this install, with a texting space and a voice space to
  /// start with (or [spaces]).
  Future<Circle?> make({required String name, String? hue, String icon = 'users', String? picture, List<CircleSpace>? spaces}) async {
    final s = signer;
    if (s == null) return null;
    Analytics.instance.capture(UsageEvent.circleCreated, {'spaces': spaces?.length ?? 0});
    final owner = NetCrypto.hex(s.publicKey);
    final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
    final first = CircleManifest(
      owner: owner,
      version: 1,
      name: capName(name)!.isEmpty ? 'Circle' : capName(name)!,
      hue: hue != null && circleHues.contains(hue) ? hue : hueOfSeed(seed),
      icon: icon,
      picture: picture != null && picture.length <= circlePictureMax ? picture : null,
      spaces: spaces ?? [CircleSpace.make('General', kind: SpaceKind.text, order: 0), CircleSpace.make('Lounge', order: 1)],
    );
    final signed = await first.signedBy(s.id, s.publicKey, s.sign);
    final c = Circle(seed: seed, owner: owner, manifest: signed, mine: true);
    all = [...all, c];
    // In it from now: whoever joins after is told of here too (_heardJoined), as on a member's device.
    _joinedAt[seed] = DateTime.now().millisecondsSinceEpoch;
    _app?.set('circles_joined_at', jsonEncode(_joinedAt));
    _changed();
    _toPhone(c);
    // Its manifest said in its room and kept once in, as every later one is (_publish, which says nothing before then):
    // a link opened while nobody of the circle is online finds it there, not only the name.
    final room = _rooms[seed];
    if (room != null) {
      unawaited(room.joined.then((ok) {
        final now = bySeed(seed);
        if (ok && now != null && identical(_rooms[seed], room)) room.say(now.manifest);
      }));
    }
    return c;
  }

  /// Changes [c]'s name, colour, icon, picture or banner. A picture or a banner is its stand-in ([picture],
  /// [banner]), with the file that is the whole of it where it went up ([pictureFile], [bannerFile]: SpaceFile.toJson).
  /// A new one, or none, takes the old one's file out with it.
  Future<bool> edit(Circle c, {String? name, String? hue, String? icon, String? picture, Map<String, Object?>? pictureFile, bool clearPicture = false, String? banner, Map<String, Object?>? bannerFile, bool clearBanner = false}) {
    if (hue != null && !circleHues.contains(hue)) return Future.value(false);
    if (picture != null && picture.length > circlePictureMax) return Future.value(false);
    if (banner != null && banner.length > circleBannerMax) return Future.value(false);
    final n = capName(name);
    final newBanner = banner != null || clearBanner, newPicture = picture != null || clearPicture;
    return _publish(c, (m) {
      final extra = !newBanner && !newPicture
          ? null
          : ({...m.extra}
            ..removeWhere((k, _) => (newBanner && (k == 'bn' || k == 'bf')) || (newPicture && k == 'pf'))
            ..addAll({
              'bn': ?banner,
              if (banner != null && bannerFile != null) 'bf': bannerFile,
              if (picture != null && pictureFile != null && !clearPicture) 'pf': {...pictureFile, 'of': CircleManifest.pictureMark(picture)},
            }));
      return m.next(name: n == null || n.isEmpty ? null : n, hue: hue, icon: icon, picture: picture, clearPicture: clearPicture, extra: extra);
    });
  }

  /// Gives [c] the invite word [word] (lib/circles/invite_word.dart), or takes its word away where null: claimed on the
  /// relay for the circle's link first, then said in its manifest so every member's app shows it. The old word is let
  /// go. Throws an [InviteRelayError] where the relay refuses (the word is taken), and a [StateError] where this device
  /// may not change the circle.
  Future<void> setInviteWord(Circle c, String? word, {InviteWords? words}) async {
    if (!can(c, CirclePerm.circle)) throw StateError('Your role in ${c.name} can\'t change it.');
    final w = words ?? InviteWords();
    final had = c.inviteWord;
    if (word != null) await w.claim(word, c.link);
    if (had != null && had != word) {
      try {
        await w.drop(had);
      } catch (_) {
        // Someone else's claim (another admin set it), or the relay away: it is let go a year after it was last set.
      }
    }
    final ok = await _publish(c, (m) => m.next(extra: {...m.extra}..remove('iw')..addAll({if (word != null) 'iw': word})));
    if (!ok) throw StateError('The circle couldn\'t be changed.');
  }

  /// Each word of a circle this device may change claimed again for its link, so the relay keeps it (it lets a word go
  /// a year after it was last set). A word another install holds is left as it is.
  Future<void> renewInviteWords({InviteWords? words}) async {
    final w = words ?? InviteWords();
    for (final c in all) {
      final word = c.inviteWord;
      if (word == null || !can(c, CirclePerm.circle)) continue;
      try {
        await w.claim(word, c.link);
      } catch (_) {}
    }
  }

  /// Adds a space named [name] of [kind] to [c], at the end of [section] (or of the list); gives it back.
  Future<CircleSpace?> addSpace(Circle c, String name, {SpaceKind kind = SpaceKind.voice, String? section, Map<String, Object?> extra = const {}}) async {
    final words = capName(name)!;
    final heading = capName(section);
    final last = c.manifest.spaces.fold(-1, (n, s) => s.order > n ? s.order : n);
    final space = CircleSpace.make(words.isEmpty ? kind.label : words, kind: kind, order: last + 1, section: heading == null || heading.isEmpty ? null : heading, extra: extra);
    final ok = await _publish(c, (m) => m.next(spaces: [...m.spaces, space]));
    if (ok) Analytics.instance.capture(UsageEvent.spaceCreated, {'kind': kind.name});
    return ok ? space : null;
  }

  /// Renames, retypes or moves a space of [c] under another heading ([clearSection]: under none).
  Future<bool> updateSpace(Circle c, String seed, {String? name, SpaceKind? kind, String? section, bool clearSection = false}) {
    if (c.space(seed) == null) return Future.value(false);
    final n = capName(name);
    return _publish(c, (m) => m.next(spaces: [
          for (final s in m.spaces) s.seed == seed ? s.copyWith(name: n == null || n.isEmpty ? null : n, kind: kind, section: capName(section), clearSection: clearSection) : s,
        ]));
  }

  /// Sets [seed]'s slow mode in [c] to [seconds] (one of [slowModeChoices]; 0 turns it off): each person may write
  /// there once in that many seconds, save those who manage spaces (Matt, 2026-11-19: "add ... slow mode").
  Future<bool> setSlowMode(Circle c, String seed, int seconds) {
    final space = c.space(seed);
    if (space == null || !slowModeChoices.contains(seconds)) return Future.value(false);
    return _publish(c, (m) => m.next(spaces: [
          for (final s in m.spaces) s.seed == seed ? s.copyWith(extra: {...s.extra, 'slow': seconds == 0 ? null : seconds}) : s,
        ]));
  }

  /// How long this install waits between messages in [space]: its slow mode, where this install doesn't manage spaces
  /// there; 0 outside a circle, with slow mode off, and for those who manage spaces.
  int slowModeFor(VoiceChannel space) {
    final c = circleOf(space);
    final s = c?.space(space.seed);
    if (c == null || s == null) return 0;
    final seconds = slowModeOf(s);
    return seconds == 0 || allows(space, CirclePerm.spaces) ? 0 : seconds;
  }

  // --- the automod (lib/automod/; Matt, 2026-12-11: "building in an Automod into our circles") ----------------------

  /// [c]'s automod rules, for every one of its spaces: as its signed list says (`am`), else the default's (on, at
  /// standard). A build from before keeps the key as it came.
  AutomodRules automodOf(Circle c) => AutomodRules.fromJson((bySeed(c.seed) ?? c).manifest.extra['am']);

  /// Sets [c]'s automod rules, for everyone in it; false where this install may not change the circle.
  Future<bool> setAutomod(Circle c, AutomodRules rules) {
    if (!can(c, CirclePerm.circle)) return Future.value(false);
    return _publish(c, (m) => m.next(extra: {...m.extra, 'am': rules.toJson()}));
  }

  /// Whether [id] moderates [space]'s chat by what its circle says: the circle's owner, or one whose roles let them
  /// change it (who set its automod). They review what the automod holds there, and are never held themselves.
  bool moderatesIn(VoiceChannel space, String id) {
    final c = circleOf(space);
    if (c == null) return false;
    final m = (bySeed(c.seed) ?? c).manifest;
    return id == m.ownerId || m.permsOf(id).contains(CirclePerm.circle);
  }

  /// Whether this install moderates any space of [c]: shown what the automod holds there.
  bool moderates(Circle c) {
    final id = signer?.id;
    if (id == null) return false;
    final m = (bySeed(c.seed) ?? c).manifest;
    return id == m.ownerId || m.permsOf(id).contains(CirclePerm.circle);
  }

  // --- welcome, read-only and system spaces (Matt, 2026-11-20; lib/circles/welcome.dart) -----------------------------

  /// Makes [seed] read-only in [c] ([on]), or open to everyone again: only the owner and admins write there. The system
  /// space stops being one when it is opened again.
  Future<bool> setReadOnly(Circle c, String seed, bool on) {
    final space = c.space(seed);
    if (space == null || !can(c, CirclePerm.spaces)) return Future.value(false);
    return _publish(c, (m) => m.next(
          spaces: [for (final s in m.spaces) s.seed == seed ? s.copyWith(extra: {...s.extra}..remove('rdo')..addAll({if (on) 'rdo': true})) : s],
          extra: !on && m.systemSpace == seed ? m.withSystemSpace(null) : null,
        ));
  }

  /// Sets [c]'s welcome: its words ([text], '' for none) and the space newcomers land in ([space], null for none).
  Future<bool> setWelcome(Circle c, {required String text, required String? space}) {
    if (!can(c, CirclePerm.circle) || (space != null && c.space(space) == null)) return Future.value(false);
    return _publish(c, (m) => m.next(extra: m.withWelcome(text: text, space: space)));
  }

  /// Makes [seed] [c]'s system space (null: none), read-only as it becomes one.
  Future<bool> setSystemSpace(Circle c, String? seed) {
    if (!can(c, CirclePerm.circle) || !can(c, CirclePerm.spaces) || (seed != null && c.space(seed) == null)) return Future.value(false);
    return _publish(c, (m) => m.next(
          spaces: seed == null ? null : [for (final s in m.spaces) s.seed == seed ? s.copyWith(extra: {...s.extra, 'rdo': true}) : s],
          extra: m.withSystemSpace(seed),
        ));
  }

  /// Makes [seed] the space where [c]'s newcomers are greeted (null: none).
  Future<bool> setGreetSpace(Circle c, String? seed) {
    if (!can(c, CirclePerm.circle) || (seed != null && c.space(seed) == null)) return Future.value(false);
    return _publish(c, (m) => m.next(extra: m.withGreetSpace(seed)));
  }

  /// Who [c]'s greeting space asks this device's person to welcome, oldest first: each join heard since this device
  /// came into the circle (lib/circles/welcome.dart greetSpace).
  List<CircleSystemNote> greetingsIn(Circle c) {
    final since = _joinedAt[c.seed] ?? 0;
    return [for (final n in _notes[c.seed] ?? const <CircleSystemNote>[]) if (n.kind == SystemNoteKind.joined && n.at > since) n];
  }

  /// Makes [seed] in [c] a space whose call only the owner and admins may come into ([on]), or open to everyone again.
  /// Everyone still sees it, locked (CircleSpace.adminsOnly).
  Future<bool> setAdminsOnly(Circle c, String seed, bool on) {
    final space = c.space(seed);
    if (space == null || !can(c, CirclePerm.spaces)) return Future.value(false);
    return _publish(c, (m) => m.next(spaces: [for (final s in m.spaces) s.seed == seed ? s.copyWith(extra: {...s.extra}..remove('adm')..addAll({if (on) 'adm': true})) : s]));
  }

  /// The seeds of spaces opened to websites here since the app started, and those they got ([setWeb]).
  final Map<String, String> _reseeded = {};

  /// The space of [c] with [seed], or the one it became as it was opened to websites: for a page about it left open.
  CircleSpace? spaceNow(Circle c, String seed) {
    final s = c.space(seed), next = _reseeded[seed];
    return s == null && next != null ? spaceNow(c, next) : s;
  }

  /// Whether [space] of [c] may be opened to websites: never in a circle that asks for payment.
  bool webMay(Circle c, CircleSpace space) => space.webMay && c.manifest.extra['pay'] == null;

  /// Opens [seed]'s chat in [c] to websites ([on]; CircleSpace.web), or closes it to the circle again.
  ///
  /// Opened, it gets a new seed: the old one gives the chat's room and key, and the relay keeps a month of what was said
  /// there, so a link with it would have handed that over (the SDK audit's review, 2026-12-12). So its chat starts empty,
  /// and a link from an earlier opening opens nothing. Closed, it keeps its chat, sealed as the circle's from then on.
  ///
  /// The circle gets a key of its own first, where it never had one: an app from before this seals a space's words under
  /// the circle's key where there is one, and otherwise under the space's alone, which the link gives.
  Future<bool> setWeb(Circle c, String seed, bool on) async {
    final space = c.space(seed);
    if (space == null || !can(c, CirclePerm.spaces) || (on && !webMay(c, space))) return false;
    if (on == space.webOpen) return true;
    if (!on) return _publish(c, (m) => m.next(spaces: [for (final s in m.spaces) s.seed == seed ? s.copyWith(extra: {...s.extra, 'web': 0}) : s]));
    final k = keys;
    if (k == null || (k.known(c.seed) == 0 && !await rotateKey(bySeed(c.seed) ?? c))) return false;
    final fresh = NetCrypto.hex(NetCrypto.randomBytes(32)), now = DateTime.now().millisecondsSinceEpoch;
    // Whatever else of the circle's names the space (its permissions, the welcome, where newcomers are greeted) follows.
    Object? moved(Object? j) => switch (j) {
          String() => j == seed ? fresh : j,
          List() => [for (final x in j) moved(x)],
          Map() => {for (final e in j.entries) e.key == seed ? fresh : '${e.key}': moved(e.value)},
          _ => j,
        };
    final ok = await _publish(
        c,
        (m) => m.next(
              spaces: [for (final s in m.spaces) s.seed == seed ? CircleSpace(seed: fresh, name: s.name, kind: s.kind, order: s.order, section: s.section, extra: {...s.extra, 'web': now}) : s],
              extra: {for (final e in m.extra.entries) e.key: moved(e.value)},
            ));
    if (ok) _reseeded[seed] = fresh;
    return ok;
  }

  /// What [space]'s admins-only call is joined with on the relay (VoiceSession.adminsOnly): the room's base, the owner's
  /// key and the circle's signed admin list; null for any other call.
  Map<String, Object?>? adminsOnlyJoinFor(VoiceChannel space) {
    final by = space.adminsOnlyBy;
    final c = circleOf(space);
    if (by == null || c == null) return null;
    final m = c.manifest;
    return {'base': space.adminsOnlyBase, 'owner': by, 'only': true, 'gv': m.grantsVersion, 'g': m.adminGrants, 'gs': ?m.grantsSig};
  }

  /// Whether [space]'s call is its circle's admins' alone.
  bool isAdminsOnly(VoiceChannel space) => !space.blend && (circleOf(space)?.space(space.seed)?.adminsOnly ?? false);

  /// Whether [space] is a read-only space of its circle.
  bool isReadOnly(VoiceChannel space) {
    final s = circleOf(space)?.space(space.seed);
    return s != null && !space.blend && readOnlyOf(s);
  }

  /// Whether [id] may post in [space]: anyone its roles let write there (CirclePerm.write, with the space's overrides),
  /// and inside a read-only space only the circle's owner and admins. Held on every device that hears them, as the
  /// writer's own app holds to it (lib/ui/space_chat_files.dart spaceMayWrite): what anyone else says is dropped.
  bool mayPostIn(VoiceChannel space, String id) {
    final c = circleOf(space);
    final s = c?.space(space.seed);
    // A blend is never read-only: whose admins would it be bound to? (lib/circles/blend.dart) Nor do one circle's roles
    // say who writes in it.
    if (c == null || s == null || space.blend) return true;
    final who = sameAs(id);
    if (!c.manifest.permsIn(id, s.seed).contains(CirclePerm.write) && !c.manifest.permsIn(who, s.seed).contains(CirclePerm.write)) return false;
    if (!readOnlyOf(s)) return true;
    return c.manifest.writesReadOnly(id) || c.manifest.writesReadOnly(who);
  }

  /// The terms [space]'s posts are billed on, for [id], and the circle; null where [id]'s posts there cost nothing: a
  /// circle that bills no posts, a blend, a read-only (announcement) space, where replies aren't billed either (Matt,
  /// 2026-12-09: "for announcement based channels don't bill people for replies"), and its owner, admins and whoever
  /// it lets in free.
  CirclePay? billsIn(VoiceChannel space, String id) {
    final c = circleOf(space);
    final s = c?.space(space.seed);
    final pay = c?.manifest.pay;
    if (c == null || s == null || pay == null || !pay.billsPosts || space.blend || readOnlyOf(s)) return null;
    final m = c.manifest, who = sameAs(id);
    if (m.canSign(id) || m.canSign(who) || m.comped.contains(id) || m.comped.contains(who)) return null;
    return pay;
  }

  /// Bills posts in [room]'s space where its circle says so ([billsIn]): this device's posts carry a receipt its
  /// built-in wallet signs, only while its balance holds one more, and others' are shown only where theirs pays.
  void wirePaidPosts(HangoutRoom room) {
    String? mine() => signer?.id;
    // A post by its space as well as its id, so a receipt from one space of the circle is none in another.
    String post(String id) => '${room.channel.chatRoom}/$id';
    room.mayPay = () {
      final me = mine(), own = Wallet.instance.own;
      final pay = me == null ? null : billsIn(room.channel, me);
      if (pay == null) return true;
      return own != null && PaidPosts.instance.mayPost(pay, me!, own.address);
    };
    room.stamp = (m) {
      final pay = billsIn(room.channel, m.from);
      if (pay == null) return m;
      final own = Wallet.instance.own;
      if (own == null) return null;
      final r = PaidPosts.instance.next(pay, m.from, post(m.id), own.address, own.signDigest);
      return r == null ? null : m.withPaid(r.toJson());
    };
    room.pays = (m) async {
      final pay = billsIn(room.channel, m.from);
      if (pay == null) return true;
      return PaidPosts.instance.pays(pay, m.from, post(m.id), m.paid == null ? null : SpendReceipt.fromJson(m.paid), me: mine());
    };
  }

  /// [space]'s room on the relay where it is read-only (lib/circles/welcome.dart readOnlyRoomOf); null where it isn't.
  ReadOnlyRoom? readOnlyRoomFor(VoiceChannel space) {
    final c = circleOf(space);
    final s = c?.space(space.seed);
    return c == null || s == null || space.blend ? null : readOnlyRoomOf(c.manifest, s);
  }

  /// The space newcomers to [c] land in: its welcome space, where it has one.
  VoiceChannel? landingOf(Circle c) {
    final seed = c.manifest.welcomeSpace;
    final s = seed == null ? null : c.space(seed);
    return s == null ? null : c.channelOf(s);
  }

  /// What [c]'s system space shows, oldest first: written here as it was heard (`circles_system`).
  List<CircleSystemNote> systemNotesIn(Circle c) => List.unmodifiable(_notes[c.seed] ?? const <CircleSystemNote>[]);
  final Map<String, List<CircleSystemNote>> _notes = {};
  static const _notesKept = 200;

  /// Writes [notes] in [seed]'s system space, each once, in order of time; the newest [_notesKept] are kept.
  void _note(String seed, Iterable<CircleSystemNote> notes) {
    final list = _notes.putIfAbsent(seed, () => []);
    var added = false;
    for (final n in notes) {
      if (list.contains(n)) continue;
      list.add(n);
      added = true;
    }
    if (!added) return;
    list.sort((a, b) => a.at.compareTo(b.at));
    while (list.length > _notesKept) {
      list.removeAt(0);
    }
    _app?.set('circles_system', jsonEncode({for (final e in _notes.entries) e.key: [for (final n in e.value) n.toJson()]}));
  }

  /// The name [id] goes by in [c], as far as this device knows.
  String _nameIn(Circle c, String id) => seenIn(c)[id] ?? seenIn(c)[sameAs(id)] ?? '';

  /// For a test: [notes] written in [c]'s system space.
  @visibleForTesting
  void noteForTest(Circle c, List<CircleSystemNote> notes) => _note(c.seed, notes);

  /// Takes a space out of [c]'s list, with what it said of each role. Its chat stays with whoever has it; it is just no
  /// longer the circle's.
  Future<bool> removeSpace(Circle c, String seed) async {
    final space = c.space(seed);
    if (space == null) return false;
    // A blend this circle hosts ends first: every guest circle is told, under a key none of them will have.
    if (space.blendHost != null && !await blends.disable(c, seed)) return false;
    return _publish(bySeed(c.seed) ?? c, (m) {
      final left = [for (final s in m.spaces) if (s.seed != seed) s];
      return m.next(spaces: left, extra: m.overrides.containsKey(seed) ? m.withOverrides(m.overrides, spaces: left) : null);
    });
  }

  /// Moves a space to [index] in [c]'s list (and under [section], where given): every space is numbered again in its
  /// new order.
  Future<bool> moveSpace(Circle c, String seed, int index, {String? section, bool clearSection = false}) {
    final list = c.spaces;
    final at = list.indexWhere((s) => s.seed == seed);
    if (at < 0) return Future.value(false);
    final moving = list.removeAt(at).copyWith(section: section, clearSection: clearSection);
    list.insert(index.clamp(0, list.length), moving);
    return _publish(c, (m) => m.next(spaces: [for (final (i, s) in list.indexed) s.copyWith(order: i)]));
  }

  // --- groupings (GMFB-139) ------------------------------------------------------------------------------------------

  /// Adds a grouping named [name] to [c], at the end of its groupings, with no space in it yet; false where there is
  /// one by that name already.
  Future<bool> addGrouping(Circle c, String name) {
    final n = capName(name);
    final have = c.groupings;
    if (n == null || n.isEmpty || have.contains(n) || have.length >= CircleManifest.groupingsMost) return Future.value(false);
    return _publish(c, (m) => m.next(extra: m.withGroupings([...m.groupings, n])));
  }

  /// Renames [c]'s grouping [from] to [to], its spaces with it; false where [to] is another grouping already.
  Future<bool> renameGrouping(Circle c, String from, String to) {
    final n = capName(to);
    if (n == null || n.isEmpty || n == from || c.groupings.contains(n)) return Future.value(false);
    return _publish(c, (m) => m.next(
          spaces: [for (final s in m.spaces) s.section == from ? s.copyWith(section: n) : s],
          extra: m.withGroupings([for (final g in m.groupings) g == from ? n : g]),
        ));
  }

  /// Takes the grouping [name] out of [c]; its spaces stay, under no grouping.
  Future<bool> removeGrouping(Circle c, String name) {
    if (!c.groupings.contains(name)) return Future.value(false);
    return _publish(c, (m) => m.next(
          spaces: [for (final s in m.spaces) s.section == name ? s.copyWith(clearSection: true) : s],
          extra: m.withGroupings([for (final g in m.groupings) if (g != name) g]),
        ));
  }

  /// Moves [c]'s grouping [name] to [index] among its groupings, its spaces with it.
  Future<bool> moveGrouping(Circle c, String name, int index) {
    final list = c.groupings;
    final at = list.indexOf(name);
    if (at < 0) return Future.value(false);
    list.removeAt(at);
    list.insert(index.clamp(0, list.length), name);
    return _publish(c, (m) => m.next(extra: m.withGroupings(list)));
  }

  /// Puts the space [seed] into [grouping] (null: under none), just before the space [before] where given (one in that
  /// grouping), else at the grouping's end, as one dragged there in the circle's list is; every space is numbered again
  /// in its new order.
  Future<bool> placeSpace(Circle c, String seed, String? grouping, {String? before}) {
    if (before == seed) return Future.value(false);
    final list = c.spaces;
    final at = list.indexWhere((s) => s.seed == seed);
    if (at < 0) return Future.value(false);
    final moving = list.removeAt(at).copyWith(section: grouping, clearSection: grouping == null);
    final ahead = before == null ? -1 : list.indexWhere((s) => s.seed == before && s.section == grouping);
    final last = list.lastIndexWhere((s) => s.section == grouping);
    list.insert(ahead >= 0 ? ahead : (last >= 0 ? last + 1 : list.length), moving);
    return _publish(c, (m) => m.next(
          spaces: [for (final (i, s) in list.indexed) s.copyWith(order: i)],
          // Every grouping kept by name, so one a space left, now empty, stays where it was.
          extra: m.withGroupings(m.groupings),
        ));
  }

  /// Makes [id] an admin of [c], who may then change it too; the owner's alone to do. [as] signs in place of this
  /// install's identity: a paired computer's key from before it spoke as that identity, giving what it made then to it
  /// (Voice.carryOver).
  Future<bool> grantAdmin(Circle c, String id, {bool on = true, NetSigner? as}) async {
    final s = as ?? signer;
    if (s == null || s.id != c.manifest.ownerId) return false;
    final have = bySeed(c.seed) ?? c;
    final grants = {...have.manifest.adminGrants};
    if (on) {
      grants[id] = NetCrypto.hex(await s.sign(CircleManifest.grantMessage(c.owner, id)));
    } else {
      grants.remove(id);
    }
    // A new generation of the admin list, signed by the owner alone: it outranks every manifest signed under an older
    // list, so a removed admin's manifests (however high they numbered them) lose to this one, for new joiners too.
    final gv = have.manifest.grantsVersion + 1;
    final gs = NetCrypto.hex(await s.sign(CircleManifest.grantsMessage(c.owner, gv, grants)));
    final ok = await _publish(c, (m) => m.next(adminGrants: grants, grantsVersion: gv, grantsSig: gs, restart: true), as: as);
    // An admin made not one who made the circle's newest key: a member who comes later won't take their header (it is
    // judged as it is taken), so the owner makes a new key, which everyone takes (B1).
    if (ok && !on && keys?.newest(c.seed)?.by == id) await rotateKey(bySeed(c.seed) ?? c);
    return ok;
  }

  // --- roles (Matt, 2026-11-18: "Build custom roles") -----------------------------------------------------------------
  // A role that can change the circle, its spaces or its roles gives its holder the owner's admin grant too: every
  // version of the app checks a manifest by who signed it, so whoever may change the circle must be able to sign. Only
  // the owner can give that grant, so only the owner gives such a role; the finer permissions are this version's.

  /// What this install may do in [c].
  Set<CirclePerm> myPerms(Circle c) {
    final id = signer?.id;
    return id == null ? const {} : (bySeed(c.seed) ?? c).manifest.permsOf(id);
  }

  /// Whether this install may do [p] in [c] as its roles say ([allows] asks of one space, with its overrides).
  bool can(Circle c, CirclePerm p) => myPerms(c).contains(p);

  /// Whether this install may do [p] in [space]: always outside a circle; inside one, as its roles say and then as the
  /// space says of them (CircleManifest.permsIn: its overrides, Deny, As the circle says or Allow for each role). Every
  /// place that asks (writing in a chat, joining a call, adding a file, inviting) obeys a space's overrides by this.
  bool allows(VoiceChannel space, CirclePerm p) {
    final c = circleOf(space);
    final id = signer?.id;
    return c == null || id == null || c.manifest.permsIn(id, space.seed).contains(p);
  }

  /// Whether this install may change, move, give or take away [roleId] in [c]: one under their own highest role, or any
  /// for the owner (CircleManifest.mayManageRole).
  bool mayManageRole(Circle c, String roleId) {
    final id = signer?.id;
    return id != null && (bySeed(c.seed) ?? c).manifest.mayManageRole(id, roleId);
  }

  /// Adds [role] to [c] (at the bottom of the list, over everyone), or changes the one with its id. One that can change
  /// things is the owner's alone to give; one at or above this install's own highest role isn't theirs to change.
  Future<bool> saveRole(Circle c, CircleRole role) async {
    final have = bySeed(c.seed) ?? c;
    if (!can(have, CirclePerm.roles) || role.name.trim().isEmpty || !mayManageRole(have, role.id)) return false;
    final before = have.manifest.roles.where((r) => r.id == role.id).firstOrNull;
    final isOwner = signer?.id == have.manifest.ownerId;
    if (!isOwner && role.signs && !(before?.signs ?? false)) return false;
    final roles = before == null ? [...have.manifest.roles, role] : [for (final r in have.manifest.roles) r.id == role.id ? role : r];
    if (roles.length > circleRolesMax) return false;
    final holders = [for (final e in have.manifest.roleAssignments.entries) if (e.value.contains(role.id)) e.key];
    final ok = await _publish(have, (m) => m.next(extra: m.withRoles(roles: roles)));
    if (ok) await _grantsFor(have, holders);
    return ok;
  }

  /// Takes [roleId] out of [c], and from everyone who had it.
  Future<bool> deleteRole(Circle c, String roleId) async {
    final have = bySeed(c.seed) ?? c;
    if (!can(have, CirclePerm.roles) || !mayManageRole(have, roleId)) return false;
    final holders = [for (final e in have.manifest.roleAssignments.entries) if (e.value.contains(roleId)) e.key];
    final ok = await _publish(have, (m) {
      final left = [for (final r in m.roles) if (r.id != roleId) r];
      final roles = m.withRoles(roles: left, assignments: {for (final e in m.roleAssignments.entries) e.key: [for (final id in e.value) if (id != roleId) id]});
      // What each space said of it goes with it.
      final spoke = m.overrides.values.any((per) => per.containsKey(roleId));
      return m.next(extra: spoke ? CircleManifest(owner: m.owner, name: m.name, spaces: m.spaces, extra: roles).withOverrides(m.overrides, roles: left) : roles);
    });
    if (ok) await _grantsFor(have, holders);
    return ok;
  }

  /// Gives [member] exactly [roleIds] in [c] (none takes every role away). Each role given or taken away must be under
  /// this install's own highest (the owner's: any).
  Future<bool> setRolesOf(Circle c, String member, List<String> roleIds) async {
    final have = bySeed(c.seed) ?? c;
    if (!can(have, CirclePerm.roles) || member == have.manifest.ownerId) return false;
    final isOwner = signer?.id == have.manifest.ownerId;
    final giving = [for (final r in have.manifest.roles) if (roleIds.contains(r.id)) r];
    final had = have.manifest.rolesOf(member);
    final changed = {...giving.map((r) => r.id)}.difference({...had.map((r) => r.id)}).union({...had.map((r) => r.id)}.difference({...giving.map((r) => r.id)}));
    if (changed.any((id) => !mayManageRole(have, id))) return false;
    if (!isOwner && giving.any((r) => r.signs) != had.any((r) => r.signs)) return false;
    final ok = await _publish(have, (m) => m.next(extra: m.withRoles(assignments: {...m.roleAssignments, member: [for (final r in giving) r.id]})));
    if (ok) await _grantsFor(have, [member]);
    return ok;
  }

  /// Puts [c]'s roles in the [order] given (their ids, highest first; Matt, 2026-11-18: "permission hierarchy"). Only
  /// the roles under this install's own highest may move, and only among themselves (CircleManifest.mayOrder).
  Future<bool> orderRoles(Circle c, List<String> order) {
    final have = bySeed(c.seed) ?? c;
    final id = signer?.id;
    if (id == null || !have.manifest.mayOrder(id, order)) return Future.value(false);
    final byId = {for (final r in have.manifest.roles) r.id: r};
    if (order.indexed.every((e) => have.manifest.roles[e.$1].id == e.$2)) return Future.value(true);
    return _publish(have, (m) => m.next(extra: m.withRoles(roles: [for (final rid in order) ?byId[rid]])));
  }

  /// Moves [roleId] from its place to [index] in [c]'s list (0 the highest): a drag, or Move up / Move down.
  Future<bool> moveRole(Circle c, String roleId, int index) {
    final have = bySeed(c.seed) ?? c;
    final ids = [for (final r in have.manifest.roles) r.id];
    if (!ids.remove(roleId)) return Future.value(false);
    ids.insert(index.clamp(0, ids.length), roleId);
    return orderRoles(have, ids);
  }

  /// What the space [spaceSeed] of [c] says of [perm] for [roleId] (or everyone, CircleManifest.everyoneId): Deny,
  /// As the circle says, or Allow. For whoever may manage spaces, and only for everyone or a role under their own.
  Future<bool> setOverride(Circle c, String spaceSeed, String roleId, CirclePerm perm, PermOverride state) {
    final have = bySeed(c.seed) ?? c;
    final space = have.space(spaceSeed);
    if (space == null || !can(have, CirclePerm.spaces) || !CirclePerm.inSpace(space.kind).contains(perm)) return Future.value(false);
    if (roleId != CircleManifest.everyoneId && (!have.manifest.roles.any((r) => r.id == roleId) || !mayManageRole(have, roleId))) return Future.value(false);
    if (have.manifest.overrideOf(spaceSeed, roleId).of(perm) == state) return Future.value(true);
    return _publish(have, (m) {
      final all = {for (final e in m.overrides.entries) e.key: {...e.value}};
      final per = all[spaceSeed] ??= {};
      per[roleId] = (per[roleId] ?? CircleOverride.none).withState(perm, state);
      return m.next(extra: m.withOverrides(all));
    });
  }

  /// Puts every override [spaceSeed] has for [roleId] back to As the circle says.
  Future<bool> clearOverrides(Circle c, String spaceSeed, String roleId) {
    final have = bySeed(c.seed) ?? c;
    if (have.space(spaceSeed) == null || !can(have, CirclePerm.spaces)) return Future.value(false);
    if (roleId != CircleManifest.everyoneId && !mayManageRole(have, roleId)) return Future.value(false);
    if (have.manifest.overrideOf(spaceSeed, roleId).isEmpty) return Future.value(true);
    return _publish(have, (m) {
      final all = {for (final e in m.overrides.entries) e.key: {...e.value}};
      all[spaceSeed]?.remove(roleId);
      return m.next(extra: m.withOverrides(all));
    });
  }

  /// Turns the plugin [id] on or off for everyone in [c], with [choices] for the circle: only whoever may change the
  /// circle (its owner, or an admin with Change the circle).
  Future<bool> setPlugin(Circle c, String id, {required bool on, Map<String, Object?> choices = const {}}) {
    final have = bySeed(c.seed) ?? c;
    if (!can(have, CirclePerm.circle)) return Future.value(false);
    return _publish(have, (m) => m.next(extra: m.withPlugin(id, on: on, choices: choices)));
  }

  /// What [space]'s circle says of the plugin [id]: null outside a circle, or where it has said nothing.
  bool? pluginOnIn(VoiceChannel space, String id) => circleOf(space)?.manifest.pluginOn(id);

  /// Sets what everyone in [c] may do to [perms], less any that change the circle, its spaces or its roles; for
  /// whoever may manage roles.
  Future<bool> setEveryone(Circle c, Set<CirclePerm> perms) {
    final have = bySeed(c.seed) ?? c;
    if (!can(have, CirclePerm.roles)) return Future.value(false);
    return _publish(have, (m) => m.next(extra: m.withRoles(everyone: {for (final p in perms) if (!p.signs) p})));
  }

  /// The owner's admin grant for each of [ids], whose roles just changed, as their roles now ask: given where a role can
  /// change things, taken back where none does. Someone given roles is governed by them from then on; an admin made by
  /// hand and never given a role is not among [ids], and is left as they are.
  Future<void> _grantsFor(Circle c, List<String> ids) async {
    if (signer?.id != (bySeed(c.seed) ?? c).manifest.ownerId) return;
    for (final id in ids) {
      final m = (bySeed(c.seed) ?? c).manifest;
      final mine = m.rolesOf(id);
      final needs = mine.any((r) => r.signs);
      final has = m.granted(id);
      if (needs && !has) {
        await grantAdmin(c, id);
      } else if (!needs && has) {
        await grantAdmin(c, id, on: false);
      }
    }
  }

  /// [c]'s next manifest, made by [change], signed here, taken, and said to the circle and the phone. Refused (false)
  /// where it would not fit one packet on the hub, which a reader would drop on the floor: a member's copy would never
  /// change again, and the next launch here would lose the circle.
  Future<bool> _publish(Circle c, CircleManifest Function(CircleManifest m) change, {NetSigner? as}) async {
    final s = as ?? signer;
    final have = bySeed(c.seed) ?? c;
    // Never over what only a link said of it (unsigned, before its manifest came): with the owner's key on every device
    // of theirs now, a change made there would have been signed over the circle's real spaces and roles.
    if (s == null || !have.manifest.isSigned || !have.manifest.canSign(s.id)) return false;
    var draft = change(have.manifest);
    // Numbered to the top: the owner starts the numbers again under a new admin list (CircleManifest.versionCap).
    if (draft.version >= CircleManifest.versionCap) {
      if (s.id != have.manifest.ownerId) return false;
      final gv = have.manifest.grantsVersion + 1;
      final gs = NetCrypto.hex(await s.sign(CircleManifest.grantsMessage(have.owner, gv, draft.adminGrants)));
      draft = draft.next(grantsVersion: gv, grantsSig: gs, restart: true);
    }
    final signed = await draft.signedBy(s.id, s.publicKey, s.sign);
    if (!signed.fitsAPacket) return false;
    final next = _merge(have, signed);
    if (next == null) return false;
    _put(next);
    _rooms[next.seed]?.say(next.manifest);
    _toPhone(next);
    return true;
  }

  /// What [old] (a paired computer's key from before it spoke as its identity: Voice.carryOver) was in each circle is
  /// [now]'s: [now] made an admin of every circle [old] owns, signed by [old] as their owner, and [old]'s id said to be
  /// [now]'s in every circle's room ('was', signed by [old] too). Each room is waited for, since a new admin list is
  /// said there and nowhere else. True once it has been done in every circle.
  Future<bool> carryOver(NetSigner old, String now) async {
    _takeWas(old.id, now);
    final oldKey = NetCrypto.hex(old.publicKey);
    var done = true;
    for (final c in [...all]) {
      final room = _rooms[c.seed];
      if (room == null || !await room.joined.timeout(const Duration(seconds: 20), onTimeout: () => false)) {
        done = false;
        continue;
      }
      final have = bySeed(c.seed) ?? c;
      if (have.owner == oldKey && !have.manifest.canSign(now) && !await grantAdmin(have, now, as: old)) done = false;
      room.sayWas(old.publicKey, await old.sign(CircleRoom.wasMessage(c.seed, now)));
    }
    return done;
  }

  /// This account started over with new keys (lib/account/recovery.dart; docs/COMPROMISE_RECOVERY.md, section 6, the
  /// write side): [mv] said in each circle's room not in [done] (by seed) as a 'was' carrying the statement, signed by
  /// [old] as a 'was' is, so builds that know only 'was' fold the old id too. A circle [old] owns is first handed to the
  /// new keys ([_handOver]). Each room is waited for, as in [carryOver]; each circle done is added to [done]. How many
  /// of how many circles are told.
  Future<({int told, int of})> sayMoved(NetSigner old, MoveStatement mv, Set<String> done) async {
    final s = signer;
    final circles = [...all];
    if (s == null || s.id != mv.n) return (told: 0, of: circles.length);
    final oldKey = NetCrypto.hex(old.publicKey);
    for (final c in circles) {
      if (done.contains(c.seed)) continue;
      final room = _rooms[c.seed];
      if (room == null || !await room.joined.timeout(const Duration(seconds: 20), onTimeout: () => false)) continue;
      final have = bySeed(c.seed) ?? c;
      if (have.owner == oldKey && !await _handOver(have, old, mv)) continue;
      room.sayMove(mv, sig: await old.sign(CircleRoom.wasMessage(c.seed, mv.n)));
      done.add(c.seed);
    }
    return (told: circles.where((c) => done.contains(c.seed)).length, of: circles.length);
  }

  /// [c], owned by [old], handed to this device's new keys: a manifest naming the new owner, carrying [mv] and [old]'s
  /// signature over the circle and the new key (`om`, after any earlier hops), with every admin's grant signed again by
  /// the new owner one generation up (section 6, "A circle the person owns"). Then the old id is banned, which makes the
  /// circle a new key boxed to everyone but the copier's inbox. True once the circle is the new keys'.
  Future<bool> _handOver(Circle c, NetSigner old, MoveStatement mv) async {
    final s = signer!;
    final m = c.manifest;
    final owner = NetCrypto.hex(s.publicKey);
    final grants = <String, String>{
      for (final id in m.adminGrants.keys)
        if (m.granted(id) && id != mv.o && id != s.id) id: NetCrypto.hex(await s.sign(CircleManifest.grantMessage(owner, id))),
    };
    final gv = m.grantsVersion + 1;
    final before = m.ownerMoves(c.seed, now: DateTime.utc(9999)) == null ? const <Object?>[] : (m.extra[CircleManifest.ownerMoveField] is List ? m.extra[CircleManifest.ownerMoveField] as List : [m.extra[CircleManifest.ownerMoveField]]);
    final hop = CircleManifest.ownerMoveHop(mv, await old.sign(CircleManifest.ownerMoveMessage(c.seed, s.publicKey)));
    final draft = CircleManifest(
      owner: owner,
      version: 1,
      name: m.name,
      hue: m.hue,
      icon: m.icon,
      picture: m.picture,
      spaces: m.spaces,
      adminGrants: grants,
      grantsVersion: gv,
      grantsSig: NetCrypto.hex(await s.sign(CircleManifest.grantsMessage(owner, gv, grants))),
      extra: {...m.extra, CircleManifest.ownerMoveField: before.isEmpty ? hop : [...before, hop]},
    );
    final signed = await draft.signedBy(s.id, s.publicKey, s.sign);
    if (!signed.fitsAPacket) return false;
    final next = _merge(c, signed);
    if (next == null || next.owner != owner) return false;
    _put(next);
    _rooms[next.seed]?.say(next.manifest);
    _toPhone(next);
    // The copier's old id out, and the circle a new key they aren't given.
    final now = bySeed(c.seed) ?? next;
    if (!now.manifest.removed.contains(mv.o)) await removeMember(now, mv.o);
    unawaited(foldMoves());
    return true;
  }

  // --- starting over with new keys (docs/COMPROMISE_RECOVERY.md, section 6; stage 1, the read side) -----------------
  // Someone who thinks a device of theirs was copied starts over under a new identity, and the old one signs that it
  // moved (lib/net/move_statement.dart). Every device folds the old id into the new for names; an owner or admin device
  // also bans the old id, whose inbox the copier holds, and lets the new one in as the same member. "The old key must
  // lose its powers, not only share them."

  /// The Moves this manager listens to (Moves.instance as it was when it started; a test makes its own).
  Moves? _moves;

  void _listenMoves() {
    final m = Moves.instance;
    if (identical(m, _moves)) return;
    _moves?.removeListener(_movesChanged);
    _moves = m..addListener(_movesChanged);
  }

  void _movesChanged() => unawaited(foldMoves());

  /// Each circle and old id this device has finished with (`circles_moves_done`, `seed|old`): folded, and banned where
  /// it was this device's to do, so a move is acted on once per circle however often Moves tells of a change.
  final Set<String> _movesDone = {};

  /// Moved admins waiting for their circle's owner to give the new keys the admin role (Matt chose asking over doing it
  /// automatically, 2026-12-05). Kept (`circles_admin_asks`).
  final ValueNotifier<List<CircleAdminAsk>> adminAsks = ValueNotifier(const []);

  /// Those of [adminAsks] for [c] (by its seed), where this device is its owner.
  List<CircleAdminAsk> adminAsksIn(Circle c) {
    final have = bySeed(c.seed) ?? c;
    if (signer?.id != have.manifest.ownerId) return const [];
    return [for (final a in adminAsks.value) if (a.seed == c.seed) a];
  }

  /// The name [a]'s person goes by in its circle, '' where none was seen.
  String adminAskName(CircleAdminAsk a) {
    final c = bySeed(a.seed);
    if (c == null) return '';
    final seen = seenIn(c);
    final n = seen[a.now] ?? '';
    return n.isNotEmpty ? n : (seen[a.old] ?? '');
  }

  /// The owner gives [a]'s new keys the admin role, with any role of the old id's that changes the circle: signed by the
  /// owner as every grant is. False where this device isn't the owner or the change couldn't be made.
  Future<bool> giveAdminRole(CircleAdminAsk a) async {
    final c = bySeed(a.seed);
    if (c == null || signer?.id != c.manifest.ownerId) return false;
    final m = c.manifest;
    final roles = [for (final r in m.roles) if (a.roles.contains(r.id)) r.id];
    // A role that changes the circle is given with the owner's grant (setRolesOf, then _grantsFor); with none, the grant
    // alone, as an admin made by hand.
    final ok = roles.isEmpty ? await grantAdmin(c, a.now) : await setRolesOf(c, a.now, {...m.roleAssignments[a.now] ?? const <String>[], ...roles}.toList());
    if (ok && !(bySeed(a.seed)?.manifest.granted(a.now) ?? false)) await grantAdmin(bySeed(a.seed)!, a.now);
    if (ok) _setAdminAsks([for (final x in adminAsks.value) if (x != a) x]);
    return ok;
  }

  /// The owner says no to [a] (or will do it by hand): the new keys stay an ordinary member, and the prompt goes.
  void dismissAdminAsk(CircleAdminAsk a) => _setAdminAsks([for (final x in adminAsks.value) if (x != a) x]);

  void _setAdminAsks(List<CircleAdminAsk> next) {
    adminAsks.value = next;
    _app?.set('circles_admin_asks', jsonEncode([for (final a in next) a.toJson()]));
    notifyListeners();
  }

  /// Every id [c] knows: seen in it, said they came, its owner, its admins, anyone given a role.
  Set<String> _knownIn(Circle c) {
    final m = c.manifest;
    return {
      ...?_seen[c.seed]?.keys,
      ...?_joins[c.seed]?.keys,
      ...?_lastJoin[c.seed]?.keys,
      for (final id in m.adminGrants.keys) if (m.granted(id)) id,
      ...m.roleAssignments.keys,
      if (m.ownerId.isNotEmpty) m.ownerId,
    };
  }

  /// A 'was' heard in [seed]'s circle carrying the whole move statement [m], said by its new identity: taken (Moves),
  /// where the old id means something there, as a bare 'was' is ([_heardWas]). What follows is [foldMoves]'s.
  void _heardMove(String seed, MoveStatement m) {
    final c = bySeed(seed);
    if (c == null || !_knownIn(c).contains(m.o)) return;
    _listenMoves();
    Moves.instance.take(m);
  }

  Future<int> _folding = Future.value(0);

  /// Acts on every move heard (Moves.instance) for an id known in a circle here, whose move isn't contested, once per
  /// circle and old id: the old id folded into the new for names ([sameAs]) and its seen entry copied to the new id (so
  /// the new id's inbox may be handed keys, [mayHaveKey]); then, on a device that is the circle's owner or an admin and
  /// may remove the old id, its roles carried to the new id and the old id banned ([removeMember], a new key boxed to
  /// every inbox but the old id's). A moved admin's grant is asked of the owner ([adminAsks]), never given here. A
  /// contested old id is left alone: nothing is taken from either claimant. How many were finished.
  Future<int> foldMoves() => _folding = _folding.then((_) => _foldMoves()).catchError((_) => 0);

  Future<int> _foldMoves() async {
    final moves = Moves.instance;
    final found = <({String seed, String old, String now})>[];
    for (final c in [...all]) {
      for (final old in _knownIn(c)) {
        if (!moves.retired(old) || moves.contested(old) || _movesDone.contains('${c.seed}|$old')) continue;
        final now = moves.current(old);
        if (now == null || now == old) continue;
        found.add((seed: c.seed, old: old, now: now));
      }
    }
    if (found.isEmpty) return 0;
    // The new id seen wherever the old one was known, with its name, before the old id's rows are folded away.
    for (final f in found) {
      final people = _seen.putIfAbsent(f.seed, () => {});
      final name = people[f.old] ?? '';
      if ((people[f.now] ?? '').isEmpty) people[f.now] = name;
    }
    _app?.keep('circles_seen', jsonEncode(_seen));
    for (final f in found) {
      _takeWas(f.old, f.now);
    }
    var done = 0;
    for (final f in found) {
      if (!await _carryMove(f.seed, f.old, f.now)) continue;
      _movesDone.add('${f.seed}|${f.old}');
      done++;
    }
    if (done > 0) _app?.set('circles_moves_done', jsonEncode([..._movesDone]));
    notifyListeners();
    return done;
  }

  /// What this device does in [seed]'s circle for [old], who started over as [now]; true once there is nothing more
  /// for it to do there, false to look again on the next change (the move of the circle's owner itself, which is the
  /// manifest's to say, `om`; or a change that couldn't be made).
  Future<bool> _carryMove(String seed, String old, String now) async {
    final c = bySeed(seed);
    if (c == null) return true;
    final m = c.manifest;
    final s = signer;
    // The owner's own key: the circle moves only by the new owner's manifest ([_merge]). Looked at again once it has,
    // when the old key is a member here like any other.
    if (old == m.ownerId) return false;
    // Not this device's to do (a member, or an admin facing another admin, whom only the owner removes).
    if (s == null || !m.isSigned || !m.mayRemove(s.id, old)) return true;
    final wasAdmin = m.granted(old);
    final theirs = m.rolesOf(old);
    // Roles that change the circle come with the owner's grant, so are held back with it; the rest are carried.
    final held = [for (final r in theirs) if (r.signs) r.id];
    final carried = [for (final r in theirs) if (!r.signs && can(c, CirclePerm.roles) && mayManageRole(c, r.id)) r.id];
    if (carried.isNotEmpty && (m.roleAssignments[now] ?? const []).isEmpty) {
      await _publish(c, (x) => x.next(extra: x.withRoles(assignments: {for (final e in x.roleAssignments.entries) if (e.key != old) e.key: e.value, now: carried})));
    }
    final have = bySeed(seed) ?? c;
    if (!have.manifest.removed.contains(old) && !await removeMember(have, old)) return false;
    if ((wasAdmin || held.isNotEmpty) && s.id == m.ownerId && !(bySeed(seed)?.manifest.granted(now) ?? false)) {
      final ask = CircleAdminAsk(seed: seed, old: old, now: now, roles: held);
      if (!adminAsks.value.contains(ask)) _setAdminAsks([...adminAsks.value, ask]);
    }
    return true;
  }

  // The owner starting over: a manifest naming a new owner, with the old owner's moves to it (CircleManifest.ownerMoves,
  // `om`). The first valid one seen for a circle is kept; from then on the circle is judged by the new owner (Circle.merged)
  // and nothing the old key signs is taken, at any version. A different one for the same old owner makes the circle
  // contested: it takes no manifest change from anyone until this device's person picks ([chooseOwner]).

  /// Each circle's owner moves taken here, by seed (`circles_owner_moves`).
  final Map<String, _OwnerMoves> _ownerMoves = {};

  /// Whether [seed]'s circle has two new owners claimed and this device's person hasn't picked one: it takes no
  /// manifest change meanwhile.
  bool ownerContested(String seed) => _ownerMoves[seed]?.others.isNotEmpty ?? false;

  /// The owner keys claiming [seed]'s circle while it is contested: the one it went by first, then the others.
  List<String> ownerClaims(String seed) {
    final o = _ownerMoves[seed];
    if (o == null || o.others.isEmpty) return const [];
    return [?bySeed(seed)?.owner, ...o.others.keys];
  }

  /// This device's person, having compared a safety number with the circle's owner, says [ownerKey] is the owner who
  /// really started over: the circle goes by that owner from now on (by the manifest that claimed it, where it wasn't
  /// the one held), and the other claims are turned down. False where no manifest of [ownerKey]'s was heard.
  bool chooseOwner(String seed, String ownerKey) {
    final o = _ownerMoves[seed];
    final c = bySeed(seed);
    if (o == null || c == null || !ownerContested(seed)) return false;
    if (ownerKey != c.owner) {
      final m = CircleManifest.fromJson(o.others[ownerKey]);
      if (m == null || m.owner != ownerKey || !m.trustedFor(ownerKey)) return false;
      final hops = m.ownerMoves(seed, now: DateTime.utc(9999));
      if (hops == null) return false;
      o.refused.add(c.owner);
      o.hops
        ..clear()
        ..addAll(_hopsOf(m));
      _choose(hops);
      o.refused.addAll(o.others.keys.where((k) => k != ownerKey));
      o.others.clear();
      _keepOwnerMoves();
      final next = Circle(seed: seed, owner: ownerKey, manifest: m, mine: c.mine);
      _put(next);
      _toPhone(next);
      unawaited(foldMoves());
      return true;
    }
    _choose(_ownerMoves[seed]!.hops.map((h) => MoveStatement.check(h['mv'], now: DateTime.utc(9999))).nonNulls);
    o.refused.addAll(o.others.keys);
    o.others.clear();
    _keepOwnerMoves();
    _changed();
    return true;
  }

  /// Tells Moves which new id each of [hops]' old ids went to, where it had them contested.
  void _choose(Iterable<MoveStatement> hops) {
    for (final h in hops) {
      if (!Moves.instance.contested(h.o)) continue;
      try {
        Moves.instance.choose(h.o, h.n);
      } catch (_) {}
    }
  }

  /// [m]'s `om` hops as written, oldest first.
  static List<Map<String, Object?>> _hopsOf(CircleManifest m) {
    final om = m.extra[CircleManifest.ownerMoveField];
    final list = om is Map ? [om] : (om is List ? om : const []);
    return [for (final h in list) if (h is Map) h.cast<String, Object?>()];
  }

  void _keepOwnerMoves() => _app?.set('circles_owner_moves', jsonEncode({for (final e in _ownerMoves.entries) e.key: e.value.toJson()}));

  /// [have] with [m] as its manifest where it may be taken: newer and believed (Circle.merged), not while the circle's
  /// owner is contested, and, naming a new owner, the first such seen ([_tookOwner]); one naming yet another new owner
  /// for a key this device has seen move is a competing claim ([_claimSeen]). Every manifest taken into a held circle
  /// comes through here.
  Circle? _merge(Circle have, CircleManifest m) {
    final seed = have.seed;
    if (m.owner != have.owner && m.hasOwnerMove) {
      if (_ownerMoves[seed]?.refused.contains(m.owner) ?? false) return null;
      if (!ownerContested(seed)) {
        final next = have.merged(m);
        if (next != null) return _tookOwner(have, next);
      }
      _claimSeen(have, m);
      return null;
    }
    if (ownerContested(seed)) return null;
    return have.merged(m);
  }

  /// [next], the circle under a new owner whose moves lead from [have]'s: the hops kept, each move taken (Moves), and
  /// the circle frozen where Moves had heard another new id for one of those old ids first. Gives back [next].
  Circle _tookOwner(Circle have, Circle next) {
    final o = _ownerMoves.putIfAbsent(have.seed, _OwnerMoves.new);
    final had = o.path;
    for (final h in _hopsOf(next.manifest)) {
      final m = MoveStatement.check(h['mv'], now: DateTime.utc(9999));
      if (m != null && !had.containsKey(m.oldKeyHex)) o.hops.add(h);
    }
    _listenMoves();
    for (final m in next.manifest.ownerChainFrom(have.owner, have.seed, now: DateTime.utc(9999)) ?? const <MoveStatement>[]) {
      if (Moves.instance.take(m) != MoveTake.contested) continue;
      // Heard of with another new id first (from the relay, a friend): nothing switches silently.
      for (final other in Moves.instance.claims(m.o)) {
        if (other.n != m.n) o.others.putIfAbsent(other.newKeyHex, () => null);
      }
    }
    _keepOwnerMoves();
    unawaited(foldMoves());
    return next;
  }

  /// [m] names an owner this circle didn't go to, by moves from a key it has seen move elsewhere: a competing claim,
  /// kept (the newest manifest of each claimant), which freezes the circle until its person picks ([chooseOwner]).
  void _claimSeen(Circle have, CircleManifest m) {
    final o = _ownerMoves[have.seed];
    if (o == null || m.owner == have.owner || !m.trustedFor(m.owner)) return;
    final hops = m.ownerMoves(have.seed);
    if (hops == null) return;
    final path = o.path;
    if (!hops.any((h) => path.containsKey(h.oldKeyHex) && path[h.oldKeyHex] != h.newKeyHex)) return;
    final had = CircleManifest.fromJson(o.others[m.owner]);
    if (had != null && had.isSigned && !m.follows(had, m.owner)) return;
    o.others[m.owner] = m.toJson();
    _listenMoves();
    for (final h in hops) {
      Moves.instance.take(h);
    }
    _keepOwnerMoves();
    notifyListeners();
  }

  // --- joining and leaving ------------------------------------------------------------------------------------------

  /// Comes into [c]: kept, its room joined (where its manifest comes from, if this one is only what a link said), and
  /// its spaces' chats held. One already here takes [c]'s manifest only where it is newer.
  Circle join(Circle c) {
    _unmarkGone(c.seed);
    // Joined some other way (its link pasted, or on the phone or computer): its invite has been answered.
    if (invites.any((i) => i.seed == c.seed)) _setInvites([for (final i in invites) if (i.seed != c.seed) i]);
    final have = bySeed(c.seed);
    if (have != null) {
      final next = _merge(have, c.manifest);
      if (next != null) _put(next);
      return bySeed(c.seed)!;
    }
    all = [...all, c];
    if (!c.manifest.isSigned) _byLink.add(c.seed);
    _setJoined(c.seed);
    _cameInto(c.seed);
    _changed();
    // A join is said as one (circle-join), so a phone that had it as left takes it back rather than leaving it again
    // on the next sync, as a plain `circle` did.
    if (Sms.paired) unawaited(Sms.instance.voiceSync({'op': 'circle-join', 'c': c.toJson()}).catchError((_) => <String, dynamic>{}));
    return c;
  }

  /// Comes into the circle a link is; null where it is not a circle's link. For a link pasted into the app (+ New ›
  /// Join a circle by link), which is asking to join; one opened from outside the app is [offerLink].
  Circle? joinLink(String link) {
    final c = Circle.fromLink(link);
    if (c == null) return null;
    Analytics.instance.capture(UsageEvent.circleJoined, {'via': 'link'});
    // An invite from a friend may have named another owner: the link is the one to go by.
    final waiting = inviteFor(c.seed);
    return join(waiting != null && waiting.circle.owner == c.owner ? (waiting.circle.merged(c.manifest) ?? waiting.circle) : c);
  }

  /// The first circle's link in [text] (the link alone, or an invite's words with it, as circleInviteWords writes
  /// them); null where there is none.
  static String? linkIn(String? text) {
    if (text == null) return null;
    // With the relay it names, where it names one (lib/invites/link_relay.dart).
    final m = RegExp('https://$linkHostPattern/join/#c\\.[0-9a-f]{64}(?:\\.[A-Za-z0-9_-]*)?(?:\\.0[23][0-9a-f]{64})?${LinkRelay.pattern}').firstMatch(text);
    return m == null || Circle.fromLink(m.group(0)!) == null ? null : m.group(0);
  }

  /// A circle's link opened from outside the app (a tap on satellite.im/join/#c.…, or the link shared to the app): the
  /// circle itself where it is held already, to open; else an invite to it, to Join or put off, as a friend's is. Null
  /// where [link] is not a circle's.
  ({Circle? held, CircleInvite? invite})? offerLink(String link) {
    final c = Circle.fromLink(link);
    if (c == null) return null;
    final held = bySeed(c.seed);
    if (held != null) return (held: held, invite: null);
    return (held: null, invite: offer(c, from: '', link: true));
  }

  /// [c], offered by [from] (a friend's name, or empty for a link): waiting among [invites] until it is joined or
  /// dismissed. One already held only takes the offer's manifest where it is newer, and gives back null.
  ///
  /// Offered again, it comes back to the top as new, Not now or not. Where a link and a friend's invite name different
  /// owners for the same circle, the link is believed: the circle's owner decides whose list of spaces is taken.
  CircleInvite? offer(Circle c, {required String from, bool link = false}) {
    if (bySeed(c.seed) != null) {
      join(c);
      return null;
    }
    final had = inviteFor(c.seed);
    var circle = c;
    var linked = link;
    if (had != null) {
      if (had.link && !link && had.circle.owner != c.owner) {
        // A friend's invite naming another owner than the link did: the link's circle stays.
        circle = had.circle;
        linked = true;
      } else if (had.circle.owner == c.owner) {
        // The same circle: the newer of the two manifests.
        circle = c.merged(had.circle.manifest) ?? had.circle.merged(c.manifest) ?? (c.manifest.isSigned || !had.circle.manifest.isSigned ? c : had.circle);
        linked = link || had.link;
      }
    }
    // A link says nobody: the friend who sent it before stays named.
    final i = CircleInvite(circle, from.isNotEmpty ? from : (had?.from ?? ''), DateTime.now(), link: linked, fresh: true);
    final rest = [for (final x in invites) if (x.seed != c.seed) x];
    _setInvites([i, ...rest.take(_invitesKept - 1)]);
    return i;
  }

  /// Leaves [c]: off this device and its phone or computer. Its link brings it back.
  Future<void> leave(Circle c) async {
    Analytics.instance.capture(UsageEvent.circleLeft);
    _outLater.remove(c.seed)?.cancel();
    _byLink.remove(c.seed);
    _markGone(c.seed);
    all = [for (final x in all) if (x.seed != c.seed) x];
    final room = _rooms.remove(c.seed);
    if (room != null) await room.close();
    // Its keys go with it (GMFB-26).
    unawaited(keys?.forget(c.seed));
    if (Sms.paired) unawaited(Sms.instance.voiceSync({'op': 'circle-forget', 's': c.seed}).catchError((_) => <String, dynamic>{}));
    if (invites.any((i) => i.seed == c.seed)) _setInvites([for (final i in invites) if (i.seed != c.seed) i], tell: false);
    _changed();
  }

  /// Takes an invite up ([seed]'s, or the banner's): the circle joined, even one left before, and given back to open.
  /// Null where there is no such invite.
  Circle? acceptInvite([String? seed]) {
    final i = seed == null ? invite : inviteFor(seed);
    if (i == null) return null;
    Analytics.instance.capture(UsageEvent.circleJoined, {'via': 'invite'});
    _setInvites([for (final x in invites) if (x.seed != i.seed) x], tell: false);
    return join(i.circle);
  }

  /// Not now: [seed]'s invite (or the banner's) put off, kept under Invites in the Circles tab until it is joined or
  /// dismissed.
  void laterInvite([String? seed]) {
    final i = seed == null ? invite : inviteFor(seed);
    if (i == null) return;
    _setInvites([for (final x in invites) x.seed == i.seed ? x.copyWith(later: true, fresh: false) : x]);
  }

  /// Puts [seed]'s invite (or the banner's) away for good: the circle isn't joined. A friend sending it again brings it
  /// back.
  void dismissInvite([String? seed]) {
    final i = seed == null ? invite : inviteFor(seed);
    if (i == null) return;
    _setInvites([for (final x in invites) if (x.seed != i.seed) x]);
  }

  /// [seed]'s invite seen where it waits (its banner pressed, to show the Circles tab): no banner for it any more, but
  /// it is not put off, so its card stays at the top of the tab.
  void seenInvite(String seed) {
    if (inviteFor(seed)?.fresh != true) return;
    _setInvites([for (final x in invites) x.seed == seed ? x.copyWith(fresh: false) : x]);
  }

  /// [seed]'s invite answered elsewhere: the circle joined or left on the paired phone or computer (answerDesk,
  /// fromPhone), so this device shows no card or banner for a circle it already holds or has left (Matt, 2026-11-17:
  /// "Finish the missing pieces that went unfinished"). Before, only Join here cleared it, and the other device kept the
  /// card, and the Circles tab's count, until its next launch.
  void _answered(String seed) {
    if (invites.any((i) => i.seed == seed)) _setInvites([for (final i in invites) if (i.seed != seed) i]);
  }

  /// Puts [next] in place of [invites] and keeps them; [tell] is false where the caller tells listeners itself.
  void _setInvites(List<CircleInvite> next, {bool tell = true}) {
    invites = next;
    _app?.set('circle_invites', jsonEncode([for (final i in invites) i.toJson()]));
    if (tell) notifyListeners();
  }

  /// Notes [seed] as left, newest last, so the paired phone or computer doesn't hand the circle back.
  void _markGone(String seed) {
    relays._forget(seed);
    _gone.remove(seed);
    _gone.add(seed);
    if (_gone.length > _goneKept) _gone.removeRange(0, _gone.length - _goneKept);
    _app?.set('circles_gone', jsonEncode(_gone));
  }

  /// Takes [seed] off those left: the circle was joined again.
  void _unmarkGone(String seed) {
    if (_gone.remove(seed)) _app?.set('circles_gone', jsonEncode(_gone));
  }

  /// Puts [c] in place of the one held with its seed.
  void _put(Circle c) {
    // What changed that the system space tells of: removals, admins made and unmade.
    final was = bySeed(c.seed);
    if (was != null && was.manifest.isSigned && c.manifest.isSigned && !identical(was.manifest, c.manifest)) {
      _note(c.seed, systemNotesBetween(was.manifest, c.manifest, nameOf: (id) => _nameIn(c, id), at: DateTime.now().millisecondsSinceEpoch));
    }
    all = [for (final x in all) x.seed == c.seed ? c : x];
    _rooms[c.seed]?.circle = c;
    _changed();
    // Put out of it by its owner or an admin (banned), or kicked since this device came in: it leaves, and says so once.
    final me = signer?.id;
    final kickedAt = me == null ? null : c.manifest.kicked[me];
    final banned = me != null && c.manifest.isSigned && c.manifest.removed.contains(me);
    // Banned by a manifest heard as a circle joined by its link comes in: the room hands what it kept oldest first, so
    // the manifest letting this identity back may be on its way. Gone only if the newest heard a moment on still says
    // so; told `out` by the owner or an admin, at once (_bannedFrom).
    final room = _rooms[c.seed], inAt = room?.inAt;
    final settling = room != null && _byLink.contains(c.seed) && (inAt == null || DateTime.now().difference(inAt) < outSettles);
    if (banned && (_outLater.containsKey(c.seed) || settling)) {
      _outLater[c.seed] ??= Timer(outSettles, () {
        _outLater.remove(c.seed);
        final now = bySeed(c.seed);
        if (now == null || !now.manifest.isSigned || !now.manifest.removed.contains(me)) return;
        removedFrom.value = now.manifest.name;
        unawaited(leave(now));
      });
    } else if (banned || (me != null && c.manifest.isSigned && kickedAt != null && kickedAt > joinedAt(c.seed))) {
      removedFrom.value = c.manifest.name;
      unawaited(leave(c));
    }
  }

  /// Circles joined by a manifest banning this identity as they came in by link, waiting [outSettles] for a newer one.
  final Map<String, Timer> _outLater = {};

  /// Circles joined here by their link (only the name held at first), by seed.
  final Set<String> _byLink = {};

  /// How long after its room is in a circle joined by its link waits on a manifest banning this identity, for the newer
  /// one the room's history may still hold.
  @visibleForTesting
  static Duration outSettles = const Duration(seconds: 3);

  /// Told by the owner or an admin that this device's identity is banned from [seed]'s circle: it leaves, and says so.
  void _bannedFrom(String seed) {
    final c = bySeed(seed);
    if (c == null) return;
    removedFrom.value = c.manifest.name;
    unawaited(leave(c));
  }

  /// For a test: [c] in place of the one held, as a newer manifest heard in its room puts it.
  @visibleForTesting
  void putForTest(Circle c) => _put(c);

  /// The name of the circle this device was last put out of, for the screens to say so; null after.
  final ValueNotifier<String?> removedFrom = ValueNotifier(null);

  /// Puts [id] out of [c] (Matt, 2026-11-19: "add the ability to remove members from a circle as an admin"), or lets
  /// them back ([back]): the owner or an admin, as [CircleManifest.mayRemove] says. An admin put out stops being one.
  Future<bool> removeMember(Circle c, String id, {bool back = false}) async {
    final s = signer;
    final have = bySeed(c.seed) ?? c;
    if (s == null || (!back && !have.manifest.mayRemove(s.id, id)) || (back && !have.manifest.canSign(s.id))) return false;
    if (!back && have.manifest.granted(id) && !await grantAdmin(have, id, on: false)) return false;
    final ok = await _publish(bySeed(c.seed) ?? have, (m) => m.next(extra: m.withRemoved(id, back: back)));
    // Banned: a new key for the circle, which they are not given (GMFB-26).
    if (ok && !back) await rotateKey(bySeed(c.seed) ?? have);
    return ok;
  }

  /// Kicks [id] out of [c] now: their app leaves it, and they may come back by an invite or the link. Who may kick is
  /// who may remove ([CircleManifest.mayRemove]); an admin kicked stops being one.
  Future<bool> kickMember(Circle c, String id) async {
    final s = signer;
    final have = bySeed(c.seed) ?? c;
    if (s == null || !have.manifest.mayRemove(s.id, id)) return false;
    if (have.manifest.granted(id) && !await grantAdmin(have, id, on: false)) return false;
    final ok = await _publish(bySeed(c.seed) ?? have, (m) => m.next(extra: m.withKicked(id, DateTime.now().millisecondsSinceEpoch)));
    // Kicked: a new key too, given to them again only once they come back openly (mayHaveKey).
    if (ok) await rotateKey(bySeed(c.seed) ?? have);
    return ok;
  }

  /// Makes [c] a new key and hands it, sealed, to every member's device whose inbox this device has heard and who may
  /// have it ([mayHaveKey]); devices not heard ask for it as they come. False where this device may not (not the owner
  /// or an admin) or has no keys.
  Future<bool> rotateKey(Circle c) async {
    final k = keys, s = signer;
    // Not made by any device yet (CircleKeys.makes): taken where a device that makes them hands one over.
    if (k == null || s == null || !CircleKeys.makes) return false;
    final room = _rooms[c.seed];
    final to = [for (final i in room?.inboxes.values ?? const <CircleInbox>[]) if (mayHaveKey(c.seed, i.id)) i];
    final said = await k.rotate(c, s, to);
    if (said == null) return false;
    for (final m in said) {
      room?.sayPlain(m, keep: true);
    }
    // Said in the manifest too, which every device has to have to see the circle's spaces: one that hasn't heard the
    // header in the room (a brand-new device, once the relay's kept `rk` is gone) still knows a key exists that it
    // lacks, and asks, rather than seal under the seed's key (GMFB-26).
    final epoch = k.known(c.seed);
    await _publish(bySeed(c.seed) ?? c, (m) => m.next(extra: {...m.extra, 'ke': epoch}));
    return true;
  }

  /// Whether [id] may be handed [seed]'s circle's key: someone the circle has seen openly (its owner, an admin, this
  /// identity's own devices, or someone seen come in or write: [noteSeen], a join heard), not banned, and not kicked
  /// since they last said they came. Someone who only slipped into the room with its token, unseen (a banned member
  /// under a new key, say), is not: to be given it they must come in as anyone does, which every member is told of.
  bool mayHaveKey(String seed, String id) {
    final c = bySeed(seed);
    if (c == null) return false;
    final m = c.manifest;
    // An id that started over is never handed a key again: whoever copied its device holds its inbox (section 6).
    if (Moves.instance.retired(id)) return false;
    final who = sameAs(id);
    if (m.removed.contains(id) || m.removed.contains(who)) return false;
    final seen = id == signer?.id || m.canSign(id) || m.canSign(who) || [id, who].any((x) => (_seen[seed]?.containsKey(x) ?? false) || (_joins[seed]?.containsKey(x) ?? false) || (_lastJoin[seed]?.containsKey(x) ?? false));
    if (!seen) return false;
    // A paid circle: only who may read it (paidMay).
    if (!paidMay(m, id)) return false;
    final kicked = m.kicked[id] ?? m.kicked[who];
    if (kicked == null) return true;
    final came = _lastJoin[seed]?[who] ?? _lastJoin[seed]?[id] ?? 0;
    return came > kicked;
  }

  /// Whether [id] may read the paid circle [m] is the manifest of (lib/circles/paid_circle.dart): any circle that sells
  /// no access; its owner and admins; anyone the owner let in free ([CircleManifest.comped]); and anyone whose time
  /// bought on the chain covers now, as [PaidAccess] holds it (where it holds nothing yet it asks, and the answer is
  /// no until it comes: the asker asks again).
  bool paidMay(CircleManifest m, String id) {
    final pay = m.pay;
    final who = sameAs(id);
    final free = m.canSign(id) || m.canSign(who) || m.comped.contains(id) || m.comped.contains(who);
    // Terms that aren't the owner's own (or not on the CirclePass here): paid, with no way to pay.
    if (m.payBroken) return free;
    if (pay == null || !pay.sellsAccess) return true;
    if (free) return true;
    return PaidAccess.instance.reads(pay, id) == true || (who != id && PaidAccess.instance.reads(pay, who) == true);
  }

  /// How long a paid circle's newest key must be before a new one is made for time that ran out under it: at most one
  /// a [paidLapseEvery], however many members' time runs out.
  static const paidLapseEvery = Duration(hours: 1);

  /// Whether [c] is paid, this device may give it a new key, and someone whose devices are in its room had time that
  /// ran out after its newest key was made: they hold that key, so a new one is due that they are not given. Asks the
  /// chain of anyone not held, for the next look.
  bool paidLapsed(Circle c) {
    final k = keys, s = signer, room = _rooms[c.seed];
    final m = (bySeed(c.seed) ?? c).manifest, pay = m.pay;
    if (k == null || s == null || room == null || pay == null || !pay.sellsAccess || !m.canSign(s.id)) return false;
    final newest = k.newest(c.seed);
    final made = newest?.at ?? 0;
    final now = PaidAccess.instance.clock();
    if (now - made < paidLapseEvery.inMilliseconds) return false;
    var lapsed = false;
    for (final id in {for (final i in room.inboxes.values) i.id}) {
      if (m.canSign(id) || m.comped.contains(id) || m.comped.contains(sameAs(id))) continue;
      // Asks where nothing is held, or it is old.
      PaidAccess.instance.reads(pay, id);
      final until = PaidAccess.instance.heldUntil(pay, id);
      if (until == null || until == -1) continue;
      if (until * 1000 <= now && until * 1000 > made) lapsed = true;
    }
    return lapsed;
  }

  /// Makes [c] paid on [pay]'s terms, changes them, or makes it free again (null), as its owner or an admin: said in
  /// its manifest, then a new key, handed only to who may read it ([paidMay]). The terms on the chain are set apart,
  /// by the owner's wallet (the screens do it first).
  Future<bool> setPay(Circle c, CirclePay? pay) async {
    final s = signer;
    final have = bySeed(c.seed) ?? c;
    // The owner alone names where payments go (review M-3), and signs the terms with their identity.
    if (s == null || s.id != have.manifest.ownerId) return false;
    final was = have.manifest.pay;
    final signed = pay == null ? null : pay.signedWith(NetCrypto.hex(await s.sign(pay.signedText)));
    final ok = await _publish(have, (m) => m.next(extra: m.withPay(signed)));
    // Newly sold (or sold again): whoever holds the key now, paid or not, is given no new one unless they may.
    if (ok && signed != null && signed.sellsAccess && (was == null || !was.sellsAccess)) await rotateKey(bySeed(c.seed) ?? have);
    return ok;
  }

  /// Lets [id] read the paid circle [c] free, or no longer ([off]); no longer, a new key they are not given.
  Future<bool> setComped(Circle c, String id, {bool off = false}) async {
    final s = signer;
    final have = bySeed(c.seed) ?? c;
    if (s == null || !have.manifest.canSign(s.id)) return false;
    final ok = await _publish(have, (m) => m.next(extra: m.withComped(id, off: off)));
    if (ok && off) await rotateKey(bySeed(c.seed) ?? have);
    return ok;
  }

  /// Asks [c]'s room again for its newest key, at once: after this device paid for it.
  void askKeyAgain(Circle c) => _rooms[c.seed]?.askKeyNow();

  /// Whether [id] is out of [c] for its members list: banned, or kicked and not come back since, by a join heard after
  /// the kick or by being in its room now (Matt, 2026-12-10: "I can't kick members out of the alpha tester circle they
  /// say removed but are never removed"). A kick had left them listed, since everyone once seen stays, and someone who
  /// isn't running to leave (the relay check's users) never went.
  bool isOut(Circle c, String id) {
    final m = (bySeed(c.seed) ?? c).manifest;
    final who = sameAs(id);
    if (m.removed.contains(id) || m.removed.contains(who)) return true;
    final kicked = m.kicked[id] ?? m.kicked[who];
    if (kicked == null) return false;
    final came = _lastJoin[c.seed]?[who] ?? _lastJoin[c.seed]?[id] ?? 0;
    if (came > kicked) return false;
    final here = presentIn(c);
    return !here.contains(id) && !here.contains(who);
  }

  /// For someone kicked who came back: when they came (ms), so they are handed only keys made after; 0 for anyone else.
  int _epochsAfter(String seed, String id) {
    final m = bySeed(seed)?.manifest;
    final who = sameAs(id);
    if (m == null || (m.kicked[id] ?? m.kicked[who]) == null) return 0;
    return _lastJoin[seed]?[who] ?? _lastJoin[seed]?[id] ?? 0;
  }

  /// When each member last said they came into each circle (ms), by seed then id (`circles_last_join`), for
  /// [mayHaveKey]: kept, so someone kicked who came back is still let have the key after a restart (finding 5).
  final Map<String, Map<String, int>> _lastJoin = {};

  /// When this device came into the circle with [seed] (ms since the epoch); 0 where it was before this was kept.
  int joinedAt(String seed) {
    if (_joinTimes.containsKey(seed)) return _joinTimes[seed]!;
    try {
      final j = jsonDecode(_app?.choice('circles_joined', '{}') ?? '{}') as Map;
      return j[seed] is int ? j[seed] as int : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Join times this run, before or without the device's choices to keep them in.
  final Map<String, int> _joinTimes = {};

  /// Notes now as when this device came into [seed] (`circles_joined`): a kick counts only if it is later ([_put]).
  void _setJoined(String seed) {
    _joinTimes[seed] = DateTime.now().millisecondsSinceEpoch;
    final app = _app;
    if (app == null) return;
    Map<String, Object?> j;
    try {
      j = (jsonDecode(app.choice('circles_joined', '{}')) as Map).cast<String, Object?>();
    } catch (_) {
      j = {};
    }
    j[seed] = _joinTimes[seed];
    app.set('circles_joined', jsonEncode(j));
  }

  /// Whether [id] was put out of the circle [space] is in: not heard there (lib/voice/channels.dart).
  bool putOutOf(VoiceChannel space, String id) => circleOf(space)?.manifest.removed.contains(id) ?? false;

  /// Tells listeners something changed (for lib/circles/blends.dart, which is no ChangeNotifier).
  void _tell() => notifyListeners();

  /// The blends kept in step one after another, never two at once (lib/circles/blends.dart).
  Future<void> _blendSync = Future.value();

  /// Kept, handed to Voice, the rooms followed, and told.
  void _changed({bool keep = true}) {
    if (keep) _app?.set('circles', jsonEncode([for (final c in all) c.toJson()]));
    // The install's own hub dialled while there are circles, even one with no spaces yet: its room is how its list comes
    // (a paired computer's key of its own dials its own: Voice.separateKey).
    if (_app != null && !Voice.separateKey) unawaited(Net.instance.want('circles', all.isNotEmpty));
    Voice.instance.setCircled([for (final c in all) ...c.channels]);
    _openRooms();
    // Each blend's key, list and greeting, as the circles now say (lib/circles/blends.dart).
    _blendSync = _blendSync.then((_) => blends._sync()).catchError((_) {});
    // The newest key each circle's manifest names (GMFB-26): a device that hasn't heard it yet knows it lacks it, seals
    // nothing under an older key or the seed's, and asks.
    final k = keys;
    if (k != null) {
      for (final c in all) {
        if (c.manifest.isSigned && k.hint(c.seed, c.manifest.keyEpoch) && k.lacking(c.seed)) unawaited(_rooms[c.seed]?.askKey());
      }
    }
    notifyListeners();
  }

  // --- sharing ------------------------------------------------------------------------------------------------------

  /// Gives [c] to [friends], with its manifest, as a space is given (Voice.share). Gives back those it could not reach.
  Future<List<Buddy>> share(Circle c, List<Buddy> friends) async {
    final me = Me.instance;
    final by = me.shownName.isEmpty ? 'Someone' : me.shownName;
    final missed = <Buddy>[];
    for (final f in friends) {
      final peer = Net.instance.byId(f.id);
      if (peer == null) {
        missed.add(f);
        continue;
      }
      try {
        final d = await Net.instance.send(peer, Envelope(kind: 'voice', body: inviteBody(c, by)));
        if (!d.sent) missed.add(f);
      } catch (_) {
        missed.add(f);
      }
    }
    return missed;
  }

  /// What an invite into [c] says: its seed, owner, name and manifest, and who sent it.
  static Map<String, Object?> inviteBody(Circle c, String by) => {'t': 'circle', 's': c.seed, 'o': c.owner, 'n': c.name, 'm': c.manifest.toJson(), 'by': by};

  /// The circle an invite's [body] gives; null where it is not one. Its manifest is taken where it checks out, else
  /// just its name until the real one comes from the circle's room.
  static Circle? fromInvite(Map<String, Object?> body) {
    if (body['t'] != 'circle' || body['s'] is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(body['s'] as String)) return null;
    final seed = body['s'] as String;
    final owner = body['o'] is String && RegExp(r'^0[23][0-9a-f]{64}$').hasMatch(body['o'] as String) ? body['o'] as String : '';
    final m = CircleManifest.fromJson(body['m']);
    final name = body['n'] is String && (body['n'] as String).trim().isNotEmpty ? (body['n'] as String).trim() : (m?.name ?? 'Circle');
    return Circle(seed: seed, owner: owner, manifest: m != null && m.trustedFor(owner) ? m : CircleManifest.placeholder(owner: owner, name: name, hue: hueOfSeed(seed)));
  }

  /// An envelope from the network: a friend's circle invite is put among [invites]; anything else is passed over.
  void _received(Received r) {
    // A friend's invite into a blend (lib/circles/blends.dart).
    blends._received(r);
    if (r.envelope.kind != 'voice' || r.envelope.body['t'] != 'circle') return;
    // Only from a friend.
    if (Buddies.instance.byId(r.peer.id)?.state != 'yes') return;
    final c = fromInvite(r.envelope.body.cast<String, Object?>());
    if (c == null) return;
    final from = Buddies.instance.byId(r.peer.id)?.shown ?? '${r.envelope.body['by'] ?? 'A friend'}';
    // Waits, said on screen with Join and Not now, rather than joined at once: the circle's room is not entered (where
    // its members would see this device) until the person says so, and a circle left before is not brought back by a
    // friend sending it again. One already held takes the invite's manifest where it is newer.
    offer(c, from: from);
  }

  // --- the phone and its computer, in step ---------------------------------------------------------------------------

  /// On the phone: what goes to a paired computer with its spaces (Voice.answerDesk's list).
  Map<String, Object?> forDesk() => {'circles': [for (final c in all) c.toJson()], 'circles_gone': _gone};

  /// On the phone: a circle a computer made or changed ([what] `op: circle`, `c`), or left (`op: circle-forget`, `s`).
  Future<Object?> answerDesk(Map<String, Object?> what) async {
    if (what['op'] == 'circle-forget') {
      final c = what['s'] is String ? bySeed(what['s'] as String) : null;
      if (c != null) {
        await leave(c);
      } else if (what['s'] is String) {
        _markGone(what['s'] as String);
        _answered(what['s'] as String);
      }
      return {'ok': true};
    }
    final c = Circle.fromJson(what['c']);
    if (c == null) return {'ok': false};
    // Joined on the computer: a circle left before is taken back here too.
    if (what['op'] == 'circle-join') _unmarkGone(c.seed);
    if (removed(c.seed)) return {'ok': false, 'gone': true};
    final have = bySeed(c.seed);
    // Joined (or held) on the computer: its invite here is answered too, card and banner.
    _answered(c.seed);
    if (have == null) {
      all = [...all, c.copyWith(mine: true)];
      _changed();
    } else {
      final next = _merge(have, c.manifest);
      if (next != null) _put(next);
    }
    return {'ok': true};
  }

  /// On a computer: the phone's circles, from its answer to Voice.syncNow. Each takes the newer manifest, the phone's or
  /// this one's; one the phone left is left here; one made here goes to the phone.
  void fromPhone(Map<String, dynamic> got) {
    if (got['circles'] is! List) return;
    var changed = false;
    for (final s in (got['circles_gone'] as List? ?? const []).whereType<String>()) {
      if (!removed(s)) {
        _markGone(s);
        changed = true;
      }
      _answered(s);
      final c = bySeed(s);
      if (c != null) {
        all = [for (final x in all) if (x.seed != s) x];
        unawaited(_rooms.remove(s)?.close());
        changed = true;
      }
    }
    final phone = <String>{};
    for (final j in got['circles'] as List) {
      final c = Circle.fromJson(j);
      if (c == null) continue;
      phone.add(c.seed);
      // The phone holds it and hasn't it as left: it is the one to go by, so a mark of leaving here (a circle left
      // here, then joined again on the phone) gives way, rather than telling the phone to leave it again.
      if (removed(c.seed)) {
        _unmarkGone(c.seed);
        changed = true;
      }
      final have = bySeed(c.seed);
      _answered(c.seed);
      if (have == null) {
        all = [...all, c];
        changed = true;
      } else {
        final next = _merge(have, c.manifest);
        if (next != null) {
          all = [for (final x in all) x.seed == c.seed ? next : x];
          _rooms[c.seed]?.circle = next;
          changed = true;
        } else if (have.manifest.version > c.manifest.version) {
          _toPhone(have);
        }
      }
    }
    for (final c in all) {
      if (!phone.contains(c.seed)) _toPhone(c);
    }
    // Only when something did change: every sync (8 s) rewrote every circle and rebuilt every list that shows one.
    if (changed) _changed();
  }

  /// The circles another device of this account is in and this one is not, taken in from the account's kept copy
  /// (lib/account/account.dart takeIn; Matt, 2026-11-25: "all my devices have different sidebars"). A device learned
  /// the account's circles once, as it signed in, so one joined on another device afterwards never came here. Held as
  /// a circle the phone told a computer of is ([answerDesk]): nothing is said in it of anyone joining. One left on this
  /// device stays left, and one held here takes the newer of the two pages. How many were taken in.
  int fromAccount(List<Object?> circles) {
    var taken = 0, changed = false;
    for (final j in circles) {
      final c = Circle.fromJson(j);
      if (c == null || removed(c.seed)) continue;
      final have = bySeed(c.seed);
      if (have == null) {
        _answered(c.seed);
        all = [...all, c];
        taken++;
        changed = true;
      } else {
        final next = _merge(have, c.manifest);
        if (next != null) {
          all = [for (final x in all) x.seed == c.seed ? next : x];
          _rooms[c.seed]?.circle = next;
          changed = true;
        }
      }
    }
    if (changed) _changed();
    return taken;
  }

  /// On a computer: [c] to the phone, to keep too.
  void _toPhone(Circle c) {
    if (!Sms.paired) return;
    unawaited(Sms.instance.voiceSync({'op': 'circle', 'c': c.toJson()}).catchError((_) => <String, dynamic>{}));
  }

  // --- the rooms ----------------------------------------------------------------------------------------------------

  /// The relay came or went (Voice's route): each circle's room joined on the new one.
  void _follow() {
    final route = Voice.instance.route;
    if (identical(route, _route)) return;
    _route = route;
    for (final r in _rooms.values) {
      unawaited(r.close());
    }
    _rooms.clear();
    _openRooms();
    // What a paired computer made under a key of its own, given to the identity it speaks as now.
    if (route != null) unawaited(Voice.instance.carryOver());
  }

  /// Opens a room on the relay for each circle that has none, and closes the rooms of circles no longer held.
  void _openRooms() {
    // A circle no longer here: its room left.
    for (final seed in [..._rooms.keys]) {
      if (bySeed(seed) == null) unawaited(_rooms.remove(seed)!.close());
    }
    final route = _route;
    if (route == null) return;
    for (final c in all) {
      if (_rooms.containsKey(c.seed)) continue;
      final room = _rooms[c.seed] = CircleRoom(
        circle: c,
        route: route,
        onManifest: _heard,
        onWas: (old, now) => _heardWas(c.seed, old, now),
        onMove: (m) => _heardMove(c.seed, m),
        onJoined: (from, name, at) => _heardJoined(c.seed, from, name, at),
        keys: keys,
        signerOf: () => signer,
        mayHaveKey: (id) => mayHaveKey(c.seed, id),
        onOut: () => _bannedFrom(c.seed),
        onSplit: () => unawaited(rotateKey(bySeed(c.seed) ?? c)),
        epochsAfter: (id) => _epochsAfter(c.seed, id),
        onRelay: (from, m) => relays._heardIn(bySeed(c.seed) ?? c, from, m),
        onAsked: (from) => relays._asked(bySeed(c.seed) ?? c, _rooms[c.seed]!, from),
      );
      unawaited(room.open().then((_) => relays.renew()).catchError((_) => 0));
      if (_announce.contains(c.seed)) unawaited(_sayJoined(room));
    }
  }

  // --- who joins ----------------------------------------------------------------------------------------------------

  /// When this device came into each circle (ms), by seed (`circles_joined_at`): only those who join after it are told
  /// of, not everyone who came before, whose joins the hub hands over with what it kept.
  final Map<String, int> _joinedAt = {};

  /// Who has been told of as joining each circle, by seed, then id, with when (`circles_joins`): each once, however
  /// often the hub hands the join over again, and whichever of their devices said it.
  final Map<String, Map<String, int>> _joins = {};
  static const _joinsKept = 400;

  /// Circles this device came into and has not yet said so in (`circles_announce`): said as soon as its room is in.
  final Set<String> _announce = {};

  /// A join is told of only this long after it was said: one kept by the hub while this device was away for longer is
  /// old news, taken in quietly.
  static const joinNews = Duration(days: 3);

  /// Someone new in one of this device's circles (Matt, 2026-11-19: "add join notifications for memebers in circles"):
  /// the notification on a phone, a toast in the app (lib/main.dart, lib/ui/shell.dart).
  final StreamController<CircleJoin> _joined = StreamController.broadcast();
  Stream<CircleJoin> get joined => _joined.stream;

  /// Who has joined [c] since this device was in it, with when (ms), newest last.
  Map<String, int> joinsIn(Circle c) => Map.unmodifiable(_joins[c.seed] ?? const <String, int>{});

  /// Notes when this device came into [seed], and that it has still to say so in the circle's room ([_sayJoined]).
  void _cameInto(String seed) {
    _joinedAt[seed] = DateTime.now().millisecondsSinceEpoch;
    _announce.add(seed);
    _app?.set('circles_joined_at', jsonEncode(_joinedAt));
    _app?.set('circles_announce', jsonEncode([..._announce]));
  }

  /// Says in [room] that this device's person has come in, kept by the hub for whoever is away; once.
  Future<void> _sayJoined(CircleRoom room) async {
    if (!await room.joined.timeout(const Duration(seconds: 30), onTimeout: () => false)) return;
    final seed = room.circle.seed;
    if (!_announce.remove(seed)) return;
    final name = _nameOverride ?? Voice.instance.myName;
    room.sayJoined(name, _joinedAt[seed] ?? DateTime.now().millisecondsSinceEpoch);
    _app?.set('circles_announce', jsonEncode([..._announce]));
  }

  /// [from] said they joined [seed]'s circle as [name] at [at] (ms).
  void _heardJoined(String seed, String from, String name, int at) {
    final c = bySeed(seed);
    if (c == null) return;
    final id = sameAs(from);
    final last = _lastJoin.putIfAbsent(seed, () => {});
    if (at > (last[id] ?? 0)) {
      last[id] = at;
      // The one who came longest ago goes first (B10), not the first written.
      while (last.length > _joinsKept) {
        last.remove(last.entries.reduce((a, b) => b.value < a.value ? b : a).key);
      }
      _app?.keep('circles_last_join', jsonEncode(_lastJoin));
    }
    final mine = {Voice.instance.me, if (signer != null) signer!.id};
    if (mine.contains(from) || mine.contains(id) || c.manifest.removed.contains(id) || c.manifest.removed.contains(from)) return;
    final heard = _joins.putIfAbsent(seed, () => {});
    final clean = bareName(name);
    if (clean.isNotEmpty) noteSeen(c, {id: clean});
    if (heard.containsKey(id)) return;
    _note(seed, [CircleSystemNote(kind: SystemNoteKind.joined, id: id, name: clean, at: at)]);
    heard[id] = at;
    while (heard.length > _joinsKept) {
      heard.remove(heard.keys.first);
    }
    _app?.set('circles_joins', jsonEncode(_joins));
    final now = DateTime.now().millisecondsSinceEpoch;
    // Before this device came in, or long ago: taken in, not told of. The circle's owner never joins it.
    if (at <= (_joinedAt[seed] ?? now) || now - at > joinNews.inMilliseconds || id == c.manifest.ownerId) return;
    notifyListeners();
    _joined.add(CircleJoin(c, id, clean));
  }

  /// For a test: [from] heard joining [c] as [name] at [at].
  @visibleForTesting
  void heardJoined(Circle c, String from, String name, int at) => _heardJoined(c.seed, from, name, at);

  /// A newer manifest heard in a circle's room.
  void _heard(Circle c, CircleManifest m) {
    final have = bySeed(c.seed);
    final next = have == null ? null : _merge(have, m);
    if (next == null) return;
    _put(next);
    _toPhone(next);
  }

  /// For a test: [c]'s room, where it is open.
  @visibleForTesting
  CircleRoom? roomOf(Circle c) => _rooms[c.seed];

  /// For a test: everything forgotten.
  @visibleForTesting
  Future<void> clear() async {
    // Forgotten at once, before the rooms close: a test that does not wait for this (or the next test's first frame)
    // must not find the last one's circles and invites still there.
    final rooms = [..._rooms.values];
    _rooms.clear();
    all = [];
    _gone.clear();
    invites = [];
    _joinedAt.clear();
    _joins.clear();
    _lastJoin.clear();
    _announce.clear();
    for (final t in _outLater.values) {
      t.cancel();
    }
    _outLater.clear();
    _byLink.clear();
    _notes.clear();
    _movesDone.clear();
    _ownerMoves.clear();
    adminAsks.value = const [];
    blends._clear();
    relays._clear();
    Voice.instance.setCircled(const []);
    notifyListeners();
    for (final r in rooms) {
      await r.close();
    }
  }
}

/// A circle's own room on the hub, where its manifest goes round: sealed with the circle's key, so the hub carries it
/// without reading it.
///
/// - Coming in, a device says the version it has (`sync?`); each device with a newer one answers, the lowest id first
///   and the rest a moment later, unless they hear it answered meanwhile (every member hears what is said to one).
/// - A change is said to everyone (`circle`).
/// - What is heard is checked by [Circle.merged] before it is taken ([onManifest]).
/// - The circle's key (GMFB-26, circle_keys.dart): each device says its inbox (`ik`, kept by the hub), a new key goes
///   round in boxes for those inboxes (`rk`, `kb`), and a device without the newest asks for it (`k?`), answered by
///   one that has it as `sync?` is. These four are sealed with the seed's key, since they are what a device without the
///   newest key must read; everything else is sealed with the newest key held ([CircleKeys.seal]).
class CircleRoom {
  CircleRoom({required this.circle, required this.route, required this.onManifest, this.onWas, this.onMove, this.onJoined, this.keys, this.signerOf, this.mayHaveKey, this.onOut, this.onSplit, this.epochsAfter, this.onRelay, this.onAsked});

  /// Told a circle relay's offer, grant or withdraw (lib/circles/circle_relays.dart), or such records said again.
  final void Function(String from, Map<String, dynamic> m)? onRelay;

  /// Told someone came in and asked for what they lack (`sync?`), so what this device holds of the circle's relays may
  /// be said to them.
  final void Function(String from)? onAsked;

  /// For an id: only keys whose header was made after this (ms) may be handed to them (someone kicked who came back:
  /// when they came); 0 for any.
  final int Function(String id)? epochsAfter;

  /// Told that two admins changed the circle's key at once (two believed headers for its newest epoch): the owner or
  /// an admin changes it again (review finding 7).
  final void Function()? onSplit;

  /// What this device would have said and couldn't, for want of the circle's newest key: said once it comes (finding 3).
  final List<({Map<String, Object?> what, bool keep})> _waiting = [];

  /// The most kept waiting: past it the oldest goes.
  static const mostWaiting = 100;

  /// Packets heard under a key this device lacks: opened again once it comes (finding 4). The newest [mostUnread].
  final List<({String from, Uint8List bytes})> _unread = [];
  static const mostUnread = 200;

  /// Whether this device is waiting for the circle's newest key before it can say anything here.
  final ValueNotifier<bool> waitingForKey = ValueNotifier(false);

  /// When each id last asked for the key (`k?`): answered at most every ten seconds (finding 10).
  final Map<String, DateTime> _askedBy = {};

  /// What each `id:device` not yet heard joining asked for the key with (`k?`, as it came): asked again on its `joined`.
  final Map<String, Uint8List> _askedUnseen = {};

  /// The most inboxes kept for one id (finding 10).
  static const mostInboxes = 8;

  /// Told the owner or an admin said this device's identity is banned (`out`): what it is sent where it asks for the
  /// circle while banned, since the manifest that says so is sealed under a key it no longer gets.
  final void Function()? onOut;

  /// What the owner or an admin signs to tell [id] they are banned from [seed]'s circle, at [at] (ms).
  static List<int> outMessage(String seed, String id, int at) => utf8.encode('ghost-circle out v1|$seed|$id|$at');

  /// When each banned id was last told so here: at most once a minute each.
  final Map<String, DateTime> _toldOut = {};

  /// This device's circle keys; none (a test from before) seals everything with the seed's key, as before.
  final CircleKeys? keys;

  /// This device's identity, which signs its inbox: asked for each time, since it may come after the room is made.
  final NetSigner? Function()? signerOf;
  NetSigner? get signer => signerOf?.call();

  /// Whether [id] may be handed the circle's key: not banned, not kicked since they last came in.
  final bool Function(String id)? mayHaveKey;

  /// The inboxes heard in the room, by `id:device`: who a new key is sealed to.
  final Map<String, CircleInbox> inboxes = {};

  /// When this device last asked for the key, and the newest epoch it knew of then ([_askKey]).
  DateTime? _askedKey;
  int _askedFor = 0;

  /// The circle as it stands here: changed by its manager as its manifest changes.
  Circle circle;
  final VoiceRoute route;
  final void Function(Circle circle, CircleManifest manifest) onManifest;

  /// Told an id that was someone else's before they spoke as their identity, and theirs now (`was`).
  final void Function(String old, String now)? onWas;

  /// Told a whole move statement said with a `was` by the identity it moved to (docs/COMPROMISE_RECOVERY.md, section 6).
  final void Function(MoveStatement move)? onMove;

  /// Told someone said they joined the circle: their id (stamped by the relay), the name they gave, and when (ms).
  final void Function(String from, String name, int at)? onJoined;

  final Completer<bool> _in = Completer();

  /// When this device last got into the room (null: not yet): what the room kept comes just after.
  DateTime? inAt;

  /// True once this device is in the room (what is said goes nowhere before); false if it is closed first.
  Future<bool> get joined => _in.future;

  /// Who else is in the room now, by id.
  final Set<String> present = {};
  final List<StreamSubscription<Object?>> _subs = [];

  /// Answers to a `sync?` waiting their turn to be said, by who asked.
  final Map<String, Timer> _answering = {};
  bool opened = false;

  /// Out of the room (the relay dropped it, or the join failed) until the relay says who is there again.
  bool _dropped = false;

  String get me => route.me;

  /// How long each device after the first waits before answering, so one answer usually does.
  static const step = Duration(milliseconds: 250);

  /// Joins the room on the relay and asks for a newer manifest. Where the relay can't be reached, [_event] finishes
  /// the join when it says who is there.
  Future<void> open() async {
    if (opened) return;
    opened = true;
    final k = keys;
    if (k != null) _subs.add(k.taken.where((seed) => seed == circle.seed).listen((_) => _keyCame()));
    final room = circle.room;
    _subs.add(route.packets.where((p) => p.room == room).listen((p) => _heard(p.from, p.bytes)));
    _subs.add(route.events.where((e) => e.room == room).listen(_event));
    final List<String> there;
    try {
      there = await route.join(room, circle.token);
    } catch (_) {
      // Not in yet: in as soon as the relay server answers, when [_event] hears who is here.
      _dropped = true;
      return;
    }
    present.addAll(there);
    if (!_in.isCompleted) _in.complete(true);
    inAt = DateTime.now();
    _ask();
    unawaited(_keysOnComing());
  }

  /// In the room: this device's inbox said (kept, for whoever changes the key while it is away), and the newest key
  /// asked for where a newer one is known than this device holds.
  Future<void> _keysOnComing() async {
    final k = keys, s = signer;
    if (k == null || s == null || s.id != me) return;
    try {
      // Kept by the relay once a day at most (its room keeps 300 packets); live otherwise, for whoever is here.
      final keep = k.keepInboxNow(circle.seed);
      _sayPlain(await k.inboxSaid(circle.seed, s), keep: keep);
      if (keep) k.keptInbox(circle.seed);
      if (k.lacking(circle.seed)) await _askKey();
    } catch (_) {}
  }

  /// Asks for the newest key: a space of this circle heard something it couldn't open.
  Future<void> askKey() => _askKey();

  /// Says this device's inbox again: it made a new one (CircleKeys.renewInbox).
  Future<void> sayInbox() => _keysOnComing();

  /// A key came: what waited goes, and what couldn't be read is read.
  void _keyCame() {
    final k = keys;
    if (k == null || k.lacking(circle.seed)) return;
    final said = [..._waiting];
    _waiting.clear();
    waitingForKey.value = false;
    for (final w in said) {
      _say(w.what, keep: w.keep);
    }
    final unread = [..._unread];
    _unread.clear();
    for (final u in unread) {
      _heard(u.from, u.bytes);
    }
    // Those who asked while this device was behind too, and haven't been answered since.
    // Answered as any asking is: staggered by id, dropped where someone else's answer is heard first (B10).
    final asked = [..._askedOf.values];
    _askedOf.clear();
    for (final a in asked) {
      if (!(mayHaveKey?.call(a.inbox.id) ?? !circle.manifest.removed.contains(a.inbox.id))) continue;
      final ids = [me, ...present.where((id) => id != a.inbox.id && id != me)]..sort();
      final name = 'k:${a.inbox.id}:${a.inbox.device}';
      _answering.remove(name)?.cancel();
      _answering[name] = Timer(step * ids.indexOf(me).clamp(0, 12) + Duration(milliseconds: _random.nextInt(200)), () {
        _answering.remove(name);
        for (final m in k.handOnSince(circle, a.inbox, a.since, after: a.after)) {
          _sayPlain(m);
        }
      });
    }
  }

  final _random = math.Random();

  /// Tells [from], who holds epoch [theirs] of the key, the newest header held where it is newer and they may have the
  /// key, so they know to ask. As the manifest is answered: the lowest id here first, the rest a step later unless they
  /// hear the header said meanwhile (some here may hold no key: an old build, a listener).
  void _hint(String from, int theirs) {
    final held = keys?.current(circle.seed);
    if (held == null || theirs >= held.epoch || !(mayHaveKey?.call(from) ?? !circle.manifest.removed.contains(from))) return;
    final ids = [me, ...present.where((id) => id != from && id != me)]..sort();
    _answering.remove('h:${held.epoch}')?.cancel();
    _answering['h:${held.epoch}'] = Timer(step * ids.indexOf(me).clamp(0, 12), () {
      _answering.remove('h:${held.epoch}');
      _sayPlain({'t': 'kb', 'h': held.toJson(), 'x': const []});
    });
  }

  /// Who asked for the key while this device lacked it too, by `id:device`, with the newest epoch they held.
  final Map<String, ({CircleInbox inbox, int since, int after})> _askedOf = {};

  /// Asks for the circle's newest key, with this device's inbox; at most every half a minute.
  /// Asks for the newest key now, whenever it was last asked: this device just paid for the circle.
  void askKeyNow() {
    _askedKey = null;
    unawaited(_askKey());
  }

  Future<void> _askKey() async {
    final k = keys, s = signer;
    if (k == null || s == null || s.id != me) return;
    final now = DateTime.now();
    // At most every half minute for the same newest epoch; at once for a newer one.
    final want = k.known(circle.seed);
    if (_askedKey != null && want <= _askedFor && now.difference(_askedKey!) < const Duration(seconds: 30)) return;
    _askedKey = now;
    _askedFor = want;
    try {
      _sayPlain({'t': 'k?', 'ke': k.current(circle.seed)?.epoch ?? 0, 'ik': await k.inboxSaid(circle.seed, s)});
    } catch (_) {}
  }

  /// Leaves the room and drops every answer waiting to be said; [joined] says false if it never got in.
  Future<void> close() async {
    if (!opened) return;
    opened = false;
    if (!_in.isCompleted) _in.complete(false);
    route.leave(circle.room);
    for (final t in _answering.values) {
      t.cancel();
    }
    _answering.clear();
    final subs = [..._subs];
    _subs.clear();
    for (final s in subs) {
      await s.cancel();
    }
    present.clear();
  }

  /// Says [m] to everyone in the room.
  /// Sealed with the seed's key (second review, B5): a device behind on the circle's key must still hear the circle
  /// change and be told it was put out, and say it came, or it waits on a key nobody will give it.
  void say(CircleManifest m) => _sayPlain({'t': 'circle', 'm': m.toJson()}, keep: true);

  /// Asks for a newer manifest, saying which of the circle's key epochs this device holds (`ke`, GMFB-26).
  /// With the owner key it goes by (`o`), so a device holding the manifest of an owner who started over answers one
  /// still under the old owner, however high the old owner numbered theirs.
  void _ask() => _sayPlain({'t': 'sync?', 'v': circle.manifest.version, 'gv': circle.manifest.grantsVersion, 'o': circle.owner, if (keys != null) 'ke': keys!.current(circle.seed)?.epoch ?? 0});

  /// Whether this device's manifest is newer than one at [gv] and [v], as CircleManifest.follows orders them: the admin
  /// list's generation first (a new admin list numbers its versions again from 1), then the version.
  bool _newerThan(int gv, int v) {
    final m = circle.manifest;
    return m.grantsVersion != gv ? m.grantsVersion > gv : m.version > v;
  }

  /// What an old key signs to say its id is [now]'s in [seed]'s circle ([sayWas]).
  static List<int> wasMessage(String seed, String now) => utf8.encode('ghost-circle was|$seed|$now');

  /// Says that [oldKey]'s id is this device's identity's now, with [sig] by [oldKey] ([wasMessage]): kept by the hub,
  /// so whoever comes in later folds the two together too.
  void sayWas(Uint8List oldKey, Uint8List sig) => _say({'t': 'was', 'k': NetCrypto.hex(oldKey), 'sig': NetCrypto.hex(sig)}, keep: true);

  /// Says that this device's identity is the one [move] moved an old identity to: a `was` carrying the whole statement
  /// (`mv`), and, where [sig] is given (the old key over [wasMessage]), its old/new pair as builds that know only `was`
  /// read it (docs/COMPROMISE_RECOVERY.md, section 9). Kept by the hub.
  void sayMove(MoveStatement move, {Uint8List? sig}) => _say({'t': 'was', 'mv': move.toJson(), if (sig != null) 'k': NetCrypto.hex(move.ok), if (sig != null) 'sig': NetCrypto.hex(sig)}, keep: true);

  /// Says this device's person came into the circle as [name] at [at] (ms): kept by the hub, so whoever is away is told
  /// when they are back.
  void sayJoined(String name, int at) => _sayPlain({'t': 'joined', 'n': name, 'at': at}, keep: true);

  /// [keep]: a change to the circle is kept by the hub for whoever comes in later. Sealed with the newest key held.
  void _say(Map<String, Object?> what, {bool keep = false}) {
    final clear = utf8.encode(jsonEncode(what));
    final k = keys;
    if (k == null) return _send(NetCrypto.seal(circle.key, clear), keep: keep);
    final sealed = k.seal(circle.seed, circle.key, 'circle', clear);
    if (sealed == null) {
      // A newer key is known than this device holds: kept until it comes, never sealed under the older one.
      _waiting.add((what: what, keep: keep));
      if (_waiting.length > mostWaiting) _waiting.removeAt(0);
      waitingForKey.value = true;
      unawaited(_askKey());
      return;
    }
    _send(sealed, keep: keep);
  }

  /// What the room says under the seed's key alone ([sayPlain]), so is taken from it after a change too.
  static const _plainKinds = {'ik', 'rk', 'kb', 'k?', 'sync?', 'circle', 'joined', 'out', ..._relayKinds};

  /// A circle relay's words (lib/circles/circle_relays.dart): each signed, so said under the seed's key, for a member
  /// who came in after the circle's key changed must read the grants still standing.
  static const _relayKinds = {'relay-offer', 'relay-grant', 'relay-withdraw', 'relays'};

  /// Says a circle relay's offer, grant or withdraw (or such records again, to someone who asked), kept by the hub for
  /// members who are away.
  void sayRelay(Map<String, Object?> what, {bool keep = true}) => _sayPlain(what, keep: keep);

  /// Says [what], sealed with the seed's key alone: what a device without the newest key must read (an inbox, a new key
  /// in boxes, asking for it).
  void sayPlain(Map<String, Object?> what, {bool keep = false}) => _sayPlain(what, keep: keep);

  void _sayPlain(Map<String, Object?> what, {bool keep = false}) => _send(NetCrypto.seal(circle.key, utf8.encode(jsonEncode(what))), keep: keep);

  /// Sends what is already sealed to the circle's room; with [keep], for the hub to hold for members who are away.
  void _send(Uint8List sealed, {bool keep = false}) {
    if (!opened) return;
    try {
      final r = route;
      if (keep && r is HubVoiceRoute) {
        r.sendKept(circle.room, sealed);
      } else {
        r.send(circle.room, sealed);
      }
    } catch (_) {}
  }

  /// Keeps [i] among the inboxes, at most [mostInboxes] for one id (the oldest go).
  void _keepInbox(CircleInbox i) {
    final name = '${i.id}:${i.device}';
    inboxes.remove(name);
    inboxes[name] = i;
    final theirs = [for (final e in inboxes.entries) if (e.value.id == i.id) e.key];
    for (final n in theirs.take((theirs.length - mostInboxes).clamp(0, theirs.length))) {
      inboxes.remove(n);
    }
  }

  void _event(RoomEvent e) {
    if (e.closed) {
      _dropped = true;
      present.clear();
    } else if (e.members != null && _dropped) {
      // Back in after the relay dropped: whatever changed meanwhile.
      _dropped = false;
      present
        ..clear()
        ..addAll(e.members!);
      if (!_in.isCompleted) _in.complete(true);
      inAt = DateTime.now();
      _ask();
      unawaited(_keysOnComing());
    } else if (e.came != null) {
      present.add(e.came!);
      // Holding only what a link said (nobody here when it came in, and nothing kept): asked again of whoever comes,
      // since their own `sync?` is one this device can't answer.
      if (!circle.manifest.isSigned) _ask();
    } else if (e.went != null) {
      present.remove(e.went);
      _answering.remove(e.went)?.cancel();
    }
  }

  /// Opens what [from] said with the circle's key and acts on its kind: `sync?`, `circle`, `joined` or `was`.
  void _heard(String from, Uint8List bytes) {
    final o = keys?.open(circle.seed, circle.key, 'circle', bytes) ?? (clear: NetCrypto.open(circle.key, bytes), unknown: false, stale: false);
    final clear = o.clear;
    if (clear == null) {
      // Sealed under a key this device hasn't got: kept, to be read once it comes, and asked for.
      if (o.unknown) {
        _unread.add((from: from, bytes: bytes));
        if (_unread.length > mostUnread) _unread.removeAt(0);
        unawaited(_askKey());
      }
      return;
    }
    Map<String, dynamic> m;
    try {
      m = (jsonDecode(utf8.decode(clear)) as Map).cast<String, dynamic>();
    } catch (_) {
      return;
    }
    // Under a key older than the newest known, past the moments after the change (CircleKeys.stale): only what the room
    // keeps under the seed's key on purpose is taken, for a device without the newest key must read it, and each is
    // signed or says nothing secret (a manifest, an inbox, boxes, asking, a join). What the newest key covers (`was`)
    // may be from someone put out, who holds the seed and every key before (GMFB-26).
    if (o.stale && !_plainKinds.contains(m['t'])) return;
    switch (m['t']) {
      case 'out':
        // Banned, as the owner or an admin says, in the last ten minutes. Only with circle keys on (with them off the
        // manifest says it, as before).
        final k = m['k'], sig = m['sig'], at = m['at'];
        if (keys == null || m['to'] != me || k is! String || sig is! String || at is! int || (DateTime.now().millisecondsSinceEpoch - at).abs() > const Duration(minutes: 10).inMilliseconds) return;
        try {
          final key = NetCrypto.unhex(k);
          if (NetCrypto.idOf(key) == from && circle.manifest.canSign(from) && NetCrypto.verify(key, outMessage(circle.seed, me, at), NetCrypto.unhex(sig))) onOut?.call();
        } catch (_) {}
      case 'ik':
        if (keys == null) return;
        final i = CircleKeys.inboxOf(circle.seed, from, m);
        if (i != null) _keepInbox(i);
      case 'rk' || 'kb':
        final k = keys;
        if (k == null) return;
        // Boxes for others answer their asking, and a header said tells whoever asked of it: not said again here. Only
        // on the word of someone who may hold the key, so nobody else can hush the answers.
        final fromHolder = mayHaveKey?.call(from) ?? !circle.manifest.removed.contains(from);
        for (final b in (fromHolder && m['x'] is List ? m['x'] as List : const [])) {
          if (b is Map) {
            _answering.remove('k:${b['i']}:${b['d']}')?.cancel();
            // Answered with the newest key: no need to answer them later.
            final e = m['h'] is Map ? (m['h'] as Map)['e'] : null;
            if (e is int && e >= (k.newest(circle.seed)?.epoch ?? 0)) _askedOf.remove('${b['i']}:${b['d']}');
          }
        }
        final said = CircleEpoch.fromJson(m['h']);
        if (fromHolder && said != null && said.trusted(circle.manifest)) {
          for (final name in [..._answering.keys.where((n) => n.startsWith('h:') && (int.tryParse(n.substring(2)) ?? 0) <= said.epoch)]) {
            _answering.remove(name)?.cancel();
          }
        }
        k.take(circle, me, m);
        if (k.lacking(circle.seed)) unawaited(_askKey());
        // Two admins changed it at once: changed again only by the device that made the losing header, after a random
        // wait, if it is still split then, and once per epoch (B3). Another device of the same identity didn't make it.
        if (k.shouldChangeAgain(circle.seed) && signer != null && circle.manifest.canSign(me)) {
          final n = k.newest(circle.seed)!.epoch;
          _answering['split:$n'] ??= Timer(Duration(milliseconds: 300 + _random.nextInt(2000)), () {
            _answering.remove('split:$n');
            if (k.shouldChangeAgain(circle.seed) && k.newest(circle.seed)!.epoch == n) {
              k.changingAgain(circle.seed);
              onSplit?.call();
            }
          });
        }
      case 'k?':
        final k = keys;
        final i = CircleKeys.inboxOf(circle.seed, from, m['ik']);
        if (k == null || i == null) return;
        // At most every ten seconds from each device (B10).
        final asked = _askedBy['$from:${i.device}'];
        if (asked != null && DateTime.now().difference(asked) < const Duration(seconds: 10)) return;
        _askedBy['$from:${i.device}'] = DateTime.now();
        _keepInbox(i);
        if (!(mayHaveKey?.call(from) ?? !circle.manifest.removed.contains(from))) {
          // Asked before their `joined` came (a newcomer whose invite named a newer key asks as it gets in): asked again
          // once it has, with the same checks, since their own app asks again only half a minute on.
          _askedUnseen['$from:${i.device}'] = bytes;
          while (_askedUnseen.length > 50) {
            _askedUnseen.remove(_askedUnseen.keys.first);
          }
          return;
        }
        final since = m['ke'] is int ? m['ke'] as int : 0;
        // Someone kicked who came back: only keys made after they came (B9).
        final after = epochsAfter?.call(from) ?? 0;
        // Behind too: answered once this device has the key (it may come before anyone else answers).
        if (k.current(circle.seed) == null || k.lacking(circle.seed)) {
          _askedOf['${i.id}:${i.device}'] = (inbox: i, since: since, after: after);
          while (_askedOf.length > 50) {
            _askedOf.remove(_askedOf.keys.first);
          }
          return;
        }
        // As `sync?` is answered: the lowest id here first, the rest a step later unless they hear it answered.
        final ids = [me, ...present.where((id) => id != from && id != me)]..sort();
        final name = 'k:${i.id}:${i.device}';
        _answering.remove(name)?.cancel();
        _answering[name] = Timer(step * ids.indexOf(me).clamp(0, 12), () {
          _answering.remove(name);
          // Every epoch after the asker's newest, oldest first. None they may have (kicked, and come back since the
          // newest was made): the owner or an admin makes a new one, which they are in.
          final handed = k.handOnSince(circle, i, since, after: after);
          for (final a in handed) {
            _sayPlain(a);
          }
          if (handed.isEmpty && after > 0 && circle.manifest.canSign(me)) onSplit?.call();
        });
      case 'relay-offer' || 'relay-grant' || 'relay-withdraw' || 'relays':
        onRelay?.call(from, m);
      case 'sync?':
        onAsked?.call(from);
        // Banned and asking (come back by the link): told so, signed, since the manifest that says so is sealed under a
        // key they are no longer given. At most once a minute each.
        final s = signer;
        if (keys != null && s != null && s.id == me && circle.manifest.removed.contains(from) && circle.manifest.canSign(me)) {
          final last = _toldOut[from];
          if (last == null || DateTime.now().difference(last) > const Duration(minutes: 1)) {
            _toldOut[from] = DateTime.now();
            final at = DateTime.now().millisecondsSinceEpoch;
            unawaited(s.sign(outMessage(circle.seed, from, at)).then((sig) => _sayPlain({'t': 'out', 'to': from, 'at': at, 'k': NetCrypto.hex(s.publicKey), 'sig': NetCrypto.hex(sig)})).catchError((_) {}));
          }
        }
        // A device holding an older epoch of the key than this one (a build that says `ke`): told the newest header, so
        // it knows to ask for the key with its inbox. Answered as the manifest is: the lowest id here first, the rest a
        // step later unless they hear the header said meanwhile (some here may hold no key: an old build, a listener).
        if (m['ke'] is int) _hint(from, m['ke'] as int);
        final v = m['v'] is int ? m['v'] as int : 0;
        // Without 'gv' (an older build), the generation it has is taken to be this one's, as it always was.
        final gv = m['gv'] is int ? m['gv'] as int : circle.manifest.grantsVersion;
        // One still under an owner this circle's has moved from: answered whatever the numbers (section 6).
        final theirs = m['o'];
        final behind = theirs is String && theirs != circle.owner && circle.manifest.ownerChainFrom(theirs, circle.seed) != null;
        if (!circle.manifest.isSigned || !(behind || _newerThan(gv, v))) return;
        // The lowest id of those here answers at once, the next a step later, and so on.
        final ids = [me, ...present.where((id) => id != from && id != me)]..sort();
        final wait = step * ids.indexOf(me).clamp(0, 12);
        _answering.remove(from)?.cancel();
        _answering[from] = Timer(wait, () {
          _answering.remove(from);
          _sayPlain({'t': 'circle', 'to': from, 'm': circle.manifest.toJson()});
        });
      case 'circle':
        final got = CircleManifest.fromJson(m['m']);
        if (got == null) return;
        // Answered by someone else, as new as what this device would say: no need to say it too.
        final to = m['to'];
        if (to is String && to != me && !_newerThan(got.grantsVersion, got.version)) _answering.remove(to)?.cancel();
        // One naming a new owner, with the old owner's moves, is the manager's to judge (Circles._merge): the first seen
        // is taken, a competing one freezes the circle.
        if (got.follows(circle.manifest, circle.owner) || (got.owner != circle.owner && got.hasOwnerMove)) onManifest(circle, got);
      case 'joined':
        final at = m['at'] is int ? m['at'] as int : 0;
        onJoined?.call(from, m['n'] is String ? m['n'] as String : '', at);
        // Someone who came (back) openly may be let have the key now: told of the newest header, so they ask.
        _hint(from, 0);
        // And what they asked before this came, taken as if asked now (mayHaveKey decides again).
        for (final name in [..._askedUnseen.keys.where((n) => n.startsWith('$from:'))]) {
          final asked = _askedUnseen.remove(name)!;
          _askedBy.remove(name);
          _heard(from, asked);
        }
      case 'was':
        // Carrying the whole move statement (stage 1 of docs/COMPROMISE_RECOVERY.md): taken as a move where it is valid
        // and its new identity is [from], who said it; its old/new pair is then not read on its own.
        if (m['mv'] != null) {
          final mv = MoveStatement.check(m['mv']);
          if (mv != null && mv.n == from) {
            onMove?.call(mv);
            return;
          }
        }
        // An id that was [from]'s before it spoke as its identity: taken only on the old key's own word, which names
        // [from] (stamped by the relay) and this circle.
        final k = m['k'], sig = m['sig'];
        if (k is! String || sig is! String) return;
        try {
          final key = NetCrypto.unhex(k);
          if (NetCrypto.verify(key, wasMessage(circle.seed, from), NetCrypto.unhex(sig))) onWas?.call(NetCrypto.idOf(key), from);
        } catch (_) {}
    }
  }
}

/// Where this device's circle keys are kept: the Keychain, Android's vault, as the account's words are (Sms.secretKeep).
class _CircleSecrets implements FsStore {
  @override
  Future<String?> read(String name) => Sms.instance.secretRead(name);
  @override
  Future<void> write(String name, String value) => Sms.instance.secretKeep(name, value);
}
