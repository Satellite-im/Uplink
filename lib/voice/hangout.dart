import '../me/cosmetics.dart';
import 'dart:async';
import '../games/game_activity.dart';
import '../names.dart';
import 'dart:convert';
import 'dart:io';
import '../platform_info.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../files/file_kinds.dart';
import '../files/files_model.dart';
import '../mentions.dart';
import '../net/crypto.dart';
import '../net/hub_carrier.dart';
import 'channels.dart' show AppHangoutStore;
import '../circles/welcome.dart' show ReadOnlyRoom;
import '../circles/blend.dart' show BlendKeys, BlendTag;
import '../circles/circle_keys.dart';
import 'roles.dart';
import 'web_roster.dart';
import 'voice.dart';
import '../me/me.dart' show Me;
import '../me/pictures.dart';
import 'message_card.dart';
import 'plugin_note.dart';
import 'space_reactions.dart';
import 'space_history.dart';
import 'seal_check.dart' show sealsAtOnce, signSeal;
import 'space_seals.dart';
import 'polls.dart';
import '../analytics/analytics.dart';
import '../typing.dart';
import '../l10n/words.dart';
import '../automod/automod.dart';
import '../automod/automod_signed.dart';

export 'plugin_note.dart';
export 'space_reactions.dart';
export 'polls.dart';

/// A hangout's chat, and its roles kept and enforced (Matt, 2026-11-15: "Implement a permissions system similar to
/// discord for hangouts and add a chat to hangouts so the whole group can send messages to the hangout as well as
/// voice and video, make default roles such as admin, moderator, member").
///
/// **Its room.** Beside the call's room each hangout has a chat room on the hub (VoiceChannel.chatRoom), sealed with
/// the same key, which anyone looking at the hangout is in, in the call or not. Everything here goes through it:
/// messages, deletions, the roster (lib/voice/roles.dart) and what moderators do.
///
/// **History.** Each device keeps the last [keep] messages it saw ([HangoutStore]); coming in, it asks for what it
/// missed and the one there with the lowest id answers, so one copy comes back, not one from each. The roster comes
/// the same way, from anyone whose is newer and checks out. The hub keeps too, sealed, what a latecomer must have (a
/// message, an edit, a deletion, a vote, the roster, the description: [_say] with keep), for one whose app was closed.
///
/// **Enforcement.** Each device does what the roster says of what it hears: a message from someone who may not write
/// is not shown, a deletion by someone who may not delete is ignored, someone muted for everyone is silenced on every
/// device ([onRoster]: lib/voice/channels.dart), someone banned is not answered at all, and a device told to leave by
/// someone above it with the right to remove people leaves.
class HangoutRoom extends ChangeNotifier {
  /// Someone not heard here at all besides the banned: put out of the circle this space is in (Voice sets it).
  bool Function(String id)? shut;

  /// Who may post here, where not everyone may: a circle's read-only space lets its owner and admins alone (Matt,
  /// 2026-11-20; lib/circles/welcome.dart). Null: everyone the roster lets. What anyone else says is dropped.
  bool Function(String id)? mayPost;

  /// In a paid circle where posts cost (lib/circles/paid_circle.dart): this device's post with its receipt, signed as it
  /// goes; null where its balance doesn't hold one more, and it doesn't go. Null: posts go as they are.
  HangoutMessage? Function(HangoutMessage m)? stamp;

  /// Whether this device's balance holds one more post here (shown as not writable where not). Null: it does.
  bool Function()? mayPay;

  /// Whether a post heard pays its way (its receipt checked against the chain): one that doesn't isn't shown. Null:
  /// every post does.
  Future<bool> Function(HangoutMessage m)? pays;

  /// A read-only space's room on the relay, bound to its circle owner's key, where the hub itself refuses anyone but the
  /// owner and admins ([setReadOnly]); null for the space's ordinary room.
  ReadOnlyRoom? get readOnly => _readOnly;
  ReadOnlyRoom? _readOnly;

  /// The room on the relay this chat is in: its read-only one, else the space's own. Messages are kept on the device
  /// under the space's own either way, so a space made read-only keeps what was said in it.
  String get hubRoom => _readOnly?.room ?? channel.chatRoom;

  /// The room [open] joined, left by [close].
  String? _inRoom;

  /// Makes this a read-only space's chat ([ro]), or an ordinary one again (null): into the other room where it is open;
  /// the relay told of a new admin list where only that changed.
  Future<void> setReadOnly(ReadOnlyRoom? ro) async {
    if (ro == _readOnly) return;
    final moved = (ro?.room ?? channel.chatRoom) != hubRoom;
    _readOnly = ro;
    if (!opened) return;
    if (moved) {
      await close();
      await open();
    } else if (ro != null && route is ReadOnlyRoute) {
      (route as ReadOnlyRoute).anchor(ro.room, ro.grantsJson);
    }
    notifyListeners();
  }

  /// Speaks for nobody's profile: its greeting carries [name] alone, and it hands out no picture (Claude's own room,
  /// lib/circles/claude_voice.dart), never the device owner's.
  final bool bare;

  HangoutRoom({required this.channel, required VoiceRoute route, required this.name, this.username, this.signer, HangoutStore? store, this.bare = false})
      : _route = route,
        store = store ?? MemoryHangoutStore() {
    roster = this.store.roster(channel.chatRoom) ?? Roster.first(channel.owner, kind: channel.kind);
    // A kept roster for another owner is not this space's: start from the first.
    if (roster.owner != channel.owner) roster = Roster.first(channel.owner, kind: channel.kind);
    messages = this.store.messages(channel.chatRoom);
    _loadAbout();
    _loadPin();
    _loadAutomod();
    _loadVotes();
    _loadReactions();
    _loadUnsaid();
    _loadUnsent();
    _loadUsernames();
    _loadWorn();
    _loadTombs();
    _loadSigning();
    if (channel.web != null) _insideIds;
  }

  /// The most messages a device keeps of one space's chat: a month of it, as the relay keeps (relay/lib/hub.dart
  /// roomKeepFor, roomKeepFrames), where it keeps them in files (lib/voice/space_history.dart; Matt, 2026-12-05: "cache
  /// messages for up to 30 days on the relay so circles and spaces don't loose messages"); the newest 300 where they go
  /// in the app's choices (a browser), as every device kept before.
  static int get keep => SpaceHistory.instance.on ? keepMost : keepFew;
  static const keepMost = 5000, keepFew = 300;

  /// How long a device keeps a space's messages where it keeps a month: past it, all but the newest [keepFew] go.
  static const keepFor = Duration(days: 30);

  /// The most a device asks by ([_askSync]'s ids, which go in one packet of the relay's 64 KB) and hands over to one
  /// that asks what it missed.
  static const askMost = 2000, answerMost = 1000;

  /// [all], sorted oldest first, as a device keeps them: at most [keep]; where it keeps a month, none older than
  /// [keepFor] beyond the newest [keepFew], so a quiet space still shows its last words.
  @visibleForTesting
  static List<HangoutMessage> kept(List<HangoutMessage> all, {DateTime? now}) {
    var out = all.length > keep ? all.sublist(all.length - keep) : all;
    if (keep > keepFew && out.length > keepFew) {
      final cutoff = (now ?? DateTime.now()).subtract(keepFor).millisecondsSinceEpoch;
      final firstFew = out.length - keepFew;
      var from = 0;
      while (from < firstFew && out[from].at < cutoff) {
        from++;
      }
      if (from > 0) out = out.sublist(from);
    }
    return out;
  }

  /// The space: replaced, same seed, when the circle it is in changes its kind ([updateChannel]).
  VoiceChannel channel;

  /// The way to the relay: replaced when the app moves to another relay ([useRoute]).
  VoiceRoute get route => _route;
  VoiceRoute _route;
  final HangoutStore store;

  /// What this install signs rosters with; null where it can't (it then changes nothing).
  final NetSigner? signer;

  /// The circle keys a circle's space is sealed with (GMFB-26, lib/circles/circle_keys.dart): the app's own unless a
  /// test gives its own. A space of no circle, or none here, is sealed with its seed's key alone, as before.
  /// A message was said here (sent, or heard as it came): a circle's key is made anew on its schedule only where
  /// something has been said under it (CircleKeys.noteSaid, CircleKeys.renews).
  void _noteSaid() {
    final circle = channel.circle;
    if (circle != null && !channel.blend && !channel.webOpen) circleKeys?.noteSaid(circle);
  }

  CircleKeys? get circleKeys => _circleKeys ?? CircleKeys.app;
  set circleKeys(CircleKeys? k) => _circleKeys = k;
  CircleKeys? _circleKeys;

  /// [clear] sealed for this space: under the circle's newest key held, for a circle's space. Null where a newer key
  /// of the circle is known than this device holds: never sealed under an older one, which someone put out may hold
  /// (GMFB-26 review, finding 3); the caller keeps it until the key comes.
  ///
  /// In a space open to websites ([VoiceChannel.web]), only what is said for everyone goes under the space's own key;
  /// [inside] is for the circle alone ([_inside]), under a key no page holds.
  Uint8List? _seal(List<int> clear, {bool inside = false}) {
    // A blend's chat: under the blend's key alone (lib/circles/blend.dart); null until it is here.
    if (channel.blend) return blendKeys.seal(channel.seed, channel.key, 'space', clear);
    final circle = channel.circle, k = circleKeys;
    if (circle != null && channel.web != null) {
      if (!inside) return NetCrypto.seal(channel.key, clear);
      return k == null ? NetCrypto.seal(_insideKey(circle), clear) : k.seal(circle, _insideKey(circle), 'space', clear);
    }
    return circle == null || k == null ? NetCrypto.seal(channel.key, clear) : k.seal(circle, channel.key, 'space', clear);
  }

  // --- open to websites ([VoiceChannel.webOpen]; Matt, 2026-12-12) ----------------------------------------------------
  //
  // A page with the SDK's chat holds the space's link: its seed, never the circle's, and no circle key. What people
  // write there goes under the space's own key, as in a standalone space; the seed was made as the space was opened, so
  // the relay holds nothing older under it. All else is the circle's, sealed so a page can't open it: who each member is
  // (every member's device is in the room, whether they ever write or not: pictures, statuses, games, typing), and
  // whatever came under a circle's key, as an app from before this says everything, which is never said to a page.
  // Closed again ([VoiceChannel.web] 0), everything is the circle's, since the link is still about.
  //
  // Whoever the link reaches is a stranger with a name of their own choosing, and as many ids as they like. What the
  // circle lets everyone in it do (its files, asking its Claude, which the owner pays for) is for those who show with
  // each message that they hold the circle's key ([_proof]).

  /// The key [circle]'s own words go under in a space open to websites: from the circle's seed and the space's key
  /// together, so a circle that has no key of its own yet isn't read by a page either.
  Uint8List _insideKey(String circle) => _insideKeys['$circle|${channel.seed}'] ??= NetCrypto.hkdf(salt: NetCrypto.unhex(circle), ikm: channel.key, info: utf8.encode('ghost-circle web space v1|inside'));
  final Map<String, Uint8List> _insideKeys = {};

  /// Whether the packet [_open] last opened was the circle's own, in a space open to websites.
  bool _wasInside = false;

  /// Who has spoken here as one of the circle (a packet only a member could seal): they answer each other.
  final Set<String> _insiders = {};

  /// While a page's question is answered: what is said goes as it was asked, under the space's own key.
  bool _answeringWeb = false;

  /// What a space open to websites says to pages as well; its description, its pin and putting someone out are the
  /// circle's own, and not taken from a page ([_heard]).
  static const _webWords = {'msg', 'edit', 'del', 'vote', 'react', 'roster', 'automod', 'amok'};

  /// The ids of messages here that are the circle's alone: come or said under a circle's key. Kept (`:i`), so that no
  /// restart has one handed to a page.
  late final Set<String> _insideIds = _loadInside();

  /// What was kept; or, the first time this device sees the space open, all it holds. An opened space starts with
  /// nothing (Circles.setWeb), so whatever is here is from before: a list marked by hand, over the space's old seed.
  Set<String> _loadInside() {
    final st = store;
    final had = {for (final m in messages) m.id};
    if (st is! HangoutVotesStore) return had;
    final votes = st as HangoutVotesStore;
    try {
      if (votes.votesOf('${channel.chatRoom}:i') case final kept?) return {for (final x in jsonDecode(kept) as List) '$x'};
    } catch (_) {}
    votes.keepVotes('${channel.chatRoom}:i', jsonEncode([...had]));
    return had;
  }

  void _keepInside(Iterable<String> ids) {
    final more = [for (final id in ids) if (!_insideIds.contains(id)) id];
    if (more.isEmpty) return;
    _insideIds.addAll(more);
    while (_insideIds.length > keep * 2) {
      _insideIds.remove(_insideIds.first);
    }
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:i', jsonEncode([..._insideIds]));
  }

  /// Whether [what] is for the circle alone, in a space that is or was open to websites: all of it once closed; while
  /// open, all but what is written there, and what says how the space is run. What answers one of the circle's own
  /// messages carries its words or names it, so it stays inside as well.
  bool _circlesOwn(Map<String, Object?> what) {
    if (channel.web == null || channel.circle == null) return false;
    if (!channel.webOpen || !_webWords.contains(what['t'])) return true;
    final reply = what['rp'], approval = what['t'] == 'amok' ? what['a'] : null;
    return {what['id'], what['p'], what['th'], if (reply is Map) reply['id'], if (approval is Map) approval['m']}.any(_insideIds.contains);
  }

  bool _inside(Map<String, Object?> what) {
    final own = !_answeringWeb && _circlesOwn(what);
    if (own && what['t'] == 'msg') _keepInside(['${what['id']}']);
    return own;
  }

  /// What shows the message [id] of this device's comes from someone in the circle (`im`): its id and writer, sealed
  /// under the circle's newest key. No page has one, nor anyone put out, who keeps the circle's seed and may come back
  /// by the space's link under another id. Null outside a space open to websites, or without the key.
  String? _proof(String id) {
    final circle = channel.circle, k = circleKeys;
    if (circle == null || !channel.webOpen) return null;
    final what = utf8.encode('$id|$me'), base = _insideKey(circle);
    final sealed = k == null ? NetCrypto.seal(base, what) : k.seal(circle, base, 'web member', what);
    return sealed == null ? null : base64Encode(sealed);
  }

  /// Whether [im] is the [_proof] of [from]'s message [id], under the circle's key now or the one before for the moments
  /// after a change ([CircleKeys.stale]); [unknown] where this device has not got that key yet.
  ({bool good, bool unknown}) _proves(Object? im, String id, String from) {
    final circle = channel.circle, k = circleKeys;
    if (circle == null || im is! String || im.length > 600) return (good: false, unknown: false);
    try {
      final b = base64Decode(im), base = _insideKey(circle);
      final o = k == null ? (clear: NetCrypto.open(base, b), unknown: false, stale: false) : k.open(circle, base, 'web member', b);
      final clear = o.clear;
      return (good: clear != null && !o.stale && utf8.decode(clear) == '$id|$from', unknown: clear == null && o.unknown);
    } catch (_) {
      return (good: false, unknown: false);
    }
  }

  /// The ids of messages here whose writer showed they are in the circle ([_proves]), as they came or as another of the
  /// circle handed them on. Kept (`:p`): the key they showed it with changes.
  late final Set<String> _proved = {
    for (final x in _votesKept('p') ?? const []) '$x',
  };

  List? _votesKept(String part) {
    final st = store;
    try {
      if (st is HangoutVotesStore) return jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:$part') ?? 'null') as List?;
    } catch (_) {}
    return null;
  }

  void _keepProved(Iterable<String> ids) {
    final more = [for (final id in ids) if (!_proved.contains(id)) id];
    if (more.isEmpty) return;
    _proved.addAll(more);
    while (_proved.length > keep * 2) {
      _proved.remove(_proved.first);
    }
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:p', jsonEncode([..._proved]));
  }

  /// Whether [m] is from someone in the circle: always, but in a space open to websites, where it may be a page's.
  bool fromCircle(HangoutMessage m) => channel.web == null || m.from == me || _proved.contains(m.id) || _insideIds.contains(m.id);

  /// Whether [m] is the circle's alone, in a space open to websites: not for a page, nor what is said from it.
  bool circleOnly(HangoutMessage m) => channel.web != null && _insideIds.contains(m.id);

  /// Has what answers the message [id] here stay the circle's, for a connection of its own that may not have heard how
  /// it came (Claude's: lib/circles/claude_voice.dart).
  void keepForCircle(String id) {
    if (channel.web != null) _keepInside([id]);
  }

  /// Whether this device's person has written here where pages read it: only then are they named to one.
  bool get _spokeOnWeb => channel.webOpen && messages.any((m) => samePerson(m.from, me) && !_insideIds.contains(m.id));

  /// Says who this is to the pages here, once their person has written: the name their messages carry, and no more.
  void _hiWeb({String? to}) {
    if (!opened || !_spokeOnWeb) return;
    _answeringWeb = true;
    try {
      _say({'t': 'hi', 'n': name, 'a': false}, to: to);
    } finally {
      _answeringWeb = false;
    }
  }

  /// The roster pages go by here (lib/voice/web_roster.dart), and when this device last said it.
  WebRoster? _webRoster;
  int _webSaidAt = 0;
  bool _webLoaded = false, _mirroring = false, _mirrorAgain = false;

  @visibleForTesting
  WebRoster? get webRoster => _webRoster;

  /// How long before it and the automod's rules are said again: well inside the month the relay keeps.
  static const webAgainEvery = Duration(days: 20);

  void _loadWebRoster() {
    if (_webLoaded) return;
    _webLoaded = true;
    final st = store;
    if (st is! HangoutVotesStore) return;
    try {
      final j = jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:w') ?? '{}') as Map;
      _webRoster = WebRoster.read(j['r'], owner: channel.owner, room: channel.chatRoom);
      _webSaidAt = j['at'] is int ? j['at'] as int : 0;
    } catch (_) {}
  }

  void _takeWebRoster(WebRoster r, {bool said = false}) {
    _webRoster = r;
    if (said) _webSaidAt = DateTime.now().millisecondsSinceEpoch;
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:w', jsonEncode({'r': r.json, 'at': _webSaidAt}));
  }

  void _heardWebRoster(Object? j) {
    _loadWebRoster();
    final r = WebRoster.read(j, owner: channel.owner, room: channel.chatRoom);
    if (r != null && r.replaces(_webRoster, owner: channel.owner)) _takeWebRoster(r);
  }

  /// What the circle says of this space, said in it in the words a page checks (lib/voice/web_roster.dart): who runs it,
  /// whoever it put out, and its automod's [rules]. By the owner's device; a ban by the admin whose list this is
  /// ([changedBy]) too, so it holds on pages with no owner about. Only where something changed, or once in
  /// [webAgainEvery], so the relay always has it for who comes.
  Future<void> mirrorToWeb({required Set<String> admins, required Set<String> moderators, required Set<String> removed, required AutomodRules rules, String changedBy = ''}) async {
    final s = signer;
    if (!channel.webOpen || s == null || !_in) return;
    // An id that isn't one would have a page refuse the whole roster, and every ban with it.
    Set<String> ids(Set<String> from) => {for (final id in from) if (WebRoster.isId(id)) id};
    admins = ids(admins);
    moderators = ids(moderators);
    removed = ids(removed);
    if (_mirroring) {
      _mirrorAgain = true;
      return;
    }
    _mirroring = true;
    _loadWebRoster();
    try {
      final held = _webRoster, owns = roster.isOwner(me);
      final old = DateTime.now().millisecondsSinceEpoch - _webSaidAt > webAgainEvery.inMilliseconds;
      WebRoster? next;
      if (owns && !(held?.says(admins: admins, moderators: moderators, removed: removed) ?? false)) {
        next = await WebRoster.byOwner(s, owner: channel.owner, room: channel.chatRoom, held: held, admins: admins, moderators: moderators, removed: removed, roles: Role.defaultsFor(channel.kind));
      } else if (!owns && changedBy == me && held != null && !(removed.length == held.banned.length && removed.containsAll(held.banned))) {
        next = await held.withBans(s, removed);
      } else if (old && held != null && (owns || held.manages(me))) {
        next = held;
      }
      if (!channel.webOpen || !_in) return;
      if (next != null) {
        _takeWebRoster(next, said: true);
        _say({'t': 'roster', 'r': next.json}, keep: true);
      }
      if (!owns) return;
      final am = _automod;
      if (jsonEncode((am?.rules ?? AutomodRules.defaults).toJson()) != jsonEncode(rules.toJson())) {
        await _publishAutomod(rules);
      } else if (old && am != null) {
        _say({'t': 'automod', 'a': am.toJson()}, keep: true);
      }
    } finally {
      _mirroring = false;
      if (_mirrorAgain) {
        _mirrorAgain = false;
        onMirror?.call();
      }
    }
  }

  /// Asks for [mirrorToWeb] again: what it was to say changed while it was saying it.
  void Function()? onMirror;

  /// Whether [by] may take [target]'s message away for being one of the circle's own moderators, in a space open to
  /// websites, where anyone may write.
  bool _webMod(String by, String target) => channel.webOpen && (moderates?.call(by) ?? false) && !(moderates?.call(target) ?? false) && !roster.isOwner(target);

  /// The blend keys a blend's chat is sealed under (lib/circles/blend.dart): the app's own unless a test gives its own.
  BlendKeys get blendKeys => _blendKeys ?? BlendKeys.app;
  set blendKeys(BlendKeys k) => _blendKeys = k;
  BlendKeys? _blendKeys;

  /// Whether the packet [_open] last opened came sealed with the seed's key alone, in a blend: only the blend's own
  /// words are taken so ([blendWords]), since a circle taken out of the blend still holds the seed.
  bool _plain = false;

  /// What a blend says sealed with the seed's key alone: its list, a circle saying it came or went, and asking for the
  /// list (lib/circles/blends.dart). Each is checked by its signature or its circle's secret, not by the seal.
  static const blendWords = {'blend', 'blend?', 'blend-hi', 'blend-bye'};

  /// Told each time this device is in the room: opened, or back after the relay dropped.
  void Function()? onOpened;

  /// Told of the blend's own words heard here ([blendWords]), with who said them.
  void Function(String from, Map<String, dynamic> said)? onBlend;

  /// Told when something here waits for the blend's key, or came under one this device lacks: the list is asked for.
  void Function()? onBlendKeyMissing;

  /// The circle this device speaks from in a blend, for its messages and greeting; null where it is none.
  BlendTag? Function()? blendTag;

  /// Whether [by] may moderate [target] in a blend, beyond what the roster says: the host circle's moderators anyone,
  /// a guest circle's its own people (lib/circles/blends.dart). [tag] is the circle [target] speaks from, as said.
  bool Function(String by, String target, BlendTag? tag)? mayModerate;

  /// Whether this device's circle was taken out of the blend, or the blend ended (lib/circles/blends.dart outOf).
  bool Function()? blendOut;

  /// Whether this is a blend this device's circle is no longer in: it holds the keys of before, under which whatever it
  /// said would look sent here and reach nobody (those still in take nothing under an old key), so nothing is said, and
  /// the screen says the circle is out (Matt, 2026-11-29: "find ways to make it more intuitive to use").
  bool get outOfBlend => channel.blend && (blendOut?.call() ?? false);

  /// The circle each person here speaks from in a blend, as their messages and greetings say, by id.
  final Map<String, BlendTag> blendTags = {};

  bool _blendMod(String by, String target) => channel.blend && (mayModerate?.call(by, target, blendTags[target]) ?? false);

  /// Says [what] to the room sealed with the seed's key alone: a blend's own words ([blendWords]), which a device
  /// without the blend's key has to read.
  void sayPlain(Map<String, Object?> what, {bool keep = false}) {
    if (!opened) return;
    try {
      final sealed = NetCrypto.seal(channel.key, utf8.encode(jsonEncode(what)));
      final r = route;
      if (keep && r is HubVoiceRoute) {
        r.sendKept(_inRoom ?? hubRoom, sealed);
      } else {
        r.send(_inRoom ?? hubRoom, sealed);
      }
    } catch (_) {}
  }

  /// [bytes] opened for this space: under an epoch of the circle's key, or the seed's key. One under a key this device
  /// lacks is kept, opened again when the key comes, and the key asked for (finding 4).
  Uint8List? _open(Uint8List bytes, String from, {bool reaction = false}) {
    _plain = false;
    _wasInside = false;
    if (channel.blend) {
      final o = blendKeys.open(channel.seed, channel.key, 'space', bytes);
      if (o.stale) return null;
      if (o.clear == null && o.unknown) {
        _unread.add((from: from, bytes: bytes, reaction: reaction));
        if (_unread.length > 200) _unread.removeAt(0);
        onBlendKeyMissing?.call();
        // The screen says it waits ([waitingForKey]).
        if (_unread.length == 1) notifyListeners();
      }
      _plain = o.plain;
      return o.clear;
    }
    final circle = channel.circle, k = circleKeys;
    final web = circle != null && channel.web != null;
    if (web) {
      // Under the space's own key: a page's words, or what was written for them; nothing once it is closed.
      final said = NetCrypto.open(channel.key, bytes);
      if (said != null) return channel.webOpen ? said : null;
      final own = k == null ? NetCrypto.open(_insideKey(circle), bytes) : null;
      if (own != null) {
        _wasInside = true;
        _insiders.add(from);
        return own;
      }
    }
    if (circle == null || k == null) return NetCrypto.open(channel.key, bytes);
    var o = k.open(circle, channel.key, 'space', bytes);
    // The circle's own words there; what opened above is an app's from before this, which seals all it says so.
    if (web && o.clear == null) o = k.open(circle, _insideKey(circle), 'space', bytes);
    if (web && o.clear != null && !o.stale) {
      _wasInside = true;
      _insiders.add(from);
    }
    // Under a key older than the circle's newest, past the moments after the change: it may be from someone put out,
    // who holds the seed and every key before (GMFB-26). What members said before is answered again under the newest
    // key when this device asks for what it missed.
    if (o.stale) return null;
    if (o.clear == null && o.unknown) {
      _unread.add((from: from, bytes: bytes, reaction: reaction));
      if (_unread.length > 200) _unread.removeAt(0);
      k.missing(circle);
      if (_unread.length == 1) notifyListeners();
    }
    return o.clear;
  }

  /// What came under a key this device lacks, and what it would have said: both wait for the key.
  final List<({String from, Uint8List bytes, bool reaction})> _unread = [];
  final List<({Map<String, Object?> what, bool keep, bool reaction})> _unsaid = [];

  /// The most kept to be said: past it the oldest goes.
  static const mostUnsaid = 100;

  /// What waits is kept with the space's other things (`:u`), so a restart doesn't lose it (B5).
  void _keepUnsaid() {
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:u', jsonEncode([for (final w in _unsaid) {'w': w.what, 'k': w.keep, 'r': w.reaction}]));
  }

  /// Reads back what was waiting to be said when the app last ran.
  void _loadUnsaid() {
    final st = store;
    if (st is! HangoutVotesStore) return;
    try {
      for (final j in jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:u') ?? '[]') as List) {
        if (j is Map && j['w'] is Map) _unsaid.add((what: (j['w'] as Map).cast<String, Object?>(), keep: j['k'] == true, reaction: j['r'] == true));
      }
    } catch (_) {}
  }

  /// What was said here while the relay couldn't take it (between connections, or the room not joined again yet), to go
  /// as soon as the room is joined: it was dropped before, so a phone's messages written while its connection came back
  /// never reached the others or its own computer (Matt, 2026-12-04: "a lot of messages we send on phone are lost on
  /// desktop"). Kept with the space's other things (`:o`), so a restart doesn't lose it; a message going twice is taken
  /// once (by its id).
  final List<({Map<String, Object?> what, bool reaction})> _unsent = [];

  /// The most kept to go: past it the oldest goes.
  static const mostUnsent = 200;

  void _keepUnsent() {
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:o', jsonEncode([for (final w in _unsent) {'w': w.what, 'r': w.reaction}]));
  }

  void _loadUnsent() {
    final st = store;
    if (st is! HangoutVotesStore) return;
    try {
      for (final j in jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:o') ?? '[]') as List) {
        if (j is Map && j['w'] is Map) _unsent.add((what: (j['w'] as Map).cast<String, Object?>(), reaction: j['r'] == true));
      }
    } catch (_) {}
  }

  void _notSent(Map<String, Object?> what, {bool reaction = false}) {
    _unsent.add((what: what, reaction: reaction));
    if (_unsent.length > mostUnsent) _unsent.removeAt(0);
    _keepUnsent();
  }

  /// What couldn't go before goes now, in the order it was said.
  void _sendUnsent() {
    if (_unsent.isEmpty) return;
    final waiting = [..._unsent];
    _unsent.clear();
    _keepUnsent();
    for (final w in waiting) {
      w.reaction ? _sendReaction(w.what) : _say(w.what, keep: true);
    }
  }

  /// How many of what was said here wait to go, for a test: those being signed first ([_signing]) among them, since
  /// what is said while the relay can't be reached is found so only once it is signed and tried (the live suite's
  /// "written by Sam offline", counted the moment it was written).
  @visibleForTesting
  int get unsent => _unsent.length + _signing.where((w) => w.keep || w.reaction).length;

  /// Queues [what] until the circle's key comes.
  void _wait(Map<String, Object?> what, {bool keep = false, bool reaction = false}) {
    _unsaid.add((what: what, keep: keep, reaction: reaction));
    if (_unsaid.length > mostUnsaid) _unsaid.removeAt(0);
    _keepUnsaid();
    final circle = channel.circle;
    if (channel.blend) {
      onBlendKeyMissing?.call();
    } else if (circle != null) {
      circleKeys?.missing(circle);
    }
    notifyListeners();
  }

  /// Whether what is said here waits for the circle's new key: the screen says so.
  bool get waitingForKey => !outOfBlend && (_unsaid.isNotEmpty || (channel.blend ? !blendKeys.has(channel.seed) : (channel.circle != null && !channel.webOpen && (circleKeys?.lacking(channel.circle!) ?? false))));

  /// The circle's key came: what waited is said, and what couldn't be read is read.
  void _keyCame() {
    final circle = channel.circle, k = circleKeys;
    // With no circle keys (switched off, or a space of no circle), what a build with them on left waiting goes now,
    // under the seed's key, rather than wait for a key that never comes (third review, item 4).
    if (channel.blend ? !blendKeys.has(channel.seed) : (circle != null && k != null && k.lacking(circle))) return;
    final said = [..._unsaid];
    _unsaid.clear();
    _keepUnsaid();
    for (final w in said) {
      w.reaction ? _sendReaction(w.what) : _say(w.what, keep: w.keep);
    }
    final unread = [..._unread];
    _unread.clear();
    for (final u in unread) {
      u.reaction ? _heardReaction(u.from, u.bytes) : _heard(u.from, u.bytes);
    }
    notifyListeners();
  }
  /// Everything the room says but its words: who is here and what they say of themselves, the roles, the description,
  /// the pin, what the automod holds, the keys. Not a message, an edit, a deletion, a vote, a reaction or a file on its
  /// way, of which a busy space has several a second; but told too where a message changes who is known to write here, or
  /// is this person's own. For what draws the people or the rules and no message (the members, the composer); whatever
  /// draws the words listens to the room itself, which tells both (docs/performance-audit-2.md, finding 2).
  Listenable get shape => _shape;
  final _RoomShape _shape = _RoomShape();

  /// How many times the room has told anything but a message coming in: what is the same for a chat's rows while this
  /// is, but for the new message and the rows beside it (lib/ui/hangout_screen.dart).
  int get changes => _changes;
  int _changes = 0;

  @override
  void notifyListeners() {
    _changes++;
    super.notifyListeners();
    _shape.say();
  }

  /// The words changed and nothing else ([shape] isn't told); [came]: by messages coming in alone ([changes]).
  void _said({bool came = false}) {
    if (!came) _changes++;
    super.notifyListeners();
  }

  String name;
  String? username;

  late Roster roster;
  late List<HangoutMessage> messages;

  /// Who is in the chat room now, with what they said of themselves.
  final Map<String, HangoutPerson> present = {};

  /// The username each install here has said it goes by, kept after it leaves: one person's phone and paired computer
  /// are two installs here under one username.
  final Map<String, String> usernames = {};

  /// The most usernames kept of one space, the newest heard last.
  static const usernamesKept = 500;

  /// Takes [username] as what [from] goes by, and keeps it for the next visit (Matt, 2026-11-29: "I'm unable to send a
  /// friend request to this user, and they can't send one to me"): a card opened on someone who is not in the space
  /// just now knew no username, so it offered no friend request. Kept with the polls' votes, under a key of its own.
  void _heardUsername(String from, String username) {
    if (usernames[from] == username) return;
    usernames.remove(from);
    usernames[from] = username;
    while (usernames.length > usernamesKept) {
      usernames.remove(usernames.keys.first);
    }
    final s = store;
    if (s is HangoutVotesStore) (s as HangoutVotesStore).keepVotes('${channel.chatRoom}:n', jsonEncode(usernames));
  }

  void _loadUsernames() {
    final s = store;
    if (s is! HangoutVotesStore) return;
    try {
      final kept = jsonDecode((s as HangoutVotesStore).votesOf('${channel.chatRoom}:n') ?? '{}');
      if (kept is Map) usernames.addAll({for (final e in kept.entries) if (e.value is String && (e.value as String).isNotEmpty) '${e.key}': e.value as String});
    } catch (_) {}
  }

  /// What each install here last said its profile wears, kept after it leaves (Matt, 2026-12-06, of a circle with
  /// people on other relays: "users decorations like nametags and more aren't carrying across relays"). Their
  /// decorations were drawn only from the greeting of someone in the space just now, so whoever had left, or was in
  /// another of the circle's spaces, showed none: their nameplate over their lines, the frame round their face, their
  /// card. Kept with the usernames, under a key of its own; nothing kept for someone who wears nothing.
  final Map<String, Cosmetics> worn = {};

  /// What [id] wears, as far as this space knows: their last greeting heard here, now or before. [worn] has each
  /// greeting as it comes, so it goes first: someone the relay says came is present before their greeting is heard,
  /// wearing nothing yet.
  Cosmetics wornBy(String id) => worn[id] ?? present[id]?.cosmetics ?? Cosmetics.none;

  void _heardWorn(String from, Cosmetics c) {
    final was = worn[from];
    if (was == c || (was == null && c.isEmpty)) return;
    worn.remove(from);
    if (!c.isEmpty) worn[from] = c;
    while (worn.length > usernamesKept) {
      worn.remove(worn.keys.first);
    }
    final s = store;
    if (s is HangoutVotesStore) (s as HangoutVotesStore).keepVotes('${channel.chatRoom}:cx', jsonEncode({for (final e in worn.entries) e.key: e.value.toJson()}));
  }

  void _loadWorn() {
    final s = store;
    if (s is! HangoutVotesStore) return;
    try {
      final kept = jsonDecode((s as HangoutVotesStore).votesOf('${channel.chatRoom}:cx') ?? '{}');
      if (kept is! Map) return;
      for (final e in kept.entries) {
        final c = Cosmetics.fromJson(e.value);
        if (c != null && !c.isEmpty) worn['${e.key}'] = c;
      }
    } catch (_) {}
  }

  /// Whether [m] mentions the person on this device: this install, or another install of theirs (their phone, their
  /// computer), known by saying the same username as this one does (Matt, 2026-11-19: "Add mentions support to spaces
  /// and circles with the @user prefix").
  bool mentionsMe(HangoutMessage m) {
    if (m.mentions.isEmpty || m.from == me) return false;
    final mine = username;
    // Written by another install of this person's: not a mention to be told of.
    if (mine != null && mine.isNotEmpty && usernames[m.from] == mine) return false;
    return m.mentions.any((x) => x.id == me || (mine != null && mine.isNotEmpty && usernames[x.id] == mine));
  }

  /// Set when someone with the right to told this device to leave, or it was banned: why.
  String? putOut;
  bool opened = false;

  /// Told when the roster changes, to do what it says in the call (who is heard, who is seen).
  void Function(Roster roster)? onRoster;

  /// Told of the messages the chat takes in that it did not have, sent here or heard (a mention's notification:
  /// lib/voice/mention_alerts.dart).
  void Function(List<HangoutMessage> fresh)? onFresh;

  /// Told of the words between an SMS space's texting phone and its members' phones, each a map whose `t` is `sms?`
  /// or `sms#` (lib/circles/sms_space.dart): said to one device alone, never kept, ignored by an older build.
  void Function(String from, Map<String, dynamic> said)? onSignal;

  /// Says [what] to the chat room, for [onSignal]'s words: with `to`, to that one person's devices alone.
  void signal(Map<String, Object?> what) => _say(what);

  /// Tells the room this device is typing ([on]) or stopped (lib/typing.dart): passed on by the relay, never kept,
  /// passed over by a build from before it.
  void sayTyping(bool on) => _say({'t': 'typing', 'on': on});

  /// This room's chat, as lib/typing.dart keys it.
  String get typingChat => Typing.roomChat(hubRoom);

  final List<StreamSubscription<Object?>> _subs = [];

  String get me => route.me;

  /// Whether this device's person may do [p] here, by the roster.
  bool can(Perm p) => roster.can(me, p);

  /// Joins the chat room on the hub, says who this is, and asks those here for what was missed (messages since the
  /// newest held, a newer roster, a newer description). Does nothing where already open.
  Future<void> open() async {
    if (opened) return;
    opened = true;
    putOut = roster.banned.contains(me) ? 'You were banned from this space.' : null;
    final at = _inRoom = hubRoom;
    final circle = channel.circle, keys = circleKeys;
    if (circle != null && keys != null) _subs.add(keys.taken.where((s) => s == circle).listen((_) => _keyCame()));
    _subs.add(blendKeys.taken.where((s) => s == channel.seed).listen((_) => _keyCame()));
    if (channel.blend) _subs.add(blendKeys.replaced.where((s) => s == channel.seed).listen((_) => _keySettled()));
    _subs.add(route.packets.where((p) => p.room == at).listen((p) => _heard(p.from, p.bytes)));
    _subs.add(route.events.where((e) => e.room == at).listen(_event));
    // Reactions as packets of their own (relay/lib/hub.dart toRoomReaction): nothing else is taken from one.
    if (route is ReactionRoute) _subs.add((route as ReactionRoute).reactionPackets.where((p) => p.room == at).listen((p) => _heardReaction(p.from, p.bytes)));
    // Holding nothing of it (new here, or its file gone): handed all the relay keeps of it, not only what came since this
    // device last joined.
    if (messages.isEmpty && route is HubVoiceRoute) (route as HubVoiceRoute).askAllKept(at);
    final List<String> there;
    try {
      final ro = _readOnly;
      final r = route is ReadOnlyRoute ? route as ReadOnlyRoute : null;
      there = ro != null && r != null ? await r.joinReadOnly(at, channel.chatToken, ro.join) : await route.join(at, channel.chatToken);
    } catch (_) {
      // Not in yet (the relay server slow to answer): in as soon as it is, when [_event] hears who is here.
      _dropped = true;
      return;
    }
    _in = true;
    for (final id in there) {
      present[id] = present[id] ?? HangoutPerson(id);
    }
    onOpened?.call();
    _hi(ask: true);
    _askSync();
    // What waited from before a restart goes now, where the key is here, and what the relay couldn't take before.
    if (_unsaid.isNotEmpty) _keyCame();
    _sendUnsent();
    if (channel.blend) _keySettled();
    notifyListeners();
  }

  /// The most of this device's own messages said again once a blend's key is settled ([_keySettled]), newest first.
  static const resaidMost = 100;

  /// A blend's key replaced by the one the host's record names (BlendKeys.take's settle): what this device said under
  /// the one it had reached nobody, and what the others said under the right one never opened here. Its own messages of
  /// the relay's month go again (taken once each by their id), and what was missed is asked for.
  void _keySettled() {
    if (!_in || !blendKeys.settled(channel.seed)) return;
    final since = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    final mine = [for (final m in messages) if (m.from == me && m.at >= since) m];
    for (final m in mine.length > resaidMost ? mine.sublist(mine.length - resaidMost) : mine) {
      // Its seals with it where they hold whole; none where its edit came unsigned (a seal that can't be checked would
      // have it dropped).
      _say({'t': 'msg', ...(m.handable ? m : m.copyWith(unsealed: true)).toJson()}, keep: true);
    }
    _askSync();
  }

  /// The app moved to another relay (Channels' route followed it): this chat on the new one, in its room there where it
  /// was open (Matt, 2026-12-06: "you can see that only the seattle relay messages are coming through"). Before, a chat
  /// made before the move kept the route over the relay left behind, whose connection had stopped, so after moving
  /// relays (by hand, or the fastest relay chosen 8 s after start) nothing was sent from it or heard in it until the
  /// app was started again, while circles, which follow the route, showed everyone come.
  Future<void> useRoute(VoiceRoute r) async {
    if (identical(r, _route)) return;
    final was = opened;
    if (was) await close();
    _route = r;
    if (was) await open();
  }

  /// Leaves the chat room. What is held (messages, roster) stays, for the list and the next [open].
  Future<void> close() async {
    if (!opened) return;
    opened = false;
    _in = false;
    route.leave(_inRoom ?? hubRoom);
    _inRoom = null;
    // Taken out first: an open() while these are cancelled starts a list of its own.
    final subs = [..._subs];
    _subs.clear();
    for (final s in subs) {
      await s.cancel();
    }
    present.clear();
    notifyListeners();
  }

  /// Said again when this device goes in or out of the call, or its name changes.
  void sayMe({bool? inVoice}) {
    if (inVoice != null) _inVoice = inVoice;
    _hi();
  }

  /// This device is in the space's call now: said in its 'hi' (`a`).
  bool _inVoice = false;

  /// The song this device plays to the space's call as its DJ (lib/voice/spotify.dart), said in its 'hi' (`mp`) so the
  /// circle's list shows it to whoever is not in the call; '' for none. Said again only as it changes.
  String _music = '';
  void sayMusic(String song) {
    final cut = String.fromCharCodes(song.runes.take(HangoutPerson.musicMost));
    if (cut == _music) return;
    _music = cut;
    _hi();
  }

  /// What this device shows the space's call, said in its 'hi' (`pv`: 'c' its camera, 's' its screen) while it is in
  /// the call, so the circle's list marks it for whoever is not in the call (GMFB-66: "show what users are streaming
  /// and or sharing video"); '' for neither. Said again only as it changes. A build from before reads no `pv`.
  String _picture = '';
  void sayPicture({required bool camera, required bool screen}) {
    final now = screen ? 's' : (camera ? 'c' : '');
    if (now == _picture) return;
    _picture = now;
    _hi();
  }

  /// The song someone in the call plays to it, as they last said; null for none.
  String? get musicInCall {
    for (final p in present.values) {
      if (p.inVoice && p.music.isNotEmpty) return p.music;
    }
    return null;
  }

  /// Says who this is. [ask]: on coming in, those here answer with theirs. The relay tells the room someone came only
  /// with their first device, so a person's second device (one identity on a phone and its computer) was greeted by
  /// nobody and saw those here without their names until they spoke.
  void _hi({bool ask = false, String? to}) {
    // One that speaks for nobody's profile (Claude's own, lib/circles/claude_voice.dart): its name alone, never the
    // picture, look, status or game of whoever's device it runs on (Matt, 2026-12-01: Claude's lines showed his face
    // and name effect).
    if (bare) return _say({'t': 'hi', 'n': name, if (username != null) 'u': username, 'a': false, if (ask) 'q': true, if (channel.blend) 'cb': ?blendTag?.call()?.toJson()}, to: to);
    final me = Me.instance;
    _say({'t': 'hi', 'n': name, if (username != null) 'u': username, 'a': _inVoice, if (_inVoice && _music.isNotEmpty) 'mp': _music, if (_inVoice && _picture.isNotEmpty) 'pv': _picture, if (ask) 'q': true, if (me.status.isNotEmpty) 'st': me.status, if (me.picture.isNotEmpty) 'ph': ProfilePictures.hashOf(me.picture), if (GamePresence.instance.forSpaces != null) 'ga': GamePresence.instance.forSpaces!.toJson(), if (!me.cosmetics.isEmpty) 'cx': me.cosmetics.toJson(), if (channel.blend) 'cb': ?blendTag?.call()?.toJson()}, to: to);
  }

  /// Pictures asked for and not yet answered, by whose: one asking at a time for each person.
  final Map<String, Completer<String?>> _askedPictures = {};

  /// [id]'s profile picture: the one kept here where it is theirs now, else asked of them (`pic?`, answered `pic` by
  /// the person alone); null where they have none, or no answer comes within a few seconds.
  Future<String?> pictureOf(String id) async {
    final hash = present[id]?.pictureHash ?? '';
    // Here and saying no picture: none, whatever was kept from before (they took theirs away).
    if (present.containsKey(id) && hash.isEmpty) return null;
    final kept = ProfilePictures.instance.of(id, hash: hash.isEmpty ? null : hash);
    if (kept != null || hash.isEmpty) return kept;
    final asked = _askedPictures[id] ??= Completer<String?>();
    _say({'t': 'pic?', 'to': id});
    try {
      return await asked.future.timeout(const Duration(seconds: 6));
    } on TimeoutException {
      return null;
    } finally {
      _askedPictures.remove(id);
    }
  }

  /// When each newcomer was last greeted ([_greet]): once, whether they came with their first device or said hi asking.
  final Map<String, DateTime> _greeted = {};

  /// Says who this is for the newcomer [id], once in ten seconds for each.
  void _greet(String id) {
    final at = _greeted[id];
    if (at != null && DateTime.now().difference(at) < const Duration(seconds: 10)) return;
    _greeted[id] = DateTime.now();
    // To the newcomer alone where the relay can: said to the whole room by everyone in it, each coming in cost the
    // room's size squared in packets, which kept rooms to 64 (relay/lib/hub.dart maxRoom).
    _hi(to: id);
    _hiWeb(to: id);
  }

  // --- chat --------------------------------------------------------------------------------------------------------

  /// Writes [text] to the hangout; false where this device may not.
  bool send(String text, {List<Mention> mentions = const [], SpaceReply? reply, String? thread}) => sendWith(text: text, mentions: mentions, reply: reply, thread: thread);

  /// The chat itself: every message but those in a thread (GMFB-36).
  List<HangoutMessage> get timeline => [for (final m in messages) if (m.thread == null) m];

  /// The messages in [root]'s thread, oldest first.
  List<HangoutMessage> threadOf(String root) => [for (final m in messages) if (m.thread == root) m];

  /// How many are in each thread, by the message it hangs from, and the newest of each: for the line under it.
  Map<String, ({int count, HangoutMessage last})> get threads {
    final out = <String, ({int count, HangoutMessage last})>{};
    for (final m in messages) {
      final root = m.thread;
      if (root == null) continue;
      final had = out[root];
      out[root] = (count: (had?.count ?? 0) + 1, last: m);
    }
    return out;
  }

  /// Whether this device may write here at all: the roster's Send messages, and not put out. Files and stickers are
  /// part of writing (Matt, 2026-11-18): whoever may write may send them (in a circle its roles say more:
  /// lib/ui/space_chat_files.dart spaceMayAttach).
  bool get mayWrite => can(Perm.chat) && _mayAtAll;

  /// Whether this device may comment here: write in a thread, under a post, as a feed's members do where only its
  /// leaders post (Perm.comment, which Send messages covers).
  bool get mayComment => can(Perm.comment) && _mayAtAll;

  /// Whether this device may write in [thread], or in the chat itself where it is null.
  bool mayWriteIn(String? thread) => thread == null ? mayWrite : mayComment;

  /// Not put out, still in the blend, and let post and paid up where a circle says who may.
  bool get _mayAtAll => putOut == null && !outOfBlend && (mayPost?.call(me) ?? true) && (mayPay?.call() ?? true);

  /// Whether [id] may post here (the roster aside): everyone but where [mayPost] says otherwise.
  bool _posts(String id) => mayPost?.call(id) ?? true;

  /// Writes [text], with [files] that are up already or a [sticker], to the hangout; false where this device may not or
  /// there is nothing to send. [id]: the one an [OutgoingMessage] was shown under.
  /// [mentions]: who is meant by an "@Name" in [text], counted in [text] as given (lib/mentions.dart).
  /// [note]: a plugin's, for it to draw as a card over [text] (lib/voice/plugin_note.dart); only with words alone.
  /// [reply]: the message this answers (GMFB-13), shown over it as a quote.
  /// [thread]: the message whose thread this goes in (GMFB-36); it quotes that message where nothing else is answered.
  /// [byName]: the name it is written under, where not this device's own (Claude's answers: lib/circles/claude.dart).
  bool sendWith({String text = '', List<SpaceFile> files = const [], String? sticker, bool voice = false, String? id, List<Mention> mentions = const [], PluginChatNote? note, SpaceReply? reply, String? thread, String? byName}) {
    var words = text.trim();
    if (sticker != null && !HangoutMessage.stickerPattern.hasMatch(sticker)) return false;
    final extra = files.isNotEmpty || sticker != null;
    if ((words.isEmpty && !extra) || !mayWriteIn(thread)) return false;
    final most = extra ? HangoutMessage.mostWordsWith : 4000;
    if (words.length > most) words = words.substring(0, most);
    var m = fitted(HangoutMessage(
      id: id ?? NetCrypto.hex(NetCrypto.randomBytes(8)),
      from: me,
      name: byName ?? name,
      text: words,
      at: DateTime.now().millisecondsSinceEpoch,
      files: sticker != null ? const [] : files.take(HangoutMessage.mostFiles).toList(),
      sticker: sticker,
      voice: voice && files.length == 1 && sticker == null,
      // Counted in the words as sent: trimmed, and cut short where too long (a mention past the cut goes).
      mentions: Mention.checked(Mention.trimmed(mentions, text), words),
      note: extra ? null : note,
      reply: reply ?? (thread == null ? null : _quoteOf(thread)),
      thread: thread,
      circle: channel.blend ? blendTag?.call() : null,
    ));
    // As every other device will read it, and this one after a restart: what its seal covers is what they make of it.
    m = HangoutMessage.fromJson(m.toJson(), me) ?? m;
    // What the automod would block isn't sent at all (the composer asks [automodRefuses] first, to say why); what it
    // would hold goes, shown here marked, and waits for a moderator everywhere else.
    final verdict = _ownVerdict(automodTextOf(m));
    if (verdict?.action == AutomodAction.block) return false;
    if (stamp != null) {
      final stamped = stamp!(m);
      if (stamped == null) return false;
      m = stamped;
    }
    if (verdict != null) _heldMine(m.id);
    _add([m]);
    _sayMessage(m);
    _noteSaid();
    return true;
  }

  /// Says [m], this device's own, to the room (kept by the hub for whoever is away), signed where this device can sign
  /// as itself (lib/voice/space_seals.dart): the seal goes with it, and is kept with this device's copy so that it can
  /// be handed on with the rest of the history.
  void _sayMessage(HangoutMessage m) {
    _say({'t': 'msg', ...m.toJson(), 'im': ?_proof(m.id)}, keep: true);
    // The first since the space was opened to websites: its writer is named to the pages here ([_hiWeb]).
    if (channel.webOpen && !_namedOnWeb) {
      _namedOnWeb = true;
      _hiWeb();
    }
  }

  bool _namedOnWeb = false;

  /// [m] as [change] makes it, where it is held, and saved.
  void _changeMessage(String id, HangoutMessage Function(HangoutMessage x) change) {
    var any = false;
    final next = <HangoutMessage>[];
    for (final x in messages) {
      final y = x.id == id ? change(x) : x;
      if (!identical(x, y)) any = true;
      next.add(y);
    }
    if (!any) return;
    messages = next;
    store.keepMessages(channel.chatRoom, messages);
    if (!_closedForPay) _said();
  }

  /// Who signs what this device says here: [signer], where its key is this device's own name in the room ([me]); null
  /// where it isn't (it says then what it says unsigned, as an app from before did).
  NetSigner? get _sealer {
    final s = signer;
    if (s == null) return null;
    if (!identical(_sealerKey, s.publicKey)) {
      _sealerKey = s.publicKey;
      _sealerId = NetCrypto.idOf(s.publicKey);
    }
    return _sealerId == me ? s : null;
  }

  Uint8List? _sealerKey;
  String? _sealerId;

  /// What this device is signing as it goes, oldest first: each goes in the order it was said, once signed (a message,
  /// then its edit). Signed as it goes rather than as it is said, so that what waits for the relay or the circle's key
  /// waits as before ([_unsent], [_unsaid], with their limits) and is signed when it goes; and kept with the space's
  /// other things (`:s`) until it has gone, so that the app closing meanwhile loses none of it: a restart signs it
  /// again (circle_keys_test's restart with a hundred waiting caught both).
  final List<({Map<String, Object?> what, bool keep, bool reaction})> _signing = [];
  Future<void> _sealing = Future.value();
  bool _signingNow = false;

  /// The most kept to be signed: past it the oldest goes unsigned at once.
  static const mostSigning = 200;

  /// The longest one signature is waited for.
  static const signingMost = Duration(seconds: 10);

  /// What this device signs as it goes: its own messages, edits, deletions, votes and reactions (lib/voice/space_seals.dart).
  static const signedKinds = {'msg', 'edit', 'del', 'vote', 'react'};

  /// Whether [what], about to go, is to be signed first: one of [signedKinds], not signed yet, where this device can
  /// sign as itself.
  bool _toSign(Map<String, Object?> what) => signedKinds.contains(what['t']) && what['sl'] == null && _sealer != null;

  /// Whether [what], sealed, goes with the SDK's signature too ([SpaceSeals.sdkPacket]): a deletion, which the SDK's
  /// chat takes of what was written with it only where it is signed its way (a site's chat went on showing what a
  /// moderator here had taken away: the live suite, 2026-12-12); and in a space open to websites, what is written and
  /// edited, so that a page shows it as its writer's own.
  bool _sdkToo(Map<String, Object?> what) => what['sl'] != null && (what['t'] == 'del' || (channel.webOpen && (what['t'] == 'msg' || what['t'] == 'edit')));

  /// [what], about to go, signed first ([_signNext]), then said as [_say] or [_sendReaction] says it, with its seal
  /// (`sl`), the seal kept with this device's copy ([_sealedOwn]); unsigned where the signing fails.
  void _sign(Map<String, Object?> what, {bool keep = false, bool reaction = false}) {
    // A key held in Dart (a computer's, a test's) signs at once, so what is said goes as it is said, in its order with
    // everything else, as it did before it was signed; one kept elsewhere (a phone's keystore) is waited for, and any
    // in a browser, which signs apart from the page (lib/voice/seal_check_web.dart).
    final s = _sealer;
    if (sealsAtOnce && s is KeysSigner && _signing.isEmpty) {
      String? seal;
      try {
        final bytes = _bytesOf(what);
        if (bytes != null) seal = SpaceSeals.pack(s.publicKey, NetCrypto.sign(s.keys, bytes));
      } catch (_) {}
      if (seal != null) _sealedOwn(what, seal);
      var out = seal == null ? what : {...what, 'sl': seal};
      if (_sdkToo(out)) {
        try {
          final f = SpaceSeals.sdkFields(out, s.publicKey);
          out = SpaceSeals.sdkPacket(out, f, NetCrypto.sign(s.keys, SpaceSeals.sdkBytes(channel.chatRoom, '${out['t']}', f)));
        } catch (_) {}
      }
      return reaction ? _sendReaction(out, signed: true) : _say(out, keep: keep, signed: true);
    }
    _signing.add((what: what, keep: keep, reaction: reaction));
    while (_signing.length > mostSigning) {
      final w = _signing.removeAt(0);
      w.reaction ? _sendReaction(w.what, signed: true) : _say(w.what, keep: w.keep, signed: true);
    }
    _keepSigning();
    _signNext();
  }

  void _signNext() {
    if (_signingNow || _signing.isEmpty) return;
    _signingNow = true;
    _sealing = () async {
      try {
        while (_signing.isNotEmpty && !_closedForPay) {
          final w = _signing.first;
          final s = _sealer;
          String? seal;
          var out = w.what;
          try {
            final bytes = s == null ? null : _bytesOf(w.what);
            // The device's key may be the system's (Android's keystore, by a platform call): one that doesn't answer
            // has what was said go unsigned, as a build from before says it, rather than not at all.
            if (bytes != null) {
              seal = SpaceSeals.pack(s!.publicKey, await signSeal(s, bytes).timeout(signingMost));
              out = {...w.what, 'sl': seal};
              if (_sdkToo(out)) {
                final f = SpaceSeals.sdkFields(out, s.publicKey);
                out = SpaceSeals.sdkPacket(out, f, await signSeal(s, SpaceSeals.sdkBytes(channel.chatRoom, '${out['t']}', f)).timeout(signingMost));
              }
            }
          } catch (_) {}
          // Gone from the list only now: a restart before this signs it again.
          if (_closedForPay || _signing.isEmpty || !identical(_signing.first, w)) continue;
          _signing.removeAt(0);
          _keepSigning();
          if (seal != null) _sealedOwn(w.what, seal);
          w.reaction ? _sendReaction(out, signed: true) : _say(out, keep: w.keep, signed: true);
        }
      } finally {
        _signingNow = false;
      }
    }();
  }

  void _keepSigning() {
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:s', jsonEncode([for (final w in _signing) {'w': w.what, 'k': w.keep, 'r': w.reaction}]));
  }

  /// Reads back what was being signed when the app last ran, and signs it.
  void _loadSigning() {
    final st = store;
    if (st is! HangoutVotesStore) return;
    try {
      for (final j in jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:s') ?? '[]') as List) {
        if (j is Map && j['w'] is Map) _signing.add((what: (j['w'] as Map).cast<String, Object?>(), keep: j['k'] == true, reaction: j['r'] == true));
      }
    } catch (_) {}
    _signNext();
  }

  /// What this device signs for [what], one of its own frames, by its kind (lib/voice/space_seals.dart), as whoever
  /// gets it will read it: a message's words as HangoutMessage.fromJson reads them, an edit's as `edit` is heard.
  Uint8List? _bytesOf(Map<String, Object?> what) {
    final room = channel.chatRoom, id = what['id'], at = what['at'];
    switch (what['t']) {
      case 'msg':
        final m = HangoutMessage.fromJson(what.cast<String, dynamic>(), me);
        if (m == null || m.edited != null) return null;
        return SpaceSeals.messageBytes(room, me, what, SpaceSeals.wordsHash(m.text, m.mentions));
      case 'edit':
        final x = what['x'], ed = what['ed'];
        if (id is! String || x is! String || ed is! int) return null;
        final words = x.trim();
        return SpaceSeals.editBytes(room, me, id, ed, SpaceSeals.wordsHash(words, Mention.checked(Mention.listFromJson(what['mn'], x), words)));
      case 'del':
        return id is String ? SpaceSeals.deleteBytes(room, me, id) : null;
      case 'vote':
        final p = what['p'], c = what['c'];
        if (p is! String || c is! List || at is! int) return null;
        return SpaceSeals.voteBytes(room, me, p, at, [for (final x in c.take(PollSpec.most)) if (x is int) x]);
      case 'react':
        final e = what['e'];
        if (id is! String || e is! String || at is! int) return null;
        return SpaceSeals.reactionBytes(room, me, id, e, what['on'] == true, at);
    }
    return null;
  }

  /// [seal], this device's own over [what], kept with what it signs, so that it can be handed on with the history: a
  /// message's (with the hash of its words as signed, where it was edited before the seal came), an edit's, a
  /// deletion's ([_tombs]), a vote's, a reaction's.
  void _sealedOwn(Map<String, Object?> what, String seal) {
    final id = what['id'], at = what['at'];
    switch (what['t']) {
      case 'msg':
        if (id is! String) return;
        _changeMessage(id, (x) {
          if (x.from != me || x.seal != null) return x;
          if (x.edited == null) return x.copyWith(seal: seal);
          final first = HangoutMessage.fromJson(what.cast<String, dynamic>(), me);
          return first == null ? x : x.copyWith(seal: seal, sealedWords: SpaceSeals.packHash(SpaceSeals.wordsHash(first.text, first.mentions)));
        });
      case 'edit':
        final ed = what['ed'];
        if (id is String) _changeMessage(id, (x) => x.edited == ed && x.editSeal == null && x.seal != null ? x.copyWith(editSeal: seal) : x);
      case 'del':
        if (id is String) _keepTomb(id, me, seal);
      case 'vote':
        final p = what['p'];
        if (p is String && _votes[p]?[me]?.at == at) {
          (_voteSeals[p] ??= {})[me] = seal;
          _keepVotes();
        }
      case 'react':
        final e = what['e'];
        if (id is String && e is String && at is int) {
          reactions.sealOn(id, me, e, at, seal);
          _keepReactions();
        }
    }
  }

  /// Done when everything this device has signed so far is said: for a test.
  @visibleForTesting
  Future<void> get sealed => _sealing;

  /// The quote of the message [id], where it is held here.
  SpaceReply? _quoteOf(String id) {
    final m = messages.where((x) => x.id == id).firstOrNull;
    return m == null ? null : SpaceReply.of(m);
  }

  // --- polls (Matt, 2026-11-19: "add Polls as a default feature"; lib/voice/polls.dart) --------------------------------

  /// Each poll's votes: by the poll's id, then by the voter's id.
  final Map<String, Map<String, PollVote>> _votes = {};

  /// The most polls whose votes are kept, newest first ([_keepVotes]): older polls' votes go.
  static const pollsKept = 200;

  /// Asks [question] with [poll]'s answers; false where this device may not write here or it is not a poll.
  bool sendPoll(String question, PollSpec poll) {
    var q = question.trim();
    if (q.isEmpty || poll.options.length < PollSpec.least || !mayWrite) return false;
    if (q.length > PollSpec.questionMost) q = q.substring(0, PollSpec.questionMost);
    var m = HangoutMessage(id: NetCrypto.hex(NetCrypto.randomBytes(8)), from: me, name: name, text: q, at: DateTime.now().millisecondsSinceEpoch, poll: poll, circle: channel.blend ? blendTag?.call() : null);
    m = HangoutMessage.fromJson(m.toJson(), me) ?? m;
    final verdict = _ownVerdict(automodTextOf(m));
    if (verdict?.action == AutomodAction.block) return false;
    if (verdict != null) _heldMine(m.id);
    if (stamp != null) {
      final stamped = stamp!(m);
      if (stamped == null) return false;
      m = stamped;
    }
    _add([m]);
    _sayMessage(m);
    _noteSaid();
    return true;
  }

  /// Votes for [choices] (answers' indexes) in [poll]; none takes this person's vote back. False where it can't be.
  bool vote(HangoutMessage poll, List<int> choices) {
    final spec = poll.poll;
    // Whoever may comment, a feed's members too, as a vote is heard (_heardVote).
    if (spec == null || !mayComment) return false;
    final chosen = PollVote.valid(spec, choices);
    final v = PollVote(chosen, DateTime.now().millisecondsSinceEpoch);
    _takeVote(poll.id, me, v);
    _say({'t': 'vote', 'p': poll.id, 'c': chosen, 'at': v.at}, keep: true);
    _keepVotes();
    _said();
    return true;
  }

  /// [poll]'s answers counted, each person once (by their username, where they said it, across their devices).
  PollTally tally(HangoutMessage poll) => tallyPoll(poll.poll!, _votes[poll.id] ?? const {}, personOf: _personOf, me: me);

  /// What a vote by [id] is counted under: their username where they said one (`u:` and it, lowercase), so one
  /// person's devices count once; else the id itself.
  String _personOf(String id) {
    final u = id == me ? Me.instance.username : usernames[id];
    return u == null || u.isEmpty ? id : 'u:${u.toLowerCase()}';
  }

  /// Each vote's seal (lib/voice/space_seals.dart), by poll and voter, where the vote held came signed: what lets any
  /// device hand it on (`vs` beside a `votes` answer's `v`).
  final Map<String, Map<String, String>> _voteSeals = {};

  /// [v] as [voter]'s vote in [poll], where it is later than the one had; with [seal], its voter's, where it came
  /// signed.
  bool _takeVote(String poll, String voter, PollVote v, {String? seal}) {
    final of = _votes[poll] ??= {};
    final had = of[voter];
    // The same vote come again signed, where it was held unsigned: its seal kept.
    if (had != null && had.at == v.at && seal != null && _voteSeals[poll]?[voter] == null && listEquals(had.choices, v.choices)) (_voteSeals[poll] ??= {})[voter] = seal;
    if (had != null && had.at >= v.at) return false;
    of[voter] = v;
    if (seal != null) {
      (_voteSeals[poll] ??= {})[voter] = seal;
    } else {
      _voteSeals[poll]?.remove(voter);
    }
    return true;
  }

  // --- reactions (Matt, 2026-11-20: "add reactions after done to spaces and circles"; space_reactions.dart) ---------

  /// Who put which emoji on which message here.
  final reactions = SpaceReactions();

  /// Whether this device may react here: whoever may be in the chat, in a read-only space too (only posting is held
  /// back there), and a feed's commenters; not someone put out.
  bool get mayReact => putOut == null && roster.can(me, Perm.comment);

  /// [m]'s reactions as drawn, this person's (on any of their devices) marked.
  List<ReactionTally> reactionsOn(HangoutMessage m) => reactions.of(m.id, me, same: samePerson);

  /// Puts [emoji] on [m], or takes it off where this person has it there; false where this device may not react.
  bool react(HangoutMessage m, String emoji) {
    if (!mayReact || !messages.any((x) => x.id == m.id)) return false;
    final on = !reactionsOn(m).any((r) => r.emoji == emoji && r.mine);
    final at = DateTime.now().millisecondsSinceEpoch;
    if (!reactions.take(m.id, me, emoji, on: on, at: at)) return false;
    Analytics.instance.capture(UsageEvent.reactionAdded, {'chat': 'space', 'on': on});
    final what = {'t': 'react', 'id': m.id, 'e': emoji, 'on': on, 'at': at};
    _sendReaction(what);
    _keepReactions();
    _said();
    return true;
  }

  /// Sends a reaction: as one where the relay takes them, else as a kept packet; waits for the circle's key where it
  /// lacks it, as a reaction still (B10).
  void _sendReaction(Map<String, Object?> what, {bool signed = false}) {
    if (outOfBlend) return;
    final r = route;
    if (opened && r is ReactionRoute && (r as ReactionRoute).takesReactions) {
      final sealed = _seal(utf8.encode(jsonEncode(what)), inside: _inside(what));
      if (sealed == null) return _wait(what, reaction: true);
      // Signed as it goes ([_sign]): what waited for the key waited as it was said.
      if (!signed && _toSign(what)) return _sign(what, reaction: true);
      try {
        (r as ReactionRoute).sendReaction(_inRoom ?? hubRoom, sealed);
      } catch (_) {
        _notSent(what, reaction: true);
      }
    } else {
      // A relay from before keeps it as any kept packet (and in a read-only room refuses it from a reader).
      _say(what, keep: true, signed: signed);
    }
  }

  /// A packet that came as a reaction: taken only as one.
  void _heardReaction(String from, Uint8List bytes) {
    final clear = _open(bytes, from, reaction: true);
    if (clear == null || _plain) return;
    try {
      final m = (jsonDecode(utf8.decode(clear)) as Map).cast<String, dynamic>();
      if (m['t'] == 'react') _takeReaction(from, m);
    } catch (_) {}
  }

  /// A 'react' said by [from]: taken where it is well formed and they may be in the chat (not banned, not put out of
  /// the circle). Signed, only once its seal is found to be theirs ([_checkThen]); a seal that isn't, never.
  void _takeReaction(String from, Map<String, dynamic> m) {
    final id = m['id'], e = m['e'], at = m['at'], seal = m['sl'];
    if (id is! String || e is! String || at is! int || !_mayReact(from)) return;
    final on = m['on'] == true;
    void take() {
      if (!_mayReact(from)) return;
      if (reactions.take(id, from, e, on: on, at: at, seal: seal is String ? seal : null)) {
        _keepReactions();
        _said();
      } else if (seal != null) {
        _keepReactions();
      }
    }

    if (seal == null) return take();
    // Held already as it says (the relay hands its kept packets over again at each coming): nothing to check.
    if (reactions.holds(id, from, e, at, sealed: true)) return;
    final job = _reactionJob(from, id, e, on, at, seal);
    if (job != null) _checkThen([job], take);
  }

  /// Whether [id] may react here: not banned, not put out of the circle, and their role lets them comment.
  bool _mayReact(String id) => !roster.banned.contains(id) && !(shut?.call(id) ?? false) && roster.can(id, Perm.comment);

  /// What checking [who]'s [seal] on a reaction asks; null where it can't be theirs.
  SealJob? _reactionJob(String who, String message, String emoji, bool on, int at, Object? seal) {
    try {
      return SpaceSeals.job(seal, who, SpaceSeals.reactionBytes(channel.chatRoom, who, message, emoji, on, at));
    } catch (_) {
      return null;
    }
  }

  void _keepReactions() {
    final s = store;
    // Kept with the polls' votes, under a key of their own; their seals under another (`:rs`).
    if (s is HangoutVotesStore) {
      (s as HangoutVotesStore).keepVotes('${channel.chatRoom}:r', jsonEncode(reactions.toJson()));
      (s as HangoutVotesStore).keepVotes('${channel.chatRoom}:rs', jsonEncode(reactions.sealsJson()));
    }
  }

  void _loadReactions() {
    final s = store;
    if (s is! HangoutVotesStore) return;
    try {
      Object? seals;
      try {
        seals = jsonDecode((s as HangoutVotesStore).votesOf('${channel.chatRoom}:rs') ?? '{}');
      } catch (_) {}
      reactions.takeAll(jsonDecode((s as HangoutVotesStore).votesOf('${channel.chatRoom}:r') ?? '{}'), seals: seals);
    } catch (_) {}
  }

  /// One vote said by [from] ('vote'), taken where they may write here, under a post at least. Signed, only once its
  /// seal is found to be theirs; a seal that isn't, never.
  void _heardVote(String from, Map<String, dynamic> m) {
    final poll = m['p'], c = m['c'], at = m['at'], seal = m['sl'];
    if (poll is! String || c is! List || at is! int || !roster.can(from, Perm.comment)) return;
    final vote = PollVote([for (final x in c.take(PollSpec.most)) if (x is int) x], at);
    void take() {
      if (!roster.can(from, Perm.comment)) return;
      if (_takeVote(poll, from, vote, seal: seal is String ? seal : null)) {
        _keepVotes();
        _said();
      } else if (seal != null) {
        _keepVotes();
      }
    }

    if (seal == null) return take();
    // Held already, or a newer one: nothing to check.
    final had = _votes[poll]?[from];
    if (had != null && (had.at > at || (had.at == at && _voteSeals[poll]?[from] != null))) return;
    final job = _voteJob(from, poll, vote, seal);
    if (job != null) _checkThen([job], take);
  }

  /// What checking [voter]'s [seal] on [vote] in [poll] asks; null where it can't be theirs.
  SealJob? _voteJob(String voter, String poll, PollVote vote, Object? seal) {
    try {
      return SpaceSeals.job(seal, voter, SpaceSeals.voteBytes(channel.chatRoom, voter, poll, vote.at, vote.choices));
    } catch (_) {
      return null;
    }
  }

  /// Many polls' votes at once, as a device hands them over with its history ([_votesOf]), each with the checks of one
  /// heard: those of [from]'s own person as they come, as ever; anyone else's only signed (`vs` beside them, [seals]),
  /// once the seal is found to be the voter's (Matt, 2026-12-11: "start on the per-message author signatures"). One
  /// unsigned with someone else's name on it would be [from]'s to make up.
  void _heardVotes(String from, Object? all, Object? seals) {
    if (all is! Map) return;
    var any = false;
    final checks = <({String poll, String who, PollVote vote, String seal, SealJob job})>[];
    for (final p in all.entries.take(pollsKept)) {
      if (p.key is! String || p.value is! Map) continue;
      final poll = p.key as String, sealsOf = seals is Map ? seals[poll] : null;
      for (final v in (p.value as Map).entries) {
        final vote = PollVote.fromJson(v.value), who = v.key, seal = sealsOf is Map ? sealsOf[who] : null;
        if (who is! String || vote == null || !_mayVote(who)) continue;
        // Held already, as new or newer: nothing to check.
        final had = _votes[poll]?[who];
        if (had != null && had.at > vote.at) continue;
        if (seal == null) {
          if (samePerson(who, from)) any = _takeVote(poll, who, vote) || any;
          continue;
        }
        if (had != null && had.at == vote.at && _voteSeals[poll]?[who] != null) continue;
        final job = _voteJob(who, poll, vote, seal);
        if (job != null) checks.add((poll: poll, who: who, vote: vote, seal: seal as String, job: job));
      }
    }
    if (any) {
      _keepVotes();
      _said();
    }
    if (checks.isEmpty) return;
    unawaited(SpaceSeals.check([for (final c in checks) c.job]).then((ok) {
      if (_closedForPay) return;
      var any = false;
      for (var i = 0; i < checks.length; i++) {
        final c = checks[i];
        if (ok[i] && _mayVote(c.who)) any = _takeVote(c.poll, c.who, c.vote, seal: c.seal) || any;
      }
      _keepVotes();
      if (any) _said();
    }));
  }

  /// Whether [id]'s vote is taken here: as a live one is, by their role and the space's own say.
  bool _mayVote(String id) => roster.can(id, Perm.comment) && !roster.banned.contains(id) && !(shut?.call(id) ?? false) && _posts(id);

  /// The votes of the polls among [of], as a `votes` answer carries them: this device's own person's, and anyone
  /// else's that came signed, whose seals go beside them ([_voteSealsOf]); an unsigned vote of someone else's would be
  /// passed over by whoever got it.
  Map<String, Object> _votesOf(Iterable<HangoutMessage> of) {
    final out = <String, Object>{};
    for (final m in of) {
      if (m.poll == null) continue;
      final votes = {
        for (final e in (_votes[m.id] ?? const <String, PollVote>{}).entries)
          if (samePerson(e.key, me) || _voteSeals[m.id]?[e.key] != null) e.key: e.value.toJson(),
      };
      if (votes.isNotEmpty) out[m.id] = votes;
    }
    return out;
  }

  /// The seals of [votes] ([_votesOf]'s), in its shape.
  Map<String, Object> _voteSealsOf(Map<String, Object> votes) => {
        for (final p in votes.keys)
          if (_voteSeals[p]?.isNotEmpty ?? false) p: {for (final e in _voteSeals[p]!.entries) if ((votes[p] as Map).containsKey(e.key)) e.key: e.value},
      };

  /// Saves the votes, where the store keeps them: those of at most [pollsKept] polls.
  void _keepVotes() {
    final s = store;
    if (s is! HangoutVotesStore) return;
    // The newest polls' votes, those of polls still here first.
    final here = {for (final m in messages) if (m.poll != null) m.id};
    final ids = [..._votes.keys.where(here.contains), ..._votes.keys.where((k) => !here.contains(k))].reversed.take(pollsKept);
    final kept = ids.toList();
    (s as HangoutVotesStore).keepVotes(channel.chatRoom, jsonEncode({for (final id in kept) id: {for (final e in _votes[id]!.entries) e.key: e.value.toJson()}}));
    // Their seals under a key of their own (`:vs`), as they go beside them in a `votes` answer.
    (s as HangoutVotesStore).keepVotes('${channel.chatRoom}:vs', jsonEncode({for (final id in kept) if (_voteSeals[id]?.isNotEmpty ?? false) id: _voteSeals[id]}));
  }

  void _loadVotes() {
    final s = store;
    if (s is! HangoutVotesStore) return;
    try {
      Object? seals;
      try {
        seals = jsonDecode((s as HangoutVotesStore).votesOf('${channel.chatRoom}:vs') ?? '{}');
      } catch (_) {}
      final all = jsonDecode((s as HangoutVotesStore).votesOf(channel.chatRoom) ?? '{}');
      if (all is! Map) return;
      for (final p in all.entries) {
        if (p.value is! Map) continue;
        final sealsOf = seals is Map ? seals[p.key] : null;
        for (final v in (p.value as Map).entries) {
          final vote = PollVote.fromJson(v.value), seal = sealsOf is Map ? sealsOf[v.key] : null;
          if (vote != null) _takeVote('${p.key}', '${v.key}', vote, seal: seal is String ? seal : null);
        }
      }
    } catch (_) {}
  }

  /// The most of a message's sealed words that go in one of the hub's packets (60 KB), with room for the sealing.
  static const wireMost = 52 * 1024;

  /// [messages] as they go in a `hist` answer, in lots that each go in one packet.
  static List<List<Map<String, Object>>> histLots(Iterable<HangoutMessage> messages) {
    final lots = <List<Map<String, Object>>>[];
    var lot = <Map<String, Object>>[];
    var bytes = 0;
    for (final x in messages) {
      final j = x.toJson()..['f'] = x.from;
      final n = utf8.encode(jsonEncode(j)).length + 1;
      if (lot.isNotEmpty && bytes + n > wireMost - 128) {
        lots.add(lot);
        lot = [];
        bytes = 0;
      }
      lot.add(j);
      bytes += n;
    }
    if (lot.isNotEmpty) lots.add(lot);
    return lots;
  }

  /// [m], its files' small pictures let go of, the biggest first, until it goes in one packet ([wireMost]).
  static HangoutMessage fitted(HangoutMessage m) {
    int size(HangoutMessage x) => utf8.encode(jsonEncode({'t': 'msg', ...x.toJson()})).length;
    var files = m.files;
    while (size(m.copyWith(files: files)) > wireMost) {
      final withThumb = [for (final f in files) if (f.thumb != null) f];
      if (withThumb.isEmpty) break;
      final biggest = withThumb.reduce((a, b) => a.thumb!.length >= b.thumb!.length ? a : b);
      files = [for (final f in files) f == biggest ? f.withoutThumb() : f];
    }
    return m.copyWith(files: files);
  }

  /// Messages with files on their way up (Matt, 2026-11-18): shown under the rest until they are sent.
  final List<OutgoingMessage> outgoing = [];

  /// Sends [picked] (files on this device) up, sealed, with [text], and the message once they are all there; null where
  /// this device may not write here or nothing could be read. [voice]: the one file is a voice message. [thread]: the
  /// message whose thread it goes in ([sendWith]).
  OutgoingMessage? sendFiles(List<({String path, bool owned})> picked, ChatUploads uploads, {String text = '', bool voice = false, List<Mention> mentions = const [], SpaceReply? reply, String? thread}) {
    if (!mayWriteIn(thread)) return null;
    final files = <OutgoingFile>[];
    for (final p in picked.take(HangoutMessage.mostFiles)) {
      int size;
      try {
        size = File(p.path).lengthSync();
      } catch (_) {
        continue;
      }
      final cleaned = SpaceFile.cleanName(p.path.split(PlatformInfo.pathSeparator).last.split('/').last);
      final name = cleaned.isEmpty ? 'File' : cleaned;
      files.add(OutgoingFile(path: p.path, name: name, size: size, mime: FileKind.mimeOf(name), owned: p.owned));
    }
    if (files.isEmpty) return null;
    var words = text.trim();
    if (words.length > HangoutMessage.mostWordsWith) words = words.substring(0, HangoutMessage.mostWordsWith);
    final o = OutgoingMessage(id: NetCrypto.hex(NetCrypto.randomBytes(8)), text: words, files: files, at: DateTime.now().millisecondsSinceEpoch, voice: voice && files.length == 1, mentions: Mention.trimmed(mentions, text), reply: reply, thread: thread);
    outgoing.add(o);
    _said();
    unawaited(_push(o, uploads));
    return o;
  }

  /// [o] tried again where it failed.
  void retry(OutgoingMessage o, ChatUploads uploads) {
    if (!outgoing.contains(o)) return;
    o.error = null;
    for (final f in o.files) {
      f.error = null;
    }
    _said();
    unawaited(_push(o, uploads));
  }

  /// [o] not sent after all: its files stopped and let go of.
  void discard(OutgoingMessage o, ChatUploads uploads) {
    if (!outgoing.remove(o)) return;
    for (final f in o.files) {
      if (f.file == null) uploads.drop(f);
    }
    _said();
  }

  /// Sends up each of [o]'s files not yet up, all at once, then the message itself once every one is there. A file
  /// that fails keeps its error for [retry]; nothing is sent where [o] was discarded meanwhile.
  Future<void> _push(OutgoingMessage o, ChatUploads uploads) async {
    // Each file's small picture its share of what a message may carry: a few pictures each get a clear one, ten a
    // smaller one each, and the message still goes in one packet ([fitted] lets go of any that would not).
    final thumbMost = math.min(SpaceFile.maxThumb, (24 * 1024) ~/ o.files.length);
    await Future.wait([
      for (final f in o.files)
        if (f.file == null)
          () async {
            try {
              f.file = await uploads.uploadForChat(channel, f, byName: name, thumbMost: thumbMost, moved: _said);
              f.error = null;
              f.waiting = null;
            } catch (e) {
              f.error = e.toString().isEmpty ? 'It didn\'t go up.' : e.toString();
            }
            if (outgoing.contains(o)) _said();
          }(),
    ]);
    if (!outgoing.contains(o) || o.files.any((f) => f.file == null)) return;
    if (sendWith(id: o.id, text: o.text, files: [for (final f in o.files) f.file!], voice: o.voice, mentions: o.mentions, reply: o.reply, thread: o.thread)) {
      outgoing.remove(o);
    } else {
      o.error = putOut ?? 'Your role can\'t send messages here.';
    }
    _said();
  }

  /// Who [id] is now, where one person had more than one id (a paired computer's key of its own before it took on the
  /// phone's identity: Circles.sameAs). Set by lib/circles/circles.dart; itself otherwise.
  static String Function(String id) sameAs = (id) => id;

  /// Whether [a] and [b] are one person's: the same id, or ids carried over to the same identity.
  static bool samePerson(String a, String b) => a == b || sameAs(a) == sameAs(b);

  /// Whether this device may edit [m]: its writer's, on any of their devices (one identity on every device), and only
  /// words, never a poll, a sticker or a plugin's note. Nobody else, whatever their role.
  bool canEdit(HangoutMessage m) => m.editable && samePerson(m.from, me) && mayWriteIn(m.thread);

  /// [m]'s words made [text] (with who its "@Name"s in it mean), on every device in the room and kept for whoever is
  /// away; false where this device may not, or nothing changed.
  bool edit(HangoutMessage m, String text, {List<Mention> mentions = const []}) {
    if (!canEdit(m)) return false;
    var words = text.trim();
    if (words.isEmpty && m.files.isEmpty) return false;
    final most = m.files.isNotEmpty ? HangoutMessage.mostWordsWith : 4000;
    if (words.length > most) words = words.substring(0, most);
    if (words == m.text) return false;
    // Changed into what the automod would block: not changed (the composer asks [automodRefuses] first, to say why).
    // Into what it would hold: changed, and held everywhere else until a moderator lets it through.
    final verdict = _ownVerdict(automodTextOf(m.copyWith(text: words)));
    if (verdict?.action == AutomodAction.block) return false;
    if (verdict != null) _heldMine(m.id);
    // Always later than the message and its last edit, whatever this device's clock says: the newest edit wins.
    final at = math.max(DateTime.now().millisecondsSinceEpoch, (m.edited ?? m.at) + 1);
    final checked = Mention.checked(Mention.trimmed(mentions, text), words);
    _applyEdit(m.id, words, checked, at);
    _say({'t': 'edit', 'id': m.id, 'x': words, if (checked.isNotEmpty) 'mn': [for (final x in checked) x.toJson()], 'ed': at}, keep: true);
    return true;
  }

  /// Edits heard before the message they change, by its id, at most [_pendingEditsKept]: applied as it comes. With the
  /// edit's seal, where it came signed and was found to be its editor's.
  final Map<String, ({String from, String text, List<Mention> mentions, int at, String? seal})> _pendingEdits = {};
  static const _pendingEditsKept = 200;

  /// Deletions heard before the message they take away, by its id, and who said them, at most [_pendingEditsKept]: the
  /// message is passed over as it comes, where whoever said it may delete it (found in the third review of relays that
  /// talk, 2026-11-23: a relay hands a room's kept messages over a piece at a time, and a deletion said live meanwhile
  /// could come first, and was passed over, the message then shown). With its seal, where it came signed.
  final Map<String, ({String by, String? seal})> _pendingDeletes = {};

  /// Whether [m] was deleted before it came, by someone who may: the deletion is used up by it.
  bool _deletedEarly(HangoutMessage m) {
    final d = _pendingDeletes[m.id];
    if (d == null || !_mayDelete(d.by, m)) return false;
    _pendingDeletes.remove(m.id);
    _taken(m, d.by, d.seal);
    return true;
  }

  /// Messages taken away here, by id, with their writers: one that comes again later is passed over. Since writers sign
  /// their messages, a device that hadn't had the deletion yet hands the message on in its history, and the relay hands
  /// its kept copy over again at each coming (hangout_early_delete_test's message, handed over by the owner's device
  /// before Ann took it back, then come again from the relay, was shown again). The newest [goneKept]; those of the
  /// deletions kept ([_tombs]) across a restart.
  final Map<String, String> _gone = {};
  static const goneKept = 2000;

  /// [m] taken away here by [by], with their [seal] on it where it came signed: not to be taken again ([_gone]).
  void _taken(HangoutMessage m, String by, String? seal) {
    _gone
      ..remove(m.id)
      ..[m.id] = m.from;
    while (_gone.length > goneKept) {
      _gone.remove(_gone.keys.first);
    }
    _keepTomb(m.id, by, seal);
  }

  /// Whether [by] may delete [m]: its writer, the owner, someone above its writer with Manage messages, or in a blend
  /// whoever moderates its writer's circle.
  bool _mayDelete(String by, HangoutMessage m) => _mayDeleteOf(by, m.from, m.circle);
  bool _mayDeleteOf(String by, String writer, BlendTag? circle) =>
      writer == by || roster.isOwner(by) || (roster.can(by, Perm.manageMessages) && roster.outranks(by, writer)) || (channel.blend && (mayModerate?.call(by, writer, circle ?? blendTags[writer]) ?? false));

  /// [id]'s words made [text] at [at], where that is newer than what it has, with [editSeal], its editor's seal over
  /// them, where it came signed. The words the message's own seal covers are kept as their hash ([sealedWords] where
  /// the edited message came with it), so the seal still holds with the edit's beside it.
  void _applyEdit(String id, String text, List<Mention> mentions, int at, {String? editSeal, String? sealedWords}) {
    _changeMessage(id, (x) => at > (x.edited ?? 0) ? x.withEdit(text, mentions, at, sealedWords: _firstWords(x, sealedWords), editSeal: editSeal) : x);
  }

  /// The hash of the words [x]'s own seal covers, as kept once it is edited: what it had, what came with an edited copy
  /// ([given]), or its words now where it was never edited. Null where it has no seal, or that is lost.
  static String? _firstWords(HangoutMessage x, [String? given]) {
    if (x.seal == null) return null;
    return x.sealedWords ?? given ?? (x.edited == null ? SpaceSeals.packHash(SpaceSeals.wordsHash(x.text, x.mentions)) : null);
  }

  /// Whether this device may delete [m]: its own, or anyone's with Manage messages.
  bool canDelete(HangoutMessage m) => m.from == me || (can(Perm.manageMessages) && roster.outranks(me, m.from)) || roster.isOwner(me) || _webMod(me, m.from) || (channel.blend && (mayModerate?.call(me, m.from, m.circle ?? blendTags[m.from]) ?? false));

  /// Deletes [m] here and for everyone (kept by the hub for whoever is away), where this device may; signed, so that a
  /// device catching up after the relay's month is past takes it away too ([_tombs]).
  void delete(HangoutMessage m) {
    if (!canDelete(m)) return;
    _drop(m.id);
    _taken(m, me, null);
    _say({'t': 'del', 'id': m.id}, keep: true);
  }

  /// Deletions this device has made or taken, the newest [tombsKept]: a device catching up is handed the signed ones of
  /// what it says it holds (`dels`), so that a message deleted while it was away goes from it too, whoever answers
  /// (Matt, 2026-12-11: "start on the per-message author signatures"). Kept with the votes (`:d`). One that came
  /// unsigned (from a build before) has no [seal] and is handed to nobody, but is kept as the rest are, so that the
  /// message isn't taken again after a restart from a device that never heard it was gone.
  /// Each with the writer of the message it took away, where known (`of`, this device's own: not handed on).
  final List<({String id, String by, String? seal, String? of})> _tombs = [];
  static const tombsKept = 500;

  /// Whether a signed deletion of [id] is held: nothing to check in one that comes again.
  bool _tombed(String id) => _tombs.any((t) => t.id == id && t.seal != null);

  void _keepTomb(String id, String by, String? seal) {
    if (seal == null && _tombed(id)) return;
    _tombs
      ..removeWhere((t) => t.id == id)
      ..add((id: id, by: by, seal: seal, of: _gone[id]));
    while (_tombs.length > tombsKept) {
      _tombs.removeAt(0);
    }
    final st = store;
    if (st is HangoutVotesStore) (st as HangoutVotesStore).keepVotes('${channel.chatRoom}:d', jsonEncode([for (final t in _tombs) {'id': t.id, 'by': t.by, 'sl': ?t.seal, 'of': ?t.of}]));
  }

  void _loadTombs() {
    final st = store;
    if (st is! HangoutVotesStore) return;
    try {
      for (final t in jsonDecode((st as HangoutVotesStore).votesOf('${channel.chatRoom}:d') ?? '[]') as List) {
        if (t is! Map || t['id'] is! String || t['by'] is! String) continue;
        final of = t['of'] is String ? t['of'] as String : null;
        _tombs.add((id: t['id'] as String, by: t['by'] as String, seal: t['sl'] is String ? t['sl'] as String : null, of: of));
        if (of != null) _gone[t['id'] as String] = of;
      }
    } catch (_) {}
  }

  /// A deletion of [id] said by [by]: the message taken away where they may, held for it where it hasn't come. One the
  /// automod holds goes by its writer's word, or by anyone's who may let it through: it was shown to nobody else anyway.
  void _heardDelete(String by, String id, String? seal) {
    final held = _held[id]?.message;
    final msg = held ?? messages.where((x) => x.id == id).firstOrNull;
    if (msg == null) {
      // Taken away already (the relay hands its kept packets over at each coming): nothing to hold it for. Come signed
      // now where it had come unsigned, it is kept so, to be handed on.
      if (_gone[id] case final writer?) {
        if (seal != null && _mayDeleteOf(by, writer, null)) _keepTomb(id, by, seal);
        return;
      }
      // Before the message it takes away: held for it.
      if (_pendingDeletes.length < _pendingEditsKept) _pendingDeletes[id] = (by: by, seal: seal);
      return;
    }
    if (!(held == null ? _mayDelete(by, msg) : samePerson(msg.from, by) || _letsThrough(by, msg))) return;
    held == null ? _drop(id) : _unhold(id);
    _taken(msg, by, seal);
  }

  /// What checking [by]'s [seal] on deleting [id] asks; null where it can't be theirs.
  SealJob? _deleteJob(String by, String id, Object? seal) {
    try {
      return SpaceSeals.job(seal, by, SpaceSeals.deleteBytes(channel.chatRoom, by, id));
    } catch (_) {
      return null;
    }
  }

  /// An edit of [id] said by [from], with its [seal] where it came signed, and in a history the hash of the words the
  /// message's own seal covers ([sealedWords]): applied where it is the message's writer's (on any of their devices) and
  /// later than what is here, held for the message where that hasn't come. Changed into what the automod holds, the
  /// message is out of sight until a moderator lets it through; a held one is let through where it is fine now.
  void _heardEdit(String from, String id, String words, List<Mention> mentions, int at, String? seal, {String? sealedWords}) {
    final held = _held[id]?.message;
    final msg = held ?? messages.where((x) => x.id == id).firstOrNull;
    if (msg == null) {
      // The newest of one person's: two signed ones are each checked before they come here, in whichever order.
      final had = _pendingEdits[id];
      if (had != null && had.at >= at && samePerson(had.from, from)) return;
      if (had != null || _pendingEdits.length < _pendingEditsKept) _pendingEdits[id] = (from: from, text: words, mentions: mentions, at: at, seal: seal);
      return;
    }
    if (!msg.editable || !samePerson(msg.from, from) || at <= (msg.edited ?? 0)) return;
    final now = msg.withEdit(words, mentions, at, sealedWords: _firstWords(msg, sealedWords), editSeal: seal);
    if (held != null) return _reheld(now);
    final v = _verdict(now);
    if (v == null) {
      _applyEdit(id, words, mentions, at, editSeal: seal, sealedWords: sealedWords);
    } else {
      _drop(id);
      _hold(now, v);
    }
  }

  /// What checking [editor]'s [seal] on making [id]'s words [words] at [at] asks; null where it can't be theirs.
  SealJob? _editJob(String editor, String id, int at, String words, List<Mention> mentions, Object? seal) {
    try {
      return SpaceSeals.job(seal, editor, SpaceSeals.editBytes(channel.chatRoom, editor, id, at, SpaceSeals.wordsHash(words, mentions)));
    } catch (_) {
      return null;
    }
  }

  /// What checking a message's seals asks ([raw] as it came, [x] as read from it): its writer's over it, and where it
  /// was edited its editor's over its words now, the editor one person with its writer. Null where they can't be: no
  /// seal, a seal that isn't its writer's, an edit without one.
  List<SealJob>? _messageJobs(Map<String, dynamic> raw, HangoutMessage x) {
    try {
      final edited = x.edited;
      final words = edited == null ? SpaceSeals.wordsHash(x.text, x.mentions) : SpaceSeals.unpackHash(raw['sh']);
      if (words == null) return null;
      final first = SpaceSeals.job(raw['sl'], x.from, SpaceSeals.messageBytes(channel.chatRoom, x.from, raw.cast<String, Object?>(), words));
      if (first == null) return null;
      if (edited == null) return [first];
      final editor = SpaceSeals.signer(raw['se']);
      if (editor == null || !samePerson(editor, x.from)) return null;
      final edit = SpaceSeals.job(raw['se'], editor, SpaceSeals.editBytes(channel.chatRoom, editor, x.id, edited, SpaceSeals.wordsHash(x.text, x.mentions)));
      return edit == null ? null : [first, edit];
    } catch (_) {
      return null;
    }
  }

  /// Messages whose seal was found not to be their writer's, as `id|writer`: taken out, and not taken again this run.
  final Set<String> _refused = {};

  /// [msg], taken on the relay's word or its own writer's, has its seals checked after: taken out where they don't hold
  /// (Matt, 2026-12-11: a seal there that isn't its writer's means the message is dropped). Checked after rather than
  /// before so that a room's month handed over at once shows as it comes, and is checked a few lots at a time.
  void _vouch(HangoutMessage msg, List<SealJob> jobs) {
    unawaited(SpaceSeals.all(jobs).then((ok) {
      if (ok || _closedForPay) return;
      _refused.add('${msg.id}|${msg.from}');
      if (messages.any((x) => x.id == msg.id && x.from == msg.from)) _drop(msg.id);
      if (_held[msg.id]?.message.from == msg.from) _unhold(msg.id);
    }));
  }

  /// Does [then] once every one of [jobs] holds; never where any doesn't.
  void _checkThen(List<SealJob> jobs, void Function() then) {
    unawaited(SpaceSeals.all(jobs).then((ok) {
      if (ok && !_closedForPay) then();
    }));
  }

  /// [m] with the edit that came before it, if one did (the hub hands over what it kept in its own order).
  HangoutMessage _withPendingEdit(HangoutMessage m) {
    final e = _pendingEdits.remove(m.id);
    return e != null && m.editable && samePerson(m.from, e.from) && e.at > (m.edited ?? 0) ? m.withEdit(e.text, e.mentions, e.at, sealedWords: _firstWords(m), editSeal: e.seal) : m;
  }

  /// Takes in messages sent here or heard: those not held are added in order of time, the newest [keep] are kept and
  /// saved, and [onFresh] is told of the new ones.
  void _add(Iterable<HangoutMessage> fresh) {
    final have = {for (final m in messages) m.id};
    var more = [for (final m in fresh) if (have.add(m.id) && !_refused.contains('${m.id}|${m.from}') && _gone[m.id] != m.from) m];
    if (_pendingDeletes.isNotEmpty) more = [for (final m in more) if (!_deletedEarly(m)) m];
    if (more.isEmpty) return;
    if (_pendingEdits.isNotEmpty) more = [for (final m in more) _withPendingEdit(m)];
    // By when they were written, and two written in the same millisecond by id: each device kept those in the order it
    // happened to hear them, so the writer saw its own first and everyone else the other's (hangout_test's chat case
    // caught the two devices disagreeing).
    final known = {for (final m in messages) m.from};
    messages = [...messages, ...more]..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.id.compareTo(b.id));
    messages = kept(messages);
    store.keepMessages(channel.chatRoom, messages);
    // Someone who hadn't written here, or this person (whose wait in slow mode begins again): more than words ([shape]).
    more.any((m) => m.from == me || !known.contains(m.from)) ? notifyListeners() : _said(came: true);
    onFresh?.call(more);
  }

  /// Takes the message with [id] out of what is held, and saves.
  void _drop(String id) {
    final gone = messages.where((m) => m.id == id).firstOrNull;
    if (gone == null) return;
    messages = [for (final m in messages) if (m.id != id) m];
    store.keepMessages(channel.chatRoom, messages);
    // The last of what someone wrote here: they are no longer among who has ([shape]).
    gone.from == me || !messages.any((m) => m.from == gone.from) ? notifyListeners() : _said();
  }

  // --- the automod (lib/automod/; the SDK's automod/README.md) -------------------------------------------------------
  //
  // Matt, 2026-12-11: "building in an Automod into our circles and the SDK to prevent hate speech, racism, bad
  // usernames ... avoid flagging every message but it should be trusted to block most". Every reader's device looks
  // at each message as it comes, since the relay can't read them: what it holds or blocks is kept out of the chat, in
  // [held], for the space's moderators to let through ([approve]) or take away ([delete]). A writer's own messages, the
  // owner's and moderators' are never looked at. Names unfit to show are shown as a stand-in ([automodStandIn]).

  /// The rules where a circle says them (its signed list, `am`: Circles.automodOf), set by Channels for a circle's
  /// space; null outside a circle, where the space's own signed rules say ([setAutomod]).
  AutomodRules Function()? circleAutomod;

  /// Whether [id] moderates this space by what its circle says (its owner, or whoever may change the circle), set by
  /// Channels for a circle's space: they review what the automod holds there, and are never held themselves.
  bool Function(String id)? moderates;

  /// The space's own rules, signed; null where none were set (so the default's, on at standard).
  SpaceAutomod? _automod;

  /// The rules let go when a roster no longer let their signer set them: what an admin sets next goes on from them,
  /// so it wins on a device that still has them, and they come back with their signer.
  SpaceAutomod? _automodGone;

  /// Rules heard that the roster doesn't yet trust (their admin's roster not here yet): each signer's newest, a few
  /// signers, the first heard going first, so nobody's own rules keep an admin's out.
  final Map<String, SpaceAutomod> _waitingAutomod = {};

  void _waitRules(SpaceAutomod a) {
    final had = _waitingAutomod[a.by];
    if (!a.newerThan(had)) return;
    _waitingAutomod.remove(a.by);
    _waitingAutomod[a.by] = a;
    while (_waitingAutomod.length > signersMost) {
      _waitingAutomod.remove(_waitingAutomod.keys.first);
    }
  }

  /// The rules in force: the circle's, else the space's own, else the default's.
  AutomodRules get automod => circleAutomod?.call() ?? _automod?.rules ?? AutomodRules.defaults;

  @visibleForTesting
  SpaceAutomod? get ownAutomod => _automod;

  /// The rules [automod] had when held messages were last looked at, to look at them again when they change.
  AutomodRules? _rulesSeen;

  /// What the automod held or blocked, by id, oldest first in [heldMessages].
  final Map<String, HeldMessage> _held = {};

  /// The held, oldest first: for the review list. Told of every change, as the room is.
  List<HeldMessage> get heldMessages => [..._held.values]..sort((a, b) => a.message.at != b.message.at ? a.message.at.compareTo(b.message.at) : a.message.id.compareTo(b.message.id));

  /// Those this device may review, as [heldMessages]; none where it may review none.
  List<HeldMessage> get reviewable => [for (final h in heldMessages) if (_letsThrough(me, h.message)) h];

  /// This device's own messages the automod held as they were sent: shown here marked, until let through.
  final Set<String> heldOwn = {};

  /// Approvals heard, by message id and then signer (each one's newest): a message may come after its approval, and
  /// newcomers are handed them. One for each signer, so nobody stands in a moderator's way by approving first.
  final Map<String, Map<String, AutomodApproval>> _approvals = {};

  /// The most messages whose approvals are kept of one space, signers kept of one message, and approvals handed on in
  /// one packet (each about 360 bytes as said, a hundred well under the relay's most).
  static const approvalsKept = 2000, signersMost = 8, approvalsAtOnce = 100;

  /// The most held messages kept of one space, the newest kept.
  static const heldKept = 500;

  /// Whether [id] is a moderator here: the owner, whoever may manage messages, a circle's moderators.
  bool _moderator(String id) => roster.isOwner(id) || roster.can(id, Perm.manageMessages) || (moderates?.call(id) ?? false);

  /// Whether this device may review what the automod holds here.
  bool get mayReview => _moderator(me) || (channel.blend && _held.values.any((h) => _letsThrough(me, h.message)));

  /// Whether [by] may let [m] through, or take it away while held: whoever could delete it ([canDelete]'s rule), and a
  /// circle's moderators.
  bool _letsThrough(String by, HangoutMessage m) =>
      roster.isOwner(by) ||
      (roster.can(by, Perm.manageMessages) && roster.outranks(by, m.from)) ||
      (moderates?.call(by) ?? false) ||
      (channel.blend && (mayModerate?.call(by, m.from, m.circle ?? blendTags[m.from]) ?? false));

  /// What the automod would do with words this device writes: null where they go as they are (or it doesn't look at
  /// this device's: a moderator's).
  AutomodVerdict? _ownVerdict(String words) {
    if (_moderator(me)) return null;
    final v = automodCheck(words, automod);
    return v.action == AutomodAction.allow ? null : v;
  }

  /// Why [words] can't be sent here, where the automod would block them; null where they may go. The composer asks
  /// first, to say so and keep the words to change.
  AutomodVerdict? automodRefuses(String words) {
    final v = _ownVerdict(words);
    return v?.action == AutomodAction.block ? v : null;
  }

  /// Why [m] is held or blocked; null where it is shown: this person's own, a moderator's, let through, or fine.
  AutomodVerdict? _verdict(HangoutMessage m) {
    if (samePerson(m.from, me) || _moderator(m.from)) return null;
    if (_letThrough(m)) return null;
    final v = automodCheck(automodTextOf(m), automod);
    return v.action == AutomodAction.allow ? null : v;
  }

  /// Whether a moderator let [m] through as it stands, words and all, who may under the roster held now.
  bool _letThrough(HangoutMessage m) {
    final all = _approvals[m.id];
    if (all == null) return false;
    final text = automodTextOf(m);
    return all.values.any((a) => a.covers(m.edited ?? 0, text) && _letsThrough(a.by, m));
  }

  /// The stand-in for an unfit name ([automodStandIn]), in this device's language: "Member" and four letters of the id.
  static String _standIn(String id) => 'Member {id}'.tf({'id': String.fromCharCodes(id.runes.take(4))});

  /// [name] as this device shows [id]'s: a stand-in where the automod finds it unfit to show.
  String _shownName(String id, String name) {
    if (name.isEmpty || samePerson(id, me) || _moderator(id)) return name;
    return automodCheckName(name, automod).ok ? name : _standIn(id);
  }

  /// [m] as this device shows it: a stand-in for a name unfit to show, and nothing unfit beside the words, which
  /// [automodTextOf] leaves out (its writer may quote what was let through, and no approval of theirs covers it). A
  /// quote's words go where they are unfit and not what the message it quotes says here; a plugin's card goes where its
  /// own are, the message's words being the same news.
  HangoutMessage _fit(HangoutMessage m) {
    if (samePerson(m.from, me) || _moderator(m.from)) return m;
    bool unfit(String words) => words.isNotEmpty && automodCheck(words, automod).action != AutomodAction.allow;
    final name = _shownName(m.from, m.name);
    var reply = m.reply, note = m.note;
    if (reply case final r?) {
      final quoted = messages.where((x) => x.id == r.id).firstOrNull;
      final badName = r.name.isNotEmpty && r.name != quoted?.name && !automodCheckName(r.name, automod).ok;
      final badWords = unfit(r.text) && (quoted == null || SpaceReply.of(quoted).text != r.text);
      if (badName || badWords) reply = SpaceReply(id: r.id, from: r.from, name: badName ? _standIn(r.from) : r.name, text: badWords ? '…' : r.text);
    }
    if (note != null && unfit(note.details.values.join('\n'))) note = null;
    return name == m.name && identical(reply, m.reply) && identical(note, m.note) ? m : m.fit(name: name, reply: reply, note: note);
  }

  /// Messages heard or handed on: each shown, or held for review. Looked at as it stands once the edit heard before it
  /// is on it, and again where what is here already comes edited later (its writer's history).
  void _admit(Iterable<HangoutMessage> fresh) {
    final have = {for (final m in messages) m.id};
    final shown = <HangoutMessage>[];
    for (final m in fresh) {
      if (_refused.contains('${m.id}|${m.from}') || _gone[m.id] == m.from) continue;
      if (have.contains(m.id) || _held.containsKey(m.id)) {
        if (m.edited case final at?) _heardEdit(m.from, m.id, m.text, m.mentions, at, m.editSeal, sealedWords: m.sealedWords);
        continue;
      }
      final now = _fit(_withPendingEdit(m));
      final v = _verdict(now);
      if (v == null) {
        shown.add(now);
      } else if (!_deletedEarly(now)) {
        _hold(now, v);
      }
    }
    if (shown.isNotEmpty) _add(shown);
  }

  void _hold(HangoutMessage m, AutomodVerdict v) {
    _held[m.id] = HeldMessage(m, v);
    while (_held.length > heldKept) {
      _held.remove(heldMessages.first.message.id);
    }
    _keepHeld();
    notifyListeners();
  }

  /// [m], held, as it is now: let through where it is fine now, else held as it reads.
  void _reheld(HangoutMessage m) {
    final v = _verdict(m);
    if (v == null) return _release(m.id, edited: m);
    _held[m.id] = HeldMessage(m, v);
    _keepHeld();
    notifyListeners();
  }

  void _unhold(String id) {
    if (_held.remove(id) == null) return;
    _keepHeld();
    notifyListeners();
  }

  /// Shows a held message: let through, or [edited] into what is fine.
  void _release(String id, {HangoutMessage? edited}) {
    final h = _held.remove(id);
    if (h == null) return;
    _keepHeld();
    _add([edited ?? h.message]);
    notifyListeners();
  }

  void _heldMine(String id) {
    heldOwn.add(id);
    while (heldOwn.length > heldKept) {
      heldOwn.remove(heldOwn.first);
    }
  }

  /// Lets [h] through, for everyone, signed; false where this device may not (or can't sign).
  Future<bool> approve(HeldMessage h) async {
    final s = signer;
    if (s == null || !_letsThrough(me, h.message)) return false;
    final a = await AutomodApproval.sign(channel.chatRoom, h.message.id, h.message.edited ?? 0, automodTextOf(h.message), me, s.publicKey, s.sign);
    _takeApproval(a);
    _say({'t': 'amok', 'a': a.toJson()}, keep: true);
    return true;
  }

  /// Takes [h] away, for everyone; false where this device may not.
  bool dismiss(HeldMessage h) {
    if (!_letsThrough(me, h.message)) return false;
    _unhold(h.message.id);
    _taken(h.message, me, null);
    _say({'t': 'del', 'id': h.message.id}, keep: true);
    return true;
  }

  void _takeApproval(AutomodApproval a) {
    // Where its message is here, only one that counts for its writer is kept, nor one of other words under the same id
    // and time.
    final m = _held[a.id]?.message ?? messages.where((x) => x.id == a.id).firstOrNull;
    if (m != null && !_letsThrough(a.by, m)) return;
    if (m != null && a.edited == (m.edited ?? 0) && !a.covers(a.edited, automodTextOf(m))) return;
    final bySigner = _approvals.remove(a.id) ?? {};
    _approvals[a.id] = bySigner;
    final had = bySigner[a.by];
    if (had != null && (had.edited > a.edited || (had.edited == a.edited && had.words == a.words))) return;
    bySigner.remove(a.by);
    bySigner[a.by] = a;
    while (bySigner.length > signersMost) {
      bySigner.remove(bySigner.keys.first);
    }
    while (_approvals.length > approvalsKept) {
      _approvals.remove(_approvals.keys.first);
    }
    _keepApprovals();
    final h = _held[a.id];
    if (h != null && _verdict(h.message) == null) _release(a.id);
    // Its writer's own, held as it went: shown as any other now.
    if (m != null && heldOwn.contains(a.id) && _letThrough(m)) {
      heldOwn.remove(a.id);
      notifyListeners();
    }
  }

  /// Sets the space's own rules, for everyone in it; false where this device may not (only the owner and admins), or
  /// the space is a circle's, whose say goes there instead (Circles.setAutomod).
  Future<bool> setAutomod(AutomodRules rules) async {
    final s = signer;
    if (s == null || !canManage || circleAutomod != null) return false;
    return _publishAutomod(rules);
  }

  Future<bool> _publishAutomod(AutomodRules rules) async {
    final s = signer;
    if (s == null) return false;
    final next = await SpaceAutomod.next(channel.chatRoom, rules, _automod ?? _automodGone, owner: roster.isOwner(me), now: DateTime.now().millisecondsSinceEpoch, by: me, publicKey: s.publicKey, sign: s.sign);
    if (next == null || !next.trustedFor(channel.chatRoom, roster)) return false;
    _takeAutomod(next);
    _say({'t': 'automod', 'a': next.toJson()}, keep: true);
    return true;
  }

  void _heardAutomod(Object? j) {
    final a = SpaceAutomod.fromJson(j);
    // Signed wrongly is nobody's: kept waiting under the name it gives, it would keep that admin's own out.
    if (a == null || !a.newerThan(_automod) || !a.signedIn(channel.chatRoom, roster)) return;
    if (roster.canManage(a.by)) {
      _takeAutomod(a);
    } else {
      _waitRules(a);
    }
  }

  void _takeAutomod(SpaceAutomod a) {
    _automod = a;
    _automodGone = null;
    _waitingAutomod.removeWhere((_, w) => !w.newerThan(a));
    _keepAutomodPart('r', jsonEncode(a.toJson()));
    automodChanged();
  }

  /// The rules in force may have changed (the space's own, or its circle's list): what is held is looked at again, and
  /// what they let through now is shown.
  void automodChanged() {
    final now = automod;
    if (now == _rulesSeen) return;
    _rulesSeen = now;
    for (final h in [..._held.values]) {
      _reheld(h.message);
    }
    notifyListeners();
  }

  // Kept under keys of their own beside the description's (`hangout_<room>_am<part>`): the rules (`r`), what is held
  // (`h`) and the approvals (`a`), so a review list and what was let through outlast a restart.
  static String _automodKey(String room, String part) => 'hangout_${room}_am$part';

  void _keepAutomodPart(String part, String words) {
    final s = store;
    if (s is HangoutAutomodStore) {
      (s as HangoutAutomodStore).keepAutomod(channel.chatRoom, part, words);
    } else if (s is AppHangoutStore) {
      s.app.set(_automodKey(channel.chatRoom, part), words);
    }
  }

  String? _automodPart(String part) {
    final s = store;
    if (s is HangoutAutomodStore) return (s as HangoutAutomodStore).automodOf(channel.chatRoom, part);
    if (s is AppHangoutStore) return s.app.choice(_automodKey(channel.chatRoom, part), '');
    return null;
  }

  void _keepHeld() => _keepAutomodPart('h', jsonEncode([for (final h in heldMessages) {...h.message.toJson(), 'f': h.message.from}]));
  void _keepApprovals() => _keepAutomodPart('a', jsonEncode([for (final m in _approvals.values) for (final a in m.values) a.toJson()]));

  void _loadAutomod() {
    try {
      final r = _automodPart('r');
      if (r != null && r.isNotEmpty) {
        final a = SpaceAutomod.fromJson(jsonDecode(r));
        if (a != null && a.signedIn(channel.chatRoom, roster)) roster.canManage(a.by) ? _automod = a : _automodGone = a;
      }
      final a = _automodPart('a');
      if (a != null && a.isNotEmpty) {
        for (final j in jsonDecode(a) as List) {
          final x = AutomodApproval.fromJson(j);
          if (x != null && x.signedIn(channel.chatRoom)) (_approvals[x.id] ??= {})[x.by] = x;
        }
      }
      final h = _automodPart('h');
      if (h != null && h.isNotEmpty) {
        final have = {for (final m in messages) m.id};
        for (final j in jsonDecode(h) as List) {
          if (j is! Map || j['f'] is! String) continue;
          final m = HangoutMessage.fromJson(j.cast<String, dynamic>(), j['f'] as String);
          if (m == null || have.contains(m.id)) continue;
          final v = _verdict(m);
          if (v != null) _held[m.id] = HeldMessage(m, v);
        }
      }
    } catch (_) {}
    _rulesSeen = automod;
  }

  // --- roles and moderation -------------------------------------------------------------------------------------

  /// Whether this device may change the roster: the owner or an admin, with a key to sign it with.
  bool get canManage => roster.canManage(me) && signer != null;

  /// Gives [id] [roleId]. Making an admin is the owner's alone: it carries the owner's signature that they are one.
  Future<bool> setRole(String id, String roleId) async {
    if (!canManage || !roster.outranks(me, id)) return false;
    final role = roster.roleById(roleId);
    if (role == null) return false;
    final grants = {...roster.adminGrants};
    if (roleId == Role.admin) {
      if (!roster.isOwner(me)) return false;
      grants[id] = NetCrypto.hex(await signer!.sign(Roster.grantMessage(roster.owner, id)));
    } else {
      grants.remove(id);
      // An admin gives out only roles below their own.
      if (!roster.isOwner(me) && role.rank >= roster.roleOf(me).rank) return false;
    }
    final assigned = {...roster.assigned, id: roleId};
    return _publish(roster.next(assigned: assigned, adminGrants: grants));
  }

  /// Makes [id] an admin, signed by [owner] where that is this space's owner: a paired computer giving what it made
  /// under a key of its own to the identity it speaks as now (Voice.carryOver). True where nothing is left to do.
  Future<bool> grantAdminAs(NetSigner owner, String id) async {
    if (!roster.isOwner(owner.id) || roster.canManage(id)) return true;
    // Not in the room yet: said now it would go nowhere (the relay drops a room's packet from outside it), so not done.
    if (!opened || _dropped) return false;
    final grants = {...roster.adminGrants, id: NetCrypto.hex(await owner.sign(Roster.grantMessage(roster.owner, id)))};
    final next = roster.next(assigned: {...roster.assigned, id: Role.admin}, adminGrants: grants);
    final signed = await next.signedBy(owner.id, owner.publicKey, owner.sign);
    if (!signed.trustedFor(channel.owner)) return false;
    _take(signed);
    _say({'t': 'roster', 'r': signed.toJson()}, keep: true);
    return true;
  }

  /// Whether this device may mute [id] for everyone and unmute them: its role has Mute others, and is above theirs
  /// (so never oneself: someone muted can't lift it).
  bool canMuteForAll(String id) => (can(Perm.muteOthers) && roster.outranks(me, id)) || _blendMod(me, id);

  /// Mutes [id] for everyone, or lets them speak again.
  Future<bool> muteForAll(String id, bool on) async {
    if (!canMuteForAll(id)) return false;
    // A mute stands in the roster when an admin makes it; a moderator's is said to the room and held while they are.
    if (canManage) {
      // A moderator's mute still held is lifted by whoever is above them too (GMFB-49): an admin's switch only wrote
      // the roster, which never named them, so it stayed on and they stayed silent. Said as a moderator says it.
      if (!on && heldMutes.contains(id)) {
        _say({'t': 'mute', 'who': id, 'on': false});
        _applyMute(id, false);
        if (!roster.muted.contains(id)) return true;
      }
      final muted = {...roster.muted};
      on ? muted.add(id) : muted.remove(id);
      return _publish(roster.next(muted: muted));
    }
    // Said to everyone (not to them alone): every device holds it.
    _say({'t': 'mute', 'who': id, 'on': on});
    _applyMute(id, on);
    return true;
  }

  /// Moderators' mutes, held on each device while it is in the hangout.
  final Set<String> heldMutes = {};

  /// Holds or lifts a moderator's mute of [id], and has the call do it ([onRoster]).
  void _applyMute(String id, bool on) {
    on ? heldMutes.add(id) : heldMutes.remove(id);
    onRoster?.call(roster);
    notifyListeners();
  }

  /// Whether [id] may be heard: the roster, and any mute a moderator said.
  bool heard(String id) => roster.can(id, Perm.speak) && !heldMutes.contains(id);

  /// Whether [id] is muted for everyone (GMFB-49): by an admin in the roster, or by a moderator while they are here.
  /// Apart from muting oneself, and from a role that may not speak.
  bool mutedForAll(String id) => roster.muted.contains(id) || heldMutes.contains(id);

  /// Why this device may not unmute, for its mute button to say (GMFB-49); null where it may.
  String? get micLockedWhy {
    if (heard(me)) return null;
    if (mutedForAll(me)) return 'A moderator muted you for everyone. Only a moderator can unmute you.';
    if (listens(me)) return 'You\'re listening. Raise your hand to ask to speak.';
    return 'Your role can\'t speak in this space.';
  }

  /// Tells the newcomer [to] of the moderators' mutes held here (GMFB-49): they were said once, to whoever was there
  /// then, so someone who came later heard a muted person whose app let them talk. Said by each device that could
  /// have made the mute itself, since the newcomer believes it from no one else.
  void _tellMutes(String to) {
    if (!can(Perm.muteOthers)) return;
    for (final id in heldMutes) {
      if (roster.outranks(me, id)) _say({'t': 'mute', 'to': to, 'who': id, 'on': true});
    }
  }

  /// Puts [id] out of the hangout now; they can come back.
  bool remove(String id) {
    if (!(can(Perm.removeMembers) && roster.outranks(me, id)) && !_blendMod(me, id)) return false;
    _say({'t': 'kick', 'to': id});
    present.remove(id);
    notifyListeners();
    return true;
  }

  /// Bans [id]: kept out for good (in the roster), and put out now.
  Future<bool> ban(String id, {bool on = true}) async {
    if (!can(Perm.ban) || !roster.outranks(me, id) || !canManage) return false;
    final banned = {...roster.banned};
    on ? banned.add(id) : banned.remove(id);
    final ok = await _publish(roster.next(banned: banned));
    if (ok && on) {
      _say({'t': 'kick', 'to': id});
      present.remove(id);
    }
    return ok;
  }

  /// [c], the same space with its kind (or name) changed by its circle: kept here so what the space may do follows it.
  /// Made a Files space, members may add files and moderators and admins manage them, as a new Files space's roles
  /// have; made another kind, the Files permissions go. A roster no one has signed yet is the kind's first roster; a
  /// signed one is changed and signed here where this install may manage it (else by whoever may, as they see it).
  void updateChannel(VoiceChannel c) {
    if (c.seed != channel.seed) return;
    final was = channel.kind, web = channel.web;
    channel = c;
    if (c.web != null) _insideIds;
    // Closed to websites: who is here and what was missed are asked again, as the circle's.
    if (c.web != web && _in) {
      _hi(ask: true);
      _askSync();
    }
    if (c.kind != was) {
      if (roster.version == 0 && roster.sig == null) {
        _take(Roster.first(c.owner, kind: c.kind));
      } else if (canManage) {
        final defaults = {for (final r in Role.defaultsFor(c.kind)) r.id: r};
        final roles = [
          for (final r in roster.ranked)
            r.copyWith(perms: c.kind == SpaceKind.files ? {...r.perms, ...?defaults[r.id]?.perms.intersection(Perm.files)} : r.perms.difference(Perm.files)),
        ];
        unawaited(_publish(roster.next(roles: roles)));
      }
    }
    notifyListeners();
  }

  /// Changes what [role] may do, or its name or rank; or adds it where it is new. Admin keeps every permission.
  Future<bool> saveRole(Role role) async {
    if (!canManage) return false;
    // Only what a space of this kind has: a voice or texting space's roles never name a Files permission (Perm.files).
    // Comment left out where Send messages covers it (Perm.tidy), as the roles a space starts with have it.
    final fixed = role.id == Role.admin
        ? role.copyWith(perms: Perm.tidy(Perm.of(channel.kind)), rank: 30)
        : role.copyWith(perms: Perm.tidy(role.perms.intersection(Perm.of(channel.kind))), rank: role.rank.clamp(1, 29));
    final roles = [for (final r in roster.ranked) r.id == role.id ? fixed : r];
    if (!roles.any((r) => r.id == role.id)) roles.add(fixed);
    return _publish(roster.next(roles: roles));
  }

  /// Takes away a role (not admin, not the one newcomers get); whoever had it goes back to the newcomers' role.
  Future<bool> deleteRole(String roleId) async {
    if (!canManage || roleId == Role.admin || roleId == roster.newcomer) return false;
    final roles = [for (final r in roster.ranked) if (r.id != roleId) r];
    final assigned = {for (final e in roster.assigned.entries) if (e.value != roleId) e.key: e.value};
    return _publish(roster.next(roles: roles, assigned: assigned));
  }

  // --- a stage (GMFB-29, from the Uplink gap review: "A stage/stream mode: some people speak, many listen, with a
  // listener count") ---------------------------------------------------------------------------------------------

  /// Whether the space is a stage: whoever comes in listens, and speaks only once someone who manages it lets them.
  bool get stage => roster.newcomer == Role.listener;

  /// Makes the space a stage, or an ordinary space again. On: a Listener role (chat, no voice or video) is what
  /// newcomers get, and whoever has no other role listens. Off: everyone who was listening is a member again.
  Future<bool> setStage(bool on) async {
    if (!canManage || on == stage) return false;
    final roles = roster.roleById(Role.listener) == null ? [...roster.ranked, Role.listenerRole] : roster.ranked;
    if (on) return _publish(roster.next(roles: roles, newcomer: Role.listener));
    final assigned = {for (final e in roster.assigned.entries) if (e.value != Role.listener) e.key: e.value};
    return _publish(roster.next(roles: roles, newcomer: Role.member, assigned: assigned));
  }

  /// Whether [id] listens on this stage rather than speaks: may neither speak nor show video.
  bool listens(String id) => stage && !roster.can(id, Perm.speak) && !roster.can(id, Perm.video);

  /// Brings [id] up to speak (a member) or back to the audience (a listener), as someone who manages the stage.
  Future<bool> setSpeaker(String id, bool on) => setRole(id, on ? Role.member : Role.listener);

  /// The role people have until given another.
  Future<bool> setNewcomer(String roleId) async {
    if (!canManage || roleId == Role.admin || roster.roleById(roleId) == null) return false;
    return _publish(roster.next(newcomer: roleId));
  }

  /// Signs [next] as this device, takes it, and says it to the room (kept by the hub for whoever is away). False where
  /// there is no key to sign with or the signed roster would not be believed.
  Future<bool> _publish(Roster next) async {
    final s = signer;
    if (s == null) return false;
    // A space open to websites has the circle's roles, and for pages a roster of another form ([mirrorToWeb]).
    if (channel.web != null) return false;
    final signed = await next.signedBy(me, s.publicKey, s.sign);
    if (!signed.trustedFor(channel.owner)) return false;
    _take(signed);
    _say({'t': 'roster', 'r': signed.toJson()}, keep: true);
    return true;
  }

  /// Makes [r] the roster in force (the caller has checked it): saved, the description checked against it again, and
  /// the call told.
  void _take(Roster r) {
    roster = r;
    store.keepRoster(channel.chatRoom, r);
    // A description by someone this roster no longer makes owner or admin goes from under the name: it stayed there
    // on every device after its writer was demoted (Matt, 2026-11-17: "Finish the missing pieces that went
    // unfinished"). It waits, in case they are made one again.
    final shown = _about;
    if (shown != null && !shown.trustedFor(channel.chatRoom, r)) {
      _about = null;
      if (shown.version > (_waitingAbout?.version ?? 0)) _waitingAbout = shown;
    }
    // An about signed by an admin can come before the roster that makes them one: tried again now.
    final waiting = _waitingAbout;
    if (waiting != null && waiting.trustedFor(channel.chatRoom, r)) {
      _waitingAbout = null;
      _takeAbout(waiting);
    }
    // The pin the same way (GMFB-134).
    final pinned = _pin;
    if (pinned != null && !pinned.trustedFor(channel.chatRoom, r)) {
      _pin = null;
      if (pinned.version > (_waitingPin?.version ?? 0)) _waitingPin = pinned;
    }
    final waitingPin = _waitingPin;
    if (waitingPin != null && waitingPin.trustedFor(channel.chatRoom, r)) {
      _waitingPin = null;
      _takePin(waitingPin);
    }
    // The automod's rules the same way; and a new roster may make a held message's writer a moderator.
    final am = _automod;
    if (am != null && !am.trustedFor(channel.chatRoom, r)) {
      _automod = null;
      _automodGone = am;
    }
    SpaceAutomod? best;
    for (final w in [..._waitingAutomod.values, ?_automodGone]) {
      if (w.newerThan(best) && w.trustedFor(channel.chatRoom, r)) best = w;
    }
    if (best != null && best.newerThan(_automod)) {
      final taken = best;
      _automod = taken;
      _automodGone = null;
      _waitingAutomod.removeWhere((_, w) => !w.newerThan(taken));
      _keepAutomodPart('r', jsonEncode(taken.toJson()));
    }
    _rulesSeen = null;
    automodChanged();
    if (r.banned.contains(me)) {
      putOut = 'You were banned from this space.';
    }
    onRoster?.call(r);
    notifyListeners();
  }

  // --- the description ---------------------------------------------------------------------------------------------

  /// What the space is for, as its owner or an admin wrote it, shown under its name in the header (Matt, 2026-11-17:
  /// "make the text header for spaces show the icon and the name and an area for a description of the channel").
  /// Null where no one has written one, or it was cleared.
  String? get about => (_about?.text ?? '').isEmpty ? null : _about!.text;

  /// The description in force, signed; an empty one is a cleared one, kept for its version.
  SpaceAbout? _about;

  /// The newest about heard that the roster doesn't yet trust (its admin's roster not here yet).
  SpaceAbout? _waitingAbout;

  /// Writes [text] as the space's description, for everyone in it; false where this install may not (only the owner
  /// and admins, as with the roster).
  Future<bool> setAbout(String text) async {
    final s = signer;
    if (s == null || !canManage) return false;
    final words = text.trim();
    final next = await SpaceAbout.sign(channel.chatRoom, words.length > SpaceAbout.most ? words.substring(0, SpaceAbout.most) : words, (_about?.version ?? 0) + 1, me, s.publicKey, s.sign);
    if (!next.trustedFor(channel.chatRoom, roster)) return false;
    _takeAbout(next);
    _say({'t': 'about', 'a': next.toJson()}, keep: true);
    return true;
  }

  /// A description heard: taken where it is newer than the one in force and the roster trusts its writer; held back
  /// where the roster doesn't yet.
  void _heardAbout(Object? j) {
    final a = SpaceAbout.fromJson(j);
    if (a == null) return;
    // Two admins writing the same version at once: the one whose signature sorts last, on every device alike, rather
    // than whichever each heard first.
    final cur = _about;
    if (cur == null ? a.version <= 0 : (a.version < cur.version || (a.version == cur.version && a.sig.compareTo(cur.sig) <= 0))) return;
    if (a.trustedFor(channel.chatRoom, roster)) {
      _takeAbout(a);
    } else if (a.version > (_waitingAbout?.version ?? 0)) {
      _waitingAbout = a;
    }
  }

  /// Makes [a] the description in force, and saves it.
  void _takeAbout(SpaceAbout a) {
    _about = a;
    if (_waitingAbout != null && _waitingAbout!.version <= a.version) _waitingAbout = null;
    _keepAbout(a);
    notifyListeners();
  }

  /// The about is kept beside the roster, but not in it: an older build rebuilds a roster's signed bytes from the
  /// fields it knows, so a new field there would have 0.9.2 refuse every roster. The app's store has no slot for it,
  /// so it goes under a key of its own in the same choices (`hangout_<room>_about`), which keep any key.
  static String _aboutKey(String room) => 'hangout_${room}_about';

  void _keepAbout(SpaceAbout a) {
    final s = store, words = jsonEncode(a.toJson());
    if (s is HangoutAboutStore) {
      (s as HangoutAboutStore).keepAbout(channel.chatRoom, words);
    } else if (s is AppHangoutStore) {
      s.app.set(_aboutKey(channel.chatRoom), words);
    }
  }

  /// Reads the kept description back: in force where the kept roster trusts it, waiting where not.
  void _loadAbout() {
    final s = store;
    String? words;
    if (s is HangoutAboutStore) {
      words = (s as HangoutAboutStore).aboutOf(channel.chatRoom);
    } else if (s is AppHangoutStore) {
      words = s.app.choice(_aboutKey(channel.chatRoom), '');
    }
    if (words == null || words.isEmpty) return;
    try {
      final a = SpaceAbout.fromJson(jsonDecode(words));
      if (a == null) return;
      a.trustedFor(channel.chatRoom, roster) ? _about = a : _waitingAbout = a;
    } catch (_) {}
  }

  // --- the pin -------------------------------------------------------------------------------------------------------

  /// The one message the owner or an admin pinned over the space's messages, so it stays in sight (GMFB-134; Matt:
  /// "Allow pinning a message in a space to the top of the messages container so the message stays visible and doesnt
  /// get lost in history"). Its id; null where none is pinned, or it was unpinned.
  String? get pinned => (_pin?.id ?? '').isEmpty ? null : _pin!.id;

  /// The pin in force, signed; an empty one is an unpinning, kept for its version.
  SpacePin? _pin;
  SpacePin? _waitingPin;

  /// Pins the message [id] for everyone in the space, in place of any pinned before; '' unpins. False where this
  /// install may not (only the owner and admins, as with the description).
  Future<bool> setPin(String id) async {
    final s = signer;
    if (s == null || !canManage || id.length > SpacePin.most) return false;
    final next = await SpacePin.sign(channel.chatRoom, id, (_pin?.version ?? 0) + 1, me, s.publicKey, s.sign);
    if (!next.trustedFor(channel.chatRoom, roster)) return false;
    _takePin(next);
    _say({'t': 'pin', 'p': next.toJson()}, keep: true);
    return true;
  }

  /// A pin heard: as a description is ([_heardAbout]).
  void _heardPin(Object? j) {
    final p = SpacePin.fromJson(j);
    if (p == null) return;
    final cur = _pin;
    if (cur == null ? p.version <= 0 : (p.version < cur.version || (p.version == cur.version && p.sig.compareTo(cur.sig) <= 0))) return;
    if (p.trustedFor(channel.chatRoom, roster)) {
      _takePin(p);
    } else if (p.version > (_waitingPin?.version ?? 0)) {
      _waitingPin = p;
    }
  }

  void _takePin(SpacePin p) {
    _pin = p;
    if (_waitingPin != null && _waitingPin!.version <= p.version) _waitingPin = null;
    final s = store, words = jsonEncode(p.toJson());
    if (s is HangoutPinStore) {
      (s as HangoutPinStore).keepPin(channel.chatRoom, words);
    } else if (s is AppHangoutStore) {
      s.app.set(_pinKey(channel.chatRoom), words);
    }
    notifyListeners();
  }

  /// Kept as the description is, under a key of its own (`hangout_<room>_pin`).
  static String _pinKey(String room) => 'hangout_${room}_pin';

  void _loadPin() {
    final s = store;
    String? words;
    if (s is HangoutPinStore) {
      words = (s as HangoutPinStore).pinOf(channel.chatRoom);
    } else if (s is AppHangoutStore) {
      words = s.app.choice(_pinKey(channel.chatRoom), '');
    }
    if (words == null || words.isEmpty) return;
    try {
      final p = SpacePin.fromJson(jsonDecode(words));
      if (p == null) return;
      p.trustedFor(channel.chatRoom, roster) ? _pin = p : _waitingPin = p;
    } catch (_) {}
  }

  // --- the room ------------------------------------------------------------------------------------------------------

  /// The relay dropped this device out of the room ([RoomEvent.closed]); it puts it back in on reconnecting.
  bool _dropped = false;

  /// Whether this device is in the room on the relay server now: asked for, answered, and not dropped since. Until it
  /// is, a chat with nothing in it is not known to be empty (lib/ui/hangout_screen.dart draws it in bones).
  bool get reached => _in && !_dropped;
  bool _in = false;

  /// What the hub says of the room: this device dropped out of it or back in it, or someone came or went.
  void _event(RoomEvent e) {
    if (e.closed) {
      _dropped = true;
      present.clear();
    } else if (e.members != null && _dropped) {
      // Back in after the relay dropped and came back, or in at last after an answer that came late: who is here now,
      // and what was said meanwhile.
      _dropped = false;
      _in = true;
      present.clear();
      for (final id in e.members!) {
        present[id] = HangoutPerson(id);
      }
      onOpened?.call();
      _hi(ask: true);
      _askSync();
      _sendUnsent();
      if (channel.blend) _keySettled();
    } else if (e.came != null) {
      present[e.came!] = HangoutPerson(e.came!);
      // Who is here and what they call themselves, for the newcomer.
      _greet(e.came!);
      _tellMutes(e.came!);
    } else if (e.went != null) {
      present.remove(e.went);
      heldMutes.remove(e.went);
    }
    notifyListeners();
  }

  /// Says [what] to everyone in the chat room. [keep]: the hub keeps it for whoever comes in later (a message, a
  /// deletion, the roster, the description), so a phone that was closed when it was said still has it (Matt, 2026-11-18:
  /// "I can't see their messages in spaces within a circle").
  /// [to]: one in the room, who alone is handed it where the relay can do that ([OneRoute]); never kept.
  void _say(Map<String, Object?> what, {bool keep = false, String? to, bool signed = false}) {
    if (outOfBlend) return;
    if (!opened) {
      // Kept for everyone: it goes when the room is next joined ([_unsent]). Anything else is of the moment.
      if (keep) _notSent(what);
      return;
    }
    try {
      final sealed = _seal(utf8.encode(jsonEncode(what)), inside: _inside(what));
      if (sealed == null) return _wait(what, keep: keep);
      // This device's own words signed as they go ([_sign]; Matt, 2026-12-11: "start on the per-message author
      // signatures"): what waited for the relay or the key waited as it was said, and is signed now.
      if (!signed && to == null && _toSign(what)) return _sign(what, keep: keep);
      final r = route;
      if (to != null && !keep && r is OneRoute && (r as OneRoute).takesOne) {
        (r as OneRoute).sendTo(_inRoom ?? hubRoom, to, sealed);
      } else if (keep && r is HubVoiceRoute) {
        r.sendKept(_inRoom ?? hubRoom, sealed);
      } else {
        r.send(_inRoom ?? hubRoom, sealed);
      }
    } catch (_) {
      if (keep) _notSent(what);
    }
  }

  /// A device's history ('hist'), handed over by [from]. Its own person's entries are taken on its word, as ever: an
  /// entry carries nobody's word but theirs. Anyone else's only signed whole, once the seals are found to be its writer's
  /// (and its edit's, its writer's too): one with someone else's name on it and no seal would be [from]'s to make up (the
  /// forgery a live test found, 0aed7901), and everyone else's came only as the relay kept it, a month at most and none
  /// of it sealed under a circle key since changed (Matt, 2026-12-11: "start on the per-message author signatures").
  /// Each only where its writer may write it here, as their message would be ('msg'); in a read-only space, only what
  /// its owner and admins wrote. Where its writer's own seal doesn't hold, it is not taken, nor kept where it was.
  void _heardHistory(String from, Object? entries) {
    if (entries is! List) return;
    final now = <HangoutMessage>[], vouched = <(HangoutMessage, List<SealJob>)>[];
    final checks = <(HangoutMessage, List<SealJob>)>[];
    for (final j in entries.take(answerMost)) {
      if (j is! Map || j['f'] is! String) continue;
      final raw = j.cast<String, dynamic>();
      final x = HangoutMessage.fromJson(raw, raw['f'] as String);
      if (x == null || !roster.can(x.from, Perm.toWrite(x.thread)) || roster.banned.contains(x.from) || (shut?.call(x.from) ?? false) || !_posts(x.from)) continue;
      // Refused before, or taken away here: nothing to check.
      if (_refused.contains('${x.id}|${x.from}') || _gone[x.id] == x.from) continue;
      final held = _held[x.id]?.message ?? messages.where((h) => h.id == x.id).firstOrNull;
      // Held already, and not edited since as this has it: nothing to take, nor check.
      if (held != null && !((x.edited ?? 0) > (held.edited ?? 0))) continue;
      final own = samePerson(x.from, from);
      final signed = raw['sl'] != null;
      final jobs = signed ? _messageJobs(raw, x) : null;
      if (signed && jobs == null) continue;
      if (own && !signed) {
        now.add(x);
      } else if (!signed) {
        continue;
      } else if (own && held == null) {
        // Its own, signed: shown as it comes, the seal checked after, as a live one's.
        now.add(x);
        vouched.add((x, jobs!));
      } else {
        checks.add((x, jobs!));
      }
    }
    void take(List<HangoutMessage> got) {
      final check = pays;
      if (check == null) return _admit(got);
      // In a paid circle, each as its receipt checks out, whoever passed it on.
      unawaited(Future.wait([for (final x in got) check(x).then((ok) => ok ? x : null, onError: (_) => null)]).then((ok) {
        if (!_closedForPay) _admit([for (final x in ok) ?x]);
      }));
    }

    if (now.isNotEmpty) take(now);
    for (final (x, jobs) in vouched) {
      _vouch(x, jobs);
    }
    if (checks.isEmpty) return;
    unawaited(SpaceSeals.check([for (final (_, jobs) in checks) ...jobs]).then((ok) {
      if (_closedForPay) return;
      final got = <HangoutMessage>[];
      var i = 0;
      for (final (x, jobs) in checks) {
        final good = ok.sublist(i, i + jobs.length).every((y) => y);
        i += jobs.length;
        // Its writer's checks again, as they are now: a ban said meanwhile holds.
        if (good && roster.can(x.from, Perm.toWrite(x.thread)) && !roster.banned.contains(x.from) && !(shut?.call(x.from) ?? false) && _posts(x.from)) got.add(x);
      }
      if (got.isNotEmpty) take(got);
    }));
  }

  /// Reactions handed over with a device's history ('reacts', [seals] beside them as `rs`), each with the checks of one
  /// heard ([_takeReaction]): [from]'s own person's as they come, as ever; anyone else's only signed, once the seal is
  /// found to be theirs.
  void _heardReactions(String from, Object? all, Object? seals) {
    var any = false;
    final checks = <({String message, String person, String emoji, bool on, int at, String seal, SealJob job})>[];
    for (final r in SpaceReactions.said(all, seals)) {
      if (!_mayReact(r.person) || reactions.holds(r.message, r.person, r.emoji, r.at, sealed: r.seal != null)) continue;
      if (r.seal == null) {
        if (samePerson(r.person, from)) any = reactions.take(r.message, r.person, r.emoji, on: r.on, at: r.at) || any;
        continue;
      }
      final job = _reactionJob(r.person, r.message, r.emoji, r.on, r.at, r.seal);
      if (job != null) checks.add((message: r.message, person: r.person, emoji: r.emoji, on: r.on, at: r.at, seal: r.seal!, job: job));
    }
    if (any) {
      _keepReactions();
      _said();
    }
    if (checks.isEmpty) return;
    unawaited(SpaceSeals.check([for (final c in checks) c.job]).then((ok) {
      if (_closedForPay) return;
      var any = false;
      for (var i = 0; i < checks.length; i++) {
        final c = checks[i];
        if (ok[i] && _mayReact(c.person)) any = reactions.take(c.message, c.person, c.emoji, on: c.on, at: c.at, seal: c.seal) || any;
      }
      _keepReactions();
      if (any) _said();
    }));
  }

  /// Signed deletions handed over with a device's history ('dels'): each taken once its seal is found to be its
  /// sayer's, where they may delete the message (its writer, or someone whose role lets them), as a live one is.
  void _heardDeletes(Object? all) {
    if (all is! List) return;
    final checks = <({String id, String by, String seal, SealJob job})>[];
    for (final d in all.take(tombsKept)) {
      if (d is! Map || d['id'] is! String || d['by'] is! String || d['sl'] is! String) continue;
      final id = d['id'] as String, by = d['by'] as String;
      if (roster.banned.contains(by) || (shut?.call(by) ?? false) || _tombed(id)) continue;
      final job = _deleteJob(by, id, d['sl']);
      if (job != null) checks.add((id: id, by: by, seal: d['sl'] as String, job: job));
    }
    if (checks.isEmpty) return;
    unawaited(SpaceSeals.check([for (final c in checks) c.job]).then((ok) {
      if (_closedForPay) return;
      for (var i = 0; i < checks.length; i++) {
        if (ok[i]) _heardDelete(checks[i].by, checks[i].id, checks[i].seal);
      }
    }));
  }

  /// [all] (a `votes` or `reacts` answer's: by poll or message, then by person) in as many as go in a packet each
  /// ([wireMost]), with the seals that go beside them: a poll with hundreds of voters, each vote with its seal, is more
  /// than one packet holds.
  static List<Map<String, Object>> _lots(Map<String, Object> all) {
    final lots = <Map<String, Object>>[];
    var lot = <String, Map<String, Object?>>{};
    var bytes = 0;
    for (final e in all.entries) {
      final people = e.value;
      if (people is! Map) continue;
      for (final p in people.entries) {
        // Its own size, and a seal's (140 bytes) for each it says, beside it.
        final n = utf8.encode(jsonEncode({'${p.key}': p.value})).length + 48 + 150 * (p.value is Map ? (p.value as Map).length : 1);
        if (lot.isNotEmpty && bytes + n > wireMost - 512) {
          lots.add(lot);
          lot = {};
          bytes = 0;
        }
        (lot[e.key] ??= {})['${p.key}'] = p.value;
        bytes += n;
      }
    }
    if (lot.isNotEmpty) lots.add(lot);
    return lots;
  }

  /// Asks the one here who answers for what this device lacks: everything newer than its newest message (as a build from
  /// before reads it), and, for a build that reads them, the ids it holds from its oldest on, so a message missed
  /// between two it has is sent too. Asked by its newest alone, a gap stayed for good once anything newer came, its own
  /// message just sent included (Matt, 2026-12-04: "the general chat where a bunch of messages are missing").
  void _askSync() {
    _say({
      't': 'sync?',
      'since': messages.isEmpty ? 0 : messages.last.at,
      // From the start where it holds less than it keeps (a new computer): all that the answerer has that it lacks.
      if (messages.isNotEmpty) 'from': messages.length < keepFew ? 0 : _asking.first.at,
      if (messages.isNotEmpty) 'have': [for (final m in _asking) syncMark(m.id)],
      'v': roster.version,
      'av': _about?.version ?? 0,
      'pv': _pin?.version ?? 0,
      'amv': _automod?.version ?? 0,
      'ame': _automod?.epoch ?? 0,
    });
  }

  /// The newest [askMost] of what is held: what a catching up says it has.
  List<HangoutMessage> get _asking {
    final all = _held.isEmpty ? messages : ([...messages, for (final h in _held.values) h.message]..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.id.compareTo(b.id)));
    return all.length > askMost ? all.sublist(all.length - askMost) : all;
  }

  /// A message's id as a catching up asks by it: its first 12 characters, enough to tell [keep] of them apart.
  static String syncMark(String id) => id.length > 12 ? id.substring(0, 12) : id;

  /// What [asker] lacks of what is held here, by what it asked ([_askSync]): the messages from its oldest on that it
  /// hasn't, where it said which it has; else those newer than its newest.
  @visibleForTesting
  static List<HangoutMessage> missedBy(List<HangoutMessage> held, Map<String, dynamic> ask) {
    final since = ask['since'] is int ? ask['since'] as int : 0;
    final have = ask['have'];
    if (have is! List) return [for (final x in held) if (x.at > since) x];
    final from = ask['from'] is int ? ask['from'] as int : 0;
    final marks = {for (final h in have) '$h'};
    return [for (final x in held) if ((x.at >= from || x.at > since) && !marks.contains(syncMark(x.id))) x];
  }

  /// Whether this device is the one to answer [asker]: the lowest id of those here besides them.
  bool _answers(String asker) {
    // In a read-only space the relay passes what a reader asks to those who may post alone: one of them answers.
    // In a space open to websites, one of the circle answers, whoever asks: they alone have all of it, and a page's
    // visitor who says nothing, or one put out, keeps nobody from what they missed.
    final ids = [me, ...present.keys.where((id) => id != asker && _posts(id) && (channel.circle == null || channel.web == null || _insiders.contains(id)))]..sort();
    return ids.first == me;
  }

  /// A packet from the chat room: opened with the space's key (anything that doesn't open is dropped) and acted on by
  /// its kind `t`. Every right is checked here against the roster, since the hub checks none.
  void _heard(String from, Uint8List bytes) {
    final clear = _open(bytes, from);
    if (clear == null) return;
    final plain = _plain;
    Map<String, dynamic> m;
    try {
      m = (jsonDecode(utf8.decode(clear)) as Map).cast<String, dynamic>();
    } catch (_) {
      return;
    }
    // In a blend, what came sealed with the seed's key alone is only ever the blend's own words; and those are only
    // ever taken so, never under the blend's key (where a guest's member could pass off their own).
    if (channel.blend && plain != blendWords.contains(m['t'])) return;
    final to = m['to'];
    if (to != null && to != me) {
      // Others told to leave are gone from here too.
      if (m['t'] == 'kick' && ((roster.can(from, Perm.removeMembers) && roster.outranks(from, '$to')) || _blendMod(from, '$to'))) {
        present.remove('$to');
        notifyListeners();
      }
      return;
    }
    // Someone banned is not heard at all.
    if (roster.banned.contains(from) || (shut?.call(from) ?? false)) return;
    var member = false;
    if (channel.webOpen && !_wasInside) {
      // Who runs the space is the circle's to say, and never by a page's word.
      if (const {'about', 'pin', 'kick', 'mute'}.contains(m['t'])) return;
      // A username is a claim nobody here has checked, and files are the circle's to share.
      if (m['t'] == 'hi') m.removeWhere((k, _) => !const {'t', 'to', 'n', 'q'}.contains(k));
      if (m['t'] == 'hist' && m['m'] is List) m['m'] = [for (final x in m['m'] as List) if (x is Map && x['a'] == null && x['st'] == null) x];
      // Someone in the circle shows it with each message ([_proof]): one whose key isn't here yet waits for it.
      if (m['t'] == 'msg' && m['im'] != null) {
        final p = _proves(m['im'], '${m['id']}', from);
        if (p.unknown) {
          _unread.add((from: from, bytes: bytes, reaction: false));
          if (_unread.length > 200) _unread.removeAt(0);
          return circleKeys?.missing(channel.circle!);
        }
        member = p.good;
      }
      // Signed as the SDK signs: read once it is found to be its writer's.
      if (m['sg'] != null && m['sl'] == null) {
        final job = SpaceSeals.sdkJob(utf8.decode(clear), m, room: channel.chatRoom, from: from);
        if (job != null) _checkThen([job], () => _act(from, m, inside: false, member: member));
        return;
      }
    }
    _act(from, m, inside: _wasInside, member: member);
  }

  /// Acts on [m], said by [from]; [inside]: under a circle's key, in a space open to websites; [member]: where pages read
  /// it, with what shows its writer is in the circle.
  void _act(String from, Map<String, dynamic> m, {required bool inside, required bool member}) {
    _wasInside = inside;
    switch (m['t']) {
      case 'typing':
        // Another device of this identity typing is this person, not someone else.
        if (from == me) return;
        Typing.instance.heard(typingChat, from, on: m['on'] == true);
      case 'hi':
        // Another device of this identity is this person, not someone else here (counted with "here" otherwise).
        if (from == me) return;
        // What one of the circle says of themselves to pages is less than they told the circle ([_hiWeb]).
        if (channel.web != null && !_wasInside && _insiders.contains(from)) return;
        present[from] = HangoutPerson(from,
            name: _shownName(from, bareName('${m['n'] ?? ''}')),
            username: m['u'] is String ? m['u'] as String : null,
            inVoice: m['a'] == true,
            guest: m['g'] == true,
            // The song they play to the call as its DJ: a guest is never one.
            music: m['mp'] is String && m['a'] == true && m['g'] != true ? String.fromCharCodes((m['mp'] as String).runes.take(HangoutPerson.musicMost)) : '',
            // What they show the call (GMFB-66): only while they are in it.
            camera: m['a'] == true && m['pv'] == 'c',
            screen: m['a'] == true && m['pv'] == 's',
            status: m['st'] is String ? String.fromCharCodes((m['st'] as String).runes.take(Me.statusMost)) : '',
            pictureHash: m['ph'] is String ? m['ph'] as String : '',
            // What they are playing, as their greeting says now (lib/games/game_activity.dart): none said, none.
            game: GameActivity.fromJson(m['ga']),
            // What their profile wears (lib/me/cosmetics.dart): ids alone, drawn from the art this build has.
            cosmetics: Cosmetics.fromJson(m['cx']) ?? Cosmetics.none,
            circle: channel.blend ? BlendTag.fromJson(m['cb']) : null);
        final tag = channel.blend ? BlendTag.fromJson(m['cb']) : null;
        if (tag != null) blendTags[from] = tag;
        if (m['u'] is String && (m['u'] as String).isNotEmpty) _heardUsername(from, m['u'] as String);
        _heardWorn(from, present[from]!.cosmetics);
        notifyListeners();
        // Come in asking who is here (a person's second device, whom the relay announces to nobody): told, once.
        if (m['q'] == true) _greet(from);
      case 'pic?':
        // Someone looking at this person's profile (it came to them alone: `to` above).
        // `p` the small one, for builds from before 0.10.4; `pp` the sharp one shown, for the rest.
        final mine = bare ? '' : Me.instance.picture, sharp = Me.instance.pictureSharp;
        if (mine.isNotEmpty) _say({'t': 'pic', 'to': from, 'p': mine, if (sharp != mine) 'pp': sharp});
      case 'pic':
        final p = m['p'], pp = m['pp'];
        if (p is String) {
          ProfilePictures.instance.keep(from, pp is String && pp.isNotEmpty ? pp : p, markOf: p);
          final asked = _askedPictures[from];
          if (asked != null && !asked.isCompleted) asked.complete(ProfilePictures.instance.of(from));
        }
      case 'sms?' || 'sms#':
        onSignal?.call(from, m);
      case 'msg':
        // Their words are here: they are not typing them any more.
        if (from != me) Typing.instance.heard(typingChat, from, on: false);
        final msg = HangoutMessage.fromJson(m, from);
        if (msg != null && channel.web != null) {
          if (inside) _keepInside([msg.id]);
          if (inside || member) {
            _keepProved([msg.id]);
          } else if (msg.files.isNotEmpty || msg.sticker != null) {
            // A page's visitor writes words; whatever else comes as one of theirs is no page's of ours.
            return;
          }
        }
        // A message in a thread takes Comment, which a feed's members have, and one in the chat Send messages.
        if (msg != null && roster.can(from, Perm.toWrite(msg.thread)) && _posts(from)) {
          // Taken on the relay's word who sent it, as ever (an app from before signs nothing); signed, its seal checked
          // after, and the message taken out where it isn't its writer's. One that can't be is never taken.
          final jobs = m['sl'] == null ? null : _messageJobs(m, msg);
          if (m['sl'] != null && jobs == null) return;
          if (msg.circle != null) blendTags[from] = msg.circle!;
          void take() {
            final fresh = !_held.containsKey(msg.id) && !messages.any((x) => x.id == msg.id);
            _admit([msg]);
            _noteSaid();
            if (jobs != null && fresh) _vouch(msg, jobs);
          }

          final check = pays;
          if (check == null) {
            take();
          } else {
            // In a paid circle: shown once its receipt checks out (lib/circles/paid_circle.dart).
            unawaited(check(msg).then((ok) {
              if (!ok || _closedForPay) return;
              take();
            }, onError: (_) {}));
          }
        }
      case 'vote':
        if (_posts(from)) _heardVote(from, m);
      case 'votes':
        _heardVotes(from, m['v'], m['vs']);
      case 'react':
        _takeReaction(from, m);
      case 'reacts':
        _heardReactions(from, m['r'], m['rs']);
      case 'edit':
        // Only its writer's own word, from any of their devices: an edit from anyone else is no edit. Signed, only
        // once its seal is found to be theirs.
        final id = '${m['id']}', text = m['x'], at = m['ed'], seal = m['sl'];
        if (text is! String || at is! int || !_posts(from)) return;
        final words = text.trim();
        final mentions = Mention.checked(Mention.listFromJson(m['mn'], text), words);
        if (seal == null) return _heardEdit(from, id, words, mentions, at, null);
        // Held already as edited then or later (the relay hands its kept packets over again): nothing to check.
        final held = _held[id]?.message ?? messages.where((x) => x.id == id).firstOrNull;
        if (held != null && (held.edited ?? 0) >= at) return;
        final job = _editJob(from, id, at, words, mentions, seal);
        if (job != null) _checkThen([job], () => _heardEdit(from, id, words, mentions, at, seal as String));
      case 'del':
        // Signed, only once its seal is found to be theirs, and then kept to be handed on ([_tombs]).
        final id = '${m['id']}', seal = m['sl'];
        if (seal == null) return _heardDelete(from, id, null);
        // Taken already: nothing to check.
        if (_tombed(id)) return;
        final job = _deleteJob(from, id, seal);
        if (job != null) _checkThen([job], () => _heardDelete(from, id, seal as String));
      case 'dels':
        _heardDeletes(m['d']);
      case 'sync?':
        // A page asking, in a space open to websites: answered so it can read it, with nothing from before it was.
        _answeringWeb = channel.webOpen && channel.circle != null && !_wasInside;
        try {
          _answerSync(from, m);
        } finally {
          _answeringWeb = false;
        }
      case 'automod':
        _heardAutomod(m['a']);
      case 'amok':
        final a = AutomodApproval.fromJson(m['a']);
        if (a != null && a.by == from && a.signedIn(channel.chatRoom)) _takeApproval(a);
      case 'amoks':
        for (final j in (m['a'] is List ? m['a'] as List : const []).take(approvalsKept)) {
          final a = AutomodApproval.fromJson(j);
          if (a != null && a.signedIn(channel.chatRoom)) _takeApproval(a);
        }
      case 'hist':
        // Handed on as the circle's: all of it is, but what the one handing it on heard where pages did (`pu`). An app
        // from before says none of that, so none of what it hands on goes to a page from here.
        if (inside && channel.web != null && m['m'] is List) _keepInside([for (final x in m['m'] as List) if (x is Map && x['pu'] != 1 && !messages.any((h) => h.id == x['id'])) '${x['id']}']);
        if (inside && channel.web != null && m['m'] is List) _keepProved([for (final x in m['m'] as List) if (x is Map && x['mb'] == 1) '${x['id']}']);
        _heardHistory(from, m['m']);
      case 'roster':
        // In a space open to websites, what pages go by; the app has the circle's own list.
        if (channel.web != null) return _heardWebRoster(m['r']);
        final r = Roster.fromJson(m['r']);
        if (r != null && r.version > roster.version && r.trustedFor(channel.owner)) _take(r);
      case 'about':
        _heardAbout(m['a']);
      case 'pin':
        _heardPin(m['p']);
      case 'mute':
        if ((roster.can(from, Perm.muteOthers) && roster.outranks(from, '${m['who']}')) || _blendMod(from, '${m['who']}')) _applyMute('${m['who']}', m['on'] == true);
      case 'kick':
        if ((roster.can(from, Perm.removeMembers) && roster.outranks(from, me)) || (channel.blend && (mayModerate?.call(from, me, blendTag?.call()) ?? false))) {
          putOut = roster.banned.contains(me) ? 'You were banned from this space.' : 'You were removed from this space.';
          onRoster?.call(roster);
          notifyListeners();
        }
      case 'blend' || 'blend?' || 'blend-hi' || 'blend-bye':
        if (channel.blend) onBlend?.call(from, m);
    }
  }

  /// Hands [from] what they lack of what is held here, by what they asked ('sync?').
  void _answerSync(String from, Map<String, dynamic> m) {
    final told = _answeringWeb ? [for (final x in messages) if (!_circlesOwn({'t': 'msg', ...x.toJson()})) x] : messages;
    if (_answeringWeb) {
      _loadWebRoster();
      final r = _webRoster, e = m['e'] is int ? m['e'] as int : 0, v = m['v'] is int ? m['v'] as int : 0;
      if (r != null && (r.epoch > e || (r.epoch == e && r.version > v))) _say({'t': 'roster', 'to': from, 'r': r.json});
    }
    if (_answers(from)) {
      final members = channel.webOpen && !_answeringWeb ? {for (final x in told) if (fromCircle(x)) x.id} : const <String>{};
      // What can be handed on: this device's own person's, as ever, and anyone else's that came signed whole (Matt,
      // 2026-12-11: "start on the per-message author signatures"). Anyone else's unsigned would be passed over by
      // whoever got it (and by 0.13.61, which takes only the answerer's own).
      final missed = [for (final x in missedBy(told, m)) if (samePerson(x.from, me)) (x.handable ? x : x.copyWith(unsealed: true)) else if (x.handable) x];
      // In as many packets as it takes: one packet holds 60 KB, and a message with files carries their small
      // pictures, so what was missed all in one could be too big to go at all.
      // The newest it can keep, where it lacks more.
      for (final lot in histLots(missed.length > answerMost ? missed.sublist(missed.length - answerMost) : missed)) {
        _say({'t': 'hist', 'to': from, 'm': channel.webOpen && !_answeringWeb ? [for (final x in lot) _insideIds.contains(x['id']) ? x : {...x, 'pu': 1, if (members.contains(x['id'])) 'mb': 1}] : lot});
      }
      // Every vote in the polls it has, after them, with their seals beside them (`vs`): an older build has no case
      // for `votes` and passes over it.
      for (final lot in _lots(_votesOf(told))) {
        _say({'t': 'votes', 'to': from, 'v': lot, 'vs': _voteSealsOf(lot)});
      }
      // And the reactions on what it has, the same way (`rs`): an older build has no case for `reacts`.
      final ids = {for (final x in told) x.id};
      for (final lot in _lots(reactions.toJson(ids, (person, seal) => samePerson(person, me) || seal != null))) {
        _say({'t': 'reacts', 'to': from, 'r': lot, 'rs': reactions.sealsJson(lot)});
      }
      // And the signed deletions of what it says it holds, so that what was taken away while it was gone goes
      // (an older build has no case for `dels`).
      final have = m['have'];
      if (have is List && _tombs.isNotEmpty) {
        final marks = {for (final h in have) '$h'};
        final dels = [for (final t in _tombs) if (t.seal case final seal? when marks.contains(syncMark(t.id)) && !(_answeringWeb && _insideIds.contains(t.id))) {'id': t.id, 'by': t.by, 'sl': seal}];
        for (var i = 0; i < dels.length; i += 200) {
          _say({'t': 'dels', 'to': from, 'd': dels.sublist(i, math.min(i + 200, dels.length))});
        }
      }
    }
    // Its description, its pin and its own roster are the circle's: none of them to a page.
    if (!_answeringWeb) _answerCard(from, m);
    // The automod's: its rules where newer, and every approval held (each signed by its moderator, whoever passes it on),
    // for the messages the relay hands a newcomer. An older build has no case for either and passes over them.
    final am = _automod;
    final ame = m['ame'] is int ? m['ame'] as int : 0, amv = m['amv'] is int ? m['amv'] as int : 0;
    if (am != null && (am.epoch > ame || (am.epoch == ame && am.version > amv))) _say({'t': 'automod', 'to': from, 'a': am.toJson()});
    if (_answers(from) && _approvals.isNotEmpty) {
      // To a page, those of what it is handed alone: an approval names its message, and holds a hash of its words.
      final ids = {for (final x in told) x.id};
      final all = [for (final m in _approvals.values) for (final a in m.values) if (!_answeringWeb || ids.contains(a.id)) a.toJson()];
      for (var i = 0; i < all.length; i += approvalsAtOnce) {
        _say({'t': 'amoks', 'to': from, 'a': all.sublist(i, math.min(i + approvalsAtOnce, all.length))});
      }
    }
  }

  /// The space's roster, description and pin, where [from] has older ones.
  void _answerCard(String from, Map<String, dynamic> m) {
    // The roster comes from everyone who has a newer one, not the one answerer: it is small, and checked by its
    // signature whoever sends it.
    if (roster.sig != null && (m['v'] is! int || roster.version > (m['v'] as int))) _say({'t': 'roster', 'to': from, 'r': roster.toJson()});
    // The description the same way, after the roster that trusts its writer. An older build's sync? has no `av`
    // and gets it anyway; it has no case for `about` and passes over it (this switch has no default).
    final a = _about;
    if (a != null && (m['av'] is! int || a.version > (m['av'] as int))) _say({'t': 'about', 'to': from, 'a': a.toJson()});
    // And the pin (GMFB-134): an older build has no case for `pin` and passes over it.
    final p = _pin;
    if (p != null && (m['pv'] is! int || p.version > (m['pv'] as int))) _say({'t': 'pin', 'to': from, 'p': p.toJson()});
  }

  /// Gone: a post whose receipt is still being checked is not added after.
  bool _closedForPay = false;

  @override
  void dispose() {
    _closedForPay = true;
    unawaited(close());
    super.dispose();
  }
}

/// Someone in a hangout's chat room, as they said they are.
@immutable
class HangoutPerson {
  const HangoutPerson(this.id, {this.name = '', this.username, this.inVoice = false, this.guest = false, this.music = '', this.camera = false, this.screen = false, this.status = '', this.pictureHash = '', this.game, this.cosmetics = Cosmetics.none, this.circle});
  final String id;

  /// The circle they speak from in a blend, as their greeting said (lib/circles/blend.dart); null elsewhere.
  final BlendTag? circle;
  final String name;
  final String? username;

  /// How they are now, and a mark of their picture (ProfilePictures.hashOf), as their greeting said; '' for none. The
  /// picture itself is asked of them when someone looks at their profile ([HangoutRoom.pictureOf]).
  final String status;
  final String pictureHash;

  /// What they said they are playing, when they last greeted the room; null for nothing.
  final GameActivity? game;

  /// What their profile wears, as their greeting said.
  final Cosmetics cosmetics;
  final bool inVoice;
  final bool guest;

  /// The song they play to the space's call (lib/voice/spotify.dart), in words; '' for none.
  final String music;

  /// In the space's call with their camera on, or sharing their screen there (`pv` in their greeting, GMFB-66): for the
  /// lists of who is in a call as seen from outside it. Never both: a shared screen is sent in the camera's place.
  final bool camera, screen;
  static const musicMost = 120;
}

/// One message in a hangout's chat: words, and since 2026-11-18 files, a sticker or a voice message with them (Matt,
/// 2026-11-18: "I also want full support for uploading attachements gifs stickers etc like we support in other chats").
///
/// **On the wire** `{id, x, at, n}`, and with something besides words `w` (the words), `a` (the files, each a
/// [SpaceFile]'s description less who and when, which the message says), `st` (a sticker's name, `love-03`: the
/// sticker is in every app already, so nothing goes up) and `vo` (the one file is a voice message). A build from before
/// reads only `x`, so there it is a line saying what came ([fallback]: "📎 photo.jpg", "Sticker"), the words under it.
///
/// Since 2026-11-19 `mn`, who its words mention ([Mention]: `[start, length, id]` each, counted in the words): a build
/// from before reads the "@Name" in the words as words, and so does anyone where a mention does not check out.
///
/// **The files** are sealed and kept on the relay under the space's own seed, as a Files space's are
/// (lib/files/files_store.dart, [ChatUploads]), but never written in its list: only the message knows of them.
@immutable
class HangoutMessage {
  const HangoutMessage({required this.id, required this.from, required this.name, required this.text, required this.at, this.files = const [], this.sticker, this.voice = false, this.mentions = const [], this.poll, this.note, this.edited, this.reply, this.thread, this.circle, this.paid, this.cards = const [], this.seal, this.sealedWords, this.editSeal});
  final String id;

  /// Its writer's seal on it (`sl`, lib/voice/space_seals.dart: their key and signature, in base64), so that any device
  /// can hand it on in a history answer and whoever gets it can tell it is theirs (Matt, 2026-12-11: "start on the
  /// per-message author signatures"). Null where it came unsigned (an app from before it), which is shown here and
  /// handed on by nobody but its writer. A build from before reads none of it.
  final String? seal;

  /// Where it was edited after it was sealed: the hash of the words [seal] covers (`sh`, SpaceSeals.wordsHash), and the
  /// seal of its newest edit over the words it has now (`se`). Null where never edited, or the edit came unsigned.
  final String? sealedWords, editSeal;

  /// Whether it can be handed on to someone who checks: sealed, and where edited, its edit sealed too.
  bool get handable => seal != null && (edited == null || (editSeal != null && sealedWords != null));

  /// In a blend, the circle its writer wrote from (`cb`, lib/circles/blend.dart): drawn as a tag beside their name. A
  /// build from before reads none.
  final BlendTag? circle;

  /// Who wrote it (their id on the hub, as the hub said), and the name they wrote it under.
  final String from;
  final String name;

  /// The words: all of it for a message of words, any that went with files or a sticker otherwise (often none).
  final String text;

  /// When, in milliseconds since 1970, by the writer's clock.
  final int at;

  /// Pictures, videos, GIFs and any other files with it, at most [mostFiles]; who added them is [from].
  final List<SpaceFile> files;

  /// A sticker the app carries, by its name (stickerName in lib/stickers.dart).
  final String? sticker;

  /// Its one file is a voice message, recorded in the chat.
  final bool voice;

  /// Who its words mention, by where each "@Name" is in [text]; only ones that check out against it (Mention.checked).
  final List<Mention> mentions;

  /// A poll, whose question is [text] (lib/voice/polls.dart); null for any other message.
  final PollSpec? poll;

  /// What a plugin is saying, for it to draw as a card (lib/voice/plugin_note.dart); [text] is the same in words, which
  /// is what a build without the plugin shows. Since 2026-11-19 (`pn`).
  final PluginChatNote? note;

  /// When its writer last changed its words (ms), or null where never (`ed`; Matt, 2026-11-20: "I'd like to be able to
  /// edit messages sent in circles from any computer or phone connected to the account that sent it").
  final int? edited;

  /// The message it answers, as it was when answered (`rp`; GMFB-13, @jerbo: "Please add a reply feature for messages
  /// sent in group chats so I can specifically call out an individual"): a build from before shows the words alone.
  final SpaceReply? reply;

  /// The message whose thread this is in, by its id (`th`; GMFB-36, from the Uplink gap review: threads were promised
  /// in Uplink #1434): shown in that thread's panel, not in the chat. It quotes that message too ([reply]), so a build
  /// from before shows it in the chat as a reply to it.
  final String? thread;

  /// In a paid circle where posts cost, its receipt (`pr`, lib/circles/paid_circle.dart SpendReceipt): what its writer's
  /// wallet signed for it. Readers show it only where it pays its way (HangoutRoom.pays). A build from before keeps it as
  /// it came, and shows the post.
  final Map<String, Object?>? paid;

  /// Cards under its words, put there by an app built on Uplink with the SDK (`em`, lib/voice/message_card.dart): a
  /// trade, an order. Never with files, a sticker or a poll. A build from before shows a line for each, from `x`.
  final List<MessageCard> cards;

  /// Whether it may be edited at all: words, or files with words; not a poll, a sticker or a plugin's note.
  bool get editable => poll == null && sticker == null && note == null && !voice;

  /// Whether it mentions [id].
  bool mentionsOf(String id) => Mention.names(mentions, id);

  /// The most files one message carries, and the most words beside them (the message, its small pictures and its words
  /// twice over, in [fallback] and `w`, must go in one of the hub's packets).
  static const mostFiles = 10;
  static const mostWordsWith = 2000;

  /// A sticker's name as it travels: its pack and its number.
  static final stickerPattern = RegExp(r'^[a-z]{1,24}-[0-9a-z_]{1,24}$');

  /// Something besides words.
  bool get extras => files.isNotEmpty || sticker != null || poll != null || cards.isNotEmpty;

  /// What came, in a line: what a build from before shows, and a preview where there are no words.
  String get what {
    if (sticker != null) return 'Sticker';
    if (poll != null) return '📊 Poll';
    if (voice) return '🎤 Voice message';
    if (files.isEmpty) return cards.isEmpty ? '' : cards.first.head;
    final names = [for (final f in files) f.name];
    if (names.length <= 3) return '📎 ${names.join(', ')}';
    return '📎 ${names.take(2).join(', ')} and ${names.length - 2} more';
  }

  /// `x` for a build from before attachments: what came, and the words under it.
  /// With cards, a line for each and then the words, as the SDK writes it (MessageCard.fallback).
  String get fallback => !extras ? text : (cards.isNotEmpty ? MessageCard.fallback(text, cards) : (text.isEmpty ? what : '$what\n$text'));

  /// The message in a line, for a list's preview: its words, or what came.
  /// Record call's line without its emoji (GMFB-43): the chat draws an icon there, and a preview is words alone.
  String get summary => !extras ? (PluginChatNote.recordingLine(text)?.words ?? text) : (text.isEmpty ? what : '$what · $text');

  /// The same message with its files, or its words, mentions and time of editing, changed; or its seals (a changed
  /// message keeps those it had unless given others: whoever changes what they cover says so).
  HangoutMessage copyWith({List<SpaceFile>? files, String? text, List<Mention>? mentions, int? edited, String? seal, String? sealedWords, String? editSeal, bool unsealed = false}) => HangoutMessage(
        id: id,
        from: from,
        name: name,
        text: text ?? this.text,
        at: at,
        files: files ?? this.files,
        sticker: sticker,
        voice: voice,
        mentions: mentions ?? this.mentions,
        poll: poll,
        note: note,
        edited: edited ?? this.edited,
        reply: reply,
        thread: thread,
        circle: circle,
        paid: paid,
        cards: cards,
        seal: unsealed ? null : (seal ?? this.seal),
        sealedWords: unsealed ? null : (sealedWords ?? this.sealedWords),
        editSeal: unsealed ? null : (editSeal ?? this.editSeal),
      );

  /// The same message with its words made [text] (with [mentions]) at [at]: [sealedWords] the hash of the words its own
  /// seal covers, and [editSeal] the edit's own seal, or none where it came unsigned.
  HangoutMessage withEdit(String text, List<Mention> mentions, int at, {String? sealedWords, String? editSeal}) => HangoutMessage(
        id: id,
        from: from,
        name: name,
        text: text,
        at: this.at,
        files: files,
        sticker: sticker,
        voice: voice,
        mentions: mentions,
        poll: poll,
        note: note,
        edited: at,
        reply: reply,
        thread: thread,
        circle: circle,
        paid: paid,
        cards: cards,
        seal: seal,
        sealedWords: seal == null ? null : sealedWords,
        editSeal: editSeal,
      );

  /// The same message as it is fit to show: under another name, with another quote, with no plugin's card
  /// (HangoutRoom, where the automod finds its own unfit). Without its seals: they cover the name, the quote and the
  /// card it came with, so this copy couldn't be told from a forgery by whoever it was handed on to.
  HangoutMessage fit({required String name, required SpaceReply? reply, required PluginChatNote? note}) => HangoutMessage(
        id: id,
        from: from,
        name: name,
        text: text,
        at: at,
        files: files,
        sticker: sticker,
        voice: voice,
        mentions: mentions,
        poll: poll,
        note: note,
        edited: edited,
        reply: reply,
        thread: thread,
        circle: circle,
        paid: paid,
        cards: cards,
      );

  /// The same message with its receipt ([paid]).
  HangoutMessage withPaid(Map<String, Object?> receipt) => HangoutMessage(
        id: id,
        from: from,
        name: name,
        text: text,
        at: at,
        files: files,
        sticker: sticker,
        voice: voice,
        mentions: mentions,
        poll: poll,
        note: note,
        edited: edited,
        reply: reply,
        thread: thread,
        circle: circle,
        paid: receipt,
        cards: cards,
      );

  /// As said in the room (the class comment has the fields). Who wrote it is not in it: the hub says who sent it.
  Map<String, Object> toJson() => {
        'id': id,
        'x': fallback,
        'at': at,
        'n': name,
        if (extras) 'w': text,
        // Who added each file and when are the message's own, so they are not said again for every one.
        if (files.isNotEmpty) 'a': [for (final f in files) f.toJson()..remove('u')..remove('at')],
        'st': ?sticker,
        if (voice && files.isNotEmpty) 'vo': 1,
        if (mentions.isNotEmpty) 'mn': [for (final m in mentions) m.toJson()],
        if (poll != null) 'pl': poll!.toJson(),
        if (note != null) 'pn': note!.toJson(),
        'ed': ?edited,
        if (reply != null) 'rp': reply!.toJson(),
        'th': ?thread,
        if (circle != null) 'cb': circle!.toJson(),
        if (paid != null) 'pr': {for (final e in paid!.entries) if (e.value != null) e.key: e.value!},
        if (cards.isNotEmpty) 'em': [for (final c in cards) c.toJson()],
        'sl': ?seal,
        'sh': ?sealedWords,
        'se': ?editSeal,
      };

  /// From what [from] said: its id, words and time; null where it is not a message. A message whose files and sticker
  /// can't be read is shown as a build from before shows it, by its `x`.
  static HangoutMessage? fromJson(Map<String, dynamic> j, String from) {
    if (j['id'] is! String || j['x'] is! String || j['at'] is! int) return null;
    final at = j['at'] as int;
    final name = j['n'] is String ? bareName(j['n'] as String) : '';
    final files = <SpaceFile>[
      if (j['a'] is List)
        for (final a in (j['a'] as List).take(mostFiles))
          if (a is Map) ?SpaceFile.fromJson({...a, 'u': name}, by: from, at: at),
    ];
    final st = j['st'];
    final sticker = st is String && stickerPattern.hasMatch(st) ? st : null;
    // A poll is its question and answers alone: no files or sticker with it.
    final poll = sticker == null && files.isEmpty ? PollSpec.fromJson(j['pl']) : null;
    // An app's cards (lib/voice/message_card.dart) go with words alone: a message may be cards and no words.
    final cards = sticker == null && files.isEmpty && poll == null ? MessageCard.listFromJson(j['em']) : const <MessageCard>[];
    final extras = files.isNotEmpty || sticker != null || poll != null || cards.isNotEmpty;
    final raw = extras ? (j['w'] is String ? j['w'] as String : '') : j['x'] as String;
    final text = raw.trim();
    if (text.isEmpty && (!extras || poll != null)) return null;
    final most = poll != null ? PollSpec.questionMost : (extras && cards.isEmpty ? mostWordsWith : 4000);
    final kept = text.length > most ? text.substring(0, most) : text;
    // Counted in the words as they came, then in the words as kept: trimmed and cut short, a mention past the cut goes.
    final lead = raw.length - raw.trimLeft().length;
    final mentions = Mention.listFromJson(j['mn'], raw).map((m) => m.moved(-lead)).toList();
    return HangoutMessage(
      id: j['id'] as String,
      from: from,
      name: name,
      text: kept,
      at: at,
      files: sticker != null ? const [] : files,
      sticker: sticker,
      voice: j['vo'] == 1 && files.length == 1 && sticker == null,
      mentions: Mention.checked(mentions, kept),
      poll: poll,
      // A plugin's note is words with a card over them: never with files, a sticker or a poll.
      note: extras ? null : PluginChatNote.fromJson(j['pn']),
      edited: j['ed'] is int ? j['ed'] as int : null,
      reply: SpaceReply.fromJson(j['rp']),
      thread: j['th'] is String && (j['th'] as String).isNotEmpty && (j['th'] as String).length <= 64 && j['th'] != j['id'] ? j['th'] as String : null,
      circle: BlendTag.fromJson(j['cb']),
      paid: j['pr'] is Map && (j['pr'] as Map).length <= 4 ? (j['pr'] as Map).map((k, v) => MapEntry('$k', v)) : null,
      cards: cards,
      // As they came, to be checked where it matters (HangoutRoom): a seal that isn't one is not one of its writer's.
      seal: _sealField(j['sl'], 200),
      sealedWords: _sealField(j['sh'], 64),
      editSeal: _sealField(j['se'], 200),
    );
  }

  static String? _sealField(Object? v, int most) => v is String && v.isNotEmpty && v.length <= most ? v : null;

  /// As kept on the device and handed over in a history: [toJson] with who wrote it (`f`).
  Map<String, Object> toStored() => {...toJson(), 'f': from};
}

/// A file on its way up for a message in a space's chat ([OutgoingMessage]): where it is here, and how far it has got.
class OutgoingFile {
  OutgoingFile({required this.path, required this.name, required this.size, required this.mime, this.owned = false});

  /// Where it is on this device; [owned]: a copy the app made (a phone's pick, a recording), let go once it is up.
  final String path;
  final bool owned;
  final String name;
  final int size;
  final String mime;

  /// From 0 to 1, as it goes up.
  double progress = 0;

  /// What it waits for (the relay, out of reach), while it waits: it goes on by itself.
  String? waiting;

  /// Why it stopped, where it did; and whether a try again could mend that.
  String? error;
  bool retryable = true;

  /// Once it is all there: what the message carries of it.
  SpaceFile? file;

  /// What [ChatUploads] keeps of it between tries.
  Object? handle;

  FileKind get kind => FileKind.of(name, mime);
}

/// A message with files, shown in the chat while they go up (Matt, 2026-11-18): sent once all of them are there, kept
/// with a try again where one fails. Only on this device, and only while the app is open.
class OutgoingMessage {
  OutgoingMessage({required this.id, required this.text, required this.files, required this.at, this.voice = false, this.mentions = const [], this.reply, this.thread});
  final String id;

  /// The message whose thread it goes in (GMFB-36), or null for one of the space's own: shown in that thread while it
  /// is on its way, not in the chat.
  final String? thread;

  /// The message it answers, where it does (GMFB-13).
  final SpaceReply? reply;
  final String text;

  /// Who [text] mentions, counted in [text].
  final List<Mention> mentions;
  final List<OutgoingFile> files;
  final int at;
  final bool voice;

  /// Why it wasn't sent, where all its files went up and the message itself was refused.
  String? error;

  /// Whether it stopped (the message refused, or any file), and whether trying again could mend it.
  bool get failed => error != null || files.any((f) => f.error != null);
  bool get retryable => error == null && files.every((f) => f.error == null || f.retryable);

  /// How far all of it has got, by size.
  double get progress {
    final total = files.fold<int>(0, (n, f) => n + f.size);
    if (total <= 0) return files.every((f) => f.file != null) ? 1 : 0;
    return files.fold<double>(0, (n, f) => n + (f.file != null ? 1 : f.progress) * f.size) / total;
  }
}

/// What sends a chat's files up, sealed, into the space's own storage on the relay (FilesStore in the app; a test's
/// own in a test).
abstract class ChatUploads {
  /// [f] up into [c]'s storage: its description once it is all there, with a small picture of no more than
  /// [thumbMost] bytes where it is a picture or a video. [moved] is told as it goes; it fails with why where it stops,
  /// and asked again for the same [f], goes on from where it got to.
  Future<SpaceFile> uploadForChat(VoiceChannel c, OutgoingFile f, {required String byName, required int thumbMost, required void Function() moved});

  /// Stops [f] and lets go of what of it is on the relay.
  void drop(OutgoingFile f);
}

/// A space's description: its words, numbered and signed by the owner or an admin, as the roster is but apart from it
/// ([HangoutRoom.about]). On the wire, in the space's chat room: `{t: about, a: {d, v, by, k, s}}`.
@immutable
class SpaceAbout {
  const SpaceAbout({required this.text, required this.version, required this.by, required this.byKey, required this.sig});

  /// Up to this many characters.
  static const most = 300;

  final String text;
  final int version;

  /// Who signed it: their id on the hub, their public key (hex), their signature (hex) over [signedBytes].
  final String by;
  final String byKey;
  final String sig;

  /// The bytes signed: domain-separated, and naming the space's chat room so an about can't be carried to another.
  static List<int> signedBytes(String room, String text, int version, String by, String byKey) =>
      utf8.encode('ghost-hangout about|${jsonEncode({'c': room, 'd': text, 'v': version, 'by': by, 'k': byKey})}');

  /// A description signed with [sign], by the holder of [publicKey] whose id is [by].
  static Future<SpaceAbout> sign(String room, String text, int version, String by, Uint8List publicKey, Future<Uint8List> Function(List<int>) sign) async {
    final key = NetCrypto.hex(publicKey);
    final s = await sign(signedBytes(room, text, version, by, key));
    return SpaceAbout(text: text, version: version, by: by, byKey: key, sig: NetCrypto.hex(s));
  }

  Map<String, Object> toJson() => {'d': text, 'v': version, 'by': by, 'k': byKey, 's': sig};

  /// From its JSON; null where a field is missing, the words are over [most], or the version is below 1. Not yet
  /// checked: see [trustedFor].
  static SpaceAbout? fromJson(Object? j) {
    if (j is! Map || j['d'] is! String || j['v'] is! int || j['by'] is! String || j['k'] is! String || j['s'] is! String) return null;
    if ((j['d'] as String).length > most || (j['v'] as int) < 1) return null;
    return SpaceAbout(text: j['d'] as String, version: j['v'] as int, by: j['by'] as String, byKey: j['k'] as String, sig: j['s'] as String);
  }

  /// Whether to believe it in the space whose chat room is [room], by [roster]: signed by the key it names, and that
  /// key the owner's or an admin's the owner made (Roster.canManage, which checks the owner's grant).
  bool trustedFor(String room, Roster roster) {
    if (!roster.hasOwner) return false;
    try {
      final k = NetCrypto.unhex(byKey);
      if (NetCrypto.idOf(k) != by) return false;
      if (!NetCrypto.verify(k, signedBytes(room, text, version, by, byKey), NetCrypto.unhex(sig))) return false;
    } catch (_) {
      return false;
    }
    return roster.canManage(by);
  }
}

/// The message pinned over a space's messages (GMFB-134; [HangoutRoom.pinned]): its id ('' for none), numbered and
/// signed by the owner or an admin, as a description is ([SpaceAbout]). On the wire: `{t: pin, p: {m, v, by, k, s}}`.
@immutable
class SpacePin {
  const SpacePin({required this.id, required this.version, required this.by, required this.byKey, required this.sig});

  /// A message's id is no longer than this.
  static const most = 64;

  final String id;
  final int version;
  final String by;
  final String byKey;
  final String sig;

  static List<int> signedBytes(String room, String id, int version, String by, String byKey) =>
      utf8.encode('ghost-hangout pin|${jsonEncode({'c': room, 'm': id, 'v': version, 'by': by, 'k': byKey})}');

  static Future<SpacePin> sign(String room, String id, int version, String by, Uint8List publicKey, Future<Uint8List> Function(List<int>) sign) async {
    final key = NetCrypto.hex(publicKey);
    final s = await sign(signedBytes(room, id, version, by, key));
    return SpacePin(id: id, version: version, by: by, byKey: key, sig: NetCrypto.hex(s));
  }

  Map<String, Object> toJson() => {'m': id, 'v': version, 'by': by, 'k': byKey, 's': sig};

  static SpacePin? fromJson(Object? j) {
    if (j is! Map || j['m'] is! String || j['v'] is! int || j['by'] is! String || j['k'] is! String || j['s'] is! String) return null;
    if ((j['m'] as String).length > most || (j['v'] as int) < 1) return null;
    return SpacePin(id: j['m'] as String, version: j['v'] as int, by: j['by'] as String, byKey: j['k'] as String, sig: j['s'] as String);
  }

  /// Signed by the key it names, and that key the owner's or an admin's ([Roster.canManage]).
  bool trustedFor(String room, Roster roster) {
    if (!roster.hasOwner) return false;
    try {
      final k = NetCrypto.unhex(byKey);
      if (NetCrypto.idOf(k) != by) return false;
      if (!NetCrypto.verify(k, signedBytes(room, id, version, by, byKey), NetCrypto.unhex(sig))) return false;
    } catch (_) {
      return false;
    }
    return roster.canManage(by);
  }
}

/// A store that keeps a space's pin too ([SpacePin] as JSON).
abstract class HangoutPinStore {
  String? pinOf(String room);
  void keepPin(String room, String pin);
}

/// A message the automod held or blocked ([HangoutRoom.heldMessages]), and why.
@immutable
class HeldMessage {
  const HeldMessage(this.message, this.verdict);
  final HangoutMessage message;
  final AutomodVerdict verdict;
}

/// What the automod reads of [m], and what an approval of it covers ([AutomodApproval.words]): its words, a poll's
/// answers, its files' names, then each card's title (its kind where it has none, which is what is shown), words,
/// footer, facts and buttons; the empty ones left out, each on a line of its own. The SDK reads the same, in this order
/// (its automod/README.md), or an approval made in one would not count in the other.
String automodTextOf(HangoutMessage m) => [
      m.text,
      ...?m.poll?.options,
      for (final f in m.files) f.name,
      for (final c in m.cards) ...[
        c.head,
        c.description,
        c.footer,
        for (final f in c.fields) f.name.isEmpty ? f.value : '${f.name} ${f.value}',
        for (final a in c.actions) a.label,
      ],
    ].where((s) => s.isNotEmpty).join('\n');

/// A store that keeps a space's automod too: its rules, what is held, and the approvals (each as JSON, by [part]).
abstract class HangoutAutomodStore {
  String? automodOf(String room, String part);
  void keepAutomod(String room, String part, String words);
}

/// A store that keeps a space's polls' votes too (JSON: poll's id, then voter's id, to [PollVote.toJson]).
abstract class HangoutVotesStore {
  String? votesOf(String room);
  void keepVotes(String room, String votes);
}

/// A store that keeps a space's description too ([SpaceAbout] as JSON). The app's store ([AppHangoutStore]) does it
/// under a key of its own instead, until it takes this on.
abstract class HangoutAboutStore {
  String? aboutOf(String room);
  void keepAbout(String room, String about);
}

/// Where a device keeps a hangout's chat and roster between visits.
abstract class HangoutStore {
  List<HangoutMessage> messages(String room);
  void keepMessages(String room, List<HangoutMessage> messages);
  Roster? roster(String room);
  void keepRoster(String room, Roster roster);
}

/// A store that keeps everything in memory only: what a room has where it is given none, and what tests use.
class MemoryHangoutStore implements HangoutStore, HangoutAboutStore, HangoutVotesStore, HangoutPinStore, HangoutAutomodStore {
  final Map<String, String> _automod = {};
  @override
  String? automodOf(String room, String part) => _automod['$room/$part'];
  @override
  void keepAutomod(String room, String part, String words) => _automod['$room/$part'] = words;
  final Map<String, String> _pins = {};
  @override
  String? pinOf(String room) => _pins[room];
  @override
  void keepPin(String room, String pin) => _pins[room] = pin;
  final Map<String, String> _votes = {};
  @override
  String? votesOf(String room) => _votes[room];
  @override
  void keepVotes(String room, String votes) => _votes[room] = votes;
  final Map<String, List<HangoutMessage>> _messages = {};
  final Map<String, Roster> _rosters = {};
  final Map<String, String> _abouts = {};
  @override
  String? aboutOf(String room) => _abouts[room];
  @override
  void keepAbout(String room, String about) => _abouts[room] = about;
  @override
  List<HangoutMessage> messages(String room) => _messages[room] ?? const [];
  @override
  void keepMessages(String room, List<HangoutMessage> messages) => _messages[room] = messages;
  @override
  Roster? roster(String room) => _rosters[room];
  @override
  void keepRoster(String room, Roster roster) => _rosters[room] = roster;
}


/// The message a space's message answers (GMFB-13), as it was when answered: its id, who wrote it and the start of its
/// words, so the quote shows even where the message itself has gone or was never loaded here.
@immutable
class SpaceReply {
  const SpaceReply({required this.id, required this.from, required this.name, required this.text});
  final String id;
  final String from;
  final String name;

  /// At most [most] characters of its words (or what it was, where it had none: "Sticker", "Photo").
  final String text;

  /// The longest the quoted words are kept; longer ones end in an ellipsis.
  static const most = 140;

  /// The quote of [m].
  factory SpaceReply.of(HangoutMessage m) {
    final words = m.summary.replaceAll(RegExp(r'\s+'), ' ').trim();
    return SpaceReply(id: m.id, from: m.from, name: m.name, text: words.length > most ? '${words.substring(0, most - 1)}…' : words);
  }

  Map<String, Object> toJson() => {'id': id, 'f': from, 'n': name, 'x': text};

  static SpaceReply? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['x'] is! String) return null;
    final text = (j['x'] as String).trim();
    final id = j['id'] as String;
    if (id.isEmpty || id.length > 64) return null;
    return SpaceReply(
      id: id,
      from: j['f'] is String ? j['f'] as String : '',
      name: j['n'] is String ? bareName(j['n'] as String) : '',
      text: text.length > most ? '${text.substring(0, most - 1)}…' : text,
    );
  }
}

/// [HangoutRoom.shape]'s teller.
class _RoomShape extends ChangeNotifier {
  void say() => notifyListeners();
}
