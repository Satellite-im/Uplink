import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'carrier.dart';
import 'crypto.dart';
import 'hub_carrier.dart';
import 'official_relays.dart' show roomsKeptAt;
import 'packet.dart';
import 'switchboard.dart';

/// The account's own room on the relay: where its devices reach each other when they are not on the same relay (Matt,
/// 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing and
/// the sidebar of chats don't match up 1 to 1").
///
/// What an account sends its own name (the copy of each message, the read marks, the catching up) is handed to its
/// devices connected to that relay, or kept there for the first of them to sign in; a relay never passes it to another
/// relay (relay/lib/hub.dart). Since 0.13.26 each device moves to the relay nearest to it, so a phone and its computer
/// are seldom on the same one, and each device's copies sat in a mailbox the other never opens. A room is not a
/// relay's own: Uplink's relays all keep theirs in one place (the rooms' relay, relay/lib/federation.dart), a room
/// keeps what is marked to be kept for a month, and whoever joins is handed what it kept since a time they name. So
/// the account's devices meet in a room made from the key they share, and nobody who lacks that key can find it.
///
/// **Its two routes.** [kept] (`own`) puts a packet in the room, kept there, and says so once whoever keeps the rooms
/// has answered after it; [live] (`own-live`) puts it there for whoever is in the room now and keeps nothing. Both
/// carry only what is sent by their name ([CarrierTraits.named]) and reach nobody but the account itself. What comes
/// from the room comes by [live], with the name of the device that sent it ([Arrived.device]), and is opened, answered
/// and told apart from its copies as what the relay hands the account's own name is (lib/net/switchboard.dart).
///
/// **A frame** is `[1][n][the sending device's name, n bytes][a packet as the routes carry them]`. A device is handed
/// its own kept frames when it joins, as anyone joining is, and knows them by the name. Only frames the relay stamps
/// as sent by this account are taken: holding the room's name is not enough to be heard in it.
///
/// **From when.** Each join asks for what the room kept after the relay's time of the last join that was handed
/// everything ([HubCarrier.join]'s `settled`), kept for where the rooms are; a device that has none asks for the
/// month the room keeps. What comes twice is taken once, by its envelope's name.
///
/// **The other devices.** A device hears of the others by their frames ([heard], [siblings], [firstHeard]).
/// [sendToOwn] keeps a copy in the room only for an account that has others, and a device says it is here
/// ([helloKind]) so that the others know.
class OwnRoom {
  /// [key] is the key the account's devices share (Me.mineKey); [device] this device's name among them, the one it
  /// says to the relay ([HubCarrier.device]) where none is given. [read] and [write] keep a little with the app's
  /// choices (Net.recall, Net.remember): the time to ask from, and the devices heard. [handled] completes once
  /// everything that has come so far has been handled ([Switchboard.handled]): the time to ask from is kept only then.
  OwnRoom({required this.hub, required Uint8List key, String? device, String Function(String key)? read, void Function(String key, String value)? write, Future<void> Function()? handled, DateTime Function()? now})
      : device = device ?? HubCarrier.device,
        _key = Uint8List.fromList(key),
        _read = read ?? ((_) => ''),
        _write = write ?? ((_, _) {}),
        _handled = handled,
        _now = now ?? DateTime.now {
    final names = namesOf(key, hub.signer.publicKey);
    room = names.room;
    token = names.token;
    _base = names.base;
    kept = _OwnRoute(this, keptId, keeps: true);
    live = _OwnRoute(this, liveId, keeps: false);
    _readHeard();
  }

  /// What a device says to the room as it comes into it, kept there: the others then know the account has another
  /// device, and it knows of them by theirs. [sendToOwn] keeps it whether or not any other is known yet.
  static const helloKind = 'mine-here';

  /// The two routes' names: kept in the room, and to whoever is in it now.
  static const keptId = 'own', liveId = 'own-live';

  /// How many devices are remembered, the latest heard; as many as a relay holds of one account at a time
  /// (relay/lib/hub.dart maxDevices). And for how long after each was last heard.
  static const mostHeard = 8;
  static const heardFor = Duration(days: 60);

  /// How many envelopes the room is remembered to keep ([keeps]), the latest.
  static const mostKept = 1000;

  /// The longest name a device is heard by, in bytes: what a relay takes for a device's name.
  static const longestName = 64;

  /// How long whoever keeps the rooms has to answer after a packet was put there to be kept ([kept]).
  @visibleForTesting
  static Duration keptWait = const Duration(seconds: 5);

  /// How long what is sent by the room waits for the relay to answer this device's join, on a connection that has just
  /// signed in ([sendToOwn]).
  @visibleForTesting
  static Duration joinWait = const Duration(seconds: 5);

  /// The room's name and token on the relay, made from the key the account's devices share and the account's own
  /// public key ([owner], what it signs in with, the same on each of its devices): every device of the account finds
  /// the same room, on any relay, and nobody else can name it.
  ///
  /// The room is the account's own on the relay, as a circle's admins-only call is its admins' (relay/lib/hub.dart
  /// adminsOnlyName): its name is made from [base] and [owner] together, and the relay lets into it, and keeps what is
  /// sent there from, only who signs in as [owner]. A relay the account signs in through is told the room and its token
  /// as it joins, and anyone who had them could otherwise have come into the room on the rooms' relay: taken it while
  /// the account's devices were away (whoever comes into an empty room first sets its token, and the devices are then
  /// refused), or put enough in it to push out the month it keeps (found in review, 2026-12-07).
  static ({String room, String token, String base}) namesOf(Uint8List copiesKey, Uint8List owner) {
    final base = NetCrypto.hex(NetCrypto.sha256([...utf8.encode('uplink own devices room v1'), ...copiesKey])).substring(0, 32);
    return (
      room: NetCrypto.hex(NetCrypto.sha256([...utf8.encode('ghost-adm|'), ...NetCrypto.unhex(base), ...owner]).sublist(0, 16)),
      token: NetCrypto.hex(NetCrypto.sha256([...utf8.encode('uplink own devices token v1'), ...copiesKey])),
      base: base,
    );
  }

  /// What the room's name is made from besides the account's key, said to the relay with each join so it can check
  /// the room is that account's ([namesOf]).
  late final String _base;

  /// How the room is joined: the account's alone ([namesOf]).
  Map<String, Object?> get _owned => {'base': _base, 'owner': NetCrypto.hex(hub.signer.publicKey), 'only': true};

  /// [packet] as [device] puts it in the room.
  static Uint8List frame(String device, Uint8List packet) {
    final name = utf8.encode(device);
    return Uint8List.fromList([1, name.length, ...name, ...packet]);
  }

  /// The device that put [frame] in the room and the packet it carries; null where it is no frame this build knows.
  static ({String device, Uint8List packet})? _unframe(Uint8List frame) {
    if (frame.length < 3 || frame[0] != 1) return null;
    final n = frame[1];
    if (n == 0 || n > longestName || frame.length <= 2 + n) return null;
    try {
      return (device: utf8.decode(frame.sublist(2, 2 + n)), packet: Uint8List.sublistView(frame, 2 + n));
    } catch (_) {
      return null;
    }
  }

  /// The relay's route the room is on.
  final HubCarrier hub;

  /// This device's name among the account's devices.
  final String device;
  final Uint8List _key;
  late final String room, token;
  final String Function(String key) _read;
  final void Function(String key, String value) _write;
  final Future<void> Function()? _handled;
  final DateTime Function() _now;

  /// This account's name: who the routes reach, and who alone is heard.
  String get me => hub.signer.id;

  /// The route that keeps what it is given in the room (`own`), and the one that keeps nothing (`own-live`), by which
  /// what the other devices put there comes.
  late final Carrier kept, live;

  /// How the two routes stand: as the relay's does, and starting until the room is joined on the connection held now.
  ValueListenable<CarrierState> get state => _state;
  final ValueNotifier<CarrierState> _state = ValueNotifier(CarrierState.off);

  /// Whether this device is in the room on the connection held now: the relay has answered its join.
  bool get joined => _in;
  bool _in = false, _started = false, _disposed = false;

  /// Whether a device can be told from the others by its name: one with none, or one too long to say, has no room.
  bool get _named => device.isNotEmpty && utf8.encode(device).length <= longestName;

  /// Whether the room this connection is in is its relay's own copy, kept apart while that relay's link to the rooms'
  /// relay is down ([HubCarrier.roomsAt]): what is kept there is never handed to the account's devices on other
  /// relays, nor to this one once the link is back.
  bool get _apart => hub.roomsAt == hub.url;

  final List<StreamSubscription<Object?>> _subs = [];
  final _arrived = StreamController<Arrived>.broadcast();
  final _firstHeard = StreamController<String>.broadcast();

  /// Whether this is the room of the account whose devices share [key], on [hub].
  bool isFor(HubCarrier hub, Uint8List key) => identical(hub, this.hub) && listEquals(key, _key);

  /// Joins the room, now where the relay is connected and at every sign-in after. Nothing where this device has no
  /// name to be told by.
  void start() {
    if (_started || _disposed || !_named) return;
    _started = true;
    _subs.add(hub.roomPackets.listen(_packet));
    _subs.add(hub.roomEvents.listen(_event));
    hub.state.addListener(_hubChanged);
    _join();
    _restate();
  }

  /// Leaves the room and takes nothing more from it: the account's key is gone or another, or the relay is. All of it
  /// at once, before anything is waited for, so whoever let it go finds it gone as they do.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    hub.state.removeListener(_hubChanged);
    final ended = [for (final s in _subs) s.cancel()];
    _subs.clear();
    if (_started && hub.joins(room)) hub.leave(room);
    _in = false;
    _state.value = CarrierState.off;
    unawaited(_arrived.close());
    unawaited(_firstHeard.close());
    await Future.wait(ended);
  }

  /// The route joins it again by itself at each sign-in; what it answers comes as the room's news ([_event]).
  void _join() => unawaited(hub.join(room, token, ro: _owned, after: _after, settled: _settledAt).then<void>((_) {}, onError: (Object _) {}));

  void _hubChanged() {
    if (hub.state.value != CarrierState.up) {
      _in = false;
      _handing = false;
    } else {
      // The relay hands what the room kept as it is signed in to.
      _handing = true;
      // Signed in. A room the relay refused is one the route no longer joins by itself: asked for again, once the
      // route has said what it says as it signs in.
      scheduleMicrotask(() {
        if (_started && !_disposed && hub.state.value == CarrierState.up && !hub.joins(room)) _join();
      });
    }
    _restate();
  }

  void _event(RoomEvent e) {
    if (e.room != room) return;
    if (e.members != null) {
      _in = hub.state.value == CarrierState.up && hub.joins(room);
    } else if (e.closed || e.putOut) {
      _in = false;
    } else {
      return;
    }
    _restate();
  }

  void _restate() {
    final relay = hub.state.value;
    _state.value = !_started || _disposed
        ? CarrierState.off
        : relay != CarrierState.up
            ? relay
            : _in
                ? CarrierState.up
                : CarrierState.connecting;
  }

  /// Whether the relay is signed in to and has yet to answer this device's join: the moment after each sign-in.
  bool get _coming => _started && !_disposed && !_in && hub.state.value == CarrierState.up && hub.joins(room);

  /// Whether this device is in the room, once the relay has answered a join it has yet to answer ([_coming]), for
  /// [joinWait] at most; at once where none is under way.
  ///
  /// What a relay kept for the account it hands over as the account signs in, and the copy of each message for the
  /// account's other devices is sent in that same moment, before the relay has answered the join: with no wait, the
  /// copies of everything that came while this device was away would miss the room every time, and those are the ones
  /// the other device lacks (Matt, 2026-12-07: "a bunch of the messages are missing").
  Future<bool> _whenIn() {
    if (_in || !_coming) return Future.value(_in);
    final done = Completer<bool>();
    Timer? gaveUp;
    void look() {
      if (_coming) return;
      gaveUp?.cancel();
      _state.removeListener(look);
      if (!done.isCompleted) done.complete(_in);
    }

    gaveUp = Timer(joinWait, () {
      _state.removeListener(look);
      if (!done.isCompleted) done.complete(_in);
    });
    _state.addListener(look);
    return done.future;
  }

  // --- from when the room is asked ------------------------------------------------------------------------------------

  /// Where the time to ask from is kept: for this device, and for where the rooms of the connection held now are
  /// ([roomsKeptAt], as the times of a circle's rooms are: lib/net/net.dart). One copy of a room's time says nothing of
  /// another's; and a time that came here with another device's choices (a backup restored) is not this device's.
  String get _atName => 'own_room_at|$device|${roomsKeptAt(hub.url, hub.roomsAt)}|$room';

  /// What a join asks from: the relay's time of the last join that was handed everything, less a few seconds' grace
  /// ([HubCarrier.joinGrace]); 0, the month the room keeps, for a device that has none.
  int _after() {
    final at = int.tryParse(_read(_atName)) ?? 0;
    return at <= HubCarrier.joinGrace ? 0 : at - HubCarrier.joinGrace;
  }

  /// The join the relay timed [at] has been handed everything the room kept for it ([HubCarrier.join]'s `settled`):
  /// the next asks from then. Kept once what came has been handled as well, where that can be told: the frames come
  /// to this device's listeners a moment after the route had them, and are opened one after another. Where it can't be
  /// told (the asking failed) the time stays where it was, and the next join is handed it all again.
  void _settledAt(int at) {
    final name = _atName;
    Timer.run(() async {
      try {
        await _handled?.call();
      } catch (_) {
        _handing = false;
        return;
      }
      _handing = false;
      if (!_disposed) _write(name, '$at');
    });
  }

  /// Whether the relay is handing this device what the room kept, from its sign-in until the join has been handed
  /// everything and what came has been handled ([_settledAt]): what the account's devices told each other is not all
  /// here yet. Lib/friends/buddies.dart waits for it before asking them again what they hold, or it asks with what it
  /// had before (found in review, 2026-12-07).
  bool get handingOver => _handing && !_disposed;
  bool _handing = false;

  // --- what comes -----------------------------------------------------------------------------------------------------

  void _packet(({String room, String from, Uint8List bytes}) p) {
    // Only what the relay stamps as this account's: whoever else found the room's name is not heard in it.
    if (p.room != room || p.from != me) return;
    final f = _unframe(p.bytes);
    // Its own, handed back as it joined.
    if (f == null || f.device == device) return;
    _hear(f.device);
    if (!_arrived.isClosed) _arrived.add(Arrived(liveId, f.packet, from: me, device: f.device));
  }

  // --- the account's other devices ------------------------------------------------------------------------------------

  /// The account's other devices heard in the room, by name, each with when it last was (milliseconds): the latest
  /// [mostHeard], none longer ago than [heardFor]. Kept with the app's choices, so a device knows it has others before
  /// the room is joined.
  Map<String, int> get heard {
    _forget();
    return UnmodifiableMapView(_heard);
  }

  /// Whether the account has another device, as far as this one has heard: a copy is worth keeping in the room.
  bool get siblings => heard.isNotEmpty;

  /// Each device's name as it is heard for the first time (or again after it was forgotten).
  Stream<String> get firstHeard => _firstHeard.stream;

  final LinkedHashMap<String, int> _heard = LinkedHashMap();
  String get _heardName => 'own_room_heard|$room';

  /// How long a device's time is left as it was written before it is written again: not once a frame.
  static const _heardSavedFor = Duration(hours: 1);
  final Map<String, int> _heardSaved = {};

  void _readHeard() {
    try {
      final kept = jsonDecode(_read(_heardName));
      if (kept is Map) {
        final all = [
          for (final e in kept.entries)
            if (e.key is String && e.value is int && e.key != device) MapEntry(e.key as String, e.value as int),
        ]..sort((a, b) => a.value.compareTo(b.value));
        for (final e in all) {
          _heard[e.key] = e.value;
          _heardSaved[e.key] = e.value;
        }
      }
    } catch (_) {}
    _forget();
  }

  /// Lets go of the devices not heard for [heardFor], and of all but the latest [mostHeard].
  void _forget() {
    final cutoff = _now().subtract(heardFor).millisecondsSinceEpoch;
    _heard.removeWhere((_, at) => at < cutoff);
    while (_heard.length > mostHeard) {
      _heard.remove(_heard.keys.first);
    }
    _heardSaved.removeWhere((name, _) => !_heard.containsKey(name));
  }

  void _hear(String name) {
    final now = _now().millisecondsSinceEpoch;
    _forget();
    final first = _heard.remove(name) == null;
    _heard[name] = now;
    _forget();
    if (first || now - (_heardSaved[name] ?? 0) >= _heardSavedFor.inMilliseconds) {
      _heardSaved[name] = now;
      _write(_heardName, jsonEncode(_heard));
    }
    if (first && !_firstHeard.isClosed) _firstHeard.add(name);
  }

  // --- what the room keeps --------------------------------------------------------------------------------------------

  /// Whether the room keeps the envelope sent as [id]: one of the latest [mostKept] this device put there with
  /// [sendToOwn], whoever keeps the rooms having answered after it. Not kept across a restart.
  bool keeps(String id) => _keeps.contains(id);
  final LinkedHashSet<String> _keeps = LinkedHashSet();

  /// The envelopes being put in the room to be kept now, by id, each with what becomes of it.
  final Map<String, Future<Delivery>> _keeping = {};

  /// Has [send] put the envelope [id] in the room to be kept, unless the room keeps it already or it is being put
  /// there now: an envelope is kept there once, however often it is sent.
  Future<Delivery> _keepOnce(String id, Future<Delivery> Function() send) {
    if (_keeps.contains(id)) return Future.value(Delivery(id, via: keptId, handed: Handed.held, tried: const [keptId]));
    return _keeping[id] ??= send().then((d) {
      if (d.via == keptId && d.handed == Handed.held) {
        _keeps.add(id);
        while (_keeps.length > mostKept) {
          _keeps.remove(_keeps.first);
        }
      }
      return d;
    }).whenComplete(() {
      _keeping.remove(id);
    });
  }

  /// Puts [packet] in the room: for whoever is in it now, and kept for whoever joins later where [keep].
  ///
  /// Kept, it is not said to be until whoever keeps the rooms has answered after it ([HubCarrier.alive]): a relay
  /// answers nothing to a room's packet, and one written to a connection the phone let die goes nowhere (Matt,
  /// 2026-12-07). And never in a relay's own copy of the room ([_apart]): kept there it would be said to be kept, and
  /// no other device would be handed it.
  Future<Handed> _put(Uint8List packet, {required bool keep}) async {
    if (hub.state.value != CarrierState.up) throw CarrierError('not connected to the relay server');
    if (!_in || (keep && _apart)) throw CarrierError('not in that room');
    hub.sendRoom(room, frame(device, packet), keep: keep);
    if (!keep) return Handed.passed;
    if (!await hub.alive(within: keptWait, rooms: true)) throw CarrierError('the relay server did not answer');
    return Handed.held;
  }
}

/// One of the account's own room's two routes ([OwnRoom.kept], [OwnRoom.live]).
class _OwnRoute implements Carrier, QuietSender {
  _OwnRoute(this._room, this.id, {required this.keeps});
  final OwnRoom _room;
  @override
  final String id;

  /// Whether what it is given is kept in the room for whoever joins later.
  final bool keeps;

  // No route of the person's (CarrierTraits.named), and never shown as one: named as the relay's, whose it is.
  @override
  String get name => _room.hub.name;
  @override
  String get about => _room.hub.about;

  /// As long a packet as the relay's own route carries: the relay takes one of 64 KiB, and the frame's few bytes go in
  /// the room it leaves above what the route holds to ([HubCarrier.maxPacket]). No answer is waited for by it.
  @override
  CarrierTraits get traits => const CarrierTraits(maxPacket: HubCarrier.maxPacket, live: false, named: true);
  @override
  ValueListenable<CarrierState> get state => _room.state;
  @override
  String? get problem => _room.hub.problem;

  // The room is joined and left by whoever made it ([OwnRoom.start], [OwnRoom.dispose]), with the relay's route.
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}

  /// Nobody but the account itself: its other devices.
  @override
  bool reaches(Peer peer) => peer.id == _room.me;

  @override
  Future<Handed> send(Peer peer, Uint8List packet) async {
    if (peer.id != _room.me) throw CarrierError('not in that room');
    return _room._put(packet, keep: keeps);
  }

  /// A packet nobody wrote (an answer, "typing") is worth nobody's month: to whoever is in the room now, never kept.
  @override
  Future<Handed> sendQuiet(Peer peer, Uint8List packet) async {
    if (peer.id != _room.me) throw CarrierError('not in that room');
    return _room._put(packet, keep: false);
  }

  /// What the account's other devices put in the room, by the route that keeps nothing: an answer goes back so.
  @override
  Stream<Arrived> get arrived => keeps ? const Stream.empty() : _room._arrived.stream;
}

/// Sends [envelope] to the account's own other devices ([me]: this account's name and the key its devices share).
///
/// By the relay as ever, which hands it to the devices connected to this relay and keeps it for those that are away
/// from it; and straight to one that is linked, unless [hubOnly] (the direct route, the local network route). And where
/// [room] says so and [own] is joined, by the account's own room as well, the same envelope, so a device on another
/// relay has it too (Matt, 2026-12-07: "a bunch of the messages are missing"): `'kept'` keeps it there for the devices
/// that are away, `'live'` reaches those in the room now and keeps nothing. Sent in the moment after the relay was
/// signed in to, it waits for the relay to answer this device's join ([OwnRoom.joinWait] at most).
///
/// Kept only for an account that has another device ([OwnRoom.siblings]; a device's saying it is here,
/// [OwnRoom.helloKind], always), and once: an envelope the room keeps already ([OwnRoom.keeps]) is not put there
/// again. An envelope nobody wrote is never kept.
///
/// The two go at the same time, and this answers when both are over: what became of it by the relay where a route
/// took it, else by the room where the room did, else that nothing took it, with what each tried. The room failing
/// never makes what the relay took look unsent. What the relay keeps, though, it keeps for the devices that sign in to
/// that relay, and where the account has a device that is on another, kept by the relay alone is kept from that one:
/// a copy to be kept ([room] `'kept'`, the account known to have another device) that the room did not keep is said to
/// have been passed on, not kept ([Handed.passed]), so the app sends it again until a device says it has it. Said to
/// be kept, the app let go of copies that sat in a relay's mailbox the other device never opens (found joining the
/// app to the room, 2026-12-07). Kept by the room, it is kept for every device ([Handed.held], by the room) unless the
/// relay's own answer says one has it already.
///
/// [relay] false sends it by the room alone, as [room] says: what answers something that came by the room goes back
/// that way (lib/friends/friends.dart), and put in the relay's mailbox besides it would wait there for a device that
/// is on another relay, beside the copies the mailbox is for.
Future<Delivery> sendToOwn(Switchboard board, Peer me, Envelope envelope, {bool hubOnly = false, String? room, OwnRoom? own, bool relay = true}) async {
  // (Not in the room when the wait is over, the send finds no route by that name and says so.)
  Future<Delivery> byRoom(OwnRoom own, String route) async {
    try {
      await own._whenIn();
      return await board.send(me, envelope, only: {route});
    } catch (e) {
      return Delivery(envelope.id, tried: ['$route: $e']);
    }
  }

  // Whether the room is to keep it for the account's other devices: what the relay keeps is then not enough.
  final keeping = room == 'kept' && own != null && (own.siblings || envelope.kind == OwnRoom.helloKind);
  final also = own == null || !(own.joined || own._coming)
      ? null
      : switch (room) {
          'live' => byRoom(own, OwnRoom.liveId),
          'kept' when keeping => own._keepOnce(envelope.id, () => byRoom(own, OwnRoom.keptId)),
          _ => null,
        };
  if (!relay) return also ?? Delivery(envelope.id, tried: const ['not in the account\'s own room']);
  // Kept by the relay alone, where the room was to keep it: passed on, as far as the account's other devices go.
  Delivery onlyRelay(Delivery d) => keeping && d.sent && !d.acked && d.handed == Handed.held ? Delivery(d.id, via: d.via, handed: Handed.passed, tried: d.tried) : d;
  final relayed = board.send(me, envelope, only: hubOnly ? const {'hub'} : const {'hub', 'p2p', 'lan'});
  if (also == null) return onlyRelay(await relayed);
  final Delivery byRelay;
  try {
    byRelay = await relayed;
  } catch (_) {
    // The send by the relay failed outright: said as it would be without the room, unless the room took it.
    final inRoom = await also;
    if (inRoom.sent) return inRoom;
    rethrow;
  }
  final inRoom = await also;
  final roomKept = inRoom.sent && inRoom.handed == Handed.held;
  if (byRelay.sent) {
    if (byRelay.acked || (roomKept && byRelay.handed == Handed.held)) return byRelay;
    if (roomKept) return inRoom;
    return onlyRelay(byRelay);
  }
  if (inRoom.sent) return inRoom;
  return Delivery(envelope.id, tried: [...byRelay.tried, ...inRoom.tried]);
}
