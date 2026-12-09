import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/stardust/stardust_chain.dart';
import 'package:ghost_messaging/stardust/stardust_voucher.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_relay/keccak.dart' as relay_keccak;

/// Stardust's vouchers as the app reads them (lib/stardust; docs/stardust_token.md): the EIP-712 hashing held to the
/// EIP's own "Mail" example, the voucher held to the vector the relay's signer (uplink-relay, lib/eip712.dart) is held
/// to, so what the relay signs is what the app and the bridge check, and the call data laid out as the ABI lays it.
void main() {
  String hex(List<int> b) => '0x${NetCrypto.hex(b)}';
  Uint8List unhex(String s) => NetCrypto.unhex(s.substring(2));
  String word(BigInt v) => v.toRadixString(16).padLeft(64, '0');

  group('EIP-712, held to the EIP\'s own example', () {
    const cow = '0xCD2a3d9F938E13CD947Ec05AbC7FE734Df8DD826';
    const bob = '0xbBbBBBBbbBBBbbbBbbBbbbbBBbBbbbbBbBbbBBbB';
    const r = '0x4355c47d63924e8a72e509b65029052eb6c299d53a04e167c5775fd466751c9d';
    const s = '0x07299936d304c153f6443dfa05f40ff007d72911b6f72307f996231605b91562';
    final personType = Eip712.typeHash('Person(string name,address wallet)');
    final mailType = Eip712.typeHash('Mail(Person from,Person to,string contents)Person(string name,address wallet)');
    Uint8List person(String name, String wallet) => Eip712.hashStruct(personType, [Eip712.string(name), Eip712.address(wallet)]);
    final mail = Eip712.hashStruct(mailType, [person('Cow', cow), person('Bob', bob), Eip712.string('Hello, Bob!')]);
    final domain = Eip712.domainSeparator(name: 'Ether Mail', version: '1', chainId: 1, verifyingContract: '0xCcCCccccCCCCcCCCCCCcCcCccCcCCCcCcccccccC');
    final digest = Eip712.digest(domain, mail);
    final cowKey = keccak256(utf8.encode('cow'));

    test('the type hash, the struct, the domain separator and the digest are the EIP\'s', () {
      expect(hex(mailType), '0xa0cedeb2dc280ba39b857546d74f5549c3a1d7bdc2dd96bf881f76108e23dac2');
      expect(hex(mail), '0xc52c0ee5d84264471806290a3f2c4cecfc5490626bf912d01f240d7a274b371e');
      expect(hex(domain), '0xf2cee375fa42b42143804025fc449deafd50cc031ca257e0b194a650a912090f');
      expect(hex(digest), '0xbe609aee343fb3c4b28e1df9e632fca64fcfaede20f02e86244efddf30957bd2');
    });

    test('keccak256("cow") is Cow\'s key, signs the digest as the EIP did (RFC 6979), and is recovered from it', () {
      expect(AccountCrypto.addressOf(AccountCrypto.publicOf(cowKey)), cow);
      final sig = AccountCrypto.signHash(cowKey, digest);
      expect(hex(sig.sublist(0, 32)), r);
      expect(hex(sig.sublist(32, 64)), s);
      expect(sig[64], 28);
      expect(Eip712.signer(digest, unhex('$r${s.substring(2)}1c')), cow, reason: 'the EIP\'s own signature');
    });

    test('only the form of signature the bridge takes is read', () {
      final given = unhex('$r${s.substring(2)}1c');
      expect(Eip712.signer(digest, Uint8List.fromList(given)..[64] = 1), cow, reason: 'v written 0 or 1');
      for (final v in [0x1d, 0x02, 0x1a, 0xff]) {
        expect(Eip712.signer(digest, Uint8List.fromList(given)..[64] = v), isNull, reason: 'v $v');
      }
      // The same signature with s in its high form and v turned over: the same signer by the curve's arithmetic, which
      // OpenZeppelin's ECDSA refuses so a signature's bytes can't be changed and still pass.
      final n = AccountCrypto.k1.n;
      final highS = n - BigInt.parse(s.substring(2), radix: 16);
      final high = unhex('$r${word(highS)}1b');
      expect(AccountCrypto.addressOf(AccountCrypto.recover(digest, BigInt.parse(r.substring(2), radix: 16), highS, 0)!), cow);
      expect(Eip712.signer(digest, high), isNull);
      expect(Eip712.signer(digest, given.sublist(0, 64)), isNull, reason: '64 bytes');
      expect(Eip712.signer(digest, unhex('0x${'00' * 32}${s.substring(2)}1c')), isNull, reason: 'r of nothing');
      final bent = Uint8List.fromList(digest)..[0] ^= 1;
      expect(Eip712.signer(bent, given), isNot(cow));
    });
  });

  group('the voucher vector shared with the relay', () {
    const to = '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf';
    const bridge = '0x5FbDB2315678afecb367f032d93F642f64180aa3';
    final id = '0x${'01' * 32}';
    final voucher = StardustVoucher(to: to, amount: StardustUnits.of(1000), id: id, deadline: 1767225600, chain: 10143, bridge: bridge);

    // Private key 2, standing in for the bridge's signer; its address, and its RFC 6979 signature over the digest.
    final signerKey = Eip712.uint(BigInt.two);
    const signerAddress = '0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF';
    const sharedTypeHash = '0x2b7d9577dd226d078a27d8c23d36f7b39d2092822f676dd48fb259326af35332';
    const sharedDomain = '0x9ec160005453366dba69942a0f3bb4ddf0f86ab1ab0055fe7335915a119695e0';
    const sharedDigest = '0x927a67dc752abaf9e3490739683a5b2abf00d638e5e4211bbcb9e69416035926';
    const sharedSig = '0x8a0dbcd3d8dc39bbef014b7046b1685339124164bfb5ddb73a8e6b137f35cec02c760ae992945ec1bb3e462c3c33d513d418ea5b0896568f77f86673ccd956091b';

    test('its type hash, domain separator and digest', () {
      // ignore: avoid_print
      print('Stardust voucher vector: typeHash ${hex(StardustVoucher.typeHash)}, domainSeparator ${hex(voucher.domainSeparator)}, digest ${hex(voucher.digest)}');
      expect(hex(StardustVoucher.typeHash), sharedTypeHash);
      expect(hex(voucher.domainSeparator), sharedDomain);
      expect(hex(voucher.digest), sharedDigest);
      expect(hex(relay_keccak.keccak256(utf8.encode(StardustVoucher.type))), sharedTypeHash, reason: 'the relay\'s own Keccak');
      expect(StardustVoucher.type, 'Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)');
      expect(hex(Eip712.domainTypeHash), '0x8b73c3c69bb8fe3d512ecc4cf759cc79239f7b179b0ffacaa9a75d522b39400f', reason: 'EIP712Domain, as every contract has it');
    });

    test('signed as the relay signs it: the same every time, and recovered to the signer', () {
      expect(AccountCrypto.addressOf(AccountCrypto.publicOf(signerKey)), signerAddress);
      final signed = voucher.withSignature(AccountCrypto.signHash(signerKey, voucher.digest));
      // ignore: avoid_print
      print('Stardust voucher vector: sig (private key 2) ${signed.sig}');
      expect(signed.sig, sharedSig);
      expect(signed.signer(), signerAddress);
      expect(signed.signedBy(signerAddress.toLowerCase()), isTrue);
      expect(signed.signedBy(to), isFalse);
      expect(voucher.signer(), isNull, reason: 'unsigned');
    });

    test('every field is covered by the signature', () {
      final sig = unhex(sharedSig);
      final others = [
        StardustVoucher(to: '0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF', amount: voucher.amount, id: id, deadline: 1767225600, chain: 10143, bridge: bridge),
        StardustVoucher(to: to, amount: StardustUnits.of(1001), id: id, deadline: 1767225600, chain: 10143, bridge: bridge),
        StardustVoucher(to: to, amount: voucher.amount, id: '0x${'02' * 32}', deadline: 1767225600, chain: 10143, bridge: bridge),
        StardustVoucher(to: to, amount: voucher.amount, id: id, deadline: 1767225601, chain: 10143, bridge: bridge),
        StardustVoucher(to: to, amount: voucher.amount, id: id, deadline: 1767225600, chain: 143, bridge: bridge),
        StardustVoucher(to: to, amount: voucher.amount, id: id, deadline: 1767225600, chain: 10143, bridge: '0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512'),
      ];
      for (final other in others) {
        expect(hex(other.digest), isNot(hex(voucher.digest)), reason: '$other');
        expect(other.withSignature(sig).signedBy(signerAddress), isFalse, reason: '$other');
      }
    });

    test('a claim is checked before a wallet is asked: chain and bridge, signer, wallet, whole, deadline', () {
      final chain = StardustChain.monadTestnet;
      final here = StardustVoucher(to: to, amount: voucher.amount, id: id, deadline: 1767225600, chain: chain.id, bridge: chain.bridge!);
      final signed = here.withSignature(AccountCrypto.signHash(signerKey, here.digest));
      final before = DateTime.utc(2025, 12, 31);
      expect(signed.problemFor(chain: chain, signer: signerAddress, wallet: to, now: before), isNull);
      expect(voucher.withSignature(unhex(sharedSig)).problemFor(chain: chain, signer: signerAddress, wallet: to, now: before), 'chain', reason: 'another bridge');
      expect(signed.problemFor(chain: StardustChain.monad, signer: signerAddress, wallet: to, now: before), 'chain');
      expect(signed.problemFor(chain: chain, signer: to, wallet: to, now: before), 'signer');
      expect(signed.problemFor(chain: chain, signer: signerAddress, wallet: signerAddress, now: before), 'wallet');
      expect(signed.problemFor(chain: chain, signer: signerAddress, wallet: to, now: DateTime.utc(2026, 1, 2)), 'expired');
      final part = StardustVoucher(to: to, amount: voucher.amount + BigInt.one, id: id, deadline: 1767225600, chain: chain.id, bridge: chain.bridge!);
      expect(part.withSignature(AccountCrypto.signHash(signerKey, part.digest)).problemFor(chain: chain, signer: signerAddress, wallet: to, now: before), 'part');
      expect(hex(StardustCalls.statusOf), hex(StardustCalls.selector('statusOf(bytes32)')));
    });

    test('as JSON, the way the relay sends it, and back', () {
      final signed = voucher.withSignature(unhex(sharedSig));
      final json = jsonDecode(jsonEncode(signed.toJson())) as Map<String, Object?>;
      expect(json, {'to': to, 'amount': '1000000000000000000000', 'id': id, 'deadline': 1767225600, 'sig': sharedSig, 'chain': 10143, 'bridge': bridge});
      final back = StardustVoucher.fromJson(json)!;
      expect(back.toJson(), json);
      expect(back.signedBy(signerAddress), isTrue);
      expect(back.whole, BigInt.from(1000));
      expect(back.expires, DateTime.utc(2026, 1, 1));
      expect(back.expiredAt(DateTime.utc(2026, 1, 1)), isFalse, reason: 'the deadline\'s own second is still good');
      expect(back.expiredAt(DateTime.utc(2026, 1, 1, 0, 0, 1)), isTrue);

      final lower = StardustVoucher.fromJson({...json, 'to': to.toLowerCase(), 'id': id.toUpperCase().replaceFirst('0X', '0x')})!;
      expect(lower.to, to, reason: 'checksummed');
      expect(lower.id, id, reason: 'lower case');
    });

    test('what is not a voucher is refused', () {
      final json = voucher.withSignature(unhex(sharedSig)).toJson();
      final bad = <String, Object?>{
        'to': '0x7e5F4552091A69125d5DfCb7b8C2659029395Bdf', // a capital dropped from the checksum
        'amount': 1000, // a number, not a string
        'deadline': '1767225600',
        'chain': '10143',
        'bridge': '0x5FbDB2315678afecb367f032d93F642f64180aa',
        'sig': '0x${'ab' * 64}',
        'id': '0x${'01' * 31}',
      };
      for (final e in bad.entries) {
        expect(StardustVoucher.fromJson({...json, e.key: e.value}), isNull, reason: '${e.key}: ${e.value}');
      }
      for (final amount in ['0', '-1', '0x10', '1.5', '1e21', ' 1', '', BigInt.two.pow(256).toString()]) {
        expect(StardustVoucher.fromJson({...json, 'amount': amount}), isNull, reason: 'amount $amount');
      }
      expect(StardustVoucher.fromJson({...json, 'to': EthAddress.zero}), isNull, reason: 'the zero address');
      expect(StardustVoucher.fromJson({...json, 'sig': ''}), isNull, reason: 'unsigned');
      expect(StardustVoucher.fromJson({...json}..remove('bridge')), isNull);
      expect(StardustVoucher.fromJson([json]), isNull);
      expect(StardustVoucher.fromJson({...json, 'amount': '1000000000000000000001'})!.whole, isNull, reason: 'read, but not whole Stardust');
    });

    test('it is for the bridge it names on the chain it names', () {
      expect(voucher.isFor(StardustChain.monadTestnet), isFalse, reason: 'the vector names another bridge than the deployed one');
      final there = StardustVoucher(to: voucher.to, amount: voucher.amount, id: voucher.id, deadline: voucher.deadline, chain: 10143, bridge: StardustChain.monadTestnet.bridge!);
      expect(there.isFor(StardustChain.monadTestnet), isTrue);
      expect(there.isFor(StardustChain.monad), isFalse);
      expect(voucher.isFor(StardustChain.monad), isFalse);
    });
  });

  group('call data', () {
    test('a selector is the first four bytes of the signature\'s Keccak-256', () {
      expect(hex(StardustCalls.selector('transfer(address,uint256)')), '0xa9059cbb');
      expect(hex(StardustCalls.selector('balanceOf(address)')), '0x70a08231');
      expect(hex(StardustCalls.claim), '0xcf5a1459');
      expect(hex(StardustCalls.sendToApp), '0xad9efb61');
      expect(hex(StardustCalls.isUsed), '0xfe255a18');
      for (final sig in ['claim((address,uint256,bytes32,uint64),bytes)', 'sendToApp(bytes32,uint256)', 'isUsed(bytes32)']) {
        expect(hex(StardustCalls.selector(sig)), hex(relay_keccak.keccak256(utf8.encode(sig)).sublist(0, 4)), reason: sig);
      }
    });

    test('claim: the voucher\'s four words inline, the offset 0xa0, the length, the signature padded to a word', () {
      final sig = AccountCrypto.signHash(Eip712.uint(BigInt.two), Uint8List(32));
      final voucher = StardustVoucher(to: '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf', amount: StardustUnits.of(1000), id: '0x${'01' * 32}', deadline: 1767225600, chain: 10143, bridge: '0x5FbDB2315678afecb367f032d93F642f64180aa3', sig: hex(sig));
      final call = voucher.claimCall();
      expect(call.length, 2 + 2 * (4 + 6 * 32 + 96));
      final body = call.substring(2);
      List<String> words(String hex) => [for (var i = 0; i < hex.length; i += 64) hex.substring(i, i + 64)];
      expect(body.substring(0, 8), NetCrypto.hex(StardustCalls.claim));
      expect(words(body.substring(8)), [
        '0000000000000000000000007e5f4552091a69125d5dfcb7b8c2659029395bdf',
        word(BigInt.from(1000) * BigInt.from(10).pow(18)),
        '01' * 32,
        word(BigInt.from(1767225600)),
        word(BigInt.from(0xa0)),
        word(BigInt.from(65)),
        NetCrypto.hex(sig.sublist(0, 32)),
        NetCrypto.hex(sig.sublist(32, 64)),
        '${NetCrypto.hex([sig[64]])}${'00' * 31}',
      ]);
      expect([27, 28], contains(sig[64]));

      // A signature written with v of 0 or 1 goes with 27 or 28, the only ones the bridge takes.
      final zeroOne = Uint8List.fromList(sig)..[64] -= 27;
      expect(voucher.withSignature(zeroOne).claimCall(), call);
      expect(() => voucher.withSignature(Uint8List.fromList(sig)..[64] = 5).claimCall(), throwsStateError);
      expect(() => StardustVoucher(to: voucher.to, amount: voucher.amount, id: voucher.id, deadline: voucher.deadline, chain: voucher.chain, bridge: voucher.bridge).claimCall(), throwsStateError);
    });

    test('sendToApp: the deposit code and the amount, whole Stardust only', () {
      final code = List.generate(32, (i) => i);
      final call = StardustCalls.sendToAppCall(code, StardustUnits.of(25));
      expect(call, '0x${NetCrypto.hex(StardustCalls.sendToApp)}${NetCrypto.hex(code)}${word(BigInt.from(25) * StardustUnits.one)}');
      expect(call.length, 2 + 2 * (4 + 64));
      expect(() => StardustCalls.sendToAppCall(code, StardustUnits.of(25) + BigInt.one), throwsArgumentError, reason: 'a part of a Stardust');
      expect(() => StardustCalls.sendToAppCall(code, BigInt.zero), throwsArgumentError);
      expect(() => StardustCalls.sendToAppCall(code, -StardustUnits.one), throwsArgumentError);
      expect(() => StardustCalls.sendToAppCall(code.sublist(1), StardustUnits.one), throwsArgumentError, reason: 'a code is 32 bytes');
    });

    test('isUsed: the voucher\'s id', () {
      expect(StardustCalls.isUsedCall(List.filled(32, 1)), '0x${NetCrypto.hex(StardustCalls.isUsed)}${'01' * 32}');
    });
  });

  group('amounts', () {
    test('whole Stardust to the token\'s units and back, exactly', () {
      expect(StardustUnits.places, 18);
      expect(StardustUnits.one, BigInt.parse('1000000000000000000'));
      expect(StardustUnits.of(1000), BigInt.parse('1000000000000000000000'));
      expect(StardustUnits.of(0), BigInt.zero);
      expect(StardustUnits.ofWhole(BigInt.parse('1000000000')), BigInt.parse('1000000000000000000000000000'), reason: 'the cap, a billion');
      expect(StardustUnits.wholeOf(BigInt.parse('1000000000000000000000')), BigInt.from(1000));
      expect(StardustUnits.wholeOf(BigInt.zero), BigInt.zero);
      expect(StardustUnits.words(StardustUnits.of(1000)), '1000');
    });

    test('a part of a Stardust, or less than nothing, is refused and never rounded', () {
      expect(StardustUnits.wholeOf(StardustUnits.one + BigInt.one), isNull);
      expect(StardustUnits.wholeOf(StardustUnits.one - BigInt.one), isNull);
      expect(StardustUnits.wholeOf(-StardustUnits.one), isNull);
      expect(StardustUnits.isWhole(StardustUnits.one ~/ BigInt.two), isFalse);
      expect(StardustUnits.words(StardustUnits.one ~/ BigInt.two), '0.5');
      expect(() => StardustUnits.of(-1), throwsArgumentError);
    });
  });

  group('the chains', () {
    test('Monad\'s testnet first, then its main network, which is the Wallet plugin\'s', () {
      expect(StardustChain.all.map((c) => c.id), [10143, 143]);
      expect(StardustChain.monadTestnet.rpc, ['https://testnet-rpc.monad.xyz']);
      expect(StardustChain.monad.id, WalletChain.monad.id);
      expect(StardustChain.monad.rpc, WalletChain.monad.rpc);
      expect(StardustChain.of(10143), StardustChain.monadTestnet);
      expect(StardustChain.of(1), isNull);
    });

    test('deployed on the testnet, not yet on the main network', () {
      expect(StardustChain.monadTestnet.deployed, isTrue);
      expect(StardustChain.monadTestnet.token, '0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab');
      expect(StardustChain.monadTestnet.bridge, '0x792F43eF83F90c3577ee06D5C96921568E7e948D');
      expect(StardustChain.monad.deployed, isFalse);
      expect(StardustChain.monad.token, isNull);
      expect(StardustChain.monad.bridge, isNull);
    });

    test('v1\'s bridge\'s domain is the one the app hashes vouchers under', () {
      // v1's bridge (paused since v2, 2026-12-09): `cast call 0x930E25719b31b4FF3f3F6169518409bfd3Fe2693 'domainSeparator()(bytes32)'` on Monad's testnet.
      final there = StardustVoucher(to: '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf', amount: StardustUnits.of(1000), id: '0x${'01' * 32}', deadline: 1767225600, chain: 10143, bridge: '0x930E25719b31b4FF3f3F6169518409bfd3Fe2693');
      expect(hex(there.domainSeparator), '0xd557ca46187b75e61e0bc887b1e132b619cd727b83e55b57a0c5e1a073a2327b');
    });
  });
}
