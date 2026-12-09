import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/stardust_bridge.dart';
import 'package:ghost_relay/stardust_migration.dart';
import 'package:test/test.dart';

void main() {
  final key = List<int>.generate(32, (i) => i + 1);
  const bridge = '0x930E25719b31b4FF3f3F6169518409bfd3Fe2693';
  late Directory dir;

  void put(String name, Object j) => File('${dir.path}/$name').writeAsStringSync(jsonEncode(j));
  Map get(String name) => jsonDecode(File('${dir.path}/$name').readAsStringSync()) as Map;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('migrate');
    put('handles.json', {
      'souls': {'a': 62122, 'b': 1000, 'c': 30, 'd': 0},
      'grants': [],
    });
    put('stardust.json', {
      'v': 1,
      'seeded': true,
      'bound': {'a': 62122, 'b': 1000, 'c': 30},
      'debt': {},
      'held': {},
    });
    put('stardust_bridge.json', {
      'v': 1,
      'wallets': {
        'a': {'a': '0x00000000000000000000000000000000000000aa', 'at': 1},
        'c': {'a': '0x00000000000000000000000000000000000000cc', 'at': 1},
      },
      'vouchers': [],
      'scanned': 5,
    });
    put('stardust_locks.json', {
      'v': 1,
      'locks': {
        'e': [{'n': 1000, 'why': 'Welcome to Uplink', 'at': 1}],
      },
    });
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('plans each account with a wallet, splits at maxPerClaim, counts the rest', () {
    final f = readMigrationFiles(dir);
    final plan = planMigration(handles: f['handles']!, buckets: f['buckets']!, bridge: f['bridge']!, locks: f['locks']!, record: f['record']!);
    final s = plan.summary();
    expect(s['move'], {'accounts': 2, 'stardust': 62152, 'vouchers': 3});
    expect(s['no_wallet'], {'accounts': 1, 'stardust': 1000});
    expect(s['locked_not_moved'], {'accounts': 1, 'stardust': 1000});
    expect(plan.items.firstWhere((i) => i.id == 'a').chunks, [50000, 12122]);
    // A dry run writes nothing.
    expect(File('${dir.path}/stardust_migrated.json').existsSync(), isFalse);
  });

  test('moves once: vouchers the relay can read, balances emptied, a second run does nothing', () async {
    final made = applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge, random: Random(1));
    expect(made.map((v) => v['n']), unorderedEquals([50000, 12122, 30]));
    expect((get('handles.json')['souls'] as Map), {'a': 0, 'b': 1000, 'c': 0, 'd': 0});
    expect((get('stardust.json')['bound'] as Map), {'b': 1000});
    expect((get('handles.json')['grants'] as List).length, 2);
    final vouchers = get('stardust_bridge.json')['vouchers'] as List;
    expect(vouchers.length, 3);
    expect(get('stardust_bridge.json')['scanned'], 5);

    // Each voucher is signed by the signer for its wallet and amount.
    for (final v in vouchers.cast<Map>()) {
      final voucher = Voucher(to: v['to'] as String, amount: BigInt.from(v['n'] as int) * StardustBridge.unit, id: Eip712.unhex(v['id'] as String), deadline: v['deadline'] as int);
      expect(Secp256k1.signerOfDigest(voucher.digest(10143, bridge), Eip712.unhex(v['sig'] as String)), Secp256k1.addressOfScalar(key).toLowerCase());
    }

    // The relay itself reads them as its own: their claims on the chain sound no alarm, and each is marked claimed.
    final chain = _Chain();
    final alarms = <String>[];
    final relay = StardustBridge(
      config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: '0x8df96Ad3F991B50A23D94b5ab51ed87a266b5adB', bridge: bridge, signerKey: key, fromBlock: 0, deep: 0),
      chain: chain,
      dataDir: dir,
      soulsOf: (_) => 0,
      freeOf: (_) => 0,
      takeFree: (_, _, _, _) => false,
      creditFree: (_, _, _, _) => 0,
      phoneKeyOf: (_) => null,
      whoOf: (_) => null,
      sinceOf: (_) => null,
      alarm: alarms.add,
    )..load();
    expect(relay.vouchersOf('a').length, 2);
    var block = 6;
    for (final v in vouchers.cast<Map>()) {
      chain.all.add(ChainLog(tx: '0x0$block', index: 0, block: block, address: bridge, topics: [StardustBridge.claimedTopic, v['id'] as String, _word(BigInt.parse((v['to'] as String).substring(2), radix: 16))], data: _word(BigInt.from(v['n'] as int) * StardustBridge.unit)));
      block++;
    }
    chain.headNow = block;
    await relay.tick();
    expect(alarms, isEmpty);
    expect([...relay.vouchersOf('a'), ...relay.vouchersOf('c')].map((v) => v['state']).toSet(), {'claimed'});

    expect(applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge), isEmpty);
    expect((get('stardust_bridge.json')['vouchers'] as List).length, 3);
    final s = planMigration(handles: get('handles.json'), buckets: get('stardust.json'), bridge: get('stardust_bridge.json'), locks: get('stardust_locks.json'), record: get('stardust_migrated.json')).summary();
    expect(s['move'], {'accounts': 0, 'stardust': 0, 'vouchers': 0});
    expect(s['done'], {'accounts': 2, 'stardust': 62152});
  });

  test('a run stopped after the record is finished with the same vouchers, not new ones', () {
    applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge);
    // As if it stopped after step 2: the vouchers written, the balances not, the record still signed.
    final record = get('stardust_migrated.json');
    for (final m in (record['moved'] as Map).values) {
      (m as Map)['state'] = 'signed';
    }
    put('stardust_migrated.json', record);
    put('handles.json', {'souls': {'a': 62122, 'b': 1000, 'c': 30, 'd': 0}, 'grants': []});
    final ids = {for (final v in get('stardust_bridge.json')['vouchers'] as List) (v as Map)['id']};
    final again = applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge);
    expect(again.map((v) => v['id']).toSet(), ids);
    expect({for (final v in get('stardust_bridge.json')['vouchers'] as List) (v as Map)['id']}, ids);
    expect((get('handles.json')['souls'] as Map)['a'], 0);
  });

  test('a balance changed since the record stops the run', () {
    applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge);
    final record = get('stardust_migrated.json');
    ((record['moved'] as Map)['a'] as Map)['state'] = 'signed';
    put('stardust_migrated.json', record);
    put('handles.json', {'souls': {'a': 500, 'b': 1000, 'c': 0, 'd': 0}, 'grants': []});
    expect(() => applyMigration(dir, signerKey: key, chainId: 10143, bridgeAddress: bridge), throwsStateError);
  });
}

String _word(BigInt v) => Eip712.hex0x(Eip712.uintWord(v));

class _Chain implements StardustChain {
  int? headNow = 0;
  final List<ChainLog> all = [];

  @override
  Future<int?> head() async => headNow;

  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) async => [
    for (final l in all)
      if (l.block >= from && l.block <= to && addresses.map((a) => a.toLowerCase()).contains(l.address.toLowerCase()) && topics.contains(l.topics.first)) l,
  ];

  @override
  Future<int?> blockTime(int block) async => 0;

  @override
  Future<int?> statusOf(String bridge, List<int> id, int block) async => null;
}
