import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:ghost_relay/circle_relays.dart' show CircleStore;
import 'package:ghost_relay/fed_dial.dart' show DialRefused;
import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/home_record.dart' show HomeBook;
import 'package:ghost_relay/host_limits.dart' as relay show HostLimits, HostUsage;
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/place.dart' show RelayPlace;
import 'package:ghost_relay/traffic.dart';
import 'package:ghost_relay/public_relays.dart' show PublicConfig, PublicStore;
import 'package:ghost_relay/ws_door.dart' show WireBudget, WireHold;

import '../account/account.dart' show AppAccountProfiles;
import '../net/home_record.dart' show canonicalHub;
import '../net/hub_carrier.dart';
import '../net/hub_link.dart';
import '../net/net.dart';
import '../net/relay_choice.dart' show tidyRelayAddress;
import '../net/p2p/node.dart';
import '../net/p2p/p2p.dart';
import '../platform_info.dart';
import '../sms.dart';
import 'address.dart';
import 'direct_link.dart' show DirectFrames;
import 'handover.dart';
import 'hosting.dart';
import 'lan_door.dart';
import 'public_share.dart';
import 'limits.dart';
import 'relay_stats.dart';
import 'zone_place.dart';

/// The file in the relay's folder [dir] that keeps its limits (lib/relay_host/limits.dart), and the month's count beside
/// it: read and written here, where the relay is.
File relayLimitsFile(Directory dir) => File('${dir.path}${PlatformInfo.pathSeparator}${HostLimits.fileName}');
File relayUsageFile(Directory dir) => File('${dir.path}${PlatformInfo.pathSeparator}${HostLimits.usageFileName}');

/// The limits kept in the relay's folder [dir]; null where none are, or they can't be read.
HostLimits? readRelayLimits(Directory dir) {
  try {
    final f = relayLimitsFile(dir);
    return f.existsSync() ? HostLimits.decode(f.readAsStringSync()) : null;
  } catch (_) {
    return null;
  }
}

/// Keeps [limits] in the relay's folder [dir]: written beside it first and moved over it, so a crash never leaves half.
void writeRelayLimits(Directory dir, HostLimits limits) {
  dir.createSync(recursive: true);
  final f = relayLimitsFile(dir), tmp = File('${f.path}.tmp');
  tmp.writeAsStringSync(limits.encode(), flush: true);
  tmp.renameSync(f.path);
}

/// The relay's own reading of [limits], the same JSON (relay/lib/host_limits.dart).
relay.HostLimits _forRelay(HostLimits limits) => relay.HostLimits.fromJson(limits.toJson())!;

/// This device's relay host (lib/relay_host/relay_host.dart): one where the device can host one (the Mac, Windows,
/// Linux, Android), none on an iPhone. On a computer it shares its relay with Uplink Relay (apps/relay), which may run
/// it instead where the person chose (lib/relay_host/handover.dart); a phone has no Uplink Relay.
RelayHosting? makeRelayHost() {
  if (!RelayHost.canHost) return null;
  if (PlatformInfo.isAndroid) return RelayHost();
  return RelayHost(handover: RelayHandover(folder: RelayHost.defaultFolder, side: RelaySide.app));
}

/// A relay hosted from the app (docs/OPEN_NETWORK.md, section 5; Matt, 2026-11-22: "i'd like everyone to be able to host
/// a relay from their client"): the same hub satellite.im runs (relay/lib/hub.dart), in the app.
///
/// - **Its own key and folder**, under the folder this copy of the app keeps everything in (`relay/`: on a computer
///   beside the app's store, on Android in the app's files): `relay-key.json` (its name to everyone), `homes.json`
///   (where its people said they live), `hub-v2.json` (who signs in the newer way). Nothing anyone said is written.
/// - **Small limits**, through the hub's own: 200 connections, 32 MB kept for people who are away (24 MB held for
///   them, 8 MB of what rooms keep), a budget of 16 MB for what connections hold on their way in and out, and the
///   federation's queue for its public relay 8 MB.
/// - **A pass phrase**, where the person sets one: the hub's own option (relay/lib/hub.dart, `pass`), asked of everyone
///   who uses it, this app included (in memory it gives the proof as anyone does).
/// - **Reached three ways:** by this app in memory ([dialHere]: a HubLink straight to a HubSocket, no socket); by
///   devices on the same network at `ws://address:port/hub` ([lanUrls]); and over Direct by anyone given its address
///   ([directUrl]), a hub connection on channel 1 to this device's node, with Direct on at both ends.
/// - **Linked to a public relay** (`via`, satellite.im's): it dials out as a relay with no address does and asks to stay
///   (relay/lib/federation.dart), so nothing needs to reach in; its people's home records name it
///   (`ghost-relay://<its name>?via=…`) and others reach them through that link. satellite.im doesn't take such links yet
///   ([viaLink] says so, as the public relay answered).
/// - **Up while the app runs:** on a computer as long as it is open; on Android while the app is in use (stopped a
///   minute after it is put away, started as it comes back). Stopping closes every connection (their apps see their
///   relay gone and try again by themselves) and loses what it kept in memory; what it keeps in its folder stays.
/// - **A circle relay, once its host set it up** (docs/CIRCLE_RELAYS.md, sections 1 and 2; Settings › Host Relay):
///   its limits in `limits.json` ([LimitsFile]) in place of the small ones. The disk the host gave is split 20/70/10
///   between rooms' history, Files spaces' files and DMs held for people away, each kept on the chosen drive (`held/`,
///   `files/`); every connection, Files and hops pass through the host's caps ([Traffic]), counted for the month in
///   `usage.json`; no new file is taken within 5% of a full drive. Its counts every [lookEvery] are [stats].
class RelayHost extends ChangeNotifier implements RelayHosting, PublicSharing, SharedWithUplinkRelay {
  RelayHost({
    String Function(String key)? read,
    void Function(String key, String value)? write,
    Future<String?> Function(String name)? secretRead,
    Future<void> Function(String name, String value)? secretKeep,
    Future<Directory?> Function()? folder,
    P2p? Function()? p2p,
    FedDial? viaDial,
    this.viaPorts = const {},
    this.viaPlain = false,
    String? via,
    InternetAddress? listenOn,
    Future<List<String>> Function()? addresses,
    bool? phone,
    Timer Function(Duration after, void Function() then)? timer,
    String Function()? hubUrl,
    Future<String?> Function(String url)? useRelay,
    Future<void> Function(String url)? moveBack,
    void Function(String url)? forgetHub,
    void Function()? passChanged,
    RelayPlace? Function()? zonePlace,
    bool Function()? routesDirect,
    this.handover,
    Future<List<DriveChoice>> Function()? drives,
  })  : _drives = drives,
        _read = read ?? Net.instance.recall,
        _write = write ?? Net.instance.remember,
        _secretRead = secretRead ?? Sms.instance.secretRead,
        _secretKeep = secretKeep ?? Sms.instance.secretKeep,
        _folder = folder ?? defaultFolder,
        _p2p = p2p ?? (() => Net.instance.p2p),
        _viaDial = viaDial ?? (_inTest ? _noVia : null),
        _zonePlace = zonePlace ?? (_inTest ? (() => null) : _zoneRelayPlace),
        // Under a test, this machine alone, at a port it is given: a test never opens a door to the network (a
        // computer's firewall would ask the person sitting at it).
        _listenOn = listenOn ?? (_inTest ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4),
        _addresses = addresses ?? (_inTest ? (() async => const ['127.0.0.1']) : lanAddresses),
        phone = phone ?? PlatformInfo.isAndroid,
        _timer = timer ?? Timer.new,
        _hubUrl = hubUrl ?? (() => Net.instance.hubUrl),
        _useRelay = useRelay ?? _netUseRelay,
        _moveBack = moveBack ?? ((url) => Net.instance.setHub(url)),
        _forgetHub = forgetHub ?? ((url) => Net.instance.remember('net_hub', url)),
        _passChanged = passChanged ?? (() => Net.instance.hub?.passAgain()),
        _routesDirect = routesDirect ?? (() => Net.instance.directOn),
        _defaultVia = via ?? Net.defaultHub;

  /// Whether this device can host a relay: a computer, or an Android phone. Not an iPhone (an app there is stopped as
  /// soon as it is put away, and may not listen for others), not a browser.
  static bool get canHost => !PlatformInfo.isWeb && (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux || PlatformInfo.isAndroid);

  static bool get _inTest => PlatformInfo.environment.containsKey('FLUTTER_TEST');

  /// Under a test, the public relay is never dialled unless the test says how: nothing leaves the machine by itself.
  static Future<HubSocket> _noVia(Uri url) => Future.error(const DialRefused('a test dials no relay it did not set up'));

  static Future<String?> _netUseRelay(String url) async => (await Net.instance.useRelay(url)).problem;

  final String Function(String key) _read;
  final void Function(String key, String value) _write;
  final Future<String?> Function(String name) _secretRead;
  final Future<void> Function(String name, String value) _secretKeep;
  final Future<Directory?> Function() _folder;
  final P2p? Function() _p2p;
  final FedDial? _viaDial;
  final InternetAddress _listenOn;
  final Future<List<String>> Function() _addresses;
  final Timer Function(Duration after, void Function() then) _timer;
  final String Function() _hubUrl;
  final Future<String?> Function(String url) _useRelay;
  final Future<void> Function(String url) _moveBack;
  final void Function(String url) _forgetHub;
  final void Function() _passChanged;
  final bool Function() _routesDirect;
  final Future<List<DriveChoice>> Function()? _drives;

  /// How this relay is shared with the other program that may run it (Uplink, or Uplink Relay: lib/relay_host/handover.dart):
  /// only the side the person chose runs it, holding the folder's lock while it does; the other hands it over at its next
  /// look. None: this one alone runs it, as before there was Uplink Relay.
  final RelayHandover? handover;

  /// The other side runs it now, as the person chose ([handover]): not a problem, so not [HostState.failed].
  @override
  bool get handedAway => _handedAway;
  bool _handedAway = false;

  @override
  bool get otherSideRuns => _handedAway && _otherRuns;
  bool _otherRuns = false;

  /// Whether Uplink Relay holds the lock now, noted at each look while it has the relay.
  Future<void> _lookAtRunner(RelayHandover seat) async {
    final runs = await seat.runner() == seat.side.other;
    if (runs != _otherRuns) {
      _otherRuns = runs;
      notifyListeners();
    }
  }

  /// How long the side the person moved it to waits for the other to let it go: the other's next look
  /// ([lookEvery]) and its stop.
  static const handoverWait = Duration(seconds: 15);

  /// The choices that move with the relay from one side to the other (with its pass phrase); its key and what it keeps
  /// are in the folder both use.
  static const movedKeys = [lanKey, portKey, viaKey, helpersKey, idKey];

  /// The last move ([RelayHandover.homeAt]) this side handed its choices over for, where it wasn't running it.
  static const givenKey = 'relay_host_given';

  /// Ports besides 443 the public relay may be dialled at, and whether `ws://` may be (a local relay, for a test).
  final Set<int> viaPorts;
  final bool viaPlain;

  /// Whether this is a phone, where it runs only while the app is in use.
  @override
  final bool phone;

  /// The public relay it stays linked to unless the person chose another: Uplink's own.
  final String _defaultVia;

  @override
  String get via {
    final chosen = canonicalHub(_read(viaKey));
    return chosen != null && chosen.endsWith('/hub') ? chosen : _defaultVia;
  }

  /// The choices it keeps (with the app's), and the secret: whether it is on, the local network's door and port, the
  /// relay this app used before it moved onto this one, the relay's name once known, the link helpers its people's
  /// direct links use, and the pass phrase.
  static const onKey = 'relay_host_on', lanKey = 'relay_host_lan', portKey = 'relay_host_port', beforeKey = 'relay_host_before', idKey = 'relay_host_id', helpersKey = 'relay_host_helpers', viaKey = 'relay_host_via', passKey = 'relay_host_pass';

  /// A circle relay's choices kept with the app's: the circles chosen (room hashes), what happened lately, and its limits
  /// where it has no folder to keep them in (under a test).
  static const circlesKey = 'relay_host_circles', activityKey = 'relay_host_activity', limitsKey = 'relay_host_limits';

  /// The port devices on the same network reach it at, unless the person chose another.
  static const defaultPort = 7787;

  /// Its limits (the hub's own settings): connections, what it keeps for people away and for rooms, and what
  /// connections hold together and each.
  static const maxConnections = 200, heldBytes = 24 << 20, roomKeepBytes = 8 << 20, wireMost = 16 << 20, wireEach = 4 << 20;

  /// What it keeps of who signs in and where people live: v2 keys (and new ones an hour, from everywhere), its own
  /// people's home records and others'.
  static const maxSignsV2 = 2000, newV2AnHourAll = 200, homesOwn = 1000, homesOthers = 1000;

  /// The local network's door ([LanDoor]): the most connections at it at once, all together and from one address, and
  /// how long one may take to finish its request before it is closed.
  static const doorMost = 64, doorEach = 8, doorThrough = 3, doorWait = Duration(seconds: 5);

  /// What waits for the public relay while it can't be reached.
  static const viaQueue = 8 << 20;

  /// How long after the app is put away a phone's relay stops.
  static const awayFor = Duration(minutes: 1);

  /// How often what it shows is looked at again while it runs (connections, the link to via, Direct).
  static const lookEvery = Duration(seconds: 2);

  /// Where it keeps its files: `relay/` under the folder this copy of the app keeps everything in (a computer's store
  /// folder; Android's files); in memory where there is none, and under a test.
  static Future<Directory?> defaultFolder() async {
    if (_inTest) return null;
    if (PlatformInfo.isAndroid) return Directory('${Directory.systemTemp.parent.path}/files/relay');
    final app = AppAccountProfiles.appFolder;
    return app == null ? null : Directory('$app${PlatformInfo.pathSeparator}relay');
  }

  /// This device's addresses on its local networks (IPv4, as the door listens), at most four: private ones on a network
  /// of its own ([lanAddressOk]), never a phone's mobile data (found in the second review, 2026-11-23: it listed those).
  static Future<List<String>> lanAddresses() async {
    try {
      final all = await NetworkInterface.list(includeLoopback: false, type: InternetAddressType.IPv4);
      return [for (final i in all) for (final a in i.addresses) if (lanAddressOk(i.name, a)) a.address].take(4).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Whether [a], on the network interface named [interface], is an address of a local network the door may be reached
  /// at: a private IPv4 address (10/8, 172.16/12, 192.168/16), on an interface that isn't a phone's mobile data
  /// (Android's rmnet, ccmni and pdp, and the clat and v4- ones made over them).
  static bool lanAddressOk(String interface, InternetAddress a) {
    if (a.type != InternetAddressType.IPv4 || a.isLoopback || a.isLinkLocal) return false;
    final name = interface.toLowerCase();
    if (const ['rmnet', 'ccmni', 'pdp', 'clat', 'v4-', 'wwan'].any(name.startsWith)) return false;
    final b = a.rawAddress;
    return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168);
  }

  /// The addresses of this device the door takes connections at: those it lists ([lanUrls]).
  Set<String> _doorAt = const {};

  Hub? _hub;
  Federation? _fed;
  Files? _files;
  Traffic? _traffic;
  HttpServer? _server;
  LanDoor? _lanDoor;
  Future<void>? _starting;
  HostState _state = HostState.off;
  String? _problem, _lanProblem;
  String? _pass;
  bool _passRead = false;
  List<String> _lanUrls = const [];
  Timer? _away, _look;
  Object? _shown;
  P2p? _direct;
  StreamSubscription<P2pStream>? _directSub;
  final Set<_DirectSocket> _directSockets = {};
  final Set<_MemoryPair> _pairs = {};

  @override
  bool get on => _read(onKey) == 'on';
  @override
  HostState get state => _state;
  @override
  String? get problem => _state == HostState.failed ? _problem : _lanProblem;
  @override
  String? get relayId => _fed?.id ?? (_read(idKey).length == 32 ? _read(idKey) : null);
  @override
  int get connections => _hub?.connected ?? 0;

  /// How many connections are at the local network's door now, and how many it closed (full, or too slow); for a test.
  int get doorOpen => _lanDoor?.open ?? 0;
  int get doorClosed => (_lanDoor?.turnedAway ?? 0) + (_lanDoor?.timedOut ?? 0);
  /// This device's zone's city ([thisDeviceZonePlace]) as the relay says a place.
  static RelayPlace? _zoneRelayPlace() {
    final z = thisDeviceZonePlace();
    return z == null ? null : RelayPlace(city: z.city, lat: z.lat, lon: z.lon);
  }

  /// Where this device's time zone puts it, asked once.
  final RelayPlace? Function() _zonePlace;
  late final RelayPlace? _zone = _zonePlace();

  static const placeKey = 'relay_host_place';

  @override
  String? get placeCity => _zone?.city;

  @override
  bool get placeShown => _read(placeKey) != 'off';

  /// What its hello says of where it is.
  RelayPlace? get _placeSaid => placeShown ? _zone : null;

  @override
  Future<void> setPlaceShown(bool on) async {
    if (on == placeShown) return;
    _write(placeKey, on ? '' : 'off');
    // Said in the hub's hello from its start: it starts again saying it, or not.
    if (_hub != null) {
      await _stop();
      await _start();
    }
    notifyListeners();
  }

  @override
  bool get lan => _read(lanKey) != 'off';
  @override
  int get port => int.tryParse(_read(portKey)) ?? (_inTest ? 0 : defaultPort);
  @override
  List<String> get lanUrls => _lanUrls;
  @override
  bool get directBuilt => _p2p() != null;
  @override
  bool get directOn => _directWanted(_p2p());
  @override
  bool get directHelped => _p2p()?.helpers.isNotEmpty ?? false;

  /// Whether channel 1 is to be open on [p2p]: its route is on, or Direct is switched on in the routes (the node is
  /// made with Direct on, but its route starts only with someone to reach: a relay with no friends of its keeper's
  /// still takes joiners; found in the fourth review, 2026-11-23).
  bool _directWanted(P2p? p2p) => p2p != null && (p2p.on || _routesDirect());
  @override
  bool get hasPass => (_pass ?? '').isNotEmpty;
  @override
  String? get ownPass => hasPass ? _pass : null;

  /// The hub, while it runs, for a test to look at.
  @visibleForTesting
  Hub? get hub => _hub;

  /// The federation, while it runs, for a test to look at.
  @visibleForTesting
  Federation? get federation => _fed;

  // --- sharing with everyone on Uplink (public_share.dart) ---------------------------------------------------------

  bool _sharePublic = false;

  /// The relay's limits.json, as stage 1 writes it in its folder; empty where there is none or it can't be read.
  Future<Map<String, Object?>> _limitsMap(Directory? dir) async {
    if (dir == null) return {};
    try {
      final m = jsonDecode(await File('${dir.path}/limits.json').readAsString());
      return m is Map ? Map<String, Object?>.from(m) : {};
    } catch (_) {
      return {};
    }
  }

  @override
  bool get sharePublic => _sharePublic;

  @override
  Future<void> setSharePublic(bool on) async {
    final dir = await _folder();
    if (dir != null) {
      await dir.create(recursive: true);
      await File('${dir.path}/limits.json').writeAsString(jsonEncode(limitsWithPublic(await _limitsMap(dir), on)), flush: true);
    }
    _sharePublic = on;
    // Asked of the official relay as the link is made: it starts again, and its circles' members reconnect by
    // themselves.
    if (_hub != null) {
      await _stop();
      await _start();
    }
    notifyListeners();
  }

  @override
  PublicShareView get publicShare {
    final fed = _fed;
    if (fed == null || _state != HostState.up) return const PublicShareView();
    final s = fed.publicShare, kept = fed.publicStore?.counts;
    return PublicShareView(state: s.state, wait: s.wait, chunks: kept?.chunks ?? 0, copies: kept?.copies ?? 0, bytes: kept?.bytes ?? 0);
  }

  @override
  String? get ownUrl {
    final id = relayId;
    return id == null ? null : '${GhostRelayAddress(relay: id, via: canonicalVia)}';
  }

  /// [via] as hubs' addresses are compared.
  String get canonicalVia => canonicalHub(via) ?? via;

  @override
  String? get directUrl {
    final id = relayId, node = _directNode;
    if (id == null || node == null || _state != HostState.up) return null;
    return '${GhostRelayAddress(relay: id, node: node, via: canonicalVia)}';
  }

  String? get _directNode {
    final p2p = _direct;
    if (p2p == null || !p2p.on) return null;
    try {
      return p2p.node.state.value == P2pState.up ? p2p.nodeId : null;
    } catch (_) {
      return null;
    }
  }

  @override
  bool isMine(String url) {
    final id = relayId;
    return id != null && GhostRelayAddress.parse(url)?.relay == id;
  }

  @override
  bool get inUse => isMine(_hubUrl());

  @override
  String get usedBefore => _read(beforeKey);

  @override
  ViaLink get viaLink {
    final fed = _fed;
    final l = _state == HostState.up ? fed?.viaLink : null;
    if (l == null) return const ViaLink(ViaKind.off);
    if (l.linked) return ViaLink(l.stays ? ViaKind.stays : ViaKind.linkedOnly);
    return switch (l.why) {
      null || 'busy' => ViaLink(ViaKind.linking, next: l.next),
      'down' => ViaLink(ViaKind.down, next: l.next),
      final said => ViaLink(ViaKind.refused, said: said, next: l.next),
    };
  }

  // --- starting and stopping ---------------------------------------------------------------------------------------

  @override
  Future<void> startIfOn() async {
    if (handover != null) await lookAtHandover();
    // Started, the limits are read as it starts; never held up by them, so a slow folder holds up no route (the second
    // review, 2026-11-23).
    if (on) {
      await _start();
    } else {
      await _loadLimits();
    }
  }

  /// Where the person moved the relay to the other side and this one isn't running it, hands this side's choices over,
  /// once for each move; where something was handed to this side while it runs it, takes it. Called as it starts, and
  /// at each look while it runs; the window or the app may call it more often.
  Future<void> lookAtHandover() async {
    final seat = handover;
    if (seat == null || _handing) return;
    _handing = true;
    try {
      final home = await seat.home();
      if (home != seat.side) {
        _handedAway = true;
        _lookAgain();
        await _lookAtRunner(seat);
        if (_hub != null) {
          // Handed over before it stops, read only once the lock is let go: the other side waits for the lock.
          await seat.give(_movedChoices(), _pass);
          _write(givenKey, '${await seat.homeAt()}');
          await _stop();
        } else if (_starting == null) {
          // Only after a move the person made, and only from a side that has run it: a side that never has holds no
          // choices of the relay's, and would reset the other's (found running Uplink Relay the first time).
          final at = '${await seat.homeAt()}';
          if (at != '0' && _read(idKey).isNotEmpty && _read(givenKey) != at) {
            if (!_passRead) await _readPass();
            await seat.give(_movedChoices(), _pass);
            _write(givenKey, at);
            notifyListeners();
          }
        }
        return;
      }
      if (_handedAway) {
        // Moved back to this side: started where the person has it on.
        _handedAway = false;
        notifyListeners();
        if (on && _hub == null) unawaited(_start());
      }
      // The other side, not running it, handed its choices over while this one runs it: started again with them.
      if (_hub != null && seat.holding && await _takeHanded(seat)) {
        await _stop();
        await _start();
      }
    } finally {
      _handing = false;
    }
  }

  bool _handing = false;

  /// While the other side has it, looked at again every [lookEvery]: moved back, this side starts it; and this side's
  /// choices are handed over for each move. Stopped as the routes go ([shutdown]).
  Timer? _awayLook;

  void _lookAgain() {
    _awayLook ??= _timer(lookEvery, () {
      _awayLook = null;
      if (_handedAway) unawaited(lookAtHandover());
    });
  }

  Map<String, String> _movedChoices() => {for (final k in movedKeys) k: _read(k)};

  Future<void> _readPass() async {
    final kept = await _secretRead(passKey).catchError((Object _) => null);
    _pass = (kept ?? '').isEmpty ? null : kept;
    _passRead = true;
  }

  /// What the other side handed this one, kept as this side's own: true where anything was.
  Future<bool> _takeHanded(RelayHandover seat) async {
    final h = await seat.receive();
    if (h == null) return false;
    for (final k in movedKeys) {
      final v = h.settings[k];
      if (v != null) _write(k, v);
    }
    final p = (h.pass ?? '').trim();
    await _secretKeep(passKey, p).catchError((Object _) {});
    _pass = p.isEmpty ? null : p;
    _passRead = true;
    return true;
  }

  Future<void> _start() {
    if (_hub != null) return Future.value();
    return _starting ??= _startNow().whenComplete(() => _starting = null);
  }

  Future<void> _startNow() async {
    _state = HostState.starting;
    _problem = null;
    notifyListeners();
    try {
      final dir = await _folder();
      if (dir != null) await dir.create(recursive: true);
      final seat = handover;
      if (seat != null) {
        if (await seat.home() != seat.side) {
          // The person chose the other side: it runs it, or will once it is opened.
          _handedAway = true;
          _lookAgain();
          _state = HostState.off;
          notifyListeners();
          return;
        }
        _handedAway = false;
        if (!await seat.takeWithin(handoverWait)) {
          throw _StillThere(seat.side.other);
        }
        await _takeHanded(seat);
      }
      await _loadLimits();
      final limits = _limits;
      // A circle relay keeps its history and files on the drive its host chose, its own folder unless another.
      final data = limits == null ? null : (limits.drive.isEmpty ? dir : Directory(limits.drive));
      if (data != null) await data.create(recursive: true);
      final traffic = limits == null ? null : Traffic(limits: _forRelay(limits), usageFile: dir == null ? null : relayUsageFile(dir), drivePath: data?.path);
      traffic?.circles(_circleRooms);
      if (!_passRead) await _readPass();
      // Linked to the public relay as a relay with no address is: it dials out and asks to stay, and links with no
      // other (list mode, with nobody on the list: its via is always let). Shared with everyone where limits.json says
      // so (public_share.dart): it asks the official relay for public standing too.
      final limitsJson = await _limitsMap(dir);
      final share = limitsJson['public'] == true;
      final fed = Federation(
        dataDir: dir,
        // Its circles' grants, as the app writes them ([setGrants]): shown to the official relay it stays linked to, so
        // it is linked as their circle relay and their Files spaces' chunks are placed on it.
        config: FedConfig(mode: FedMode.list, via: canonicalVia, plain: viaPlain, ports: viaPorts, grantsFile: dir == null ? '' : '${dir.path}${PlatformInfo.pathSeparator}$grantsFileName', public: PublicConfig(share: share, disk: publicDiskOf(limitsJson))),
        dial: _viaDial,
        queueBytes: viaQueue,
        queuedBytes: viaQueue,
        maxLinks: 4,
        maxPeers: 16,
        // Home records sized for the few who use it, not a server's twenty thousand.
        homes: HomeBook(file: dir == null ? null : File('${dir.path}/homes.json'), maxOwn: homesOwn, maxOthers: homesOthers),
      );
      final hub = Hub(
        federation: fed,
        dataDir: dir,
        maxConnections: maxConnections,
        // A circle relay's share of its disk for DMs held and rooms' history, on disk too; else the small ones, in
        // memory.
        heldBytes: limits?.heldBytes ?? heldBytes,
        roomKeepBytes: limits?.historyBytes ?? roomKeepBytes,
        keepHeld: limits != null && data != null,
        heldDir: data == null ? null : Directory('${data.path}${PlatformInfo.pathSeparator}held'),
        // The v2 keys it keeps, and how many new ones an hour, sized for the few who use it (a server's are 200,000 and
        // 5,000: found in the second review, 2026-11-23).
        maxSignsV2: maxSignsV2,
        newV2AnHourAll: newV2AnHourAll,
        wire: WireBudget(most: wireMost, eachOut: wireEach, traffic: traffic),
        pass: _pass,
        // Its key salted with this relay's own name: guesses made into keys for another relay are no use here.
        passSalt: fed.id,
        hosted: true,
        place: _placeSaid,
        trustsProxy: false,
        helpers: _helpers(),
        // A sign-in bound to its own name (this app, in memory); the local network's addresses and its node id over
        // Direct are added as they open.
        names: [fed.id],
      );
      // Its circles' Files chunks, placed here by the official relays (stage 4; docs/CIRCLE_RELAYS.md, section 5): in
      // circles/ on the drive the host chose, within the disk given to files, divided between the circles by the
      // shares in limits.json.
      if (limits != null && data != null) {
        fed.circleStore = CircleStore(
          dir: Directory('${data.path}${PlatformInfo.pathSeparator}circles'),
          disk: () => _limits?.filesBytes ?? 0,
          circles: () => fed.ownGrantRooms,
          shares: () => _limits?.shares ?? const {},
          public: () => _sharePublic,
        );
      }
      if (share) fed.publicStore = PublicStore(capacity: publicDiskOf(limitsJson), dir: dir == null ? null : Directory('${dir.path}/public'));
      _sharePublic = share;
      hub.start();
      // A circle relay's Files spaces, on its drive, as much as its share of the disk.
      Files? files;
      if (limits != null && data != null) {
        final share = limits.filesBytes;
        files = Files(dir: Directory('${data.path}${PlatformInfo.pathSeparator}files'), config: FilesConfig(maxFile: min(const FilesConfig().maxFile, share), spaceQuota: share, total: share, roomy: const {}), traffic: traffic);
        await files.start();
      }
      traffic?.start();
      _fed = fed;
      _hub = hub;
      _files = files;
      _traffic = traffic;
      _since = DateTime.now();
      _log(RelayEvent.started);
      if (limits != null && (limits.wifiOnly || phone)) _watchNetwork();
      if (_read(idKey) != fed.id) _write(idKey, fed.id);
      _state = HostState.up;
      if (lan) await _openLan();
      _openDirect();
      _watch();
    } catch (e) {
      await _teardown();
      _state = HostState.failed;
      _problem = 'It couldn\'t start: ${'$e'.split('\n').first}';
    }
    notifyListeners();
  }

  /// The link helpers its people's direct links use (relay/lib/hub.dart `helpers`): those this device's own relay last
  /// named, kept so the relay names them still once this app is on it.
  List<String> _helpers() {
    final now = _p2p()?.helpers ?? const <String>[];
    if (now.isNotEmpty) {
      final said = jsonEncode(now);
      if (_read(helpersKey) != said) _write(helpersKey, said);
      return now;
    }
    try {
      return [for (final h in jsonDecode(_read(helpersKey)) as List) if (h is String) h];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _stop() async {
    _away?.cancel();
    _away = null;
    final starting = _starting;
    if (starting != null) await starting;
    if (_hub != null) _log(RelayEvent.paused);
    await _teardown();
    _state = HostState.off;
    _problem = null;
    _lanProblem = null;
    notifyListeners();
  }

  /// Everything closed: the door, Direct's channel, every connection (each told the relay is going), the link to the
  /// public relay; what it keeps in its folder written.
  Future<void> _teardown() async {
    _look?.cancel();
    _look = null;
    final hub = _hub, server = _server, files = _files, traffic = _traffic;
    _hub = null;
    _fed = null;
    _files = null;
    _traffic = null;
    _since = null;
    _stats.value = RelayStats.none;
    _server = null;
    _lanDoor = null;
    _lanUrls = const [];
    await _closeDirect();
    for (final p in _pairs.toList()) {
      p.cut();
    }
    _pairs.clear();
    hub?.stop();
    files?.stop();
    traffic?.close();
    await server?.close(force: true);
    // Let go once what it keeps is written: the other side may start it the moment it is.
    await handover?.release();
  }

  // --- the local network's door ------------------------------------------------------------------------------------

  Future<void> _openLan() async {
    final hub = _hub;
    if (hub == null || _server != null) return;
    try {
      // Counted and timed at the door, before dart:io's server sees a byte ([LanDoor]).
      final door = LanDoor(await ServerSocket.bind(_listenOn, port), most: doorMost, each: doorEach, eachThrough: doorThrough, wait: doorWait, localOk: (a) => _doorAt.contains(a.address));
      final server = HttpServer.listenOn(door)..idleTimeout = doorWait;
      // Stopped while it was being opened.
      if (!identical(hub, _hub)) {
        await server.close(force: true);
        return;
      }
      _server = server;
      _lanDoor = door;
      server.listen((r) => unawaited(_door(r).catchError((Object _) {})), onError: (Object _) {});
      final found = await _addresses();
      _doorAt = found.toSet();
      _lanUrls = [for (final a in found) lanHubUrl(a, server.port)];
      for (final url in _lanUrls) {
        hub.names.add(HubCarrier.hostOf(url));
      }
      _lanProblem = null;
    } catch (e) {
      final taken = e is SocketException && const {48, 98, 10048}.contains(e.osError?.errorCode);
      _lanProblem = taken ? 'Devices on this network can\'t reach it: port $port is taken on this device. Choose another port.' : 'Devices on this network can\'t reach it: port $port couldn\'t be opened (${e is SocketException ? e.message : e}).';
    }
  }

  Future<void> _closeLan() async {
    final server = _server;
    _server = null;
    _lanDoor = null;
    _lanUrls = const [];
    await server?.close(force: true);
  }

  /// A request at the local network's door: the hub, at any address ending `/hub`; a line saying what this is,
  /// anywhere else.
  Future<void> _door(HttpRequest r) async {
    // Its request is whole: not closed for taking too long ([LanDoor]).
    if (!(_lanDoor?.through(r.connectionInfo?.remoteAddress, r.connectionInfo?.remotePort) ?? true)) {
      // As many through from its address as it takes: told why in the hub's own words (an app shows a refusal's
      // `err`; hub_link.dart, doorFullWords), and closed.
      if (!WebSocketTransformer.isUpgradeRequest(r)) {
        r.response
          ..statusCode = HttpStatus.tooManyRequests
          ..persistentConnection = false;
        await r.response.close();
        return;
      }
      try {
        final ws = await WebSocketTransformer.upgrade(r);
        ws.add(jsonEncode({'ok': false, 'err': doorFullWords, 'door': 'full'}));
        await ws.close(4429, 'full');
      } catch (_) {}
      return;
    }
    final hub = _hub;
    final upgrade = WebSocketTransformer.isUpgradeRequest(r);
    if (hub != null && upgrade && r.uri.path.endsWith('/hub')) return hub.accept(r);
    // A circle relay's Files spaces (relay/lib/files.dart): plain HTTP under /files/.
    final files = _files;
    if (files != null && !upgrade && r.uri.pathSegments.firstOrNull == 'files') return files.handle(r);
    r.response
      ..persistentConnection = false
      ..statusCode = upgrade ? HttpStatus.notFound : HttpStatus.ok
      ..headers.contentType = ContentType.text
      ..write('Ghost Messaging relay, hosted from an app\n');
    await r.response.close();
  }

  // --- Direct ------------------------------------------------------------------------------------------------------

  /// Opens channel 1 to anyone on the direct network, where this build has it and Direct is on: hub connections from
  /// devices it never heard of (lib/net/p2p/node.dart, openToAll), each taken as one more connection to the hub. A
  /// phone's node is kept up meanwhile ([P2p.busy]).
  void _openDirect() {
    final p2p = _p2p();
    if (p2p == null) return;
    if (!identical(p2p, _direct)) {
      _direct?.removeListener(_directChanged);
      _direct = p2p;
      p2p.addListener(_directChanged);
    }
    _directChanged();
  }

  bool _channelOpen = false, _upping = false;

  @override
  void directChanged() {
    if (_hub == null) return;
    final now = _p2p();
    if (identical(now, _direct)) return _directChanged();
    // The old one's channel closed (where it had one), then the new one taken.
    final turn = ++_directTurn;
    unawaited(_closeDirect().then((_) {
      if (_hub != null && turn == _directTurn) _openDirect();
      _notifyIfChanged();
    }).catchError((Object _) {}));
  }

  int _directTurn = 0;

  /// Direct switched on or off, or its node came up with an id: channel 1 follows.
  void _directChanged() {
    final p2p = _direct, hub = _hub;
    if (p2p == null) return;
    final want = hub != null && _directWanted(p2p);
    if (want && !_channelOpen) {
      _channelOpen = true;
      p2p.busy(true);
      try {
        p2p.node.openToAll(const {P2pChannel.hub});
      } catch (_) {}
      try {
        _directSub = p2p.node.opened.listen((s) {
          if (s.channel == P2pChannel.hub) _takeStream(s);
        }, onError: (Object _) {});
      } catch (_) {}
      unawaited(p2p.up().then((_) => _directChanged(), onError: (Object _) {}));
    } else if (!want && _channelOpen) {
      unawaited(_closeDirect(keepListening: true));
    }
    // Its route came on after the channel was opened (Direct switched on, its route started a moment later): the node
    // is brought up now, once at a time.
    if (want && _channelOpen && p2p.on && !_upping) {
      var down = false;
      try {
        down = p2p.node.state.value == P2pState.off;
      } catch (_) {}
      if (down) {
        _upping = true;
        unawaited(p2p.up().then((_) {}, onError: (Object _) {}).whenComplete(() {
          _upping = false;
          if (identical(p2p, _direct)) _notifyIfChanged();
        }));
      }
    }
    final node = _directNode;
    if (hub != null && node != null) hub.names.add(node);
    // The link helpers its device's Direct knows now, named to those who sign in from here on: a relay started before
    // any were known (Direct off, or never on) named none, and joiners over Direct had nothing to find it by.
    if (hub != null && p2p.helpers.isNotEmpty && !listEquals(hub.helpers, Hub.linkHelpers(p2p.helpers))) hub.helpers = _helpers();
    _notifyIfChanged();
  }

  void _takeStream(P2pStream s) {
    final hub = _hub;
    if (hub == null) {
      unawaited(s.close().catchError((Object _) {}));
      return;
    }
    final socket = _DirectSocket(s, hub.wire, onGone: (x) => _directSockets.remove(x));
    _directSockets.add(socket);
    // Its place, for what the hub counts by place: the node it came from (keys are free, so everyone's counts hold
    // too).
    // Signed for as reached at this device's node, which the joiner dialled and checks ([Federation.signReached]).
    hub.attach(socket, from: 'p2p:${s.nodeId}', reachedAs: _directNode);
  }

  Future<void> _closeDirect({bool keepListening = false}) async {
    final p2p = _direct;
    if (_channelOpen && p2p != null) {
      _channelOpen = false;
      try {
        p2p.node.openToAll(const {});
      } catch (_) {}
      p2p.busy(false);
    }
    await _directSub?.cancel();
    _directSub = null;
    for (final s in _directSockets.toList()) {
      await s.close(1001, 'stopped');
    }
    _directSockets.clear();
    if (!keepListening) {
      p2p?.removeListener(_directChanged);
      _direct = null;
    }
  }

  // --- this app, in memory -----------------------------------------------------------------------------------------

  @override
  Future<HubLink> dialHere() async {
    final starting = _starting;
    if (starting != null) await starting;
    final hub = _hub;
    if (hub == null) throw const HubDialRefused('The relay on this device isn\'t running.');
    final pair = _MemoryPair(onCut: (p) => _pairs.remove(p));
    _pairs.add(pair);
    // The keeper's own app: never asked for the pass phrase, so no stranger's wrong ones can shut it out.
    hub.attach(pair.socket, own: true, reachedAs: _fed?.id);
    return pair.link;
  }

  // --- what it shows -----------------------------------------------------------------------------------------------

  /// Looks again every [lookEvery] while it runs: listeners are told when how many are connected, the link to the
  /// public relay, or the address over Direct changed; and every [addressesEvery], its addresses on the network.
  void _watch() {
    _look?.cancel();
    _look = _timer(lookEvery, () {
      _look = null;
      if (_hub == null) return;
      _looks++;
      if (_looks % (addressesEvery.inSeconds ~/ lookEvery.inSeconds) == 0) unawaited(_lookAtAddresses());
      // Direct looked at again: a node that couldn't come up a moment ago (what it keeps not read yet) is tried again.
      if (_direct != null) _directChanged();
      // Moved to the other side by the person: handed over and stopped.
      if (handover != null) unawaited(lookAtHandover());
      _lookAtStats();
      _notifyIfChanged();
      _watch();
    });
  }

  int _looks = 0;

  /// How often its addresses on the network are looked at again while it runs: a computer moved to another network is
  /// shown, and reached, at its address there.
  static const addressesEvery = Duration(seconds: 30);

  Future<void> _lookAtAddresses() async {
    final hub = _hub, server = _server;
    if (hub == null || server == null) return;
    final found = await _addresses();
    if (!identical(hub, _hub) || !identical(server, _server)) return;
    final urls = [for (final a in found) lanHubUrl(a, server.port)];
    if (listEquals(urls, _lanUrls)) return;
    _doorAt = found.toSet();
    _lanUrls = urls;
    // A sign-in bound to a new address is taken there; the old ones stay names of its, which nobody else is reached by.
    for (final url in urls) {
      hub.names.add(HubCarrier.hostOf(url));
    }
    _notifyIfChanged();
  }

  void _notifyIfChanged() {
    final v = viaLink;
    final now = (connections, v.kind, v.said, directUrl, _lanUrls.join(' '));
    if (now == _shown) return;
    _shown = now;
    notifyListeners();
  }

  // --- what the person does ----------------------------------------------------------------------------------------

  @override
  Future<void> setOn(bool on) async {
    if (on) {
      _write(onKey, 'on');
      notifyListeners();
      await _start();
      return;
    }
    _write(onKey, '');
    // This app first goes back to the relay it used before, while this one can still pass its new record on.
    if (inUse) {
      try {
        await _moveBack(_read(beforeKey));
      } catch (_) {}
    }
    await _stop();
  }

  @override
  Future<void> setLan(bool on) async {
    _write(lanKey, on ? '' : 'off');
    if (_hub != null) {
      if (on) {
        await _openLan();
      } else {
        await _closeLan();
        _lanProblem = null;
      }
    }
    notifyListeners();
  }

  @override
  Future<String?> setVia(String typed) async {
    final url = tidyRelayAddress(typed);
    if (url == null || isGhostRelay(url) || (url.isNotEmpty && !url.startsWith('wss://') && !(viaPlain && url.startsWith('ws://')))) return 'The relay it stays linked to is a public relay\'s address, like relay.example.com.';
    final chosen = url.isEmpty || url == _defaultVia ? '' : url;
    if (chosen == _read(viaKey)) return null;
    _write(viaKey, chosen);
    // The link is the federation's own from its start: it starts again with the new one, and its people's apps make
    // their records anew as its hello names it.
    if (_hub != null) {
      await _stop();
      await _start();
    }
    notifyListeners();
    return null;
  }

  @override
  Future<String?> setPort(int port) async {
    if (port < 1024 || port > 65535) return 'A port is a number from 1024 to 65535.';
    _write(portKey, '$port');
    if (_hub != null && lan) {
      await _closeLan();
      await _openLan();
    }
    notifyListeners();
    return _lanProblem;
  }

  @override
  Future<void> setPass(String? phrase) async {
    final p = phrase?.trim() ?? '';
    await _secretKeep(passKey, p);
    _pass = p.isEmpty ? null : p;
    _passRead = true;
    // The hub's phrase is its own from its start: it starts again with this one, and everyone signs in again.
    if (_hub != null) {
      await _stop();
      await _start();
    }
    if (inUse) _passChanged();
    notifyListeners();
  }

  @override
  Future<String?> useHere() async {
    await _start();
    final own = ownUrl;
    if (_hub == null || own == null) return problem ?? 'The relay on this device isn\'t running.';
    final now = _hubUrl();
    if (!isMine(now)) _write(beforeKey, now == Net.defaultHub ? '' : now);
    return _useRelay(own);
  }

  @override
  void appAway(bool away) {
    if (!phone) return;
    _away?.cancel();
    _away = null;
    if (away) {
      if (_hub == null && _starting == null) return;
      _away = _timer(awayFor, () {
        _away = null;
        unawaited(_stop());
      });
    } else if (on && _hub == null) {
      unawaited(_start());
    }
  }

  @override
  Future<void> signedOut() async {
    _write(onKey, '');
    // Its pass phrase is the person's: forgotten with them. Its folder stays, as when it is switched off.
    _pass = null;
    _passRead = true;
    try {
      await _secretKeep(passKey, '');
    } catch (_) {}
    // The next to sign in here starts on the relay this app used before, not on one that is switched off.
    if (inUse) _forgetHub(_read(beforeKey));
    await _stop();
  }

  @override
  Future<void> shutdown() async {
    _awayLook?.cancel();
    _awayLook = null;
    _netWatch?.cancel();
    _netWatch = null;
    await _stop();
    _direct?.removeListener(_directChanged);
    _direct = null;
  }

  // --- a circle relay ----------------------------------------------------------------------------------------------

  HostLimits? _limits;
  bool _limitsRead = false;
  DateTime? _since;
  final _stats = ValueNotifier<RelayStats>(RelayStats.none);

  @override
  HostLimits? get limits => _limits;

  @override
  bool get setUp => _limits != null || on;

  @override
  ValueListenable<RelayStats> get stats => _stats;

  @override
  DateTime? get runningSince => _since;

  /// The relay's counts, while it runs, for a test to look at.
  @visibleForTesting
  Traffic? get traffic => _traffic;

  /// Its Files spaces, while it runs as a circle relay, for a test to look at.
  @visibleForTesting
  Files? get files => _files;

  /// Reads its limits once: from its folder, or from the app's choices where it has none (under a test).
  Future<void> _loadLimits() async {
    if (_limitsRead) return;
    _limitsRead = true;
    final dir = await _folder();
    _limits = dir != null ? readRelayLimits(dir) : HostLimits.decode(_read(limitsKey));
    notifyListeners();
  }

  // --- Uplink Relay ---------------------------------------------------------------------------------------------------

  @override
  bool get mayHandOver => handover != null && handover!.side == RelaySide.app && !phone;

  @override
  Future<void> runIn({required bool uplinkRelay}) async {
    final seat = handover;
    if (seat == null) return;
    await seat.setHome(uplinkRelay ? seat.side.other : seat.side);
    await lookAtHandover();
    notifyListeners();
  }

  /// The folder, once known: [noteCircles] and [notedCircles] are called as the screens draw, so never wait for it.
  Directory? _known;
  String _noted = '';

  @override
  void noteCircles(List<HostCircle> circles) {
    final chosen = [
      for (final c in circles)
        if (circlesChosen.contains(c.room)) {'room': c.room, 'name': c.name, 'members': c.members, 'owner': c.owner, 'mine': c.mine, 'rooms': c.rooms.toList()..sort()},
    ];
    final text = jsonEncode({'v': 1, 'circles': chosen});
    if (text == _noted) return;
    _noted = text;
    unawaited(() async {
      final dir = _known ??= await _folder();
      if (dir == null) return;
      try {
        await dir.create(recursive: true);
        final f = File('${dir.path}/circles.json');
        await File('${f.path}.new').writeAsString(text, flush: true);
        await File('${f.path}.new').rename(f.path);
      } catch (_) {}
    }());
  }

  @override
  List<HostCircle> notedCircles() {
    final dir = _known;
    if (dir == null) {
      unawaited(_folder().then((d) {
        if (d != null && _known == null) {
          _known = d;
          notifyListeners();
        }
      }));
      return const [];
    }
    try {
      final j = jsonDecode(File('${dir.path}/circles.json').readAsStringSync()) as Map;
      return [
        for (final c in (j['circles'] as List).cast<Map>())
          HostCircle(
            room: '${c['room']}',
            name: '${c['name'] ?? ''}',
            members: (c['members'] as num?)?.toInt() ?? 0,
            owner: '${c['owner'] ?? ''}',
            mine: c['mine'] == true,
            rooms: {for (final r in (c['rooms'] as List? ?? const [])) '$r'},
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<HostLimits?> loadLimits() async {
    await _loadLimits();
    return _limits;
  }

  @override
  Future<String?> setLimits(HostLimits limits) async {
    await _loadLimits();
    final was = _limits;
    if (was == limits) return null;
    try {
      final dir = await _folder();
      if (dir != null) {
        writeRelayLimits(dir, limits);
      } else {
        _write(limitsKey, limits.encode());
      }
    } catch (e) {
      return 'Its limits couldn\'t be kept: ${'$e'.split('\n').first}';
    }
    _limits = limits;
    if (was != null) _log(RelayEvent.limitsChanged);
    // Rates, the month's cap and its day change in place; the disk and the drive are the hub's and Files' own from their
    // start, so a running relay starts again with them (and one running with no limits at all, to take them).
    final traffic = _traffic;
    if (_hub != null && (traffic == null || was == null || was.disk != limits.disk || was.drive != limits.drive)) {
      await _stop();
      await _start();
    } else {
      traffic?.setLimits(_forRelay(limits));
      _lookAtStats();
    }
    notifyListeners();
    return null;
  }

  /// The file in the relay's folder its circles' grants are written to, which Uplink Relay reads too.
  static const grantsFileName = 'grants.json';

  @override
  Future<void> setGrants(List<Map<String, Object?>> grants) async {
    final dir = await _folder();
    if (dir == null) return;
    final text = jsonEncode({'grants': grants});
    try {
      final f = File('${dir.path}${PlatformInfo.pathSeparator}$grantsFileName');
      if (f.existsSync() && f.readAsStringSync() == text) return;
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  @override
  Future<void> forgetLimits() async {
    await _loadLimits();
    if (on) await setOn(false);
    final dir = await _folder();
    if (dir != null) {
      try {
        final f = relayLimitsFile(dir);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    } else {
      _write(limitsKey, '');
    }
    _limits = null;
    notifyListeners();
  }

  @override
  Future<List<DriveChoice>> drives() async {
    final given = _drives;
    if (given != null) return given();
    final dir = await _folder();
    final own = dir?.path ?? Directory.systemTemp.path;
    final here = await DriveSpace.of(own);
    // Android keeps it in the app's files: no other drive is offered there.
    final others = PlatformInfo.isAndroid ? const <DriveSpace>[] : await DriveSpace.all();
    return [
      if (here != null) DriveChoice(mount: here.mount, path: own, total: here.total, free: here.free, own: true),
      for (final d in others)
        if (d.mount != here?.mount && d.total > 0 && !(here != null && d.mount == '/System/Volumes/Data'))
          DriveChoice(mount: d.mount, path: '${d.mount.endsWith(PlatformInfo.pathSeparator) ? d.mount : '${d.mount}${PlatformInfo.pathSeparator}'}Uplink Relay', total: d.total, free: d.free),
    ];
  }

  // What happened lately ([activity]): kept with the app's choices, the newest first.
  List<RelayActivity>? _activity;

  @override
  List<RelayActivity> get activity => _activity ??= RelayActivity.readAll(_read(activityKey));

  void _log(RelayEvent e, [String? circle]) {
    final all = [RelayActivity(DateTime.now(), e, circle), ...activity];
    _activity = all.take(RelayActivity.most).toList();
    _write(activityKey, RelayActivity.writeAll(_activity!));
  }

  @override
  Set<String> get circlesChosen {
    try {
      return {for (final h in jsonDecode(_read(circlesKey)) as List) if (h is String && h.length == 64) h};
    } catch (_) {
      return const {};
    }
  }

  @override
  void chooseCircle(String room, bool on, {required String name}) {
    final now = {...circlesChosen};
    if (on ? !now.add(room) : !now.remove(room)) return;
    _write(circlesKey, jsonEncode(now.toList()..sort()));
    _log(on ? RelayEvent.circleOn : RelayEvent.circleOff, name);
    notifyListeners();
  }

  @override
  HostCircleState circleState(String room) => HostCircleState.chosen;

  @override
  bool get remote => false;

  Map<String, Set<String>> _circleRooms = const {};

  @override
  void circleRooms(Map<String, Set<String>> byCircle) {
    _circleRooms = {for (final e in byCircle.entries) e.key: {...e.value}};
    _traffic?.circles(_circleRooms);
  }

  // Only on Wi-Fi or Ethernet (always, on a phone): with no address on a local network it pauses, and starts again
  // once it has one, while it is still switched on.
  Timer? _netWatch;
  bool _offNetwork = false;

  void _watchNetwork() {
    _netWatch ??= Timer.periodic(addressesEvery, (_) => unawaited(_lookAtNetwork()));
  }

  Future<void> _lookAtNetwork() async {
    final l = _limits;
    if (!on || l == null || !(l.wifiOnly || phone)) {
      _netWatch?.cancel();
      _netWatch = null;
      _offNetwork = false;
      return;
    }
    final found = await _addresses();
    if (found.isEmpty && _hub != null) {
      _offNetwork = true;
      _log(RelayEvent.offNetwork);
      await _stop();
    } else if (found.isNotEmpty && _offNetwork && _hub == null) {
      _offNetwork = false;
      _log(RelayEvent.backOnNetwork);
      await _start();
    }
  }

  bool _wasCapped = false, _wasLow = false;
  String _monthSeen = '';

  /// The relay's counts as they stand, for [stats]; what rooms keep given to the month's count, and what changed for
  /// the activity log (the month's cap reached, a new month, the drive nearly full or not).
  void _lookAtStats() {
    final hub = _hub, traffic = _traffic;
    if (hub == null) return;
    if (traffic == null) {
      _stats.value = RelayStats(connections: hub.connected);
      return;
    }
    final files = _files;
    traffic.roomsKeep({...hub.keptByRoom(), ...?files?.usedBySpace()});
    final u = traffic.usage, l = traffic.limits, k = traffic.kinds, d = traffic.drive;
    if (traffic.capped && !_wasCapped) _log(RelayEvent.capReached);
    if (_monthSeen.isNotEmpty && u.month != _monthSeen) _log(RelayEvent.monthStarted);
    if (traffic.diskLow != _wasLow) _log(traffic.diskLow ? RelayEvent.diskLow : RelayEvent.diskOk);
    _wasCapped = traffic.capped;
    _wasLow = traffic.diskLow;
    _monthSeen = u.month;
    final (up, down) = traffic.rate;
    _stats.value = RelayStats(
      up: up,
      down: down,
      minute: traffic.series(TrafficSpan.minute),
      hour: traffic.series(TrafficSpan.hour),
      day: traffic.series(TrafficSpan.day),
      month: u.month,
      monthUp: u.up,
      monthDown: u.down,
      monthCap: l.month,
      resets: relay.HostUsage.nextReset(u.month, l.resetDay),
      messages: k[TrafficKind.messages] ?? 0,
      files: k[TrafficKind.files] ?? 0,
      hops: k[TrafficKind.hops] ?? 0,
      history: k[TrafficKind.history] ?? 0,
      given: l.disk,
      historyBytes: hub.keptBytes,
      filesBytes: files?.used ?? 0,
      heldBytes: hub.heldNow,
      oldestKept: hub.oldestKept,
      diskByRoom: {for (final e in u.byRoom.entries) if (e.value.disk > 0) e.key: e.value.disk},
      trafficByRoom: {for (final e in u.byRoom.entries) if (e.value.up + e.value.down > 0) e.key: e.value.up + e.value.down},
      hopsNow: traffic.hopsNow,
      hopsAll: traffic.hopsAll,
      driveFree: d?.free,
      driveTotal: d?.total,
      diskLow: traffic.diskLow,
      capped: traffic.capped,
      connections: hub.connected,
    );
  }

  /// Looks at the counts now, for a test (the screen looks every [lookEvery]).
  @visibleForTesting
  void lookAtStats() => _lookAtStats();
}

/// The other side still holds the relay's lock after [RelayHost.handoverWait]: said as the problem.
class _StillThere implements Exception {
  const _StillThere(this.side);
  final RelaySide side;
  @override
  String toString() => '${side.words} still runs it. Quit the relay there, or try again in a moment.';
}

/// A hub connection over the direct network, as the hub holds it ([HubSocket]): each message one frame of the stream
/// ([DirectFrames]), what waits to go out counted against the hub's budget as a WebSocket's is (relay/lib/ws_door.dart),
/// so a device that reads nothing can't make the app hold more than its share.
class _DirectSocket implements HubSocket {
  _DirectSocket(this._stream, WireBudget budget, {required this.onGone}) {
    _hold = budget.open(() => scheduleMicrotask(() => unawaited(close(1008, 'too much'))));
    _sub = _stream.frames.listen((frame) {
      // The first message (a hello) no longer than at any door: 16 KB.
      if (_first && frame.length > 16 << 10) {
        unawaited(close(1009, 'too big'));
        return;
      }
      _first = false;
      final m = DirectFrames.decode(frame);
      if (m == null) {
        unawaited(close(1003, 'not a hub\'s'));
        return;
      }
      if (!_in.isClosed) _in.add(m);
    }, onDone: _end, onError: (Object _) => _end(), cancelOnError: true);
  }

  final P2pStream _stream;
  final void Function(_DirectSocket) onGone;
  late final WireHold _hold;
  late final StreamSubscription<Uint8List> _sub;
  final _in = StreamController<Object?>();
  final Queue<Uint8List> _out = Queue();
  bool _first = true, _closed = false, _sending = false;

  @override
  Stream<Object?> get incoming => _in.stream;

  @override
  bool get isOpen => !_closed;

  @override
  void add(Object data) {
    if (_closed) return;
    final frame = DirectFrames.encode(data);
    if (frame.length > P2pNode.maxFrame) return;
    if (!_hold.queued(frame.length)) return;
    _out.add(frame);
    unawaited(_send());
  }

  /// One frame at a time, each once the one before it has been taken.
  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    while (_out.isNotEmpty && !_closed) {
      final frame = _out.removeFirst();
      try {
        await _stream.add(frame);
      } catch (_) {
        unawaited(close());
        break;
      }
      _hold.sent(frame.length);
    }
    _sending = false;
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    if (_closed) return;
    _closed = true;
    _out.clear();
    _hold.close();
    try {
      await _stream.close();
    } catch (_) {}
    _end();
  }

  void _end() {
    _closed = true;
    _hold.close();
    if (!_in.isClosed) unawaited(_in.close());
    unawaited(_sub.cancel());
    onGone(this);
  }
}

/// This app's connection to its own relay, in memory: [link] is the app's end (what a HubDial hands a HubCarrier),
/// [socket] the hub's (what Hub.attach takes). What one end says the other hears a moment later, in order, as a copy of
/// its own; closed by either end it is closed for both.
class _MemoryPair {
  _MemoryPair({required this.onCut});
  final void Function(_MemoryPair) onCut;
  final _toApp = StreamController<Object>();
  final _toHub = StreamController<Object?>();
  bool _open = true;

  late final HubLink link = _AppEnd(this);
  late final HubSocket socket = _HubEnd(this);

  void cut() {
    if (!_open) return;
    _open = false;
    unawaited(_toApp.close());
    unawaited(_toHub.close());
    onCut(this);
  }

  static Object _copy(Object said) => said is String ? said : Uint8List.fromList(said as List<int>);
}

class _AppEnd implements HubLink {
  _AppEnd(this._pair);
  final _MemoryPair _pair;

  @override
  Stream<Object> get said => _pair._toApp.stream;

  @override
  void say(Object message) {
    if (_pair._open) _pair._toHub.add(_MemoryPair._copy(message));
  }

  @override
  Future<void> close() async => _pair.cut();
}

class _HubEnd implements HubSocket {
  _HubEnd(this._pair);
  final _MemoryPair _pair;

  @override
  Stream<Object?> get incoming => _pair._toHub.stream;

  @override
  void add(Object data) {
    if (_pair._open) _pair._toApp.add(_MemoryPair._copy(data));
  }

  @override
  bool get isOpen => _pair._open;

  @override
  Future<void> close([int? code, String? reason]) async => _pair.cut();
}
