import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/wallet/wc/curve25519.dart';
import 'package:ghost_messaging/wallet/wc/wc_crypto.dart';

/// The Wallet plugin's own X25519 and Ed25519 (lib/wallet/wc/curve25519.dart), held to the RFCs' test vectors, and the
/// sealing and the relay's token made with them (lib/wallet/wc/wc_crypto.dart).
void main() {
  List<int> h(String hex) => WcCrypto.unhex(hex);
  String x(List<int> bytes) => WcCrypto.hex(bytes);

  group('X25519, by RFC 7748', () {
    test('section 5.2: a scalar on a point', () {
      expect(
        x(X25519.multiply(h('a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4'), h('e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c'))),
        'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552',
      );
      expect(
        x(X25519.multiply(h('4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d'), h('e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493'))),
        '95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957',
      );
    });

    test('section 6.1: two people arrive at one secret', () {
      final alice = h('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a');
      final bob = h('5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb');
      final alicePublic = X25519.publicKey(alice), bobPublic = X25519.publicKey(bob);
      expect(x(alicePublic), '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a');
      expect(x(bobPublic), 'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f');
      expect(x(X25519.multiply(alice, bobPublic)), '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742');
      expect(x(X25519.multiply(bob, alicePublic)), '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742');
    });
  });

  group('Ed25519, by RFC 8032 section 7.1', () {
    test('test 1: nothing signed', () {
      final seed = h('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60');
      expect(x(Ed25519.publicKey(seed)), 'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a');
      final sig = Ed25519.sign(seed, const []);
      expect(x(sig), 'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b');
      expect(Ed25519.verify(Ed25519.publicKey(seed), const [], sig), isTrue);
    });

    test('test 2: one byte signed', () {
      final seed = h('4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb');
      expect(x(Ed25519.publicKey(seed)), '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c');
      final sig = Ed25519.sign(seed, h('72'));
      expect(x(sig), '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00');
      expect(Ed25519.verify(Ed25519.publicKey(seed), h('72'), sig), isTrue);
    });

    test('test 3: two bytes signed; a changed message or signature is refused', () {
      final seed = h('c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7');
      final public = Ed25519.publicKey(seed);
      expect(x(public), 'fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025');
      final sig = Ed25519.sign(seed, h('af82'));
      expect(x(sig), '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a');
      expect(Ed25519.verify(public, h('af82'), sig), isTrue);
      expect(Ed25519.verify(public, h('af83'), sig), isFalse);
      expect(Ed25519.verify(public, h('af82'), [...sig.sublist(0, 63), sig[63] ^ 1]), isFalse);
      expect(Ed25519.verify(public, h('af82'), sig.sublist(0, 40)), isFalse);
    });
  });

  group('the sealing', () {
    final key = h('1c9d7c9f6a3e4b5d8f0a1b2c3d4e5f60718293a4b5c6d7e8f9a0b1c2d3e4f506');

    test('a topic is the SHA-256 of its key, in hex', () {
      expect(WcCrypto.topicOf(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });

    test('ChaCha20-Poly1305 is the RFC\'s: RFC 8439 section 2.8.2, without its extra data', () {
      // The RFC's key, nonce and words; sealed here with no associated data, as WalletConnect seals, so only the
      // sealed words are the RFC's own (the tag covers the associated data, and so differs).
      final k = h('808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f');
      final nonce = h('070000004041424344454647');
      const words = 'Ladies and Gentlemen of the class of \'99: If I could offer you only one tip for the future, sunscreen would be it.';
      final sealed = base64Decode(WcCrypto.seal(k, words, nonce: nonce));
      expect(sealed[0], 0);
      expect(x(sealed.sublist(1, 13)), '070000004041424344454647');
      expect(x(sealed.sublist(13, 13 + 16)), 'd31a8d34648e60db7b86afbc53ef7ec2');
      expect(sealed.length, 1 + 12 + words.length + 16);
      expect(WcCrypto.open(base64Encode(sealed), symKey: k), words);
    });

    test('what is sealed opens with its key, and with no other', () {
      final sealed = WcCrypto.seal(key, '{"id":1,"jsonrpc":"2.0","result":true}');
      expect(WcCrypto.open(sealed, symKey: key), '{"id":1,"jsonrpc":"2.0","result":true}');
      expect(() => WcCrypto.open(sealed, symKey: [...key.sublist(0, 31), key[31] ^ 1]), throwsA(isA<WcSealError>()));
      final bytes = base64Decode(sealed);
      bytes[20] ^= 1;
      expect(() => WcCrypto.open(base64Encode(bytes), symKey: key), throwsA(isA<WcSealError>()));
      expect(() => WcCrypto.open('not an envelope', symKey: key), throwsA(isA<WcSealError>()));
      expect(() => WcCrypto.open(base64Encode([2, 1, 2, 3]), symKey: key), throwsA(isA<WcSealError>()));
    });

    test('two sides derive one key, and a kind-1 envelope is opened with its sender\'s public key', () {
      final a = WcCrypto.randomBytes(32), b = WcCrypto.randomBytes(32);
      final ab = WcCrypto.deriveSymKey(a, X25519.publicKey(b)), ba = WcCrypto.deriveSymKey(b, X25519.publicKey(a));
      expect(x(ab), x(ba));
      expect(ab.length, 32);
      // As a wallet would seal to someone it shares no key with yet: its public key rides in the envelope.
      final zero = base64Decode(WcCrypto.seal(ba, 'hello'));
      final one = base64Encode([1, ...X25519.publicKey(b), ...zero.sublist(1)]);
      expect(WcCrypto.open(one, privateKey: a), 'hello');
      expect(() => WcCrypto.open(one, symKey: ab), throwsA(isA<WcSealError>()));
    });

    test('HKDF is RFC 5869\'s: test case 3 (no salt, no info) holds for the derivation used here', () {
      // deriveSymKey is X25519 then HKDF-SHA256 with no salt and no info. With RFC 7748's two keys the shared secret
      // is known, so the key is that secret through HKDF: worked out here with HMAC by hand.
      final alice = h('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a');
      final bobPublic = h('de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f');
      expect(x(WcCrypto.deriveSymKey(alice, bobPublic)), x(_hkdf(h('4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742'))));
    });
  });

  group('the relay\'s token', () {
    test('a did:key is the multicodec mark and the key in base 58', () {
      // The did:key specification's own Ed25519 example, read back with a base 58 of the test's own: the mark for an
      // Ed25519 key (0xed 0x01), then 32 bytes of key, and the same words when written again.
      const example = 'z6MkiTBz1ymuepAQ4HEHYSF1H8quG5GLVVQR3djdX3mDooWp';
      final bytes = _unbase58(example.substring(1));
      expect(bytes.length, 34);
      expect(bytes.sublist(0, 2), [0xed, 0x01]);
      expect(WcCrypto.didKey(bytes.sublist(2)), 'did:key:$example');
      expect(WcCrypto.didKey(Ed25519.publicKey(h('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60'))), startsWith('did:key:z6Mk'));
      expect(WcCrypto.base58([0, 0, 1]), '112');
      expect(WcCrypto.base58(utf8.encode('Hello World!')), '2NEpo7TZRRrLZSi2U');
    });

    test('it says who, to whom and until when, and is signed by the client\'s key', () {
      final seed = h('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60');
      final at = DateTime.fromMillisecondsSinceEpoch(1764000000000);
      final token = WcCrypto.relayToken(seed: seed, relay: 'wss://relay.walletconnect.org', now: at, nonce: List.filled(32, 7));
      final parts = token.split('.');
      expect(parts.length, 3);
      expect(token.contains('='), isFalse);
      Map<String, Object?> part(String p) => jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(p)))) as Map<String, Object?>;
      expect(part(parts[0]), {'alg': 'EdDSA', 'typ': 'JWT'});
      final body = part(parts[1]);
      expect(body['iss'], WcCrypto.didKey(Ed25519.publicKey(seed)));
      expect(body['sub'], '07' * 32);
      expect(body['aud'], 'wss://relay.walletconnect.org');
      expect(body['iat'], 1764000000 - 60);
      expect(body['exp'], 1764000000 - 60 + 86400);
      expect(Ed25519.verify(Ed25519.publicKey(seed), utf8.encode('${parts[0]}.${parts[1]}'), base64Url.decode(base64Url.normalize(parts[2]))), isTrue);
    });
  });

  test('a pairing\'s address carries its topic, its key and when it ends', () {
    final offer = WcPairingOffer(symKey: WcCrypto.unhex('1c9d7c9f6a3e4b5d8f0a1b2c3d4e5f60718293a4b5c6d7e8f9a0b1c2d3e4f506'), expiry: 1764000300);
    final uri = Uri.parse(offer.uri);
    expect(uri.scheme, 'wc');
    expect(uri.path, '${offer.topic}@2');
    expect(offer.topic, WcCrypto.topicOf(offer.symKey));
    expect(uri.queryParameters, {'expiryTimestamp': '1764000300', 'relay-protocol': 'irn', 'symKey': '1c9d7c9f6a3e4b5d8f0a1b2c3d4e5f60718293a4b5c6d7e8f9a0b1c2d3e4f506'});
    final fresh = WcPairingOffer.fresh(DateTime.fromMillisecondsSinceEpoch(1764000000000));
    expect(fresh.expiry, 1764000300);
    expect(fresh.symKey.length, 32);
  });
}

/// HKDF-SHA256 of [ikm] with no salt and no info, for 32 bytes, by RFC 5869's own steps.
List<int> _hkdf(List<int> ikm) {
  final prk = _hmac(List.filled(32, 0), ikm);
  return _hmac(prk, [1]);
}

List<int> _hmac(List<int> key, List<int> message) {
  // HMAC-SHA256 by RFC 2104, with dart:convert and package:crypto's SHA-256 alone.
  final block = List<int>.filled(64, 0)..setRange(0, key.length, key);
  final inner = _sha256([for (final b in block) b ^ 0x36, ...message]);
  return _sha256([for (final b in block) b ^ 0x5c, ...inner]);
}

List<int> _sha256(List<int> bytes) => WcCrypto.unhex(WcCrypto.topicOf(bytes));

/// Bitcoin's base 58, read back: the test's own, apart from the one it checks.
List<int> _unbase58(String text) {
  const alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
  var n = BigInt.zero;
  for (final c in text.split('')) {
    n = n * BigInt.from(58) + BigInt.from(alphabet.indexOf(c));
  }
  final out = <int>[];
  while (n > BigInt.zero) {
    out.insert(0, (n & BigInt.from(0xff)).toInt());
    n = n >> 8;
  }
  for (final c in text.split('')) {
    if (c != '1') break;
    out.insert(0, 0);
  }
  return out;
}
