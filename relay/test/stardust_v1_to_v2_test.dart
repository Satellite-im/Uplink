import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/stardust_v1_to_v2.dart';
import 'package:ghost_relay/stardust_v2.dart';
import 'package:test/test.dart';

import 'stardust_v2_test.dart' show FakeChain;

/// v1's token as the move reads it: balances and a supply at a block.
class V1Chain extends FakeChain {
  V1Chain() : super(token: '0x8df96ad3f991b50a23d94b5ab51ed87a266b5adb', bridge: '0x930e25719b31b4ff3f3f6169518409bfd3fe2693', signer: '', address: '');
  final Map<String, BigInt> v1 = {};
  BigInt? supply;

  @override
  Future<BigInt?> read(String to, List<int> data, {bool most = false, int? block}) async {
    final sel = Eip712.hex0x(data.sublist(0, 4));
    if (sel == Eip712.hex0x(Abi.selector('totalSupply()'))) return supply ?? v1.values.fold<BigInt>(BigInt.zero, (a, b) => a + b);
    if (sel == Eip712.hex0x(Abi.selector('balanceOf(address)'))) return v1['0x${Eip712.hex0x(data.sublist(16, 36)).substring(2)}'] ?? BigInt.zero;
    return null;
  }
}

void main() {
  late Directory dir;
  late V1Chain chain;
  const a = '0xcf790000000000000000000000000000000faf95', b = '0x669f00000000000000000000000000000000050e', t = '0x0000000000000000000000000000000000000c3c';
  final unit = StardustV2.unit;

  void put(String name, Object j) => File('${dir.path}/$name').writeAsStringSync(jsonEncode(j));

  setUp(() {
    dir = Directory.systemTemp.createTempSync('v1_to_v2');
    chain = V1Chain();
    chain.v1[a] = BigInt.from(62122) * unit;
    chain.v1[b] = BigInt.from(3650) * unit;
    chain.v1[t] = BigInt.from(600) * unit;
    put('stardust_bridge.json', {
      'v': 1,
      'wallets': {
        'acct-a': {'a': a, 'at': 1},
        'acct-b': {'a': b, 'at': 1},
      },
      'vouchers': [
        {'id': '0x01', 'to': a, 'n': 50000, 'state': 'claimed'},
        {'id': '0x02', 'to': a, 'n': 12122, 'state': 'claimed'},
        {'id': '0x03', 'to': b, 'n': 3650, 'state': 'claimed'},
      ],
    });
  });
  tearDown(() => dir.deleteSync(recursive: true));

  StardustV2 v2() => StardustV2(
    config: StardustV2Config(chainId: 10143, rpc: const [], token: '0x${'11' * 20}', bridge: '0x${'22' * 20}', signerKey: List.filled(32, 1), payerKey: List.filled(32, 2), fromBlock: 1),
    chain: chain,
    payer: chain,
    walletOf: (_) => null,
    kinds: StardustKindsOf(shop: (_, _) => const SpendQuote.refused('off'), shopDone: (_, _, _) {}, send: (_, _) => const SpendQuote.refused('off'), sendDone: (_, _, _, _, {toWallet}) {}),
    dataDir: dir,
  )..load();

  test('the holders the relay knows, at a block; whole only where they add up to the supply', () async {
    final files = V1Files(dir);
    var plan = (await planV1Move(chain: chain, v1Token: chain.token, block: 9, files: files))!;
    expect(plan.whole, isFalse, reason: 'the check tool\'s 600 is in no relay file');
    expect(plan.summary()['move'], {'holders': 2, 'stardust': 65772, 'vouchers': 3});
    plan = (await planV1Move(chain: chain, v1Token: chain.token, block: 9, files: files, extra: [t], skip: {t}))!;
    expect(plan.whole, isTrue);
    expect(plan.summary()['skipped'], {'holders': 1, 'stardust': 600});
    expect(plan.summary()['v1 supply'], '66372');
    // A dry run writes nothing.
    expect(File('${dir.path}/stardust_v1_to_v2.json').existsSync(), isFalse);
  });

  test('applied, each holder is queued once as the relay\'s own mints, for its account', () async {
    final files = V1Files(dir);
    final plan = (await planV1Move(chain: chain, v1Token: chain.token, block: 9, files: files, extra: [t], skip: {t}))!;
    var v = v2();
    final made = applyV1Move(plan, files, v, v1Token: chain.token, random: Random(1));
    expect(made, hasLength(2));
    expect(v.state['mints'], containsPair('waiting', 3), reason: '50,000 + 12,122, and 3,650');
    expect(v.movesOf('acct-a').single['n'], 62122);
    expect(v.movesOf('acct-b').single['n'], 3650);
    // Run again (from the start, as after a stop): nothing more.
    final again = (await planV1Move(chain: chain, v1Token: chain.token, block: 9, files: V1Files(dir), extra: [t], skip: {t}))!;
    expect(again.toMove, isEmpty);
    v = v2();
    expect(applyV1Move(again, V1Files(dir), v, v1Token: chain.token, random: Random(2)), isEmpty);
    expect(v.state['mints'], containsPair('waiting', 3));
  });

  test('recorded but not queued (a stop between): queued under its recorded key, once', () async {
    final key = '0x${'ab' * 32}';
    put('stardust_v1_to_v2.json', {
      'v': 1,
      'holders': {a: {'wallet': a, 'n': 62122, 'who': 'acct-a', 'key': key, 'state': 'planned'}},
    });
    final files = V1Files(dir);
    final plan = (await planV1Move(chain: chain, v1Token: chain.token, block: 9, files: files, extra: [t], skip: {t}))!;
    expect(plan.toMove.map((h) => h.wallet), [b], reason: 'a is recorded');
    final v = v2();
    final made = applyV1Move(plan, files, v, v1Token: chain.token, random: Random(1));
    expect(made.map((m) => m['wallet']).toSet(), {a, b});
    expect(v.hasMove(key), isTrue);
    final record = jsonDecode(File('${dir.path}/stardust_v1_to_v2.json').readAsStringSync()) as Map;
    expect((record['holders'] as Map).values.map((h) => (h as Map)['state']).toSet(), {'queued'});
  });
}
