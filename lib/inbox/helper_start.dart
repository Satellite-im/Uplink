import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:ghost_messaging/net/fast_gcm.dart';

import '../net/crypto.dart';
import '../platform_info.dart';
import '../sms.dart';

/// Where a network's helper program is on a computer, and how it is started (the audit of the bridges, 2026-12-11).
///
/// A build people are given runs the helper that came with it and nothing else: inside the app on a Mac
/// (Contents/Helpers), beside the program on Windows and Linux. Only a build of one's own (flutter run, a test) also
/// looks where [env] says and in the checkout's build folder. A released app once looked in both, so whatever could
/// set a variable for it, or have it started in a folder of its choosing, had its own program run as Uplink's and
/// handed the person's sign-ins.
///
/// [name] is the program's without its ending: 'signal-sidecar'. Null where there is none.
String? helperPlace(
  String name, {
  required String env,
  bool released = kReleaseMode,
  Map<String, String>? environment,
  String? program,
  String? folder,
}) {
  final windows = PlatformInfo.isWindows, linux = PlatformInfo.isLinux;
  final beside = File(program ?? PlatformInfo.resolvedExecutable).parent.path;
  final file = windows ? '$name.exe' : name;
  final named = released ? null : (environment ?? PlatformInfo.environment)[env];
  for (final path in [
    if (named != null && named.isNotEmpty) named,
    if (windows) '$beside\\$file' else if (linux) '$beside/$file' else '$beside/../Helpers/$file',
    if (!released) '${folder ?? Directory.current.path}/build/$name/${windows ? 'windows' : (linux ? 'linux' : 'mac')}/$file',
  ]) {
    if (File(path).existsSync()) return path;
  }
  return null;
}

/// Deletes the files a network brought down and the copies of those sent through it, in its folder [dir], as it is
/// signed out of (Matt, 2026-12-11). What the network holds is untouched.
Future<void> forgetHelperFiles(String dir) async {
  try {
    final files = Directory('$dir/files');
    if (await files.exists()) await files.delete(recursive: true);
  } catch (e) {
    debugPrint('$dir/files: $e');
  }
}

/// The key a helper seals its session file with (sidecar seal.go): made here, one for each network, kept where this
/// device keeps the account's words (the Keychain on a Mac, Android's vault; on Windows and Linux, which have no
/// keychain of Uplink's yet, a file only this person can read), and handed to the helper as the first line on its
/// standard input.
class HelperSeal {
  /// What a sealed file begins with. Twelve bytes of nonce follow it, then AES-256-GCM's output and tag, with the mark
  /// and the file's own name authenticated beside it.
  static const mark = 'uplink-sealed-1\n';

  /// What the helper is told, in its environment: that the key comes first on its input. Never the key.
  static const environment = {'UPLINK_SEAL': 'stdin'};

  static String _name(String network) => 'helper_seal_$network';

  /// [network]'s key; made where there is none. Null where the device can't keep one, and where there is none while
  /// [dir] holds a session sealed with one: the keychain may only be locked, so no new key takes the old one's place,
  /// and the sign-in there is left as it is.
  static Future<Uint8List?> keyFor(String network, String dir) async {
    try {
      final kept = _read(await Sms.instance.secretRead(_name(network)));
      if (kept != null) return kept;
      for (final file in const ['session.json', 'sessions.json']) {
        final f = File('$dir/$file');
        if (await f.exists() && isSealed(await f.readAsBytes())) return null;
      }
      final made = NetCrypto.randomBytes(32);
      await Sms.instance.secretKeep(_name(network), base64Encode(made));
      // Read back: a session sealed with a key that was not kept would be lost at the next start.
      final back = _read(await Sms.instance.secretRead(_name(network)));
      return back != null && listEquals(back, made) ? made : null;
    } catch (e) {
      debugPrint('$network: no key to seal its session with: $e');
      return null;
    }
  }

  static Uint8List? _read(String? text) {
    if (text == null) return null;
    try {
      final key = base64Decode(text);
      return key.length == 32 ? key : null;
    } catch (_) {
      return null;
    }
  }

  /// The line that hands the helper its key.
  static String line(Uint8List key) => jsonEncode({'op': 'seal_key', 'key': base64Encode(key)});

  static bool isSealed(List<int> data) {
    final m = utf8.encode(mark);
    return data.length >= m.length && listEquals(data.sublist(0, m.length), m);
  }

  /// What the session file [name] holds, its bytes [data] opened with [key]; as it is where it was never sealed. Null
  /// where it can't be opened.
  static String? open(Uint8List data, {required String name, Uint8List? key}) {
    if (!isSealed(data)) return utf8.decode(data);
    final at = utf8.encode(mark).length;
    if (key == null || data.length < at + 12 + 16) return null;
    try {
      final clear = FastGcm(key).open(Uint8List.sublistView(data, at, at + 12), Uint8List.fromList(utf8.encode('$mark$name')), Uint8List.fromList(data.sublist(at + 12)));
      return clear == null ? null : utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  /// Runs the helper at [binary] with its session in [dir], handing it [key] where there is one.
  static Future<Process> start(String binary, String dir, {Uint8List? key}) async {
    final p = await Process.start(binary, ['--dir', dir], environment: key == null ? null : environment);
    if (key != null) p.stdin.writeln(line(key));
    return p;
  }
}
