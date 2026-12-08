/// The device's own WireGuard tunnel, as the app's Dart sees it (Matt, 2026-12-08: a VPN in the app, its exits the
/// official relays for now). Each platform brings it up in its own way: Android's `VpnService` with WireGuard's
/// GoBackend, the Mac's and iPhone's Packet Tunnel extension with WireGuardKit. They all speak one channel:
///
/// - MethodChannel `ghost/vpn`: `prepare` → bool (the system's "allow a VPN" asked, where it needs asking), `up`
///   `{config, name}` (a wg-quick config, [wgQuickConfig]), `down`, `state` → `off`|`connecting`|`on`|`error`, `stats`
///   → `{rx, tx}` bytes.
/// - EventChannel `ghost/vpn/state`: each state as it changes.
///
/// **Uplink's own connections alone** (Matt, 2026-12-08: "is it possible to have the VPN only tunnel traffic in the
/// app so that we don't use up bandwith super fast?" "Yes, app-only"): wherever the build carries the Rust core
/// (Android, the Mac, Windows, Linux), the tunnel is the core's ([CoreVpnTunnel], core_tunnel.dart): WireGuard with no
/// tunnel of the system's, a SOCKS5 proxy on loopback that lib/net/tunnel/tunnel.dart sends every connection of the
/// app's through. Nothing else on the device goes through it, and no system prompt is asked. The channel above is
/// left for the iPhone, which carries no core, and has its tunnel only with the VPN's signing.
///
/// A browser has none: [VpnTunnel.offeredHere] says so, and Settings says "coming soon".
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

import '../net/tunnel/tunnel.dart' show Tunnel;
import '../platform_info.dart';
import 'core_tunnel.dart';

/// Where the tunnel stands, as the platform says it.
enum VpnTunnelState {
  off,
  connecting,
  on,
  error;

  static VpnTunnelState of(Object? said) => switch (said) {
        'on' => on,
        'connecting' => connecting,
        'error' => error,
        _ => off,
      };
}

/// The device's tunnel: the platform's ([ChannelVpnTunnel]), or a test's ([FakeVpnTunnel]).
abstract class VpnTunnel {
  /// Whether this kind of device has a tunnel in Uplink yet: wherever the build carries the core's, and the iPhone
  /// (whose channel says "coming soon" until it is signed for one).
  static bool get offeredHere => !PlatformInfo.isWeb && (PlatformInfo.isIOS || CoreVpn.open() != null);

  /// This device's tunnel: the core's where the build carries it, else the platform's over the channel.
  static VpnTunnel forHere() {
    final core = PlatformInfo.isWeb ? null : CoreVpn.open();
    return core != null ? CoreVpnTunnel(core: CoreVpnCalls.of(core)) : ChannelVpnTunnel();
  }

  /// Asks the system for leave to run a VPN where it must be asked: false where the person said no.
  Future<bool> prepare();

  /// Brings the tunnel up with [config] (wg-quick's words) under [name], or changes the one up to it.
  Future<void> up(String config, {required String name});

  Future<void> down();

  Future<VpnTunnelState> state();

  /// Bytes received and sent through the tunnel since it came up; null where the platform can't say.
  Future<({int rx, int tx})?> stats();

  /// Each state as the platform says it.
  Stream<VpnTunnelState> get states;
}

/// The platform's tunnel over `ghost/vpn`.
class ChannelVpnTunnel implements VpnTunnel {
  ChannelVpnTunnel({MethodChannel? channel, EventChannel? events})
      : _channel = channel ?? const MethodChannel('ghost/vpn'),
        _events = events ?? const EventChannel('ghost/vpn/state');

  final MethodChannel _channel;
  final EventChannel _events;
  Stream<VpnTunnelState>? _states;

  @override
  Future<bool> prepare() async => await _channel.invokeMethod<bool>('prepare') ?? false;

  @override
  Future<void> up(String config, {required String name}) => _channel.invokeMethod<void>('up', {'config': config, 'name': name});

  @override
  Future<void> down() => _channel.invokeMethod<void>('down');

  @override
  Future<VpnTunnelState> state() async => VpnTunnelState.of(await _channel.invokeMethod<String>('state'));

  @override
  Future<({int rx, int tx})?> stats() async {
    final m = await _channel.invokeMethod<Map<Object?, Object?>>('stats');
    final rx = m?['rx'], tx = m?['tx'];
    return rx is int && tx is int ? (rx: rx, tx: tx) : null;
  }

  @override
  Stream<VpnTunnelState> get states => _states ??= _events.receiveBroadcastStream().map(VpnTunnelState.of).asBroadcastStream();
}

/// What [CoreVpnTunnel] asks of the core ([CoreVpn]), apart so a test can stand in for it.
class CoreVpnCalls {
  const CoreVpnCalls({required this.start, required this.state, required this.stats, required this.stop});

  CoreVpnCalls.of(CoreVpn core) : this(start: core.start, state: () => core.state, stats: () => core.stats, stop: core.stop);

  final int Function(String config, String user) start;
  final int Function() state;
  final ({int rx, int tx})? Function() stats;
  final void Function() stop;
}

/// The core's WireGuard ([CoreVpn]) as the VPN's tunnel: up starts it (or moves it to another node) and has the app's
/// one way out ([Tunnel.useVpn]) send every connection through its proxy; down stops it and has them go straight
/// again. Its state is asked every [every] while it runs, and said when it changes.
class CoreVpnTunnel implements VpnTunnel {
  CoreVpnTunnel({required CoreVpnCalls core, void Function(int? port, String? user)? route, this.every = const Duration(seconds: 1)})
    : _core = core,
      _route = route ?? Tunnel.instance.useVpn;

  final CoreVpnCalls _core;
  final void Function(int? port, String? user) _route;
  final Duration every;
  final _states = StreamController<VpnTunnelState>.broadcast();
  Timer? _watch;
  VpnTunnelState _last = VpnTunnelState.off;
  bool _up = false;

  /// The proxy's username: made once for this run of the app, so no other program on the device can send through it.
  @visibleForTesting
  static final String user = () {
    final r = math.Random.secure();
    return List<String>.generate(24, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }();

  /// Nothing to ask the system: the tunnel is the app's own.
  @override
  Future<bool> prepare() async => true;

  @override
  Future<void> up(String config, {required String name}) async {
    final port = _core.start(config, user);
    _up = true;
    _route(port, user);
    _say(_of(_core.state()));
    _watch ??= Timer.periodic(every, (_) {
      if (_up) _say(_of(_core.state()));
    });
  }

  @override
  Future<void> down() async {
    _up = false;
    _watch?.cancel();
    _watch = null;
    _route(null, null);
    _core.stop();
    _say(VpnTunnelState.off);
  }

  @override
  Future<VpnTunnelState> state() async => _up ? _of(_core.state()) : VpnTunnelState.off;

  @override
  Future<({int rx, int tx})?> stats() async => _up ? _core.stats() : null;

  @override
  Stream<VpnTunnelState> get states => _states.stream;

  void _say(VpnTunnelState s) {
    if (s == _last) return;
    _last = s;
    _states.add(s);
  }

  static VpnTunnelState _of(int said) => switch (said) {
    1 => VpnTunnelState.connecting,
    2 => VpnTunnelState.on,
    3 => VpnTunnelState.error,
    _ => VpnTunnelState.off,
  };
}

/// A tunnel that only says what it was told, for the tests: [allow] answers [prepare], [failUp] makes [up] throw, and
/// [say] stands for the platform saying a state of its own (a network lost).
class FakeVpnTunnel implements VpnTunnel {
  FakeVpnTunnel({this.allow = true});

  bool allow;
  Object? failUp;

  /// Thrown by [prepare] where set (a platform's error, such as a build with no tunnel).
  Object? failPrepare;
  VpnTunnelState current = VpnTunnelState.off;
  ({int rx, int tx}) counted = (rx: 0, tx: 0);

  /// Each config brought up, in order, and how many times it was brought down.
  final List<({String config, String name})> ups = [];
  int downs = 0, prepares = 0;

  final _states = StreamController<VpnTunnelState>.broadcast(sync: true);

  void say(VpnTunnelState s) {
    current = s;
    _states.add(s);
  }

  @override
  Future<bool> prepare() async {
    prepares++;
    if (failPrepare != null) throw failPrepare!;
    return allow;
  }

  @override
  Future<void> up(String config, {required String name}) async {
    if (failUp != null) throw failUp!;
    ups.add((config: config, name: name));
    say(VpnTunnelState.on);
  }

  @override
  Future<void> down() async {
    downs++;
    say(VpnTunnelState.off);
  }

  @override
  Future<VpnTunnelState> state() async => current;

  @override
  Future<({int rx, int tx})?> stats() async => counted;

  @override
  Stream<VpnTunnelState> get states => _states.stream;
}

/// A wg-quick config for one peer: this device's [privateKey] at [address], everything ([allowed]) through the node
/// whose key is [server] at [endpoint], its [dns] asked for names.
String wgQuickConfig({required String privateKey, required String address, required String dns, required String server, required String endpoint, String allowed = '0.0.0.0/0, ::/0'}) => [
      '[Interface]',
      'PrivateKey = $privateKey',
      'Address = $address',
      if (dns.isNotEmpty) 'DNS = $dns',
      '',
      '[Peer]',
      'PublicKey = $server',
      'AllowedIPs = $allowed',
      'Endpoint = $endpoint',
      'PersistentKeepalive = 25',
      '',
    ].join('\n');
