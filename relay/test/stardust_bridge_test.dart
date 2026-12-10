import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/stardust_bridge.dart';
import 'package:ghost_relay/stardust_buckets.dart';
import 'package:test/test.dart';

/// A chain the tests write: its head, its logs, its blocks' times, and what the bridge says of each voucher.
class FakeChain implements StardustChain {
  int? headNow = 0;
  final List<ChainLog> all = [];
  final Map<String, int> status = {};
  final List<String> askedBridges = [];
  int Function(int block) timeOf = (b) => 0;

  @override
  Future<int?> head() async => headNow;

  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) async => [
    for (final l in all)
      if (l.block >= from && l.block <= to && addresses.contains(l.address.toLowerCase()) && topics.contains(l.topics.first)) l,
  ];

  @override
  Future<int?> blockTime(int block) async => timeOf(block);

  @override
  Future<int?> statusOf(String bridge, List<int> id, int block) async {
    askedBridges.add(bridge);
    return status[Eip712.hex0x(id)];
  }
}

/// Someone's hub key, signing as the app does.
class _Key {
  _Key(int n) : scalar = List.generate(32, (i) => (n * 37 + i * 11 + 7) & 0xff) {
    public = P256.publicOf(scalar);
    id = FilesRoster.idOf(public);
  }
  final List<int> scalar;
  late final List<int> public;
  late final String id;
  int _nonce = 1;

  Map<String, String> signed(String path, List<int> body, int time) {
    final words = StardustBridge.signedWords(path, time, hexOf(sha256(body)));
    final nonce = sha256([...scalar, _nonce++, ...utf8.encode(words)]);
    return {'x-ghost-key': base64Encode(public), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(P256.sign(scalar, utf8.encode(words), nonce))};
  }
}

String word(BigInt v) => Eip712.hex0x(Eip712.uintWord(v));

void main() {
  const token = '0x00000000000000000000000000000000000000aa', bridgeAt = '0x00000000000000000000000000000000000000bb';
  final signerKey = keccak256(utf8.encode('stardust signer'));
  final walletKey = keccak256(utf8.encode('maya wallet'));
  final wallet = Secp256k1.addressOfScalar(walletKey);
  final unit = BigInt.from(10).pow(18);

  test('the shared voucher vector (the app and the contract are held to the same digest)', () {
    final v = Voucher(to: '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf', amount: BigInt.from(1000) * unit, id: List.filled(32, 1), deadline: 1767225600);
    final typeHash = Eip712.hex0x(Eip712.typeHash(Voucher.type));
    final domain = Eip712.hex0x(Voucher.domain(10143, '0x5FbDB2315678afecb367f032d93F642f64180aa3'));
    final digest = Eip712.hex0x(v.digest(10143, '0x5FbDB2315678afecb367f032d93F642f64180aa3'));
    expect(typeHash, '0x${hexOf(keccak256(utf8.encode('Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)')))}');
    expect((typeHash, domain, digest), (vector.typeHash, vector.domain, vector.digest));
    // The app's own signing (pointycastle, RFC 6979) of the same digest with the key 2 gives this; so must the relay's.
    final two = List<int>.generate(32, (i) => i == 31 ? 2 : 0);
    final sig = Secp256k1.signDigest(two, v.digest(10143, '0x5FbDB2315678afecb367f032d93F642f64180aa3'));
    expect(Eip712.hex0x(sig), '0x8a0dbcd3d8dc39bbef014b7046b1685339124164bfb5ddb73a8e6b137f35cec02c760ae992945ec1bb3e462c3c33d513d418ea5b0896568f77f86673ccd956091b');
    expect(Secp256k1.signerOfDigest(v.digest(10143, '0x5FbDB2315678afecb367f032d93F642f64180aa3'), sig), '0x2b5ad5c4795c026514f8317c7a215e218dccd6cf');
  });

  group('withdrawing and depositing', () {
    late Directory dir;
    late DateTime clock;
    late Handles handles;
    late StardustBuckets buckets;
    late StardustBridge bridge;
    late FakeChain chain;
    final phones = <String, String>{};
    final since = <String, DateTime>{};
    final alarms = <String>[];
    final maya = 'a' * 32, kevin = 'b' * 32;
    var asks = 0;
    String ask() => (++asks).toRadixString(16).padLeft(32, '0');

    var waitFree = 0;
    StardustBridge open() => StardustBridge(
      config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey, dailyCap: 30000, walletWaitFree: waitFree),
      chain: chain,
      dataDir: dir,
      soulsOf: handles.soulsOf,
      freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
      takeFree: handles.takeFree,
      creditFree: handles.creditFree,
      phoneKeyOf: (id) => phones[id],
      whoOf: (id) => phones[id] == null ? null : 'phone|${phones[id]}',
      sinceOf: (id) => since[id],
      alarm: alarms.add,
      now: () => clock,
    )..load();

    String linkSig(String id, int at) => Eip712.hex0x(Secp256k1.sign(walletKey, utf8.encode(StardustBridge.linkWords(wallet, id, at)), keccak256(utf8.encode('n$at'))));

    setUp(() {
      dir = Directory.systemTemp.createTempSync('stardust_bridge_test');
      clock = DateTime.utc(2026, 12, 8, 12);
      handles = Handles(dataDir: dir, now: () => clock)..load();
      buckets = StardustBuckets(dataDir: dir, now: () => clock)..load();
      handles.buckets = buckets;
      chain = FakeChain();
      phones.clear();
      since.clear();
      alarms.clear();
      bridge = open();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    /// Maya, ready to withdraw: a wallet linked a week ago, an account a month old, a verified number, 20,000 free.
    void ready() {
      final at = clock.millisecondsSinceEpoch;
      expect(bridge.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at))), isNull);
      since[maya] = clock;
      clock = clock.add(const Duration(days: 30));
      phones[maya] = 'p1';
      handles.creditFree(maya, 20000, 'From the chain', 'chain');
    }

    test('the next accounts to link a wallet, as many as GHOST_STARDUST_WALLET_WAIT_FREE says, need not wait the week; nothing else changes, and it is kept', () {
      waitFree = 1;
      addTearDown(() => waitFree = 0);
      bridge = open();
      since[maya] = clock.subtract(const Duration(days: 30));
      phones[maya] = 'p1';
      handles.creditFree(maya, 20000, 'From the chain', 'chain');
      final at = clock.millisecondsSinceEpoch;
      expect(bridge.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at))), isNull);
      expect(bridge.waitFree(maya), isTrue);
      expect(bridge.info()['rules'], containsPair('walletWaitFreeLeft', 0));
      expect(bridge.withdraw(maya, 1000, ask()).error, isNull, reason: 'no week to wait');
      // The one place was Maya's: Kevin, next, waits the week.
      since[kevin] = clock.subtract(const Duration(days: 30));
      phones[kevin] = 'p2';
      handles.creditFree(kevin, 20000, 'From the chain', 'chain');
      final otherKey = [...List<int>.filled(31, 0), 7];
      final other = Secp256k1.addressOfScalar(otherKey);
      expect(bridge.waitFree(kevin), isFalse);
      expect(bridge.link(kevin, other, at, Eip712.unhex(Eip712.hex0x(Secp256k1.sign(otherKey, utf8.encode(StardustBridge.linkWords(other, kevin, at)), keccak256(utf8.encode('k$at')))))), isNull);
      expect(bridge.withdraw(kevin, 1000, ask()).error, 'wallet_new');
      // The account age still holds for one let off.
      since[maya] = clock;
      expect(bridge.withdraw(maya, 1000, ask()).error, 'young');
      // Kept across a restart.
      expect(open().waitFree(maya), isTrue);
    });

    test('each rule refuses in turn, and then a voucher the bridge would take', () {
      expect(bridge.withdraw(maya, 1000, ask()).error, 'no_wallet');
      final at = clock.millisecondsSinceEpoch;
      expect(bridge.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at - 1))), 'bad_wallet');
      expect(bridge.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at))), isNull);
      expect(bridge.link(kevin, wallet, at, Eip712.unhex(linkSig(kevin, at))), 'bad_wallet', reason: 'one wallet is one person\'s');
      expect(bridge.withdraw(maya, 1000, ask()).error, 'wallet_new');
      clock = clock.add(const Duration(days: 7));
      expect(bridge.withdraw(maya, 1000, ask()).error, 'young');
      since[maya] = clock.subtract(const Duration(days: 30));
      expect(bridge.withdraw(maya, 1000, ask()).error, 'no_phone');
      phones[maya] = 'p1';
      expect(bridge.withdraw(maya, 999, ask()).error, 'amount');
      expect(bridge.withdraw(maya, 50001, ask()).error, 'amount');
      handles.giveBounty(maya, 5000, 'A bug found');
      expect(bridge.withdraw(maya, 1000, ask()).error, 'not_free', reason: 'a gift stays in the app');
      handles.creditFree(maya, 1500, 'From the chain', 'chain');

      final done = bridge.withdraw(maya, 1000, ask());
      expect(done.error, isNull);
      final v = done.voucher!;
      expect(handles.soulsOf(maya), 5500);
      expect((v['to'], v['amount'], v['chain'], v['bridge'], v['n']), (wallet, (BigInt.from(1000) * unit).toString(), 10143, bridgeAt, 1000));
      final voucher = Voucher(to: v['to'] as String, amount: BigInt.parse(v['amount'] as String), id: Eip712.unhex(v['id'] as String), deadline: v['deadline'] as int);
      expect(voucher.deadline, clock.add(const Duration(hours: 24)).millisecondsSinceEpoch ~/ 1000);
      expect(Secp256k1.signerOfDigest(voucher.digest(10143, bridgeAt), Eip712.unhex(v['sig'] as String)), bridge.signer);
      expect(bridge.withdraw(maya, 1000, ask()).error, 'not_free', reason: '500 free is left');
    });

    test('asked again with the same name, the same voucher and nothing more taken', () {
      ready();
      final a = ask();
      final first = bridge.withdraw(maya, 2000, a);
      final again = bridge.withdraw(maya, 2000, a);
      expect(again.again, isTrue);
      expect(again.voucher!['id'], first.voucher!['id']);
      expect(handles.soulsOf(maya), 18000);
      expect(bridge.withdraw(maya, 3000, a).error, 'ask_used');
    });

    test('limits: a day and 30 days, counted by the person and not their key', () {
      ready();
      handles.creditFree(maya, 30000, 'From the chain', 'chain');
      expect(bridge.withdraw(maya, 10000, ask()).error, isNull);
      expect(bridge.withdraw(maya, 1000, ask()).error, 'day_limit');
      // Kevin's key proved the same number: the same someone, so his withdrawals count with hers.
      final kevinKey = keccak256(utf8.encode('kevin wallet'));
      final other = Secp256k1.addressOfScalar(kevinKey);
      final at = clock.millisecondsSinceEpoch;
      expect(bridge.link(kevin, other, at, Secp256k1.sign(kevinKey, utf8.encode(StardustBridge.linkWords(other, kevin, at)), keccak256(utf8.encode('k')))), isNull);
      since[kevin] = DateTime.utc(2026, 1, 1);
      phones[kevin] = 'p1';
      handles.creditFree(kevin, 5000, 'From the chain', 'chain');
      clock = clock.add(const Duration(days: 7));
      expect(bridge.withdraw(kevin, 1000, ask()).error, isNull);
      for (var day = 1; day <= 3; day++) {
        clock = clock.add(const Duration(days: 1));
        expect(bridge.withdraw(maya, 10000, ask()).error, isNull);
      }
      // 41,000 in 30 days: 10,000 more would pass 50,000.
      clock = clock.add(const Duration(days: 1));
      expect(bridge.withdraw(maya, 10000, ask()).error, 'month_limit');
      expect(bridge.withdraw(maya, 9000, ask()).error, isNull);
    });

    test('a new number on the same account starts no limit over', () {
      ready();
      handles.creditFree(maya, 30000, 'From the chain', 'chain');
      expect(bridge.withdraw(maya, 10000, ask()).error, isNull);
      phones[maya] = 'p2';
      expect(bridge.withdraw(maya, 1000, ask()).error, 'day_limit', reason: 'the account withdrew today, whatever its number now');
    });

    test('a number verified less than a month ago doesn\'t withdraw', () {
      final verified = <String, DateTime>{};
      final aged = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey),
        chain: chain,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => phones[id],
        whoOf: (id) => phones[id] == null ? null : 'phone|${phones[id]}',
        sinceOf: (id) => since[id],
        phoneSinceOf: (id) => verified[id],
        now: () => clock,
      );
      final at = clock.millisecondsSinceEpoch;
      expect(aged.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at))), isNull);
      since[maya] = clock;
      clock = clock.add(const Duration(days: 30));
      phones[maya] = 'p1';
      verified[maya] = clock.subtract(const Duration(days: 2));
      handles.creditFree(maya, 5000, 'From the chain', 'chain');
      expect(aged.withdraw(maya, 1000, ask()).error, 'phone_new');
      clock = clock.add(const Duration(days: 28));
      expect(aged.withdraw(maya, 1000, ask()).error, isNull);
    });

    test('everyone\'s day is capped as the contract caps it', () {
      ready();
      handles.creditFree(maya, 30000, 'From the chain', 'chain');
      final cap = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey, dailyCap: 5000),
        chain: chain,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => phones[id],
        whoOf: (id) => null,
        sinceOf: (id) => since[id],
        now: () => clock,
      );
      final at = clock.millisecondsSinceEpoch;
      expect(cap.link(maya, wallet, at, Eip712.unhex(linkSig(maya, at))), isNull);
      clock = clock.add(const Duration(days: 7));
      expect(cap.withdraw(maya, 5000, ask()).error, isNull);
      expect(cap.withdraw(maya, 1000, ask()).error, 'all_today');
    });

    test('a move to new keys stops withdrawing for three days; a blocked wallet never', () {
      ready();
      bridge.moved(maya, kevin);
      handles.moveKept(maya, kevin);
      since[kevin] = since[maya]!;
      phones[kevin] = 'p1';
      expect(bridge.walletOf(kevin), wallet);
      expect(bridge.withdraw(kevin, 1000, ask()).error, 'moved');
      clock = clock.add(const Duration(hours: 73));
      expect(bridge.withdraw(kevin, 1000, ask()).error, isNull);

      // A thief's new key linked its own wallet a week ago, then took an account with none: its wallet waits again.
      final thief = 'c' * 32, victim = 'd' * 32;
      final thiefKey = keccak256(utf8.encode('thief wallet'));
      final thiefWallet = Secp256k1.addressOfScalar(thiefKey);
      final t0 = clock.millisecondsSinceEpoch;
      expect(
        bridge.link(
          thief,
          thiefWallet,
          t0,
          Secp256k1.sign(thiefKey, utf8.encode(StardustBridge.linkWords(thiefWallet, thief, t0)), keccak256(utf8.encode('t'))),
        ),
        isNull,
      );
      clock = clock.add(const Duration(days: 8));
      bridge.moved(victim, thief);
      since[thief] = DateTime.utc(2026, 1, 1);
      phones[thief] = 'p9';
      handles.creditFree(thief, 5000, 'From the chain', 'chain');
      clock = clock.add(const Duration(hours: 73));
      expect(bridge.withdraw(thief, 1000, ask()).error, 'wallet_new');

      final blocked = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey, blocked: {wallet}),
        chain: chain,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => phones[id],
        whoOf: (id) => null,
        sinceOf: (id) => since[id],
        now: () => clock,
      );
      final at = clock.millisecondsSinceEpoch;
      expect(blocked.link(kevin, wallet, at, Eip712.unhex(linkSig(kevin, at))), isNull);
      clock = clock.add(const Duration(days: 8));
      expect(blocked.withdraw(kevin, 1000, ask()).error, 'blocked');
    });

    ChainLog deposit(String code, BigInt amount, int block, {int index = 0, String tx = '0x01'}) => ChainLog(
      tx: tx,
      index: index,
      block: block,
      address: token,
      topics: [StardustBridge.sentToAppTopic, word(BigInt.parse(wallet.substring(2), radix: 16)), code],
      data: word(amount),
    );

    test('a deposit is credited free once it is final, once; a code nobody was given is kept aside', () async {
      final c = bridge.code(maya)!;
      final code = c['code'] as String;
      chain.all.add(deposit(code, BigInt.from(500) * unit, 10));
      chain.all.add(deposit('0x${'ee' * 32}', BigInt.from(7) * unit, 10, index: 1));
      chain.all.add(deposit(code, BigInt.from(5) * unit + BigInt.one, 11, index: 0, tx: '0x02'));
      chain.headNow = 12;
      await bridge.tick();
      expect(handles.soulsOf(maya), 0, reason: 'three blocks must stand on it');
      chain.headNow = 14;
      await bridge.tick();
      expect(handles.soulsOf(maya), 500);
      expect(buckets.freeOf(maya, 500), 500);
      expect(bridge.unknown.length, 2, reason: 'an unknown code, and a part of a whole Stardust');
      // Read again (a restart that lost where it was): not credited twice.
      final again = open();
      await again.tick();
      expect(handles.soulsOf(maya), 500);
      final fresh = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey),
        chain: chain,
        dataDir: dir,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => null,
        whoOf: (id) => null,
        sinceOf: (id) => null,
        now: () => clock,
      )..load();
      await fresh.tick();
      expect(handles.soulsOf(maya), 500);
      // Five codes open at most.
      for (var i = 0; i < 4; i++) {
        expect(bridge.code(maya), isNotNull);
      }
      expect(bridge.code(maya), isNull);
    });

    test('a voucher not claimed is given back only once a final block\'s time is past its deadline and the bridge says unused', () async {
      ready();
      final a = bridge.withdraw(maya, 1000, ask()).voucher!;
      final b = bridge.withdraw(maya, 2000, ask()).voucher!;
      expect(handles.soulsOf(maya), 17000);
      chain.headNow = 100;
      chain.status[a['id'] as String] = StardustBridge.openStatus;
      chain.status[b['id'] as String] = StardustBridge.claimedStatus;
      final deadline = a['deadline'] as int;
      chain.timeOf = (block) => deadline;
      clock = clock.add(const Duration(hours: 25));
      await bridge.tick();
      expect(handles.soulsOf(maya), 17000, reason: 'the chain\'s own time is not past the deadline yet');
      chain.timeOf = (block) => deadline + 1;
      await bridge.tick();
      expect(handles.soulsOf(maya), 18000);
      final states = {for (final v in bridge.vouchersOf(maya)) v['id']: v['state']};
      expect(states[a['id']], 'returned');
      expect(states[b['id']], 'claimed');
      await bridge.tick();
      expect(handles.soulsOf(maya), 18000, reason: 'given back once');
      expect(chain.askedBridges.toSet(), {bridgeAt});
    });

    test('a voucher of a bridge the relay has since moved from is settled with that bridge, and cancelled is given back', () async {
      ready();
      final a = bridge.withdraw(maya, 1000, ask()).voucher!;
      bridge.stop();
      const next = '0x00000000000000000000000000000000000000cc';
      final moved = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: next, signerKey: signerKey),
        chain: chain,
        dataDir: dir,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => phones[id],
        whoOf: (id) => null,
        sinceOf: (id) => since[id],
        now: () => clock,
      )..load();
      expect(moved.vouchersOf(maya).single['bridge'], bridgeAt);
      chain.headNow = 100;
      chain.status[a['id'] as String] = StardustBridge.cancelledStatus;
      chain.timeOf = (block) => (a['deadline'] as int) + 1;
      clock = clock.add(const Duration(hours: 25));
      await moved.tick();
      expect(chain.askedBridges, [bridgeAt]);
      expect(handles.soulsOf(maya), 20000);
    });

    test('a file that can\'t be read leaves the bridge off and the file as it was', () async {
      ready();
      bridge.withdraw(maya, 1000, ask());
      bridge.stop();
      final file = File('${dir.path}/stardust_bridge.json');
      final kept = file.readAsStringSync().replaceFirst('"credited":[', '"credited":[7,');
      file.writeAsStringSync(kept);
      final broken = open();
      expect(broken.broken, isTrue);
      expect(broken.withdraw(maya, 1000, ask()).error, 'paused');
      await broken.tick();
      broken.stop();
      expect(file.readAsStringSync(), kept);
    });

    test('a voucher cancelled on the chain is given back once that is final', () async {
      ready();
      final a = bridge.withdraw(maya, 1000, ask()).voucher!;
      expect(handles.soulsOf(maya), 19000);
      chain.all.add(ChainLog(tx: '0x09', index: 0, block: 7, address: bridgeAt, topics: [StardustBridge.cancelledTopic, a['id'] as String], data: '0x'));
      chain.headNow = 9;
      await bridge.tick();
      expect(handles.soulsOf(maya), 19000, reason: 'not three blocks deep yet');
      chain.headNow = 10;
      await bridge.tick();
      expect(handles.soulsOf(maya), 20000);
      expect(bridge.vouchersOf(maya).single['state'], 'returned');
      chain.headNow = 20;
      await bridge.tick();
      expect(handles.soulsOf(maya), 20000);
    });

    ChainLog claimed(String id, int block, {String? to, int n = 1000}) => ChainLog(
      tx: '0x0$block',
      index: 0,
      block: block,
      address: bridgeAt,
      topics: [StardustBridge.claimedTopic, id, word(BigInt.parse((to ?? wallet).substring(2), radix: 16))],
      data: word(BigInt.from(n) * unit),
    );

    test('a claim this relay never signed sounds the alarm and stops it here, until it is resumed', () async {
      ready();
      final a = bridge.withdraw(maya, 1000, ask()).voucher!;
      final code = bridge.code(maya)!['code'] as String;
      chain.all.add(claimed(a['id'] as String, 5));
      chain.all.add(claimed('0x${'cd' * 32}', 6));
      chain.all.add(deposit(code, BigInt.from(300) * unit, 7));
      chain.headNow = 20;
      await bridge.tick();
      expect(bridge.vouchersOf(maya).single['state'], 'claimed');
      expect(alarms.single, contains('never signed'));
      expect(bridge.stopped, contains('never signed'));
      expect(handles.soulsOf(maya), 19000, reason: 'nothing after the alarm is read: the deposit waits');
      expect(bridge.withdraw(maya, 1000, ask()).error, 'paused');
      await bridge.tick();
      expect(alarms, hasLength(1));
      // Kept stopped across a restart.
      expect(open().stopped, isNotNull);

      File('${dir.path}/stardust-resume').writeAsStringSync('');
      await bridge.tick();
      expect(bridge.stopped, isNull);
      expect(File('${dir.path}/stardust-resume').existsSync(), isFalse);
      expect(alarms, hasLength(1), reason: 'the same claim read again says nothing again');
      expect(handles.soulsOf(maya), 19300, reason: 'the deposit after it is credited once it goes on');
      expect(bridge.withdraw(maya, 1000, ask()).error, isNull);
    });

    test('a claim of a voucher signed here, for another wallet or amount, sounds the alarm', () async {
      ready();
      final a = bridge.withdraw(maya, 1000, ask()).voucher!;
      final b = bridge.withdraw(maya, 2000, ask()).voucher!;
      chain.all.add(claimed(a['id'] as String, 5, to: '0x${'ab' * 20}'));
      chain.headNow = 20;
      await bridge.tick();
      expect(alarms.single, contains('another wallet or amount'));
      chain.all.clear();
      File('${dir.path}/stardust-resume').writeAsStringSync('');
      chain.all.add(claimed(b['id'] as String, 9, n: 50000));
      chain.headNow = 30;
      await bridge.tick();
      expect(alarms, hasLength(2));
      expect(alarms.last, contains('another wallet or amount'));
    });

    test('an alarm pauses the contract where the relay holds the guardian key', () async {
      final paused = <String>[];
      final guarded = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: token, bridge: bridgeAt, signerKey: signerKey),
        chain: chain,
        soulsOf: handles.soulsOf,
        freeOf: (id) => buckets.freeOf(id, handles.soulsOf(id)),
        takeFree: handles.takeFree,
        creditFree: handles.creditFree,
        phoneKeyOf: (id) => phones[id],
        whoOf: (id) => null,
        sinceOf: (id) => since[id],
        alarm: alarms.add,
        guardian: _Pause(paused),
        now: () => clock,
      );
      chain.all.add(claimed('0x${'cd' * 32}', 6));
      chain.headNow = 20;
      await guarded.tick();
      await Future<void>.delayed(Duration.zero);
      expect(paused, ['pause']);
      expect(alarms.last, contains('paused with the guardian key (tx 0xfeed)'));
    });

    test('over HTTP: the rules for anyone, a code and the list for the signed', () async {
      final relay = Relay(stardust: bridge);
      final port = await relay.start(host: '127.0.0.1', port: 0);
      final http = HttpClient();
      try {
        Future<(int, Map)> post(String path, Map body, _Key who) async {
          final bytes = utf8.encode(jsonEncode(body));
          final req = await http.postUrl(Uri.parse('http://127.0.0.1:$port$path'));
          who.signed(path, bytes, DateTime.now().millisecondsSinceEpoch).forEach(req.headers.set);
          req.add(bytes);
          final res = await req.close();
          return (res.statusCode, jsonDecode(await res.transform(utf8.decoder).join()) as Map);
        }

        final info = await http.getUrl(Uri.parse('http://127.0.0.1:$port/stardust')).then((r) => r.close());
        final rules = jsonDecode(await info.transform(utf8.decoder).join()) as Map;
        expect((rules['chain'], rules['token'], rules['signer']), (10143, token, bridge.signer));

        final me = _Key(1);
        clock = DateTime.now();
        final (s0, no) = await post('/stardust/code', {}, me);
        expect((s0, no['error']), (403, 'no_name'), reason: 'a code is for someone with a username');
        since[me.id] = clock;
        final (s1, c) = await post('/stardust/code', {}, me);
        expect((s1, c['ok']), (200, true));
        expect(c['code'], matches(RegExp(r'^0x[0-9a-f]{64}$')));
        final (s2, w) = await post('/stardust/withdraw', {'n': 1000, 'ask': ask()}, me);
        expect((s2, w['error']), (409, 'no_wallet'));
        final (s3, l) = await post('/stardust/list', {}, me);
        expect((s3, l['wallet']), (200, null));
        expect(l['vouchers'], isEmpty);
        // The souls message, asked over HTTP by an app on another of Uplink's relays: off until handles says it.
        final (s4, off) = await post('/stardust/souls', {}, me);
        expect((s4, off['error']), (404, 'off'));
        bridge.soulsSaid = (id) async => {'n': id == me.id ? 62122 : 0, 'special': ['alpha']};
        final (s5, souls) = await post('/stardust/souls', {}, me);
        expect((s5, souls['ok'], souls['n'], (souls['special'] as List).join()), (200, true, 62122, 'alpha'));
        final (s6, other) = await post('/stardust/souls', {}, _Key(2));
        expect((s6, other['n']), (200, 0), reason: 'each asker is told only their own');
      } finally {
        http.close(force: true);
        await relay.stop();
      }
    });
  });

  group('RpcChain', () {
    test('takes only what every RPC says: the same logs or none, the lowest head, statusOf where they agree', () async {
      Map<String, Object?> log(String tx) => {'transactionHash': tx, 'logIndex': '0x0', 'blockNumber': '0x5', 'address': token, 'topics': [StardustBridge.sentToAppTopic], 'data': '0x01'};
      final said = <String, Map<String, Object?>>{
        'a': {'eth_blockNumber': '0x10', 'eth_getLogs': [log('0x01'), log('0x02')], 'eth_call': '0x${'0' * 63}1', 'eth_getBlockByNumber': {'timestamp': '0x64'}},
        'b': {'eth_blockNumber': '0x0f', 'eth_getLogs': [log('0x02'), log('0x03')], 'eth_call': '0x${'0' * 64}', 'eth_getBlockByNumber': {'timestamp': '0x64'}},
        'c': {'eth_blockNumber': '0x0f', 'eth_getLogs': [log('0x02'), log('0x01')], 'eth_call': '0x${'0' * 63}2', 'eth_getBlockByNumber': {'timestamp': '0x64'}},
      };
      final chain = RpcChain(['a', 'b'], post: (url, body) async => said[url]![body['method']]);
      expect(await chain.head(), 15);
      expect(await chain.logs(0, 9, [token], [StardustBridge.sentToAppTopic]), isNull, reason: 'they differ: read again later, not read past');
      final ac = RpcChain(['a', 'c'], post: (url, body) async => said[url]![body['method']]);
      expect([for (final l in (await ac.logs(0, 9, [token], [StardustBridge.sentToAppTopic]))!) l.tx], ['0x01', '0x02']);
      expect(await chain.statusOf(bridgeAt, List.filled(32, 0), 5), isNull);
      expect(await chain.blockTime(5), 100);
      expect(
        await RpcChain(['a'], post: (url, body) async => said[url]![body['method']]).statusOf(bridgeAt, List.filled(32, 0), 5),
        StardustBridge.claimedStatus,
      );
      expect(
        await RpcChain(['c'], post: (url, body) async => said[url]![body['method']]).statusOf(bridgeAt, List.filled(32, 0), 5),
        StardustBridge.cancelledStatus,
      );
      final broken = RpcChain(['a', 'b'], post: (url, body) async => url == 'b' ? null : said[url]![body['method']]);
      expect(await broken.logs(0, 9, [token], [StardustBridge.sentToAppTopic]), isNull);
    });

    test('statusOf asks the bridge by its selector', () {
      expect(RpcChain.statusOfSelector, '0x${hexOf(keccak256(utf8.encode('statusOf(bytes32)')).sublist(0, 4))}');
    });
  });

  group('StardustConfig', () {
    test('off without the block the contracts were deployed in; 100 blocks a query by default, as Monad allows', () async {
      final dir = Directory.systemTemp.createTempSync('stardust_config');
      addTearDown(() => dir.deleteSync(recursive: true));
      final keyFile = File('${dir.path}/signer.key')..writeAsStringSync('0x${'11' * 32}\n');
      final env = {
        'GHOST_STARDUST_TOKEN': token,
        'GHOST_STARDUST_BRIDGE': bridgeAt,
        'GHOST_STARDUST_RPC': 'https://testnet-rpc.monad.xyz',
        'GHOST_STARDUST_SIGNER_KEY_FILE': keyFile.path,
      };
      expect(StardustConfig.from(env), isNull, reason: 'read from block 0, Monad takes days to reach the present');
      expect(StardustConfig.from({...env, 'GHOST_STARDUST_FROM_BLOCK': '0'}), isNull);
      final config = StardustConfig.from({...env, 'GHOST_STARDUST_FROM_BLOCK': '86456836'})!;
      expect(config.fromBlock, 86456836);
      expect(config.window, 100);
      expect(StardustConfig.from({...env, 'GHOST_STARDUST_FROM_BLOCK': '5', 'GHOST_STARDUST_WINDOW': '2000'})!.window, 2000);

      // Reading 450 blocks behind: five queries, none of more than 100 blocks, from the deploy block on.
      final spans = <(int, int)>[];
      final chain = _CountingChain(spans)..headNow = 86456836 + 450 + config.deep;
      final bridge = StardustBridge(
        config: config,
        chain: chain,
        soulsOf: (_) => 0,
        freeOf: (_) => 0,
        takeFree: (_, _, _, _) => false,
        creditFree: (_, n, _, _) => n,
        phoneKeyOf: (_) => null,
        whoOf: (_) => null,
        sinceOf: (_) => null,
      );
      await bridge.tick();
      expect(spans.first.$1, 86456836);
      expect(spans.every((s) => s.$2 - s.$1 + 1 <= 100), isTrue, reason: '$spans');
      expect(spans.last.$2, 86456836 + 450);
      expect(spans, hasLength(5));
    });
  });
}

/// A guardian that notes each pause.
class _Pause implements StardustPause {
  _Pause(this.paused);
  final List<String> paused;
  @override
  Future<String?> pause() async {
    paused.add('pause');
    return '0xfeed';
  }
}

/// A chain that notes each block span asked for.
class _CountingChain extends FakeChain {
  _CountingChain(this.spans);
  final List<(int, int)> spans;

  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) {
    spans.add((from, to));
    return super.logs(from, to, addresses, topics);
  }
}

/// The shared voucher's hashes: chain 10143, bridge 0x5FbDB2315678afecb367f032d93F642f64180aa3,
/// Voucher(to 0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf, 1000 Stardust, id 0x0101…01, deadline 1767225600).
/// test/stardust_voucher_test.dart in the app holds its own hashing to the same three.
const vector = (
  typeHash: '0x2b7d9577dd226d078a27d8c23d36f7b39d2092822f676dd48fb259326af35332',
  domain: '0x9ec160005453366dba69942a0f3bb4ddf0f86ab1ab0055fe7335915a119695e0',
  digest: '0x927a67dc752abaf9e3490739683a5b2abf00d638e5e4211bbcb9e69416035926',
);
