import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'federation.dart' show Federation;
import 'sha256.dart';

/// One JSON file written whole, as accounts.json, handles.json and their like always were, without holding up the
/// relay's one thread while it is (audit of 2026-12-11, M19: each was put into words and written on the event loop at
/// every change, and anyone could make them large), and readable by the relay's own user alone (L23).
///
/// [soon] has the words made on another isolate and the file written asynchronously; [now] does both at once, on this
/// thread, for when the relay stops or the caller has promised what it said is kept. Either way it goes to a file
/// beside and is renamed over, so the file is always whole, and of two writes the later one stands: an older one still
/// under way never lands after a newer.
///
/// Written, and read back ([read]), [piece] by [piece], never as one string: made whole, the words of a file took ten
/// times its size, and 34 MB of accounts took the main relay past the memory it may have (the relay's second audit,
/// 2026-12-12).
class KeptWhole {
  KeptWhole(this.file);

  final File file;

  // The number of the newest write asked for, and the one under way, which the next waits behind.
  int _asked = 0;
  Future<void>? _busy;

  /// Whether a write asked for with [soon] has not reached the file yet.
  bool get waiting => _waiting > 0;
  int _waiting = 0;

  /// How much of a file is in memory at once as it is written or read.
  static const piece = 64 << 10;

  /// Writes [all] soon: it is asked for as the write begins (after any write under way), copied to another isolate
  /// (its strings are shared, not copied) and written from there; where it can't be sent, here. [done] is told once it is the file, and not where a
  /// newer write overtook it.
  Future<void> soon(Object? Function() all, {void Function()? done}) {
    final mine = ++_asked;
    final before = _busy;
    _waiting++;
    return _busy = () async {
      try {
        if (before != null) await before;
        if (mine != _asked) return;
        await file.parent.create(recursive: true);
        if (mine != _asked) return;
        final tmp = File('${file.path}.async.tmp');
        await tmp.writeAsString('', flush: false);
        ownerOnly(tmp.path);
        if (mine != _asked) return;
        await _writeAside(all(), tmp.path);
        // Looked at and renamed in one step of this thread, so [now] can't come between.
        if (mine != _asked) return;
        tmp.renameSync(file.path);
        done?.call();
      } catch (e) {
        stderr.writeln('${file.path} could not be written: $e');
      } finally {
        _waiting--;
      }
    }();
  }

  // Apart, so the isolate is sent [all] and nothing else of whoever asked.
  static Future<void> _writeAside(Object? all, String path) async {
    try {
      await Isolate.run(() => _write(all, path));
    } catch (_) {
      _write(all, path);
    }
  }

  /// [all] as JSON in the file at [path], which is there already, from its start; on disk before this returns.
  static void _write(Object? all, String path) {
    final out = File(path).openSync(mode: FileMode.writeOnly);
    try {
      JsonUtf8Encoder(null, null, piece).startChunkedConversion(_ToFile(out))
        ..add(all)
        ..close();
      out.flushSync();
    } finally {
      out.closeSync();
    }
  }

  /// The JSON in [file], read a piece at a time. Throws where it isn't there or isn't JSON whole.
  static Object? read(File file) {
    Object? all;
    final words = const Utf8Decoder().fuse(const JsonDecoder()).startChunkedConversion(ChunkedConversionSink.withCallback((l) => all = l.single));
    final from = file.openSync();
    try {
      for (var b = from.readSync(piece); b.isNotEmpty; b = from.readSync(piece)) {
        words.add(b);
      }
    } finally {
      from.closeSync();
    }
    words.close();
    return all;
  }

  /// Writes [all] before this returns; whether it did.
  bool now(Object? all) {
    _asked++;
    try {
      _ownerOnly(file, (tmp) => _write(all, tmp));
      return true;
    } catch (e) {
      stderr.writeln('${file.path} could not be written: $e');
      return false;
    }
  }

  /// [text] as [file], by way of a file beside it that only the relay's own user can read.
  static void writeOwnerOnly(File file, String text) => _ownerOnly(file, (tmp) => File(tmp).writeAsStringSync(text));

  static void _ownerOnly(File file, void Function(String tmp) write) {
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp');
    tmp.writeAsStringSync('');
    ownerOnly(tmp.path);
    write(tmp.path);
    tmp.renameSync(file.path);
  }

  /// Makes [path] its owner's alone (mode 600) where files have modes; said once where it can't be.
  static void ownerOnly(String path) {
    if (Platform.isWindows) return;
    if (!Federation.onlyOwner(path) && !_warned) {
      _warned = true;
      stderr.writeln('relay: WARNING: $path could not be made readable by this user alone (mode 600), and is written anyway. Set the data folder\'s files to mode 600 yourself.');
    }
  }

  static bool _warned = false;
}

/// The pieces of a file being written, put in it as they come.
class _ToFile implements Sink<List<int>> {
  _ToFile(this.out);

  final RandomAccessFile out;

  @override
  void add(List<int> data) => out.writeFromSync(data);

  @override
  void close() {}
}

/// The secret a verified phone number's hash is kept under (audit of 2026-12-11, L23; Matt: "Re-key with a secret").
/// A number's hash is `SHA-256("ghost-handle v1|phone|+1…")`, and there are only so many numbers: whoever read
/// handles.json had every verified number in minutes, beside its username. What the files keep now is that hash put
/// through a keyed permutation made of HMAC-SHA256 under 32 random bytes kept apart, in `phone-key` in the data folder,
/// owner-only: without that file the kept value says nothing, with it [open] gives the hash back.
///
/// It has to come back: the app drops its own number unless `hello` hands it the very hash it works out itself
/// (lib/me/me.dart in the app, "the server is the word on what is linked"), and invites are asked for by that hash. A
/// bare HMAC can't be turned back, so this is four Feistel rounds over the hash's two halves, each round an
/// HMAC-SHA256 of the other half: a hash goes in, 64 hex digits come out, the same every time (so a kept value can
/// still be a key in a file), and nothing but the secret undoes it.
///
/// On the wire and in memory every hash is as it always was. Only what is written is kept this way, by [seal] as a
/// file is written and [open] as it is read.
class PhoneKey {
  PhoneKey._(this._secret);

  final List<int> _secret;

  static final Map<String, PhoneKey?> _known = {};

  static File _fileIn(Directory dir) => File('${dir.path}/phone-key');

  /// Whether [dir] has the secret's file.
  static bool isIn(Directory dir) => _fileIn(dir).existsSync();

  /// Whether the keeper has asked for the files to be written plain again, as the builds before this wrote them: an
  /// empty file `phone-key.off` in [dir]. What is kept under the key is still read with it, and written plain at
  /// once; a build from before can then be put back with nothing lost. Take the file away to keep them under the key
  /// again.
  static bool off(Directory dir) => File('${dir.path}/phone-key.off').existsSync();

  /// The secret kept in [dir]: read, or with [make] made there the first time (and never where [make] is false: a
  /// file kept under a secret that is gone must not be given another, which would open nothing). Null where there is
  /// none, or it can't be read.
  static PhoneKey? of(Directory dir, {bool make = false, Random? random}) {
    final had = _known[dir.path];
    if (had != null) return had;
    final f = _fileIn(dir);
    try {
      if (f.existsSync()) {
        final hex = f.readAsStringSync().trim();
        if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
          stderr.writeln('relay: ${f.path} is not a phone key (64 hex digits). Verified numbers kept under it cannot be read until it is put right.');
          return null;
        }
        return _known[dir.path] = PhoneKey._([for (var i = 0; i < 64; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);
      }
      if (!make) return null;
      final r = random ?? Random.secure();
      final secret = [for (var i = 0; i < 32; i++) r.nextInt(256)];
      dir.createSync(recursive: true);
      f.writeAsStringSync('');
      KeptWhole.ownerOnly(f.path);
      f.writeAsStringSync('${hexOf(secret)}\n', flush: true);
      return _known[dir.path] = PhoneKey._(secret);
    } catch (e) {
      stderr.writeln('relay: ${f.path} could not be read or made ($e).');
      return null;
    }
  }

  /// Forgets what was read (a test that takes the file away).
  static void forgetForTest() => _known.clear();

  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');

  List<int> _round(int n, List<int> half) => _hmac(_secret, [...utf8.encode('ghost-phone-key v1|$n|'), ...half]).sublist(0, 16);

  static List<int> _hmac(List<int> key, List<int> message) {
    final k = [...key, ...List.filled(64 - key.length, 0)];
    final inner = sha256([for (final b in k) b ^ 0x36, ...message]);
    return sha256([for (final b in k) b ^ 0x5c, ...inner]);
  }

  static List<int> _xor(List<int> a, List<int> b) => [for (var i = 0; i < a.length; i++) a[i] ^ b[i]];
  static List<int> _bytes(String hex) => [for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];

  /// [hash] (64 hex digits) as it is kept; anything else is given back as it is.
  ///
  /// With [cache] it is remembered (the small files, written many times): the longest remembered goes as one more
  /// comes past [remembered], one at a time. handles.json remembers its own, as many as it holds.
  String seal(String hash, {bool cache = true}) {
    if (!_hex64.hasMatch(hash)) return hash;
    if (!cache) return _seal(hash);
    final had = _sealed[hash];
    if (had != null) return had;
    if (_sealed.length >= remembered) _sealed.remove(_sealed.keys.first);
    return _sealed[hash] = _seal(hash);
  }

  static const remembered = 200000;

  // What each hash is kept as, worked out once (each is eight SHA-256s), in the order first asked for.
  final Map<String, String> _sealed = {};

  /// How long a file as it was before the key (`<file>.before-phone-key`) is kept: it holds the bare hashes the key
  /// is there to hide. After that the way back is `phone-key.off` alone ([off]), which loses nothing.
  static const copiesKept = Duration(days: 14);

  /// A copy of [file] as it was, beside it, owner-only, where there is none: dated now, whatever the file's own date.
  static void setAside(File file) {
    final before = File('${file.path}.before-phone-key');
    if (before.existsSync()) return;
    file.copySync(before.path);
    KeptWhole.ownerOnly(before.path);
    before.setLastModifiedSync(DateTime.now());
  }

  /// Deletes the copies in [dir] made more than [copiesKept] before [now], each said on stderr; how many went.
  static int forgetOldCopies(Directory dir, DateTime now) {
    var gone = 0;
    try {
      for (final f in dir.listSync(followLinks: false)) {
        if (f is! File || !f.path.endsWith('.before-phone-key')) continue;
        if (now.difference(f.lastModifiedSync()) < copiesKept) continue;
        f.deleteSync();
        gone++;
        stderr.writeln('relay: ${f.path} (the file as it was before the phone key, with bare hashes in it) is ${copiesKept.inDays} days old and deleted; phone-key.off is the way back from now.');
      }
    } catch (_) {}
    return gone;
  }

  String _seal(String hash) {
    final b = _bytes(hash);
    var l = b.sublist(0, 16), r = b.sublist(16);
    for (var n = 0; n < 4; n++) {
      final next = _xor(l, _round(n, r));
      l = r;
      r = next;
    }
    return hexOf([...l, ...r]);
  }

  /// The hash [kept] was made from.
  String open(String kept) {
    if (!_hex64.hasMatch(kept)) return kept;
    final b = _bytes(kept);
    var l = b.sublist(0, 16), r = b.sublist(16);
    for (var n = 3; n >= 0; n--) {
      final before = _xor(r, _round(n, l));
      r = l;
      l = before;
    }
    return hexOf([...l, ...r]);
  }

  /// `phone|<hash>` (handles.dart's whoOf) with its hash kept ([seal]) or given back ([open]); anything else as it is.
  String sealWho(String who) => who.startsWith('phone|') ? 'phone|${seal(who.substring(6))}' : who;
  String openWho(String who) => who.startsWith('phone|') ? 'phone|${open(who.substring(6))}' : who;
}

/// A file whose phone hashes are kept under the data folder's [PhoneKey] (invites.json, invite_rewards.json,
/// referrals.json; audit of 2026-12-11, L23): `pk: 1` in it says they are. One written before is read plain, a copy
/// set aside as `<file>.before-phone-key` (owner-only) for going back, and written under the key from then on. One
/// kept under a key that is gone is said loudly and left exactly as it is: read as it stands (its hashes match
/// nothing) and never written over, and no other key is made.
class PhoneKept {
  PhoneKept(this.dir, this.file);

  final Directory dir;
  final File file;

  /// The file is kept under a key that isn't there.
  bool lost = false;

  /// What was read is not kept as it should be now (plain, and to go under the key; or under it, and to go plain):
  /// whoever read it writes it again.
  bool rewrite = false;

  /// What to read [all] (the file, decoded) with: each kept hash through it gives the hash itself.
  PhoneKey? reading(Map all) {
    if (all['pk'] == 1) {
      final pk = PhoneKey.of(dir);
      if (pk == null) {
        lost = true;
        stderr.writeln('relay: WARNING: ${file.path} keeps its phone numbers\' hashes under the phone key, and ${dir.path}/phone-key is not there or cannot be read. '
            'The file is left as it is and nothing in it is used until that key is put back; to go back to before the key, put ${file.path}.before-phone-key in its place.');
      }
      rewrite = pk != null && PhoneKey.off(dir);
      return pk;
    }
    if (!PhoneKey.off(dir) && PhoneKey.of(dir, make: true) != null) {
      rewrite = true;
      try {
        PhoneKey.setAside(file);
      } catch (_) {}
    }
    return null;
  }

  /// What to write with, or null where the hashes go plain (no key can be made). Ask [lost] first: a lost file is not
  /// written at all.
  PhoneKey? writing() => lost || PhoneKey.off(dir) ? null : PhoneKey.of(dir, make: true);
}
