import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'carrier.dart';
import 'crypto.dart';
import 'forward_secrecy.dart';
import 'moves.dart';
import 'packet.dart';
import 'seen.dart';

/// What became of something sent.
class Delivery {
  const Delivery(this.id, {this.via, this.handed, this.acked = false, this.tried = const []});
  final String id;

  /// The route that took it; null when none could.
  final String? via;
  final Handed? handed;

  /// The other install said it has it.
  final bool acked;

  /// Each route tried, in order, and what it said where it failed.
  final List<String> tried;

  bool get sent => via != null;

  @override
  String toString() => sent ? 'Delivery($id via $via${acked ? ', acked' : handed == Handed.held ? ', held' : ''})' : 'Delivery($id not sent: ${tried.join('; ')})';
}

/// Something that came, opened and told apart from its copies.
class Received {
  const Received(this.peer, this.envelope, this.via, {this.sealed = true, this.arrived});
  final Peer peer;
  final Envelope envelope;

  /// The route that brought it first.
  final String via;

  /// Whether it came sealed with the pair's key; nothing unsealed is passed on from someone a key is held for.
  final bool sealed;

  /// Which of this account's own devices sent it, where the hub vouches for that ([Arrived.device]).
  String? get device => arrived?.device;

  /// What the route handed over, with the link it came on where the route holds links of its own: what is said back
  /// on that link goes by it ([Switchboard.send]'s `answering`). Null where it was not made by a switchboard.
  final Arrived? arrived;
}

/// The route that last carried something to someone, and the one that last brought something from them, each with when
/// (Settings › Routes, "Which route each conversation is on"; GMFB-24). Null where nothing has gone, or come, that is
/// known of: this run, or the week before it as the app kept it (lib/net/routes_kept.dart).
@immutable
class RouteUse {
  const RouteUse({this.sentBy, this.sentAt, this.cameBy, this.cameAt});
  final String? sentBy, cameBy;
  final DateTime? sentAt, cameAt;

  /// When anything last went or came.
  DateTime get last => [?sentAt, ?cameAt].reduce((a, b) => a.isAfter(b) ? a : b);
}

/// Whoever keeps a ledger of what went to whom and what came from whom (lib/net/ledger.dart), as the switchboard tells
/// it: what a route took and what the route said of it, what came and by which route, what was answered, and that
/// something came from someone that could not be opened here. Only what was sealed for someone a key is held for; the
/// envelope is the ledger's to look at, and keeps no words of it.
abstract class SendLog {
  /// A route took [envelope] for [peer] and said [handed]: passed on, or kept for them.
  void sent(Peer peer, Envelope envelope, {required String via, required Handed handed});

  /// [envelope] came from [peer] by [via], the first copy of it.
  void came(Peer peer, Envelope envelope, {required String via});

  /// [peer] said they have what went as [id].
  void answered(Peer peer, String id);

  /// A packet from [peer] came by [via] that this device could not open (sealed for another device of this account).
  void unopened(Peer peer, {required String via});
}

/// Who the routes can reach: the app's list of the installs it has exchanged keys with, each by the name of its key.
/// Never by an address, which the list may hold for someone it isn't theirs (found in review, 2026-11-23).
abstract class PeerBook {
  /// Someone by their install's name; and by their phone number, however it is written.
  Peer? byId(String id);
}

/// Chooses a route for each thing sent, and makes one stream of what all of them bring (Matt, 2026-11-14:
/// "implement a full relay system for the app that's replacable and swappable", "multiple sources to feed data to
/// eachother from wifi locally, p2p, internet, sms, etc").
///
/// **Sending.** The routes are tried in the person's order ([order]; the relay's hub, then the direct route, then
/// the local network, then SMS, where they have not said: the relay comes first, docs/OPEN_NETWORK.md). One is
/// passed over when it is switched off ([off]), is not up, does not reach that person, cannot hold the packet even
/// in pieces, or costs money and this is not something worth money ([send]'s `metered`). On a route where an answer
/// comes at once the answer is waited for, and with none the next route is tried; the other end knows a second copy
/// by the envelope's name and drops it. Kept for someone who is away ([Handed.held]) is good enough, unless it is
/// urgent (a call ringing): then the routes after are tried too, so that one that wakes a closed app gets its turn.
///
/// **Kept, and a link open.** Once a route has only kept a packet, they are away from that route. A route after it
/// that holds links of its own ([LiveLinks], the direct route) is then given the packet only where a link to one of
/// their devices is open right now, by that link alone: nothing is dialled and nothing started for someone who is
/// away. Where it was not urgent that copy is not waited for; the other end takes the envelope once, whichever
/// copy comes first.
///
/// The same holds, for the same reason, where a route before it passed the packet on and no answer came in time
/// (their app is slow, not away: nothing is started or dialled for that; second review, S1); for something urgent
/// while a route that wakes a closed app comes after it (that one goes at once, not after a dial; S6); and for an
/// answer, which goes back on the link the thing it answers came by ([LiveLinks.sendOn]; S7).
///
/// **A route by name.** A route that carries only what is sent by its name ([CarrierTraits.named]: the account's own
/// room on the relay, lib/net/own_room.dart) is tried for nothing but a send whose `only` names it, and for an answer
/// to what came by it. The same envelope may go by it and among the routes at once, each a send of its own: neither
/// takes the other's answer, and what is sent again goes again by each ([_sendAgain]).
///
/// **Sealing.** Everything is sealed with the key the two installs share unless the sender says not to, and
/// nothing unsealed is taken from someone a key is held for (Matt: "everything should habe the option for
/// encryption"). With no key yet, only a greeting in the clear passes ([strangers]).
///
/// **Arriving.** A packet is put back together if it came in pieces, opened, told apart from copies that came
/// another way, answered, and passed on ([received]).
///
/// **Forward secrecy** (GMFB-26, lib/net/forward_secrecy.dart). With [fs] given, everything sealed carries this
/// device's prekey, and what goes to someone whose devices offered theirs is sealed under a one-off key for those
/// devices; to anyone else (a build from before, or someone not heard from in a week) it goes sealed the old way. A
/// route that carries only small packets (a data text) takes the old sealing, without the prekey. A packet sealed for
/// forward secrecy that this device can't open (sealed before its sender heard of it, or under a prekey it deleted)
/// is answered with this device's prekey (`fsk`), so the sender's next try (Friends sends again until answered)
/// reaches it.
///
/// **The ledger** (lib/net/ledger.dart, docs/OPEN_NETWORK.md section 3). Where [log] is given it is told what each
/// route took and what the route said of it, what came and by which route, what was answered, and what came that
/// could not be opened here ([SendLog]). What the ledger's comparing over a direct link finds is said back through
/// [held] (what is still held to send again), [sendOn] (by the link that asked, never another way) and [answeredBy] (an
/// answer that was lost).
class Switchboard {
  Switchboard({required this.me, required this.peers, List<Carrier> carriers = const [], List<String>? order, DateTime Function()? now, Timer Function(Duration after, void Function() then)? timer, this.fs, this.seen})
      : order = order ?? ['hub', 'p2p', 'lan', 'sms'],
        _now = now ?? DateTime.now,
        _timer = timer ?? Timer.new,
        _joiner = PartJoiner(now: now) {
    carriers.forEach(add);
  }

  /// What an answer is waited for by: `Timer.new`, or a test's clock.
  final Timer Function(Duration after, void Function() then) _timer;

  /// This device's forward secrecy; null where it has none (a build or a test without it): everything is sealed the
  /// old way then, as before.
  final ForwardSecrecy? fs;

  /// Which envelopes came before, kept across restarts (packages/uplink_crypto/lib/seen.dart; the audit of 2026-12-11,
  /// M2): what someone wrote, or did, is taken once however long ago its first copy came. Null, or not yet loaded:
  /// only the last two thousand names of this run are held ([_fresh]), as before.
  final SeenEnvelopes? seen;
  final DateTime Function() _now;

  /// What a device that couldn't open a forward-secret packet answers with: nothing but its prekey (Envelope.fs).
  static const fsAsk = 'fsk';

  /// When each peer was last answered so ([fsAsk]), so a burst of packets is answered once.
  final Map<String, DateTime> _fsAsked = {};

  /// A route whose packets are at most this long carries the old sealing, with no prekey: a data text holds 133 bytes.
  static const smallRoute = 512;

  /// What was sent sealed and has had no answer yet, by envelope id, for [unackedFor]: sent again, sealed anew, when the
  /// peer's device answers that it couldn't open something ([fsAsk]). Every kind, not only what Friends sends again
  /// itself: a call ringing, a group's words, a copy to this account's devices (GMFB-26 review, finding 1).
  final Map<String, _Unacked> _unacked = {};
  static const unackedFor = Duration(minutes: 5);
  static const mostUnacked = 200;

  /// What came, handled one after another ([add]).
  Future<void> _arrivals = Future.value();

  /// The most arrivals from one route of live links (the direct route) that wait to be handled at once; one that comes
  /// beyond is dropped and counted ([droppedArrivals]). What other people's devices send straight is never let hold
  /// the relay's arrivals up behind more than that (second review, S12).
  static const mostQueued = 128;
  final Map<String, int> _queued = {};
  int droppedArrivals = 0;

  /// Completes once everything that has come by any route so far has been handled: opened, answered, and handed to
  /// whoever listens ([received]). The account's own room keeps the time it was handed everything up to only then
  /// (lib/net/own_room.dart): a moment sooner, an app closed in that moment would never ask again for what it had not
  /// opened yet.
  Future<void> get handled => _arrivals;

  /// Holds what comes until [until] completes, as an open that takes long does: for a test of what waits meanwhile.
  @visibleForTesting
  void holdArrivals(Future<void> until) => _arrivals = _arrivals.then((_) => until);

  /// How many bytes this device has passed on to its own name in the current window ([passOnBytes] per [passOnWindow]):
  /// forged junk sealed for nobody can't be made to echo through the account (second review, A6).
  int _passedBytes = 0;
  DateTime? _passWindow;
  static const passOnBytes = 256 * 1024;
  static const passOnWindow = Duration(minutes: 10);

  /// How long a call rings (FriendCalls.ringFor): a ring older than this is not sent again (A7).
  static const ringFor = Duration(seconds: 35);

  /// How far an envelope's time may be from now and still count as fresh evidence of a device without forward secrecy
  /// (A2): a replayed old packet is not.
  static const freshFor = Duration(minutes: 5);

  /// This install's name.
  final String me;
  final PeerBook peers;

  /// Told what went and came ([SendLog]): the ledger the relay is checked by (lib/net/ledger.dart); none where null.
  SendLog? log;

  /// The routes' names in the order they are tried. A route not named comes after those that are.
  List<String> order;

  /// The routes the person has switched off.
  final Set<String> off = {};

  final Map<String, Carrier> _carriers = {};
  final Map<String, StreamSubscription<Arrived>> _subs = {};
  final PartJoiner _joiner;
  final _received = StreamController<Received>.broadcast();
  final _strangers = StreamController<({String from, Envelope envelope, String via, String? address})>.broadcast();
  final _acks = StreamController<String>.broadcast();

  /// The names of what has come already, oldest first ([_fresh]).
  final LinkedHashSet<String> _seen = LinkedHashSet();

  /// Envelopes sent and waiting for the other install's answer, by id.
  final Map<String, Completer<void>> _waiting = {};

  /// Told whenever a route is added, taken out, or changes state: Settings draws from it.
  final changed = ValueNotifier<int>(0);

  /// Which route last carried something to each person, and which brought something from them ([RouteUse]), by their
  /// install's name: what this switchboard saw, and what the app kept from the run before ([seedUsed]). Never told
  /// anyone; the app keeps it on the device, out of any backup (lib/net/routes_kept.dart). Only what was sealed for
  /// someone a key is held for (this account's own other devices among them, by its own name). No more than
  /// [mostUsed] people, the longest quiet let go first.
  Map<String, RouteUse> get used => UnmodifiableMapView(_used);
  final LinkedHashMap<String, RouteUse> _used = LinkedHashMap();
  static const mostUsed = 200;

  /// Goes up whenever [used] changes: Settings › Routes draws from it.
  final usedChanged = ValueNotifier<int>(0);

  /// Takes what was kept of [used] from the run before ([kept], the longest quiet first): each person's routes as they
  /// were, behind whatever this run has already seen of anyone, and never in place of it.
  void seedUsed(Map<String, RouteUse> kept) {
    if (kept.isEmpty) return;
    final now = Map.of(_used);
    _used.clear();
    for (final e in kept.entries) {
      if (!now.containsKey(e.key)) _used[e.key] = e.value;
    }
    for (final e in now.entries) {
      final was = kept[e.key];
      _used[e.key] = was == null ? e.value : RouteUse(sentBy: e.value.sentBy ?? was.sentBy, sentAt: e.value.sentBy != null ? e.value.sentAt : was.sentAt, cameBy: e.value.cameBy ?? was.cameBy, cameAt: e.value.cameBy != null ? e.value.cameAt : was.cameAt);
    }
    while (_used.length > mostUsed) {
      _used.remove(_used.keys.first);
    }
    usedChanged.value++;
  }

  /// Forgets which route anyone was on: signing out.
  void clearUsed() {
    if (_used.isEmpty) return;
    _used.clear();
    usedChanged.value++;
  }

  void _use(String peer, {String? sentBy, String? cameBy}) {
    final had = _used.remove(peer);
    final now = _now();
    _used[peer] = RouteUse(
      sentBy: sentBy ?? had?.sentBy,
      sentAt: sentBy != null ? now : had?.sentAt,
      cameBy: cameBy ?? had?.cameBy,
      cameAt: cameBy != null ? now : had?.cameAt,
    );
    while (_used.length > mostUsed) {
      _used.remove(_used.keys.first);
    }
    usedChanged.value++;
  }

  /// What came, from people a key is held for.
  Stream<Received> get received => _received.stream;

  /// What came in the clear from a name no key is held for, or from one that is by a route that vouches who sent it: a
  /// greeting, which the app decides what to do with.
  Stream<({String from, Envelope envelope, String via, String? address})> get strangers => _strangers.stream;

  /// The name of each thing sent as the other install says it has it, however late.
  Stream<String> get acked => _acks.stream;

  /// The routes, in the order they are tried: what Settings lists, switches off and counts. Not one that carries only
  /// what is sent by its name ([CarrierTraits.named]), which is none of the person's routes; [carrier] finds it.
  List<Carrier> get carriers => [
        for (final c in _inOrder)
          if (!c.traits.named) c,
      ];

  /// Every route held, in the order they are tried: those that carry only what is sent by their name too.
  List<Carrier> get _inOrder {
    final list = _carriers.values.toList();
    int at(Carrier c) {
      final i = order.indexOf(c.id);
      return i < 0 ? order.length : i;
    }

    list.sort((a, b) => at(a).compareTo(at(b)));
    return list;
  }

  Carrier? carrier(String id) => _carriers[id];

  /// Puts a route in, in place of any of the same name.
  void add(Carrier c) {
    remove(c.id);
    _carriers[c.id] = c;
    // One at a time, in the order they came (second review, A7): a ring, its cancel, an edit, never reordered by one
    // taking longer to open than the next. From a route of live links, no more than [mostQueued] wait at once.
    final bounded = c is LiveLinks;
    _subs[c.id] = c.arrived.listen((a) {
      if (bounded) {
        final waiting = _queued[c.id] ?? 0;
        if (waiting >= mostQueued) {
          droppedArrivals++;
          return;
        }
        _queued[c.id] = waiting + 1;
      }
      _arrivals = _arrivals.then((_) async {
        try {
          await _arrived(a);
        } finally {
          if (bounded) _queued[c.id] = (_queued[c.id] ?? 1) - 1;
        }
      }).catchError((_) {});
    });
    c.state.addListener(_bump);
    _bump();
  }

  /// Takes a route out. It is not stopped: whoever made it does that.
  void remove(String id) {
    final had = _carriers.remove(id);
    if (had == null) return;
    _subs.remove(id)?.cancel();
    had.state.removeListener(_bump);
    _bump();
  }

  void _bump() => changed.value++;

  /// Starts every route not switched off; none is waited for.
  Future<void> start() async {
    for (final c in carriers) {
      if (!off.contains(c.id)) unawaited(c.start().catchError((_) {}));
    }
  }

  Future<void> stop() async {
    for (final c in _carriers.values) {
      await c.stop().catchError((_) {});
    }
  }

  /// Switches a route on or off, starting or stopping it.
  Future<void> setOn(String id, bool on) async {
    final c = _carriers[id];
    if (on) {
      off.remove(id);
      await c?.start().catchError((_) {});
    } else {
      off.add(id);
      await c?.stop().catchError((_) {});
    }
    _bump();
  }

  /// The routes [packet] could go to [peer] by now, in order. One that carries only what is sent by its name
  /// ([CarrierTraits.named]) is among them where [only] names it, and never otherwise.
  List<Carrier> routes(Peer peer, {int size = 0, bool metered = false, Set<String>? only}) => [
        for (final c in _inOrder)
          if (!off.contains(c.id) &&
              (only == null ? !c.traits.named : only.contains(c.id)) &&
              c.state.value == CarrierState.up &&
              (metered || !c.traits.metered) &&
              c.reaches(peer) &&
              _fits(c, size))
            c,
      ];

  /// The most a route that takes big packets carries whole: what a post-quantum packet must fit.
  int get _bigRoom => _carriers.values.fold(0, (most, c) => c.traits.maxPacket > smallRoute && c.traits.maxPacket > most ? c.traits.maxPacket : most);

  /// Whether a packet of [size] bytes can go by [c], whole or in pieces.
  static bool _fits(Carrier c, int size) => size <= c.traits.maxPacket || (c.traits.maxParts > 1 && size - Packet.head <= (c.traits.maxPacket - Packet.partHead) * c.traits.maxParts);

  /// Sends [envelope] to [peer] by the first route that will take it.
  ///
  /// [metered] lets it go by a route that may cost money. [urgent] tries the routes after one that only kept it.
  /// [sealed] false sends it in the clear (a greeting to someone no key is held for). [only] keeps it to those
  /// routes. [answering] is what this answers: it goes by the route that came by, and on a route of live links by the
  /// link it came on. [linksOnly]: a route of live links carries it only by a link open now, as after a route that kept
  /// it: nothing is dialled or started for it.
  Future<Delivery> send(Peer peer, Envelope envelope, {bool metered = false, bool urgent = false, bool sealed = true, Set<String>? only, Arrived? answering, bool linksOnly = false}) async {
    if (answering != null) only = {answering.carrier};
    // An identity that started over with new keys (lib/net/moves.dart) is no one now: whoever still holds its key is
    // likely the one who copied it (docs/COMPROMISE_RECOVERY.md, section 5).
    if (Moves.instance.retired(peer.id)) return Delivery(envelope.id, tried: const ['they started over with new keys']);
    // And this device's own identity, moved from another device: it sends nothing until it signs in again with the new
    // words (section 7), since its key is one the copier holds too.
    if (Moves.instance.retired(me)) return Delivery(envelope.id, tried: const ['this account started over with new keys on another device']);
    final key = peer.key;
    if (sealed && key == null) return Delivery(envelope.id, tried: const ['no key is held for them, and it was to be sealed']);
    // The packet for routes that carry big ones: with this device's prekey, and sealed for forward secrecy where the
    // other end's devices have offered theirs. The one for small routes: sealed the old way, nothing added.
    Uint8List? big, small, oldCopy;
    var newer = false;
    if (sealed && envelope.ack) _remember(peer, envelope, metered: metered, only: only);
    final fs = sealed ? this.fs : null;
    if (fs != null && fs.loaded) {
      if (fs.due) {
        try {
          await fs.refresh();
        } catch (_) {}
      }
      // What is offered them: the prekey, and for post-quantum what goes with it there (ForwardSecrecy.bundleFor).
      final bundle = fs.bundleFor(peer.id, me: me);
      final clear = (bundle == null ? envelope : envelope.withFs(bundle.toJson())).encode();
      final targets = fs.targets(peer.id);
      // The old way: an answer or an ask carries nothing to keep secret; and where one of their devices can't open
      // forward-secret packets (a build from before, or one gone quiet), everything goes so that it can.
      final old = envelope.kind == 'ack' || envelope.kind == fsAsk || targets.isEmpty;
      // Post-quantum where it is used with them and every device sealed for has offered its ML-KEM key, and the packet,
      // 1,088 bytes a device bigger, still fits the largest route that takes big packets (docs/POST_QUANTUM.md).
      final pq = !old && fs.pqReady(peer.id, targets, me: me) && Packet.head + ForwardSecrecy.pqSize(targets.length, clear.length) <= _bigRoom;
      // Their devices all read what the audit of 2026-12-11 added: what goes sealed the old way goes under the key of
      // its own direction (M1), and a post-quantum packet bound to the keys it was sealed to (L5).
      newer = peer.id != me && fs.readsNew(peer.id);
      big = old
          ? _oldSealed(key!, clear, peer.id, newer, envelope.id)
          : Packet.wrap(from: me, sealed: true, fs: true, payload: await ForwardSecrecy.sealAway(from: me, to: peer.id, pairKey: key!, clear: clear, targets: targets, pq: pq, bound: pq && newer));
      // A device of theirs that can't do forward secrecy now: an old-sealed copy besides, for it (third review, item
      // 3). Their other devices take the forward-secret one; the envelope's id drops whichever comes second.
      if (!old && fs.needsOld(peer.id)) oldCopy = _oldSealed(key, clear, peer.id, false, envelope.id);
    }
    Uint8List packetFor(Carrier c) {
      if (big != null && c.traits.maxPacket > smallRoute) return big;
      final clear = envelope.encode();
      return small ??= sealed ? _oldSealed(key!, clear, peer.id, newer, envelope.id) : Packet.wrap(from: me, sealed: false, payload: clear);
    }

    final tried = <String>[];
    Delivery? kept;
    // The answer this send waits for is let go of as it ends, by this send alone. One that waits for none (by a route
    // that brings no answer in moments) leaves another's be: the same envelope goes by the account's own room while it
    // goes by the relay (lib/net/own_room.dart), and that send, over at once, would take the relay's answer from the
    // send still waiting for it, which would wait its time out and try the routes after.
    var waits = false;
    void over() {
      if (waits) _waiting.remove(envelope.id);
    }

    final candidates = [
      for (final c in routes(peer, metered: metered, only: only))
        if (_fits(c, packetFor(c).length)) c,
    ];
    if (candidates.isEmpty) tried.add('no route reaches them now');
    // The old-sealed copy goes first by the first route that takes big packets, unanswered.
    final copy = oldCopy;
    if (copy != null) {
      final c = candidates.where((c) => c.traits.maxPacket > smallRoute).firstOrNull;
      final pieces = c == null ? null : Packet.split(copy, c.traits.maxPacket, maxParts: c.traits.maxParts);
      if (c != null && pieces != null) {
        try {
          for (final p in pieces) {
            await c.send(peer, p);
          }
        } catch (_) {}
      }
    }
    // A route before this one only kept it (they are away from that route), or passed it on and no answer came.
    var away = false, unanswered = false;
    for (final (i, c) in candidates.indexed) {
      // Then a route of live links carries it only by a link that is open now, and is passed over where none is:
      // nothing is dialled or started for someone who is away, or whose app is slow to answer. So too for something
      // urgent while a route that wakes a closed app comes after (it is not kept waiting on a dial), and for an answer.
      final live = c is LiveLinks ? c as LiveLinks : null;
      final links = live != null && (linksOnly || away || unanswered || answering != null || (urgent && candidates.skip(i + 1).any((l) => l.traits.wakes))) ? live : null;
      if (links != null && answering == null && !links.linked(peer)) continue;
      final packet = packetFor(c);
      final pieces = Packet.split(packet, c.traits.maxPacket, maxParts: c.traits.maxParts);
      if (pieces == null) {
        tried.add('${c.id}: too long');
        continue;
      }
      // Only something sealed is answered: an answer goes sealed with the key held for whoever sent it, and the other
      // end takes nothing in the clear but a greeting, which it never answers ([_arrived]). A friend request, or a
      // move passed on, asks an answer all the same (an envelope does unless told not to), and waited [ackWait] for
      // one that never comes: Buddies.add took four seconds to return (found with the live suite, 2026-12-11; Matt:
      // "start on … anything else you found"). What the route itself says of it (handed, kept, passed to another
      // relay or refused) is what tells, and comes with the route's own answer.
      final wait = sealed && envelope.ack && c.traits.live ? (_waiting[envelope.id] ??= Completer<void>()) : null;
      if (wait != null) waits = true;
      final Handed handed;
      try {
        var all = Handed.passed;
        for (final piece in pieces) {
          final Future<Handed> handing = links == null
              ? (c is QuietSender && envelope.nobodyWrote ? (c as QuietSender).sendQuiet(peer, piece) : c.send(peer, piece))
              : answering != null
                  ? links.sendOn(peer, answering.line, piece)
                  : links.sendLinked(peer, piece);
          if (await handing == Handed.held) all = Handed.held;
        }
        handed = all;
      } catch (e) {
        tried.add('${c.id}: $e');
        continue;
      }
      tried.add(c.id);
      if (sealed) {
        // (Which route each person is on is of the person's routes: not one that carries only what is sent by its name.)
        if (!c.traits.named) _use(peer.id, sentBy: c.id);
        _logged(() => log?.sent(peer, envelope, via: c.id, handed: handed));
      }
      if (handed == Handed.held) {
        away = true;
        // Kept for them, and not urgent: that is enough, but where a link to one of their devices is open right now
        // it goes by that too, without waiting for it.
        if (!urgent) {
          final also = _byOpenLink(peer, candidates.skip(i + 1), packetFor);
          if (also != null) tried.add(also);
        }
        kept ??= Delivery(envelope.id, via: c.id, handed: handed, tried: List.of(tried));
        if (urgent) continue;
        over();
        return kept;
      }
      if (wait == null) {
        over();
        return Delivery(envelope.id, via: c.id, handed: handed, tried: tried);
      }
      if (await _answered(wait.future, c.traits.ackWait)) {
        over();
        return Delivery(envelope.id, via: c.id, handed: handed, acked: true, tried: tried);
      }
      unanswered = true;
      kept ??= Delivery(envelope.id, via: c.id, handed: handed, tried: List.of(tried));
    }
    over();
    return kept == null ? Delivery(envelope.id, tried: tried) : Delivery(envelope.id, via: kept.via, handed: kept.handed, tried: tried);
  }

  /// Sends [envelope] to [peer] by every route that would take it now and costs nothing, each on its own (the same
  /// envelope, so the other end takes it once): what must reach them though one route may be the one at fault, the
  /// name watch's word that the relay gave their username to another account (lib/net/name_watch.dart). A route of live
  /// links (the direct route) only by a link open now: nothing is dialled or started for it (the review, D8). What
  /// became of it by each.
  Future<List<Delivery>> sendEveryWay(Peer peer, Envelope envelope) async {
    final out = <Delivery>[];
    for (final c in routes(peer)) {
      if (c.traits.maxPacket <= smallRoute) continue;
      if (c is LiveLinks && !(c as LiveLinks).linked(peer)) continue;
      try {
        out.add(await send(peer, envelope, only: {c.id}, linksOnly: true));
      } catch (_) {}
    }
    return out;
  }

  /// Tells the ledger something; whatever goes wrong there stays there.
  static void _logged(void Function() tell) {
    try {
      tell();
    } catch (_) {}
  }

  /// Sends [envelope] to [peer] on [line], a link of the route [via] (one [Received.arrived] came on): by that link
  /// while it is open, else by another open to them, and never by a dial or another route. What the ledger's comparing
  /// says, and what it sends again, goes so (lib/net/ledger.dart).
  Future<Delivery> sendOn(Peer peer, Envelope envelope, {required String via, required Object? line}) => send(peer, envelope, answering: Arrived(via, Uint8List(0), line: line));

  /// What went to [peerId] as [id] and has had no answer, as this switchboard still holds it (for [unackedFor]): to be
  /// sent again where the other end says it never came. Not a call that has stopped ringing or been called off.
  Envelope? held(String peerId, String id) {
    final u = _unacked[id];
    if (u == null || u.peer.id != peerId || _now().difference(u.at) > unackedFor) return null;
    final e = u.envelope;
    bool isCall(Envelope x, String t) => x.kind == 'voice' && x.body['t'] == t;
    if (isCall(e, 'call')) {
      final ringing = _now().millisecondsSinceEpoch - e.at <= ringFor.inMilliseconds;
      final cancelled = _unacked.values.any((o) => o.peer.id == peerId && isCall(o.envelope, 'cancel') && o.envelope.body['i'] == e.body['i']);
      if (!ringing || cancelled) return null;
    }
    return e;
  }

  /// [peerId]'s device says it has what went as [id], though its answer never came here (the ledger's comparing,
  /// lib/net/ledger.dart): taken as that answer, so nothing waits for it or sends it again.
  void answeredBy(String peerId, String id) {
    final u = _unacked[id];
    if (u != null && u.peer.id != peerId) return;
    _unacked.remove(id);
    _waiting.remove(id)?.complete();
    _acks.add(id);
  }

  /// Lets go of everything kept to send [peerId] again: they are no one to this device now (the account's own other
  /// devices, once this one is out of the account), and what was kept holds the key it was to be sealed with.
  void letGoOf(String peerId) {
    for (final id in [for (final u in _unacked.values) if (u.peer.id == peerId) u.envelope.id]) {
      _unacked.remove(id);
      _waiting.remove(id)?.complete();
    }
  }

  /// Whether [answer] comes within [within], by [_timer].
  Future<bool> _answered(Future<void> answer, Duration within) {
    final done = Completer<bool>();
    final wait = _timer(within, () {
      if (!done.isCompleted) done.complete(false);
    });
    answer.then((_) {
      wait.cancel();
      if (!done.isCompleted) done.complete(true);
    });
    return done.future;
  }

  /// Gives [peer]'s packet to the first of the routes in [later] that holds a link to one of their devices open right
  /// now ([LiveLinks]), by that link alone and without waiting for it. The route's name, where one was given it.
  String? _byOpenLink(Peer peer, Iterable<Carrier> later, Uint8List Function(Carrier) packetFor) {
    for (final c in later) {
      final links = c is LiveLinks ? c as LiveLinks : null;
      if (links == null || !links.linked(peer)) continue;
      final pieces = Packet.split(packetFor(c), c.traits.maxPacket, maxParts: c.traits.maxParts);
      if (pieces == null) continue;
      unawaited(() async {
        for (final piece in pieces) {
          await links.sendLinked(peer, piece);
        }
      }().catchError((_) {}));
      return c.id;
    }
    return null;
  }

  /// Keeps [envelope] to [peer] until it is answered, for [unackedFor].
  ///
  /// With [only] naming nothing but routes that carry only what is sent by their name ([CarrierTraits.named]), this is
  /// one more way the envelope went, kept beside the way it went among the routes and not in its place: sent again, it
  /// goes again by each. Kept as the later send alone, a copy that went by the relay and by the account's own room
  /// would go again by only one of them, and the device that asked for it by the other would never have it.
  void _remember(Peer peer, Envelope envelope, {required bool metered, Set<String>? only}) {
    final now = _now();
    _unacked.removeWhere((_, u) => now.difference(u.at) > unackedFor);
    final had = _unacked[envelope.id];
    final byName = only != null && only.isNotEmpty && only.every((id) => _carriers[id]?.traits.named ?? false);
    _unacked[envelope.id] = byName
        ? _Unacked(peer, envelope, had?.at ?? now, metered: had?.metered ?? metered, only: had?.only, amongRoutes: had?.amongRoutes ?? false, byName: {...?had?.byName, ...only})
        : _Unacked(peer, envelope, had?.at ?? now, metered: metered, only: only, amongRoutes: true, byName: had?.byName ?? const {});
    while (_unacked.length > mostUnacked) {
      _unacked.remove(_unacked.keys.first);
    }
  }

  /// Sends again, sealed anew, what [peer] has not answered: one of their devices has just said its prekey.
  void _sendAgain(Peer peer) {
    final now = _now();
    final list = _unacked.values.where((u) => u.peer.id == peer.id && now.difference(u.at) <= unackedFor).toList();
    bool isCall(Envelope e, String t) => e.kind == 'voice' && e.body['t'] == t;
    final cancelled = {for (final u in list) if (isCall(u.envelope, 'cancel')) u.envelope.body['i']};
    for (final u in list) {
      // A ring that has stopped ringing, or been called off, is not sent again (A7).
      if (isCall(u.envelope, 'call') && (now.millisecondsSinceEpoch - u.envelope.at > ringFor.inMilliseconds || cancelled.contains(u.envelope.body['i']))) {
        _unacked.remove(u.envelope.id);
        continue;
      }
      // By the routes, as it went; and by each route it went by name, a send of its own.
      if (u.amongRoutes) unawaited(send(peer, u.envelope, metered: u.metered, only: u.only).catchError((_) => Delivery(u.envelope.id)));
      for (final id in u.byName) {
        unawaited(send(peer, u.envelope, only: {id}).catchError((_) => Delivery(u.envelope.id)));
      }
    }
  }

  /// What is waiting for an answer, for a test.
  @visibleForTesting
  int get unanswered => _unacked.length;

  /// Passes a forward-secret packet this device couldn't open on to its own name, still sealed: another device of
  /// this account may hold a prekey it was sealed for, and the relay hands it to them, or keeps it for the first to
  /// come (GMFB-26 review, finding 1). Once per packet.
  ///
  /// Only where its header names a sibling device this one knows of, never one passed on already (flag 8, from this
  /// account), each once even across restarts, and no more than [passOnBytes] a window (second review, A6).
  ///
  /// Third review, item 2: whenever its header names any device other than this one (the hub's stamp must match its
  /// sender, so nobody else's junk gets this far), also from a device whose forward secrecy hasn't loaded, under the
  /// byte cap. One that comes back to the device that passed it on (it was the only one online, and the relay handed
  /// it back) is put back on the account's name, at most [ForwardSecrecy.mostPassTries] times in all.
  ///
  /// Never what came by a route that carries only what is sent by its name ([CarrierTraits.named]): the account's own
  /// room has handed it to every device there already, and keeps it for those away.
  void _passOn(Packet whole, String via) {
    final fs = this.fs;
    if (fs == null) return;
    if (_carriers[via]?.traits.named ?? false) return;
    if (!ForwardSecrecy.devicesIn(whole.payload).any((d) => d != fs.device)) return;
    final tag = NetCrypto.hex(NetCrypto.sha256(whole.payload).sublist(0, 8));
    // Passed on already, by another device of this account, or by this one and come back to it.
    if (whole.passed && !fs.passAgain(tag)) return;
    final now = _now();
    if (_passWindow == null || now.difference(_passWindow!) > passOnWindow) {
      _passWindow = now;
      _passedBytes = 0;
    }
    if (_passedBytes + whole.payload.length > passOnBytes) return;
    // Passed on already by this device, or being passed on now: once.
    if (!whole.passed && (fs.wasPassed(tag) || _passing.contains(tag))) return;
    final packet = Packet.wrap(from: whole.from, sealed: true, fs: true, passed: true, payload: whole.payload);
    final self = Peer(id: me);
    // By the relay first, which keeps it for a sibling that is away; else by the route it came by. Marked passed on only
    // once a route has taken it: the direct route with no sibling linked can't, and the relay's own copy must then still
    // be passed on when it comes (second review, S4).
    final routes = [_carriers['hub'], if (via != 'hub') _carriers[via]].whereType<Carrier>().where((c) => c.state.value == CarrierState.up && c.traits.maxPacket > smallRoute && c.reaches(self)).toList();
    if (routes.isEmpty) return;
    _passedBytes += whole.payload.length;
    _passing.add(tag);
    unawaited(() async {
      try {
        for (final c in routes) {
          final pieces = Packet.split(packet, c.traits.maxPacket, maxParts: c.traits.maxParts);
          if (pieces == null) continue;
          try {
            for (final p in pieces) {
              await c.send(self, p);
            }
          } catch (_) {
            continue;
          }
          if (!whole.passed) fs.markPassed(tag);
          return;
        }
      } finally {
        _passing.remove(tag);
      }
    }());
  }

  /// The packets being passed on now, by tag ([_passOn]).
  final Set<String> _passing = {};

  /// [clear] sealed the old way for [to]: under the key of its own direction where [directed] (their devices all said
  /// they read it), else under the pair's key as ever, which a build from before, a bot or the browser's extension reads.
  ///
  /// What goes under the pair's key reads the same from either end, so [id], its envelope's, is remembered as this
  /// device's own ([_sealedBothWays]).
  Uint8List _oldSealed(List<int> key, List<int> clear, String to, bool directed, String id) {
    if (directed) return Packet.wrap(from: me, sealed: true, directed: true, payload: NetCrypto.sealFrom(key, clear, from: me, to: to));
    _sealedBothWays(to, id);
    return Packet.wrap(from: me, sealed: true, payload: NetCrypto.seal(key, clear));
  }

  /// The envelopes this run sealed for someone under the pair's key, by their name and its id; the last two thousand.
  /// [seen] keeps them across restarts.
  final LinkedHashSet<String> _mine = LinkedHashSet();

  /// Remembers that the envelope [id] was sealed for [to] under the pair's key, which opens the same whoever it is said
  /// to be from: whoever carried it can hand it back under [to]'s name, and it is then known for this device's own and
  /// not taken as theirs ([_ownComeBack]). The directed seal ended that between two updated apps, but not for what
  /// goes before the two have heard each other's prekeys (the first words to every new friend), nor for the copies
  /// still sent to a friend's old build (second audit, 2026-12-12, M1). Nothing changes in what is sent.
  void _sealedBothWays(String to, String id) {
    if (to == me) return;
    final name = '$to:$id';
    if (_mine.add(name) && _mine.length > 2000) _mine.remove(_mine.first);
    seen?.note('mine:$name');
  }

  /// Whether the envelope [id], come under [from]'s name and the pair's key, is one this device sealed for them.
  bool _ownComeBack(String from, String id) => _mine.contains('$from:$id') || (seen?.had('mine:$from:$id') ?? false);

  /// The packet [part] is or completes. Of the ways its parts could be joined ([PartJoiner.join]: more than one only
  /// where two different pieces claimed one place, one of them forged), the one that opens; the first where none does,
  /// to be dropped or passed on as it was.
  ///
  /// The joiner lets go of the pieces only once a joining opened: where none did, a forged piece may have filled the
  /// last place, and the real one, still to come, is joined with what is kept (second audit, 2026-12-12, L7).
  Packet? _whole(Packet part) {
    final wholes = _joiner.join(part);
    if (wholes.isEmpty || !part.isPart) return wholes.firstOrNull;
    final key = peers.byId(part.from)?.key;
    // Nothing here can say which joining is the real one: in the clear, no key held, or forward secrecy not loaded.
    if (!part.sealed || key == null || (part.fs && !(fs?.loaded ?? false))) {
      _joiner.opened(part);
      return wholes.first;
    }
    for (final w in wholes) {
      final opens = w.fs
          ? fs!.wouldOpen(from: w.from, to: me, pairKey: key, payload: w.payload)
          : (w.directed ? NetCrypto.openFrom(key, w.payload, from: w.from, to: me) : NetCrypto.open(key, w.payload)) != null;
      if (opens) {
        _joiner.opened(part);
        return w;
      }
    }
    return wholes.first;
  }

  /// What a route brought: parsed, held to whom the route vouches sent it, joined where it came in parts, opened, and
  /// handed to whoever listens.
  Future<void> _arrived(Arrived a) async {
    final parsed = Packet.parse(a.bytes);
    // From this install's own name: only another device of the same account (a copy, GMFB-21), sealed with the
    // account's key; anything else from it is this install's own come back.
    if (parsed == null || (parsed.from == me && peers.byId(me)?.key == null)) return;
    // Who the route vouches sent it (the hub's stamp): the packet's own name, or this account's for one passed on.
    final vouched = a.from;
    if (vouched != null && vouched != (parsed.passed ? me : parsed.from)) return;
    final whole = _whole(parsed);
    if (whole == null) return;
    final peer = peers.byId(whole.from);
    final Uint8List? clear;
    var replay = false;
    if (whole.sealed) {
      if (peer?.key == null) return;
      if (whole.fs) {
        final fs = this.fs;
        if (fs == null || !fs.loaded) {
          // Not answered; passed on to a sibling that may open it, and asked for again with `nofs` and this device's
          // name: the sender sends this device an old-sealed copy until it offers a prekey (third review, item 3).
          _askForKeys(peer!, a);
          _passOn(whole, a.carrier);
          _logged(() => log?.unopened(peer, via: a.carrier));
          return;
        }
        final o = await fs.openAway(from: whole.from, to: me, pairKey: peer!.key!, payload: whole.payload);
        switch (o.result) {
          case FsResult.opened:
            break;
          case FsResult.replay:
            replay = true;
          case FsResult.notForThisDevice || FsResult.noPrekey:
            _askForKeys(peer, a);
            _passOn(whole, a.carrier);
            _logged(() => log?.unopened(peer, via: a.carrier));
            return;
          case FsResult.bad:
            return;
        }
        clear = o.clear;
      } else {
        // Under the key of its own direction where it says so: this install's own, handed back as theirs, does not open.
        clear = whole.directed ? NetCrypto.openFrom(peer!.key!, whole.payload, from: whole.from, to: me) : NetCrypto.open(peer!.key!, whole.payload);
      }
    } else {
      clear = whole.payload;
    }
    if (clear == null) return;
    final envelope = Envelope.decode(clear);
    if (envelope == null) return;
    // Not before the list of envelopes seen is read: until it is, one that came before, or this device's own handed
    // back, can't be known for it. The app starts reading it as it starts and doesn't wait (lib/net/net.dart), so what
    // comes in that moment waits here (found in the check of the second audit's fixes, 2026-12-12).
    final list = this.seen;
    if (whole.sealed && list != null && !list.loaded) await list.load();
    // Closed while it waited, for the list or for forward secrecy to open it: there is no one to hand it to.
    if (_received.isClosed) return;
    // Under the pair's key, which reads the same from either end, and one this device sealed for them: its own, handed
    // back under their name by whoever carried it. Not theirs, so nothing of it is taken, answered or learnt from.
    if (whole.sealed && !whole.fs && !whole.directed && whole.from != me && _ownComeBack(whole.from, envelope.id)) return;
    // A prekey offered by one of their devices, in what only they could have sealed.
    if (whole.sealed && envelope.fs != null) fs?.heard(peer!.id, envelope.fs);
    // Sealed the old way with none, by a route that carries them: they have a device without forward secrecy, which
    // what goes to them must reach. Taken only from an envelope that is new and of now (A2), so a replayed one can't
    // turn forward secrecy off.
    void maybeOld() {
      // Nor from a packet under the key of its direction: only a build that does forward secrecy seals so.
      if (!whole.sealed || whole.fs || whole.directed || envelope.fs != null || (_carriers[a.carrier]?.traits.maxPacket ?? 0) <= smallRoute) return;
      if ((_now().millisecondsSinceEpoch - envelope.at).abs() > freshFor.inMilliseconds) return;
      if (!(fs?.loaded ?? false)) return;
      // A device that said which it is ('nofs' in an ask), or one that can't (a build from before).
      final d = envelope.kind == fsAsk && envelope.body['nofs'] == 1 && envelope.body['d'] is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(envelope.body['d'] as String) ? envelope.body['d'] as String : '';
      fs!.sawOld(peer!.id, device: d);
    }

    if (peer == null || peer.key == null) {
      // Nothing is taken on trust from a name no key is held for, but a greeting, which the app looks at.
      if (envelope.kind == 'hello' && _fresh('${whole.from}:${envelope.id}')) _strangers.add((from: whole.from, envelope: envelope, via: a.carrier, address: a.address));
      return;
    }
    // From someone a key is held for, only what was sealed with it: anything else could be anyone's. But a greeting the
    // route vouches they sent (the hub's stamp), which the app checks as it checks a stranger's (Buddies._greeting): a
    // key is held for someone asked, so their own request, crossing this one, came to nothing, and two who asked each
    // other at once stayed asked for good; as did a friend's asking again for a yes that was lost (found on Uplink's
    // own relays, 2026-12-11).
    if (!whole.sealed) {
      if (envelope.kind == 'hello' && a.from == whole.from && whole.from != me && _fresh('${whole.from}:${envelope.id}')) _strangers.add((from: whole.from, envelope: envelope, via: a.carrier, address: a.address));
      return;
    }
    if (!(_carriers[a.carrier]?.traits.named ?? false)) _use(peer.id, cameBy: a.carrier);
    // Only a prekey, taken above: what they have not answered goes again, sealed for it too.
    if (envelope.kind == fsAsk) {
      if (_fresh('${peer.id}:${envelope.id}')) maybeOld();
      _sendAgain(peer);
      return;
    }
    if (envelope.kind == 'ack') {
      final id = envelope.body['i'];
      if (id is String) {
        _unacked.remove(id);
        _waiting.remove(id)?.complete();
        _acks.add(id);
        _logged(() => log?.answered(peer, id));
      }
      return;
    }
    // From an identity that started over with new keys: dropped unanswered, whatever it looks like, but for a move
    // statement passed on (lib/friends/buddies.dart, Buddies.movedKind), which checks itself.
    if (Moves.instance.retired(peer.id) && envelope.kind != 'moved') return;
    final seen = this.seen;
    // Sealed the old way, a packet opens for ever, so its envelope is held to its date (M2): one dated outside it is
    // dropped, and before it is answered, so its sender is not told that what was dropped arrived (second audit,
    // 2026-12-12, N1). What nobody wrote is held to it too where it came under the pair's key, which reads the same
    // from either end: this device's own, from longer ago than it remembers sealing it, is not taken as theirs (M1).
    if (!whole.fs && seen != null && seen.loaded && (!envelope.nobodyWrote || !whole.directed) && seen.dated(envelope.at) != null) return;
    // Answered every time it comes, since the first answer may be the thing that was lost; passed on once.
    if (envelope.ack) {
      unawaited(send(peer, Envelope(kind: 'ack', body: {'i': envelope.id}, ack: false), answering: a).catchError((_) => Delivery(envelope.id)));
    }
    // Opened before (ForwardSecrecy remembers it across restarts): answered, not passed on again.
    if (replay) return;
    if (!_fresh('${peer.id}:${envelope.id}')) return;
    // And not come before in the last forty days, whatever was closed or forgotten since (M2). What nobody wrote
    // (typing, a receipt, a profile) is not kept: it says nothing twice that it didn't say once. A packet sealed the old
    // way opens for ever, so its envelope is held to its date besides (above); a forward-secret one's prekey is its limit.
    if (seen != null && seen.loaded && !envelope.nobodyWrote && seen.take('${peer.id}:${envelope.id}', envelope.at, aged: !whole.fs) != Seen.fresh) return;
    maybeOld();
    _logged(() => log?.came(peer, envelope, via: a.carrier));
    _received.add(Received(peer, envelope, a.carrier, arrived: a));
  }

  /// Answers [peer] with this device's prekey, at most every ten minutes: they sealed something this device can't open.
  ///
  /// Where this device's forward secrecy isn't loaded it asks all the same, with no prekey: sealed the old way and new,
  /// it tells them to seal the old way, and what they sent is sent again so (A6).
  void _askForKeys(Peer peer, Arrived a) {
    final now = _now();
    final last = _fsAsked[peer.id];
    if (last != null && now.difference(last) < const Duration(minutes: 10)) return;
    _fsAsked[peer.id] = now;
    final f = fs;
    final body = f != null && !f.loaded ? {'d': f.device, 'nofs': 1} : const <String, dynamic>{};
    unawaited(send(peer, Envelope(kind: fsAsk, body: body, ack: false), answering: a).catchError((_) => const Delivery('')));
  }

  /// Whether this name has not been seen before; the last two thousand are remembered.
  bool _fresh(String name) {
    if (!_seen.add(name)) return false;
    if (_seen.length > 2000) _seen.remove(_seen.first);
    return true;
  }

  Future<void> dispose() async {
    for (final s in _subs.values) {
      await s.cancel();
    }
    for (final c in _carriers.values) {
      c.state.removeListener(_bump);
    }
    await _received.close();
    await _strangers.close();
    await _acks.close();
    changed.dispose();
  }
}

/// Something sent and not answered yet ([Switchboard._unacked]).
class _Unacked {
  _Unacked(this.peer, this.envelope, this.at, {required this.metered, this.only, this.amongRoutes = true, this.byName = const {}});
  final Peer peer;
  final Envelope envelope;
  final DateTime at;
  final bool metered;
  final Set<String>? only;

  /// Whether it went among the routes ([only] and [metered] are that send's), and the routes it went by name besides
  /// ([CarrierTraits.named]), each a send of its own ([Switchboard._remember]).
  final bool amongRoutes;
  final Set<String> byName;
}
