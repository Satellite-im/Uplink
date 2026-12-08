import 'dart:convert';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

/// EIP-712's hashing and secp256k1's deterministic signing (RFC 6979), held to published examples: the EIP's own
/// "Mail" (eips.ethereum.org/EIPS/eip-712, its Example.js), and the RFC 6979 secp256k1 vector every wallet library
/// tests against. The Stardust bridge's vouchers are hashed and signed with these.
void main() {
  String hex(List<int> b) => Eip712.hex0x(b);

  group('EIP-712 Mail example', () {
    final domain = Eip712.domainSeparator(name: 'Ether Mail', version: '1', chainId: 1, verifyingContract: '0xCcCCccccCCCCcCCCCCCcCcCccCcCCCcCcccccccC');
    List<int> person(String name, String wallet) => keccak256([...Eip712.typeHash('Person(string name,address wallet)'), ...Eip712.stringWord(name), ...Eip712.addressWord(wallet)]);
    final mail = keccak256([
      ...Eip712.typeHash('Mail(Person from,Person to,string contents)Person(string name,address wallet)'),
      ...person('Cow', '0xCD2a3d9F938E13CD947Ec05AbC7FE734Df8DD826'),
      ...person('Bob', '0xbBbBBBBbbBBBbbbBbbBbbbbBBbBbbbbBbBbbBBbB'),
      ...Eip712.stringWord('Hello, Bob!'),
    ]);
    final digest = Eip712.digest(domain, mail);

    test('domain separator and digest', () {
      expect(hex(domain), '0xf2cee375fa42b42143804025fc449deafd50cc031ca257e0b194a650a912090f');
      expect(hex(mail), '0xc52c0ee5d84264471806290a3f2c4cecfc5490626bf912d01f240d7a274b371e');
      expect(hex(digest), '0xbe609aee343fb3c4b28e1df9e632fca64fcfaede20f02e86244efddf30957bd2');
    });

    test('signed by keccak256("cow") as the EIP signs it, and recovered to its address', () {
      final cow = keccak256(utf8.encode('cow'));
      final sig = Secp256k1.signDigest(cow, digest);
      expect(hex(sig.sublist(0, 32)), '0x4355c47d63924e8a72e509b65029052eb6c299d53a04e167c5775fd466751c9d');
      expect(hex(sig.sublist(32, 64)), '0x07299936d304c153f6443dfa05f40ff007d72911b6f72307f996231605b91562');
      expect(sig[64], 28);
      expect(Secp256k1.signerOfDigest(digest, sig), '0xcd2a3d9f938e13cd947ec05abc7fe734df8dd826');
      expect(Secp256k1.addressOfScalar(cow), '0xcd2a3d9f938e13cd947ec05abc7fe734df8dd826');
    });
  });

  group('secp256k1, RFC 6979', () {
    test('the key 1 signing sha256("Satoshi Nakamoto")', () {
      final one = List<int>.generate(32, (i) => i == 31 ? 1 : 0);
      final digest = sha256(utf8.encode('Satoshi Nakamoto'));
      final sig = Secp256k1.signDigest(one, digest);
      expect(hex(sig.sublist(0, 32)), '0x934b1ea10a4b3c1757e2b0c017d0b6143ce3c9a7e6a4a49860d7a6ab210ee3d8');
      expect(hex(sig.sublist(32, 64)), '0x2442ce9d2b916064108014783e923ec36b49743e2ffa1c4496f01a512aafd9e5');
      expect(Secp256k1.signerOfDigest(digest, sig), Secp256k1.addressOfScalar(one));
      expect(Secp256k1.addressOfScalar(one), '0x7e5f4552091a69125d5dfcb7b8c2659029395bdf');
    });

    test('the same key and digest always sign the same; another digest differently', () {
      final key = keccak256(utf8.encode('a key'));
      final a = keccak256(utf8.encode('a')), b = keccak256(utf8.encode('b'));
      expect(Secp256k1.signDigest(key, a), Secp256k1.signDigest(key, a));
      expect(Secp256k1.signDigest(key, a), isNot(Secp256k1.signDigest(key, b)));
    });

    test('a signature is refused when its s is high, its v is not 27/28 or 0/1, or the digest changed', () {
      final key = keccak256(utf8.encode('a key'));
      final d = keccak256(utf8.encode('words'));
      final sig = Secp256k1.signDigest(key, d);
      final me = Secp256k1.addressOfScalar(key);
      expect(Secp256k1.signerOfDigest(d, sig), me);
      expect(Secp256k1.signerOfDigest(d, [...sig.sublist(0, 64), sig[64] - 27]), me);
      // The same signature with s turned high (n - s) and v flipped: valid to the curve, refused as Ethereum refuses it.
      final s = sig.sublist(32, 64).fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x));
      final high = Eip712.uintWord(Secp256k1.n - s);
      expect(Secp256k1.signerOfDigest(d, [...sig.sublist(0, 32), ...high, sig[64] ^ 1]), isNull);
      expect(Secp256k1.signerOfDigest(d, [...sig.sublist(0, 64), 29]), isNull);
      expect(Secp256k1.signerOfDigest(keccak256(utf8.encode('other words')), sig), isNot(me));
      expect(Secp256k1.signerOfDigest(d, sig.sublist(0, 64)), isNull);
    });

    test('personal_sign still recovers as before', () {
      final key = keccak256(utf8.encode('a key'));
      final words = utf8.encode('Uplink Stardust: link');
      final sig = Secp256k1.sign(key, words, keccak256(utf8.encode('nonce')));
      expect(Secp256k1.signer(words, sig), Secp256k1.addressOfScalar(key));
    });
  });

  test('words', () {
    expect(Eip712.uintWord(BigInt.one), [...List.filled(31, 0), 1]);
    expect(() => Eip712.uintWord(-BigInt.one), throwsArgumentError);
    expect(() => Eip712.uintWord(BigInt.one << 256), throwsArgumentError);
    expect(Eip712.addressWord('0x00000000000000000000000000000000000000ff'), [...List.filled(31, 0), 255]);
    expect(() => Eip712.addressWord('0x1234'), throwsArgumentError);
    expect(Eip712.isAddress('0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf'), isTrue);
  });
}
