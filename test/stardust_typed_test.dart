import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/stardust/stardust_chain.dart';
import 'package:ghost_messaging/stardust/stardust_typed.dart';
import 'package:ghost_messaging/stardust/stardust_voucher.dart' show Eip712;
import 'package:ghost_messaging/wallet/own_wallet.dart';

/// Stardust v2's typed data (lib/stardust/stardust_typed.dart) held to the vectors the contracts' Foundry tests and the
/// relay's tests share (the stardust-v2 protocol note, "Shared vectors"): key 1, chain 10143, the token at Anvil's first
/// deployment address, deadline 1767225600.
const _token = '0x5FbDB2315678afecb367f032d93F642f64180aa3';
const _from = '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf';
const _to = '0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF';
const _deadline = 1767225600;

final _key = NetCrypto.unhex('${'00' * 31}01');
final _e18 = BigInt.from(10).pow(18);

Map<String, Object?> _domain({int chain = 10143, String token = _token, String version = '2'}) => {'name': 'Stardust', 'version': version, 'chainId': chain, 'verifyingContract': token};

Map<String, Object?> _spend({String from = _from, BigInt? amount, String? what, int nonce = 0, int deadline = _deadline, Map<String, Object?>? domain}) => {
  'domain': domain ?? _domain(),
  'primaryType': 'Spend',
  'message': {'from': from, 'amount': '${amount ?? _e18 * BigInt.from(250)}', 'what': what ?? '0x${NetCrypto.hex(StardustTypes.what('shop:frame-galaxy'))}', 'nonce': '$nonce', 'deadline': deadline},
};

Map<String, Object?> _transfer({String to = _to, int nonce = 1}) => {
  'domain': _domain(),
  'primaryType': 'Transfer',
  'message': {'from': _from, 'to': to, 'amount': '${_e18 * BigInt.from(100)}', 'nonce': '$nonce', 'deadline': _deadline},
};

String _hex(List<int> b) => '0x${NetCrypto.hex(b)}';

void main() {
  final before = DateTime.utc(2025, 12, 1);

  test('key 1 is the vectors\' address', () {
    expect(AccountCrypto.addressOf(AccountCrypto.publicOf(_key)), _from);
  });

  test('the token\'s domain: ("Stardust", "2", 10143, token)', () {
    expect(_hex(StardustTypes.domain(chainId: 10143, token: _token)), '0xa420ebacf65921e8ce726e65d5db62e138bff47b458ab0679f377e72abacc0b8');
    expect(_hex(StardustTyped.fromJson(_spend())!.domainSeparator), '0xa420ebacf65921e8ce726e65d5db62e138bff47b458ab0679f377e72abacc0b8');
  });

  test('a Spend of 250 for "shop:frame-galaxy", nonce 0: its what, digest and signature, exactly', () {
    expect(_hex(StardustTypes.what('shop:frame-galaxy')), '0x63f4d7ce68b1caea0dccec27fafa9140e523059f66cc23a09d57293da558fb06');
    final s = StardustTyped.fromJson(_spend())!;
    expect(s.transfer, isFalse);
    expect(_hex(s.digest), '0x3865ab0cd6b6225d6debdf3a62b19e0bc7dc5da6fb8d45095f87f6677f095547');
    final sig = AccountCrypto.signHash(_key, s.digest);
    expect(_hex(sig), '0x6d18c1f0e538c0e3f42ed1377656d3b873a8b5eb4e3b6d3e283bc84c24d2574c4f33c444ce5ff671ad785f568e2857d82be472b899382499fe2e4b11d480c0741b');
    expect(Eip712.signer(s.digest, sig), _from);
  });

  test('a Transfer of 100 to 0x2B5A…D6cF, nonce 1: its digest and signature, exactly', () {
    final s = StardustTyped.fromJson(_transfer())!;
    expect(s.transfer, isTrue);
    expect(s.to, _to);
    expect(_hex(s.digest), '0xe586be3a60cd8d497f4a8fb3beb8ee79098281b98519b86d07d206e72faa7219');
    expect(_hex(AccountCrypto.signHash(_key, s.digest)), '0x6ccb6b8601b48d9c8760517290b8e434153e54f99acf3a8c85f16fa8d4feec9d63057148ca2fad081262993fe426a63ac4e1b17a7a4624c2b4342ef04444759f1c');
  });

  test('the built-in wallet signs a digest as it is: 65 bytes, low s, v 27 or 28, no personal prefix', () {
    final own = OwnWallet.fromSeed(AccountCrypto.seedOf('test test test test test test test test test test test junk'.split(' ')));
    final s = StardustTyped.fromJson(_spend(from: own.address))!;
    final sig = own.signDigestHex(s.digest);
    expect(sig, matches(RegExp(r'^0x[0-9a-f]{130}$')));
    final bytes = NetCrypto.unhex(sig.substring(2));
    expect(bytes[64], anyOf(27, 28));
    expect(Eip712.signer(s.digest, bytes), own.address);
    expect(sig, isNot(own.signText(_hex(s.digest))));
  });

  test('lower-case addresses and numbers as text are read as the same typed data', () {
    final j = _spend(from: _from.toLowerCase(), domain: _domain(token: _token.toLowerCase()));
    expect(_hex(StardustTyped.fromJson(j)!.digest), '0x3865ab0cd6b6225d6debdf3a62b19e0bc7dc5da6fb8d45095f87f6677f095547');
  });

  test('what is not a Spend or a Transfer the contract takes is not read', () {
    expect(StardustTyped.fromJson(null), isNull);
    expect(StardustTyped.fromJson({..._spend(), 'primaryType': 'Permit'}), isNull);
    expect(StardustTyped.fromJson(_spend(what: '0x1234')), isNull);
    expect(StardustTyped.fromJson(_spend(from: 'maya')), isNull);
    expect(StardustTyped.fromJson({..._spend(), 'message': {...(_spend()['message'] as Map), 'amount': '-1'}}), isNull);
    expect(StardustTyped.fromJson({..._spend(), 'message': {...(_spend()['message'] as Map), 'amount': '1e18'}}), isNull);
    expect(StardustTyped.fromJson(_transfer(to: '0x12')), isNull);
  });

  group('checked before it is signed', () {
    String? problem(Map<String, Object?> j, {String wallet = _from, int n = 250, String what = 'shop:frame-galaxy', bool send = false, String? to, DateTime? now}) =>
        StardustTyped.fromJson(j)!.problemFor(wallet: wallet, chain: 10143, token: _token, n: n, what: what, send: send, to: to, now: now ?? before);

    test('the vector holds', () => expect(problem(_spend()), isNull));
    test('another wallet\'s', () => expect(problem(_spend(from: _to)), 'from'));
    test('another amount than shown', () {
      expect(problem(_spend(), n: 25), 'amount');
      expect(problem(_spend(amount: _e18 * BigInt.from(250) + BigInt.one)), 'amount');
    });
    test('another chain, token or version', () {
      expect(problem(_spend(domain: _domain(chain: 143))), 'domain');
      expect(problem(_spend(domain: _domain(token: _to))), 'domain');
      expect(problem(_spend(domain: _domain(version: '1'))), 'domain');
    });
    test('past its deadline', () => expect(problem(_spend(), now: DateTime.utc(2026, 6, 1)), 'expired'));
    test('a Transfer where a purchase was asked', () => expect(problem(_transfer(), n: 100), 'kind'));
    // The contracts' audit of 2026-12-11, L7.
    test('another thing than the one bought', () => expect(problem(_spend(), what: 'shop:np:galaxy'), 'what'));
    test('a send to another wallet than the friend signed as theirs, or to none', () {
      expect(problem(_transfer(), n: 100, what: 'send:x', send: true), isNull, reason: 'none signed: not looked at');
      expect(problem(_transfer(), n: 100, what: 'send:x', send: true, to: _to.toLowerCase()), isNull);
      expect(problem(_transfer(), n: 100, what: 'send:x', send: true, to: _from), 'to');
      expect(problem(_spend(what: _hex(StardustTypes.what('send:x'))), what: 'send:x', send: true, to: _to), 'to');
    });
    test('a send kept for someone with no wallet: its what is send:<id>\'s', () {
      final id = 'ab' * 16;
      expect(problem(_spend(what: _hex(StardustTypes.what('send:$id'))), what: 'send:$id', send: true), isNull);
      expect(problem(_spend(), what: 'send:$id', send: true), 'what');
      expect(problem(_transfer(), n: 100, what: 'send:$id', send: true), isNull);
    });
  });

  test('the chain with v2\'s contracts keeps the explorer, and names the token the relay says', () {
    final c = stardustChainWith(token: _token.toLowerCase(), bridge: _to);
    expect([c.id, c.token, c.bridge, c.explorer], [10143, _token, _to, StardustChain.monadTestnet.explorer]);
    expect(c.tokenPage, 'https://testnet.monadscan.com/token/$_token');
    expect(identical(stardustChainWith(), StardustChain.monadTestnet), isTrue);
  });
}
