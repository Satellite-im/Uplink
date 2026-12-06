import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha512;

import '../app_state.dart';
import '../net/crypto.dart';

/// Safety numbers for friends by username (docs/COMPROMISE_RECOVERY.md, stage 0; Matt, 2026-12-05: "Safety numbers
/// for friends by username are built now", and 2026-12-06: "Start, safety numbers first"). Sixty digits made from both
/// identity keys, as Signal's are: two people who see the same sixty digits, each on their own phone, hold each
/// other's real keys, so nobody (the relay, someone who swapped a key on the way) is sitting in the middle. Compared in
/// person, on a call they trust, or by scanning the other's code. Friends by number have their own thirty digits, over
/// the phones' SMS keys (android/.../E2e.kt, lib/ui/encryption.dart).
///
/// Each side's half is thirty digits from its own key and id, by [iterations] rounds of SHA-512 (so finding another key
/// with the same half costs that many hashes a guess); the two halves are put in order, so both phones show the same
/// sixty.
class SafetyNumber {
  SafetyNumber._();

  /// Rounds of SHA-512 for each half, as Signal's.
  static const iterations = 5200;

  static final _version = utf8.encode('ghost safety v1');

  /// The thirty digits of one side: from its identity key ([key], the compressed P-256 key in base64 as friends' keys
  /// are kept, or in hex) and its id. Both spellings of one key make the same digits.
  static String half({required String id, required String key}) {
    final k = keyBytes(key);
    if (k == null) throw ArgumentError('not an identity key');
    final idBytes = utf8.encode(id);
    var h = sha512.convert([..._version, ...k, ...idBytes]).bytes;
    for (var i = 1; i < iterations; i++) {
      h = sha512.convert([...h, ...k]).bytes;
    }
    final out = StringBuffer();
    // Six numbers of five digits, each from five bytes (under 2^40: exact in a browser too).
    for (var c = 0; c < 6; c++) {
      var n = 0;
      for (var b = 0; b < 5; b++) {
        n = n * 256 + h[c * 5 + b];
      }
      out.write((n % 100000).toString().padLeft(5, '0'));
    }
    return out.toString();
  }

  static final Map<String, String> _made = {};

  /// The sixty digits two people share: both halves, the lower first, so both sides make the same. Null where either
  /// key isn't one.
  static String? of({required String myId, required String myKey, required String theirId, required String theirKey}) {
    if (keyBytes(myKey) == null || keyBytes(theirKey) == null) return null;
    String side(String id, String key) => _made['$id:${NetCrypto.hex(keyBytes(key)!)}'] ??= half(id: id, key: key);
    final a = side(myId, myKey), b = side(theirId, theirKey);
    return a.compareTo(b) <= 0 ? '$a$b' : '$b$a';
  }

  /// [key]'s 33 bytes, a compressed P-256 key written in base64 (Buddy.key, Buddies.me) or hex; null where it is
  /// neither.
  static Uint8List? keyBytes(String key) {
    if (RegExp(r'^0[23][0-9a-fA-F]{64}$').hasMatch(key)) return NetCrypto.unhex(key.toLowerCase());
    try {
      final b = base64Decode(key);
      return b.length == 33 && (b[0] == 2 || b[0] == 3) ? b : null;
    } catch (_) {
      return null;
    }
  }

  /// [digits] in twelve groups of five, as they are read aloud.
  static List<String> groups(String digits) => [for (var i = 0; i + 5 <= digits.length; i += 5) digits.substring(i, i + 5)];

  /// What the QR code carries: the sixty digits after a name of its own. Scanning the other phone's code compares it.
  static String code(String digits) => '$codePrefix$digits';
  static const codePrefix = 'uplink-safety:1:';

  /// What a scanned code says: same (the two match), other (a safety number, not this one), or not one at all.
  static SafetyScan compare(String scanned, String digits) {
    final s = scanned.trim();
    if (!s.startsWith(codePrefix)) return SafetyScan.notOne;
    return s.substring(codePrefix.length) == digits ? SafetyScan.same : SafetyScan.other;
  }

  // --- marked as compared -----------------------------------------------------------------------------------------

  /// Where friends marked as compared are kept on this device: their id and the key that was compared. A friend whose
  /// key is no longer that key (they started over, or someone else's key was put in its place) is no longer marked.
  static const keptName = 'safety_verified';

  static Map<String, String> _verified(AppState app) {
    try {
      final j = jsonDecode(app.choice(keptName, '{}'));
      return {for (final e in (j as Map).entries) if (e.value is String) '${e.key}': e.value as String};
    } catch (_) {
      return {};
    }
  }

  /// Whether the friend with [id] was marked as compared under [key], the key held for them now.
  static bool verified(AppState app, {required String id, required String key}) => _verified(app)[id] == key;

  /// Marks the friend with [id] as compared under [key], or not.
  static void setVerified(AppState app, {required String id, required String key, required bool on}) {
    final all = _verified(app);
    if (on) {
      all[id] = key;
    } else {
      all.remove(id);
    }
    app.set(keptName, jsonEncode(all));
  }

  /// For a test: what was made is made again.
  static void forget() => _made.clear();

  /// The bytes hashed first, for a test.
  static Uint8List get versionBytes => Uint8List.fromList(_version);
}

/// What scanning the other phone's code found.
enum SafetyScan { same, other, notOne }
