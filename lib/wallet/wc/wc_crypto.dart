/// The sealing WalletConnect's messages travel in, and the token its relay is signed in to with (WalletConnect 2.0:
/// specs.walletconnect.com, "Crypto envelopes", "Relay client auth", "Pairing URI"). Nothing here speaks to anyone.
///
/// - **A topic** is where the relay takes and gives messages: the SHA-256 of a 32-byte key, in hex. Whoever holds the
///   key can read and write there, and the relay, which knows only the topic, can do neither.
/// - **An envelope** is a message sealed with a topic's key (ChaCha20-Poly1305): one byte saying which kind, twelve of
///   nonce, the sealed words and their tag, all in base64. Kind 0 is sealed with the topic's own key. Kind 1 carries
///   its sender's public key, for a reader who has no shared key yet; this side only ever reads one.
/// - **The pairing** is a key made here and handed to the wallet in a `wc:` address (a QR code or a link). Over its
///   topic the app proposes a session with a fresh X25519 public key; the wallet answers with its own; the two derive
///   the session's key (HKDF-SHA256 of the shared secret) and everything after goes on that key's topic.
/// - **The relay's token** is a JWT signed with an Ed25519 key of this install's own (`did:key`), saying only "this
///   client, for this relay, until then". It names no person and no wallet.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:pointycastle/export.dart' show AEADParameters, ChaCha20Poly1305, ChaCha7539Engine, HKDFKeyDerivator, HkdfParameters, KeyParameter, Poly1305, SHA256Digest;

import 'curve25519.dart';

/// Something sealed that could not be opened, or was not an envelope at all.
class WcSealError implements Exception {
  const WcSealError(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract final class WcCrypto {
  static final Random _random = Random.secure();

  /// [n] bytes nobody can guess.
  static Uint8List randomBytes(int n, [Random? random]) {
    final r = random ?? _random;
    return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
  }

  static String hex(List<int> bytes) {
    final out = StringBuffer();
    for (final b in bytes) {
      out.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return out.toString();
  }

  static final _hex = RegExp(r'^(?:[0-9a-fA-F]{2})*$');

  /// The bytes [text] is in hex; throws a [FormatException] where it is not hex.
  static Uint8List unhex(String text) {
    if (!_hex.hasMatch(text)) throw const FormatException('not hex');
    return Uint8List.fromList([for (var i = 0; i < text.length; i += 2) int.parse(text.substring(i, i + 2), radix: 16)]);
  }

  /// The topic of the 32-byte key [symKey]: its SHA-256, in hex.
  static String topicOf(List<int> symKey) => hex(sha256.convert(symKey).bytes);

  /// The key two sides share: X25519 of one's private key and the other's public key, put through HKDF-SHA256 (no
  /// salt, no info) for 32 bytes.
  static Uint8List deriveSymKey(List<int> privateKey, List<int> peerPublicKey) {
    final shared = X25519.multiply(privateKey, peerPublicKey);
    final hkdf = HKDFKeyDerivator(SHA256Digest())..init(HkdfParameters(shared, 32));
    final out = Uint8List(32);
    hkdf.deriveKey(null, 0, out, 0);
    return out;
  }

  static Uint8List _chacha(bool seal, List<int> key, List<int> nonce, List<int> input) {
    final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())..init(seal, AEADParameters(KeyParameter(Uint8List.fromList(key)), 128, Uint8List.fromList(nonce), Uint8List(0)));
    final data = Uint8List.fromList(input);
    final out = Uint8List(cipher.getOutputSize(data.length));
    var n = cipher.processBytes(data, 0, data.length, out, 0);
    n += cipher.doFinal(out, n);
    return n == out.length ? out : Uint8List.sublistView(out, 0, n);
  }

  /// [words] sealed with [symKey] as a kind-0 envelope, in base64. [nonce] is twelve fresh bytes; a test gives its own.
  static String seal(List<int> symKey, String words, {List<int>? nonce}) {
    final iv = nonce ?? randomBytes(12);
    if (symKey.length != 32 || iv.length != 12) throw ArgumentError('a 32-byte key and a 12-byte nonce');
    return base64Encode([0, ...iv, ..._chacha(true, symKey, iv, utf8.encode(words))]);
  }

  /// The words in [envelope]. A kind-0 envelope is opened with [symKey]; a kind-1 envelope with the key made from
  /// [privateKey] and the public key it carries. Throws a [WcSealError] for anything else, and for one that was sealed
  /// with another key or changed on the way.
  static String open(String envelope, {List<int>? symKey, List<int>? privateKey}) {
    final Uint8List all;
    try {
      all = base64Decode(base64.normalize(envelope.trim()));
    } catch (_) {
      throw const WcSealError('not base64');
    }
    if (all.isEmpty) throw const WcSealError('empty');
    final kind = all[0];
    List<int>? key;
    var at = 1;
    if (kind == 0) {
      key = symKey;
    } else if (kind == 1) {
      if (all.length < 33 || privateKey == null) throw const WcSealError('no key for a kind-1 envelope');
      key = deriveSymKey(privateKey, all.sublist(1, 33));
      at = 33;
    } else {
      // Kind 2 is not sealed at all (a wallet's "link mode"); nothing here asks for it, so nothing here believes it.
      throw WcSealError('an envelope of kind $kind');
    }
    if (key == null || key.length != 32) throw const WcSealError('no key');
    if (all.length < at + 12 + 16) throw const WcSealError('too short');
    try {
      return utf8.decode(_chacha(false, key, all.sublist(at, at + 12), all.sublist(at + 12)));
    } catch (_) {
      throw const WcSealError('could not be opened');
    }
  }

  static const _alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  /// [bytes] in Bitcoin's base 58, as a `did:key` writes a key.
  static String base58(List<int> bytes) {
    var n = BigInt.zero;
    for (final b in bytes) {
      n = (n << 8) | BigInt.from(b);
    }
    final out = <String>[];
    final radix = BigInt.from(58);
    while (n > BigInt.zero) {
      out.add(_alphabet[(n % radix).toInt()]);
      n = n ~/ radix;
    }
    for (final b in bytes) {
      if (b != 0) break;
      out.add('1');
    }
    return out.reversed.join();
  }

  static String _b64url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  /// The `did:key` of the Ed25519 public key [publicKey]: the multicodec's mark for such a key (0xed 0x01), then the
  /// key, in base 58 after a "z".
  static String didKey(List<int> publicKey) => 'did:key:z${base58([0xed, 0x01, ...publicKey])}';

  /// The token the relay at [relay] is signed in to with: who this client is ([seed]'s key, as a `did:key`), a name for
  /// this one connection ([nonce], 32 bytes), and from when until when. It is dated a minute back, for a clock that
  /// runs a little ahead of the relay's, and holds for a day.
  static String relayToken({required List<int> seed, required String relay, required DateTime now, List<int>? nonce}) {
    final iat = now.millisecondsSinceEpoch ~/ 1000 - 60;
    final head = _b64url(utf8.encode(jsonEncode({'alg': 'EdDSA', 'typ': 'JWT'})));
    final body = _b64url(utf8.encode(jsonEncode({'iss': didKey(Ed25519.publicKey(seed)), 'sub': hex(nonce ?? randomBytes(32)), 'aud': relay, 'iat': iat, 'exp': iat + 86400})));
    final signed = '$head.$body';
    return '$signed.${_b64url(Ed25519.sign(seed, utf8.encode(signed)))}';
  }
}

/// A pairing the app offers a wallet: its key, the topic of that key, and when the offer ends.
class WcPairingOffer {
  WcPairingOffer({required this.symKey, required this.expiry}) : topic = WcCrypto.topicOf(symKey);

  /// A fresh one, good for five minutes from [now].
  factory WcPairingOffer.fresh(DateTime now, [Random? random]) => WcPairingOffer(symKey: WcCrypto.randomBytes(32, random), expiry: now.millisecondsSinceEpoch ~/ 1000 + 300);

  final Uint8List symKey;
  final String topic;

  /// When it ends, in seconds since 1970.
  final int expiry;

  /// The address a wallet is shown, as a QR code or a link: the topic, the protocol's version, and how to reach and
  /// read it. Whoever has this can answer the proposal, so it is shown to the person and to nobody else.
  String get uri => 'wc:$topic@2?expiryTimestamp=$expiry&relay-protocol=irn&symKey=${WcCrypto.hex(symKey)}';
}
