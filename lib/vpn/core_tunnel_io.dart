/// WireGuard in the Rust core (native/p2p, src/vpn.rs), through `dart:ffi`: the VPN for Uplink's own connections
/// alone (Matt, 2026-12-08: "is it possible to have the VPN only tunnel traffic in the app so that we don't use up
/// bandwith super fast?"). No tunnel of the system's, no prompt and no administrator: the core speaks WireGuard to the
/// node over UDP itself, with its own TCP/IP inside, and offers a SOCKS5 proxy on loopback that only this app may use
/// (the username it is started with). lib/net/tunnel/tunnel.dart sends every connection the app makes through it
/// while it is up, as it does Tor's.
///
/// **Nothing of it runs until it is started.** Opening the library only looks its functions up, as Tor's does
/// (lib/net/tunnel/tor_core_io.dart). A core from before it, or an iPhone's (which carries no core), finds none:
/// [CoreVpn.open] is null.
library;

import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../net/p2p/node_ffi.dart' show coreLibraries;

class CoreVpn {
  CoreVpn._(DynamicLibrary lib)
    : _start = lib.lookupFunction<Int32 Function(Pointer<Utf8>, Pointer<Utf8>), int Function(Pointer<Utf8>, Pointer<Utf8>)>('ghost_vpn_start'),
      _state = lib.lookupFunction<Int32 Function(), int Function()>('ghost_vpn_state', isLeaf: true),
      _stats = lib.lookupFunction<Int32 Function(Pointer<Uint64>, Pointer<Uint64>), int Function(Pointer<Uint64>, Pointer<Uint64>)>('ghost_vpn_stats', isLeaf: true),
      _problem = lib.lookupFunction<Int32 Function(Pointer<Uint8>, Int32), int Function(Pointer<Uint8>, int)>('ghost_vpn_problem', isLeaf: true),
      _stop = lib.lookupFunction<Void Function(), void Function()>('ghost_vpn_stop');

  final int Function(Pointer<Utf8>, Pointer<Utf8>) _start;
  final int Function() _state;
  final int Function(Pointer<Uint64>, Pointer<Uint64>) _stats;
  final int Function(Pointer<Uint8>, int) _problem;
  final void Function() _stop;

  static CoreVpn? _opened;
  static bool _tried = false;

  /// The core's VPN, or null where this build has none. Only its functions are looked up: nothing of it runs.
  static CoreVpn? open() {
    if (_tried) return _opened;
    _tried = true;
    for (final lib in coreLibraries()) {
      try {
        return _opened = CoreVpn._(lib);
      } catch (_) {
        // A core from before the VPN was in it: it lacks these functions.
      }
    }
    return null;
  }

  /// Starts WireGuard with [config] (wg-quick's words), or moves the one running to it: the port of its proxy on
  /// loopback, which takes only [user] as its SOCKS username. Answers at once, before the node has answered; a
  /// connection asked for meanwhile waits for it. Throws a [StateError] where it couldn't be started.
  int start(String config, String user) {
    final c = config.toNativeUtf8(), u = user.toNativeUtf8();
    try {
      final port = _start(c, u);
      if (port <= 0 || port > 65535) {
        throw StateError(switch (port) {
          -2 => 'The VPN\'s proxy couldn\'t open on this device.',
          -4 => 'The VPN server\'s address couldn\'t be found.',
          _ => problem.isEmpty ? 'The VPN couldn\'t be set up.' : problem,
        });
      }
      return port;
    } finally {
      malloc.free(c);
      malloc.free(u);
    }
  }

  /// 0 off, 1 connecting, 2 on (the node answered lately), 3 failed (it hasn't; the core keeps trying).
  int get state => _state();

  /// Bytes from and to the node since it started; null while off.
  ({int rx, int tx})? get stats {
    final rx = malloc<Uint64>(), tx = malloc<Uint64>();
    try {
      if (_stats(rx, tx) != 0) return null;
      return (rx: rx.value, tx: tx.value);
    } finally {
      malloc.free(rx);
      malloc.free(tx);
    }
  }

  /// What last went wrong, in the core's words; empty where nothing has.
  String get problem {
    const most = 512;
    final buf = malloc<Uint8>(most);
    try {
      final n = _problem(buf, most);
      if (n <= 0) return '';
      return utf8.decode(buf.asTypedList(n < most ? n : most), allowMalformed: true);
    } finally {
      malloc.free(buf);
    }
  }

  /// Stops it, closing every connection through it.
  void stop() => _stop();
}
