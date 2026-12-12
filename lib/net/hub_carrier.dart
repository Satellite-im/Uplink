import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uplink_crypto/signer.dart';

import '../relay_host/address.dart';
import 'carrier.dart';
import 'crypto.dart';
import 'hub_link.dart';
import 'hub_pass.dart';
import 'moves.dart';
import 'tunnel/tunnel.dart' show Tunnel;

export 'package:uplink_crypto/signer.dart';

// NetSigner and KeysSigner are in uplink_crypto (signer.dart) since 2026-12-10, where a plugin's review signature
// reaches them too; exported from here so the app's imports stand.

/// What a relay says of itself in its hub's hello (relay/lib/federation.dart `card`; docs/OPEN_NETWORK.md, section 4):
/// its own name and key, the address it is known by where it claims one, the relay it stays linked to where it has no
/// address of its own, and whether it talks to other relays. A relay from before says none of it.
class HubRelay {
  const HubRelay({required this.id, required this.key, this.url, this.via, this.fed = false});

  /// The relay's name (NetCrypto.idOf its key) and its public key in base64.
  final String id;
  final String key;

  /// Its hub's address as other relays know it; null where it claims none.
  final String? url;

  /// The public relay it stays linked to, for one with no address of its own (hosted from an app).
  final String? via;

  /// Whether it passes packets to other relays and asks them who someone is.
  final bool fed;

  /// What [said] says, where it is a relay's name and the key the name is made from; null otherwise.
  static HubRelay? from(Object? said) {
    if (said is! Map) return null;
    final id = said['id'], key = said['key'], url = said['url'], via = said['via'];
    if (id is! String || key is! String) return null;
    try {
      final k = base64Decode(key);
      if (k.length != 33 || NetCrypto.idOf(k) != id) return null;
    } catch (_) {
      return null;
    }
    String? hub(Object? x) => x is String && x.length <= 200 && RegExp(r'^wss?://[^\s?#@]+/hub$').hasMatch(x) ? x : null;
    return HubRelay(id: id, key: key, url: hub(url), via: hub(via), fed: said['fed'] == true);
  }

  /// Whether the hub that said [hello] is the relay [address] names: its card names that relay, and its `relaySig` is
  /// that relay's key's signature over `ghost-hub relay v1 `, the hub's number and the place dialled (the node id, or
  /// the relay's name in memory: [GhostRelayAddress.signedHost]; relay/lib/federation.dart, signReached). A copy of
  /// another relay's card proves nothing without the key (found in the third review, 2026-11-23).
  static bool proves(Map hello, GhostRelayAddress address) {
    final relay = from(hello['relay']), sig = hello['relaySig'], nonce = hello['hello'];
    if (relay == null || relay.id != address.relay || sig is! String || nonce is! String) return false;
    try {
      final message = [...utf8.encode('ghost-hub relay v1 '), ...NetCrypto.unhex(nonce), ...utf8.encode(address.signedHost.toLowerCase())];
      return NetCrypto.verify(base64Decode(relay.key), message, base64Decode(sig));
    } catch (_) {
      return false;
    }
  }
}

/// Something that happened in a room: who is in it on joining, then who came and went.
class RoomEvent {
  const RoomEvent(this.room, {this.members, this.came, this.went, this.closed = false, this.replaced = false, this.putOut = false});
  final String room;

  /// Who is in the room, said on joining it; or who came; or who went. One of them at a time.
  final List<String>? members;
  final String? came;
  final String? went;

  /// The route was lost: nobody in the room can be reached by it until it is joined again.
  final bool closed;

  /// With [closed]: the route was not lost but taken, by another connection of this same device (the hub's 4409: a
  /// second window of the app, GMFB-47). A call is left for it, not mended (VoiceSession).
  final bool replaced;

  /// Put out of the room by the relay: an admins-only room whose admin list no longer names this install. It is not
  /// joined again.
  final bool putOut;
}

/// The route through a server's hub (relay/lib/hub.dart): this install dials out to it and is found there by its
/// name. It is the one that works between any two networks today, and the one a peer-to-peer route is meant to
/// take the place of (Matt, 2026-11-14: "for right now we can use our servers ... but in the future id like to be
/// able to use a P2P decentralized relay").
///
/// A packet for someone who is not connected is kept by the hub and handed over when they next are. The hub sees
/// names and sizes, never contents. It also keeps rooms ([join]), which a voice room and a group are made on.
class HubCarrier implements Carrier, QuietSender {
  HubCarrier({required this.url, required this.signer, Duration? retry, HubDial? dial, DateTime Function()? now})
      : _retry = retry ?? const Duration(seconds: 3),
        _dial = dial ?? dialHub,
        _now = now ?? DateTime.now;

  /// What [signedInAt] and [heardAt] are read from: the time, or a test's clock.
  final DateTime Function() _now;

  /// When the connection now up signed in (its `ok`), and when anything last came on it, in milliseconds; 0 before the
  /// first. A frame that came after a moment proves the connection was alive then: the relay's frames to this app come in
  /// order on it, so whatever the relay put on it before that frame came first (lib/net/ledger.dart).
  int signedInAt = 0, heardAt = 0;

  /// When the relay last started, by this device's clock, as it said at the last sign-in (`since`, with its `now`): what
  /// it kept for someone before then went with the restart (relay/lib/hub.dart). 0 where it didn't say (a relay from
  /// before).
  int relayStartedAt = 0;

  /// How many packets the relay said it was keeping for this account as it signed in last (`held`): what it hands over
  /// first, on this connection. 0 before the first sign-in. A connection let go of before all of them have come loses
  /// what it was written and never read (lib/net/homes.dart, Homes.moveTo, waits for them).
  int heldAtSignIn = 0;

  /// Whether this install asked to be told when [id] comes and goes ([watch]): only then does [here] say anything of
  /// them.
  bool watching(String id) => _watched.contains(id);

  /// Which of its identity's devices this install is, said in the hello (Net.start sets it): a phone and its computer
  /// can be here at once under one identity, each handed what is sent to it (relay/lib/hub.dart). Empty, as an app
  /// from before said nothing: then another such connection takes this one's place.
  static String device = '';

  /// The hub's address: `wss://satellite.im/hub`.
  final String url;
  final NetSigner signer;
  final Duration _retry;

  /// How the hub is reached (hub_link.dart): a WebSocket to [url] where nothing else was given.
  final HubDial _dial;

  static const greeting = 'ghost-hub v1 ';

  /// What is signed to a hub that takes it (relay/lib/hub.dart greetingV2; found in the review of relays that talk,
  /// 2026-11-23): these words, the host this app dialled ([hostOf], its length first), then the hub's number. A v1
  /// signature says nothing of where it was made, so a relay this app was pointed at, or asked a name of, could pass the
  /// number of this app's own relay along and sign in there as this app with the answer; a v2 one is good only at a
  /// relay reached by that host, and a relay that has seen this account sign in with v2 takes no v1 from it again.
  static const greetingV2 = 'ghost-hub v2 ';

  /// The host a v2 sign-in names for [url]: lower case, with its port where it is not the scheme's own. For a relay
  /// hosted from someone's app (`ghost-relay://…`, lib/relay_host/address.dart), the node id of the device it is
  /// dialled at over Direct, which the direct network's handshake proves, or for the app it runs in its own name.
  static String hostOf(String url) {
    final hosted = GhostRelayAddress.parse(url);
    if (hosted != null) return hosted.signedHost;
    final u = Uri.parse(url);
    final usual = u.scheme == 'wss' ? 443 : 80;
    final host = u.host.toLowerCase();
    final shown = host.contains(':') ? '[$host]' : host;
    return u.hasPort && u.port != usual ? '$shown:${u.port}' : shown;
  }

  /// What is signed with v2 to the hub reached at [host], for its number [nonce].
  static List<int> signedV2(String host, List<int> nonce) {
    final bytes = utf8.encode(host);
    return [...utf8.encode(greetingV2), bytes.length.clamp(0, 255), ...bytes.take(255), ...nonce];
  }

  @override
  String get id => 'hub';
  @override
  String get name => 'Relay server';
  @override
  String get about => 'Through a server on the internet. Works between any two networks; the server sees who talks to whom, never what is said.';
  /// The longest packet the hub's route carries in one piece (the hub itself takes 64 KiB, with its own header). The
  /// direct route holds to the same (p2p/p2p_carrier.dart), so a packet made for one fits the other.
  static const maxPacket = packetMost;

  @override
  CarrierTraits get traits => const CarrierTraits(maxPacket: maxPacket);
  @override
  final ValueNotifier<CarrierState> state = ValueNotifier(CarrierState.off);
  @override
  String? problem;

  final _arrived = StreamController<Arrived>.broadcast();
  final _rooms = StreamController<RoomEvent>.broadcast();
  final _roomPackets = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  final _handles = StreamController<Map<String, dynamic>>.broadcast();
  @override
  Stream<Arrived> get arrived => _arrived.stream;

  /// Who came and went in the rooms this install is in.
  Stream<RoomEvent> get roomEvents => _rooms.stream;

  /// What the others in a room sent to it.
  Stream<({String room, String from, Uint8List bytes})> get roomPackets => _roomPackets.stream;

  /// Reactions in rooms (relay/lib/hub.dart toRoomReaction), apart from other room packets.
  final _roomReactions = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  Stream<({String room, String from, Uint8List bytes})> get roomReactions => _roomReactions.stream;

  /// Whether the relay server connected to takes reactions as a packet of their own ([sendReaction]); a server from
  /// before keeps them as an ordinary kept packet instead.
  bool takesReactions = false;

  /// The relay keeps admins-only rooms (relay/lib/hub.dart `ro.only`), as its hello says (`adm`).
  bool takesAdminsOnly = false;

  /// The relay leaves a packet nobody wrote out of a closed app's check (relay/lib/hub.dart `toPeerQuiet`), as its
  /// hello says (`quiet`; GMFB-132).
  bool takesQuiet = false;

  /// The relay hands a packet to one in a room alone (relay/lib/hub.dart `toRoomOne`), as its hello says (`one`): a
  /// newcomer is greeted that way, and this app says it greets so, which lets it into rooms past 64 (Matt, 2026-12-09:
  /// "Some servers can easily have 500+ users online at once").
  bool takesRoomOne = false;

  /// Sends a packet to [to] alone of those in a room this install is in, handed to them as anything said in the room is.
  void sendRoomTo(String room, String to, Uint8List packet) {
    if (!_ready || !_joined.containsKey(room)) throw CarrierError('not in that room');
    _ws?.say([9, ...NetCrypto.unhex(room), ...NetCrypto.unhex(to), ...packet]);
  }

  /// Sends a reaction to a room this install is in, kept for whoever comes later (relay/lib/hub.dart toRoomReaction).
  void sendReaction(String room, Uint8List packet) {
    if (!_ready || !_joined.containsKey(room)) throw CarrierError('not in that room');
    _ws?.say([4, ...NetCrypto.unhex(room), ...packet]);
  }

  /// What the server's keeper of handles says to this install (relay/lib/handles.dart): every message that starts
  /// `{"dir": …}`. lib/me/me.dart listens.
  Stream<Map<String, dynamic>> get handles => _handles.stream;

  /// What the relay says of home records (relay/lib/federation.dart): its answers to `home` and `home?`, apart from
  /// the handles' own. lib/net/homes.dart listens.
  final _homes = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get homes => _homes.stream;

  /// What the relay said of itself in its hello, at the last sign-in; null from a relay from before.
  HubRelay? relay;

  /// Whether the relay said, in its last hello, that it runs in someone's app (relay/lib/hub.dart `hosted`;
  /// lib/relay_host): whoever runs it sees which installs talk and when, and it is up only while their app is.
  bool hosted = false;

  /// Whether the relay asks for a pass phrase (relay/lib/hub.dart `pass`), as its last hello said.
  bool asksPass = false;

  /// The pass phrase for this relay, where the person gave one (the routes keep it: lib/net/net.dart); asked each time
  /// the relay asks for one, so a phrase given since is the one used. Nothing of it is said but a proof made for the one
  /// connection ([HubPass]).
  String? Function()? pass;

  /// Why the relay refused this app's pass phrase at the last sign-in, where it did: `needed` (none given), `wrong`, or
  /// `busy` (too many wrong ones lately, from here, or from strangers while this install is new there). The route then
  /// waits, and is not tried again by itself: a phrase wrong a minute ago is wrong now, and each try would cost this
  /// device more waiting ([nudge] tries again once one is given); after `busy`, as long as the relay says, or
  /// [passBusyWait]. Null once it signs in.
  String? passRefused;
  static const passBusyWait = Duration(minutes: 10);

  /// How long the route waits after the last `busy`, before it asks again; null otherwise.
  Duration? passBusyFor;

  /// What is said first at every sign-in, before anything else can be sent: this account's home record and its
  /// friends' (lib/net/homes.dart), so the relay can route from the first packet on.
  List<Map<String, Object?>> Function()? onSignIn;

  /// The names whose last packet the relay passed on to another relay (`fed` in its answer), and those it did not.
  final Set<String> _crossed = {};
  final Map<int, String> _sentTo = {};

  /// Whether the last packet sent to [id] was passed by this relay to another relay (or is kept for one): false where
  /// it was only kept here, as for someone who lives here.
  bool passedOn(String id) => _crossed.contains(id);

  /// Told each time the relay only kept a packet here for [id], not here and not passed to another relay: for
  /// someone who lives on another relay it means the relay no longer holds their home record (lib/net/homes.dart
  /// says it again).
  void Function(String id)? onKeptHere;

  /// Told when the relay passed nothing on because it holds no record of this account's naming it (`nak` `home`):
  /// lib/net/homes.dart gives it again.
  void Function()? onNoHome;

  /// The names whose last packet waits on this relay for their relay to be reached (`waiting` in its answer): what is
  /// written to them is not sent again as often meanwhile (lib/friends/friends.dart).
  final Set<String> waitingFor = {};

  /// Why the relay refused the last packet to each name it refused, in words to show; gone once one is taken.
  final Map<String, String> refusedWhy = {};

  /// Takes a packet another connection of this install's brought, as though this route had: what another relay was
  /// keeping for this install, handed over while that relay was asked something (lib/net/relay_ask.dart), or signed in
  /// at before a move to it (lib/net/homes.dart, Homes.moveTo), with the device of the account's that sent it where
  /// that relay vouched for one.
  void adopt(String from, Uint8List bytes, {String? device}) => _arrived.add(Arrived(id, bytes, from: from, device: device));

  /// Says something to the keeper of handles; false where the route is not up.
  bool sayHandles(Map<String, Object?> what) {
    final ws = _ws;
    if (ws == null || !_ready) return false;
    ws.say(jsonEncode(what));
    return true;
  }

  /// The names, of those asked about ([watch]), that are connected to the hub now.
  final ValueNotifier<Set<String>> here = ValueNotifier(const {});

  /// Of those [here], the ones with the app put away (relay/lib/hub.dart's `away`).
  final ValueNotifier<Set<String>> away = ValueNotifier(const {});

  /// Of those [here], the ones who chose Busy (relay/lib/hub.dart's `busy`; GMFB-34).
  final ValueNotifier<Set<String>> busy = ValueNotifier(const {});

  /// When each of those asked about was last using the app, where the hub knows (`went`, `seen`, `away`).
  final Map<String, DateTime> seen = {};

  /// Goes up whenever [here], [away] or [seen] changes: the one thing a face's presence listens to.
  final ValueNotifier<int> presence = ValueNotifier(0);

  bool _awayNow = false;

  /// This app put away (true) or in use (false), told to the hub so friends watching see it; said again after every
  /// sign-in (Matt, 2026-11-17: "presense sensing ... for users who have signed up for a username").
  bool get awayNow => _awayNow;
  set awayNow(bool value) {
    if (value == _awayNow) return;
    final was = _awaySaid;
    _awayNow = value;
    if (_ready && _awaySaid != was) _ws?.say(jsonEncode({'away': _awaySaid}));
  }

  /// How this person chose to be shown (GMFB-34): 'online', 'away', 'busy' or 'invisible'. Away is said as the app put
  /// away, whatever it is doing; busy and invisible are the hub's own (`mode`), said with every hello too, so someone
  /// invisible never shows as come.
  String get mode => _mode;
  String _mode = 'online';
  set mode(String value) {
    final m = const {'online', 'away', 'busy', 'invisible'}.contains(value) ? value : 'online';
    if (m == _mode) return;
    final wasAway = _awaySaid;
    _mode = m;
    if (!_ready) return;
    _ws?.say(jsonEncode({'mode': _hubMode}));
    if (_awaySaid != wasAway) _ws?.say(jsonEncode({'away': _awaySaid}));
  }

  /// What the hub is told: away where the app is put away or the person chose Away; and of the modes only busy and
  /// invisible, online for the rest.
  bool get _awaySaid => _awayNow || _mode == 'away';
  String get _hubMode => _mode == 'busy' || _mode == 'invisible' ? _mode : 'online';

  /// The link helpers the hub named as this app last signed in to it (relay/lib/hub.dart `helpers`, from
  /// `GHOST_LINK_HELPERS`): what the direct route's node is given (lib/net/p2p). At most [mostHelpers], each an https
  /// address of at most [longestHelper] characters. Empty until the app has signed in, and where the hub names none.
  /// Set anew at every sign-in, so whoever listens is told each time the hub has said, changed or not; a lost
  /// connection leaves them as they were, since that is when they are needed.
  ValueListenable<List<String>> get helpers => _helpers;
  final ValueNotifier<List<String>> _helpers = ValueNotifier(const []);
  static const mostHelpers = 4;
  static const longestHelper = 200;

  HubLink? _ws;
  bool _wanted = false;
  bool _ready = false;

  /// Connections this app let go of after they had signed in ([_drop]), each until it ends: its packets are still
  /// taken ([_said]). The relay had written them to this device and said so to whoever sent them, and holds them no
  /// longer; dropped with the connection, they were lost for good (Matt, 2026-12-07: "often times when i chat on mobile
  /// and then switch to desktop a bunch of the messages are missing"). No more than [mostLate], the oldest let go
  /// first; none once the route is stopped.
  final Set<HubLink> _late = {};
  static const mostLate = 4;

  // The next try at connecting; the number the last packet went with; and how many tries have failed in a row.
  Timer? _again;
  int _seq = 0;
  int _tries = 0;

  /// Packets sent and not yet answered by the hub, by the number each went with ([_seq]).
  final Map<int, Completer<Handed>> _sent = {};

  // The names asked about ([watch]), and the rooms joined and looked at, each with its token: all said again on
  // every sign-in.
  final Set<String> _watched = {};
  final Map<String, String> _joined = {};
  final Map<String, String> _looked = {};
  final _looks = StreamController<({String room, List<String> members})>.broadcast();

  /// The relay's TURN server for calls, with a username and password good for a day, as the hub handed it out with the
  /// last room joined (relay/lib/turn.dart): an RTCIceServer entry. Null where the hub has none (or is from before).
  Map<String, Object>? callRelay;

  /// Who is in each room this install looks at ([look]), as the hub last said.
  final Map<String, List<String>> looking = {};

  /// Who is in a room looked at, each time that changes.
  Stream<({String room, List<String> members})> get looks => _looks.stream;

  /// Asks to be told who is in [room] without joining it: a voice channel's list. Asked again by itself after the
  /// route is lost and comes back. [token] is the room's own: a wrong one is told nothing.
  void look(String room, String token) {
    _looked[room] = token;
    if (_ready) _ws?.say(jsonEncode({'look': room, 'token': token}));
  }

  /// Stops being told who is in [room].
  void unlook(String room) {
    looking.remove(room);
    if (_looked.remove(room) != null && _ready) _ws?.say(jsonEncode({'unlook': room}));
  }

  /// Joins the hub has not answered yet, by room.
  final Map<String, Completer<List<String>>> _joining = {};

  @override
  Future<void> start() async {
    if (_wanted) return;
    _wanted = true;
    _connect();
  }

  /// The app has come back to the screen (Matt, 2026-11-16: "fix delivery"): a connection that is down is tried now,
  /// not at the end of its wait, and one held while the app was away for [stale] or longer is asked whether it is
  /// there ([alive]), since the phone may have let it die without saying so (the relay server would hand it messages
  /// that go nowhere). One that does not answer in [nudgeWait] is made again; one that answers is kept. It was made
  /// again whatever its state, and what the relay had written on it and the app had not read yet went with it (Matt,
  /// 2026-12-07: "a bunch of the messages are missing").
  void nudge({Duration away = Duration.zero, Duration stale = const Duration(seconds: 45)}) {
    if (!_wanted) return;
    // Refused for its pass phrase: waits for one to be given ([passAgain]), not for the app to come back.
    if (passRefused != null && _ws == null) return;
    final ws = _ws;
    if (ws == null) {
      _again?.cancel();
      _tries = 0;
      unawaited(_connect());
      return;
    }
    if (away < stale || _nudging) return;
    _nudging = true;
    unawaited(alive(within: nudgeWait).then((there) {
      _nudging = false;
      // Answered; or stopped meanwhile; or another connection is held by now, made for something else.
      if (there || !_wanted || (_ws != null && !identical(_ws, ws))) return;
      if (passRefused != null && _ws == null) return;
      // No answer: let go where it is still held, and dialled now where it ended while it was asked.
      _again?.cancel();
      _tries = 0;
      if (_ws != null) _drop('made again after the app was away');
      unawaited(_connect());
    }));
  }

  /// Whether a connection held through a long time away is being asked if it is there ([nudge]): one asking at a time.
  bool _nudging = false;

  /// How long a connection held through a long time away has to answer before it is made again ([nudge]).
  @visibleForTesting
  static Duration nudgeWait = const Duration(seconds: 3);

  /// Whether the relay answers on the connection held now: it is said `{"ping": n}` and has [within] to say
  /// `{"pong": n}` back on that same connection (relay/lib/hub.dart). False where no connection is signed in, where it
  /// ends or is let go first, and where no answer comes in time: a connection the phone let die without saying so reads
  /// open for up to a minute more, and what is written to it meanwhile goes nowhere. Asking changes nothing: whoever
  /// asked decides what to do ([nudge]; the account's own room, lib/net/own_room.dart).
  ///
  /// [rooms]: whoever keeps this connection's rooms is asked instead, by the way the rooms' packets go: the relay
  /// itself, or the rooms' relay where it has one ([roomsAt]). It is asked who is in a room made up for the asking
  /// (`look`, which nobody is in) and answers that nobody is. Its answer says it has taken everything this connection
  /// said of rooms before the asking, which the relay's own answer can't: a relay passes a room's packet on to the
  /// rooms' relay and answers a ping itself, whether or not the link between them still carries anything. Where this
  /// app already looks at about as many rooms as the relay lets a connection look at, those asked about and not yet
  /// answered among them ([mostLooks]), the relay itself is asked.
  Future<bool> alive({Duration within = const Duration(seconds: 5), bool rooms = false}) {
    final ws = _ws;
    if (ws == null || !_ready) return Future.value(false);
    final room = rooms && _looked.length + _asked.values.where((a) => a.room).length < mostLooks;
    final name = room ? NetCrypto.hex(NetCrypto.randomBytes(16)) : '${_pinged = (_pinged + 1) & 0x7fffffff}';
    final done = Completer<bool>();
    final timer = Timer(within, () {
      if (_asked.remove(name) == null) return;
      if (room && identical(_ws, ws)) ws.say(jsonEncode({'unlook': name}));
      if (!done.isCompleted) done.complete(false);
    });
    _asked[name] = (ws: ws, done: done, timer: timer, room: room);
    ws.say(jsonEncode(room ? {'look': name, 'token': NetCrypto.hex(NetCrypto.randomBytes(32))} : {'ping': _pinged}));
    return done.future;
  }

  /// How many rooms this app looks at, with those the rooms' keeper is being asked about ([alive]), before an asking
  /// goes to the relay itself: under the 200 a relay lets one connection look at (relay/lib/hub.dart maxLooks), past
  /// which it answers nothing.
  static const mostLooks = 150;

  /// Askings not answered yet ([alive]), each with the connection it was said on: by the number a ping went with, or
  /// by the room the rooms' keeper was asked about.
  final Map<String, ({HubLink ws, Completer<bool> done, Timer timer, bool room})> _asked = {};
  int _pinged = 0;

  /// The relay, or the rooms' keeper, answered the asking [name] on [ws].
  void _answered(HubLink ws, String name, {bool room = false}) {
    final a = _asked[name];
    if (a == null || a.room != room) return;
    _asked.remove(name);
    a.timer.cancel();
    if (room) ws.say(jsonEncode({'unlook': name}));
    if (!a.done.isCompleted) a.done.complete(identical(a.ws, ws));
  }

  /// The connection is made again at once, wherever the route stood: the way out changed (through another relay, through
  /// Tor, or neither: lib/net/tunnel/tunnel.dart), and the one held went the old way. [why] is said to the rooms.
  void redial(String why) {
    if (!_wanted) return;
    _again?.cancel();
    _tries = 0;
    if (_ws != null) _drop(why);
    unawaited(_connect());
  }

  /// A pass phrase was given (or changed) for this relay: tried at once, wherever the route stood.
  void passAgain() {
    passRefused = null;
    if (!_wanted) return;
    _again?.cancel();
    _tries = 0;
    if (_ws != null) _drop('made again with a pass phrase');
    unawaited(_connect());
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    _again?.cancel();
    _drop('stopped');
    // Stopped: nothing more is taken, from the connection just let go or from any let go before it.
    _late.clear();
    state.value = CarrierState.off;
  }

  /// Lets the connection go: everything waiting for an answer fails with [why], each room joined is said to be
  /// closed, and nobody is known to be here. Where it had signed in and the route goes on, the packets still to come
  /// on it are taken until it ends ([_late]).
  void _drop(String why, {bool replaced = false}) {
    final ws = _ws;
    if (ws != null && _ready && _wanted) {
      _late.add(ws);
      while (_late.length > mostLate) {
        _late.remove(_late.first);
      }
    }
    _ws = null;
    _ready = false;
    ws?.close().catchError((_) => null);
    for (final c in _sent.values) {
      if (!c.isCompleted) c.completeError(CarrierError(why));
    }
    _sent.clear();
    _sentTo.clear();
    // Whoever asked whether it was there is told it isn't; and no join's mark comes on it now.
    for (final a in _asked.values) {
      a.timer.cancel();
      if (!a.done.isCompleted) a.done.complete(false);
    }
    _asked.clear();
    for (final m in _marks.values) {
      m.again.cancel();
    }
    _marks.clear();
    _tried.clear();
    for (final c in _joining.values) {
      if (!c.isCompleted) c.completeError(CarrierError(why));
    }
    _joining.clear();
    for (final room in _joined.keys) {
      _rooms.add(RoomEvent(room, closed: true, replaced: replaced));
    }
    // Lost: nobody is known to be here until the hub says again.
    if (here.value.isNotEmpty || away.value.isNotEmpty || busy.value.isNotEmpty) {
      here.value = const {};
      away.value = const {};
      busy.value = const {};
      presence.value++;
    }
  }

  /// Dials the hub. Signing in follows in [_said], when the hub says hello.
  Future<void> _connect() async {
    if (!_wanted || _ws != null) return;
    // Refused for its pass phrase, wrong or not given: not dialled again, the route started anew or not, until one is
    // given ([passAgain]).
    if (passRefused == 'wrong' || passRefused == 'needed') {
      state.value = CarrierState.down;
      return;
    }
    state.value = CarrierState.connecting;
    final HubLink ws;
    try {
      ws = await _dial(url);
    } catch (e) {
      _lost('The relay server could not be reached');
      return;
    }
    if (!_wanted) {
      ws.close().catchError((_) => null);
      return;
    }
    _ws = ws;
    ws.said.listen((data) => _said(ws, data), onDone: () => _gone(ws), onError: (_) => _gone(ws), cancelOnError: true);
  }

  /// The connection [ws] ended; nothing where it is no longer the one in use, but that no more is waited for from it.
  void _gone(HubLink ws) {
    if (identical(_ws, ws)) {
      // Closed by the hub for a newer connection of this same device (relay/lib/hub.dart, 4409): a second window of the
      // app, started from the same folder (GMFB-47). Said to the rooms, so a call is left and not mended.
      _drop('the connection was lost', replaced: ws is HubLinkEnd && (ws as HubLinkEnd).closeCode == 4409);
      _lost('The connection to the relay server was lost');
    }
    _late.remove(ws);
  }

  /// The connection is down for [why]. Dialled again by itself: sooner at first, then every half minute; or once,
  /// after [again], for a refused pass phrase that was given too often (`busy`), and not at all for one that was wrong
  /// or not given ([passRefused]), until [nudge].
  void _lost(String why, {Duration? again}) {
    if (!_wanted) return;
    problem = why;
    state.value = CarrierState.down;
    _again?.cancel();
    if (passRefused != null) {
      if (again != null) _again = Timer(again, _connect);
      return;
    }
    // Sooner at first, then every half minute: a phone that is offline for hours does not hammer at it.
    final wait = _retry * (_tries < 4 ? 1 << _tries : 10);
    _tries++;
    _again = Timer(wait, _connect);
  }

  /// What the hub said on [ws]: bytes are a packet, by their first byte (1 to this account, 2 in a room, 4 a room's
  /// reaction); words are the hub's own, as JSON.
  ///
  /// From a connection this app has let go of, its packets are taken still, until it ends ([_late]); the hub's words on
  /// it are not, being about a connection that is no more.
  Future<void> _said(HubLink ws, Object data) async {
    final held = identical(_ws, ws);
    if (!held && !(data is List<int> && _late.contains(ws))) return;
    if (held && _ready) heardAt = _now().millisecondsSinceEpoch;
    if (data is List<int>) {
      if (data.length > 17 && data[0] == 1) {
        _arrived.add(Arrived(id, Uint8List.fromList(data.sublist(17)), from: NetCrypto.hex(data.sublist(1, 17))));
      } else if (data.length > 18 && data[0] == 7 && data.length > 18 + data[17]) {
        // What this account sent its own name, with the device that sent it, as the hub vouches (asked for with `stamp`
        // in the hello; relay/lib/hub.dart toPeerFromDevice): a history goes only to the device that asked (GMFB-53).
        final n = data[17];
        String? device;
        try {
          device = utf8.decode(data.sublist(18, 18 + n));
        } catch (_) {}
        _arrived.add(Arrived(id, Uint8List.fromList(data.sublist(18 + n)), from: NetCrypto.hex(data.sublist(1, 17)), device: device));
      } else if (data.length > 33 && data[0] == 2) {
        final room = NetCrypto.hex(data.sublist(1, 17));
        // A join's mark ([_settle]), which is no packet of anyone's.
        if (_markRooms.contains(room)) {
          _marked(ws, room);
          return;
        }
        _roomPackets.add((room: room, from: NetCrypto.hex(data.sublist(17, 33)), bytes: Uint8List.fromList(data.sublist(33))));
      } else if (data.length > 33 && data[0] == 4) {
        // A reaction in a room (relay/lib/hub.dart toRoomReaction): nothing but a reaction is taken from one.
        _roomReactions.add((room: NetCrypto.hex(data.sublist(1, 17)), from: NetCrypto.hex(data.sublist(17, 33)), bytes: Uint8List.fromList(data.sublist(33))));
      }
      return;
    }
    Map<String, dynamic> m;
    try {
      m = (jsonDecode(data as String) as Map).cast<String, dynamic>();
    } catch (_) {
      return;
    }
    if (m['hello'] is String && !_ready) {
      takesReactions = m['react'] == true;
      takesAdminsOnly = m['adm'] == true;
      takesQuiet = m['quiet'] == true;
      takesRoomOne = m['one'] == true;
      relay = HubRelay.from(m['relay']);
      hosted = m['hosted'] == true;
      asksPass = m['pass'] == true;
      // The relay's onion address, where it has one: through Tor it is reached there from now on (tunnel.dart).
      Tunnel.instance.learnOnion(Uri.tryParse(url)?.host ?? '', m['onion']);
      // A hosted relay's address names the relay: another answering there is not signed in to (found in the second
      // review, 2026-11-23: nothing checked it).
      final named = GhostRelayAddress.parse(url);
      if (named != null && !HubRelay.proves(m, named)) {
        _drop('wrong relay');
        _lost(wrongRelayWords);
        return;
      }
      // The hub's number, signed: only the holder of this install's key connects under its name. To a hub that takes
      // it, bound to the host dialled ([greetingV2]); to one from before, as ever.
      final v2 = m['v2'] == true;
      final nonce = NetCrypto.unhex(m['hello'] as String);
      final host = hostOf(url);
      final sig = await signer.sign(v2 ? signedV2(host, nonce) : [...utf8.encode(greeting), ...nonce]);
      // A hub that asks for a pass phrase is shown a proof of it for this connection ([HubPass]), where one was given;
      // with none it is told nothing, and says so.
      // Made with the relay's own salt; a hub that names none, or one that can't be, is given none.
      final phrase = asksPass ? pass?.call()?.trim() : null;
      final salt = m['salt'];
      String? proof;
      if (phrase != null && phrase.isNotEmpty && HubPass.saltOk(salt)) {
        try {
          proof = HubPass.proof(await HubPass.keyOf(phrase, salt as String), nonce, signer.id);
        } catch (_) {}
      }
      if (!identical(_ws, ws)) return;
      ws.say(jsonEncode({'id': signer.id, 'key': base64Encode(signer.publicKey), 'sig': base64Encode(sig), if (v2) 'v': 2, if (v2) 'host': host, if (device.isNotEmpty) 'device': device, if (device.isNotEmpty) 'stamp': true, 'one': true, if (_hubMode != 'online') 'mode': _hubMode, 'pass': ?proof}));
    } else if (m.containsKey('ok') && !_ready) {
      if (m['ok'] != true) {
        _drop('refused');
        final kind = m['pass'];
        if (kind is String) {
          // The pass phrase: not tried again by itself, but once a phrase is given (or, too many wrong lately, a while
          // on): each try with the same would be refused the same, and count.
          passRefused = kind;
          // Busy: as long as the relay says that try would wait (`"wait"`, seconds), a minute to an hour; ten minutes
          // where it doesn't say.
          final wait = m['wait'];
          final busyFor = wait is int && wait > 0 ? Duration(seconds: wait.clamp(60, 3600)) : passBusyWait;
          passBusyFor = kind == 'busy' ? busyFor : null;
          _lost(m['err'] is String ? m['err'] as String : 'This relay asks for a pass phrase.', again: kind == 'busy' ? busyFor : null);
          return;
        }
        // This identity started over with new keys elsewhere (docs/COMPROMISE_RECOVERY.md, sections 4 and 7): the relay
        // refuses it and says the move, which is taken where it checks (lib/net/moves.dart). Not tried again: every try
        // would be refused the same; the account's page says what to do.
        if (m['err'] == 'moved' && Moves.instance.take(m['move'], forOld: signer.id) != MoveTake.refused) {
          problem = 'This account started over with new keys on another device.';
          state.value = CarrierState.down;
          _again?.cancel();
          return;
        }
        _lost('The relay server refused this app: ${m['err'] ?? 'no reason given'}');
        return;
      }
      _ready = true;
      _tries = 0;
      problem = null;
      passRefused = null;
      passBusyFor = null;
      signedInAt = heardAt = _now().millisecondsSinceEpoch;
      final held = m['held'];
      heldAtSignIn = held is int && held > 0 ? held : 0;
      final relayNow = m['now'], since = m['since'];
      relayStartedAt = relayNow is int && since is int && since <= relayNow ? signedInAt - (relayNow - since) : 0;
      // Where this connection's rooms are, as the relay says it: a rooms' relay's address, or '' for the relay itself
      // (relay/lib/hub.dart; absent from a relay with no rooms' relay, or one from before). A join's `after` is from the
      // copy of the room it was told by, so the times kept for another place are forgotten here.
      final rooms = m['rooms'];
      final at = rooms is String && rooms.length <= 300 ? (rooms.isEmpty ? url : rooms) : null;
      if (at != roomsAt) {
        roomsAt = at;
        _joinedAt.clear();
      }
      // Said before anyone hears the route is up, so nothing can be sent ahead of it.
      try {
        for (final first in onSignIn?.call() ?? const <Map<String, Object?>>[]) {
          ws.say(jsonEncode(first));
        }
      } catch (_) {}
      // Before the route is up: whoever acts on its coming up has the helpers this hub names.
      final named = m['helpers'];
      _helpers.value = List.unmodifiable([
        if (named is List)
          for (final h in named.take(4 * mostHelpers))
            if (h is String && h.length <= longestHelper && h.startsWith('https://')) h,
      ].take(mostHelpers));
      state.value = CarrierState.up;
      if (_watched.isNotEmpty) ws.say(jsonEncode({'watch': _watched.toList()}));
      if (_awaySaid) ws.say(jsonEncode({'away': true}));
      if (_push != null) ws.say(jsonEncode({'push': _push}));
      for (final e in _joined.entries) {
        ws.say(jsonEncode({'join': e.key, 'token': e.value, 'ro': ?_readOnly[e.key], 'after': _afterFor(e.key)}));
      }
      for (final e in _looked.entries) {
        ws.say(jsonEncode({'look': e.key, 'token': e.value}));
      }
    } else if (m.containsKey('pong')) {
      // The relay is there ([alive]).
      _answered(ws, '${m['pong']}');
    } else if (m['dir'] is String) {
      // Home records have a listener of their own; a relay from before answers them "no such thing", if at all.
      final dir = m['dir'], about = m['about'];
      (dir == 'home' || dir == 'home?' || (dir == 'err' && (about == 'home' || about == 'home?')) ? _homes : _handles).add(m);
    } else if (m['moved'] is String && m.containsKey('move')) {
      // Someone this device wrote to started over with new keys (docs/COMPROMISE_RECOVERY.md, section 4): the relay
      // doesn't keep packets for the old id and says the move once a connection, which is taken where it checks.
      final old = m['moved'] as String;
      if (Moves.instance.take(m['move'], forOld: old) != MoveTake.refused) {
        waitingFor.remove(old);
        refusedWhy[old] = 'they started over with new keys';
      }
    } else if (m.containsKey('ack')) {
      final to = _sentTo.remove(m['ack']);
      if (to != null) {
        refusedWhy.remove(to);
        if (m['waiting'] == true) {
          waitingFor.add(to);
        } else {
          waitingFor.remove(to);
        }
        if (m['fed'] == true) {
          _crossed.add(to);
        } else {
          _crossed.remove(to);
          if (m['here'] != true) onKeptHere?.call(to);
        }
      }
      _sent.remove(m['ack'])?.complete(m['here'] == true ? Handed.passed : Handed.held);
    } else if (m.containsKey('nak')) {
      final to = _sentTo.remove(m['nak']);
      if (m['err'] == 'home') onNoHome?.call();
      final why = switch (m['err']) {
        'full' => 'their relay, or yours, is holding too much for them already',
        'far' => 'their relay can\'t be reached from yours',
        'refused' => 'their relay would not take it',
        'home' => 'your relay didn\'t know where you live yet; it has been told, and it goes again',
        'busy' => 'you have sent a lot to other relays just now; it goes again in a while',
        // They started over with new keys (docs/COMPROMISE_RECOVERY.md, section 4): the relay keeps nothing for the old
        // id, and says the move in a frame of its own.
        'moved' || 'retired' => 'they started over with new keys',
        _ => 'the relay server would not take it',
      };
      if (to != null) {
        waitingFor.remove(to);
        refusedWhy[to] = why;
        while (refusedWhy.length > 500) {
          refusedWhy.remove(refusedWhy.keys.first);
        }
      }
      _sent.remove(m['nak'])?.completeError(CarrierError(why));
    } else if (m['room'] is String && m['look'] is List) {
      final room = m['room'] as String;
      // The rooms' keeper is there ([alive]): its answer about a room made up for the asking, which is no room
      // looked at.
      if (_asked.containsKey(room)) {
        _answered(ws, room, room: true);
        return;
      }
      // Who is in a room this install looks at without being in it.
      final members = (m['look'] as List).cast<String>();
      looking[room] = members;
      _looks.add((room: room, members: members));
    } else if (m['room'] is String) {
      final room = m['room'] as String;
      // Of a room a join's mark is kept in ([_settle]): no room of anyone's. Refused there, no mark will come.
      if (_markRooms.contains(room)) {
        if (m['ok'] == false) _marks.remove(room)?.again.cancel();
        return;
      }
      if (m.containsKey('ok')) {
        final c = _joining.remove(room);
        if (m['ok'] == true) {
          final members = (m['members'] as List? ?? const []).cast<String>();
          if (m['ice'] is Map) callRelay = (m['ice'] as Map).cast<String, Object>();
          if (m['at'] is int) {
            // The time of this join, to ask from at the next: the route's own to keep, or whoever joined's ([join]).
            if (_asks.containsKey(room)) {
              _settle(ws, room, m['at'] as int);
            } else {
              _joinedAtLater(room, m['at'] as int);
            }
          }
          c?.complete(members);
          _rooms.add(RoomEvent(room, members: members));
        } else {
          _joined.remove(room);
          _asks.remove(room);
          c?.completeError(CarrierError(switch (m['err']) {
            'full' => 'that room is full',
            'admins only' => 'only the circle\'s admins can join this call',
            _ => 'the room would not let this app in',
          }));
        }
      } else if (m['came'] is String) {
        _rooms.add(RoomEvent(room, came: m['came'] as String));
      } else if (m['went'] is String) {
        _rooms.add(RoomEvent(room, went: m['went'] as String));
      } else if (m['out'] is String) {
        _joined.remove(room);
        _readOnly.remove(room);
        _asks.remove(room);
        _rooms.add(RoomEvent(room, putOut: true));
      }
    } else if (m['here'] is List) {
      // Who, of those asked about, is connected now; then each as they come and go. (A room's coming and going
      // names its room, and is the branch above.) With them, who has the app put away, and when those not here were
      // last there (a hub before 2026-11-17 says neither).
      final now = (m['here'] as List).cast<String>();
      here.value = {...here.value, ...now};
      away.value = {...away.value.where((id) => !now.contains(id)), ...((m['away'] as List?) ?? const []).cast<String>()};
      busy.value = {...busy.value.where((id) => !now.contains(id)), ...((m['busy'] as List?) ?? const []).cast<String>()};
      (m['seen'] as Map?)?.forEach((id, at) {
        if (at is num) seen['$id'] = DateTime.fromMillisecondsSinceEpoch(at.toInt());
      });
      presence.value++;
    } else if (m['came'] is String) {
      here.value = {...here.value, m['came'] as String};
      away.value = {...away.value}..remove(m['came']);
      busy.value = {...busy.value}..remove(m['came']);
      presence.value++;
    } else if (m['went'] is String) {
      final id = m['went'] as String;
      here.value = {...here.value}..remove(id);
      away.value = {...away.value}..remove(id);
      busy.value = {...busy.value}..remove(id);
      seen[id] = m['at'] is num ? DateTime.fromMillisecondsSinceEpoch((m['at'] as num).toInt()) : DateTime.now();
      presence.value++;
    } else if (m['away'] is String) {
      // Someone watched put the app away, or came back to it.
      final id = m['away'] as String;
      if (m['is'] == true) {
        away.value = {...away.value, id};
        if (m['at'] is num) seen[id] = DateTime.fromMillisecondsSinceEpoch((m['at'] as num).toInt());
      } else {
        away.value = {...away.value}..remove(id);
      }
      presence.value++;
    } else if (m['busy'] is String) {
      // Someone watched chose Busy, or stopped (GMFB-34).
      final id = m['busy'] as String;
      busy.value = m['is'] == true ? {...busy.value, id} : ({...busy.value}..remove(id));
      presence.value++;
    }
  }

  Map<String, Object?>? _push;

  /// How the hub may wake this app when something is held for it and it is closed: an iPhone's Apple push token
  /// (`{'apns': hex, 'sandbox': bool}`; relay/lib/pushes.dart). Said on every sign-in, so a hub that restarted or
  /// lost it hears it again; null tells it to forget.
  Map<String, Object?>? get push => _push;
  set push(Map<String, Object?>? value) {
    final had = _push;
    _push = value;
    final ws = _ws;
    if (_ready && ws != null && (value != null || had != null)) ws.say(jsonEncode({'push': value}));
  }

  /// A hub reaches anyone: someone who is not connected to it is kept for.
  @override
  bool reaches(Peer peer) => _ready;

  /// Hands [packet] to the hub for [peer]: passed on where they are connected, held for them where they aren't.
  /// Fails where the hub refuses it or says nothing for eight seconds.
  @override
  Future<Handed> send(Peer peer, Uint8List packet) => _send(peer, packet, quiet: false);

  /// Sent marked as nothing to read where the relay knows the mark ([takesQuiet]); as [send] where it doesn't.
  @override
  Future<Handed> sendQuiet(Peer peer, Uint8List packet) => _send(peer, packet, quiet: takesQuiet);

  Future<Handed> _send(Peer peer, Uint8List packet, {required bool quiet}) {
    final ws = _ws;
    if (ws == null || !_ready) throw CarrierError('not connected to the relay server');
    final seq = _seq = (_seq + 1) & 0x7fffffff;
    final head = ByteData(5)
      ..setUint8(0, quiet ? 8 : 1)
      ..setUint32(1, seq);
    final done = _sent[seq] = Completer<Handed>();
    _sentTo[seq] = peer.id;
    ws.say([...head.buffer.asUint8List(), ...NetCrypto.unhex(peer.id), ...packet]);
    return done.future.timeout(const Duration(seconds: 8), onTimeout: () {
      _sent.remove(seq);
      _sentTo.remove(seq);
      throw CarrierError('the relay server did not answer');
    });
  }

  /// Asks to be told when these names come and go ([here]).
  void watch(Iterable<String> ids) {
    final fresh = ids.where(_watched.add).toList();
    if (fresh.isNotEmpty && _ready) _ws?.say(jsonEncode({'watch': fresh}));
  }

  /// Joins a room, giving who is in it. It is joined again by itself after the route is lost and comes back.
  ///
  /// Asked before the relay server is connected (a circle's spaces are held as the app starts), the room is joined as
  /// soon as it is, as every room this install is in is on reconnecting, and this answers then (Matt, 2026-11-18: a
  /// circle's members' messages seen on no device: each room asked for too early was never joined, so nothing came
  /// from it and what was written in it went nowhere). Unanswered once connected, it stays asked for, and is asked again
  /// on the next connection.
  ///
  /// [ro]: a circle's read-only space's room, bound to its owner's key (relay/lib/hub.dart; lib/circles/welcome.dart),
  /// said with each join.
  ///
  /// [after] and [settled]: with either, the time this room is asked from is whoever joins it's to keep, not the
  /// route's ([recallJoinedAt] and [rememberJoinedAt] are never asked or told of it, nor does [joinSettles] count).
  /// [after] is asked at each join of the room, this one and each made again as the route signs in, and what it
  /// answers is said to the relay as it is (`after`: the relay hands over what the room kept since then; 0 for all it
  /// keeps); without it 0 is said. [settled] is told the relay's time of a join (the `at` of its answer) once
  /// everything the room kept for that join has come on the connection that joined ([_settle]): the time to ask from
  /// next. A join whose connection goes first is never told of, so its next asks from where the last one told of did.
  /// The account's own room is joined so (lib/net/own_room.dart).
  Future<List<String>> join(String room, String token, {Map<String, Object?>? ro, int Function()? after, void Function(int at)? settled}) {
    _joined[room] = token;
    if (ro != null) {
      _readOnly[room] = ro;
    } else {
      _readOnly.remove(room);
    }
    if (after != null || settled != null) {
      _asks[room] = (after: after, settled: settled);
    } else {
      _asks.remove(room);
    }
    final done = _joining[room] ??= Completer<List<String>>();
    final ws = _ws;
    if (ws == null || !_ready) return done.future;
    ws.say(jsonEncode({'join': room, 'token': token, 'ro': ?ro, 'after': _afterFor(room)}));
    return done.future.timeout(const Duration(seconds: 8), onTimeout: () {
      if (identical(_joining[room], done)) _joining.remove(room);
      throw CarrierError('the relay server did not answer');
    });
  }

  /// The relay's time as this device last joined each room (the `at` its join was told), and where it is kept across a
  /// restart: said as `after` on the next join, so the relay hands over what its room kept since then and not the
  /// month it keeps (relay/lib/hub.dart keptFor; Matt, 2026-12-05: "cache messages for up to 30 days on the relay so
  /// circles and spaces don't loose messages"). A room never joined here asks from the start of what is kept.
  final Map<String, int> _joinedAt = {};

  /// Where this connection's rooms are, as the relay said as it signed in: a rooms' relay's hub address, this relay's
  /// own, or null where it said nothing (a relay with no rooms' relay, or one from before 0.13.25's relay).
  String? roomsAt;
  int? Function(String room)? recallJoinedAt;
  void Function(String room, int at)? rememberJoinedAt;

  /// A few seconds' grace before the last join: what the room kept as this device came in is handed again rather than
  /// missed (a message taken twice is taken once, by its id).
  static const joinGrace = 5000;

  /// How long this device stays connected in a room before its join counts: what the room kept is handed over after the
  /// join's answer, and a connection lost before it was all written is handed it again on the next join.
  @visibleForTesting
  static Duration joinSettles = const Duration(seconds: 30);

  void _joinedAtLater(String room, int at) {
    final ws = _ws;
    Timer(joinSettles, () {
      if (!identical(_ws, ws) || !_ready || !_joined.containsKey(room)) return;
      _joinedAt[room] = at;
      rememberJoinedAt?.call(room, at);
    });
  }

  /// Forgets when [room] was last joined: its next join is handed all the room keeps (a space whose messages this
  /// device no longer holds).
  void forgetJoinedAt(String room) {
    _joinedAt.remove(room);
    if ((recallJoinedAt?.call(room) ?? 0) > 0) rememberJoinedAt?.call(room, 0);
  }

  int _afterFor(String room) {
    final asks = _asks[room];
    if (asks != null) {
      final at = asks.after?.call() ?? 0;
      return at < 0 ? 0 : at;
    }
    final at = _joinedAt[room] ?? recallJoinedAt?.call(room);
    return at == null || at <= joinGrace ? 0 : at - joinGrace;
  }

  /// The rooms whose time to ask from is whoever joined them's to keep ([join]'s `after` and `settled`), with what
  /// each was joined with.
  final Map<String, ({int Function()? after, void Function(int at)? settled})> _asks = {};

  /// Joins waiting for their mark ([_settle]), by the room the mark is kept in: the room joined, the connection it was
  /// joined on, the relay's time of the join, and the wait before a mark is kept there.
  final Map<String, ({String room, HubLink ws, int at, Timer again})> _marks = {};

  /// The rooms marks are kept in, of every room ever joined so here: nothing the relay says of one is a room's news.
  final Set<String> _markRooms = {};

  /// The rooms whose join has had its one try at a mark on the connection held now.
  final Set<String> _tried = {};

  /// How long a mark is waited for before one is kept ([_settle]).
  @visibleForTesting
  static Duration markWait = const Duration(seconds: 2);

  /// The room a join's mark is kept in, and its token ([_settle]): made from the room's own name and token, so only
  /// who could join the room can find them. For a room only its [owner] may come into ([join]'s `ro`, `only`), the
  /// mark's is the owner's alone as well, made from [base] and the owner's key as the relay checks
  /// (relay/lib/hub.dart adminsOnlyName): whoever learnt the room's token could otherwise take the mark's room, and no
  /// join of the room would ever be told its time again.
  @visibleForTesting
  static ({String room, String token, String? base}) markOf(String room, String token, {String? owner}) {
    final plain = NetCrypto.hex(NetCrypto.sha256(utf8.encode('uplink room mark v1 $room $token'))).substring(0, 32);
    final markToken = NetCrypto.hex(NetCrypto.sha256(utf8.encode('uplink room mark token v1 $room $token')));
    if (owner == null) return (room: plain, token: markToken, base: null);
    final owned = NetCrypto.hex(NetCrypto.sha256([...utf8.encode('ghost-adm|'), ...NetCrypto.unhex(plain), ...NetCrypto.unhex(owner)]).sublist(0, 16));
    return (room: owned, token: markToken, base: plain);
  }

  /// Has [join]'s `settled` told, once everything [room] kept for the join the relay timed [at] has come on [ws].
  ///
  /// The relay answers a join and then hands over what the room kept, only as fast as the connection takes it; what it
  /// is asked meanwhile it answers at once, ahead of what still waits (its answer to a ping too), and from a relay
  /// whose rooms are on another the two come by different ways. So no answer of the relay's says the handing over is
  /// done, and a time kept on the strength of one would leave what had not come yet never asked for again. A packet
  /// does say it: a connection is handed its packets in the order the relay took them up. So once the join is answered
  /// a second room is joined, made from the first's name and token ([markOf]), which keeps nothing but a mark, a packet
  /// of one byte. The mark was taken up after everything the first join is owed, and comes after it. Where none comes
  /// in [markWait] (none was kept there yet, or none in the month a room keeps, or the handing over is long), one is
  /// kept and asked for. It proves an order and nothing else, so whoever kept it, and whenever, it serves.
  ///
  /// One try for each room on a connection: a mark asked for before a later join of the same room would come ahead of
  /// what that join is owed.
  void _settle(HubLink ws, String room, int at) {
    final token = _joined[room];
    if (token == null || _asks[room]?.settled == null || !_tried.add(room)) return;
    final ro = _readOnly[room];
    final owner = ro != null && ro['only'] == true && ro['owner'] is String ? ro['owner'] as String : null;
    final mark = markOf(room, token, owner: owner);
    _markRooms.add(mark.room);
    void ask() => ws.say(jsonEncode({'join': mark.room, 'token': mark.token, if (owner != null) 'ro': {'base': mark.base, 'owner': owner, 'only': true}, 'after': 0}));
    ask();
    final again = Timer(markWait, () {
      if (!identical(_ws, ws) || !identical(_marks[mark.room]?.ws, ws)) return;
      ws.say([3, ...NetCrypto.unhex(mark.room), 1]);
      ask();
    });
    _marks[mark.room] = (room: room, ws: ws, at: at, again: again);
  }

  /// A mark came on [ws] from the room [markRoom]: the join waiting for it there, where it was made on this
  /// connection and this is still the one held, has been handed all it was owed.
  void _marked(HubLink ws, String markRoom) {
    final m = _marks[markRoom];
    if (m == null || !identical(m.ws, ws) || !identical(_ws, ws)) return;
    _marks.remove(markRoom);
    m.again.cancel();
    ws.say(jsonEncode({'leave': markRoom}));
    if (!_joined.containsKey(m.room)) return;
    try {
      _asks[m.room]?.settled?.call(m.at);
    } catch (_) {}
  }

  /// Whether [room] is one this route is in, or joins as soon as it signs in ([join]): not one left, refused or put
  /// out of.
  bool joins(String room) => _joined.containsKey(room);

  /// Leaves [room]; it is not joined again on reconnecting.
  void leave(String room) {
    _readOnly.remove(room);
    _asks.remove(room);
    final left = _joined.remove(room) != null;
    for (final e in _marks.entries.where((e) => e.value.room == room).toList()) {
      _marks.remove(e.key);
      e.value.again.cancel();
      if (_ready && identical(_ws, e.value.ws)) _ws?.say(jsonEncode({'leave': e.key}));
    }
    if (left && _ready) _ws?.say(jsonEncode({'leave': room}));
  }

  /// What each read-only room this install is in was joined with ([join]'s `ro`), to join it so again on reconnecting.
  final Map<String, Map<String, Object?>> _readOnly = {};

  /// Tells the relay a read-only room's newer admin list ([grants]: `gv`, `g`, `gs`), kept for the next join too.
  void anchorRoom(String room, Map<String, Object?> grants) {
    final ro = _readOnly[room];
    if (ro == null) return;
    _readOnly[room] = {...ro, ...grants};
    if (_ready) _ws?.say(jsonEncode({'anchor': room, ...grants}));
  }

  /// Sends a packet to everyone else in a room this install is in.
  ///
  /// [keep]: the hub keeps it too, sealed as it is, for whoever joins the room later (relay/lib/hub.dart toRoomKept):
  /// what a space's members wrote reaches a phone that was closed at the time.
  void sendRoom(String room, Uint8List packet, {bool keep = false}) {
    if (!_ready || !_joined.containsKey(room)) throw CarrierError('not in that room');
    _ws?.say([keep ? 3 : 2, ...NetCrypto.unhex(room), ...packet]);
  }
}
