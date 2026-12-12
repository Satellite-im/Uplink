/// Hiding this device's network address from the relay too (Matt, 2026-12-04: "also enable both the relay hop AND an
/// option for Tor through Arti"). "Mask my IP address" (lib/ui/ip_mask.dart) keeps it from friends; the relay still saw
/// it, as any server a device talks to does. This goes one step on, two ways, the person's choice:
///
/// - **Through another relay** ([TunnelWay.hop]): the app's connections to its relay go through a second relay, the
///   hop (relay/lib/hop.dart, hop_bridge.dart here), TLS to the relay inside. The hop sees this device's address and
///   that it reached the relay, never what it says; the relay sees the hop's address. Worth something only where the
///   hop is kept by someone other than the relay's keeper. Only connections to relays go through it (the relay in use,
///   and the others the hop says it goes to); anything else goes as it would.
/// - **Through Tor** ([TunnelWay.tor]): every connection the app itself makes, to its relay and to anyone else, goes
///   through Tor (Arti in the Rust core: tor_core.dart), each service on circuits of its own; to a relay with an onion
///   address, there, so it never leaves Tor. Slower to start, and the core has to be in the build (Android, the Mac,
///   Windows and Linux; not an iPhone or a browser).
///
/// **One way out.** Every HttpClient the app makes, the WebSocket to its hub among them, gets its connections from
/// [Tunnel.connect] ([TunnelHttpOverrides], installed on main's first line, before anything can make a client: so even
/// the one dart:io's WebSocket makes for itself once, at its first dial, has it): through the tunnel where it carries
/// the host, as dart:io would otherwise. Which, is asked again for each connection, so a way chosen later holds for a
/// client made before. With the tunnel on but not ready (Tor still finding its way in, a hop that doesn't
/// answer), a host it carries is not reached at all: nothing goes straight in its place.
///
/// **The VPN** (lib/vpn, Matt, 2026-12-08: "Yes, app-only"): while it is up, every connection that neither way above
/// carries goes through its proxy instead ([useVpn]): WireGuard in the core, out at the node chosen. It carries the app's
/// own connections and nothing else of the device's; Direct is off while it is up too. Its own asks (a lease, another
/// node) go straight ([connect]'s `vpn: false`), and so do the app's updates ([directClient]).
///
/// **What it doesn't carry.** Calls: their sound and picture go to the relay's call server (TURN) as before, so it sees
/// this device's address for a call it carries; WebRTC makes its own sockets and Tor can't carry live sound well.
/// Direct, which links straight to friends' devices, is off while either way is on ([Net.directChosen]), and calls go
/// through the relay alone. What other networks' chats do (Telegram, Signal, WhatsApp, Matrix) is theirs, and what the
/// system does for the app (push notifications) the system's.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app_state.dart';
import '../net.dart' show Net;
import 'give_up.dart';
import 'hop_bridge.dart';
import 'socks.dart';
import 'tor_core.dart';

/// How the app's connections leave this device.
enum TunnelWay { off, hop, tor }

/// HttpClient as dart:io makes it, every connection through [Tunnel.connect].
class TunnelHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.connectionFactory = (uri, proxyHost, proxyPort) => Tunnel.instance.connect(uri, context: context);
    return client;
  }
}

/// HttpClient as dart:io makes it, with nothing in between: what reaches the hop itself.
class _Plain extends HttpOverrides {}

/// An HttpClient that goes straight out, never through the tunnel: for the app's own updates alone (Matt, 2026-12-06,
/// shown a Mac bringing 0.13.21 down through Tor at 500 KB/s, eight minutes where the box gives it in ten seconds:
/// "Updates go direct"). What it shows the box is that this address fetched an update; nothing it brings is believed
/// on the box's word, the files being held to the signed description (lib/desktop/updates.dart).
HttpClient directClient() => HttpOverrides.runWithHttpOverrides(() => HttpClient(), _Plain());

class Tunnel extends ChangeNotifier {
  Tunnel._();
  static final Tunnel instance = Tunnel._();

  /// The choices it is kept as: the way (`hop`, `tor`, nothing for off), the hop's address, and the relays' onion
  /// addresses as their hellos said them (a JSON object, host to onion).
  static const wayName = 'net_tunnel', hopName = 'net_hop', onionsName = 'net_onions';

  /// Two hops, where the way is a hop (`net_hops`, `2` or nothing): see [HopBridge.twoHops].
  static const hopsName = 'net_hops';

  /// The host of the relay in use: what a hop always carries. The relay chosen (`net_hub`, as lib/net/net.dart reads
  /// it), or Uplink's; a test gives its own.
  static String Function()? relayHostForTest;
  String relayHost() {
    final given = relayHostForTest;
    if (given != null) return given();
    final own = _app?.choice('net_hub', '').trim() ?? '';
    return Uri.tryParse(own.isEmpty ? Net.homeHub : own)?.host.toLowerCase() ?? '';
  }

  /// Told when the way changes, after it has: the routes dial their relay again, and Direct follows (net.dart).
  static Future<void> Function()? onChanged;

  /// Makes Tor's proxy: the core's, where this build has one ([TorCore.open]). A test gives its own.
  static Future<({int port, TorCore? core})> Function()? torStarter;

  AppState? _app;

  /// Done once the way chosen has been read and started ([useForApp]): a connection asked for before then waits for
  /// it (ten seconds at most), so nothing a tunnel would carry goes straight in the moments before.
  final Completer<void> _read = Completer<void>();

  TunnelWay _way = TunnelWay.off;
  String _hop = '';
  bool _twoHops = false;
  int? _port;
  HopBridge? _bridge;
  TorCore? _tor;
  Timer? _watch;
  Set<String> _hopTo = {};
  final Map<String, String> _onions = {};

  /// Why the way chosen isn't working, in words to show; null where it is, or is off.
  String? problem;

  /// What is wrong now, where anything is: [problem], or what the hop last said when a connection through it failed.
  String? get trouble => problem ?? (_way == TunnelWay.hop ? _bridge?.problem : null);

  /// How the app's connections leave this device now.
  TunnelWay get way => _way;

  /// Whether this device's address is hidden from the relay: a way is chosen. (Ready or not: nothing it carries goes
  /// any other way.)
  bool get on => _way != TunnelWay.off;

  int? _vpnPort;
  String? _vpnUser;

  /// Whether the VPN is up and the app's connections go through it ([useVpn]).
  bool get vpnOn => _vpnPort != null;

  /// Sends every connection no way above carries through the VPN's proxy on loopback at [port], as [user]; null, straight
  /// again. Then the relay is dialled again, so the connection to it moves at once ([onChanged]).
  void useVpn(int? port, String? user) {
    if (port == _vpnPort && user == _vpnUser) return;
    _vpnPort = port;
    _vpnUser = port == null ? null : user;
    notifyListeners();
    unawaited(onChanged?.call());
  }

  /// The hop's address, as chosen.
  String get hop => _hop;

  /// Whether a hop goes on through a second relay, one shared with everyone on Uplink ([HopBridge.twoHops]).
  bool get twoHops => _twoHops;

  /// Chooses two hops or one: kept, and the next connection through the hop goes so.
  void setTwoHops(bool on) {
    if (on == _twoHops) return;
    _twoHops = on;
    _bridge?.twoHops = on;
    _app?.keep(hopsName, on ? '2' : '');
    notifyListeners();
    unawaited(onChanged?.call());
  }

  /// Whether this build has Tor in it.
  bool get torOffered => (torStarter != null) || TorCore.open() != null;

  /// Where Tor stands, and how far it has found its way in (out of 100).
  TorState get torState => _tor?.state ?? (_way == TunnelWay.tor && _port != null ? TorState.ready : TorState.off);
  int get torProgress => _tor?.progress ?? (torState == TorState.ready ? 100 : 0);

  /// Whether connections it carries can go now.
  bool get ready => switch (_way) {
    TunnelWay.off => false,
    TunnelWay.hop => _port != null && problem == null,
    TunnelWay.tor => _port != null && torState == TorState.ready,
  };

  /// Reads the way chosen, and starts it ([wayName]). Installs [TunnelHttpOverrides] where dart:io is, once: from here
  /// on every connection the app makes asks [connect].
  Future<void> useForApp(AppState app, {bool install = true}) async {
    _app = app;
    if (install && !kIsWeb) HttpOverrides.global = TunnelHttpOverrides();
    _hop = app.choice(hopName, '');
    _twoHops = app.choice(hopsName, '') == '2';
    _onions
      ..clear()
      ..addAll(_readOnions(app.choice(onionsName, '')));
    final way = switch (app.choice(wayName, '')) {
      'hop' => TunnelWay.hop,
      'tor' => TunnelWay.tor,
      _ => TunnelWay.off,
    };
    if (way != TunnelWay.off) await _start(way);
    if (!_read.isCompleted) _read.complete();
  }

  /// Chooses how the app's connections leave this device, and starts it: null where it did, else why not (the choice
  /// is kept as it was). For [TunnelWay.hop], [hop] is the relay to go through: it is asked first where it goes.
  Future<String?> choose(TunnelWay way, {String? hop}) async {
    if (way == TunnelWay.hop) {
      final at = hopAddress(hop ?? _hop);
      if (at == null) return 'Type a relay\'s address, like relay.example.com.';
      final relay = relayHost().toLowerCase();
      if (at.split(':').first == relay) return 'That\'s the relay you already use. A hop has to be another one.';
      final to = await _askHop(at);
      if (to == null) return 'That relay doesn\'t carry hops.';
      if (relay.isNotEmpty && !to.contains(relay)) return 'That relay doesn\'t carry hops to yours.';
      _hop = at;
      _hopTo = to;
      _app?.keep(hopName, at);
    }
    if (way == TunnelWay.tor && !torOffered) return 'Tor isn\'t in this build of Uplink.';
    await _stop();
    _way = TunnelWay.off;
    final problem = way == TunnelWay.off ? null : await _start(way);
    _app?.keep(wayName, switch (_way) {
      TunnelWay.hop => 'hop',
      TunnelWay.tor => 'tor',
      TunnelWay.off => '',
    });
    notifyListeners();
    await onChanged?.call();
    return problem;
  }

  Future<String?> _start(TunnelWay way) async {
    _way = way;
    problem = null;
    try {
      if (way == TunnelWay.hop) {
        final at = hopAddress(_hop);
        if (at == null) throw StateError('no hop chosen');
        final bridge = _bridge = await HopBridge.open(at, dial: directDial, plain: _plainHop(at));
        bridge
          ..onProblem = notifyListeners
          ..twoHops = _twoHops;
        _port = bridge.port;
        // Where else it goes, asked again each start; the relay in use is carried whatever it answers.
        unawaited(_askHop(at).then((to) {
          if (to != null) _hopTo = to;
        }));
      } else {
        final starter = torStarter;
        if (starter != null) {
          final made = await starter();
          _tor = made.core;
          _port = made.port;
        } else {
          final core = TorCore.open();
          if (core == null) throw StateError('Tor isn\'t in this build of Uplink.');
          _tor = core;
          _port = await core.start();
        }
        _watchTor();
      }
    } catch (e) {
      problem = e is StateError ? e.message : '$e';
    }
    notifyListeners();
    return problem;
  }

  Future<void> _stop() async {
    _watch?.cancel();
    _watch = null;
    final bridge = _bridge, tor = _tor;
    _bridge = null;
    _tor = null;
    _port = null;
    await bridge?.close();
    tor?.stop();
  }

  /// Says how Tor is coming along while it finds its way in, then once it is in (or has failed).
  void _watchTor() {
    _watch?.cancel();
    var last = (torState, torProgress);
    _watch = Timer.periodic(const Duration(milliseconds: 500), (t) {
      final now = (torState, torProgress);
      if (now != last) {
        last = now;
        if (now.$1 == TorState.failed) {
          final said = _tor?.problem ?? '';
          problem = said.isEmpty ? 'Tor couldn\'t find its way into the network.' : said;
        }
        notifyListeners();
      }
      if (now.$1 == TorState.ready || now.$1 == TorState.failed) t.cancel();
    });
  }

  /// Whether a connection to [host] goes through the tunnel: never one on this device or its own network; through
  /// Tor, anything else; through a hop, the relay in use and the relays the hop goes to.
  bool carries(String host) {
    if (_way == TunnelWay.off) return false;
    final h = host.toLowerCase();
    if (isLocal(h)) return false;
    if (_way == TunnelWay.tor) return true;
    final hop = hopAddress(_hop)?.split(':').first;
    if (h == hop) return false;
    return h == relayHost().toLowerCase() || _hopTo.contains(h);
  }

  /// How long a connection to [host] may take to be made, the WebSocket to a hub among them (lib/net/hub_link_io.dart):
  /// [direct] (where not given, [dialDirect], ten seconds) any way but Tor or the VPN. Through Tor (it is chosen and
  /// carries [host], or [host] is an onion address), as long as Tor itself is given ([socksWithin]) and [direct] again
  /// for TLS and the WebSocket's own handshake after: a relay's onion address reached cold (its descriptor fetched, a
  /// rendezvous made) often takes more than ten seconds. Cut at ten, the box's onion was reached on the first dial in
  /// three runs of seven (2026-12-11, test/live/network_tor_live_test.dart); each dial cut short came to "The relay
  /// server could not be reached" and a wait of 3, 6, 12 s before the next, 16 to 54 s in all.
  ///
  /// Through the VPN (it is up and Tor or a hop doesn't carry [host]: [connect]), as long as its proxy is given
  /// ([vpnWithin]) and [direct] again. Cut at ten, as it was until 2026-12-11 (found with the live suite; Matt: "start
  /// on … anything else you found"), a connection the proxy was still making was given up on with twenty of its thirty
  /// seconds left.
  ///
  /// [direct] is a caller's own time for a way with nothing in between, kept as it is there: asking another relay a
  /// username (lib/net/relay_ask.dart) or whether an Uplink relay answers at an address (lib/net/relay_choice.dart).
  Duration dialWithin(String host, {Duration? direct}) {
    final d = direct ?? dialDirect;
    final h = host.toLowerCase();
    if (h.endsWith('.onion') || (_way == TunnelWay.tor && carries(h))) return socksWithin + d;
    if (_vpnPort != null && !carries(h) && !isLocal(h)) return vpnWithin + d;
    return d;
  }

  /// How long a dial is given any way but through Tor or the VPN ([dialWithin]); a test makes it shorter.
  @visibleForTesting
  static Duration dialDirect = const Duration(seconds: 10);

  /// How long the VPN's proxy is given to make a connection ([connect]): its node is one more hop, and makes the
  /// connection itself, so it is given longer than a direct dial, though not Tor's two minutes.
  static const vpnWithin = Duration(seconds: 30);

  /// The port [uri] is dialled on: its own, or the scheme's. dart:io's WebSocket hands the connection factory a
  /// `wss://host/hub` as `https://host:0/hub` (a ws or wss address has no default port in Dart's Uri, and the 0 is
  /// kept), which HttpClient itself would dial on 443 but a factory must make 443 itself. Dialled as 0, it failed at
  /// once on every phone and computer from 0.13.15 to 0.13.18 ("The relay server could not be reached"; Matt,
  /// 2026-12-05: "no phones can connect either").
  static int portOf(Uri uri) {
    if (uri.port != 0) return uri.port;
    return uri.scheme == 'https' || uri.scheme == 'wss' ? 443 : 80;
  }

  /// A connection to [uri] for HttpClient ([TunnelHttpOverrides]): through the tunnel where it carries the host,
  /// TLS spoken to the host itself inside for https; else through the VPN while it is up (unless [vpn] is false: the
  /// VPN's own asks); else as dart:io would make it. Nothing carried goes any other way. Whichever way, one given up on
  /// is closed ([givingUpCloses]).
  Future<ConnectionTask<Socket>> connect(Uri uri, {SecurityContext? context, bool vpn = true}) async {
    final secure = uri.scheme == 'https' || uri.scheme == 'wss';
    final host = uri.host, port = portOf(uri);
    if (!_read.isCompleted && !isLocal(host)) await _read.future.timeout(const Duration(seconds: 10), onTimeout: () {});
    if (!carries(host)) {
      final through = _vpnPort;
      if (vpn && through != null && !isLocal(host)) {
        return givingUpCloses(() async => ConnectionTask.fromSocket(socksConnect(through, host, port, secure: secure, isolation: _vpnUser, context: context, timeout: vpnWithin), () {}));
      }
      return givingUpCloses(() => secure ? SecureSocket.startConnect(host, port, context: context) : Socket.startConnect(host, port));
    }
    final proxy = _port;
    if (proxy == null) {
      throw SocketException(_way == TunnelWay.tor ? 'Tor isn\'t running' : 'the hop isn\'t open', osError: const OSError('tunnel not ready'));
    }
    if (_way == TunnelWay.hop && !secure) throw const SocketException('a hop carries only TLS to a relay');
    final onion = _way == TunnelWay.tor ? _onions[host.toLowerCase()] : null;
    final isolation = _way == TunnelWay.tor ? host.toLowerCase() : null;
    return givingUpCloses(() async => ConnectionTask.fromSocket(socksConnect(proxy, onion ?? host, port, secure: secure, tlsHost: host, isolation: isolation, context: context), () {}));
  }

  /// The onion address a relay's hello gave for [host] (relay/lib/hub.dart, `GHOST_ONION`): kept, and gone to through
  /// Tor from then on. Only an onion address as Tor names them (56 letters and digits) is taken; TLS is still spoken to
  /// the relay's own name over it, so a wrong one would reach nobody.
  void learnOnion(String host, Object? onion) {
    final h = host.toLowerCase();
    if (h.isEmpty || h.endsWith('.onion')) return;
    if (onion is! String || !RegExp(r'^[a-z2-7]{56}\.onion$').hasMatch(onion)) return;
    if (_onions[h] == onion) return;
    _onions[h] = onion;
    _app?.keep(onionsName, jsonEncode(_onions));
  }

  /// The onion address kept for [host], where there is one.
  String? onionOf(String host) => _onions[host.toLowerCase()];

  /// A hop's address as typed, made plain: `relay.example`, or with a port where one was given; null where it is
  /// none.
  static String? hopAddress(String typed) {
    var t = typed.trim().toLowerCase();
    if (t.isEmpty) return null;
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    if (u == null || u.host.isEmpty || !RegExp(r'^[a-z0-9.\-\[\]:]+$').hasMatch(u.host)) return null;
    return u.hasPort && u.port != 443 && u.port != 80 ? '${u.host}:${u.port}' : u.host;
  }

  /// Whether [host] is this device or on its own network: loopback, a private or link-local address, `localhost`, a
  /// `.local` name.
  static bool isLocal(String host) {
    final h = host.startsWith('[') && host.endsWith(']') ? host.substring(1, host.length - 1) : host;
    if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true;
    final a = InternetAddress.tryParse(h);
    if (a == null) return false;
    if (a.isLoopback || a.isLinkLocal) return true;
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) {
      return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168) || (b[0] == 100 && b[1] >= 64 && b[1] < 128);
    }
    return (b[0] & 0xfe) == 0xfc;
  }

  /// A hop on this machine (a test's, or a developer's) is reached without TLS.
  static bool _plainHop(String at) => isLocal(at.replaceFirst(RegExp(r':\d+$'), ''));

  /// Where the hop at [at] says it goes (`GET /hop`): the hosts, or null where it carries no hops or didn't answer.
  Future<Set<String>?> _askHop(String at) async {
    final client = directClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('${_plainHop(at) ? 'http' : 'https'}://$at/hop')).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(await utf8.decodeStream(res).timeout(const Duration(seconds: 10)));
      if (j is! Map || j['hop'] != true || j['to'] is! List) return null;
      return {for (final t in j['to'] as List) if (t is String) t.toLowerCase()};
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// A WebSocket to the hop itself, straight: never through the tunnel it is part of.
  static Future<WebSocket> directDial(Uri hop) =>
      WebSocket.connect(hop.toString(), customClient: HttpOverrides.runWithHttpOverrides(() => HttpClient(), _Plain()), compression: CompressionOptions.compressionOff);

  static Map<String, String> _readOnions(String kept) {
    try {
      final j = jsonDecode(kept);
      if (j is Map) return {for (final e in j.entries) if (e.key is String && e.value is String) e.key as String: e.value as String};
    } catch (_) {}
    return {};
  }

  /// Back to nothing chosen (a test).
  @visibleForTesting
  Future<void> resetForTest() async {
    await _stop();
    _way = TunnelWay.off;
    _vpnPort = null;
    _vpnUser = null;
    _hop = '';
    _hopTo = {};
    _onions.clear();
    problem = null;
    _app = null;
  }

  /// The hop's bridge, for a test to look at.
  @visibleForTesting
  HopBridge? get bridgeForTest => _bridge;
}
