// The automod's two signed pieces in a space (the SDK's automod/README.md, "On the wire"; uplink-sdk
// js/src/automod_signed.ts, byte for byte: test/automod_test.dart holds both to vectors/automod.json). Kept beside the
// roster as a space's description is ([SpaceAbout]), never in it: an older build rebuilds a roster's signed bytes from
// the fields it knows, so a new field there would have it refuse every roster.
//
// - [SpaceAutomod]: a space's rules, numbered, signed by its owner or an admin (`{t: automod, a: {r, v, by, k, s}}`,
//   and `e` and `es` where the owner ever set them). In a circle the circle's own say goes instead (CircleManifest
//   `am`), so this is for spaces of no circle: a website's chat made with the SDK, a space shared by its link.
// - [AutomodApproval]: a moderator letting one held message through, signed, so anyone catching a newcomer up can pass
//   it on (`{t: amok, a: {m, e, by, k, h, s}}`).
//
// Both changed before any release carried them, with the SDK (its audit of 2026-12-11, M6 and M7; Matt: "Yes, fix
// both"): an approval names the words it lets through (`h`), and the owner's rules start an epoch no admin's can pass.
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../net/crypto.dart';
import '../voice/roles.dart';
import 'automod.dart';

bool _signedBy(String byKey, String by, List<int> bytes, String sig) {
  try {
    final k = NetCrypto.unhex(byKey);
    return NetCrypto.idOf(k) == by && NetCrypto.verify(k, bytes, NetCrypto.unhex(sig));
  } catch (_) {
    return false;
  }
}

final _hexKey = RegExp(r'^[0-9a-f]{66}$'), _hexSig = RegExp(r'^[0-9a-f]{128}$'), _hexHash = RegExp(r'^[0-9a-f]{64}$');

/// The highest a version, an epoch or a time may be: the largest whole number every Uplink library reads exactly.
const automodNumberMost = 9007199254740991;

bool _numberIn(Object? v, int least) => v is int && v >= least && v <= automodNumberMost;

/// A space's automod rules as its owner or an admin set them. Only the owner starts an epoch, and rules of a later one
/// win whatever the versions, so no admin's version can keep the owner from setting them.
@immutable
class SpaceAutomod {
  const SpaceAutomod({required this.rules, required this.version, required this.by, required this.byKey, required this.sig, this.epoch = 0, this.epochSig});

  final AutomodRules rules;
  final int version;
  final String by;
  final String byKey;
  final String sig;

  /// 0: none yet, the rules an admin set before the owner ever did.
  final int epoch;

  /// The owner's signature over the epoch (128 hex), where [epoch] is above 0.
  final String? epochSig;

  /// `ghost-hangout automod|` and `{c, r, v, by, k}`, then `e` and `es` where there is an epoch: naming the space's
  /// chat room, so rules can't be carried to another.
  static List<int> signedBytes(String room, AutomodRules rules, int version, String by, String byKey, [int epoch = 0, String? epochSig]) =>
      utf8.encode('ghost-hangout automod|${jsonEncode({'c': room, 'r': rules.toJson(), 'v': version, 'by': by, 'k': byKey, if (epoch > 0) ...{'e': epoch, 'es': epochSig}})}');

  /// What an owner (their key, hex) signs to start epoch [epoch] of the rules of the space whose chat room is [room].
  static List<int> epochMessage(String owner, String room, int epoch) => utf8.encode('ghost-hangout automod epoch|$owner|$room|$epoch');

  /// Signed as every reader reads them back ([AutomodRules.fromJson]): words trimmed, cut short, the most kept.
  static Future<SpaceAutomod> sign(String room, AutomodRules given, int version, String by, Uint8List publicKey, Future<Uint8List> Function(List<int>) sign, {int epoch = 0, String? epochSig}) async {
    final rules = AutomodRules.fromJson(given.toJson());
    final key = NetCrypto.hex(publicKey);
    final s = await sign(signedBytes(room, rules, version, by, key, epoch, epochSig));
    return SpaceAutomod(rules: rules, version: version, by: by, byKey: key, sig: NetCrypto.hex(s), epoch: epoch, epochSig: epochSig);
  }

  /// The rules to follow [before] (null: none): the owner starts a new epoch, numbered by the clock ([now], in
  /// milliseconds) so that it is later than any they began and no longer hold; an admin goes on in the one held. Null
  /// where an admin can't: the version held is the highest there is, and only the owner's go past it.
  static Future<SpaceAutomod?> next(String room, AutomodRules rules, SpaceAutomod? before, {required bool owner, required int now, required String by, required Uint8List publicKey, required Future<Uint8List> Function(List<int>) sign}) async {
    if (owner) {
      final held = (before?.epoch ?? 0) + 1, epoch = now > held ? now : held;
      final es = NetCrypto.hex(await sign(epochMessage(NetCrypto.hex(publicKey), room, epoch)));
      return SpaceAutomod.sign(room, rules, 1, by, publicKey, sign, epoch: epoch, epochSig: es);
    }
    final version = before?.version ?? 0;
    if (version >= automodNumberMost) return null;
    return SpaceAutomod.sign(room, rules, version + 1, by, publicKey, sign, epoch: before?.epoch ?? 0, epochSig: before?.epochSig);
  }

  Map<String, Object> toJson() => {'r': rules.toJson(), 'v': version, 'by': by, 'k': byKey, 's': sig, if (epoch > 0) ...{'e': epoch, 'es': epochSig!}};

  /// From the wire; null where a field is missing or a number out of its range. Not yet checked: [trustedFor].
  static SpaceAutomod? fromJson(Object? j) {
    if (j is! Map || j['r'] is! Map || !_numberIn(j['v'], 1) || j['by'] is! String) return null;
    final k = j['k'], s = j['s'], es = j['es'];
    if (k is! String || !_hexKey.hasMatch(k) || s is! String || !_hexSig.hasMatch(s)) return null;
    // An epoch is above 0 and signed, or not there at all.
    if ((j.containsKey('e') || j.containsKey('es')) && (!_numberIn(j['e'], 1) || es is! String || !_hexSig.hasMatch(es))) return null;
    return SpaceAutomod(rules: AutomodRules.fromJson(j['r']), version: j['v'] as int, by: j['by'] as String, byKey: k, sig: s, epoch: j['e'] as int? ?? 0, epochSig: es as String?);
  }

  /// Signed by the key it names, in the space whose chat room is [room], its epoch by the owner of [roster].
  bool signedIn(String room, Roster roster) {
    if (!roster.hasOwner || !_signedBy(byKey, by, signedBytes(room, rules, version, by, byKey, epoch, epochSig), sig)) return false;
    if (epoch == 0) return epochSig == null;
    try {
      return NetCrypto.verifyOnce(NetCrypto.unhex(roster.owner), epochMessage(roster.owner, room, epoch), NetCrypto.unhex(epochSig!));
    } catch (_) {
      return false;
    }
  }

  /// Signed rightly ([signedIn]), by the space's owner or an admin ([Roster.canManage]).
  bool trustedFor(String room, Roster roster) => roster.canManage(by) && signedIn(room, roster);

  /// Whether these rules win over [than]: a later epoch, then a later version, then (two admins writing the same one
  /// at once) the signature that sorts last, on every device alike.
  bool newerThan(SpaceAutomod? than) {
    if (than == null) return true;
    if (epoch != than.epoch) return epoch > than.epoch;
    return version > than.version || (version == than.version && sig.compareTo(than.sig) > 0);
  }
}

/// What an approval holds of a message's words (what the automod read of it: automodTextOf in lib/voice/hangout.dart):
/// their SHA-256, in hex.
String automodWords(String text) => NetCrypto.hex(NetCrypto.sha256(utf8.encode(text)));

/// A moderator letting a held message through, as it stood when edited at [edited] (0: never edited), with the words
/// it had then: other words under the same id and time are not let through.
@immutable
class AutomodApproval {
  const AutomodApproval({required this.id, required this.edited, required this.by, required this.byKey, required this.words, required this.sig});

  final String id;
  final int edited;
  final String by;
  final String byKey;

  /// The SHA-256 of what the automod read of it ([automodWords]), 64 hex.
  final String words;
  final String sig;

  static List<int> signedBytes(String room, String id, int edited, String by, String byKey, String words) =>
      utf8.encode('ghost-hangout automod ok|${jsonEncode({'c': room, 'm': id, 'e': edited, 'by': by, 'k': byKey, 'h': words})}');

  /// [text]: what the automod read of the message.
  static Future<AutomodApproval> sign(String room, String id, int edited, String text, String by, Uint8List publicKey, Future<Uint8List> Function(List<int>) sign) async {
    final key = NetCrypto.hex(publicKey), words = automodWords(text);
    final s = await sign(signedBytes(room, id, edited, by, key, words));
    return AutomodApproval(id: id, edited: edited, by: by, byKey: key, words: words, sig: NetCrypto.hex(s));
  }

  Map<String, Object> toJson() => {'m': id, 'e': edited, 'by': by, 'k': byKey, 'h': words, 's': sig};

  static AutomodApproval? fromJson(Object? j) {
    if (j is! Map || j['m'] is! String || !_numberIn(j['e'], 0) || j['by'] is! String) return null;
    final id = j['m'] as String, k = j['k'], h = j['h'], s = j['s'];
    if (id.isEmpty || id.runes.length > 64 || k is! String || !_hexKey.hasMatch(k) || h is! String || !_hexHash.hasMatch(h) || s is! String || !_hexSig.hasMatch(s)) return null;
    return AutomodApproval(id: id, edited: j['e'] as int, by: j['by'] as String, byKey: k, words: h, sig: s);
  }

  /// Whether it is of a message that says [text] (what the automod reads of it) and was last edited at [edited].
  bool covers(int edited, String text) => this.edited >= edited && words == automodWords(text);

  /// Signed by the key it names, in the space whose chat room is [room]. Whether its signer may let the writer's
  /// messages through is the room's to say (HangoutRoom: the owner, a moderator above them, a circle's moderators).
  bool signedIn(String room) => _signedBy(byKey, by, signedBytes(room, id, edited, by, byKey, words), sig);
}
