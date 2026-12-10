import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/stardust_bridge.dart';
import 'package:ghost_relay/stardust_v2.dart';
import 'package:test/test.dart';

/// Stardust v2 (stardust_v2.dart) against a chain made here that does what StardustV2.sol and StardustBridgeV2.sol do:
/// a claim mints once for the bridge's signer's voucher; a spend or send takes the holder's signature over the token's
/// EIP-712 digest at their next nonce, from the spender only.
class FakeChain implements StardustV2Chain, StardustSend {
  FakeChain({required this.token, required this.bridge, required this.signer, required this.address});
  final String token, bridge, signer;
  @override
  final String address;

  int block = 1000;
  final List<ChainLog> _logs = [];
  final Map<String, BigInt> balances = {}, nonces = {};
  final Set<String> used = {};
  final Map<String, int> receipts = {};
  final List<(String, String, List<int>)> _pool = [];
  final List<String> sent = [];
  bool refuseSends = false, pausedV1 = false;
  int _tx = 0;

  static final BigInt unit = BigInt.from(10).pow(18);
  static String _word(List<int> d, int i) => Eip712.hex0x(d.sublist(4 + 32 * i, 4 + 32 * i + 32));
  static BigInt _num(List<int> d, int i) => BigInt.parse(_word(d, i).substring(2), radix: 16);
  static String _addr(List<int> d, int i) => '0x${_word(d, i).substring(26)}';
  static List<int> _bytesAt(List<int> d, int head) {
    final off = _num(d, head).toInt();
    final len = BigInt.parse(Eip712.hex0x(d.sublist(4 + off, 4 + off + 32)).substring(2), radix: 16).toInt();
    return d.sublist(4 + off + 32, 4 + off + 32 + len);
  }

  static String topicOf(String a) => '0x${'0' * 24}${a.substring(2)}';
  static String data(List<BigInt> words) => Eip712.hex0x([for (final w in words) ...Eip712.uintWord(w)]);

  void log(String at, List<String> topics, String data, String tx) =>
      _logs.add(ChainLog(tx: tx, index: _logs.length, block: block, address: at, topics: topics, data: data));

  @override
  Future<String?> send(String to, List<int> data, int gas) async {
    if (refuseSends) return null;
    final tx = Eip712.hex0x(keccak256(utf8.encode('tx${_tx++}')));
    _pool.add((tx, to.toLowerCase(), data));
    sent.add(tx);
    return tx;
  }

  /// Takes every transaction sent into a new block.
  void mine() {
    block++;
    for (final (tx, to, d) in _pool) {
      receipts[tx] = _run(tx, to, d) ? 1 : 0;
    }
    _pool.clear();
  }

  /// [n] empty blocks.
  void deepen([int n = 3]) => block += n;

  bool _run(String tx, String to, List<int> d) {
    final sel = Eip712.hex0x(d.sublist(0, 4));
    if (to == bridge && sel == Eip712.hex0x(Abi.selector(Abi.claim))) {
      final v = Voucher(to: _addr(d, 0), amount: _num(d, 1), id: Eip712.unhex(_word(d, 2)), deadline: _num(d, 3).toInt());
      final sig = _bytesAt(d, 4);
      if (used.contains(_word(d, 2)) || Secp256k1.signerOfDigest(StardustV2.voucherDigest(v, 10143, bridge), sig) != signer) return false;
      used.add(_word(d, 2));
      balances[v.to] = (balances[v.to] ?? BigInt.zero) + v.amount;
      log(bridge, [StardustV2.claimedTopic, _word(d, 2), topicOf(v.to)], data([v.amount]), tx);
      log(token, [StardustV2.transferTopic, topicOf('0x${'0' * 40}'), topicOf(v.to)], data([v.amount]), tx);
      return true;
    }
    if (to != token) return false;
    final spend = sel == Eip712.hex0x(Abi.selector(Abi.spendWithSig));
    final from = _addr(d, 0);
    final amount = spend ? _num(d, 1) : _num(d, 2);
    final nonce = spend ? _num(d, 3) : _num(d, 3);
    final deadline = _num(d, 4).toInt();
    final sig = _bytesAt(d, 5);
    final digest = spend
        ? StardustV2Typed.spendDigest(10143, token, from: from, amount: amount, what: Eip712.unhex(_word(d, 2)), nonce: nonce.toInt(), deadline: deadline)
        : StardustV2Typed.transferDigest(10143, token, from: from, to: _addr(d, 1), amount: amount, nonce: nonce.toInt(), deadline: deadline);
    if (nonce != (nonces[from] ?? BigInt.zero) || Secp256k1.signerOfDigest(digest, sig) != from || (balances[from] ?? BigInt.zero) < amount) return false;
    nonces[from] = nonce + BigInt.one;
    balances[from] = balances[from]! - amount;
    if (spend) {
      log(token, [StardustV2.spentTopic, topicOf(from), _word(d, 2)], data([amount, nonce]), tx);
      log(token, [StardustV2.transferTopic, topicOf(from), topicOf('0x${'0' * 40}')], data([amount]), tx);
    } else {
      final to = _addr(d, 1);
      balances[to] = (balances[to] ?? BigInt.zero) + amount;
      log(token, [StardustV2.transferTopic, topicOf(from), topicOf(to)], data([amount]), tx);
      log(token, [StardustV2.transferredTopic, topicOf(from), topicOf(to)], data([amount, nonce]), tx);
    }
    return true;
  }

  @override
  Future<int?> head() async => block;

  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) async =>
      _logs.where((l) => l.block >= from && l.block <= to && addresses.contains(l.address) && topics.contains(l.topics.first)).toList();

  @override
  Future<int?> blockTime(int block) async => null;

  @override
  Future<int?> statusOf(String bridge, List<int> id, int block) async => null;

  @override
  Future<BigInt?> read(String to, List<int> data, {bool most = false, int? block}) async {
    final sel = Eip712.hex0x(data.sublist(0, 4));
    final who = data.length < 36 ? '' : '0x${Eip712.hex0x(data.sublist(4 + 12, 36)).substring(2)}';
    if (sel == Eip712.hex0x(Abi.selector('balanceOf(address)'))) return balances[who] ?? BigInt.zero;
    if (sel == Eip712.hex0x(Abi.selector('nonces(address)'))) return nonces[who] ?? BigInt.zero;
    if (sel == Eip712.hex0x(Abi.selector('totalSupply()'))) return balances.values.fold<BigInt>(BigInt.zero, (a, b) => a + b);
    if (sel == Eip712.hex0x(Abi.selector('paused()'))) return pausedV1 ? BigInt.one : BigInt.zero;
    return null;
  }

  @override
  Future<int?> receipt(String tx) async => receipts[tx];
}

class Paused implements StardustPause {
  int n = 0;
  @override
  Future<String?> pause() async {
    n++;
    return '0xpaused';
  }
}

/// The kinds, as handles.dart and vpn_authority.dart answer them, made small.
class Kinds implements StardustKinds {
  final List<String> got = [];
  final Map<String, String?> wallets;
  Kinds(this.wallets);
  @override
  SpendQuote quote(String id, Map<String, dynamic> j) {
    if (j['kind'] == 'shop') {
      final item = j['item'] as String;
      if (item == 'nope') return const SpendQuote.refused('item');
      return SpendQuote(kind: 'shop', n: 500, what: 'shop:$item', says: 'Shop: $item', same: 'shop:$item', keep: {'item': item});
    }
    final to = j['to'] as String;
    return SpendQuote(kind: 'send', n: j['n'] as int, what: 'send:${j['id']}', says: 'To $to', same: 'send:${j['id']}', toId: to, keep: {'to': to, 'id': j['id'], 'n': j['n']});
  }

  @override
  void done(String id, String kind, int n, Map<String, Object?> keep, {String? toWallet}) => got.add('$id $kind $n ${keep['item'] ?? keep['to']} ${toWallet ?? '-'}');
}

void main() {
  final signerKey = List<int>.generate(32, (i) => i + 1);
  final payerKey = List<int>.generate(32, (i) => i + 50);
  final aliceKey = List<int>.generate(32, (i) => i + 100);
  final bobKey = List<int>.generate(32, (i) => i + 150);
  final alice = Secp256k1.addressOfScalar(aliceKey), bob = Secp256k1.addressOfScalar(bobKey);
  const token = '0x5fbdb2315678afecb367f032d93f642f64180aa3', bridge = '0xe7f1725e7734ce288f8367e1bb143e90bb3f0512';

  late Directory dir;
  late FakeChain chain;
  late Map<String, String?> wallets;
  late Kinds kinds;
  late List<String> alarms;
  late Paused paused;
  late DateTime now;

  StardustV2 make() => StardustV2(
    config: StardustV2Config(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridge, signerKey: signerKey, payerKey: payerKey, fromBlock: 1000),
    chain: chain,
    payer: chain,
    walletOf: (id) => wallets[id],
    kinds: kinds,
    dataDir: dir,
    alarm: alarms.add,
    guardians: [paused],
    now: () => now,
    random: Random(7),
  )..load();

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stardust_v2');
    chain = FakeChain(token: token, bridge: bridge, signer: Secp256k1.addressOfScalar(signerKey), address: Secp256k1.addressOfScalar(payerKey));
    wallets = {'a': alice, 'b': bob, 'c': null};
    kinds = Kinds(wallets);
    alarms = [];
    paused = Paused();
    now = DateTime.utc(2026, 12, 10, 12);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Ticks, mines what was sent, and makes it final.
  Future<void> settle(StardustV2 v) async {
    await v.tick();
    chain.mine();
    await v.tick();
    chain.deepen();
    await v.tick();
  }

  List<int> sign(Map<String, Object?> typed, List<int> key) {
    final m = (typed['message'] as Map).cast<String, Object?>();
    final digest = typed['primaryType'] == 'Spend'
        ? StardustV2Typed.spendDigest(10143, token, from: m['from'] as String, amount: BigInt.parse(m['amount'] as String), what: Eip712.unhex(m['what'] as String), nonce: int.parse(m['nonce'] as String), deadline: m['deadline'] as int)
        : StardustV2Typed.transferDigest(10143, token, from: m['from'] as String, to: m['to'] as String, amount: BigInt.parse(m['amount'] as String), nonce: int.parse(m['nonce'] as String), deadline: m['deadline'] as int);
    return Secp256k1.signDigest(key, digest);
  }

  group('what the contracts check', () {
    test('the digests and signatures are the shared vectors (contracts/stardust/test/StardustV2.t.sol)', () {
      const k1 = '0x7e5f4552091a69125d5dfcb7b8c2659029395bdf', k2 = '0x2b5ad5c4795c026514f8317c7a215e218dccd6cf';
      final key1 = [...List.filled(31, 0), 1];
      expect(Eip712.hex0x(StardustV2Typed.domain(10143, token)), '0xa420ebacf65921e8ce726e65d5db62e138bff47b458ab0679f377e72abacc0b8');
      final what = keccak256(utf8.encode('shop:frame-galaxy'));
      expect(Eip712.hex0x(what), '0x63f4d7ce68b1caea0dccec27fafa9140e523059f66cc23a09d57293da558fb06');
      final spend = StardustV2Typed.spendDigest(10143, token, from: k1, amount: BigInt.from(250) * StardustV2.unit, what: what, nonce: 0, deadline: 1767225600);
      expect(Eip712.hex0x(spend), '0x3865ab0cd6b6225d6debdf3a62b19e0bc7dc5da6fb8d45095f87f6677f095547');
      expect(
        Eip712.hex0x(Secp256k1.signDigest(key1, spend)),
        '0x6d18c1f0e538c0e3f42ed1377656d3b873a8b5eb4e3b6d3e283bc84c24d2574c4f33c444ce5ff671ad785f568e2857d82be472b899382499fe2e4b11d480c0741b',
      );
      final send = StardustV2Typed.transferDigest(10143, token, from: k1, to: k2, amount: BigInt.from(100) * StardustV2.unit, nonce: 1, deadline: 1767225600);
      expect(Eip712.hex0x(send), '0xe586be3a60cd8d497f4a8fb3beb8ee79098281b98519b86d07d206e72faa7219');
      expect(
        Eip712.hex0x(Secp256k1.signDigest(key1, send)),
        '0x6ccb6b8601b48d9c8760517290b8e434153e54f99acf3a8c85f16fa8d4feec9d63057148ca2fad081262993fe426a63ac4e1b17a7a4624c2b4342ef04444759f1c',
      );
      // The v2 bridge's voucher vector: v1's voucher under domain version 2.
      final v = Voucher(to: k1, amount: BigInt.from(1000) * StardustV2.unit, id: List.filled(32, 1), deadline: 1767225600);
      expect(Eip712.hex0x(StardustV2.voucherDigest(v, 10143, token)), '0x53f1c9f7abc760d57bcfdf1650baf8eb284092b8ce0c26ae38b4395c4038e7ca');
      expect(Eip712.hex0x(v.digest(10143, token)), isNot('0x53f1c9f7abc760d57bcfdf1650baf8eb284092b8ce0c26ae38b4395c4038e7ca'), reason: 'v1\'s domain is version 1');
    });

    test('the calls are encoded as Solidity\'s ABI has them (cast calldata)', () {
      final key1 = [...List.filled(31, 0), 1];
      const k1 = '0x7e5f4552091a69125d5dfcb7b8c2659029395bdf', k2 = '0x2b5ad5c4795c026514f8317c7a215e218dccd6cf';
      List<int> u(int n) => Eip712.uintWord(BigInt.from(n));
      List<int> whole(int n) => Eip712.uintWord(BigInt.from(n) * StardustV2.unit);
      final claimSig = Eip712.unhex('0x33c44ba4dd82553a59dd22e6846f0e893d5eef5c9ee0f86c2b8b8c91fc85642f77859255664804733a3fc3e0de5935019fbba8f4850844aede21d0071d3e42e41c');
      expect(
        Eip712.hex0x(Abi.tupleAndBytes(Abi.claim, [Eip712.addressWord(k1), whole(1000), List.filled(32, 1), u(1767225600)], claimSig)),
        '0xcf5a14590000000000000000000000007e5f4552091a69125d5dfcb7b8c2659029395bdf00000000000000000000000000000000000000000000003635c9adc5dea000000101010101010101010101010101010101010101010101010101010101010101000000000000000000000000000000000000000000000000000000006955b90000000000000000000000000000000000000000000000000000000000000000a0000000000000000000000000000000000000000000000000000000000000004133c44ba4dd82553a59dd22e6846f0e893d5eef5c9ee0f86c2b8b8c91fc85642f77859255664804733a3fc3e0de5935019fbba8f4850844aede21d0071d3e42e41c00000000000000000000000000000000000000000000000000000000000000',
      );
      final what = keccak256(utf8.encode('shop:frame-galaxy'));
      final spendSig = Secp256k1.signDigest(key1, StardustV2Typed.spendDigest(10143, token, from: k1, amount: BigInt.from(250) * StardustV2.unit, what: what, nonce: 0, deadline: 1767225600));
      expect(
        Eip712.hex0x(Abi.tupleAndBytes(Abi.spendWithSig, [Eip712.addressWord(k1), whole(250), what, u(0), u(1767225600)], spendSig)),
        '0x59e9653e0000000000000000000000007e5f4552091a69125d5dfcb7b8c2659029395bdf00000000000000000000000000000000000000000000000d8d726b7177a8000063f4d7ce68b1caea0dccec27fafa9140e523059f66cc23a09d57293da558fb060000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000006955b90000000000000000000000000000000000000000000000000000000000000000c000000000000000000000000000000000000000000000000000000000000000416d18c1f0e538c0e3f42ed1377656d3b873a8b5eb4e3b6d3e283bc84c24d2574c4f33c444ce5ff671ad785f568e2857d82be472b899382499fe2e4b11d480c0741b00000000000000000000000000000000000000000000000000000000000000',
      );
      final sendSig = Secp256k1.signDigest(key1, StardustV2Typed.transferDigest(10143, token, from: k1, to: k2, amount: BigInt.from(100) * StardustV2.unit, nonce: 1, deadline: 1767225600));
      expect(
        Eip712.hex0x(Abi.tupleAndBytes(Abi.transferWithSig, [Eip712.addressWord(k1), Eip712.addressWord(k2), whole(100), u(1), u(1767225600)], sendSig)),
        '0x4b4687cc0000000000000000000000007e5f4552091a69125d5dfcb7b8c2659029395bdf0000000000000000000000002b5ad5c4795c026514f8317c7a215e218dccd6cf0000000000000000000000000000000000000000000000056bc75e2d631000000000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000006955b90000000000000000000000000000000000000000000000000000000000000000c000000000000000000000000000000000000000000000000000000000000000416ccb6b8601b48d9c8760517290b8e434153e54f99acf3a8c85f16fa8d4feec9d63057148ca2fad081262993fe426a63ac4e1b17a7a4624c2b4342ef04444759f1c00000000000000000000000000000000000000000000000000000000000000',
      );
    });
  });

  test('fresh: a balance never read is read before an answer over HTTP (POST /stardust/souls)', () async {
    final v = make();
    chain.balances[alice] = BigInt.from(62122) * StardustV2.unit;
    expect(v.usable('a'), 0, reason: 'nothing read yet');
    await v.fresh('a');
    expect(v.usable('a'), 62122);
    expect(v.said('a', 0)!['balance'], 62122);
    await v.fresh('nobody');
  });

  group('earning', () {
    test('what an account with a wallet earns is minted to it, split at maxPerClaim, and shown once final', () async {
      final v = make();
      expect(v.credit('a', 60000, 'A bounty', 'bounty'), isTrue);
      expect(v.said('a', 0)!['coming'], 60000);
      await settle(v);
      expect(chain.sent, hasLength(2), reason: '50,000 and 10,000');
      expect(chain.balances[alice], BigInt.from(60000) * StardustV2.unit);
      await v.refresh(alice);
      final said = v.said('a', 0)!;
      expect(said['balance'], 60000);
      expect(said['coming'], 0);
      expect(v.usable('a'), 60000);
      expect(alarms, isEmpty);
    });

    test('an account with no wallet keeps it here: credit says no, and it shows locked', () {
      final v = make();
      expect(v.credit('c', 100, 'A bounty', 'bounty'), isFalse);
      expect(v.said('c', 1300), containsPair('locked', 1300));
      expect(v.said('c', 1300), containsPair('wallet', null));
      expect(v.usable('c'), 0);
    });

    test('a relay\'s day waits its 30 days, and taken back before then is never minted', () async {
      final v = make();
      v.credit('a', 40, 'A relay day', 'earned', hold: const Duration(days: 30), ref: 'relay:x:1');
      v.credit('a', 40, 'A relay day', 'earned', hold: const Duration(days: 30), ref: 'relay:y:1');
      await settle(v);
      expect(chain.sent, isEmpty, reason: 'not yet');
      expect((v.said('a', 0)!['held'] as List).length, 2);
      expect(v.cancelHeld('a', 'relay:x'), 40);
      now = now.add(const Duration(days: 31));
      await settle(v);
      expect(chain.sent, hasLength(1));
      expect(chain.balances[alice], BigInt.from(40) * StardustV2.unit);
    });

    test('a claim that reverted is sent again; one never answered is sent again, and mints once', () async {
      final v = make();
      chain.refuseSends = true;
      v.credit('a', 10, 'x', 'bounty');
      await v.tick();
      expect(chain.sent, isEmpty);
      chain.refuseSends = false;
      now = now.add(const Duration(minutes: 2));
      await v.tick();
      expect(chain.sent, hasLength(1));
      // No receipt for a while: sent again, the same voucher. The chain mints it once.
      now = now.add(const Duration(minutes: 4));
      await v.tick();
      expect(chain.sent, hasLength(2));
      chain.mine();
      chain.deepen();
      await v.tick();
      expect(chain.balances[alice], BigInt.from(10) * StardustV2.unit);
      expect(chain.receipts.values.toList()..sort(), [0, 1]);
      expect(alarms, isEmpty);
    });
    test('a voucher kept signed under v1\'s domain (as on 2026-12-09) is signed again under v2\'s, and mints', () async {
      var v = make();
      chain.refuseSends = true;
      v.credit('a', 10, 'x', 'bounty');
      await v.tick();
      final file = File('${dir.path}/stardust_v2.json');
      final j = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final m = ((j['mints'] as List).single as Map).cast<String, Object?>();
      final kept = Voucher(to: m['to'] as String, amount: StardustV2.unit * BigInt.from(10), id: Eip712.unhex(m['id'] as String), deadline: m['deadline'] as int);
      m['sig'] = Eip712.hex0x(Secp256k1.signDigest(signerKey, kept.digest(10143, bridge)));
      file.writeAsStringSync(jsonEncode(j));
      v = make();
      chain.refuseSends = false;
      now = now.add(const Duration(minutes: 2));
      await settle(v);
      expect(chain.balances[alice], BigInt.from(10) * StardustV2.unit);
      expect(chain.receipts.values, [1]);
      expect(alarms, isEmpty);
    });
  });

  group('moving what was kept, as a wallet links', () {
    test('kept Stardust moves once: planned, taken where its count is still the planned one, minted', () async {
      final v = make();
      final kept = {'a': 1200, 'b': 300};
      var cleared = 0;
      MovePlan plan(String id) => MovePlan(kept[id] ?? 0, [if ((kept[id] ?? 0) > 0) MovePiece(kept[id]!)]);
      bool clear(String id, int total) {
        if (kept[id] != total) return false;
        kept[id] = 0;
        cleared++;
        return true;
      }

      expect(v.linked('a', alice, plan: plan, clear: clear), 1200);
      expect(v.linked('a', alice, plan: plan, clear: clear), 0, reason: 'nothing kept now');
      expect(cleared, 1);
      await settle(v);
      expect(chain.balances[alice], BigInt.from(1200) * StardustV2.unit);
      expect(v.movesOf('a').single['n'], 1200);
      // At start, every account with a wallet and Stardust kept is moved.
      expect(v.sweep({'a': alice, 'b': bob}, plan: plan, clear: clear), 1);
      await settle(v);
      expect(chain.balances[bob], BigInt.from(300) * StardustV2.unit);
    });

    test('a count that changed between the plan and the take is left for a person, and finished later', () async {
      final v = make();
      final kept = {'a': 500};
      MovePlan plan(String id) => MovePlan(kept[id]!, [MovePiece(kept[id]!)]);
      var refuse = true;
      bool clear(String id, int total) {
        if (refuse || kept[id] != total) return false;
        kept[id] = 0;
        return true;
      }

      expect(v.linked('a', alice, plan: plan, clear: clear), 0);
      expect(v.state['planned'], 1);
      // Planned already: linking again plans nothing more.
      expect(v.linked('a', alice, plan: plan, clear: clear), 0);
      refuse = false;
      // Read again after a restart, the plan written down is finished.
      final again = make();
      expect(again.sweep({'a': alice}, plan: plan, clear: clear), 1);
      expect(again.state['planned'], 0);
      await settle(again);
      expect(chain.balances[alice], BigInt.from(500) * StardustV2.unit);
    });

    test('held pieces of a move wait their dates; earnings waiting go to a wallet linked later', () async {
      final v = make();
      v.credit('a', 70, 'A relay day', 'earned', hold: const Duration(days: 30), ref: 'relay:z:1');
      final later = now.add(const Duration(days: 10)).millisecondsSinceEpoch;
      final kept = {'a': 100};
      v.linked('a', bob, plan: (id) => MovePlan(100, [const MovePiece(60), MovePiece(40, notBefore: later, ref: 'relay:q:1')]), clear: (id, t) => kept[id] == t);
      await settle(v);
      expect(chain.balances[bob], BigInt.from(60) * StardustV2.unit, reason: 'the free part at once, to the wallet linked now');
      now = now.add(const Duration(days: 31));
      await settle(v);
      expect(chain.balances[bob], BigInt.from(170) * StardustV2.unit);
      expect(chain.balances[alice], isNull);
    });
  });

  group('spending and sending', () {
    Future<StardustV2> funded() async {
      final v = make();
      v.credit('a', 2000, 'x', 'bounty');
      await settle(v);
      await v.refresh(alice);
      return v;
    }

    test('a shop spend: asked, signed by the wallet, submitted, the item theirs once final', () async {
      final v = await funded();
      final asked = await v.ask('a', {'kind': 'shop', 'item': 'np:galaxy'});
      expect(asked.error, isNull);
      final a = asked.answer!;
      final typed = (a['typed'] as Map).cast<String, Object?>();
      expect(typed['primaryType'], 'Spend');
      expect((typed['domain'] as Map)['verifyingContract'], token);
      final m = typed['message'] as Map;
      expect(m['from'], alice);
      expect(m['amount'], (BigInt.from(500) * StardustV2.unit).toString());
      expect(m['what'], Eip712.hex0x(keccak256(utf8.encode('shop:np:galaxy'))));
      // Asked again before it is signed: the same one.
      expect((await v.ask('a', {'kind': 'shop', 'item': 'np:galaxy'})).answer!['ask'], a['ask']);
      final s = await v.signed('a', a['ask'] as String, sign(typed, aliceKey));
      expect(s.error, isNull);
      expect(s.answer!['state'], 'sent');
      expect(v.usable('a'), 1500, reason: 'what is being spent is not spendable twice');
      expect(kinds.got, isEmpty);
      chain.mine();
      await v.tick();
      expect(kinds.got, isEmpty, reason: 'not final yet');
      chain.deepen();
      await v.tick();
      expect(kinds.got, ['a shop 500 np:galaxy -']);
      expect(v.spentOf('a', a['ask'] as String)!['state'], 'done');
      expect(chain.balances[alice], BigInt.from(1500) * StardustV2.unit);
      expect(alarms, isEmpty);
    });

    test('a signature not the wallet\'s, a spend of more than held, another\'s ask, and a late one are refused', () async {
      final v = await funded();
      expect((await v.ask('c', {'kind': 'shop', 'item': 'x'})).error, 'no_wallet');
      expect((await v.ask('a', {'kind': 'shop', 'item': 'nope'})).error, 'item');
      final a = (await v.ask('a', {'kind': 'shop', 'item': 'd:lotus'})).answer!;
      final typed = (a['typed'] as Map).cast<String, Object?>();
      expect((await v.signed('a', a['ask'] as String, sign(typed, bobKey))).error, 'bad_wallet');
      expect((await v.signed('b', a['ask'] as String, sign(typed, aliceKey))).error, 'bad_request');
      now = now.add(const Duration(minutes: 16));
      expect((await v.signed('a', a['ask'] as String, sign(typed, aliceKey))).error, 'expired');
      for (var i = 0; i < 4; i++) {
        final x = (await v.ask('a', {'kind': 'shop', 'item': 'x$i'})).answer!;
        await v.signed('a', x['ask'] as String, sign((x['typed'] as Map).cast(), aliceKey));
      }
      expect((await v.ask('a', {'kind': 'shop', 'item': 'x9'})).error, 'not_enough', reason: '2,000 less 2,000 signed');
      expect(chain.sent.length, 1 + 4);
    });

    test('two asked at once take the same nonce: the second signed after the first went is stale', () async {
      final v = await funded();
      final one = (await v.ask('a', {'kind': 'shop', 'item': 'one'})).answer!;
      final two = (await v.ask('a', {'kind': 'shop', 'item': 'two'})).answer!;
      expect(((one['typed'] as Map)['message'] as Map)['nonce'], ((two['typed'] as Map)['message'] as Map)['nonce']);
      expect((await v.signed('a', one['ask'] as String, sign((one['typed'] as Map).cast(), aliceKey))).error, isNull);
      expect((await v.signed('a', two['ask'] as String, sign((two['typed'] as Map).cast(), aliceKey))).error, 'stale');
      // Asked again now, it takes the next nonce and goes through.
      final three = (await v.ask('a', {'kind': 'shop', 'item': 'two'})).answer!;
      expect(((three['typed'] as Map)['message'] as Map)['nonce'], '1');
      expect((await v.signed('a', three['ask'] as String, sign((three['typed'] as Map).cast(), aliceKey))).error, isNull);
      await settle(v);
      expect(kinds.got, ['a shop 500 one -', 'a shop 500 two -']);
    });

    test('a send to a wallet is a Transfer; to someone with no wallet, a Spend kept for them', () async {
      final v = await funded();
      final id1 = 'a' * 32, id2 = 'b' * 32;
      final toBob = (await v.ask('a', {'kind': 'send', 'to': 'b', 'n': 40, 'id': id1})).answer!;
      expect((toBob['typed'] as Map)['primaryType'], 'Transfer');
      expect(((toBob['typed'] as Map)['message'] as Map)['to'], bob);
      await v.signed('a', toBob['ask'] as String, sign((toBob['typed'] as Map).cast(), aliceKey));
      await settle(v);
      final toCarol = (await v.ask('a', {'kind': 'send', 'to': 'c', 'n': 30, 'id': id2})).answer!;
      expect((toCarol['typed'] as Map)['primaryType'], 'Spend');
      expect(((toCarol['typed'] as Map)['message'] as Map)['what'], Eip712.hex0x(keccak256(utf8.encode('send:$id2'))));
      await v.signed('a', toCarol['ask'] as String, sign((toCarol['typed'] as Map).cast(), aliceKey));
      await settle(v);
      expect(kinds.got, ['a send 40 b $bob', 'a send 30 c -']);
      expect(chain.balances[bob], BigInt.from(40) * StardustV2.unit);
      expect(chain.balances[alice], BigInt.from(1930) * StardustV2.unit);
    });

    test('a spend that reverted is failed and said; its Stardust spendable again', () async {
      final v = await funded();
      final a = (await v.ask('a', {'kind': 'shop', 'item': 'np:galaxy'})).answer!;
      await v.signed('a', a['ask'] as String, sign((a['typed'] as Map).cast(), aliceKey));
      chain.balances[alice] = BigInt.zero; // moved away by the holder meanwhile
      chain.mine();
      await v.tick();
      expect(v.spentOf('a', a['ask'] as String)!['state'], 'failed');
      expect(kinds.got, isEmpty);
    });
  });

  group('the watcher', () {
    test('a claim this relay never signed stops v2 and pauses the contracts; resumed by a file', () async {
      final v = make();
      chain.block++;
      chain.log(bridge, [StardustV2.claimedTopic, '0x${'ab' * 32}', FakeChain.topicOf(bob)], FakeChain.data([StardustV2.unit]), '0xbad');
      chain.deepen();
      await v.tick();
      expect(v.stopped, contains('never signed'));
      expect(paused.n, 1);
      expect(alarms.first, contains('never signed'));
      expect((await v.ask('a', {'kind': 'shop', 'item': 'x'})).error, 'paused');
      expect(v.said('a', 0)!['paused'], isTrue);
      File('${dir.path}/stardust-v2-resume').writeAsStringSync('');
      await v.tick();
      expect(v.stopped, isNull);
      expect(paused.n, 1, reason: 'its alarm is not said twice');
    });

    test('a spend this relay never submitted stops v2', () async {
      final v = make();
      chain.block++;
      chain.log(token, [StardustV2.spentTopic, FakeChain.topicOf(alice), '0x${'00' * 32}'], FakeChain.data([StardustV2.unit, BigInt.zero]), '0xbad');
      chain.deepen();
      await v.tick();
      expect(v.stopped, contains('never submitted'));
    });
  });

  test('everything is kept: read again after a stop, a spend sent before it is finished', () async {
    var v = make();
    v.credit('a', 1000, 'x', 'bounty');
    await settle(v);
    await v.refresh(alice);
    final a = (await v.ask('a', {'kind': 'shop', 'item': 'np:galaxy'})).answer!;
    await v.signed('a', a['ask'] as String, sign((a['typed'] as Map).cast(), aliceKey));
    v.stop();
    v = make();
    chain.mine();
    chain.deepen();
    await v.tick();
    expect(kinds.got, ['a shop 500 np:galaxy -']);
    expect(alarms, isEmpty);
  });

  test('a file that can\'t be read leaves v2 off and the file as it is', () {
    File('${dir.path}/stardust_v2.json').writeAsStringSync('{"mints": [{"bad": 1}]}');
    final v = make();
    expect(v.broken, isTrue);
    expect(v.on, isFalse);
    expect(v.credit('a', 1, 'x', 'y'), isFalse);
    expect(File('${dir.path}/stardust_v2.json').readAsStringSync(), '{"mints": [{"bad": 1}]}');
  });

  group('with handles.dart', () {
    test('earnings mint for an account with a wallet, stay kept (locked) without; the old ways of spending say chain', () async {
      final h = Handles(dataDir: dir);
      final v = make();
      h.chainLedger = v;
      expect(h.giveBounty('a', 75, 'GMFB-1'), 0, reason: 'nothing kept here');
      expect(h.giveBounty('c', 75, 'GMFB-1'), 75, reason: 'kept, locked, until c links a wallet');
      h.creditFree('a', 25, 'unlocked', 'unlocked');
      h.earn('a', 10, 'A relay day', hold: const Duration(days: 30), ref: 'relay:r:1');
      await settle(v);
      expect(chain.balances[alice], BigInt.from(100) * StardustV2.unit);
      expect((v.said('a', 0)!['held'] as List).single['n'], 10);
      expect(h.clawback('a', 'relay:r', 'fake relay'), 10);
      expect(h.buy('c', 'np:galaxy').error, 'chain');
      expect(h.spendSouls('c', 10, 'VPN'), isNull);
      expect(h.sendSouls('c', 'a', 10, 'c' * 32).error, 'chain');
      // c links a wallet: its 75 moves.
      wallets['c'] = Secp256k1.addressOfScalar(List<int>.generate(32, (i) => i + 200));
      expect(v.linked('c', wallets['c']!, plan: h.planMove, clear: h.clearForMove), 75);
      expect(h.soulsOf('c'), 0);
      await settle(v);
      expect(chain.balances[wallets['c']], BigInt.from(75) * StardustV2.unit);
      expect(v.linked('c', wallets['c']!, plan: h.planMove, clear: h.clearForMove), 0, reason: 'once');
    });

    test('the shop\'s quote and delivery', () {
      final h = Handles(dataDir: dir);
      expect(h.shopQuote('a', {'item': 'np:galaxy'}).n, 5000);
      expect(h.shopQuote('a', {'item': 'np:galaxy-2'}).error, 'needs');
      expect(h.shopQuote('a', {'item': 'zz:what'}).error, 'item');
      h.shopBought('a', 5000, 'np:galaxy');
      expect(h.ownedOf('a'), ['np:galaxy']);
      expect(h.shopQuote('a', {'item': 'np:galaxy'}).error, 'owned');
      expect(h.shopQuote('a', {'item': 'np:galaxy-2'}).n, 1000);
    });
  });
}
