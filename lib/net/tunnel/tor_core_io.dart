/// Tor in the Rust core (native/p2p, src/tor.rs: Arti, the Tor Project's own Tor in Rust), through `dart:ffi`. Started,
/// it runs a SOCKS5 proxy on this device's loopback (socks.dart speaks to it) and finds its way into the Tor network
/// in the background; connections made meanwhile wait for it.
///
/// **Nothing of it runs until it is started** (the person chose "Through Tor": tunnel.dart). Opening the library only
/// looks its functions up, as the direct network's does (lib/net/p2p/node_ffi_io.dart, coreLibraries). A build whose
/// core has no Tor in it (one from before, or an iPhone's, which carries no core) finds no functions: [TorCore.open]
/// is null, and Settings offers no Tor.
///
/// What it keeps: Tor's own state and its copy of the network's directory, in the app's own folder (`tor/state`,
/// `tor/cache`), so a later start is quicker; nothing of what goes through it.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../platform_info.dart';
import '../kept_files.dart' show keptDir;
import '../p2p/node_ffi.dart' show coreLibraries;
import 'tor_state.dart';

export 'tor_state.dart';

class TorCore {
  TorCore._(DynamicLibrary lib)
    : _start = lib.lookupFunction<Int32 Function(Pointer<Utf8>, Pointer<Utf8>), int Function(Pointer<Utf8>, Pointer<Utf8>)>('ghost_tor_start'),
      _state = lib.lookupFunction<Int32 Function(), int Function()>('ghost_tor_state', isLeaf: true),
      _progress = lib.lookupFunction<Int32 Function(), int Function()>('ghost_tor_progress', isLeaf: true),
      _problem = lib.lookupFunction<Int32 Function(Pointer<Uint8>, Int32), int Function(Pointer<Uint8>, int)>('ghost_tor_problem', isLeaf: true),
      _stop = lib.lookupFunction<Void Function(), void Function()>('ghost_tor_stop');

  final int Function(Pointer<Utf8>, Pointer<Utf8>) _start;
  final int Function() _state;
  final int Function() _progress;
  final int Function(Pointer<Uint8>, int) _problem;
  final void Function() _stop;

  static TorCore? _opened;
  static bool _tried = false;

  /// The core's Tor, or null where this build has none. Only its functions are looked up: nothing of it runs.
  static TorCore? open() {
    if (_tried) return _opened;
    _tried = true;
    for (final lib in coreLibraries()) {
      try {
        return _opened = TorCore._(lib);
      } catch (_) {
        // A core from before Tor was in it: it lacks these functions.
      }
    }
    return null;
  }

  /// Starts Tor, keeping its state in the app's own folder ([into] in its place, for a check run outside the app): the
  /// port of its SOCKS5 proxy on loopback, at once (before it has found its way in). Throws a [StateError] where it
  /// couldn't be started.
  Future<int> start({String? into}) async {
    final dir = into != null ? Directory(into) : await keptDir('tor');
    if (dir == null) throw StateError('no folder to keep Tor\'s state in');
    final state = Directory('${dir.path}${PlatformInfo.pathSeparator}state'), cache = Directory('${dir.path}${PlatformInfo.pathSeparator}cache');
    await state.create(recursive: true);
    await cache.create(recursive: true);
    final s = state.path.toNativeUtf8(), c = cache.path.toNativeUtf8();
    try {
      final port = _start(s, c);
      if (port <= 0 || port > 65535) {
        throw StateError(switch (port) {
          -1 => 'Tor was given a folder it can\'t use',
          -2 => 'Tor\'s proxy couldn\'t open on this device',
          _ => problem.isEmpty ? 'Tor couldn\'t be set up' : problem,
        });
      }
      return port;
    } finally {
      malloc.free(s);
      malloc.free(c);
    }
  }

  /// Where it stands.
  TorState get state => switch (_state()) {
    1 => TorState.starting,
    2 => TorState.ready,
    3 => TorState.failed,
    _ => TorState.off,
  };

  /// How far it has found its way into the network, out of 100.
  int get progress => _progress().clamp(0, 100);

  /// What last went wrong, in Tor's words; empty where nothing has.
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

  /// Stops Tor and its proxy, closing every connection through them.
  void stop() => _stop();
}
