/// ML-KEM-768 in the Rust core (native/p2p, src/mlkem.rs), through `dart:ffi`: what lib/net/ml_kem.dart hands its
/// work to wherever the core is there. The work is Cryspen's libcrux-ml-kem, formally verified, with nothing in it that
/// branches on a secret, which no Dart can promise; and quicker. The Dart one stays as the fallback and the reference
/// the tests hold this to (test/ml_kem_native_test.dart).
///
/// Three functions (uplink-p2p's README, "ML-KEM-768"), looked up apart from the direct network's and Tor's, in
/// whatever [coreLibraries] finds: Uplink's Rust core where an app built with it carries it ([corePlaces]). A core from before them, an iPhone's (whose app
/// carries none yet) or none at all: [MlKemNative.available] is false, and the Dart one does the work.
///
/// **Opened lazily, in each isolate for itself.** The first ask in an isolate opens the core there and looks the
/// functions up (forward secrecy seals and opens on a worker isolate of its own, which finds the core for itself), as
/// opening it for a node or Tor does; none is called until one is asked for. Each call hands the core its inputs in
/// memory of its own (a leaf call: pure computation, no callback), reads the answer back, and writes zeros over that
/// memory before it is let go, so no copy of a seed, a decapsulation key, a message or a shared secret is left outside
/// the Dart lists the caller holds.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';


/// Where Uplink's Rust core (uplink-p2p, `ghost_p2p`) is looked for, in order: [named] first where this is not a release
/// build (`GHOST_P2P_LIB`, for a test or a core of one's own), then where each platform's app carries it. A function of
/// what it is given alone, so every isolate works it out the same, and a test can ask it for any machine.
List<String> corePlaces({required bool release, required String os, required String program, required String current, String? named}) {
  // The folder a path is in, by the last separator of either kind: the same answer on whatever machine asks.
  String up(String path) => path.substring(0, [path.lastIndexOf('/'), path.lastIndexOf('\\'), 0].reduce((a, b) => a > b ? a : b));
  final beside = up(program);
  return [
    if (!release && named != null && named.isNotEmpty) named,
    if (os == 'android') 'libghost_p2p.so',
    if (os == 'macos') '${up(beside)}/Frameworks/libghost_p2p.dylib',
    if (os == 'macos' && !release) '$current/build/p2p/mac/libghost_p2p.dylib',
    if (os == 'windows') '$beside\\ghost_p2p.dll',
    if (os == 'linux') '$beside/lib/libghost_p2p.so',
  ];
}

/// Uplink's Rust core, each copy found at [corePlaces] for this program; on an iPhone, the program itself where it
/// holds the core's functions. Opening one runs nothing.
Iterable<DynamicLibrary> coreLibraries() sync* {
  for (final path in corePlaces(
    release: const bool.fromEnvironment('dart.vm.product'),
    os: Platform.operatingSystem,
    program: Platform.resolvedExecutable,
    current: Directory.current.path,
    named: Platform.environment['GHOST_P2P_LIB'],
  )) {
    DynamicLibrary? lib;
    try {
      lib = DynamicLibrary.open(path);
    } catch (_) {}
    if (lib != null) yield lib;
  }
  if (Platform.isIOS) {
    final self = DynamicLibrary.process();
    if (self.providesSymbol('ghost_p2p_abi')) yield self;
  }
}

typedef _KeyPairC = Int32 Function(Pointer<Uint8> seed, Pointer<Uint8> ek, Pointer<Uint8> dk);
typedef _KeyPair = int Function(Pointer<Uint8> seed, Pointer<Uint8> ek, Pointer<Uint8> dk);
typedef _EncapsC = Int32 Function(Pointer<Uint8> ek, Pointer<Uint8> m, Pointer<Uint8> ct, Pointer<Uint8> ss);
typedef _Encaps = int Function(Pointer<Uint8> ek, Pointer<Uint8> m, Pointer<Uint8> ct, Pointer<Uint8> ss);
typedef _DecapsC = Int32 Function(Pointer<Uint8> dk, Pointer<Uint8> ct, Pointer<Uint8> ss);
typedef _Decaps = int Function(Pointer<Uint8> dk, Pointer<Uint8> ct, Pointer<Uint8> ss);

/// The core's three functions, as one library holds them.
class _Functions {
  _Functions(DynamicLibrary lib)
    : keyPair = lib.lookupFunction<_KeyPairC, _KeyPair>('ghost_mlkem768_keypair', isLeaf: true),
      encapsulate = lib.lookupFunction<_EncapsC, _Encaps>('ghost_mlkem768_encaps', isLeaf: true),
      decapsulate = lib.lookupFunction<_DecapsC, _Decaps>('ghost_mlkem768_decaps', isLeaf: true);

  final _KeyPair keyPair;
  final _Encaps encapsulate;
  final _Decaps decapsulate;
}

abstract final class MlKemNative {
  /// What the core's functions answer: done; the key fails FIPS 203 section 7's check (an encapsulation key with a
  /// coefficient of q or more, a decapsulation key whose H(ek) is not its ek's). Anything else is a bug the core
  /// caught, with nothing written but zeros; lib/net/ml_kem.dart then does that one in Dart.
  static const int ok = 0, badKey = -1;

  // ML-KEM-768's sizes (FIPS 203, table 3), the seed d || z and the message m: lib/net/ml_kem.dart's, written here too
  // so that this file needs nothing of it.
  static const int _seed = 64, _ek = 1184, _dk = 2400, _ct = 1088, _ss = 32, _m = 32;

  /// The core's functions in this isolate, and whether this isolate has looked: it looks once, found or not.
  static _Functions? _functions;
  static bool _tried = false;

  static _Functions? _open() {
    if (_tried) return _functions;
    _tried = true;
    for (final lib in coreLibraries()) {
      try {
        return _functions = _Functions(lib);
      } catch (_) {
        // A core from before ML-KEM was in it: it lacks these functions.
      }
    }
    return null;
  }

  /// Whether this isolate can reach the core's ML-KEM; the first ask looks the functions up.
  static bool get available => _open() != null;

  /// ML-KEM.KeyGen_internal from [seed] (d || z, 64 bytes) into [encapsulationKey] (1184) and [decapsulationKey]
  /// (2400). Answers [ok], or another number with neither written.
  static int keyPair(Uint8List seed, Uint8List encapsulationKey, Uint8List decapsulationKey) {
    _sizes([(seed, _seed), (encapsulationKey, _ek), (decapsulationKey, _dk)]);
    final f = _core();
    return _with(_seed + _ek + _dk, (at) {
      final s = at, ek = at + _seed, dk = at + _seed + _ek;
      s.asTypedList(_seed).setAll(0, seed);
      final answer = f.keyPair(s, ek, dk);
      if (answer == ok) {
        encapsulationKey.setAll(0, ek.asTypedList(_ek));
        decapsulationKey.setAll(0, dk.asTypedList(_dk));
      }
      return answer;
    });
  }

  /// ML-KEM.Encaps_internal to [encapsulationKey] (1184 bytes) with [message] (m, 32), after section 7.2's check, into
  /// [ciphertext] (1088) and [sharedSecret] (32). Answers [ok]; [badKey] where the key fails the check; or another
  /// number. Nothing is written but on [ok].
  static int encapsulate(Uint8List encapsulationKey, Uint8List message, Uint8List ciphertext, Uint8List sharedSecret) {
    _sizes([(encapsulationKey, _ek), (message, _m), (ciphertext, _ct), (sharedSecret, _ss)]);
    final f = _core();
    return _with(_ek + _m + _ct + _ss, (at) {
      final ek = at, m = at + _ek, ct = at + _ek + _m, ss = at + _ek + _m + _ct;
      ek.asTypedList(_ek).setAll(0, encapsulationKey);
      m.asTypedList(_m).setAll(0, message);
      final answer = f.encapsulate(ek, m, ct, ss);
      if (answer == ok) {
        ciphertext.setAll(0, ct.asTypedList(_ct));
        sharedSecret.setAll(0, ss.asTypedList(_ss));
      }
      return answer;
    });
  }

  /// ML-KEM.Decaps with [decapsulationKey] (2400 bytes) of [ciphertext] (1088), after section 7.3's hash check, into
  /// [sharedSecret] (32): the secret, or for a changed ciphertext the implicit rejection value J(z || c). Answers [ok];
  /// [badKey] where the key fails the check; or another number. Nothing is written but on [ok].
  static int decapsulate(Uint8List decapsulationKey, Uint8List ciphertext, Uint8List sharedSecret) {
    _sizes([(decapsulationKey, _dk), (ciphertext, _ct), (sharedSecret, _ss)]);
    final f = _core();
    return _with(_dk + _ct + _ss, (at) {
      final dk = at, ct = at + _dk, ss = at + _dk + _ct;
      dk.asTypedList(_dk).setAll(0, decapsulationKey);
      ct.asTypedList(_ct).setAll(0, ciphertext);
      final answer = f.decapsulate(dk, ct, ss);
      if (answer == ok) sharedSecret.setAll(0, ss.asTypedList(_ss));
      return answer;
    });
  }

  static _Functions _core() => _open() ?? (throw StateError('the core\'s ML-KEM is not in this build: ask MlKemNative.available first'));

  /// The core reads and writes exactly these many bytes at each pointer, so each list is held to its size here.
  static void _sizes(List<(Uint8List, int)> lists) {
    for (final (list, size) in lists) {
      if (list.length != size) throw ArgumentError('ML-KEM-768 hands the core $size bytes here, not ${list.length}');
    }
  }

  /// [size] bytes of native memory for one call, written over with zeros and let go however the call ends.
  static int _with(int size, int Function(Pointer<Uint8> at) call) {
    final at = malloc<Uint8>(size);
    try {
      return call(at);
    } finally {
      at.asTypedList(size).fillRange(0, size, 0);
      malloc.free(at);
    }
  }
}
