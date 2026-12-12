/// The helper programs and libraries of the other networks, fetched when a network is first switched on rather than
/// carried in every copy of the app (Matt, 2026-12-11: "I wonder if we can make it so plugins get loaded from external
/// sources so they don't bloat the app?"; "go ahead and break out plugins and integrations as well and make them
/// download into the app"). The nine bridge helpers were 164 MB of a 523 MB Mac app.
///
/// - **What is believed** is the file's SHA-256 and size, pinned in this build (lib/inbox/helper_pins.g.dart, written
///   by tool/release-helpers.mjs), as the on-device model's is (lib/ai/qwen.dart). Where the file comes from is never
///   believed: a server that answers with anything else is answered with a refusal, and nothing of it is run.
/// - **Where it is kept** is the app's own folder on the computer (`helpers/<name>/<sha256>/`), so an update of the app
///   leaves it in place, and a helper that did not change between two releases is not fetched again.
/// - **Computers only.** A phone runs a helper only from inside its APK (Android 10 and later refuse to run a program
///   from an app's own folder), an iPhone runs none, and a browser has no files: [here] is null on all three, and
///   nothing is offered.
/// - **A helper beside the app still wins** ([locate]): a build that carries its helpers, or a developer's own, runs
///   them as before.
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../ai/qwen.dart' show fetchFileInto;
import '../desktop/store.dart';
import '../platform_info.dart';
import '../site.dart' show backendUrl;
import 'helper_pins.g.dart';

/// One helper as this build asks for it: the file's name, the version of its source it was built from, and what the
/// file must be.
class HelperPin {
  const HelperPin({required this.file, required this.version, required this.sha256, required this.bytes});

  /// The file's name as it is kept and run: 'signal-sidecar', 'whatsapp-sidecar.exe', 'libtdjson.dylib'.
  final String file;

  /// The helper's own version (its source's commit), shown with its licence and where its source is.
  final String version;

  /// The file's SHA-256, 64 hex digits in lower case, and its size in bytes.
  final String sha256;
  final int bytes;
}

/// Fetches [url] into [path]`.part`, going on from what an earlier try left ([fetchFileInto]'s shape): a test gives
/// its own.
typedef HelperFetch = Future<void> Function(String url, String path, {int? most, required void Function(int got, int? whole) got, required bool Function() stop});

class HelperStore extends ChangeNotifier {
  /// Nothing is read or fetched here: a test gives its own [pins], [root], [platform] and [fetch].
  HelperStore({Map<String, HelperPin>? pins, Directory? root, String? platform, String? base, HelperFetch? fetch})
      : _pins = pins ?? helperPins,
        _root = root,
        _platform = platform,
        _base = base ?? '$backendUrl/helpers',
        _fetch = fetch ?? fetchFileInto;

  static HelperStore instance = HelperStore();

  final Map<String, HelperPin> _pins;
  Directory? _root;
  final String? _platform;
  final String _base;
  final HelperFetch _fetch;

  /// Fetches under way by helper, the part of each in hand (0 to 1), and why the last try of one failed.
  final _going = <String, Future<String?>>{};
  final _part = <String, double>{};
  final _errors = <String, String>{};

  /// What kind of computer this is, as a pin's key names it; null on a phone or in a browser, where nothing is fetched.
  static String? get here {
    if (kIsWeb) return null;
    final os = PlatformInfo.isMacOS ? 'mac' : (PlatformInfo.isWindows ? 'windows' : (PlatformInfo.isLinux ? 'linux' : null));
    if (os == null) return null;
    // The Dart runtime says what it was built for ('... on "macos_arm64"'): the processor this copy of the app runs as.
    return '$os-${PlatformInfo.runtimeVersion.contains('arm64') ? 'arm64' : 'x64'}';
  }

  String? get _here => _platform ?? here;

  /// The helpers' folder: the one given, else `helpers` in the app's own folder on this computer.
  Directory get root => _root ??= Directory('${DeskStore.defaultDir().path}${PlatformInfo.pathSeparator}helpers');

  /// What this build asks [name] to be on this computer, or null where it names none.
  HelperPin? pin(String name) {
    final at = _here;
    return at == null ? null : _pins['$at/$name'];
  }

  /// This build can fetch [name] for this computer.
  bool offers(String name) => pin(name) != null;

  /// Where [name]'s file is kept once fetched, whether or not it is there.
  String? _pathOf(String name) {
    final p = pin(name);
    if (p == null) return null;
    final s = PlatformInfo.pathSeparator;
    return '${root.path}$s$name$s${p.sha256}$s${p.file}';
  }

  /// [name]'s file where it is here whole, by its size (its SHA-256 is checked before every start: [ensure]).
  String? kept(String name) {
    final path = _pathOf(name), p = pin(name);
    if (path == null || p == null) return null;
    final f = File(path);
    return f.existsSync() && f.lengthSync() == p.bytes ? path : null;
  }

  /// [name] is offered and not here yet: switching its network on fetches it first.
  bool wanting(String name) => offers(name) && kept(name) == null;

  /// The part of [name] in hand while it is being fetched, 0 to 1; null where it is not.
  double? progress(String name) => _going.containsKey(name) ? (_part[name] ?? 0) : null;

  /// Why the last try at [name] failed, until the next one starts.
  String? error(String name) => _errors[name];

  /// [name]'s file, fetched first where it is not here: its path once it is here and is the file this build pins, or
  /// null where this build names none for this computer, the fetch failed ([error] says why), or what came was not
  /// the file. Asked before every start of a helper, as each is read whole against its pin each time (Matt, 2026-12-12:
  /// "a helper is checked before every start"). Asked again while a fetch is under way, it waits for that one.
  Future<String?> ensure(String name) => _going[name] ??= _ensure(name).whenComplete(() {
        _going.remove(name);
        _part.remove(name);
        notifyListeners();
      });

  Future<String?> _ensure(String name) async {
    final p = pin(name), path = _pathOf(name);
    if (p == null || path == null) return null;
    _errors.remove(name);
    try {
      if (kept(name) == null) {
        _part[name] = 0;
        notifyListeners();
        var told = DateTime.fromMillisecondsSinceEpoch(0);
        await _fetch('$_base/$name/${p.sha256}/${p.file}', path, most: p.bytes, stop: () => false, got: (got, _) {
          _part[name] = p.bytes == 0 ? 0 : (got / p.bytes).clamp(0, 1).toDouble();
          // Told a few times a second: the bar has no more to draw.
          final now = DateTime.now();
          if (now.difference(told) > const Duration(milliseconds: 200)) {
            told = now;
            notifyListeners();
          }
        });
        final part = File('$path.part');
        // Held to the pin before it is given its name: what is not the file is thrown away, so the next try starts
        // again rather than going on from it.
        if (await part.length() != p.bytes || await _sha256(part.path) != p.sha256) {
          await part.delete();
          throw const FormatException('What came was not the file this version of Uplink asks for');
        }
        // Made to run before it has its name: one named first and not yet made so, as the app was quit, could never be
        // started, and passed every later check.
        await _mayRun(part.path);
        await part.rename(path);
        unawaited(_prune(name, keep: p.sha256));
      } else {
        // Here already: read whole before every start, since the folder is one any program of this person's may write
        // to. Changed, it goes, and is fetched again.
        if (await _sha256(path) != p.sha256) {
          await File(path).delete();
          return _ensure(name);
        }
        await _mayRun(path);
      }
      return path;
    } catch (e) {
      _errors[name] = e is FormatException ? e.message : 'Couldn\'t download it. Check the connection and try again.';
      return null;
    }
  }

  /// Lets the file at [path] be run, where it can't be yet. Windows asks nothing of a file for that.
  static Future<void> _mayRun(String path) async {
    if (PlatformInfo.isWindows || (await FileStat.stat(path)).mode & 0x49 == 0x49) return;
    // By its whole path: the bare name is looked for wherever PATH says.
    final r = await Process.run('/bin/chmod', ['755', path]);
    if (r.exitCode != 0) throw FileSystemException('Could not be made to run', path);
  }

  /// A file's SHA-256 in lower-case hex, read off the thread that draws: a helper is tens of megabytes.
  static Future<String> _sha256(String path) => compute(_sha256Of, path);

  /// Deletes the copies of [name] this build no longer asks for: an update's new helper leaves the old one behind.
  Future<void> _prune(String name, {required String keep}) async {
    try {
      final dir = Directory('${root.path}${PlatformInfo.pathSeparator}$name');
      await for (final e in dir.list()) {
        if (e is Directory && !e.path.endsWith(keep)) await e.delete(recursive: true);
      }
    } catch (_) {}
  }

  /// Deletes [name]'s file from this computer: its network was switched off, and nothing else runs it.
  Future<void> forget(String name) async {
    try {
      final dir = Directory('${root.path}${PlatformInfo.pathSeparator}$name');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    notifyListeners();
  }

  /// Where the helper [name] is on this computer: the first of [beside] that is there (beside the app; in a build of
  /// one's own also where the environment says and the checkout's: helperPlace, lib/inbox/helper_start.dart), else the fetched one, fetched now where [fetch] allows and this build offers it.
  /// Null where it is nowhere and cannot be fetched.
  Future<String?> locate(String name, {required List<String> beside, bool fetch = true}) async {
    for (final c in beside) {
      if (c.isNotEmpty && File(c).existsSync()) return c;
    }
    if (!offers(name) || (!fetch && kept(name) == null)) return null;
    // Here already, it is still read against its pin before it is run.
    return ensure(name);
  }
}

Future<String> _sha256Of(String path) async => (await sha256.bind(File(path).openRead()).first).toString();
