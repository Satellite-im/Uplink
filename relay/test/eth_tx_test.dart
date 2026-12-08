import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:test/test.dart';

/// The guardian's pause, signed as Foundry's `cast mktx` signs it: the same key (2), chain (Monad's testnet), contract
/// and call give the same bytes.
void main() {
  final two = List<int>.generate(32, (i) => i == 31 ? 2 : 0);
  const bridge = '0x76210Ae6b7b7527da46ec1211ef656bB95590203'; // the first testnet bridge, as the vectors were made
  final gwei = BigInt.from(1000000000);

  test('signed as cast signs: a pause with a tip', () {
    // cast mktx --private-key 0x…02 --chain 10143 --nonce 5 --gas-limit 60000 --gas-price 200gwei --priority-gas-price 2gwei <bridge> 'pause()'
    final tx = Eip1559Tx(
      chainId: 10143,
      nonce: 5,
      maxPriorityFee: gwei * BigInt.two,
      maxFee: gwei * BigInt.from(200),
      gas: 60000,
      to: bridge,
      data: StardustGuardian.pauseCall,
    );
    expect(
      Eip712.hex0x(tx.signed(two)),
      '0x02f87182279f058477359400852e90edd00082ea609476210ae6b7b7527da46ec1211ef656bb9559020380848456cb59c080a0168a75589b09c98ef74d08ef2e31bc77315de41386de843a92f47e0d47d3a802a04ed4e34c3707671b5c205a75a2cedef66d6caf092192c8a17df811644ae0039a',
    );
  });

  test('signed as cast signs: no tip, a long nonce, an odd fee', () {
    final tx = Eip1559Tx(
      chainId: 10143,
      nonce: 300,
      maxPriorityFee: BigInt.zero,
      maxFee: BigInt.parse('102000000001'),
      gas: 100000,
      to: bridge,
      data: StardustGuardian.pauseCall,
    );
    expect(
      Eip712.hex0x(tx.signed(two)),
      '0x02f87082279f82012c808517bfac7c01830186a09476210ae6b7b7527da46ec1211ef656bb9559020380848456cb59c001a0a50c2a862182a948d998b680321c6a808a2a0a70c3dbc07318149e8076f2d104a0458e6df74f68ba56a76f72e07a829db021c510ca2f295606c6dacc50c0a25c5f',
    );
  });

  test('RLP: the short and the long', () {
    expect(Rlp.uint(BigInt.zero), [0x80]);
    expect(Rlp.uint(BigInt.from(0x7f)), [0x7f]);
    expect(Rlp.uint(BigInt.from(0x80)), [0x81, 0x80]);
    expect(Rlp.bytes(List.filled(56, 1)).sublist(0, 2), [0xb8, 56]);
    expect(Rlp.list(const []), [0xc0]);
  });

  test('pause: the nonce and fees the RPCs say, sent to each, its hash answered', () async {
    final sent = <String, String>{};
    final guardian = StardustGuardian(
      chainId: 10143,
      bridge: bridge,
      rpc: const ['a', 'b'],
      key: two,
      post: (url, body) async {
        switch (body['method']) {
          case 'eth_getTransactionCount':
            return url == 'a' ? '0x4' : '0x5';
          case 'eth_gasPrice':
            return '0x${(gwei * BigInt.from(100)).toRadixString(16)}';
          case 'eth_maxPriorityFeePerGas':
            return null;
          case 'eth_sendRawTransaction':
            final raw = (body['params'] as List).single as String;
            sent[url] = raw;
            return Eip712.hex0x(keccak256(Eip712.unhex(raw)));
        }
        return null;
      },
    );
    final hash = await guardian.pause();
    expect(sent.keys, ['a', 'b']);
    expect(hash, Eip712.hex0x(keccak256(Eip712.unhex(sent['a']!))));
    final expected = Eip1559Tx(
      chainId: 10143,
      nonce: 5,
      maxPriorityFee: StardustGuardian.leastTip,
      maxFee: gwei * BigInt.from(200) + StardustGuardian.leastTip,
      gas: StardustGuardian.gas,
      to: bridge,
      data: StardustGuardian.pauseCall,
    );
    expect(sent['a'], Eip712.hex0x(expected.signed(two)));
    expect(guardian.address, '0x2b5ad5c4795c026514f8317c7a215e218dccd6cf');
  });

  test('pause: nothing sent where the nonce can\'t be read', () async {
    final guardian = StardustGuardian(chainId: 10143, bridge: bridge, rpc: const ['a'], key: two, post: (url, body) async => null);
    expect(await guardian.pause(), isNull);
  });
}
