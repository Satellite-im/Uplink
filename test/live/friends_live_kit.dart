// ignore_for_file: avoid_print
/// One install of the app, headless, on one of Uplink's real relays, for the live tests of friends and direct messages
/// (test/live/friends_*_live_test.dart). Everything of the app's from the hub's route up is the app's own code, wired as
/// lib/net/net.dart wires it: the hub's route (HubCarrier, saying its device as the app does), home records (Homes),
/// forward secrecy with post-quantum on (ForwardSecrecy, as Net.start makes it), the switchboard, the account's own room
/// (OwnRoom, where the install is one device of an account), friends by username (Buddies), and the friends' messages
/// (Friends) kept in the app's own store for them (UsernameChats, as lib/standalone/standalone.dart keeps it). Only the
/// phone's side is stood in for: the choices (an AppState whose platform channel answers nothing), the friends list as
/// the phone keeps it (a string), and the key the account's devices share (made here).
///
/// Each install is a new identity (NetKeys.generate) with a username of its own made up for the test (`e2e…`), given
/// up again as the test ends, with every connection stopped.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/me/me.dart' show tidyHandle;
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/net/homes.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/chats.dart';

import 'live_kit.dart';

/// What a friends test sets up once: the binding (the app's choices go through a platform channel, answered here with
/// nothing), and the network let through.
void friendsSetUpAll() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  openNetwork();
}

/// A username for a test identity: `e2e` and ten hex digits, nobody's.
String testUsername() => 'e2e${NetCrypto.hex(NetCrypto.randomBytes(5))}';

/// A connection that says which device it is as it signs in and asks the hub to say which device sent what its
/// account sent its own name (`stamp`), as an app does (HubCarrier.device, one name for a whole process; a test that
/// holds several installs gives each connection its own here).
class _DeviceLink implements HubLink, HubLinkEnd {
  _DeviceLink(this._link, this._device);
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

/// Something that came by the routes, and when.
typedef Heard = ({String from, Envelope envelope, String via, String? device, DateTime at});

/// One install of the app on a real relay. [mine] where it is one device of an account (the key the account's devices
/// share, Me.mineKey): then it is in the account's own room as well.
class LiveFriend implements PeerBook, BuddiesPort, BuddiesAcross, BuddiesSigner, BuddiesMine {
  LiveFriend._(this.relay, this.keys, this.username, {String? device, this.mine, Map<String, String>? kept, String? list, MemoryFsStore? fsSecrets, MemoryFsStore? fsPlain})
      : device = device ?? NetCrypto.hex(NetCrypto.randomBytes(16)),
        fsSecrets = fsSecrets ?? MemoryFsStore(),
        fsPlain = fsPlain ?? MemoryFsStore(),
        app = AppState() {
    if (kept != null) {
      for (final e in kept.entries) {
        app.keep(e.key, e.value);
      }
    }
    if (list != null) this.list = list;
  }

  /// Every install up now.
  static final List<LiveFriend> all = [];

  final OfficialRelay relay;
  final NetKeys keys;
  final String device;
  final Uint8List? mine;
  final AppState app;

  /// Where its forward secrecy keeps its prekeys and what it knows of others' (the secret store and the choices, as the
  /// app keeps them): carried to the same install opened again.
  final MemoryFsStore fsSecrets, fsPlain;

  /// Its username, claimed on the network as it starts (the same on every one of Uplink's relays).
  @override
  final String username;

  /// How it shows itself to friends (Settings › Me).
  @override
  String displayName = '';

  String get id => keys.id;
  late final KeysSigner signer = KeysSigner(keys);
  late final HubCarrier hub;
  @override
  late final Homes homes;
  late final ForwardSecrecy fs;
  late final Switchboard board;
  late final Buddies buddies;
  late final UsernameChats chats;
  late final Friends friends;
  late final LivePort port;
  OwnRoom? own;

  /// The friends list as the phone keeps it.
  String list = '[]';

  /// Everything the switchboard handed over (opened, from people a key is held for), and the greetings in the clear.
  final List<Heard> heard = [];
  final List<Heard> hellos = [];

  /// The names of what was sent, as the other end said it has it, with when.
  final Map<String, DateTime> acks = {};

  /// How many packets the hub's route brought from each sender, before the switchboard looked at them: what reached
  /// this install, whatever the switchboard then did with it.
  final Map<String, int> rawFrom = {};

  final _in = StreamController<({String from, Envelope envelope})>.broadcast();
  final _hellos = StreamController<({String from, Envelope envelope})>.broadcast();
  final List<StreamSubscription<Object?>> _subs = [];
  final ValueNotifier<int> _bump = ValueNotifier(0);

  /// An install up on [on]: Buddies started, the routes up, Friends started, its username claimed ([claim]) and its home
  /// record given. [device] is its name among its account's devices; [mine] the key they share. [list] its friends list
  /// where it starts with one (handed over from another device of the account).
  /// [historyDone]: it has had the account's history handed over already (`history_done`), so it asks for none
  /// (Friends' GMFB-53 asking), as on any run after a device's first.
  static Future<LiveFriend> up(OfficialRelay on, {NetKeys? keys, String? username, String? device, Uint8List? mine, String? list, bool claim = true, bool historyDone = false}) async {
    final f = LiveFriend._(on, keys ?? NetKeys.generate(), username ?? testUsername(), device: device, mine: mine, list: list);
    if (historyDone) f.app.setFlag('history_done', true);
    all.add(f);
    addTearDown(f.stop);
    await f._start(claim: claim);
    return f;
  }

  /// The same install, closed ([stop] with its username kept), opened again on [on]: its keys, device, choices,
  /// friends list, conversations and forward secrecy's stores as it left them; its username its own still.
  static Future<LiveFriend> reopen(LiveFriend was, OfficialRelay on) async {
    expect(was._stopped, isTrue, reason: 'close it first ([away] is the app put away, [close] the app closed)');
    final f = LiveFriend._(on, was.keys, was.username, device: was.device, mine: was.mine, kept: was.app.withPrefix(''), list: was.list, fsSecrets: was.fsSecrets, fsPlain: was.fsPlain)
      .._claimed = was._claimed
      ..displayName = was.displayName;
    was._claimed = false;
    all.add(f);
    addTearDown(f.stop);
    await f._start(claim: false, chats: was.chats.toJson());
    return f;
  }

  bool _stopped = false;
  bool _claimed = false;

  Future<void> _start({required bool claim, Map<String, Object?>? chats}) async {
    hub = HubCarrier(url: relay.hub, signer: signer, dial: (url) async => _DeviceLink(await dialHub(url), device));
    homes = Homes(signer: signer, read: recall, write: remember)..attach(hub);
    fs = ForwardSecrecy(device: device, secrets: fsSecrets, plain: fsPlain)..wantsPq = true;
    await fs.tryLoad();
    board = Switchboard(me: id, peers: this, carriers: [hub], fs: fs);
    final key = mine;
    if (key != null) {
      final b = board;
      final room = own = OwnRoom(
        hub: hub,
        key: key,
        device: device,
        read: recall,
        write: remember,
        handled: () async {
          await b.handled;
          await Future<void>.delayed(Duration.zero);
        },
      );
      b
        ..add(room.kept)
        ..add(room.live);
      // As the app does as it comes into the room, and to a device heard there for the first time (Net._sayHere).
      room.state.addListener(() => unawaited(_sayHereAsApp()));
      _subs.add(room.firstHeard.listen((_) => unawaited(_sayHereAsApp(soon: true))));
      room.start();
    }
    _subs.add(board.received.listen((r) {
      heard.add((from: r.peer.id, envelope: r.envelope, via: r.via, device: r.device, at: DateTime.now()));
      _in.add((from: r.peer.id, envelope: r.envelope));
    }));
    _subs.add(board.strangers.listen((s) {
      hellos.add((from: s.from, envelope: s.envelope, via: s.via, device: null, at: DateTime.now()));
      _hellos.add((from: s.from, envelope: s.envelope));
    }));
    _subs.add(board.acked.listen((id) => acks.putIfAbsent(id, DateTime.now)));
    _subs.add(hub.arrived.listen((a) {
      final from = a.from;
      if (from != null) rawFrom[from] = (rawFrom[from] ?? 0) + 1;
    }));
    hub.state.addListener(_bumpIt);
    // In the app's order (lib/people.dart): friends by username first, which has the hub dialled, each friend watched
    // on it for their presence; the routes; then Friends, which hears what came before it listened (_AppPort's early).
    buddies = Buddies(this);
    this.chats = UsernameChats(save: () {}, buddies: () => buddies.all, onRead: (address, at) => friends.noteRead(address, at));
    if (chats != null) this.chats.load(chats);
    port = LivePort(this);
    friends = Friends(port);
    this.chats.sendBy = friends.sendText;
    await buddies.start();
    void hear() => hub.watch([for (final b in buddies.friends) if (!buddies.apart(b)) b.id]);
    buddies.addListener(hear);
    hear();
    unawaited(hub.start());
    await friends.start(app);
    await until(() => hub.state.value == CarrierState.up, () => '${relay.code}: never signed in: ${hub.problem ?? hub.state.value.name}', within: const Duration(seconds: 30));
    if (claim) await claimName();
    await homes.ensure();
  }

  void _bumpIt() => _bump.value++;

  /// Claims [username] on the network (what Settings › Me does: Me.claimUsername).
  Future<void> claimName() async {
    final answer = hub.handles.firstWhere((m) => m['dir'] == 'claim' || m['dir'] == 'err').timeout(const Duration(seconds: 20));
    expect(hub.sayHandles({'dir': 'claim', 'name': username}), isTrue);
    final m = await answer;
    expect(m['ok'], isTrue, reason: 'claiming @$username on ${relay.code}: $m');
    _claimed = true;
  }

  /// Gives the username up again (Me.releaseUsername), where it was claimed.
  Future<void> releaseName() async {
    if (!_claimed || hub.state.value != CarrierState.up) return;
    final answer = hub.handles.firstWhere((m) => m['dir'] == 'released' || m['dir'] == 'release' || m['dir'] == 'err').timeout(const Duration(seconds: 10));
    if (!hub.sayHandles({'dir': 'release'})) return;
    try {
      await answer;
      _claimed = false;
    } catch (_) {}
  }

  bool _helloOwed = false, _sayingHere = false;
  Timer? _helloLater;

  /// What the app does as it comes into the account's own room and as a device is heard there for the first time
  /// (Net._sayHere): says it is here, kept in the room, where it has not in a week as the room is kept now (a minute,
  /// [soon], for a device heard for the first time); again a minute later where the room did not keep it.
  Future<void> _sayHereAsApp({bool soon = false}) async {
    final room = own;
    if (room == null || _stopped) return;
    if (!room.joined) {
      if (soon) _helloOwed = true;
      return;
    }
    if (_sayingHere) return;
    final name = 'own_hello|${room.device}|${roomsKeptAt(hub.url, hub.roomsAt)}|${room.room}';
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = int.tryParse(recall(name)) ?? 0;
    final every = soon || _helloOwed ? const Duration(minutes: 1) : const Duration(days: 7);
    if (last <= now && now - last < every.inMilliseconds) return;
    _sayingHere = true;
    var said = false;
    try {
      final d = await sayHere();
      said = d.sent && d.handed == Handed.held;
    } catch (_) {
    } finally {
      _sayingHere = false;
    }
    _helloLater?.cancel();
    if (said) {
      remember(name, '$now');
      _helloOwed = false;
    } else if (!_stopped) {
      _helloLater = Timer(const Duration(minutes: 1), () => unawaited(_sayHereAsApp(soon: true)));
    }
  }

  /// Says to the account's own room that this device is here, kept for the devices away (Net._sayHere).
  Future<Delivery> sayHere() => sendToOwn(board, self, Envelope(kind: OwnRoom.helloKind, body: {'d': device}, ack: false), hubOnly: true, room: 'kept', own: own, relay: false);

  /// The app put away with no network (a phone in a pocket): its connection to the relay goes, and nothing else.
  Future<void> away() => hub.stop();

  /// Back from [away], on the same relay.
  Future<void> back() async {
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up, () => '${relay.code}: never came back: ${hub.problem}', within: const Duration(seconds: 30));
  }

  /// The app closed: everything stops, its username kept for the same install opened again ([reopen]).
  Future<void> close() => stop(release: false);

  /// Stops everything; gives the username up first unless [release] is false.
  Future<void> stop({bool release = true}) async {
    if (_stopped) return;
    _stopped = true;
    _helloLater?.cancel();
    if (release) {
      try {
        await releaseName();
      } catch (_) {}
    }
    try {
      await friends.shutdown();
    } catch (_) {}
    try {
      buddies.dispose();
    } catch (_) {}
    try {
      homes.dispose();
    } catch (_) {}
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await port.dispose();
    await own?.dispose();
    try {
      await hub.stop();
    } catch (_) {}
    try {
      await board.dispose();
    } catch (_) {}
    all.remove(this);
  }

  // --- what the tests read ---------------------------------------------------------------------------------------

  /// The friend by username [username], in any state; null where none.
  Buddy? buddyNamed(String username) => buddies.all.where((b) => b.username.toLowerCase() == username.toLowerCase()).firstOrNull;

  /// The conversation with [other] as this install's store holds it: each message's words and whether it was its own.
  List<(String, bool)> said(String address) => [for (final r in chats.threadWith(address).rows) (r.body, r.out)];

  /// The rows of the conversation with [address].
  List<ChatRow> rows(String address) => chats.threadWith(address).rows;

  /// The words of every text that came from [from], in order.
  List<String> textsFrom(String from) => [for (final h in heard) if (h.from == from && h.envelope.kind == 'text') '${h.envelope.body['t']}'];

  // --- the people the routes reach (Net.byId: the account's own name, and UsernameChats.peersOf) -------------------
  Peer get self => Peer(id: id, key: mine);

  String? _peersOf;
  Map<String, Peer> _peers = {};

  @override
  Peer? byId(String id) {
    if (id == this.id && mine != null) return self;
    if (_peersOf != list) {
      _peersOf = list;
      _peers = {
        for (final p in UsernameChats.peersOf(buddies.all, keys)) p['id']! as String: Peer(id: p['id']! as String, key: p['key']! as Uint8List, address: (p['address']! as String).isEmpty ? null : p['address']! as String),
      };
    }
    return _peers[id];
  }

  // --- what Buddies stands on (lib/friends/buddies.dart _AppBuddiesPort) ------------------------------------------

  /// To the account's other devices, as the app's port does (Buddies.toOwnDevices, Net.sendMine); nothing where this
  /// install has no other devices' key.
  @override
  Future<bool> sendMine(Envelope envelope, {bool keep = true}) async {
    if (mine == null || _stopped) return false;
    return (await sendToOwn(board, self, envelope, room: keep ? 'kept' : 'live', own: own)).sent;
  }

  @override
  bool get handingOver => own?.handingOver ?? false;
  @override
  Future<({String id, String key})> me() async => (id: id, key: base64Encode(keys.public));
  @override
  String get bio => '';

  /// Who holds a username, asked of the relay (Me.whois).
  @override
  Future<({String id, String key})?> whois(String name) async {
    final want = tidyHandle(name);
    final answer = hub.handles.firstWhere((m) => (m['dir'] == 'whois' && m['name'] == want && !m.containsKey('at')) || (m['dir'] == 'err' && m['about'] == 'whois')).timeout(const Duration(seconds: 15));
    hub.sayHandles({'dir': 'whois', 'name': want});
    final m = await answer;
    if (m['dir'] == 'err') throw StateError('whois: $m');
    return m['id'] is String ? (id: m['id'] as String, key: m['key'] as String) : null;
  }

  @override
  Future<void> keep(String json) async {
    list = json;
    _bumpIt();
  }

  @override
  Future<String> kept() async => list;

  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => (await board.send(byId(id) ?? Peer(id: id), envelope, sealed: sealed, only: const {'hub'})).sent;

  @override
  Stream<({String from, Envelope envelope})> get received => _in.stream;
  @override
  Stream<({String from, Envelope envelope})> get greetings => _hellos.stream;

  /// The account's signature (Sms.netSign): its identity key's.
  @override
  Future<Uint8List> sign(List<int> message) => signer.sign(message);

  // --- BuddiesAcross ------------------------------------------------------------------------------------------------
  @override
  Listenable get homesChanged => homes;
  @override
  bool passedOn(String id) => hub.passedOn(id);
  @override
  String? refusedWhy(String id) => hub.refusedWhy[id];
  @override
  String recall(String key) => app.choice(key, '');
  @override
  void remember(String key, String value) => app.keep(key, value);
}

/// What Friends stands on for a [LiveFriend] (lib/friends/friends.dart _AppPort, as a computer or an iPhone has it:
/// friends by username alone): its real routes, and its conversations kept in the app's own store for them.
class LivePort implements FriendsPort {
  LivePort(this.f) {
    // What the routes bring before Friends listens is kept for it, as the app's own port keeps it (_AppPort's early):
    // the routes have answered that it arrived.
    _sub = f.board.received.listen((r) {
      if (_in.hasListener) return _in.add(r);
      _early.add(r);
    });
  }
  final LiveFriend f;
  late final StreamSubscription<Received> _sub;
  final List<Received> _early = [];
  late final StreamController<Received> _in = StreamController<Received>.broadcast(onListen: () {
    final early = List.of(_early);
    _early.clear();
    scheduleMicrotask(() => early.forEach(_in.add));
  });

  Future<void> dispose() async {
    await _sub.cancel();
    await _in.close();
  }

  @override
  Peer? peer(String id) => f.byId(id);

  @override
  bool get internet => f.hub.state.value == CarrierState.up;

  @override
  Future<Delivery> send(Peer peer, Envelope envelope, {bool metered = false, bool sealed = true, Set<String>? only}) => f.board.send(peer, envelope, metered: metered, sealed: sealed, only: only);

  @override
  Stream<Received> get received => _in.stream;
  @override
  Stream<String> get acked => f.board.acked;

  @override
  Future<List<E2eState>> states() async => [for (final m in f.chats.states()) E2eState.from(m)];

  @override
  bool get numbers => false;

  @override
  bool knows(String id) => f.buddies.byId(id) != null;
  @override
  Future<void> setFriend(String address, String state) async {}
  @override
  Future<void> offerKeys(String address) async {}

  @override
  Future<int> storeOut(String address, String words, {int? at, String? id, String? state}) async => f.chats.textOut(address, words, at: at, mid: id, state: state);

  @override
  Future<Delivery> sendMine(Envelope envelope, {bool hubOnly = false, String? room, bool relay = true}) async {
    if (f.mine == null) return Delivery(envelope.id, tried: const ['no account here to send to']);
    return sendToOwn(f.board, f.self, envelope, hubOnly: hubOnly, room: room, own: f.own, relay: relay);
  }

  @override
  String get relay => f.hub.url;

  @override
  bool isMine(Peer peer) => peer.id == f.id && peer.key != null;

  @override
  Future<List<Held>> history({int? keptSince, int? keptBefore}) async => Friends.heldIn(f.chats.historyAnswer(keptSince: keptSince, keptBefore: keptBefore));

  @override
  Future<int> keepHistory(String address, List<PastRow> rows, {int? readAt, List<String?>? ids}) async {
    final j = Friends.rowsOf(rows, ids);
    return f.chats.keepHistory(address, UsernameChats.pastRows(j), readAt: readAt, ids: UsernameChats.pastIds(j));
  }

  @override
  Future<Map<String, int>?> readMarks() async => f.chats.readMarks();
  @override
  Future<bool> keepRead(String address, int at) async => f.chats.readUpTo(address, at);

  /// Each device of the account is listed by its name on the hub, which is its number here.
  @override
  ({String device, String name})? get thisDevice => f.mine == null ? null : (device: f.device, name: 'Device ${f.device.substring(0, 6)}');
  @override
  Future<String?> vouch(String device, String hub) async => device == hub ? 'Device ${device.substring(0, device.length < 6 ? device.length : 6)}' : null;
  @override
  Future<List<String>?> listedDevices() async => null;

  @override
  Future<void> rowState(int id, String state) async => f.chats.textState(id, state);
  @override
  Future<void> dropRow(int id) async => f.chats.dropRow(id);
  @override
  Future<int?> storeIn(String address, String words, int at, {bool fresh = true, String? id}) async => f.chats.textIn(address, words, at, fresh: fresh, mid: id).at;

  @override
  Listenable get changed => f._bump;

  @override
  Future<bool> probe() async => true;

  @override
  bool waitingAtRelay(String id) => f.hub.waitingFor.contains(id);
}

/// Makes [a] and [b] friends as people do: [a] adds [b] by username, [b] accepts the request. Each step timed.
Future<void> befriend(LiveFriend a, LiveFriend b, {Duration within = const Duration(seconds: 60)}) async {
  final t0 = DateTime.now();
  await a.buddies.add(b.username);
  await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request from @${a.username} (${a.relay.code}) never reached @${b.username} (${b.relay.code}); ${b.relay.code} hellos: ${b.hellos.length}, ${a.relay.code} refused: ${a.hub.refusedWhy[b.id]}', within: within);
  print('request ${a.relay.code}→${b.relay.code}: ${DateTime.now().difference(t0).inMilliseconds} ms');
  final t1 = DateTime.now();
  await b.buddies.accept(b.buddies.requests.singleWhere((r) => r.id == a.id));
  await until(() => a.buddies.byId(b.id)?.state == 'yes', () => 'the yes from @${b.username} never reached @${a.username}: ${a.buddies.byId(b.id)?.state}', within: within);
  print('yes ${b.relay.code}→${a.relay.code}: ${DateTime.now().difference(t1).inMilliseconds} ms');
  // Friends reads who its friends are again as the list changes (a moment after: Friends._changed).
  await until(() => a.friends.isFriend('@${b.username}') && b.friends.isFriend('@${a.username}'), () => 'Friends never took them as friends', within: const Duration(seconds: 10));
}
