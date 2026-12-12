import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/homes.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

import 'hub_pair.dart';
import 'relay_net.dart';

/// One install as the tests of relays that talk hold it (test/relays_talk_test.dart): the app's own code from the hub's
/// route up, on a relay of test/support/relay_net.dart. Only the phone's own side is stood in for: the list it keeps,
/// the app's choices, and the key it makes for each pair of friends.

/// Waits for [ok], however long the machine takes (four seconds at most), not for a length of time.
Future<void> until(bool Function() ok, String what) async {
  for (var i = 0; i < 800 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ok(), isTrue, reason: what);
}

/// One install: its key, its relay, and everything of the app's that stands on them.
class RelayApp implements PeerBook, BuddiesPort, BuddiesAcross {
  /// [keys] and [kept] (its choices) are another run's of the same install where given: the app opened again. [now] is
  /// the clock its home records are made by, where a test moves it itself. [device] is which of its account's devices
  /// it is, where a test holds several of one account.
  RelayApp(this.net, this.name, MemoryHub relay, {NetKeys? keys, Map<String, String>? kept, Duration busyAgain = const Duration(seconds: 3), DateTime Function()? now, this.device}) : keys = keys ?? NetKeys.generate() {
    if (kept != null) choices.addAll(kept);
    signer = KeysSigner(this.keys);
    homes = Homes(signer: signer, read: (k) => choices[k] ?? '', write: (k, v) => choices[k] = v, dial: net.appDial, answerWithin: const Duration(seconds: 2), busyAgain: busyAgain, now: now);
    buddies = Buddies(this, spread: const Duration(hours: 1));
    _use(relay);
  }

  final RelayNet net;
  final String name;
  final NetKeys keys;

  /// Its name among its account's devices, said in each hello it signs in with in place of the one name the whole app
  /// has (HubCarrier.device); null says that one, as ever.
  final String? device;

  /// The connection to its relay made last; and, where a test cuts one or drops what the relay says on it, told each as
  /// it is made, before anything is said on it.
  HubPair? pair;
  void Function(HubPair pair)? onDial;
  late final KeysSigner signer;
  @override
  late final Homes homes;
  late final Buddies buddies;
  late HubCarrier hub;
  Switchboard? board;
  late MemoryHub relay;

  /// The app's choices, and the friends list as the phone keeps it.
  final Map<String, String> choices = {};
  String list = '[]';

  /// What friends wrote, and what was answered as having arrived.
  final List<({String from, String text})> texts = [];
  final List<String> acked = [];
  final _in = StreamController<({String from, Envelope envelope})>.broadcast();
  final _hellos = StreamController<({String from, Envelope envelope})>.broadcast();
  final List<StreamSubscription<Object?>> _subs = [];

  String get id => keys.id;

  void _use(MemoryHub to) {
    relay = to;
    hub = HubCarrier(url: to.url, signer: signer, retry: const Duration(milliseconds: 20), dial: (url) => _dial(to, url));
    homes.attach(hub);
    final b = board = Switchboard(me: id, peers: this, carriers: [hub]);
    _subs.add(b.received.listen((r) {
      if (r.envelope.kind == 'text') texts.add((from: r.peer.id, text: '${r.envelope.body['t']}'));
      _in.add((from: r.peer.id, envelope: r.envelope));
    }));
    _subs.add(b.strangers.listen((s) => _hellos.add((from: s.from, envelope: s.envelope))));
    _subs.add(b.acked.listen(acked.add));
    used();
  }

  /// Dials [to], as the route does each time it connects.
  Future<HubLink> _dial(MemoryHub to, String url) async {
    final link = await to.dial(url);
    // (Where its relay was started again, the hub that answers there now holds the connection.)
    var at = to;
    while (at.redirect != null) {
      at = at.redirect!;
    }
    final made = pair = at.pairs.lastWhere((p) => identical(p.link, link));
    onDial?.call(made);
    final device = this.device;
    return device == null ? link : DeviceLink(link, device);
  }

  /// The route and the switchboard have been made, or made again for another relay ([moveTo]): what a kind of install
  /// has beside them is made here.
  @protected
  void used() {}

  /// Signs in to its relay and claims its username there.
  Future<void> start() async {
    await hub.start();
    await until(() => hub.state.value == CarrierState.up, '$name never signed in: ${hub.problem}');
    final claimed = hub.handles.firstWhere((m) => m['dir'] == 'claim' || m['dir'] == 'err');
    if (hub.sayHandles({'dir': 'claim', 'name': name})) {
      final m = await claimed.timeout(const Duration(seconds: 2), onTimeout: () => const {});
      claimedName = m['ok'] == true;
    }
    await homes.ensure();
    await buddies.start();
  }

  /// Whether its relay keeps usernames and gave it this one.
  bool claimedName = false;

  /// The app closed: its connection goes, as the relay sees it.
  Future<void> away() async {
    await hub.stop();
    await until(() => relay.hub.connected == 0 || !relay.pairs.any((p) => p.isOpen), '$name never left');
  }

  Future<void> back() async {
    await hub.start();
    await until(() => hub.state.value == CarrierState.up, '$name never came back');
  }

  /// Moves to another relay, as Settings › Routes does (Net.setHub): the next home record is made and given to the
  /// relay being left, then the route is made again for the new one. [between], where given, is waited for once the
  /// relay being left has been left and before the new one is signed in to: what friends do in the moments between.
  Future<void> moveTo(MemoryHub to, {Future<void> Function()? between}) async {
    await homes.moveTo(to.url);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await hub.stop();
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await board?.dispose();
    await between?.call();
    _use(to);
    await hub.start();
    await until(() => hub.state.value == CarrierState.up, '$name never signed in to the new relay');
    hub.sayHandles({'dir': 'claim', 'name': name});
  }

  /// Writes [words] to the friend [to], sealed, by the relay.
  Future<Delivery> write(RelayApp to, String words) => board!.send(byId(to.id)!, Envelope(kind: 'text', body: {'t': words}), only: const {'hub'});

  Future<void> stop() async {
    buddies.dispose();
    homes.dispose();
    for (final s in _subs) {
      await s.cancel();
    }
    await hub.stop();
    await board?.dispose();
  }

  // --- the people the routes reach: friends, with the key the phone makes for each pair (android Buddies.kt) ---------
  @override
  Peer? byId(String id) {
    final b = buddies.byId(id);
    if (b == null || !const {'yes', 'asked', 'invited'}.contains(b.state)) return null;
    final pair = NetCrypto.conversationKey(keys, base64Decode(b.key));
    return pair == null ? null : Peer(id: id, key: NetCrypto.netKey(pair), address: '@${b.username}');
  }

  // --- what Buddies stands on ----------------------------------------------------------------------------------------
  @override
  Future<({String id, String key})> me() async => (id: id, key: base64Encode(keys.public));
  @override
  String? get username => name;
  @override
  String get displayName => '';
  @override
  String get bio => '';

  @override
  Future<({String id, String key})?> whois(String username) async {
    final answer = hub.handles.firstWhere((m) => m['dir'] == 'whois' && m['name'] == username && !m.containsKey('at'));
    hub.sayHandles({'dir': 'whois', 'name': username});
    final m = await answer.timeout(const Duration(seconds: 2));
    return m['id'] is String ? (id: m['id'] as String, key: m['key'] as String) : null;
  }

  @override
  Future<void> keep(String json) async => list = json;
  @override
  Future<String> kept() async => list;

  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => (await board!.send(byId(id) ?? Peer(id: id), envelope, sealed: sealed, only: const {'hub'})).sent;

  @override
  Stream<({String from, Envelope envelope})> get received => _in.stream;
  @override
  Stream<({String from, Envelope envelope})> get greetings => _hellos.stream;

  @override
  Listenable get homesChanged => homes;
  @override
  bool passedOn(String id) => hub.passedOn(id);
  @override
  String? refusedWhy(String id) => hub.refusedWhy[id];
  @override
  String recall(String key) => choices[key] ?? '';
  @override
  void remember(String key, String value) => choices[key] = value;
}

/// A connection that says which device it is as it signs in, and asks to be told which device sent what its account
/// sent its own name (the hub's `stamp`), as an app with a device name does. The app says one name for the whole
/// process (HubCarrier.device); a test that holds several devices of one account gives each connection its own.
class DeviceLink implements HubLink, HubLinkEnd {
  DeviceLink(this._link, this._device);
  final HubLink _link;
  final String _device;

  @override
  int? get closeCode => switch (_link) { final HubLinkEnd end => end.closeCode, _ => null };

  @override
  Stream<Object> get said => _link.said;

  @override
  void say(Object message) {
    if (message is String && message.contains('"sig"')) {
      final hello = jsonDecode(message) as Map<String, dynamic>;
      hello['device'] = _device;
      hello['stamp'] = true;
      return _link.say(jsonEncode(hello));
    }
    _link.say(message);
  }

  @override
  Future<void> close() => _link.close();
}

/// One device of an account that has several: an install that also reaches the account's own name, with the key the
/// account's devices share ([mine], Me.mineKey), as lib/net/net.dart's list of people does; and is in the account's own
/// room (lib/net/own_room.dart), made and put among its routes as lib/net/net.dart makes it.
class OwnDevice extends RelayApp {
  OwnDevice(super.net, super.name, super.relay, {super.keys, super.kept, required this.mine, required String device, this.clock}) : super(device: device);
  final Uint8List mine;

  /// The clock its room forgets the account's other devices by, where a test moves it itself.
  final DateTime Function()? clock;

  /// The account's own room, on the relay it is on now.
  OwnRoom get own => _own!;
  OwnRoom? _own;

  /// What the account's other devices sent its own name: the words of each copy of a message, and everything as the
  /// switchboard handed it over (the route it came by, the device that sent it).
  final List<String> heard = [];
  final List<Received> came = [];
  StreamSubscription<Received>? _came;

  /// The account's own devices, as one peer.
  Peer get self => Peer(id: id, key: mine);

  @override
  Peer? byId(String id) => id == this.id ? self : super.byId(id);

  @override
  void used() {
    final b = board!;
    unawaited(_own?.dispose());
    final room = _own = OwnRoom(hub: hub, key: mine, device: device, read: recall, write: remember, handled: () => b.handled, now: clock);
    b
      ..add(room.kept)
      ..add(room.live);
    room.start();
    unawaited(_came?.cancel());
    _came = b.received.listen((r) {
      if (r.peer.id != id) return;
      came.add(r);
      if (r.envelope.kind == 'mine') heard.add('${r.envelope.body['t']}');
    });
  }

  /// Signs in and comes into the account's own room; then, unless [hello] is false, says it is here, as a device does.
  Future<void> open({bool hello = true}) async {
    await start();
    await until(() => own.joined, '$name\'s $device never came into the account\'s own room: ${hub.problem}');
    if (hello) await sayHere();
  }

  /// Says it is here to the account's other devices, kept in the room for those that are away (OwnRoom.helloKind): by
  /// the room alone, as lib/net/net.dart says it; by the relay as well where [relay].
  Future<Delivery> sayHere({bool relay = false}) => sendToOwn(board!, self, Envelope(kind: OwnRoom.helloKind, body: {'d': device}, ack: false), hubOnly: true, room: 'kept', own: own, relay: relay);

  /// A copy of a message, to the account's own name: by the relay, and by the account's own room as [room] says
  /// (`'kept'`, `'live'`, or not at all for null).
  Future<Delivery> copy(String words, {String? room = 'kept', String? id}) => sendToOwn(board!, self, Envelope(id: id, kind: 'mine', body: {'a': '@ben', 't': words, 'i': words, 'at': 1, 'o': true}), hubOnly: true, room: room, own: own);

  /// The app closed: its own connection goes (another device of the account may be on the same relay still).
  @override
  Future<void> away() async {
    await hub.stop();
    await until(() => !(pair?.isOpen ?? false), '$name\'s $device never left');
    // The relay hears of it a moment later, and the rooms' relay from that relay.
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }

  @override
  Future<void> back() async {
    await super.back();
    await until(() => own.joined, '$name\'s $device never came back into the account\'s own room');
  }

  @override
  Future<void> stop() async {
    await _came?.cancel();
    await _own?.dispose();
    await super.stop();
  }
}
