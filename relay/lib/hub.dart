import 'dart:async';
import 'place.dart';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'accounts.dart';
import 'circle_relays.dart';
import 'federation.dart';
import 'handles.dart';
import 'held_store.dart';
import 'invites.dart';
import 'kept_log.dart';
import 'invite_words.dart';
import 'move.dart';
import 'moves.dart';
import 'pushes.dart';
import 'turn.dart';
import 'p256.dart';
import 'sha256.dart';
import 'traffic.dart';
import 'ws_door.dart';

/// The hub: where two people's apps find each other through this server (Matt, 2026-11-14: "implement a full relay
/// system for the app that's replacable and swappable so that for right now we can use our servers to negotiate
/// calls through the app, video chats"). It is one of the app's routes (lib/net/hub_carrier.dart in the app), made
/// to be taken out and a peer-to-peer one put in its place: it holds no account, no name and no number.
///
/// - **Who someone is.** A key pair made on their phone. Their name here is the first 16 bytes of the SHA-256 of
///   the public key, in hex. To connect they sign a number the hub has just made up, so only the holder of the
///   private key connects under that name. One connection per name: a newer one replaces the older.
/// - **A packet to someone** is passed to them if they are connected. If not it is **held** (at most
///   [mailboxFrames] and [mailboxBytes] for one person, [heldBytes] for everyone together, for [holdFor]) and
///   handed over when they next connect. The sender is told which happened. Held packets live in memory: a restart
///   of the hub loses them, and the app's own routes are what a sender falls back on (lib/net/switchboard.dart).
///   Unless its keeper switched on [keepHeld]: then they, and what rooms keep, are on the disk too, still sealed, and
///   a restart loses at most its last moments (held_store.dart).
///   No more than [maxConnections] are connected at once.
/// - **Who is here.** A connection may ask to be told when some names come and go (`watch`), and whether each is using
///   the app or has put it away, and when they were last there (Matt, 2026-11-17: "Do the server change in order to get
///   presense sensing working ... for users who have signed up for a username and are part of our own system"). An app
///   says `{"away": true}` as it goes to the background and `{"away": false}` as it comes back; watchers are told
///   `{"away": id, "is": bool, "at": ms}`, a going is `{"went": id, "at": ms}` (when they were last using it), and
///   the answer to `watch` carries `away` (those here but away) and `seen` (when each not here was last there). Kept
///   in memory only, for at most [maxSeen] names: a restart forgets when anyone was last seen.
///   Since GMFB-34 a person may also choose how they are shown (`{"mode": "online" | "busy" | "invisible"}`, said by
///   any of their devices, held while one is here): busy is told as `{"busy": id, "is": bool}` and listed in the
///   answer to `watch` (`busy`); invisible is shown to watchers as gone (a `went`, no `came`, not in `here`, and when
///   they were last seen is not moved on while they are). An app from before passes over `busy` and never says a mode.
/// - **Looking at a room** without joining it (`look`, with its token): told who is in it, now and as that changes. A
///   voice channel's list, showing who is connected before you jump in.
/// - **Rooms** (a voice room, a group): named by 32 hex digits with a token of 64, both made by its members from a
///   key only they hold; the first to name a room sets its token. Whoever holds the token may join and leave at any
///   time, is told who is in it, and what one member sends to the room goes to the others. A room nobody is in is
///   forgotten.
/// - **Read-only rooms** (Matt, 2026-11-20: "read only channels for system messages and admin / moderation
///   announcements"): a circle's read-only space has a room whose name is made from the circle owner's public key
///   ([anchoredName]), joined with that key and what makes the name (`ro` in the join), so the hub can check the room
///   is that owner's and nobody else's. In it only the owner and the admins the owner signed may post: the admin list
///   is the circle's own (its generation signed by the owner, as the app checks it: lib/circles/circle.dart), handed
///   over by any member and kept at its highest generation. Anyone else's packet the hub would keep is refused, and
///   anything else they send goes to the writers alone, so a changed app can't put words in front of the other
///   members. Such rooms are apart from ordinary ones of the same name, so joining without `ro` never reaches one.
///   Reactions ([toRoomReaction]) are the exception: anyone in the room may react, as a packet too small to be a post.
/// - **What it can see:** which names talk to which, when, and how much. Never what: packets are sealed by the apps
///   with keys the hub never has. It logs no addresses.
/// - **What it does not carry:** a call's sound and picture. Those go between the phones directly (or through a
///   media relay); the hub carries only what sets a call up.
class Hub {
  Hub({DateTime Function()? now, this.verbose = false, Random? random, this.heldBytes = 1 << 30, this.maxConnections = 20000, this.handles, this.pushes, this.invites, this.accounts, this.words, this.turn = const TurnConfig(), List<String> helpers = const [], this.federation, Iterable<String> names = const [], this.dataDir, this.maxSignsV2 = 200000, this.newV2AnHour = 30, this.newV2AnHourAll = 5000, WireBudget? wire, this.oldAppHold = const Duration(minutes: 2), this.heldRefusalsMost = 1000, this.keepHeld = false, this.roomKeepBytes = 2 << 30, String? pass, String? passSalt, this.passGuessesFree = 5, this.passWaitFirst = const Duration(minutes: 1), this.passWaitMost = const Duration(hours: 1), this.passGuessesAll = 200, this.hosted = false, this.trustsProxy = true, this.roomMost = 500, this.hops = false, this.onion, this.place, Moves? moves, this.heldDir, this.circles, this.memoryMost = 64 << 20, this.mailMost = 250000, this.keptMost = 250000, this.keptRoomsMost = 50000})
      : _now = now ?? DateTime.now,
        _started = (now ?? DateTime.now)(),
        _random = random ?? Random.secure(),
        _helpers = linkHelpers(helpers),
        names = hubNames(names),
        wire = wire ?? WireBudget.shared,
        _pass = pass == null || pass.isEmpty ? null : pass,
        _passSaltGiven = passSalt,
        moves = moves ?? accounts?.moves ?? handles?.moves ?? Moves(dataDir: dataDir, now: now) {
    handles?.moves ??= this.moves;
    this.moves
      ..knows = ((id) => (handles?.holdsAName(id) ?? false) || accounts?.accountOf(id) != null)
      ..listen(_moveChanged);
    federation?.bind(deliver: deliver, isHere: _isHere, knows: _knows, ownNumber: _nonces.contains, handles: handles, moves: this.moves);
    final fed = federation;
    if (fed != null) {
      fed
        ..onGuest = _guestSaid
        ..onGuestGone = _guestGone
        ..onGuestsGone = _guestsGone
        ..onRoomBack = _roomBack
        ..onRoomHome = _roomHomeMoved;
    }
  }

  // --- identities that moved to new keys (moves.dart; the app's docs/COMPROMISE_RECOVERY.md, sections 3 and 4) ---------
  //
  // Someone who thinks a device of theirs was copied starts over with new words and a new identity, and the old one signs
  // that it moved. From then on this relay never takes the old id as anyone: its hello is refused with the move, every
  // connection it has is closed at the moment the move is taken (here, and on the rooms' relay for those held there for
  // another relay), packets to it are not kept and their senders are told, and what was held for it is dropped. Its
  // username moves with it, and what is kept per hub id once the window has closed. Every relay linked to this one is
  // told, and tells those linked to it, so the box and the eight relays all retire it whichever one heard it first.

  /// The identities that moved (kept in `moves.json` where the hub's parts keep their files).
  final Moves moves;

  /// The close code a connection of an identity that moved is closed with, and the hello's refusal says why.
  static const closedMoved = 4410;

  /// What followed from a change in [e]'s move.
  void _moveChanged(MoveEntry e, MoveChange change) {
    final h = handles;
    // Its username, linked handles and verified number, from whoever holds them now to [to].
    void identityTo(String to) {
      final from = e.holder ?? e.o;
      if (from != to) h?.moveIdentity(from, to, to == e.o ? e.move.oldKey : (moves.keyOf(to) ?? e.move.newKey));
      e.holder = to;
    }

    switch (change) {
      case MoveChange.taken:
        _retire(e.o);
        // At once, to wherever the new id ends up (one that has itself moved since passes them on). A move contested from
        // the start (a relay that heard both before this one heard either) is frozen on the old id.
        identityTo(e.contested ? e.o : moves.follow(e.move.n));
      case MoveChange.contested:
        // Frozen: back on the old id, which can't connect, until one claimant gives it up.
        identityTo(e.o);
      case MoveChange.released:
        final left = e.claims;
        if (!e.frozen && left.length == 1) {
          identityTo(moves.follow(left.single.n));
        } else if (left.isEmpty) {
          // No one claims it: the username is no one's.
          h?.releaseFrozen(e.holder ?? e.o);
        }
      case MoveChange.changed:
        break;
      case MoveChange.settled:
        final left = e.claims;
        if (left.length == 1) {
          final to = moves.follow(left.single.n);
          h?.moveKept(e.o, to);
          for (final f in onSettled) {
            f(e.o, to);
          }
        }
    }
    federation?.tellMove(e);
    moves.save();
  }

  /// Told as a move settles (rewards.dart: the relays a keeper claimed go to the new id).
  final List<void Function(String old, String next)> onSettled = [];

  /// Told of each message one person sends another here, by their ids (invite_rewards.dart counts the days and the
  /// people a newly invited person writes to). Called for every message: it must be quick. Set by bin/relay.dart.
  void Function(String from, String to)? onPeer;

  /// [old] is retired here: every connection of its closed, here and held here for another relay, and what was held for
  /// it dropped (the thief could have collected it; the person's devices have it already, or never will).
  void _retire(String old) {
    for (final e in [...?_here[old]]) {
      e.ws.close(closedMoved, 'moved');
    }
    for (final key in _guests.keys.toList()) {
      final g = _guests[key];
      if (g != null && g.id == old) {
        _guests.remove(key);
        _guestLeft(g);
      }
    }
    final box = _mail.remove(old);
    if (box != null) {
      for (final h in box) {
        _mailOut(h);
        _unstore(h);
      }
    }
    _say('${old.substring(0, 6)} moved');
  }

  /// [e] wrote to [old], which moved: told once on this connection, `{"moved": old, "move": statement}`.
  void _toldMoved(_End e, String old) {
    if (!e.toldMoved.add(old)) return;
    final m = moves.statementOf(old);
    if (m != null) _tell(e.ws, {'moved': old, 'move': m});
  }

  /// `{"dir": "move", "move": <statement>}` from a connection signed in as the statement's new id: the move handed to
  /// the relay, before the app tells any device or friend (section 3). Answered `{"dir": "move", "ok": true, "o", "n",
  /// "listed", "contested", "again"?}`, or `{"dir": "move", "ok": false, "err": why}`: `bad` (not a statement, or one
  /// that doesn't check), `not yours` (this connection is not its new id), `late` (another move for the old id was taken
  /// more than a day ago), `taken` (there is a move and a contest for it already).
  void _moveSaid(_End e, Map said) {
    final stmt = MoveStatement.check(said['move'], now: _now());
    if (stmt == null) return _tell(e.ws, {'dir': 'move', 'ok': false, 'err': 'bad'});
    if (stmt.n != e.id) return _tell(e.ws, {'dir': 'move', 'ok': false, 'err': 'not yours'});
    final listed = accounts?.listedMove(stmt.o, stmt.d, e.device) ?? false;
    final took = moves.take(stmt.json, listed: listed, place: e.place);
    final entry = took.entry;
    // (`busy`: too many new moves from its place today, said as any other refusal.)
    if (took.take == MoveTake.late || took.take == MoveTake.taken || took.take == MoveTake.bad || took.take == MoveTake.busy || entry == null) {
      return _tell(e.ws, {'dir': 'move', 'ok': false, 'err': took.take == MoveTake.bad ? 'bad' : took.take.name});
    }
    final first = entry.move.n == stmt.n;
    _tell(e.ws, {'dir': 'move', 'ok': true, 'o': stmt.o, 'n': stmt.n, 'listed': first ? entry.listed : entry.contestListed, 'contested': entry.contested, if (took.take == MoveTake.repeat) 'again': true});
  }

  // --- rooms kept on one relay (federation.dart, FedConfig.roomHome) --------------------------------------------------
  //
  // Matt, 2026-12-06: someone on another of Uplink's relays saw every member of a circle offline, and what was said in
  // it didn't reach them: a room is on one relay, and each relay held its own. A relay with a rooms' relay passes what
  // its people say of rooms there over the link it keeps with it, and hands them what comes back; the rooms' relay holds
  // each such connection as one of its own ([_GuestSocket]), for the relays it keeps linked and no other.

  /// This relay's connections whose rooms are on the rooms' relay, by the number they go there under.
  final Map<int, _End> _awayEnds = {};
  int _awayMade = 0;

  /// On the rooms' relay: connections on other relays, by `link/number`.
  final Map<String, _End> _guests = {};

  /// How many connections on other relays are held here under [id], for a test.
  int guestsOf(String id) => _guests.values.where((e) => e.id == id).length;

  /// The most connections one linked relay has held here at once.
  static const guestsALink = 20000;

  /// Whether [said] is about rooms: what goes to the rooms' relay.
  static bool _aboutRooms(Map said) => said.containsKey('join') || said.containsKey('anchor') || said.containsKey('leave') || said.containsKey('look') || said.containsKey('unlook');

  /// Whether [said] is about who is here (`watch`, `mode`, `away`), or asks the accounts, the invite words or the
  /// invites: kept on the rooms' relay with the rooms, so Uplink's relays are one place for them too (Matt, 2026-12-06:
  /// "Yes, do the rest", of files, accounts, invites and friends' online dots working as one network).
  ///
  /// Every other `dir` message too, the handles' (usernames, souls, badges, linked accounts, what an install keeps):
  /// one place for all of them across Uplink's relays. A home record and a username asked of a relay by name
  /// ([Federation.takes]) are taken before this, by the relay itself.
  static bool _sharedWithRooms(Map said) {
    final dir = said['dir'];
    if (dir is String) return true;
    return said['watch'] is List || said['mode'] is String || said['away'] is bool;
  }

  /// [e]'s rooms and what goes with them are on the rooms' relay: decided as it signs in (where the link to it is up
  /// then), and kept for as long as it is connected ([_roomHomeMoved] closes it where that stops being so).
  void _goesHome(_End e) {
    final fed = federation;
    final over = fed?.homeLinkNumber;
    if (fed == null || over == null) return;
    e.atHome = true;
    e.awayOver = over;
    final u = e.awayAs = ++_awayMade;
    _awayEnds[u] = e;
  }

  /// What [e] said ([data], words or a room packet), sent to the rooms' relay where its rooms are there; false where
  /// they are here, and it is done here.
  bool _roomsAway(_End e, Object data) {
    final u = e.awayAs, over = e.awayOver;
    if (!e.atHome || u == null || over == null) return false;
    // Its link gone a moment: dropped, as a connection going would drop it; the link's going closes [e] in a moment.
    federation?.roomTo(u, e.id, e.device, data, over: over, place: e.place);
    return true;
  }

  /// What the rooms' relay says to one of this relay's connections.
  void _roomBack(int u, Object data) {
    final e = _awayEnds[u];
    if (e == null || !e.ws.isOpen) return;
    try {
      e.ws.add(data);
    } catch (_) {}
  }

  /// The link to the rooms' relay came or went: every connection that has been in a room is closed, and its app, coming
  /// back at once, is in them where they are now (here while the link is down, there once it is up). A room's members
  /// are never split between the two.
  void _roomHomeMoved() => checkRoomHome();

  /// Closes every connection whose rooms are not where they are now (4012, 'rooms moved'), and says how many: run as the
  /// link to the rooms' relay comes or goes, and every half minute besides ([start]), so a connection left in this
  /// relay's own rooms while the rooms' relay is linked is never left there (Matt, 2026-12-06: "messages are still
  /// getting lost on circles": a phone on New Jersey sat in New Jersey's own copy of a circle's chat for hours, its
  /// messages reaching nobody on Seattle and theirs never reaching it).
  int checkRoomHome() {
    final fed = federation;
    final away = fed?.roomsAway ?? false;
    var moved = 0;
    for (final e in _here.values.expand((d) => d).toList()) {
      // On the rooms' relay it is held under the link it signed in over: with that link gone it is in no room there,
      // whatever other link to the rooms' relay is up.
      final over = e.awayOver;
      final cut = e.atHome && (over == null || !(fed?.homeLinkOpen(over) ?? false));
      if (e.atHome != away || cut) {
        moved++;
        // 4012, of the codes left to applications: dart:io refuses 1012 as reserved, throwing before it closes
        // anything, and the throw ended this loop too, so no connection was ever moved (0.13.25's relays).
        try {
          unawaited(e.ws.close(4012, 'rooms moved').catchError((_) {}));
        } catch (_) {}
      }
    }
    return moved;
  }

  /// On the rooms' relay: what a connection on the relay linked by link [link] said about rooms.
  /// [place]: where that connection is, as its relay says it (`<the relay's id>|<a mark of its address>`, or ending
  /// `|` where the relay does not say): what it does here is counted by it, as a connection's own is by its address.
  void _guestSaid(int link, int u, String id, String device, Object data, {String place = ''}) {
    // An identity that moved is never anyone here, whichever relay holds its connection: nothing it says of rooms is
    // taken, so a near relay that hasn't heard of the move yet can't keep it in a circle's rooms through its link.
    if (!_hex(id, 32) || moves.retired(id)) return;
    final key = '$link/$u';
    var e = _guests[key];
    if (e == null) {
      if (_guests.keys.where((k) => k.startsWith('$link/')).length >= guestsALink) return;
      final socket = _GuestSocket(federation!, link, u, () => _guestGone(link, u));
      e = _guests[key] = _End(id, socket, (what) => _tell(socket, what), device: device, place: place.isEmpty ? 'relay:$link|' : place);
    }
    if (e.id != id) return;
    if (data is String) {
      Map? said;
      try {
        said = jsonDecode(data) as Map;
      } catch (_) {}
      if (said == null) return;
      if (said['present'] == true) {
        e.greetsOne = said['one'] == true;
        return _guestCame(e, said['mode'], said['key']);
      }
      if (_aboutRooms(said)) return _roomSaid(e, said);
      if (_sharedWithRooms(said)) _sharedSaid(e, said);
    } else if (data is List<int> && data.isNotEmpty && (data[0] == toRoom || data[0] == toRoomKept || data[0] == toRoomReaction || data[0] == toRoomOne)) {
      _packet(e, data);
    }
  }

  /// On the rooms' relay: that connection closed.
  void _guestGone(int link, int u) {
    final e = _guests.remove('$link/$u');
    if (e != null) _guestLeft(e);
  }

  /// On the rooms' relay: the link with that relay closed, and every connection on it is let go.
  void _guestsGone(int link) {
    for (final key in _guests.keys.where((k) => k.startsWith('$link/')).toList()) {
      _guestLeft(_guests.remove(key)!);
    }
  }

  /// On the rooms' relay: connections on other relays that are signed in there, by name. Shown to whoever watches
  /// them as anyone here is ([_present]); never handed a packet from here (they get those where they are).
  final Map<String, List<_End>> _guestHere = {};

  /// Whether [id] is using the app here or on a relay whose rooms are here.
  bool _present(String id) => _isHere(id) || (_guestHere[id]?.isNotEmpty ?? false);

  /// Every connection of [id]'s that counts for whether they are here: on this relay and on those whose rooms are here.
  List<_End> _presentEnds(String id) => [...?_here[id], ...?_guestHere[id]];

  /// A connection on another relay signed in there: here, for whoever watches its name.
  void _guestCame(_End e, Object? mode, [Object? key]) {
    final list = _guestHere[e.id] ??= [];
    if (list.any((d) => identical(d, e))) return;
    // Told to the handles as one of this relay's own is, with the key it proved where it is when that key is the one
    // its name is made from: its usernames, souls, badges, linked accounts and what it keeps are this relay's to
    // answer, and what happens for it while connected is told to it over the link (Matt, 2026-12-06: "work to get it
    // to 100%").
    List<int>? proved;
    if (key is String) {
      try {
        final k = base64Decode(key);
        if (P256.isKey(k) && nameOf(k) == e.id) proved = k;
      } catch (_) {}
    }
    handles?.came(e.id, e.tell, key: proved);
    accounts?.came(e.id, e.tell);
    final first = !_present(e.id);
    list.add(e);
    if (first && mode is String && (mode == 'busy' || mode == 'invisible')) _mode[e.id] = mode;
    if (_awaySince.remove(e.id) != null && !first) {
      for (final w in [...?_watching[e.id]]) {
        _tell(w.ws, {'away': e.id, 'is': false, 'at': _now().millisecondsSinceEpoch});
      }
    }
    if (first && _shown(e.id)) {
      for (final w in [...?_watching[e.id]]) {
        _tell(w.ws, {'came': e.id});
        if (_mode[e.id] == 'busy') _tell(w.ws, {'busy': e.id, 'is': true});
      }
    }
  }

  /// A connection on another relay gone: out of its rooms, looks and watches, and where it was the name's last
  /// connection anywhere here, gone to whoever watches it.
  void _guestLeft(_End e) {
    handles?.went(e.id, e.tell);
    accounts?.went(e.id, e.tell);
    _outOfRooms(e);
    for (final id in e.watches.toList()) {
      final set = _watching[id];
      set?.remove(e);
      if (set != null && set.isEmpty) _watching.remove(id);
    }
    final list = _guestHere[e.id];
    if (list == null || !list.remove(e)) return;
    if (list.isEmpty) _guestHere.remove(e.id);
    _stillHereOrGone(e.id);
  }

  /// One of [id]'s connections went: where another is left (here or on a relay whose rooms are here), maybe now away;
  /// where none is, gone to whoever watches them, and when they were last using the app kept.
  void _stillHereOrGone(String id) {
    if (_present(id)) {
      final away = _allAway(id);
      if (away != _awaySince.containsKey(id)) {
        final at = _now().millisecondsSinceEpoch;
        if (away) {
          _awaySince[id] = at;
        } else {
          _awaySince.remove(id);
        }
        for (final w in [...?_watching[id]]) {
          _tell(w.ws, {'away': id, 'is': away, 'at': at});
        }
      }
      return;
    }
    // Invisible, they were gone to watchers already, and their last seen was not moved on.
    final hidden = _mode.remove(id) == 'invisible';
    final at = _awaySince.remove(id) ?? _now().millisecondsSinceEpoch;
    if (hidden) return;
    _keepSeen(id, at);
    for (final w in [...?_watching[id]]) {
      _tell(w.ws, {'went': id, 'at': at});
    }
  }

  /// [e] out of every room it is in and every room it looks at.
  void _outOfRooms(_End e) {
    for (final room in e.rooms.toList()) {
      _leave(e, room);
    }
    for (final room in e.looks.toList()) {
      _unlook(e, room);
    }
  }

  /// What [e] said of who is here (`watch`, `mode`, `away`) or to the accounts, invite words or invites ([_sharedWithRooms]),
  /// done here: by one of this relay's connections, or one on a relay whose rooms are here.
  void _sharedSaid(_End e, Map said) {
    if (said['dir'] is String && Accounts.dirs.contains(said['dir'])) {
      // A `dir` message goes to the part that names it, tried in this order; any other is the handles' to answer.
      final a = accounts;
      if (a == null) {
        _tell(e.ws, {'dir': 'err', 'about': said['dir'], 'err': 'This server keeps no accounts.'});
      } else {
        a.said(e.id, said, e.tell, device: e.device, place: e.place);
      }
    } else if (said['dir'] == 'move') {
      _moveSaid(e, said);
    } else if (said['dir'] is String && InviteWords.dirs.contains(said['dir'])) {
      final w = words;
      if (w == null) {
        _tell(e.ws, {'dir': 'err', 'about': said['dir'], 'err': 'This server keeps no invite words.'});
      } else {
        w.said(e.id, said, e.tell);
      }
    } else if (said['dir'] is String && Invites.dirs.contains(said['dir'])) {
      final i = invites;
      if (i == null) {
        _tell(e.ws, {'dir': 'err', 'about': said['dir'], 'err': 'This server keeps no invites.'});
      } else {
        i.said(e.id, said, e.tell);
      }
    } else if (said['dir'] is String) {
      final h = handles;
      if (h == null) {
        _tell(e.ws, {'dir': 'err', 'about': said['dir'], 'err': 'This server keeps no handles.'});
      } else {
        // The asking connection's own tell, as came and went are given: the answer goes to the device that asked.
        // Where relays talk, who has a username is told with their home record, as a linked relay is told it: what
        // someone on another relay needs to be friends with them (federation.dart).
        final fed = federation;
        h.said(e.id, said, fed != null && fed.on && said['dir'] == 'whois' ? (m) => e.tell(fed.withHome(m)) : e.tell, null, e.place);
      }
    } else if (said['watch'] is List) {
      // Names to be told about from now on, and how each stands now: here, here but away, or when last seen.
      final ids = (said['watch'] as List).where((i) => _hex(i, 32)).cast<String>().take(maxWatched).toList();
      for (final id in ids) {
        if (e.watches.length >= maxWatched && !e.watches.contains(id)) break;
        e.watches.add(id);
        (_watching[id] ??= {}).add(e);
      }
      _tell(e.ws, {
        'here': [for (final id in ids) if (_shown(id)) id],
        'away': [for (final id in ids) if (_shown(id) && _awaySince.containsKey(id)) id],
        'busy': [for (final id in ids) if (_shown(id) && _mode[id] == 'busy') id],
        'seen': {for (final id in ids) if (!_shown(id) && _seen.containsKey(id)) id: _seen[id]},
      });
    } else if (said['mode'] is String) {
      // `{"mode": "online" | "busy" | "invisible"}`: how they are shown to whoever watches them from now on (GMFB-34).
      _setMode(e.id, said['mode'] as String);
    } else if (said['away'] is bool) {
      // The app put away, or back in use: told to whoever watches them, once a change.
      e.away = said['away'] as bool;
      final away = _allAway(e.id);
      if (away == _awaySince.containsKey(e.id)) return;
      final at = _now().millisecondsSinceEpoch;
      if (away) {
        _awaySince[e.id] = at;
      } else {
        _awaySince.remove(e.id);
      }
      if (!_shown(e.id)) return;
      for (final w in [...?_watching[e.id]]) {
        _tell(w.ws, {'away': e.id, 'is': away, 'at': at});
      }
    }
  }

  /// What [e] said about rooms, done here: join, a read-only room's newer admin list, leave, look, unlook.
  void _roomSaid(_End e, Map said) {
    if (said.containsKey('join')) {
      _join(e, said['join'], said['token'], said['ro'] is Map ? said['ro'] as Map : null, said['after'], said['circle']);
    } else if (said.containsKey('anchor')) {
      // A read-only room's admin list, newer than the one it was joined with (an admin made or taken away).
      final name = said['anchor'];
      final room = name is String && e.rooms.contains('ro:$name') ? _rooms['ro:$name'] : null;
      if (room != null) {
        _takeGrants(room, said, e);
        _onlyAdmins('ro:$name', room);
      }
    } else if (said.containsKey('leave')) {
      final room = said['leave'];
      if (room is String) {
        final key = _keyIn(e, room);
        if (e.rooms.contains(key)) _leave(e, key);
      }
    } else if (said.containsKey('look')) {
      _look(e, said['look'], said['token']);
    } else if (said.containsKey('unlook')) {
      final room = said['unlook'];
      if (room is String) _unlook(e, room);
    }
  }

  // --- a pass phrase (a relay hosted from the app: the app's lib/relay_host) ------------------------------------------

  /// The pass phrase its keeper set; null where none is, and then nothing here is said or asked: the hello and the
  /// sign-in are as they always were. Set, the hello says so (`"pass": true`, with this relay's [passSalt] as `"salt"`),
  /// and a sign-in, a look (`peek`) and everything after it are taken only with `"pass"`: [passProof] for this
  /// connection's number and the install signing in. Another relay's hello (`"fed": 1`) is not asked for it: whether
  /// relays link is federation's own choice (federation.dart). Nor is a connection [attach]ed as the keeper's own.
  final String? _pass;
  final String? _passSaltGiven;

  /// What an app must prove it knows ([passKeyOf] of the phrase and [passSalt]), made the first time it is wanted.
  late final List<int>? _passKey = _pass == null ? null : passKeyOf(_pass, passSalt);

  /// Whether this hub asks for a pass phrase.
  bool get asksPass => _pass != null;

  /// What the pass phrase's key is salted with here, said in the hello: the salt given, else this relay's own name
  /// (federation's, where it has one), else sixteen random bytes made as it starts. Each relay its own, so a list of
  /// likely phrases made into keys once is worth nothing against another relay (found in review, 2026-11-23: every
  /// relay was salted with the same words, so the slow part could be paid once for all of them).
  late final String passSalt = _passSaltGiven ?? (federation?.on == true ? federation!.id : hexOf([for (var i = 0; i < 16; i++) _random.nextInt(256)]));

  /// Whether [salt] may be one: 1 to 64 lowercase letters and digits.
  static bool saltOk(Object? salt) => salt is String && RegExp(r'^[0-9a-z]{1,64}$').hasMatch(salt);

  /// What the pass phrase is made into, once, by the hub and by an app alike: PBKDF2 with HMAC-SHA256 over [passWords],
  /// a space and the relay's [salt] as its salt, [passRounds] rounds, 32 bytes. The proof sent over a local network can
  /// be seen there, and a phrase tried against it as fast as this allows: so it is slow to make, a long phrase is what
  /// stands in the way, and the salt makes each relay's guesses its own work.
  static List<int> passKeyOf(String phrase, String salt) => pbkdf2Sha256(utf8.encode(phrase), utf8.encode('$passWords $salt'), passRounds);

  /// PBKDF2 (RFC 8018) with HMAC-SHA256, its first 32 bytes: what [passKeyOf] makes a pass phrase into.
  static List<int> pbkdf2Sha256(List<int> password, List<int> salt, int rounds) {
    var u = hmacSha256(password, [...salt, 0, 0, 0, 1]);
    final out = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = hmacSha256(password, u);
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  static const passWords = 'ghost-hub pass v2';
  static const passRounds = 20000;

  /// What an app says in its hello to a hub that asks for a pass phrase (`"pass"`, in hex): HMAC-SHA256 under [key]
  /// ([passKeyOf]) over [passWords], a space, the hub's number for this connection and the install's name (16 bytes).
  /// Good for that connection and that install alone: nothing seen of it can be said again anywhere, or by anyone else.
  static List<int> passProof(List<int> key, List<int> nonce, String id) => hmacSha256(key, [...utf8.encode('$passWords '), ...nonce, ..._unhex(id)]);

  /// Wrong (or missing-and-wrong) pass phrases cost whoever gives them, never everyone (found in review, 2026-11-23: a
  /// count for everyone, 200 an hour, let a stranger with free node ids shut every one out, the keeper's own app too):
  ///
  /// - **Each place** ([placeOf]: a network address; over Direct the node it came from) may give [passGuessesFree]
  ///   wrong ones; after that each try waits [passWaitFirst], doubled with each wrong one, at most [passWaitMost]. A
  ///   place is forgotten an hour after it may try again.
  /// - **Strangers together** (installs that have never given this phrase here) may give [passGuessesAll] wrong ones in
  ///   an hour; past that a stranger is refused until the hour is out, its proof not looked at, so new node ids buy no
  ///   more guesses than that. An install that has given the right phrase here before ([_passKnown], kept in the
  ///   folder with a tag of the key, so a new phrase starts it again) is still looked at: those who use the relay are
  ///   never shut out by a stranger, only newcomers for a while.
  /// - **The keeper's own app**, in memory ([attach] with `own`), is never asked.
  ///
  /// A refusal says `"pass": "busy"` and, in `"wait"`, the seconds until that try would be looked at.
  final int passGuessesFree, passGuessesAll;
  final Duration passWaitFirst, passWaitMost;
  final LinkedHashMap<String, ({int last, int n})> _passWrong = LinkedHashMap();
  ({int from, int n}) _passWrongAll = (from: 0, n: 0);
  final LinkedHashMap<String, bool> _passKnown = LinkedHashMap();
  static const _passPlaces = 10000, _passKnownMost = 10000;

  /// Where the installs that gave the right phrase are kept (`hub-pass.json`), each with [_passTag].
  late final KeptLog? _passLog = dataDir == null || _pass == null ? null : KeptLog(File('${dataDir!.path}/hub-pass.json'));
  Timer? _passSaver;

  /// Eight bytes that say which key an install was known under, and nothing of the key.
  late final String _passTag = hexOf(hmacSha256(_passKey!, utf8.encode('known')).sublist(0, 8));

  /// Whether the install [id] has given the right phrase here, for a test.
  bool passKnows(String id) => _passKnown.containsKey(id);

  /// How long a place that has given [n] wrong ones waits before its next is looked at, in milliseconds.
  int _passWaitAfter(int n) => n < passGuessesFree ? 0 : min(passWaitFirst.inMilliseconds * (1 << min(n - passGuessesFree, 20)), passWaitMost.inMilliseconds);

  /// Milliseconds until a pass phrase from the install [id] at [from] is looked at; null where it is now. [signed] says
  /// whether its signature holds, asked only where it is known and strangers have spent theirs.
  int? _passWait(String from, String id, bool Function() signed) {
    final now = _now().millisecondsSinceEpoch, hour = const Duration(hours: 1).inMilliseconds;
    if (now - _passWrongAll.from >= hour) _passWrongAll = (from: now, n: 0);
    final mine = _passWrong[from];
    if (mine != null) {
      final until = mine.last + _passWaitAfter(mine.n);
      if (now >= until + hour) {
        _passWrong.remove(from);
      } else if (now < until) {
        return until - now;
      }
    }
    if (_passWrongAll.n >= passGuessesAll && !(_passKnown.containsKey(id) && signed())) return max(1, _passWrongAll.from + hour - now);
    return null;
  }

  void _passWasWrong(String from) {
    final now = _now().millisecondsSinceEpoch;
    _passWrongAll = (from: _passWrongAll.from == 0 ? now : _passWrongAll.from, n: _passWrongAll.n + 1);
    final mine = _passWrong.remove(from);
    _passWrong[from] = (last: now, n: (mine?.n ?? 0) + 1);
    while (_passWrong.length > _passPlaces) {
      _passWrong.remove(_passWrong.keys.first);
    }
  }

  /// The install [id] gave the right phrase: kept as one who uses this relay.
  void _passWasRight(String id) {
    final had = _passKnown.remove(id) != null;
    _passKnown[id] = true;
    while (_passKnown.length > _passKnownMost) {
      final oldest = _passKnown.keys.first;
      _passKnown.remove(oldest);
      _passLog?.remove(oldest);
    }
    if (had) return;
    _passLog?.set(id, _passTag);
    if (_passLog != null) _passSaver ??= Timer(const Duration(seconds: 2), _savePass);
  }

  void _loadPass() {
    final log = _passLog;
    if (log == null) return;
    for (final e in log.load().entries) {
      if (_hex(e.key, 32) && e.value == _passTag) _passKnown[e.key] = true;
    }
    while (_passKnown.length > _passKnownMost) {
      _passKnown.remove(_passKnown.keys.first);
    }
  }

  Map<String, Object?> _allPass() => {for (final id in _passKnown.keys) id: _passTag};

  void _savePass() {
    _passSaver?.cancel();
    _passSaver = null;
    unawaited(_passLog?.flush(standing: _passKnown.length, all: _allPass));
  }

  /// This hub runs inside someone's app (the app's lib/relay_host), not on a server: its hello says so (`"hosted":
  /// true`), so whoever joins is told that the person running it sees which installs talk and when (never what is
  /// said), as any relay's keeper does, and that it is up only while their app is. False, nothing is said.
  final bool hosted;

  /// Whether a connection from this machine or its private network that says, in `X-Forwarded-For`, whom it came from
  /// through a proxy is believed ([clientOf]): true, as before, for a relay behind its own web server (Caddy in front,
  /// as satellite.im is); false for one with nothing in front of it, as a relay hosted from the app is, where anyone on its
  /// network could say anything there and be counted as a new place each time.
  final bool trustsProxy;

  /// Whether this relay carries hops on to other relays (hop.dart, `GHOST_HOP=on`): said in its hello (`"hop": true`),
  /// so an app looking for a relay to hop through can tell one that does.
  final bool hops;

  /// This relay's onion address (`GHOST_ONION`, `<56 letters>.onion`), where its keeper gives it one: said in its hello
  /// (`"onion"`), so an app going through Tor reaches it there and its traffic never leaves Tor (the app's
  /// lib/net/tunnel/tunnel.dart). TLS is still spoken to this relay's own name over it, so a wrong one reaches nobody.
  final String? onion;

  /// Where this relay is, as its keeper says it (`GHOST_PLACE`, `GHOST_PLACE_AT`; place.dart): said in its hello
  /// (`"place"`), for an app's relay map.
  final RelayPlace? place;

  /// When this hub started, by its own clock. Said with each sign-in (`"since"`, beside its time now, `"now"`): what it
  /// kept for someone lives in memory and goes with a restart, so an app that knows when the relay started knows a
  /// packet it was told was kept before then is gone with it, and is no fault of the relay's (the app's
  /// docs/OPEN_NETWORK.md, section 3). An app from before passes over both. Where what is held is kept on disk
  /// ([keepHeld]) and the hub before this one stopped cleanly with nothing held in memory alone, it is when that one
  /// started: nothing kept since then went with the restart.
  DateTime get started => _started;
  DateTime _started;

  /// Whether what is held for people away, and what rooms keep, is kept on disk too (held_store.dart, under
  /// [dataDir]/held), so a restart loses at most its last moments (GMFB-24). Off unless its keeper switches it on
  /// (`GHOST_HUB_KEEP_HELD=1`): it puts sealed packets, and who each is for and from, on the server's disk for up to
  /// [holdFor]. Off, or with no [dataDir], nothing is written and everything is as it was.
  final bool keepHeld;

  /// The most in one room for apps that greet a newcomer alone ([maxRoom] for those that don't): `GHOST_ROOM_MOST`.
  /// Each message in a room is written once for each device in it, so this is what one message there can cost.
  final int roomMost;
  /// What this relay passes on to circle relays (circle_relays.dart, docs/CIRCLE_RELAYS.md section 5): what a circle's
  /// rooms keep, and packets held for someone from someone they share a circle with. Nothing where null, as before.
  final CircleCopies? circles;
  late final HeldStore? _store = keepHeld && (heldDir != null || dataDir != null) ? HeldStore(heldDir ?? Directory('${dataDir!.path}/held')) : null;

  /// Where the held store is kept, where not under [dataDir] (`held/`): a circle relay's history on the drive its host
  /// chose (docs/CIRCLE_RELAYS.md, section 2).
  final Directory? heldDir;

  /// The store, for a test; null where [keepHeld] is off.
  HeldStore? get heldStore => _store;

  /// The link helpers this relay's people use for direct links between their devices (the app's
  /// docs/OPEN_NETWORK.md, section 2): servers that help two devices find each other and carry their sealed traffic
  /// when no straight path can be made. Said to each app as it signs in (`"helpers"` beside `"ok"`), as the call
  /// relay is handed out with a room; from `GHOST_LINK_HELPERS`. With none nothing is said, and an app from before
  /// passes it over either way. Set again (a relay hosted from the app, as its device's Direct comes to know helpers),
  /// those signing in from then on are told the new ones.
  List<String> get helpers => _helpers;
  set helpers(Iterable<String> said) => _helpers = linkHelpers(said);
  List<String> _helpers;

  /// The most link helpers named, and the longest address one may have.
  static const maxHelpers = 4;
  static const maxHelper = 200;

  /// [said] as link helpers are named: https addresses of at most [maxHelper] characters, the first [maxHelpers].
  static List<String> linkHelpers(Iterable<String> said) =>
      List.unmodifiable(said.map((h) => h.trim()).where((h) => h.length > 'https://'.length && h.length <= maxHelper && h.startsWith('https://')).take(maxHelpers));

  final bool verbose;

  /// The media relay calls fall back on (turn.dart): a username and password for it go with every room joined.
  final TurnConfig turn;
  final DateTime Function() _now;
  final Random _random;

  /// The handles people linked (handles.dart): what a connection says that starts `{"dir": …}` is its to answer.
  /// None where null, and such a message is then answered that there is none.
  final Handles? handles;

  /// Waking a closed iPhone when something is held for it (pushes.dart); none where null.
  final Pushes? pushes;

  /// Invites waiting for someone not on the app yet, by a hash of their number (invites.dart): the `{"dir": …}`
  /// messages it names ([Invites.dirs]) are its to answer, not [handles]'s. None where null, and they are then
  /// answered that there are none.
  final Invites? invites;

  /// Circles' invite words (invite_words.dart): the `{"dir": …}` messages it names ([InviteWords.dirs]).
  final InviteWords? words;

  /// Uplink accounts (accounts.dart): the `{"dir": "acct-…"}` messages ([Accounts.dirs]) are its to answer. None where
  /// null, and they are then answered that there are none. An app from before accounts never says them.
  final Accounts? accounts;

  /// Relays that talk to each other (federation.dart): this relay's own key and name, the home records people gave,
  /// and, where its keeper switched it on, the links to other relays a packet for someone who lives elsewhere is passed
  /// over. None where null: the hub is then exactly the one it was before any of it.
  final Federation? federation;

  /// What is signed to connect: these words, then the hub's number (v1, what every app signed before 2026-11-23).
  static const greeting = 'ghost-hub v1 ';

  /// What is signed to connect where the hub takes it (v2, found in the review of relays that talk, 2026-11-23): these
  /// words, the host the app dialled ([hostBytes]: its length, then it), then the hub's number. A v1 signature says
  /// nothing of where it was made, so a relay an app was pointed at, or asked a name of, could hand it the number of
  /// the app's own relay and sign in there as the app with the answer. A v2 signature is good only at a relay that is
  /// reached by that host ([names]); and a relay that has seen a key sign in with v2 takes no v1 from it again
  /// ([_signsV2]), so a v1 signature that key gives anywhere else is worth nothing here.
  static const greetingV2 = 'ghost-hub v2 ';

  /// What an app signs with v2 to the hub it reached at [host] (lower case, with its port where it is not the scheme's
  /// own), for the hub's number [nonce].
  static List<int> signedV2(String host, List<int> nonce) {
    final bytes = utf8.encode(host);
    return [...utf8.encode(greetingV2), bytes.length.clamp(0, 255), ...bytes.take(255), ...nonce];
  }

  /// The hosts this hub is reached at (`GHOST_HUB_NAMES`), as a v2 sign-in names them: lower case, with a port only
  /// where it is not 443 or 80. With none the hub takes v1 alone, as it always did, and says nothing of v2.
  final Set<String> names;

  /// [said] as hosts are named.
  static Set<String> hubNames(Iterable<String> said) => {
        for (final n in said.map((n) => n.trim().toLowerCase()).where((n) => n.isNotEmpty && n.length <= 200 && !n.contains('/') && !n.contains(' ')))
          n.endsWith(':443') || n.endsWith(':80') ? n.substring(0, n.lastIndexOf(':')) : n,
      };

  /// Where the names of the keys that have signed in with v2 are kept across restarts (`hub-v2.json`); none in memory.
  final Directory? dataDir;

  /// The keys that have signed in here with v2, the latest last: from any of them a v1 signature is refused. They are
  /// kept in two lots, those that held a username here when last seen ([_v2Named]) and the rest ([_v2Nameless]), at most
  /// [maxSignsV2] together. Past that, the one seen longest ago among those holding no name goes first (one found to hold
  /// a name by then moves to the other lot instead); one holding a name goes only when none without is left. So a stream
  /// of new keys, which hold no names, pushes out its own kind first (found in the second look at v2, 2026-11-23: with
  /// one lot, enough new keys would push out an account that had gone quiet here, and v1 would be taken from it again).
  final LinkedHashMap<String, bool> _v2Named = LinkedHashMap(), _v2Nameless = LinkedHashMap();
  final int maxSignsV2;

  /// How many keys new to those kept one place may add in an hour (a place: one IPv4 address, or one IPv6 address's
  /// first 48 bits: [placeOf]), and all places together. A sign-in past them is taken all the same, its key kept the
  /// next time it signs in with room; so pushing others out takes a great many places, and a long time, not one.
  final int newV2AnHour, newV2AnHourAll;

  /// The keys new to those kept that each place has added this hour, and all places together: when the hour began (ms)
  /// and how many. [_v2Places] places are remembered, the one counted longest ago let go first.
  final LinkedHashMap<String, ({int from, int n})> _v2From = LinkedHashMap();
  ({int from, int n}) _v2All = (from: 0, n: 0);
  static const _v2Places = 100000;

  /// How long a username must have been held for its key to be kept with those holding names ([_v2Named]): a name
  /// taken a moment ago costs nothing (found in the second review, 2026-11-23).
  static const v2NameAge = Duration(days: 2);

  /// The write that is due ([_saveV2]): two seconds after a key new to those kept signs in, once for all that follow.
  Timer? _v2Saver;

  /// Whether the key named [id] has signed in here with v2, for a test.
  bool signsV2(String id) => _v2Named.containsKey(id) || _v2Nameless.containsKey(id);

  /// How many keys are kept as having signed in with v2.
  int get keptV2 => _v2Named.length + _v2Nameless.length;

  /// Where the keys kept are written (`hub-v2.json`): a log of what changed, appended as it changes, written whole
  /// again only off the event loop (kept_log.dart); none in memory.
  late final KeptLog? _v2Log = dataDir == null ? null : KeptLog(File('${dataDir!.path}/hub-v2.json'));

  /// Whether [id] has held a username here for [v2NameAge] or longer.
  bool _holdsAName(String id) {
    final since = handles?.nameHeldSince(id);
    return since != null && _now().difference(since) >= v2NameAge;
  }

  /// The key [id] signed in with v2 from the place [from] ([placeOf]; '' for a connection made in this program).
  void _sawV2(String id, String from) {
    final had = _v2Named.remove(id) != null || _v2Nameless.remove(id) != null;
    if (!had && !_mayPinFrom(from)) return;
    (_holdsAName(id) ? _v2Named : _v2Nameless)[id] = true;
    while (keptV2 > maxSignsV2) {
      _evictV2();
    }
    if (had) return;
    _v2Log?.set(id, 1);
    if (_v2Log != null) _v2Saver ??= Timer(const Duration(seconds: 2), _saveV2);
  }

  /// Whether one more key new to those kept may be added from the place [from] this hour ([newV2AnHour],
  /// [newV2AnHourAll]); counted where it may.
  bool _mayPinFrom(String from) {
    final now = _now().millisecondsSinceEpoch, hour = const Duration(hours: 1).inMilliseconds;
    if (now - _v2All.from >= hour) _v2All = (from: now, n: 0);
    final was = _v2From.remove(from);
    final count = was == null || now - was.from >= hour ? (from: now, n: 0) : was;
    if (count.n >= newV2AnHour || _v2All.n >= newV2AnHourAll) {
      _v2From[from] = count;
      return false;
    }
    _v2From[from] = (from: count.from, n: count.n + 1);
    _v2All = (from: _v2All.from, n: _v2All.n + 1);
    while (_v2From.length > _v2Places) {
      _v2From.remove(_v2From.keys.first);
    }
    return true;
  }

  /// Lets one kept key go: the one seen longest ago that holds no name; only with none of those left, the one seen
  /// longest ago that does.
  void _evictV2() {
    while (_v2Nameless.isNotEmpty) {
      final oldest = _v2Nameless.keys.first;
      _v2Nameless.remove(oldest);
      // A name taken since it signed in: it is one of the named now, as recent as it was seen.
      if (!_holdsAName(oldest)) {
        _v2Log?.remove(oldest);
        return;
      }
      _v2Named[oldest] = true;
    }
    if (_v2Named.isNotEmpty) {
      final oldest = _v2Named.keys.first;
      _v2Named.remove(oldest);
      _v2Log?.remove(oldest);
    }
  }

  /// Reads the keys kept from `hub-v2.json` as the hub starts: the latest [maxSignsV2] of them.
  void _loadV2() {
    final log = _v2Log;
    if (log == null) return;
    // A file written whole, before (`{"v":1,"ids":[...]}`), is read and written as a log from the next save.
    final kept = log.load(whole: (all) => [for (final id in all['ids'] is List ? all['ids'] as List : const []) if (id is String) MapEntry(id, 1)]);
    final ids = kept.keys.where((id) => _hex(id, 32)).toList();
    // Sorted again by who holds a name now (handles are read first).
    for (final id in ids.length > maxSignsV2 ? ids.sublist(ids.length - maxSignsV2) : ids) {
      (_holdsAName(id) ? _v2Named : _v2Nameless)[id] = true;
    }
  }

  /// Every key kept, as the log writes them when it is written whole: those holding no name first.
  Map<String, Object?> _allV2() => {for (final id in [..._v2Nameless.keys, ..._v2Named.keys]) id: 1};

  /// Writes the keys kept that changed since: appended to the log, off the event loop (kept_log.dart).
  void _saveV2() {
    _v2Saver?.cancel();
    _v2Saver = null;
    unawaited(_v2Log?.flush(standing: keptV2, all: _allV2));
  }

  /// Who a connection is from, for counting what one place does ([newV2AnHour]): where it came through a proxy on this
  /// machine or its private network (Caddy, in front), the last address that proxy put in `X-Forwarded-For` (the one
  /// it saw: anything before it is what the asker said); else the connection's own address, whatever its headers say.
  static String clientOf(InternetAddress? peer, String? forwardedFor) {
    if (peer == null) return '';
    if ((peer.isLoopback || _privateAddress(peer)) && forwardedFor != null) {
      final said = InternetAddress.tryParse(forwardedFor.split(',').last.trim());
      if (said != null) return said.address;
    }
    return peer.address;
  }

  /// Whether [a] is on a private network: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, or IPv6's fc00::/7.
  static bool _privateAddress(InternetAddress a) {
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168);
    if (a.type == InternetAddressType.IPv6) return (b[0] & 0xfe) == 0xfc;
    return false;
  }

  /// The place [address] counts as: an IPv4 address itself (also written as IPv6), an IPv6 address by its first 48 bits,
  /// what one customer of a network is commonly given (whoever has one address there may have all of them).
  static String placeOf(String address) {
    final a = InternetAddress.tryParse(address);
    if (a == null || a.type != InternetAddressType.IPv6) return address;
    final b = a.rawAddress;
    if (b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff) return '${b[12]}.${b[13]}.${b[14]}.${b[15]}';
    return '${[for (var i = 0; i < 6; i += 2) ((b[i] << 8) | b[i + 1]).toRadixString(16)].join(':')}::/48';
  }

  /// What every connection through the hub's door may hold together, waiting to go out or half come in (ws_door.dart,
  /// [WireBudget]): the whole process's unless given one.
  final WireBudget wire;

  /// A circle relay's caps and counts (traffic.dart), carried by [wire]: rooms' shares and history catch-up counted, and
  /// nothing more written to the held store while the drive is nearly full. None on the official relays.
  Traffic? get traffic => wire.traffic;

  /// Whether the held store may be written to now: not while a circle relay's drive is nearly full ([Traffic.diskLow]),
  /// when what comes is held in memory alone.
  bool get _mayStore => !(traffic?.diskLow ?? false);

  /// What rooms keep now, by room id (a read-only room's under its own id), in bytes: for a circle relay's counts.
  Map<String, int> keptByRoom() {
    final out = <String, int>{};
    for (final e in _kept.entries) {
      final id = e.key.startsWith('ro:') ? e.key.substring(3) : e.key;
      out[id] = (out[id] ?? 0) + e.value.bytes;
    }
    return out;
  }

  /// What rooms keep in all, and what is held for people away, in bytes; and when the oldest thing kept came.
  int get keptBytes => _keptBytes;
  int get heldNow => _held;
  DateTime? get oldestKept {
    int? oldest;
    for (final box in [..._kept.values.map((k) => k.frames), ..._mail.values]) {
      if (box.isNotEmpty && (oldest == null || box.first.atMs < oldest)) oldest = box.first.atMs;
    }
    return oldest == null ? null : DateTime.fromMillisecondsSinceEpoch(oldest, isUtc: _now().isUtc);
  }

  /// What an app from before is told when its account signs in with v2 here.
  static const refusedOld = 'This account signs in a newer way now: update Uplink on this device.';

  /// How long the answer to an app from before refused again within the hour waits ([_holdRefusal]), and how many may
  /// wait at once (past that it is answered at once).
  final Duration oldAppHold;
  final int heldRefusalsMost;

  /// The refusals waiting to be said, and when each key's app from before was last refused (50,000 are remembered).
  final Set<Timer> _refusalsHeld = {};
  final LinkedHashMap<String, DateTime> _refusedOldAt = LinkedHashMap();

  /// Whether the refusal to [id]'s app from before is to wait: refused already within the hour, and room to wait.
  bool _holdRefusal(String id) {
    final now = _now();
    final last = _refusedOldAt.remove(id);
    _refusedOldAt[id] = now;
    while (_refusedOldAt.length > 50000) {
      _refusedOldAt.remove(_refusedOldAt.keys.first);
    }
    return last != null && now.difference(last) < const Duration(hours: 1) && _refusalsHeld.length < heldRefusalsMost;
  }

  /// How much is held for everyone together, in bytes, and how many may be connected: a server with a few hundred
  /// megabytes to itself, open to anyone who can make a key, is not to be filled by them.
  ///
  /// A held packet is counted as its bytes and [heldOverhead] more: what holding it costs beside its bytes. Counted
  /// by its bytes alone, one connection sending the smallest packets to made-up names filled several times
  /// [heldBytes] of memory before the count said full.
  final int heldBytes;
  final int maxConnections;
  int _held = 0;

  /// **What is kept is on disk, and memory keeps a few words about each** (audit of 2026-12-11, M13; Matt: "Keep
  /// packets on disk"). With the store on ([keepHeld]) a packet held or kept by a room is written to it and let go of
  /// here: what stays is when it came, how long it is, its number in the store and who put it there ([_Held], about 150
  /// bytes with the store's own note of where it lies), and the packet is read back as it is handed over. [heldBytes]
  /// and [roomKeepBytes] were counts of memory the service never had (a gigabyte and two, under a 300 MB cap); they are
  /// now what the disk may hold, and memory has limits of its own, which fit:
  ///
  /// - [mailMost] packets held for people away and [keptMost] kept by rooms, in all: 250,000 each, some 75 MB of notes
  ///   between them at the very most;
  /// - [keptRoomsMost] rooms with something kept (each costs its name and its token's hash, some 450 bytes);
  /// - [memoryMost] bytes of packets that are in memory alone, held ones half of it at the most and rooms' the rest:
  ///   with the store off (a relay that never asked for it, or one hosted from the app), when a write failed, or while
  ///   a circle relay's drive is nearly full ([_mayStore]). 64 MB unless given another.
  ///
  /// Past them a held packet is refused as ever (`nak` `full`) and a room's oldest go ([_keep]).
  final int memoryMost;
  final int mailMost;
  final int keptMost;
  final int keptRoomsMost;

  /// How many packets are held and how many rooms keep, and the bytes of each kind that are in memory alone.
  int _mailN = 0, _keptN = 0, _memMail = 0, _memKept = 0;

  /// For a test: how many packets are held for people away and kept by rooms, and the bytes of them in memory alone.
  int get heldCount => _mailN;
  int get keptCount => _keptN;
  int get inMemoryAlone => _memMail + _memKept;

  /// What each place has put here that still stands ([_Use]; the place as a number, [_placeNo]): so the one that is
  /// filling the store is the one that pays (audit of 2026-12-11, M10 and M11). Nothing is noted for a place that is
  /// not known (a connection made in this program, a guest whose relay did not say, anything read back at a start).
  final Map<int, _Use> _uses = {};

  /// [place] as a number, to note beside each packet without keeping the text again: 0 for one that is not known
  /// ('' or ending in `|`, as the relays say a guest's when they do not know it).
  static int _placeNo(String place) {
    if (place.isEmpty || place.endsWith('|')) return 0;
    var h = 0xcbf29ce484222325;
    for (final c in place.codeUnits) {
      h = ((h ^ c) * 0x100000001b3) & 0x3fffffffffffffff;
    }
    return h | 1;
  }

  _Use? _useOf(int place) => place == 0 ? null : (_uses[place] ??= _Use());

  void _useDone(int place) {
    final u = _uses[place];
    if (u != null && u.none) _uses.remove(place);
  }

  /// The share of each limit on everything together that one place may fill: a quarter of what may be held for people
  /// away, an eighth of what rooms may keep. Far above an office, a carrier's exit or a Tor exit full of people; one
  /// address making keys cannot fill the rest.
  static const mailShare = 4, keptShare = 8;

  /// The share of one person's mailbox that one sender, or everyone from one place, may fill: three quarters, so there
  /// is always room for someone else's word. What an account sends its own name is not counted (its other devices'
  /// copies, which only it can send).
  static const boxShareOf4 = 3;

  /// What holding one packet costs beside its bytes: its place in a mailbox, the byte array's and the record's own
  /// headers, when it came. Rounded up, so [heldBytes] is never less than the memory it stands for.
  static const heldOverhead = 256;

  static const maxPacket = 64 * 1024;

  /// The longest message the hub reads, in bytes: the longest an app says is a list of 5,000 keys watched or a kept
  /// blob of 256 KB, and this has room to spare. One longer ends the connection before a byte of it is held, and so
  /// does a first message (the hello) of more than 16 KB (ws_door.dart).
  static const maxMessage = 1 << 20;
  /// A month of what is held for someone away, up to 2,000 packets or 8 MB of them (Matt, 2026-12-04: "allow the relay
  /// to keep a backlog of messages for up to 30 days and a reasonable file size limit so all messages can be kept in
  /// sync more cleanly"); a week and 200 packets or 1 MB until then, which a busy account's own copies filled.
  static const mailboxFrames = 2000;
  static const mailboxBytes = 8 << 20;
  static const holdFor = Duration(days: 30);
  /// The most in one room for an app that greets each newcomer to the whole room (every app before `one`): each joining
  /// has everyone there say who they are to everyone, the room's size squared in packets, so such an app comes into a
  /// room only while it has fewer than this. One that greets the newcomer alone ([toRoomOne]) comes in up to [roomMost]
  /// (Matt, 2026-12-09: "Can we set the max connections in one room to a much higher number safely? Some servers can
  /// easily have 500+ users online at once"; the Break Uplink storm found 64 the most anyone saw online in a circle).
  static const maxRoom = 64;
  static const maxRooms = 50000;
  static const maxWatched = 500;
  static const authWait = Duration(seconds: 10);

  /// How many names' last-seen times are kept; the oldest go first.
  static const maxSeen = 200000;

  /// A packet to one person, and one to a room: the first byte of a binary message.
  static const toPeer = 1;
  static const toRoom = 2;

  /// A packet to a room that is kept as well, for whoever joins it later (Matt, 2026-11-18: "I can't see their messages
  /// in spaces within a circle"): the hub kept nothing of a room, so what was written while a phone was closed came to
  /// it only if a member who had it was in the room when it came back. The app marks a space's words, deletions,
  /// roster and description so ([toRoomKept]); each joining device is handed what is kept, sealed as it came, which
  /// the hub cannot read. Handed on as [toRoom], so nothing on the app's side reads another kind.
  static const toRoomKept = 3;

  /// A reaction to a message in a room (Matt, 2026-11-20: "add reactions after done to spaces and circles"): kept as
  /// [toRoomKept] is, handed to everyone in the room, and passed on with this first byte so the apps take nothing but a
  /// reaction from it. At most [maxReaction] bytes. The one thing someone who may not post in a read-only room may send
  /// to everyone there: a reaction is no post, and a packet that small carries no message the apps would show.
  static const toRoomReaction = 4;
  static const maxReaction = 512;

  /// A packet a name sent to itself, handed to one of its own devices that asked for it (`stamp: true` in its hello)
  /// with the device that sent it, as that device said it in its hello: `[7][from, 16 bytes][n][device, n bytes][the
  /// packet]` (GMFB-53: a history goes only to the device that asked for it, which only the hub can vouch for). Every
  /// other connection, and every other packet, is handed [toPeer] as before, byte for byte.
  static const toPeerFromDevice = 7;

  /// A packet to one person that nobody wrote: a profile, a status, what they're playing, a receipt (GMFB-132, tintin:
  /// "on android if there is a new version I get a notification that i have a new message from a friend"). Routed and
  /// held exactly as [toPeer] is, and handed over as [toPeer], byte for byte; but a closed app's look (`peek`) doesn't
  /// count it, and an iPhone isn't woken for it, since there is nothing to read. Held, its frame keeps this first byte,
  /// on disk too, so it is still quiet after a restart. Sent only to a hub whose hello says `quiet`.
  static const toPeerQuiet = 8;

  /// `[9][the room, 16 bytes][to, 16 bytes][the packet]`: to the devices of one in the room alone, handed to them as
  /// anything said in the room is (`[2][the room][from][the packet]`), so an app reads it as it always has; not kept.
  /// What a newcomer is told of who is here goes this way, once from each, rather than to the whole room from each.
  static const toRoomOne = 9;

  /// [frame] (a [toPeer] frame) with the device that sent it put in ([toPeerFromDevice]).
  static Uint8List stamped(Uint8List frame, String device) {
    final d = utf8.encode(device);
    return Uint8List.fromList([toPeerFromDevice, ...frame.sublist(1, 17), d.length, ...d, ...frame.sublist(17)]);
  }

  /// The frame [to] is handed of [frame], a packet its name sent itself from [device]: stamped where it asked to be.
  static Uint8List _forDevice(_End to, Uint8List frame, String? device) {
    // A quiet packet held is handed over as any other ([toPeerQuiet]).
    if (frame.isNotEmpty && frame[0] == toPeerQuiet) frame = Uint8List.fromList([toPeer, ...frame.sublist(1)]);
    return to.stamps && device != null && device.isNotEmpty ? stamped(frame, device) : frame;
  }

  /// What a room keeps: its newest [roomKeepFrames] and [roomKeepBytesEach], none older than [roomKeepFor], [roomKeepBytes]
  /// in all at most (2 GB unless the hub is given less: a relay hosted from the app keeps far less, in the app's memory).
  /// A month of a space, up to 5,000 packets or 32 MB (Matt, 2026-12-04, as [holdFor]); 300 packets and a week until
  /// then, which a busy General's reactions and edits overran in a day.
  static const roomKeepFrames = 5000;
  static const roomKeepBytesEach = 32 << 20;
  static const roomKeepFor = Duration(days: 30);
  final int roomKeepBytes;

  /// Kept packets by room, with the hash of the room's token, so only one who knows it is handed them.
  final Map<String, _KeptBox> _kept = {};
  int _keptBytes = 0;

  /// What a device joining is handed of a room's kept [frames] at [now]: what came after the time it last joined
  /// (`after`, the `at` its last join was told), as far back as the room keeps; a device that says none (a build from
  /// before the month's keep) only the newest [legacyKeptFrames], as many as a room kept then, not a month of it on every
  /// join. Which they are, not the packets themselves: those are read as they are handed over ([_handOver]).
  static List<_Held> keptFor(List<_Held> frames, DateTime now, Object? after) {
    final cutoff = now.subtract(roomKeepFor).millisecondsSinceEpoch;
    if (after is int && after >= 0) {
      return [for (final h in frames) if (h.atMs > cutoff && h.atMs > after) h];
    }
    final out = <_Held>[];
    for (final h in frames.reversed) {
      if (h.atMs <= cutoff || out.length >= legacyKeptFrames) break;
      out.add(h);
    }
    return out.reversed.toList();
  }

  /// What a join that says no `after` is handed at most (see [keptFor]).
  static const legacyKeptFrames = 300;

  /// How many packets [room] keeps, for a test.
  int keptIn(String room) => _kept[room]?.frames.length ?? 0;

  /// Adds [frame] to what the room kept under [name] keeps. A room whose token changed (another [hash]) starts again
  /// with nothing, so what was kept under the old token is never handed to holders of the new one. [at]: one another
  /// relay passed as its copy, kept at the time it was kept there. [place]: where whoever sent it is ([_placeNo]).
  ///
  /// **Who pays when the store is full** (audit of 2026-12-11, M10: the room with the most packets lost its oldest,
  /// so a stranger filling rooms of their own with a few large packets each emptied the busiest room there was). A
  /// room over its own limits loses its own oldest, as ever. Over a limit on everything together:
  /// - a place that has itself put in more than its share ([keptShare]) keeps nothing more until what it put has
  ///   gone: its packet is passed on to the room as ever, and not kept;
  /// - else the room that keeps the most **bytes** loses its oldest: never a small room before a large one.
  /// And a new room, where as many keep something as may ([keptRoomsMost]) or its place began its share of them, is
  /// not kept at all: nothing of anyone's is put out for it.
  void _keep(String name, String hash, Uint8List frame, {DateTime? at, int place = 0}) {
    var box = _kept[name];
    if (box != null && box.hash != hash) {
      _dropBox(name, box);
      box = null;
    }
    final use = _useOf(place);
    if (box == null) {
      if (_kept.length >= keptRoomsMost || (use != null && use.keptRooms >= keptRoomsMost ~/ keptShare)) {
        _useDone(place);
        return;
      }
      box = _kept[name] = _KeptBox(hash, place);
      use?.keptRooms++;
    }
    final cost = frame.length;
    // The place that is filling a full store keeps no more.
    if (use != null && (_keptBytes + cost > roomKeepBytes || _keptN >= keptMost) && (use.keptBytes > roomKeepBytes ~/ keptShare || use.keptN > keptMost ~/ keptShare)) {
      if (box.frames.isEmpty) _dropBox(name, box);
      _useDone(place);
      return;
    }
    // Reactions are half of what a room keeps at the most: one more puts out the oldest reaction, never a post
    // (audit of 2026-12-11, L10: anyone in a read-only room emptied it of its owner's posts with 5,000 reactions).
    if (frame[0] == toRoomReaction && box.reactions >= roomKeepFrames ~/ 2) {
      final oldest = box.frames.indexWhere((h) => h.first == toRoomReaction);
      if (oldest >= 0) _keptOut(box, 1, oldest);
    }
    final h = _Held(frame, at ?? _now(), place: place);
    h.seq = _mayStore ? _store?.addKept(name, hash, h.at, frame) ?? 0 : 0;
    // A copy for the room's circle's relays; never one this relay was itself passed ([keepCopy]).
    if (at == null) circles?.kept(name, hash, frame, h.at);
    _keptIn(box, h);
    _trimRoom(box);
    _trimKept();
  }

  /// [h] among what [box] keeps, counted; its packet let go of where the store has it.
  void _keptIn(_KeptBox box, _Held h) {
    if (h.seq != 0) {
      h.frame = null;
    } else if (h.frame != null) {
      _memKept += h.length;
      box.mem += h.length;
    }
    box.frames.add(h);
    if (h.first == toRoomReaction) box.reactions++;
    box.bytes += h.length;
    _keptBytes += h.length;
    _keptN++;
    final use = _useOf(h.place);
    if (use != null) {
      use.keptBytes += h.length;
      use.keptN++;
    }
  }

  /// The first [n] of what [box] keeps (or the [n] from [from] on) are gone: uncounted, and off the disk.
  void _keptOut(_KeptBox box, int n, [int from = 0]) {
    for (var i = from; i < from + n; i++) {
      final h = box.frames[i];
      if (h.first == toRoomReaction) box.reactions--;
      box.bytes -= h.length;
      _keptBytes -= h.length;
      _keptN--;
      if (h.frame != null) {
        _memKept -= h.length;
        box.mem -= h.length;
      }
      final use = _uses[h.place];
      if (use != null) {
        use.keptBytes -= h.length;
        use.keptN--;
        if (use.none) _uses.remove(h.place);
      }
      _unstore(h);
    }
    box.frames.removeRange(from, from + n);
  }

  /// A room keeps nothing any more: it is forgotten.
  void _dropBox(String name, _KeptBox box) {
    _keptOut(box, box.frames.length);
    if (!identical(_kept[name], box)) return;
    _kept.remove(name);
    final use = _uses[box.by];
    if (use != null) {
      use.keptRooms--;
      if (use.none) _uses.remove(box.by);
    }
  }

  /// A room's own limits: its newest [roomKeepFrames] and [roomKeepBytesEach].
  void _trimRoom(_KeptBox box) {
    var n = 0, bytes = box.bytes;
    while (box.frames.length - n > roomKeepFrames || (bytes > roomKeepBytesEach && box.frames.length - n > 1)) {
      bytes -= box.frames[n++].length;
    }
    if (n > 0) _keptOut(box, n);
  }

  /// The limits on everything rooms keep together: the room that keeps the most bytes loses its oldest (see [_keep]),
  /// a little more than is needed at a time, so the largest is not looked for again with every packet.
  void _trimKept() {
    while ((_keptBytes > roomKeepBytes || _keptN > keptMost) && _kept.isNotEmpty) {
      final biggest = _kept.entries.reduce((a, b) => a.value.bytes >= b.value.bytes ? a : b);
      final box = biggest.value;
      if (box.frames.isEmpty) {
        _dropBox(biggest.key, box);
        continue;
      }
      final bytesTo = roomKeepBytes - min(roomKeepBytes ~/ 64, 1 << 20), countTo = keptMost - min(keptMost ~/ 64, 1024);
      var n = 0, bytes = _keptBytes, count = _keptN;
      while (n < box.frames.length && (bytes > bytesTo || count > countTo)) {
        bytes -= box.frames[n++].length;
        count--;
      }
      _keptOut(box, n);
      if (box.frames.isEmpty) _dropBox(biggest.key, box);
    }
    // What is in memory alone: the room with the most of it loses its oldest that are.
    while (_memKept > memoryMost - _memMail && _kept.isNotEmpty) {
      final biggest = _kept.entries.reduce((a, b) => a.value.mem >= b.value.mem ? a : b);
      final box = biggest.value;
      if (box.mem == 0) break;
      // Up to the first that is in memory, and it: a room's oldest are those on disk, which go with it.
      var n = 0;
      while (n < box.frames.length && box.frames[n].frame == null) {
        n++;
      }
      _keptOut(box, min(n + 1, box.frames.length));
      if (box.frames.isEmpty) _dropBox(biggest.key, box);
    }
  }

  /// [h] is no longer held: off the disk too, where it was kept there, and its packet let go of.
  void _unstore(_Held h) {
    if (h.seq != 0) _store?.drop(h.seq);
    h.seq = 0;
    if (h.frame != null && h.mail) _memMail -= h.length;
    h.frame = null;
  }

  /// [h] into a mailbox, counted; and out of one (handed over, expired, or its account moved).
  void _mailIn(_Held h) {
    _held += h.cost;
    _mailN++;
    final use = _useOf(h.place);
    if (use != null) {
      use.mailCost += h.cost;
      use.mailN++;
    }
  }

  void _mailOut(_Held h) {
    _held -= h.cost;
    _mailN--;
    final use = _uses[h.place];
    if (use != null) {
      use.mailCost -= h.cost;
      use.mailN--;
      if (use.none) _uses.remove(h.place);
    }
  }

  /// The packets of [items], in their order, read from the store where they are there alone ([HeldStore.read]: a
  /// segment at a time); null for one that is gone since (pushed out of its room, or a record that can't be read).
  List<Uint8List?> _read(List<_Held> items) {
    final need = [for (final h in items) if (h.frame == null && h.seq != 0) h.seq];
    final got = need.isEmpty ? const <int, Uint8List>{} : (_store?.read(need) ?? const <int, Uint8List>{});
    return [for (final h in items) h.frame ?? (h.seq == 0 ? null : got[h.seq])];
  }

  /// Reads back what the store kept ([keepHeld]), under the limits as they are now: anything past [holdFor] (or a
  /// room's [roomKeepFor]), or past [mailboxFrames], [mailboxBytes], [heldBytes] or the limits on everything together,
  /// is dropped, from the disk too. Only what is known about each is read, never the packets (audit of 2026-12-11,
  /// M13: a start read every packet kept into memory, three gigabytes allowed where the service has 300 MB).
  void _loadHeld() {
    final store = _store;
    if (store == null) return;
    store.load(frames: false, items: false);
    final since = store.cleanSince;
    if (since != null && since <= _started.millisecondsSinceEpoch) _started = DateTime.fromMillisecondsSinceEpoch(since, isUtc: _started.isUtc);
    final cutoff = _now().subtract(holdFor).millisecondsSinceEpoch, keptCutoff = _now().subtract(roomKeepFor).millisecondsSinceEpoch;
    // Each mailbox's and each room's, as the files have them; then in the order they were kept.
    final mail = <String, List<_Held>>{};
    final kept = <String, ({String hash, List<_Held> frames})>{};
    // The few a room kept under another token's hash than the first read of it (a token changed, and the relay
    // killed before the old ones were off the disk).
    final under = Map<_Held, String>.identity();
    store.each((s) {
      final h = s.isMail ? _Mail.stored(s.seq, s.at.millisecondsSinceEpoch, s.length, s.first, byDevice: s.byDevice, from: s.from) : _Held.stored(s.seq, s.at.millisecondsSinceEpoch, s.length, s.first);
      if (s.isMail) {
        s.at.millisecondsSinceEpoch > cutoff ? (mail[s.to!] ??= []).add(h) : _unstore(h);
        return;
      }
      if (s.at.millisecondsSinceEpoch <= keptCutoff || !_hex(s.hash, 64)) return _unstore(h);
      final box = kept[s.room!];
      if (box == null) {
        kept[s.room!] = (hash: s.hash!, frames: [h]);
      } else {
        box.frames.add(h);
        if (box.hash != s.hash) under[h] = s.hash!;
      }
    });
    for (final e in kept.entries) {
      final frames = e.value.frames..sort((a, b) => a.seq.compareTo(b.seq));
      // A room whose token changed starts again from there, as it did when it was kept: what the newest was kept under.
      final hash = under[frames.last] ?? e.value.hash;
      if (_kept.length >= keptRoomsMost) {
        frames.forEach(_unstore);
        continue;
      }
      final box = _kept[e.key] = _KeptBox(hash, 0);
      for (final h in frames) {
        (under[h] ?? e.value.hash) == hash ? _keptIn(box, h) : _unstore(h);
      }
      _trimRoom(box);
      if (box.frames.isEmpty) _dropBox(e.key, box);
    }
    _trimKept();
    for (final e in mail.entries) {
      final frames = e.value..sort((a, b) => a.seq.compareTo(b.seq));
      final box = <_Held>[];
      var size = 0;
      for (final h in frames) {
        if (box.length >= mailboxFrames || size + h.length > mailboxBytes || _held + h.cost > heldBytes || _mailN >= mailMost) {
          _unstore(h);
          continue;
        }
        box.add(h);
        size += h.length;
        _mailIn(h);
      }
      if (box.isNotEmpty) _mail[e.key] = box;
    }
  }

  /// Who is here, by name: every device signed in under it (Matt, 2026-11-18: "I want desktop to be able to run
  /// standalone for internal friends and circles ... even if the desktop is linked": a phone and its computer, one
  /// identity, both here). Each says which device it is (`device` in its hello); a connection from the same device
  /// takes its place, as one name's connection always did. An app from before says none, and takes the place of any
  /// other that said none.
  final Map<String, List<_End>> _here = {};

  /// The most devices here under one name at once; one more takes the place of the longest here.
  static const maxDevices = 8;

  bool _isHere(String id) => _here[id]?.isNotEmpty ?? false;

  /// Whether [id] has signed in here: here now, seen since the hub started, holding a username, or having given its
  /// own home record here. What another relay passes on is kept only for such a name (federation.dart).
  bool _knows(String id) => _isHere(id) || _seen.containsKey(id) || (handles?.holdsAName(id) ?? false) || (federation?.homes.isOwn(id) ?? false);

  /// The numbers this hub made up for the hellos it is still waiting on, in hex: how this relay knows itself when it
  /// dials an address and finds its own hub there (federation.dart).
  final Set<String> _nonces = {};

  /// [id] chose how they are shown (GMFB-34): told to whoever watches them, once a change.
  void _setMode(String id, String said) {
    final mode = said == 'busy' || said == 'invisible' ? said : '';
    final was = _mode[id] ?? '';
    if (mode == was || !_present(id)) return;
    if (mode.isEmpty) {
      _mode.remove(id);
    } else {
      _mode[id] = mode;
    }
    final watchers = [...?_watching[id]];
    final at = _now().millisecondsSinceEpoch;
    if (mode == 'invisible') {
      // Gone, to watchers, as of now; last seen not moved on while hidden.
      _keepSeen(id, at);
      for (final w in watchers) {
        _tell(w.ws, {'went': id, 'at': at});
      }
      return;
    }
    for (final w in watchers) {
      if (was == 'invisible') {
        _tell(w.ws, {'came': id});
        if (_awaySince.containsKey(id)) _tell(w.ws, {'away': id, 'is': true, 'at': _awaySince[id]});
      }
      if ((was == 'busy') != (mode == 'busy')) _tell(w.ws, {'busy': id, 'is': mode == 'busy'});
    }
  }

  /// Whether every device here under [id] has the app put away: away, under a name with several devices here, is
  /// every one of them away, and only then is the name told as away.
  bool _allAway(String id) => _presentEnds(id).every((e) => e.away);

  /// [_mail]: packets held for each name that is away. [_rooms]: every room someone is in, by its key ([_keyOf]).
  /// [_watching]: for each watched name, the connections to tell when it comes, goes or is put away.
  final Map<String, List<_Held>> _mail = {};
  final Map<String, _Room> _rooms = {};
  final Map<String, Set<_End>> _watching = {};

  /// When each name that has gone was last using the app (ms since 1970), oldest first.
  final Map<String, int> _seen = {};

  /// Those here with the app put away, and since when.
  final Map<String, int> _awaySince = {};

  /// How each person here chose to be shown, where not plainly: 'busy' or 'invisible' (GMFB-34).
  final Map<String, String> _mode = {};

  /// Here and not hiding: what watchers are told.
  bool _shown(String id) => _present(id) && _mode[id] != 'invisible';

  void _keepSeen(String id, int at) {
    _seen.remove(id);
    _seen[id] = at;
    while (_seen.length > maxSeen) {
      _seen.remove(_seen.keys.first);
    }
  }

  /// When [id] was last seen, for a test.
  int? seenOf(String id) => _seen[id];

  /// Who is looking at a room without being in it (a voice channel's list: who is connected), by room, with the hash
  /// of the token each looked with. Told who is in it now and whenever that changes; a wrong token is told nothing.
  final Map<String, Map<_End, String>> _lookers = {};
  // The most rooms one connection may look at.
  static const maxLooks = 200;
  Timer? _sweeper;
  Timer? _roomChecker;

  // Open WebSockets, signed in or not yet: what maxConnections is held against. `connected` counts the signed in.
  int _open = 0;
  int get connected => _here.values.fold(0, (n, l) => n + l.length);

  /// How much is held for people who are away, in bytes.
  int get holding => _held;
  int get rooms => _rooms.length;
  // How many packets are held for [id].
  int heldFor(String id) => _mail[id]?.length ?? 0;

  /// How much held for [id] someone wrote to them: what a closed app's look is told. What the account's own devices
  /// sent its name (a copy of a message sent, kept for its other devices) is left out (GMFB-118, tintin: "I get a
  /// notification on android that I have a new message, when I send a message to a user in DM"), and so is a packet
  /// nobody wrote ([toPeerQuiet], GMFB-132).
  int toRead(String id) {
    final cutoff = _now().subtract(holdFor);
    return (_mail[id] ?? const <_Held>[]).where((h) => h.at.isAfter(cutoff) && h.byDevice == null && !h.quiet).length;
  }

  /// Loads what each part keeps on disk, and every ten minutes drops what has grown old here and in each of them.
  void start() {
    moves.load();
    handles?.load();
    _loadV2();
    _loadPass();
    _loadHeld();
    invites?.load();
    words?.load();
    accounts?.load();
    // What a restart missed of a window closing: settled now, and every ten minutes after.
    moves.settle();
    federation?.start();
    _roomChecker ??= Timer.periodic(const Duration(seconds: 30), (_) {
      final moved = checkRoomHome();
      if (moved > 0) print('rooms: $moved connection(s) were not where their rooms are, closed to come back to them');
    });
    _sweeper ??= Timer.periodic(const Duration(minutes: 10), (_) {
      sweep();
      moves.settle();
      moves.save();
      handles?.sweep();
      accounts?.sweep();
      accounts?.save();
      words?.sweep();
      final i = invites;
      if (i != null) unawaited(i.sweep());
    });
  }

  /// Writes what each part keeps and closes every connection. Held and kept packets go with it, unless [keepHeld]
  /// keeps them on disk, where the next start reads them back.
  void stop() {
    // Read before federation stops: what waits for another relay lives in memory alone.
    final nothingInMemoryAlone = (federation?.waiting ?? 0) == 0;
    _sweeper?.cancel();
    _sweeper = null;
    _roomChecker?.cancel();
    _roomChecker = null;
    for (final t in _refusalsHeld) {
      t.cancel();
    }
    _refusalsHeld.clear();
    _v2Saver?.cancel();
    _v2Saver = null;
    _v2Log?.flushNow(standing: keptV2, all: _allV2);
    _passSaver?.cancel();
    _passSaver = null;
    _passLog?.flushNow(standing: _passKnown.length, all: _allPass);
    moves.save();
    handles?.save();
    moves.flush();
    pushes?.flush();
    invites?.save();
    words?.save();
    accounts?.save();
    federation?.stop();
    for (final end in _here.values.expand((l) => l).toList()) {
      end.ws.close(WebSocketStatus.goingAway);
    }
    // After the connections: what was being handed over and not written is held again, and stays on the disk. The
    // start is carried over only where nothing held lived in memory alone (another relay's queue does).
    _store?.close(since: nothingInMemoryAlone ? _started.millisecondsSinceEpoch : null);
  }

  static final _hexOnly = RegExp(r'^[0-9a-f]+$');
  static bool _hex(Object? text, int length) => text is String && text.length == length && _hexOnly.hasMatch(text);
  static List<int> _unhex(String text) => [for (var i = 0; i + 1 < text.length; i += 2) int.parse(text.substring(i, i + 2), radix: 16)];

  /// Whether [a] and [b] are the same bytes, looked at whole whatever they are: how long it takes says nothing of where
  /// they differ.
  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  /// The name a public key is known by here.
  static String nameOf(List<int> publicKey) => hexOf(sha256(publicKey).sublist(0, 16));

  /// What a read-only room's name is made from: these words, then 16 bytes only its members know (from the space's
  /// seed), then the circle owner's public key (33 bytes).
  static const anchorWords = 'ghost-ro|';

  /// The name of the read-only room made from [base] for the circle owner [owner].
  static String anchoredName(List<int> base, List<int> owner) => hexOf(sha256([...utf8.encode(anchorWords), ...base, ...owner]).sublist(0, 16));

  /// What an admins-only room's name is made from instead (Matt, 2026-12-01: "make the relay enforce it too", of a
  /// circle's voice space only its admins may come into): the same, under words of its own, so no room's name is both.
  static const adminWords = 'ghost-adm|';

  /// The name of the admins-only room made from [base] for the circle owner [owner]: only the owner and the admins they
  /// signed come into it ([_join]).
  static String adminsOnlyName(List<int> base, List<int> owner) => hexOf(sha256([...utf8.encode(adminWords), ...base, ...owner]).sublist(0, 16));

  /// What the circle's owner signs for generation [gv] of its admin list (CircleManifest.grantsMessage in the app).
  static List<int> grantsMessage(String owner, int gv, Map<String, String> grants) =>
      utf8.encode('ghost-circle grants|$owner|$gv|${jsonEncode(Map.fromEntries(grants.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))}');

  /// What the owner signs to make [id] an admin (CircleManifest.grantMessage in the app).
  static List<int> grantMessage(String owner, String id) => utf8.encode('ghost-circle admin|$owner|$id');

  /// The most admins a read-only room's list is read for.
  static const maxGrants = 200;

  /// The key a room is kept under: a read-only room's apart from an ordinary one of the same name.
  static String _keyOf(String name, bool anchored) => anchored ? 'ro:$name' : name;
  static String _nameOf(String key) => key.startsWith('ro:') ? key.substring(3) : key;

  /// The room [e] is in by [name]: its read-only one where it joined that.
  String _keyIn(_End e, String name) => e.rooms.contains('ro:$name') ? 'ro:$name' : name;

  /// Who may post in a read-only room, for a test.
  Set<String>? writersIn(String name) => _rooms['ro:$name']?.writers;

  /// Who is in an admins-only room, for a test.
  Set<String>? membersOfAdminsOnly(String name) => _rooms['ro:$name']?.only == true ? _rooms['ro:$name']!.members.keys.toSet() : null;

  /// The room a look at [name] is told of: the ordinary one of that name, or an admins-only one (whose call everyone in
  /// the circle may see from outside, as they may see who is in any other).
  _Room? _looked(String name) => _rooms[name] ?? (_rooms['ro:$name']?.only == true ? _rooms['ro:$name'] : null);

  /// Puts out of admins-only [room] (kept under [key]) everyone its admin list no longer names: an admin taken away.
  void _onlyAdmins(String key, _Room room) {
    if (!room.only) return;
    for (final id in room.members.keys.toList()) {
      if (room.writers.contains(id)) continue;
      for (final d in [...?room.members[id]]) {
        _tell(d.ws, {'room': _nameOf(key), 'out': 'admins only'});
        _leave(d, key);
      }
    }
  }

  /// Takes the admin list [ro] carries for [room]: a newer generation signed by the owner replaces what is kept; a
  /// circle from before generations (0) adds each grant that checks out. Anything that doesn't check out is passed over.
  ///
  /// **What checking costs** (audit of 2026-12-11, M9: a list of 200 made-up grants cost 200 signature checks, some
  /// three quarters of a second of the relay's one thread, as often as any connection sent one). A signature found
  /// good is remembered ([_grantOk]), so the same list said by each member of a circle, in each of its rooms, is
  /// checked once; someone already let post is not checked again; and each connection, and each place, has an
  /// allowance of checks not made before ([grantChecks], [grantChecksPlace]). A list there is no allowance for is
  /// passed over whole, never taken in part, and taken when it is said again later.
  void _takeGrants(_Room room, Map ro, _End by) {
    final owner = room.owner;
    if (owner == null) return;
    final gv = ro['gv'] is int ? ro['gv'] as int : 0;
    final raw = ro['g'] is Map ? ro['g'] as Map : const {};
    final grants = <String, String>{
      for (final e in raw.entries.take(maxGrants))
        if (_hex(e.key, 32) && _hex(e.value, 128)) e.key as String: e.value as String,
    };
    bool known(String id) => _grantOk['$owner|$id'] == grants[id];
    bool granted(String id) {
      if (known(id)) return true;
      try {
        if (!P256.verify(_unhex(owner), grantMessage(owner, id), _unhex(grants[id]!))) return false;
      } catch (_) {
        return false;
      }
      _grantGood('$owner|$id', grants[id]!);
      return true;
    }

    if (gv > 0) {
      if (gv <= room.gv || !_hex(ro['gs'], 128) || raw.length > maxGrants) return;
      final message = grantsMessage(owner, gv, grants);
      final listKey = '$owner|$gv|${ro['gs']}', digest = hexOf(sha256(message));
      final listKnown = _grantOk[listKey] == digest;
      if (!_mayCheck(by, (listKnown ? 0 : 1) + grants.keys.where((id) => !known(id)).length)) return;
      if (!listKnown) {
        try {
          if (!P256.verify(_unhex(owner), message, _unhex(ro['gs'] as String))) return;
        } catch (_) {
          return;
        }
        _grantGood(listKey, digest);
      }
      room.gv = gv;
      room.writers
        ..clear()
        ..add(room.ownerId)
        ..addAll(grants.keys.where(granted));
    } else if (room.gv <= 0) {
      room.gv = 0;
      for (final id in grants.keys) {
        if (room.writers.contains(id)) continue;
        if (!known(id) && !_mayCheck(by, 1)) break;
        if (granted(id)) room.writers.add(id);
      }
    }
  }

  /// Signatures of circle owners found good: `owner|id` to the grant's signature, `owner|generation|signature` to the
  /// hash of the list it signs. The [grantsKnown] used last.
  final LinkedHashMap<String, String> _grantOk = LinkedHashMap();
  static const grantsKnown = 20000;

  void _grantGood(String key, String value) {
    _grantOk.remove(key);
    _grantOk[key] = value;
    while (_grantOk.length > grantsKnown) {
      _grantOk.remove(_grantOk.keys.first);
    }
  }

  /// The checks of signatures not seen before that one connection, and everyone at one place, may ask for: so many at
  /// once, and so many more each second. A person in a hundred circles' rooms, the first into each after the relay
  /// started, asks for a few hundred, once.
  static const grantChecks = 400, grantChecksASecond = 5, grantChecksPlace = 2000, grantChecksPlaceASecond = 20;
  final Map<String, _Allowance> _checksBy = {};

  /// Whether [e] may have [n] more signatures checked now; they are counted where it may.
  bool _mayCheck(_End e, int n) {
    if (n == 0) return true;
    final now = _now().millisecondsSinceEpoch;
    final place = _placeKnown(e.place) ? (_checksBy[e.place] ??= _Allowance(grantChecksPlace.toDouble(), now)) : null;
    if (_checksBy.length > 20000) _checksBy.removeWhere((_, a) => a.full(now, grantChecksPlaceASecond, grantChecksPlace));
    if (!e.checks.has(n, now, grantChecksASecond, grantChecks) || (place != null && !place.has(n, now, grantChecksPlaceASecond, grantChecksPlace))) return false;
    e.checks.have -= n;
    place?.have -= n;
    return true;
  }

  /// Whether [place] is one that limits for a place are kept for: known (not '' or ending `|`, as a guest's is said when
  /// its relay doesn't know it), and not this machine itself (a proxy in front that names nobody: everyone would be one
  /// place).
  static bool _placeKnown(String place) => place.isNotEmpty && !place.endsWith('|') && place != '127.0.0.1' && place != '0:0:0::/48';

  void _say(String what) {
    // Never an address, never a whole name.
    if (verbose) stdout.writeln('${_now().toIso8601String()} hub $what');
  }

  /// Says [what] to [ws] as JSON, where there is one and it is still open.
  void _tell(HubSocket? ws, Map<String, Object?> what) {
    if (ws == null || !ws.isOpen) return;
    try {
      ws.add(jsonEncode(what));
    } catch (_) {}
  }

  /// Takes a connection that asked for the hub (the relay hands over any address ending in `/hub`).
  ///
  /// The hub says `{hello: <its number, hex>}`; the app answers `{id, key, sig, device?, peek?}` and is told
  /// `{ok, held}` and handed what was held for it. After that a binary message is a packet ([_packet]) and a text one
  /// is JSON, known by its key: `ping`, `push` (pushes.dart), `dir` (accounts, invite words, invites, handles, in that
  /// order), `watch`, `mode`, `away`, `join`, `anchor`, `leave`, `look`, `unlook`. Close codes: 4400 bad hello, 4401 no hello
  /// in time, 4409 replaced by a newer connection of the same device.
  Future<void> accept(HttpRequest request) async {
    if (_open >= maxConnections) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    // Where it is from, read before the upgrade: a request with two X-Forwarded-For lines, read as one, would throw
    // after the 101 and leave a connection nothing is said on (found in the second review, 2026-11-23). The last line
    // is the proxy's own.
    final from = placeOf(clientOf(request.connectionInfo?.remoteAddress, trustsProxy ? request.headers['x-forwarded-for']?.last : null));
    final WebSocket ws;
    try {
      // No compression: a message is held whole before its length is looked at, and a deflated one of a few hundred
      // kilobytes opens out to hundreds of megabytes (found in review, 2026-11-22). Sealed packets don't shrink anyway.
      // And a ceiling on a message's length in front of the parser, for one sent as it is (ws_door.dart).
      final up = await upgradeGuarded(request, most: maxMessage, budget: wire, place: _placeKnown(from) ? from : '');
      if (up == null) return;
      ws = up;
    } catch (_) {
      return;
    }
    ws.pingInterval = const Duration(seconds: 30);
    attach(_WebSocketHubSocket(ws), from: from);
  }

  /// Takes a connection whatever carries it: the WebSocket [accept] upgraded, or any other [HubSocket] (one made in
  /// this very program, another relay's, a peer-to-peer stream). It is said hello to and heard from then on, as a
  /// WebSocket always was. [maxConnections] counts these too: one more than that is closed at once (4503, "full").
  /// [own]: the keeper's own app, in memory in the same program (the app's lib/relay_host), which is never asked for the
  /// pass phrase, so nothing a stranger does can refuse it.
  ///
  /// [reachedAs]: how the app at the far end names this relay's place (the node id its Direct connection came in at; the
  /// relay's name in memory): the hello carries this relay's signature over it and the connection's number
  /// (`"relaySig"`, [Federation.signReached]), where it has a key.
  void attach(HubSocket socket, {String from = '', bool own = false, String? reachedAs}) {
    // One place holds a quarter of the connections there may be, at the most (audit of 2026-12-11, M15: one address
    // took them all, and everyone else was answered 503).
    final placed = _placeKnown(from);
    if (_open >= maxConnections || (placed && (_openBy[from] ?? 0) >= max(1, maxConnections ~/ 4))) {
      socket.close(4503, 'full');
      return;
    }
    _open++;
    if (placed) _openBy[from] = (_openBy[from] ?? 0) + 1;
    var counted = true;
    // Refused, or its hello waiting its turn: nothing more it says is read as a hello (M15: a connection already
    // refused had the signature of every further hello it sent checked, twenty for one connection).
    var refused = false;
    Timer? turn;
    // The hub's number: made fresh for each connection, so a signature heard once signs nobody in again.
    final nonce = [for (var i = 0; i < 32; i++) _random.nextInt(256)];
    final number = hexOf(nonce);
    _nonces.add(number);
    _End? end;
    final waiting = Timer(authWait, () {
      if (end == null) socket.close(4401, 'no hello');
    });
    // `peek`: this hub knows a look (below), so a closed app's check can sign in without being handed anything; a
    // hub from before would hand it all over, and the check does not sign in to one that does not say so.
    // `react`: this hub takes reactions ([toRoomReaction]); an app sends them as kept packets to one that doesn't say so.
    // `relay`: this relay's own name and key, where it has them (federation.dart); an app from before passes over it.
    // `v2`: this hub takes a sign-in bound to the host it is reached at ([greetingV2]); said only where its names are
    // known, and an app from before passes over it.
    // `hosted` and `pass`: this hub runs in someone's app ([hosted]), and asks for a pass phrase ([asksPass]); each said
    // only where it is so, and an app from before passes over both.
    final reachedSig = reachedAs == null ? null : federation?.signReached(nonce, reachedAs);
    _tell(socket, {'hello': hexOf(nonce), 'peek': true, 'react': true, 'adm': true, 'quiet': true, 'one': true, 'relay': ?federation?.card, if (reachedSig != null) 'relaySig': base64Encode(reachedSig), if (names.isNotEmpty) 'v2': true, if (hosted) 'hosted': true, if (hops) 'hop': true, 'onion': ?onion, 'place': ?place?.toJson(), if (_pass != null) 'pass': true, if (_pass != null) 'salt': passSalt});

    // Another relay's link, once its hello has come in place of an app's: what it says from then on is federation's.
    FedEnd? link;

    // This connection has ended: out of its rooms, looks and watches, and, where it was the name's last device here,
    // those watching the name are told it went and when it was last using the app.
    void leave() {
      waiting.cancel();
      _nonces.remove(number);
      turn?.cancel();
      if (counted) {
        counted = false;
        _open--;
        if (placed) {
          final n = (_openBy[from] ?? 1) - 1;
          n > 0 ? _openBy[from] = n : _openBy.remove(from);
        }
      }
      link?.gone();
      link = null;
      final e = end;
      if (e == null) return;
      end = null;
      _outOfRooms(e);
      final away = e.awayAs;
      final over = e.awayOver;
      if (away != null && _awayEnds.remove(away) != null && over != null) federation?.roomEnded(away, over: over);
      for (final id in e.watches.toList()) {
        final set = _watching[id];
        set?.remove(e);
        if (set != null && set.isEmpty) _watching.remove(id);
      }
      handles?.went(e.id, e.tell);
      accounts?.went(e.id, e.tell);
      final list = _here[e.id];
      if (list == null || !list.remove(e)) return; // replaced by a newer connection from the same device
      if (list.isEmpty) _here.remove(e.id);
      _stillHereOrGone(e.id);
      if (_present(e.id)) return;
      _say('${e.id.substring(0, 6)} left');
    }

    late final void Function(Object? data, {bool paced}) heard;
    heard = (data, {paced = false}) {
      final other = link;
      if (other != null) return other.heard(data);
      final e = end;
      if (e == null) {
        if (refused || (turn != null && !paced)) return;
        // The first thing said: who this is, and the hub's number signed with their key.
        Map? hello;
        try {
          hello = data is String ? jsonDecode(data) as Map : null;
        } catch (_) {}
        // Not an app but another relay (`"fed": 1`): federation's to answer, where this hub has it on. One with none, or
        // with it off, answers as it always answered a hello it could not read.
        final fed = federation;
        if (fed != null && fed.on && hello != null && hello['fed'] == 1) {
          waiting.cancel();
          _nonces.remove(number);
          link = fed.incoming(socket, hello, nonce, from: from);
          return;
        }
        List<int>? key, sig;
        try {
          key = base64Decode(hello?['key'] as String);
          sig = base64Decode(hello?['sig'] as String);
        } catch (_) {}
        final id = hello?['id'];
        void bad([String why = 'bad hello', bool counts = true]) {
          refused = true;
          if (counts) _helloFailed(from);
          _tell(socket, {'ok': false, 'err': why});
          socket.close(4400, 'bad hello');
        }

        if (key == null || sig == null || !_hex(id, 32) || nameOf(key) != id) return bad();
        // A place that has sent many hellos that did not check out has its next ones checked one at a time, a little
        // apart ([_helloTurn]); each waits its turn, and one that would wait too long is refused.
        if (!paced) {
          final wait = _helloTurn(from);
          if (wait == null) return bad('busy', false);
          if (wait > Duration.zero) {
            turn = Timer(wait, () {
              if (socket.isOpen) heard(data, paced: true);
            });
            return;
          }
        }
        turn = null;
        // An identity that moved: refused with the move, so an honest device of the person that was away learns of it,
        // and a copied one is shut out (docs/COMPROMISE_RECOVERY.md in the app, section 4). Before the signature: the
        // move is said to anyone who asks after the old id anyway.
        if (moves.retired('$id')) {
          refused = true;
          _tell(socket, {'ok': false, 'err': 'moved', 'move': moves.statementOf('$id')});
          socket.close(closedMoved, 'moved');
          return;
        }
        // A hub that asks for a pass phrase takes nothing without it, a look neither: looked at before the signature,
        // being far cheaper. None given is said so, and counts for nothing (an app not told the phrase yet tries again);
        // a wrong one costs its place, and strangers together ([passGuessesFree]). The keeper's own app isn't asked.
        var passRight = false;
        if (_pass != null && !own) {
          final passKey = _passKey!;
          void noPass(String kind, [int? waitMs]) {
            refused = true;
            _tell(socket, {'ok': false, 'err': kind == 'busy' ? 'Too many wrong pass phrases lately. Try again in a while.' : kind == 'wrong' ? 'That pass phrase isn\'t this relay\'s.' : 'This relay asks for a pass phrase.', 'pass': kind, if (waitMs != null) 'wait': (waitMs + 999) ~/ 1000});
            socket.close(4401, 'pass');
          }

          bool signed() {
            if (hello?['v'] == 2) {
              final host = hello?['host'];
              return host is String && names.contains(host.toLowerCase()) && P256.verify(key!, signedV2(host.toLowerCase(), nonce), sig!);
            }
            return P256.verify(key!, [...utf8.encode(greeting), ...nonce], sig!);
          }

          final said = hello?['pass'];
          if (said == null) return noPass('needed');
          final wait = _passWait(from, id as String, signed);
          if (wait != null) return noPass('busy', wait);
          if (!_hex(said, 64) || !_same(_unhex(said as String), passProof(passKey, nonce, id))) {
            _passWasWrong(from);
            return noPass('wrong');
          }
          passRight = true;
        }
        if (hello?['v'] == 2) {
          // Bound to the host it was signed for, which must be one this hub is reached at.
          final host = hello?['host'];
          if (host is! String || !names.contains(host.toLowerCase())) return bad('This relay isn\'t reached as ${host is String && host.length <= 200 ? host : 'that'}.');
          if (!P256.verify(key, signedV2(host.toLowerCase(), nonce), sig)) return bad();
          _sawV2(id, from);
        } else {
          // A key that has signed in here with v2 signs every sign-in here so, while this hub is reached by its names: a
          // v1 signature of its is one made somewhere else, for anyone to pass on. With the names taken away the hub
          // offers no v2, so even the newest app signs v1 then, and is taken (found in the second review, 2026-11-23:
          // it was refused). Looked at before the signature is checked: an app from before retries every half minute
          // after a refusal, and checking costs milliseconds. Refused again within the hour, it is answered late, the
          // connection open meanwhile, so it comes back a few times an hour instead of a hundred.
          if (names.isNotEmpty && signsV2(id)) {
            if (!_holdRefusal(id)) return bad(refusedOld, false);
            waiting.cancel();
            refused = true;
            late final Timer later;
            later = Timer(oldAppHold, () {
              _refusalsHeld.remove(later);
              bad(refusedOld, false);
            });
            _refusalsHeld.add(later);
            return;
          }
          if (!P256.verify(key, [...utf8.encode(greeting), ...nonce], sig)) return bad();
        }
        waiting.cancel();
        _nonces.remove(number);
        if (passRight) _passWasRight(id as String);
        // A look, not a coming (Matt, 2026-11-16: "Yes, wake-ups"): a closed app's check, every so often, of whether
        // anything is held for it. Told how many, and nothing is handed over or taken, nor the app's own connection
        // replaced: the app gets them when it opens.
        if (hello?['peek'] == true) {
          final count = toRead(id);
          _tell(socket, {'ok': true, 'held': count, 'peek': true, 'here': _isHere(id as String)});
          socket.close(1000, 'looked');
          return;
        }
        final device = hello?['device'] is String && (hello!['device'] as String).length <= 64 ? hello['device'] as String : '';
        final made = _End(id as String, socket, (what) => _tell(socket, what), device: device, place: from, stamps: hello?['stamp'] == true, greetsOne: hello?['one'] == true);
        final first = !_present(made.id);
        final list = _here[made.id] ??= [];
        // The same device again (a reconnect) takes its own place; the longest here goes where there are too many.
        for (final old in [...list.where((o) => o.device == device), if (list.length >= maxDevices) list.first]) {
          list.remove(old);
          old.ws.close(4409, 'replaced');
        }
        list.add(made);
        // Another device coming while the others were put away: back, to whoever watches.
        if (_awaySince.remove(made.id) != null && !first) {
          for (final w in [...?_watching[made.id]]) {
            _tell(w.ws, {'away': made.id, 'is': false, 'at': _now().millisecondsSinceEpoch});
          }
        }
        end = made;
        handles?.came(made.id, made.tell, key: key);
        final all = _mail.remove(made.id) ?? const <_Held>[];
        // What this very device sent to its own name stays kept for the others (a device from before devices, with no
        // name, is handed everything, as before).
        final back = [for (final h in all) if (h.byDevice != null && h.byDevice == made.device) h];
        final held = [for (final h in all) if (!back.contains(h)) h];
        if (back.isNotEmpty) _mail[made.id] = back;
        held.forEach(_mailOut);
        final cutoff = _now().subtract(holdFor);
        final fresh = held.where((h) => h.at.isAfter(cutoff)).toList();
        for (final h in held) {
          if (!h.at.isAfter(cutoff)) _unstore(h);
        }
        // Its rooms, and who is here, on the rooms' relay where this relay has one linked now: it is here there too. A
        // relay with a rooms' relay says in the answer where they are (`rooms`: that relay's address, or '' for here while
        // the link is down), so the app keeps when it last joined each room by where the room is and not by this relay
        // (lib/net/net.dart): what one copy of a room kept is not what the other did.
        _goesHome(made);
        final home = federation?.config.roomHome ?? '';
        final roomsAt = home.isEmpty ? null : (made.atHome ? home : '');
        _tell(socket, {'ok': true, 'held': fresh.length, 'now': _now().millisecondsSinceEpoch, 'since': started.millisecondsSinceEpoch, if (helpers.isNotEmpty) 'helpers': helpers, 'rooms': ?roomsAt});
        // An account's device: told of a sign-in to it waiting for a device's answer (accounts.dart, [Accounts.came]),
        // after the hello's answer, which an app takes to be the first thing said.
        accounts?.came(made.id, made.tell);
        // Handed over as fast as the device takes them; what isn't written by the time it goes is kept again.
        // Each one written is off the disk too; one not written stays there, held again.
        var given = 0;
        final to = made;
        _handOver(socket, fresh, as: (h, frame) => _forDevice(to, frame, h.byDevice), notGiven: (left) => _holdAgain(to.id, fresh.sublist(fresh.length - left)), gone: () => _unstore(fresh[given++]));
        // A mode said with the hello holds from the first moment: someone invisible never shows as come.
        final asked = hello?['mode'];
        if (first && asked is String && (asked == 'busy' || asked == 'invisible')) _mode[made.id] = asked;
        if (made.atHome) _roomsAway(made, jsonEncode({'present': true, 'mode': ?(asked is String ? asked : null), 'key': base64Encode(key), if (made.greetsOne) 'one': true}));
        if (first && _shown(made.id)) {
          for (final w in [...?_watching[made.id]]) {
            _tell(w.ws, {'came': made.id});
            if (_mode[made.id] == 'busy') _tell(w.ws, {'busy': made.id, 'is': true});
          }
        }
        _say('${made.id.substring(0, 6)} came${fresh.isEmpty ? '' : ', ${fresh.length} held'}');
        return;
      }
      if (data is List<int>) {
        _packet(e, data);
        return;
      }
      Map? said;
      try {
        said = jsonDecode(data as String) as Map;
      } catch (_) {}
      if (said == null) return;
      if (said.containsKey('ping')) {
        _tell(socket, {'pong': said['ping']});
      } else if (said.containsKey('push')) {
        // This install's token for push notifications (an iPhone), or null to forget it.
        pushes?.said(e.id, said['push'], device: e.device);
        _tell(socket, {'push': pushes != null});
      } else if (federation != null && federation!.on && said['dir'] is String && Federation.takes(said)) {
        // A home record given or asked for, or a username on another relay (federation.dart). With federation off they
        // are answered as a relay from before answered them.
        federation!.said(e.id, said, e.tell, place: e.place);
      } else if (federation != null && federation!.takesWithdraw(said)) {
        // A circle relay's grant withdrawn by its host, the circle's owner or an admin (federation.dart, withdraw):
        // only where this relay links circle relays.
        if (said['dir'] == 'relay-manage') {
          // A request for a relay with no address from a device that manages it, passed over its link.
          federation!.manageFromApp(said, e.tell);
        } else {
          e.tell({'dir': 'relay-withdraw', 'ok': federation!.withdraw(said['w'] is Map ? said['w'] as Map : const {})});
        }
      } else if (_sharedWithRooms(said)) {
        // On the rooms' relay where this connection's rooms are there. Not there (its link was down as this connection
        // signed in): a username where this relay's are held by another (GHOST_DIR_VIA) is passed on to it, never taken
        // here; anything else is answered here.
        if (_roomsAway(e, data as String)) {
        } else if (federation != null && federation!.passes(said)) {
          federation!.passDir(e.id, said, e.tell, key: handles?.provedKey(e.id), place: e.place);
        } else {
          _sharedSaid(e, said);
        }
      } else if (_aboutRooms(said)) {
        // On the rooms' relay where this relay has one linked, else here.
        if (!_roomsAway(e, data as String)) _roomSaid(e, said);
      }
    };
    socket.incoming.listen((data) => heard(data), onDone: leave, onError: (_) => leave(), cancelOnError: true);
  }

  /// How many hellos from [place] did not check out lately, for a test.
  int helloFails(String place) => _helloFails[place]?.fails ?? 0;

  /// How many connections each place has open.
  final Map<String, int> _openBy = {};

  /// Hellos that did not check out, by place: how many lately (one forgotten every [helloFailEvery]), and when the
  /// next hello from there may be checked. Past [helloFailsFree] of them a place's hellos are checked one each
  /// [helloApart], waiting their turn for up to [helloWaitMost]; one that would wait longer is refused (`busy`).
  /// A signature check costs some four thousandths of a second of the relay's one thread: unpaced, a few hundred
  /// made-up hellos a second from anywhere took all of it. People at the same place as whoever sends them wait a few
  /// seconds to sign in while it lasts; nobody else waits at all.
  final Map<String, ({int fails, int at, int next})> _helloFails = {};
  static const helloFailsFree = 30;
  static const helloFailEvery = Duration(seconds: 2), helloApart = Duration(milliseconds: 50), helloWaitMost = Duration(seconds: 8);

  ({int fails, int at, int next})? _helloState(String place, int now) {
    final was = _helloFails[place];
    if (was == null) return null;
    final gone = (now - was.at) ~/ helloFailEvery.inMilliseconds;
    final fails = was.fails - gone;
    if (fails <= 0) {
      _helloFails.remove(place);
      return null;
    }
    return _helloFails[place] = (fails: fails, at: was.at + gone * helloFailEvery.inMilliseconds, next: was.next);
  }

  void _helloFailed(String place) {
    if (!_placeKnown(place)) return;
    final now = _now().millisecondsSinceEpoch;
    final was = _helloState(place, now);
    _helloFails[place] = (fails: min((was?.fails ?? 0) + 1, 4 * helloFailsFree), at: was?.at ?? now, next: was?.next ?? 0);
    if (_helloFails.length > 20000) _helloFails.remove(_helloFails.keys.first);
  }

  /// How long the next hello from [place] waits before it is checked: no time for most; null where it would wait
  /// longer than [helloWaitMost].
  Duration? _helloTurn(String place) {
    if (!_placeKnown(place)) return Duration.zero;
    final now = _now().millisecondsSinceEpoch;
    final was = _helloState(place, now);
    if (was == null || was.fails < helloFailsFree) return Duration.zero;
    final at = max(now, was.next);
    if (at - now > helloWaitMost.inMilliseconds) return null;
    _helloFails[place] = (fails: was.fails, at: was.at, next: at + helloApart.inMilliseconds);
    return Duration(milliseconds: at - now);
  }

  /// Devices sending under a name whose Uplink account doesn't list them, by `name|device` (A3 stage 1 of the app's
  /// "Keys heal after a device is broken into", Matt, 2026-12-06: "the relay notices packets for an account-backed
  /// identity from a device not on its device list, and only logs or flags them"). Whoever copies a phone holds its
  /// identity key and can sign in to the hub as one more device of it, with a device name they make up; the account's
  /// list (accounts.dart, each device's hub name `h`, said as it signs in) doesn't have it. Nothing is refused for it
  /// yet: each is written to the log once a day ([log]) and kept here, the [unlistedMost] seen last, for a later
  /// stage to warn the account's devices or refuse. Names with no account here, or whose account lists no device's hub
  /// name (all signed in from builds from before them), are not judged.
  Map<String, UnlistedDevice> get unlistedDevices => Map.unmodifiable(_unlisted);
  final Map<String, UnlistedDevice> _unlisted = {};
  static const unlistedMost = 1000;

  /// Where a device not on its account's list is written: the program's output, unless a test gives its own.
  void Function(String line) log = stdout.writeln;

  void _noteUnlisted(_End e) {
    final a = accounts;
    if (a == null) return;
    // Asked again only when the accounts changed (a device added or removed, an account made): a packet costs a look
    // at a number, not at the list.
    if (e.listedAt != a.generation) {
      e.listedAt = a.generation;
      e.unlisted = a.listsDevice(e.id, e.device) == false;
    }
    if (!e.unlisted) return;
    final now = _now();
    final key = '${e.id}|${e.device}';
    var u = _unlisted.remove(key);
    if (u == null) {
      while (_unlisted.length >= unlistedMost) {
        _unlisted.remove(_unlisted.keys.first);
      }
      u = UnlistedDevice(e.id, e.device, now);
    }
    // Last in the map: the one seen longest ago goes first.
    _unlisted[key] = u;
    u.packets++;
    u.last = now;
    final day = now.toUtc().toIso8601String().substring(0, 10);
    if (u._logged != day) {
      u._logged = day;
      log('${now.toIso8601String()} hub unlisted device: ${e.id.substring(0, 8)}… sends from ${e.device.isEmpty ? 'no device name' : '${e.device.substring(0, min(8, e.device.length))}…'}, not on its account\'s list (${u.packets} packets since ${u.first.toIso8601String()})');
    }
  }

  /// A binary message from [from], routed by its first byte ([toPeer], [toRoom], [toRoomKept], [toRoomReaction]). What
  /// is passed on has the sender's name (16 bytes) put in by the hub, so nobody can send under another's. A packet to
  /// one person is answered `{ack: seq, here: bool}` or `{nak: seq, err: 'full'}`; a packet to a room is not answered.
  void _packet(_End from, List<int> data) {
    if (data.length > maxPacket + 32 || data.isEmpty) {
      from.ws.close(WebSocketStatus.messageTooBig, 'too big');
      return;
    }
    _noteUnlisted(from);
    // A room's packet goes to the rooms' relay where this relay has one linked (a connection held for another relay is
    // never one of this relay's own: what it says is done here).
    if ((data[0] == toRoom || data[0] == toRoomKept || data[0] == toRoomReaction || data[0] == toRoomOne) && from.ws is! _GuestSocket && _roomsAway(from, data)) return;
    if ((data[0] == toPeer || data[0] == toPeerQuiet) && data.length > 21) {
      // [1 or 8][a number the sender made, 4 bytes][to, 16 bytes][the packet]
      final quiet = data[0] == toPeerQuiet;
      final seq = ByteData.sublistView(Uint8List.fromList(data.sublist(1, 5))).getUint32(0);
      final to = hexOf(data.sublist(5, 21));
      // To an identity that moved: not kept, and the sender told (`nak` with `moved`, and the move once a connection).
      if (moves.retired(to)) {
        _tell(from.ws, {'nak': seq, 'err': 'moved'});
        _toldMoved(from, to);
        return;
      }
      onPeer?.call(from.id, to);
      final frame = Uint8List.fromList([toPeer, ..._unhex(from.id), ...data.sublist(21)]);
      // To every device of theirs that is here (but the one sending it, where they write to themselves).
      final there = [for (final t in _here[to] ?? const <_End>[]) if (!identical(t, from) && t.ws.isOpen) t];
      if (there.isNotEmpty) {
        // To its own name: each device that asked is told which device sent it ([toPeerFromDevice]).
        final own = to == from.id ? from.device : null;
        for (final t in there) {
          t.ws.add(_forDevice(t, frame, own));
        }
        // Someone invisible is said to be away, as to anyone watching them (audit of 2026-12-11, L11: a packet sent to
        // them was answered `here`, so anyone could tell). It is handed to them all the same; the app that sent it
        // takes it as kept for them, which is enough for it.
        _tell(from.ws, {'ack': seq, 'here': _mode[to] != 'invisible' || to == from.id});
        return;
      }
      // Nobody of that name is here. Where their home record names another relay it is passed to that relay, and the
      // sender told what that relay said (`fed` in the answer says it went that way); never what an account sends its
      // own name (federation.dart).
      final fed = federation;
      // `waiting`: it is kept on this relay until theirs is reached, not taken there yet (the app sends it again less
      // often meanwhile: what waits is each sender's own share).
      if (fed != null && to != from.id && fed.pass(to, from.id, data.sublist(21), (here, [err]) {
            _tell(from.ws, err != null ? {'nak': seq, 'err': err} : {'ack': seq, 'here': here == true, 'fed': true, if (here == null) 'waiting': true});
            // Their relay said they moved, and the move with it (federation.dart, `retired`).
            if (err == 'moved') _toldMoved(from, to);
          }, place: from.place)) return;
      if (!_hold(to, quiet ? (Uint8List.fromList(frame)..[0] = toPeerQuiet) : frame, byDevice: to == from.id && from.device.isNotEmpty ? from.device : null, place: from.place)) {
        _tell(from.ws, {'nak': seq, 'err': 'full'});
        return;
      }
      _tell(from.ws, {'ack': seq, 'here': false});
    } else if (data[0] == toRoomReaction && data.length > 17) {
      // [4][the room, 16 bytes][a sealed reaction]: kept, and to everyone else in it, whoever may post there.
      if (data.length - 17 > maxReaction) return;
      final name = hexOf(data.sublist(1, 17));
      final key = _keyIn(from, name);
      final room = _rooms[key];
      if (room == null || !(room.members[from.id]?.contains(from) ?? false)) return;
      final frame = Uint8List.fromList([toRoomReaction, ...data.sublist(1, 17), ..._unhex(from.id), ...data.sublist(17)]);
      _keep(key, room.hash, frame, place: _placeNo(from.place));
      var sent = 0;
      for (final m in room.members.values.expand((d) => d).toList()) {
        if (!identical(m, from) && m.ws.isOpen) {
          m.ws.add(frame);
          sent++;
        }
      }
      traffic?.room(name, down: data.length, up: frame.length * sent);
    } else if (data[0] == toRoomOne && data.length > 33) {
      // [9][the room, 16 bytes][to, 16 bytes][the packet]: to the devices of one in it, as [2][the room][from][packet].
      final name = hexOf(data.sublist(1, 17));
      final key = _keyIn(from, name);
      final room = _rooms[key];
      if (room == null || !(room.members[from.id]?.contains(from) ?? false)) return;
      final to = hexOf(data.sublist(17, 33));
      // A read-only room: one who may not post reaches only those who may, as in the room itself.
      if (room.owner != null && !room.writers.contains(from.id) && !room.writers.contains(to)) return;
      final frame = Uint8List.fromList([toRoom, ...data.sublist(1, 17), ..._unhex(from.id), ...data.sublist(33)]);
      var sent = 0;
      for (final m in [...?room.members[to]]) {
        if (!identical(m, from) && m.ws.isOpen) {
          m.ws.add(frame);
          sent++;
        }
      }
      traffic?.room(name, down: data.length, up: frame.length * sent);
    } else if ((data[0] == toRoom || data[0] == toRoomKept) && data.length > 17) {
      // [2][the room, 16 bytes][the packet]: to everyone else in it.
      final name = hexOf(data.sublist(1, 17));
      final key = _keyIn(from, name);
      final room = _rooms[key];
      if (room == null || !(room.members[from.id]?.contains(from) ?? false)) return;
      final frame = Uint8List.fromList([toRoom, ...data.sublist(1, 17), ..._unhex(from.id), ...data.sublist(17)]);
      // A read-only room: someone who may not post keeps nothing in it, and what else they say (who they are, asking
      // for what was missed) reaches only those who may.
      final reader = room.owner != null && !room.writers.contains(from.id);
      if (reader && data[0] == toRoomKept) {
        _tell(from.ws, {'room': name, 'ro': 'refused'});
        return;
      }
      if (data[0] == toRoomKept) _keep(key, room.hash, frame, place: _placeNo(from.place));
      // To every device of everyone in it, the sender's other devices too, but not the connection it came from.
      var sent = 0;
      for (final e in room.members.entries.toList()) {
        if (reader && !room.writers.contains(e.key)) continue;
        for (final m in e.value.toList()) {
          if (!identical(m, from) && m.ws.isOpen) {
            m.ws.add(frame);
            sent++;
          }
        }
      }
      traffic?.room(name, down: data.length, up: frame.length * sent);
    }
  }

  /// Hands the packets of [items] to [socket] in order, written only as fast as the connection takes them (found in the
  /// second review, 2026-11-23): a room's kept messages (up to 300 of 64 KB) and what was held for someone, written in
  /// one go, waited in memory all at once, and a phone reading them as fast as they came was ended for it. They are read
  /// from the store a part at a time as the connection takes them ([handOverPart]; audit of 2026-12-11, M13), so a room's
  /// month handed to many at once is never all in memory for each of them. [as]: what a packet is handed over as.
  /// [notGiven] is told how many at the end were not written by the time the connection closed. What else is said to
  /// the connection meanwhile goes at once, as ever.
  /// [gone] is told of each, in order, as it leaves the hub's keeping: written, or (on a connection that isn't a
  /// WebSocket) lost with a connection already closed; and of one whose packet is no longer there to read.
  void _handOver(HubSocket socket, List<_Held> items, {Uint8List Function(_Held h, Uint8List frame)? as, void Function(int left)? notGiven, void Function()? gone}) {
    if (items.isEmpty) return;
    List<Uint8List?> part(int from, int to) {
      final some = items.sublist(from, to), frames = _read(some);
      return as == null ? frames : [for (var i = 0; i < some.length; i++) frames[i] == null ? null : as(some[i], frames[i]!)];
    }

    if (socket is _WebSocketHubSocket) return socket.handOver(_Handing([for (final h in items) h.length], part, notGiven, gone));
    final all = _Handing([for (final h in items) h.length], part, notGiven, gone);
    while (all.more) {
      for (final f in all.next()) {
        if (f != null && socket.isOpen) socket.add(f);
        gone?.call();
      }
    }
  }

  /// How much of a hand-over is read from the store at a time: about this many bytes, and this many packets.
  static const handOverPart = 1 << 20, handOverPartFrames = 512;

  /// What was held for [to] and handed to a connection that closed before it was written goes back where it was kept,
  /// before anything kept since, as far as there is room (the oldest of it left out where there isn't).
  void _holdAgain(String to, List<_Held> items) {
    final box = _mail[to] ??= [];
    var size = box.fold<int>(0, (n, h) => n + h.length);
    final back = <_Held>[];
    for (final h in items.reversed) {
      if (h.seq == 0 && h.frame == null) continue;
      if (box.length + back.length >= mailboxFrames || size + h.length > mailboxBytes || _held + h.cost > heldBytes || _mailN >= mailMost) break;
      back.insert(0, h);
      size += h.length;
      _mailIn(h);
    }
    final again = back.toSet();
    for (final h in items) {
      if (!again.contains(h)) _unstore(h);
    }
    box.insertAll(0, back);
    if (box.isEmpty) _mail.remove(to);
  }

  /// Keeps [frame] for [to], who is not here, where there is room: at most [mailboxFrames] and [mailboxBytes] for one
  /// person and [heldBytes] for everyone together (each packet counted with [heldOverhead]), [mailMost] packets in
  /// all, and of packets in memory alone its half of [memoryMost]. False where there is none.
  /// [byDevice]: the device that sent it to its own name, which is not handed it back. [frame] starts [toPeerQuiet]
  /// for a quiet one. [place]: where whoever sent it is ([Hub.placeOf]; '' where that is not known).
  ///
  /// **A share for each sender and each place** (audit of 2026-12-11, M11: one connection filled a person's mailbox,
  /// and everything the relay may hold, and nobody else's word was kept for a month). One sender, or one place, fills
  /// at most three quarters of a person's mailbox ([boxShareOf4]; not what an account sends its own name), and one
  /// place a quarter of what is held for everyone ([mailShare]). Past its share it is told what it always was, `full`.
  bool _hold(String to, Uint8List frame, {String? byDevice, String place = ''}) {
    final box = _mail[to] ??= [];
    bool full() {
      if (box.isEmpty) _mail.remove(to);
      return false;
    }

    final size = box.fold<int>(0, (n, h) => n + h.length);
    if (box.length >= mailboxFrames || size + frame.length > mailboxBytes || _held + _Held.costOf(frame) > heldBytes || _mailN >= mailMost) return full();
    final from = StoredHeld.senderOf(frame), by = _placeNo(place);
    final own = frame.length >= 17 && hexOf(frame.sublist(1, 17)) == to;
    if (!own) {
      // Their share of this mailbox, as the sender and as the place.
      var n = 0, bytes = 0, placeN = 0, placeBytes = 0;
      for (final h in box) {
        if (h.byDevice != null) continue;
        if (h.from == from && from != 0) {
          n++;
          bytes += h.length;
        }
        if (h.place == by && by != 0) {
          placeN++;
          placeBytes += h.length;
        }
      }
      const of4 = boxShareOf4;
      if (n >= mailboxFrames * of4 ~/ 4 || bytes + frame.length > mailboxBytes * of4 ~/ 4 || placeN >= mailboxFrames * of4 ~/ 4 || placeBytes + frame.length > mailboxBytes * of4 ~/ 4) return full();
      // Their place's share of everything held.
      final use = _uses[by];
      if (use != null && (use.mailN >= mailMost ~/ mailShare || use.mailCost + _Held.costOf(frame) > heldBytes ~/ mailShare)) return full();
    }
    final storing = _mayStore && (_store?.writing ?? false);
    if (!storing && _memMail + frame.length > memoryMost ~/ 2) return full();
    final h = _Mail(frame, _now(), byDevice: byDevice, from: from, place: by);
    h.seq = storing ? _store!.addMail(to, h.at, byDevice, frame) : 0;
    if (h.seq != 0) {
      h.frame = null;
    } else {
      if (_memMail + frame.length > memoryMost ~/ 2) return full();
      _memMail += frame.length;
      // Rooms' packets in memory make way: both kinds together stay within [memoryMost].
      _trimKept();
    }
    box.add(h);
    _mailIn(h);
    // Their app is closed: woken where it can be (an iPhone's push; an Android phone looks for itself). Not for a
    // quiet one, which has nothing to read ([toPeerQuiet]).
    if (!h.quiet) pushes?.held(to);
    // Held on the relays of a circle the two share as well, where there are any (circle_relays.dart).
    if (!h.quiet && byDevice == null && frame[0] == toPeer) circles?.held(to, frame, h.at);
    return true;
  }

  /// A room's frame an official relay passed this circle relay as its copy of a circle's history (circle_relays.dart):
  /// kept as the room kept it, at the time it was kept there, under the same limits, and handed to a device that joins
  /// the room here with its token as anything this relay kept is. [key] is the room's name (`ro:` and its name for a
  /// read-only room).
  bool keepCopy(String key, String token, Uint8List frame, DateTime at) {
    final name = key.startsWith('ro:') ? key.substring(3) : key;
    if (!_hex(name, 32) || !_hex(token, 64) || frame.length < 17 || frame.length > maxPacket + 64) return false;
    if (frame[0] != toRoom && frame[0] != toRoomReaction) return false;
    if (_now().difference(at) > roomKeepFor) return false;
    _keep(key, token, frame, at: at);
    return true;
  }

  /// A packet an official relay passed this circle relay to hold for [to] as well (circle_relays.dart): `[1][from, 16
  /// bytes][the packet]`, held as one from a connection here is.
  bool holdCopy(String to, Uint8List frame) {
    if (!_hex(to, 32) || frame.length < 18 || frame.length > maxPacket + 32 || frame[0] != toPeer) return false;
    return _hold(to, frame);
  }

  /// A packet another relay passed here for [to], as from [from] (federation.dart, which has checked that relay speaks
  /// for them): handed to every device of theirs that is here, or kept for them, exactly as one from a connection
  /// here is, under the same limits. True where a device took it, false where it is kept, null where there is no room.
  bool? deliver(String to, String from, List<int> packet) {
    if (!_hex(to, 32) || !_hex(from, 32) || packet.isEmpty || packet.length > maxPacket + 32) return null;
    if (moves.retired(to) || moves.retired(from)) return null;
    final frame = Uint8List.fromList([toPeer, ..._unhex(from), ...packet]);
    final there = [for (final t in _here[to] ?? const <_End>[]) if (t.ws.isOpen) t];
    if (there.isNotEmpty) {
      for (final t in there) {
        t.ws.add(frame);
      }
      // (Invisible: said as kept, as to a sender here.)
      return _mode[to] != 'invisible';
    }
    return _hold(to, frame) ? false : null;
  }

  /// Tells whoever looks at [name] with its token who is in it now.
  void _showLookers(String name) {
    final lookers = _lookers[name];
    if (lookers == null) return;
    final room = _looked(name);
    for (final l in lookers.entries.toList()) {
      if (room != null && room.hash != l.value) continue;
      _tell(l.key.ws, {'room': name, 'look': [...?room?.members.keys]});
    }
  }

  /// `{look: room, token}`: [e] is told who is in the room now (`{room, look: [names]}`) and whenever that changes,
  /// without joining it. With a token that is not the room's it is told nothing, now or later.
  void _look(_End e, Object? name, Object? token) {
    if (!_hex(name, 32) || !_hex(token, 64)) return;
    if (e.looks.length >= maxLooks && !e.looks.contains(name)) return;
    final hash = hexOf(sha256(utf8.encode(token as String)));
    (_lookers[name as String] ??= {})[e] = hash;
    e.looks.add(name);
    final room = _looked(name);
    if (room == null || room.hash == hash) _tell(e.ws, {'room': name, 'look': [...?room?.members.keys]});
  }

  /// `{unlook: room}`: [e] stops being told who is in the room.
  void _unlook(_End e, String name) {
    e.looks.remove(name);
    final lookers = _lookers[name];
    lookers?.remove(e);
    if (lookers != null && lookers.isEmpty) _lookers.remove(name);
  }

  /// `{join: room, token, ro?}`: puts [e] in the room, making it where it is new (its token is then this one). Answered
  /// `{room, ok: true, members, ro?}` and handed what the room kept, or `{room, ok: false, err}`: `bad room`,
  /// `bad anchor` (a read-only room whose name is not made from the owner's key), `refused` (wrong token, or already in
  /// the other room of this name), `admins only` (an admins-only room, `ro.only`, that its admin list doesn't let this
  /// one into) or `full`. The others in it are told `{room, came}`.
  void _join(_End e, Object? name, Object? token, [Map? ro, Object? after, Object? circle]) {
    if (!_hex(name, 32) || !_hex(token, 64)) {
      _tell(e.ws, {'room': name, 'ok': false, 'err': 'bad room'});
      return;
    }
    // A read-only room: its name must be the one made from the owner's key it is joined with.
    String? owner;
    final only = ro != null && ro['only'] == true;
    if (ro != null) {
      final base = ro['base'], key = ro['owner'];
      if (!_hex(base, 32) || !_hex(key, 66) || !(key as String).startsWith(RegExp('0[23]')) || (only ? adminsOnlyName : anchoredName)(_unhex(base as String), _unhex(key)) != name) {
        _tell(e.ws, {'room': name, 'ok': false, 'err': 'bad anchor'});
        return;
      }
      owner = key;
    }
    final at = _keyOf(name as String, owner != null);
    // In one of a name's two rooms at a time.
    if (e.rooms.contains(_keyOf(name, owner == null))) {
      _tell(e.ws, {'room': name, 'ok': false, 'err': 'refused'});
      return;
    }
    final hash = hexOf(sha256(utf8.encode(token as String)));
    var room = _rooms[at];
    // One connection is in [maxRoomsEach] rooms at the most (audit of 2026-12-11, M12: one took every room there
    // was, and nobody else could open one).
    if (!e.rooms.contains(at) && e.rooms.length >= maxRoomsEach) {
      _tell(e.ws, {'room': name, 'ok': false, 'err': 'full'});
      return;
    }
    if (room == null) {
      // An empty room is still the room its token made it, while it keeps something or was in use lately (audit of
      // 2026-12-11, L9: whoever knew only its name took it while it was empty; its members were then refused, and
      // what it kept was dropped).
      final was = _kept[at]?.hash ?? _roomWas(at);
      if (was != null && was != hash) {
        _tell(e.ws, {'room': name, 'ok': false, 'err': 'refused'});
        return;
      }
      // And one place opens half of the rooms there may be, at the most.
      final by = _placeKnown(e.place) ? e.place : '';
      if (_rooms.length >= maxRooms || (by.isNotEmpty && (_roomsBy[by] ?? 0) >= maxRooms ~/ 2)) {
        _tell(e.ws, {'room': name, 'ok': false, 'err': 'full'});
        return;
      }
      room = _rooms[at] = _Room(hash, owner: owner, only: only)..by = by;
      if (by.isNotEmpty) _roomsBy[by] = (_roomsBy[by] ?? 0) + 1;
    }
    if (room.hash != hash || room.only != only || (room.members.length >= (e.greetsOne ? roomMost : maxRoom) && !room.members.containsKey(e.id))) {
      _tell(e.ws, {'room': name, 'ok': false, 'err': room.hash != hash || room.only != only ? 'refused' : 'full'});
      if (room.members.isEmpty) _roomGone(at);
      return;
    }
    // An admins-only room: the owner and the admins the owner signed, by the list this join carries where it is newer
    // than the room's, and no one else.
    if (only) {
      _takeGrants(room, ro, e);
      if (!room.writers.contains(e.id)) {
        _tell(e.ws, {'room': name, 'ok': false, 'err': 'admins only'});
        if (room.members.isEmpty) _roomGone(at);
        return;
      }
      _onlyAdmins(at, room);
      // Emptied by that (only those taken away were in it): still the room this one comes into.
      if (!identical(_rooms[at], room)) {
        _rooms[at] = room;
        if (room.by.isNotEmpty) _roomsBy[room.by] = (_roomsBy[room.by] ?? 0) + 1;
      }
    }
    final others = room.members.keys.where((id) => id != e.id).toList();
    // Every device of a member is in the room, each handed what is sent there (Matt, 2026-11-18: his phone stopped
    // seeing a circle's messages and members once his computer, the same identity, joined its rooms and took the one
    // place a member had). The others hear that someone came only with their first device.
    final devices = room.members.putIfAbsent(e.id, () => <_End>[]);
    final first = devices.isEmpty;
    if (!devices.any((d) => identical(d, e))) devices.add(e);
    room.used = true;
    e.rooms.add(at);
    if (ro != null) _takeGrants(room, ro, e);
    circles?.joined(e.id, at, claim: circle, inRooms: e.rooms);
    // The hub's time as it joins (`at`): the device asks from it next time (`after`), so it is handed only what came
    // while it was away.
    final now = _now();
    _tell(e.ws, {'room': name, 'ok': true, 'members': others, if (room.owner != null) 'ro': room.writers.contains(e.id) ? 'writer' : 'reader', 'ice': ?turn.serverFor(e.id, now), 'at': now.millisecondsSinceEpoch});
    // What the room kept, for one who knows its token: written while this device was away.
    final kept = _kept[at];
    if (kept != null && kept.hash == hash) {
      final frames = keptFor(kept.frames, now, after);
      final t = traffic;
      if (t != null && frames.isNotEmpty) {
        final bytes = frames.fold<int>(0, (n, f) => n + f.length);
        t.kind(TrafficKind.history, bytes);
        t.room(name, up: bytes);
      }
      _handOver(e.ws, frames);
    }
    if (first) {
      for (final id in others) {
        for (final d in [...?room.members[id]]) {
          _tell(d.ws, {'room': name, 'came': e.id});
        }
      }
    }
    if (owner == null || only) _showLookers(name);
    _say('${e.id.substring(0, 6)} joined ${only ? 'admins-only ' : owner == null ? '' : 'read-only '}room ${name.substring(0, 6)} (${room.members.length} in it)');
  }

  /// The most rooms one connection is in: far past anyone's (hundreds of circles and spaces, several rooms each).
  static const maxRoomsEach = 2000;

  /// How many rooms each place opened that are still open ([_Room.by]).
  final Map<String, int> _roomsBy = {};

  /// The hash of the token of each room that emptied lately and keeps nothing, and when (ms): the [roomsWasMost] that
  /// emptied last, for [roomWasFor]. A room that keeps something is known by what it keeps ([_kept]).
  final LinkedHashMap<String, ({String hash, int at})> _roomsWas = LinkedHashMap();
  static const roomsWasMost = 20000;
  static const roomWasFor = Duration(days: 1);

  String? _roomWas(String key) {
    final was = _roomsWas[key];
    if (was == null) return null;
    if (_now().millisecondsSinceEpoch - was.at <= roomWasFor.inMilliseconds) return was.hash;
    _roomsWas.remove(key);
    return null;
  }

  /// The room kept under [key] is empty: gone, counted no more for the place that opened it, its token's hash
  /// remembered a while ([_roomsWas]).
  void _roomGone(String key) {
    final room = _rooms.remove(key);
    if (room == null) return;
    if (room.by.isNotEmpty) {
      final n = (_roomsBy[room.by] ?? 1) - 1;
      n > 0 ? _roomsBy[room.by] = n : _roomsBy.remove(room.by);
    }
    if (room.used) {
      _roomsWas.remove(key);
      _roomsWas[key] = (hash: room.hash, at: _now().millisecondsSinceEpoch);
      while (_roomsWas.length > roomsWasMost) {
        _roomsWas.remove(_roomsWas.keys.first);
      }
    }
  }

  /// [e] out of the room kept under [key] (a read-only room's is `ro:` and its name).
  void _leave(_End e, String key) {
    final name = _nameOf(key);
    e.rooms.remove(key);
    final room = _rooms[key];
    final devices = room?.members[e.id];
    if (room == null || devices == null || !devices.any((d) => identical(d, e))) return;
    devices.removeWhere((d) => identical(d, e));
    // Another device of theirs is still in it: they have not gone.
    if (devices.isNotEmpty) return;
    room.members.remove(e.id);
    if (room.members.isEmpty) {
      _roomGone(key);
    } else {
      for (final m in room.members.values.expand((d) => d).toList()) {
        _tell(m.ws, {'room': name, 'went': e.id});
      }
    }
    if (key == name || (room.only)) _showLookers(name);
    _say('${e.id.substring(0, 6)} left room ${name.substring(0, 6)}');
  }

  /// Forgets packets held for someone longer than [holdFor], and those a room kept longer than [roomKeepFor].
  void sweep() {
    final keptCutoff = _now().subtract(roomKeepFor).millisecondsSinceEpoch;
    for (final name in _kept.keys.toList()) {
      final box = _kept[name]!;
      var n = 0;
      while (n < box.frames.length && box.frames[n].atMs <= keptCutoff) {
        n++;
      }
      if (n > 0) _keptOut(box, n);
      if (box.frames.isEmpty) _dropBox(name, box);
    }
    final cutoff = _now().subtract(holdFor).millisecondsSinceEpoch;
    for (final id in _mail.keys.toList()) {
      final box = _mail[id]!;
      if (box.any((h) => h.atMs <= cutoff)) {
        for (final h in box) {
          if (h.atMs > cutoff) continue;
          _mailOut(h);
          _unstore(h);
        }
        box.removeWhere((h) => h.atMs <= cutoff);
      }
      if (box.isEmpty) _mail.remove(id);
    }
  }
}

/// A connection as the hub holds it, whatever carries it: a WebSocket, or anything else that passes strings and bytes.
abstract class HubSocket {
  /// What the other end says: a String or a `List<int>`. Done when it has gone.
  Stream<Object?> get incoming;

  /// Says a String or a `List<int>` to the other end.
  void add(Object data);

  /// Whether the other end can still be said to.
  bool get isOpen;

  /// Closes it, with a WebSocket's number and reason for closing where there is a use for them. [incoming] is done
  /// once it has closed, whichever end closed it.
  Future<void> close([int? code, String? reason]);
}

/// A WebSocket as the hub holds it ([Hub.accept]).
class _WebSocketHubSocket implements HubSocket {
  _WebSocketHubSocket(this._ws) : _share = wireHoldOf[_ws] {
    _ws.done.then((_) => _letGo(), onError: (_) => _letGo());
  }
  final WebSocket _ws;

  /// Its share of the relay's budget (ws_door.dart): what waits to go out to it.
  final WireHold? _share;

  /// What the hub is handing it of what it keeps, a batch at a time, in order ([Hub._handOver]); and, behind a hand-over
  /// under way, the frames said to it meanwhile (`live`), so nothing said live overtakes what it is being handed (found
  /// in the third review, 2026-11-23: a deletion said live came before the kept message it deleted).
  final Queue<_Handing> _handing = Queue();

  /// Whether the hub has closed it: Dart says a WebSocket is open until the far end answers its Close, but nothing more
  /// may be written to it from then on (found in the third review: a hand-over wrote to a connection closed for its
  /// replacement, and the frame it had taken was lost).
  bool _closing = false;

  @override
  Stream<Object?> get incoming => _ws;

  @override
  void add(Object data) {
    if (_closing) return;
    if (_handing.isNotEmpty && data is List<int>) {
      // Behind the hand-over under way, in order, and counted.
      final frame = data is Uint8List ? data : Uint8List.fromList(data);
      final last = _handing.last;
      if (last.live) {
        last.frames.add(frame);
      } else {
        _handing.add(_Handing.live(frame));
      }
      _share?.behind(frame.length);
      return;
    }
    try {
      _ws.add(data);
    } catch (_) {}
  }

  @override
  bool get isOpen => !_closing && _ws.readyState == WebSocket.open;

  @override
  Future<void> close([int? code, String? reason]) {
    if (!_closing) {
      _closing = true;
      // What wasn't handed over goes back to whoever handed it (what was held is kept again) before anything replaces
      // this connection: the hub closes an old connection before a new one takes what is held.
      _letGo();
    }
    return _ws.close(code, reason);
  }

  void handOver(_Handing batch) {
    if (_closing) {
      batch.notGiven?.call(batch.left);
      return;
    }
    _handing.add(batch);
    if (_handing.length == 1) _go();
  }

  /// Writes what is being handed over while what waits to go out is small and the relay has room; else waits for it.
  void _go() {
    final share = _share;
    while (_handing.isNotEmpty) {
      if (!isOpen || (share != null && share.gone)) return _letGo();
      final batch = _handing.first;
      if (!batch.more) {
        _handing.removeFirst();
        continue;
      }
      if (share != null && !share.hasRoom) return share.whenRoom(_go);
      // The next part of it, read from the store only now that there is room to write it.
      if (batch.frames.isEmpty) batch.fill();
      final frame = batch.frames.removeFirst();
      if (frame == null) {
        // No longer there to read: it has left the hub's keeping all the same.
        batch.gone?.call();
        continue;
      }
      if (batch.live) share?.unqueued(frame.length);
      try {
        _ws.add(frame);
      } catch (_) {
        // Its sink closed under it: the frame goes back with the rest.
        batch.frames.addFirst(frame);
        if (batch.live) share?.behind(frame.length);
        return _letGo();
      }
      batch.gone?.call();
    }
  }

  /// The connection is gone, or closing: whoever handed something over is told how much wasn't written; what was said
  /// live behind it goes with the connection, as anything said to a connection that goes does.
  void _letGo() {
    final left = _handing.toList();
    _handing.clear();
    for (final b in left) {
      if (b.live) {
        var n = 0;
        for (final f in b.frames) {
          n += f?.length ?? 0;
        }
        _share?.unqueued(n);
      } else if (b.more) {
        b.notGiven?.call(b.left);
      }
    }
  }
}

/// What is being handed to a connection: packets the hub keeps, read a part at a time as the connection takes them
/// ([Hub._handOver]), or what was said live behind such a hand-over.
class _Handing {
  _Handing(this._lengths, this._part, this.notGiven, this.gone) : live = false;
  _Handing.live(Uint8List frame)
      : live = true,
        _lengths = const [],
        _part = null,
        notGiven = null,
        gone = null {
    frames.add(frame);
  }

  /// How long each packet to hand over is, and the packets of those from one place in the list to another, read now
  /// (null for one that is no longer there).
  final List<int> _lengths;
  final List<Uint8List?> Function(int from, int to)? _part;
  final void Function(int left)? notGiven;
  final void Function()? gone;
  final bool live;

  /// Read and waiting to be written, in order; and how many of the list have been read.
  final Queue<Uint8List?> frames = Queue();
  int _read = 0;

  /// Whether anything is left to write, and how many.
  bool get more => frames.isNotEmpty || _read < _lengths.length;
  int get left => frames.length + _lengths.length - _read;

  /// Reads the next part: about [Hub.handOverPart] bytes of it.
  void fill() {
    if (_read >= _lengths.length) return;
    var to = _read, bytes = 0;
    while (to < _lengths.length && to - _read < Hub.handOverPartFrames && (to == _read || bytes + _lengths[to] <= Hub.handOverPart)) {
      bytes += _lengths[to++];
    }
    frames.addAll(_part!(_read, to));
    _read = to;
  }

  /// The next part, read: for a connection that takes everything at once.
  List<Uint8List?> next() {
    fill();
    final out = frames.toList();
    frames.clear();
    return out;
  }
}

/// One connection signed in: a device of [id]'s, with the rooms it is in, the names it watches and the rooms it looks
/// at without being in them.
class _End {
  _End(this.id, this.ws, this.tell, {this.device = '', this.place = '', this.stamps = false, this.greetsOne = false});

  /// Whether its app greets a newcomer to a room alone ([Hub.toRoomOne]), as it said signing in (`one`): it may come
  /// into rooms of up to [Hub.roomMost], where one that doesn't comes in only below [Hub.maxRoom].
  bool greetsOne;

  /// Whether it asked to be told which of its name's devices sent what its name sends itself ([Hub.toPeerFromDevice]).
  final bool stamps;

  /// Where it came from, as allowances count it ([Hub.placeOf]); '' for a connection made in this program.
  final String place;
  final String id;
  final HubSocket ws;

  /// Which of its name's devices this is, as it said; empty from an app from before devices.
  final String device;

  /// Whether this device has the app put away.
  bool away = false;

  /// Whether its name's account lists it ([Hub._noteUnlisted]), as of the accounts' [Accounts.generation] in [listedAt]
  /// (-1: not asked yet).
  bool unlisted = false;
  int listedAt = -1;

  /// Says something to this connection, as JSON.
  final void Function(Map<String, Object?>) tell;
  final Set<String> rooms = {};

  /// Its allowance of signature checks ([Hub._mayCheck]).
  final _Allowance checks = _Allowance(Hub.grantChecks.toDouble(), 0);
  final Set<String> watches = {};
  final Set<String> looks = {};

  /// Rooms kept on one relay (Hub._goesHome): whether its rooms, and who is here, are on the rooms' relay (decided as it
  /// signs in), and the number it goes there under.
  bool atHome = false;
  int? awayAs;

  /// The number of the link to the rooms' relay it signed in over, which everything it says of rooms goes over.
  int? awayOver;

  /// The identities that moved this connection has been told of, once each ([Hub._toldMoved]).
  final Set<String> toldMoved = {};
}

/// A connection on another relay, held by the rooms' relay as one of its own (Hub._guestSaid): what is said to it goes
/// back over the link it came by.
class _GuestSocket implements HubSocket {
  _GuestSocket(this._fed, this._link, this._u, this._gone);
  final Federation _fed;
  final int _link, _u;
  final void Function() _gone;
  bool _closed = false;

  @override
  Stream<Object?> get incoming => const Stream.empty();

  @override
  void add(Object data) {
    if (!_closed) _fed.roomBackTo(_link, _u, data);
  }

  @override
  bool get isOpen => !_closed && _fed.guestLinkOpen(_link);

  @override
  Future<void> close([int? code, String? reason]) async {
    if (_closed) return;
    _closed = true;
    _gone();
  }
}

/// A device sending under a name whose account doesn't list it ([Hub.unlistedDevices], A3 stage 1): the name, the
/// device as its hello said it ('' from a build from before devices), when it was first and last seen sending, and how
/// many packets it sent.
class UnlistedDevice {
  UnlistedDevice(this.id, this.device, this.first) : last = first;
  final String id;
  final String device;
  final DateTime first;
  DateTime last;
  int packets = 0;

  /// The day (UTC, yyyy-mm-dd) it was last written to the log: once a day each.
  String _logged = '';

  Map<String, Object?> toJson() => {'id': id, 'device': device, 'first': first.toIso8601String(), 'last': last.toIso8601String(), 'packets': packets};
}

/// A packet held for someone away or kept by a room: when it came, how long it is, and where it is. Its bytes are
/// here only while the store does not have them ([frame]); else they are read from the store by [seq] as it is handed
/// over (audit of 2026-12-11, M13). Five words for one a room keeps and seven for one held ([_Mail]), and no more:
/// there may be half a million of these.
class _Held {
  _Held(Uint8List this.frame, DateTime at, {this.place = 0, bool mail = false})
      : atMs = at.millisecondsSinceEpoch,
        _shape = (frame.length << 9) | ((mail ? 1 : 0) << 8) | (frame.isEmpty ? 0 : frame[0]);

  /// One read back from the store at a start: [length] bytes long, beginning with the byte [first].
  _Held.stored(this.seq, this.atMs, int length, int first, {bool mail = false})
      : frame = null,
        place = 0,
        _shape = (length << 9) | ((mail ? 1 : 0) << 8) | (first & 0xff);

  /// The packet as it will be handed over, while it is in memory alone; null once the store has it.
  Uint8List? frame;

  /// When it came (ms since 1970).
  final int atMs;
  DateTime get at => DateTime.fromMillisecondsSinceEpoch(atMs, isUtc: true);

  /// Its number in the store ([Hub.keepHeld]), to read it and take it off the disk by; 0 where it isn't kept there.
  int seq = 0;

  /// How long the packet is, whether it is held for someone (not kept by a room), and its first byte.
  final int _shape;
  int get length => _shape >> 9;
  bool get mail => (_shape >> 8) & 1 == 1;
  int get first => _shape & 0xff;

  /// What this counts as against [Hub.heldBytes]: its bytes and what holding it costs.
  int get cost => length + Hub.heldOverhead;
  static int costOf(Uint8List frame) => frame.length + Hub.heldOverhead;

  /// The place it came from ([Hub._placeNo]); 0 where not known. So each place has its share ([Hub._hold],
  /// [Hub._keep]).
  final int place;

  /// See [_Mail]: nothing, for a packet a room keeps.
  String? get byDevice => null;
  int get from => 0;

  /// Nobody wrote it ([Hub.toPeerQuiet]): not counted by a closed app's look.
  bool get quiet => first == Hub.toPeerQuiet;
}

/// A packet held for someone away.
class _Mail extends _Held {
  _Mail(super.frame, super.at, {this.byDevice, this.from = 0, super.place}) : super(mail: true);
  _Mail.stored(super.seq, super.atMs, super.length, super.first, {this.byDevice, this.from = 0}) : super.stored(mail: true);

  /// For a packet an identity sent to its own name: which of its devices sent it (its hello's `device`). That device
  /// isn't handed it back: it is kept for the identity's other devices (GMFB-26, an app passing on a packet it couldn't
  /// open, for a sibling that can). Null for anything else.
  @override
  final String? byDevice;

  /// Who sent it: the start of their name as a number ([StoredHeld.senderOf]), so each sender has their share of a
  /// mailbox ([Hub._hold]); 0 where not known.
  @override
  final int from;
}

/// So many of something at once, and so many more each second ([Hub._mayCheck]).
class _Allowance {
  _Allowance(this.have, this.at);
  double have;
  int at;

  void _fill(int now, int aSecond, int most) {
    if (now > at) have = min(most.toDouble(), have + (now - at) * aSecond / 1000);
    at = now;
  }

  bool has(int n, int now, int aSecond, int most) {
    _fill(now, aSecond, most);
    return have >= n;
  }

  bool full(int now, int aSecond, int most) => has(most, now, aSecond, most);
}

/// What a room keeps: the hash of its token, its packets oldest first, how many bytes they come to and how many of
/// those are in memory alone, and the place whoever began it came from.
class _KeptBox {
  _KeptBox(this.hash, this.by);
  final String hash;
  final int by;
  final List<_Held> frames = [];
  int bytes = 0, mem = 0;

  /// How many of them are reactions ([Hub.toRoomReaction]).
  int reactions = 0;
}

/// What one place has put here that still stands: kept by rooms and held for people away.
class _Use {
  int keptBytes = 0, keptN = 0, keptRooms = 0, mailCost = 0, mailN = 0;
  bool get none => keptBytes == 0 && keptN == 0 && keptRooms == 0 && mailCost == 0 && mailN == 0;
}

/// A room while someone is in it: who, and for a read-only room whose it is and who may post.
class _Room {
  _Room(this.hash, {this.owner, this.only = false}) : ownerId = owner == null ? '' : Hub.nameOf(Hub._unhex(owner)) {
    if (owner != null) writers.add(ownerId);
  }

  /// SHA-256 of the room's token, in hex.
  final String hash;

  /// The place that opened it ([Hub._roomsBy]; '' where not known), and whether anyone has come into it.
  String by = '';
  bool used = false;

  /// A read-only room's circle owner (their public key, 33 bytes in hex) and name; null for an ordinary room.
  final String? owner;
  final String ownerId;

  /// Who may post in a read-only room: the owner and the admins they signed. In an admins-only room ([only]), who may
  /// be in it at all.
  final Set<String> writers = {};

  /// An admins-only room: only [writers] come into it.
  final bool only;

  /// The generation of the admin list [writers] came from; -1 before any.
  int gv = -1;
  /// Each member by name, with every device of theirs in the room.
  final Map<String, List<_End>> members = {};
}
