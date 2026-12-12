import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../net/crypto.dart';
import '../wallet/chains.dart' show EthAddress;

/// A person's signed word that a wallet is theirs, told to their friends in what only those friends can open, so
/// Stardust sent to them goes to the wallet they named and not to one the relay made up (Matt, 2026-12-11, "Friend's
/// key vouches", after the contracts' audit, L7: until then the relay's word was all the sender's app had).
///
/// Signed by the account's key (P-256, as everything the account signs) over [signedBytes]: `ghost-wallet v1`, a
/// newline, then the account's name, the chain's id, the wallet's address in lower case, and the time in milliseconds,
/// each on a line of its own. The newest of one person's words stands; an older one sent again changes nothing.
///
/// An account gives its word only for this device's own wallet, whose key it holds, and only once that wallet is the one
/// linked ([StardustV2]): never for an address the relay says, which is what it guards against. Nor does the relay
/// saying another is linked take it back.
@immutable
class WalletWord {
  const WalletWord({required this.chain, required this.address, required this.t, required this.sig});
  final int chain;

  /// Checksummed.
  final String address;

  /// When, in milliseconds since 1970, by its giver's clock.
  final int t;
  final Uint8List sig;

  static const words = 'ghost-wallet v1\n';

  /// How far ahead of this device's clock a time may be and still be believed.
  static const ahead = Duration(days: 1);

  static Uint8List signedBytes({required String by, required int chain, required String address, required int t}) =>
      Uint8List.fromList(utf8.encode('$words$by\n$chain\n${address.toLowerCase()}\n$t'));

  static Future<WalletWord> make({required String by, required int chain, required String address, required int t, required Future<Uint8List> Function(List<int> message) sign}) async =>
      WalletWord(chain: chain, address: EthAddress.checksummed(address), t: t, sig: await sign(signedBytes(by: by, chain: chain, address: address, t: t)));

  /// Whether this is the word of the holder of [byKey] (base64, as friends' keys are kept), whose account is [by].
  bool checks({required String by, required String byKey}) {
    try {
      final key = base64Decode(byKey);
      return NetCrypto.idOf(key) == by && NetCrypto.verifyOnce(key, signedBytes(by: by, chain: chain, address: address, t: t), sig);
    } catch (_) {
      return false;
    }
  }

  Map<String, Object> toJson() => {'c': chain, 'a': address, 't': t, 's': base64Encode(sig)};

  /// One read back from [j]; null where it isn't the shape of one (its signature is checked apart: [checks]).
  static WalletWord? fromJson(Object? j) {
    if (j is! Map) return null;
    final c = j['c'], a = j['a'], t = j['t'], s = j['s'];
    if (c is! int || a is! String || t is! int || t <= 0 || s is! String || s.length > 100) return null;
    final address = EthAddress.tidy(a);
    if (address == null) return null;
    try {
      final sig = base64Decode(s);
      return sig.length == 64 ? WalletWord(chain: c, address: address, t: t, sig: sig) : null;
    } catch (_) {
      return null;
    }
  }
}
