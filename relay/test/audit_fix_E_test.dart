// The audit of 2026-12-11, what was left open in rewards, Stardust, usernames on the chain, the chain pass and the
// VPN (M20, M21, L17, L18, L19, L27, L28, L29): each test here fails on the relay as it was before its fix. In-process,
// with the tests' own fakes; nothing but 127.0.0.1 is talked to.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ghost_relay/chain_pass.dart';
import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/keccak.dart';
import 'package:ghost_relay/names_chain.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/rewards.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/souls_send.dart';
import 'package:ghost_relay/stardust_bridge.dart';
import 'package:ghost_relay/stardust_v2.dart';
import 'package:ghost_relay/vpn_authority.dart';
import 'package:ghost_relay/vpn_lease.dart';
import 'package:ghost_relay/vpn_node.dart';
import 'package:test/test.dart';

import 'names_chain_test.dart' show FakeNames;

List<int> _scalar(int n) => List.generate(32, (i) => (n * 29 + i * 3 + 1) & 0xff);
final BigInt _gwei = BigInt.from(1000000000);
String _hexOf(BigInt v) => '0x${v.toRadixString(16)}';

/// A chain's RPCs as the payer and the guardian ask them: each url's price, tip and count of the key's transactions,
/// and every raw transaction sent.
class _Rpcs {
  final Map<String, BigInt> price = {}, tip = {};
  int count = 5;
  final List<String> raws = [];
  Duration wait = Duration.zero;

  Future<Object?> post(String url, Map<String, Object?> body) async {
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    switch (body['method']) {
      case 'eth_getTransactionCount':
        return '0x${count.toRadixString(16)}';
      case 'eth_gasPrice':
        return price[url] == null ? null : _hexOf(price[url]!);
      case 'eth_maxPriorityFeePerGas':
        return tip[url] == null ? null : _hexOf(tip[url]!);
      default:
        final raw = (body['params'] as List).single as String;
        if (!raws.contains(raw)) raws.add(raw);
        return Eip712.hex0x(keccak256(Eip712.unhex(raw)));
    }
  }
}

/// A names chain that counts how often it is read.
class _Counted implements NamesChainRpc {
  _Counted(this.inner);
  final NamesChainRpc inner;
  int calls = 0;
  @override
  Future<({String? data, String? revert})> call(String from, String to, List<int> data) {
    calls++;
    return inner.call(from, to, data);
  }

  @override
  Future<int?> receipt(String tx) => inner.receipt(tx);
}

class _NoChain implements StardustChain {
  @override
  Future<int?> head() async => null;
  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) async => null;
  @override
  Future<int?> blockTime(int block) async => null;
  @override
  Future<int?> statusOf(String bridge, List<int> id, int block) async => null;
}

class _NoV2Chain implements StardustV2Chain {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<Object?>.value(null);
}

class _NoKinds implements StardustKinds {
  @override
  SpendQuote quote(String id, Map<String, dynamic> j) => const SpendQuote.refused('off');
  @override
  void done(String id, String kind, int n, Map<String, Object?> keep, {String? toWallet}) {}
}

void main() {
  // ---------------------------------------------------------------------------------------------------------------
  group('M20: a VPN node\'s addresses', () {
    final authorityKey = _scalar(7), nodeKey = _scalar(8);
    final hubs = [for (var i = 0; i < 5; i++) _scalar(21 + i)], wallets = [for (var i = 0; i < 5; i++) _scalar(31 + i)];
    late Directory dir;
    late DateTime clock;
    late Relay relay;
    late Uri base;
    late VpnNodeService node;
    late List<List<String>> ran;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('audit_fix_e_vpn');
      clock = DateTime.utc(2026, 12, 20, 0);
      final listed = VpnNode(code: 'ewr', city: 'EWR', endpoint: 'ewr.example:51820', server: base64Encode(List.filled(32, 5)), key: P256.publicOf(nodeKey), api: 'https://ewr.example/vpn-node', subnet: 3);
      relay = Relay(vpn: VpnAuthority(config: VpnConfig(key: authorityKey, nodes: [listed]), madeDayOf: (id) => '2026-11-01', dataDir: dir, now: () => clock));
      base = Uri.parse('http://127.0.0.1:${await relay.start(host: '127.0.0.1', port: 0)}');
      ran = [];
      node = VpnNodeService(
        code: 'ewr',
        key: nodeKey,
        authorityKey: P256.publicOf(authorityKey),
        authority: base.replace(path: '/vpn'),
        subnet: 3,
        server: base64Encode(List.filled(32, 5)),
        endpoint: 'ewr.example:51820',
        now: () => clock,
        run: (program, args) async {
          ran.add([program, ...args]);
          return '';
        },
        post: (url, headers, body) async {
          final client = HttpClient();
          try {
            final req = await client.postUrl(url);
            headers.forEach(req.headers.set);
            req.add(body);
            final res = await req.close();
            return (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, Object?>();
          } finally {
            client.close(force: true);
          }
        },
      );
    });
    tearDown(() async {
      await relay.stop();
      dir.deleteSync(recursive: true);
    });

    Future<(int, Map<String, dynamic>)> ask(String path, Map<String, Object?> body, List<int> key, {bool asNode = false}) async {
      final bytes = utf8.encode(jsonEncode(body));
      clock = clock.add(const Duration(milliseconds: 1));
      final time = clock.millisecondsSinceEpoch;
      final client = HttpClient();
      try {
        final req = await client.postUrl(base.replace(path: path));
        vpnSignedHeaders(key, (asNode ? vpnNodeWords : vpnAppWords)(path, time, hexOf(sha256(bytes))), time).forEach(req.headers.set);
        req.add(bytes);
        final res = await req.close();
        return (res.statusCode, (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, dynamic>());
      } finally {
        client.close(force: true);
      }
    }

    /// A lease for person [i]: the address it was given, and the lease's id.
    Future<({String ip, String id, Map lease})> lease(int i, {bool sign = true}) async {
      final hub = hubs[i], wallet = wallets[i], id = FilesRoster.idOf(P256.publicOf(hub));
      final address = Secp256k1.addressOfScalar(wallet);
      final device = base64Encode(sha256([...hub, 9]));
      final (_, c) = await ask('/vpn/challenge', {}, hub);
      final nonce = c['nonce'] as String;
      final words = vpnWalletWords(wallet: address, node: 'ewr', device: device, hubId: id, nonce: nonce);
      final (status, said) = await ask('/vpn/lease', {'nonce': nonce, 'node': 'ewr', 'device': device, 'wallet': address, if (sign) 'walletSig': hexOf(Secp256k1.sign(wallet, utf8.encode(words), sha256([...wallet, ...utf8.encode(nonce)])))}, hub);
      expect(status, 200, reason: '$said');
      final signed = said['lease'] as Map;
      return (ip: (signed['lease'] as Map)['ip'] as String, id: (signed['lease'] as Map)['id'] as String, lease: signed);
    }

    test('an account that asks again and again keeps the one address it had; the next person gets the next', () async {
      final first = await lease(0);
      expect(first.ip, '10.64.3.2');
      for (var i = 0; i < 6; i++) {
        expect((await lease(0, sign: false)).ip, '10.64.3.2', reason: 'its own address back, where each asking once took another (253 of them emptied the node)');
      }
      expect((await lease(1)).ip, '10.64.3.3');
    });

    test('an ended lease\'s address is nobody else\'s until its node says it has dropped it', () async {
      final a = await lease(0);
      expect((await ask('/vpn/end', {'lease': a.id}, hubs[0])).$1, 200);
      expect((await lease(1)).ip, '10.64.3.3', reason: 'the node has not heard the first is ended: it would still let that lease in, onto whoever was given its address');
      // The node reports; the answer names the ended lease, and the node ends it there.
      await node.tick();
      expect((await lease(2)).ip, '10.64.3.4', reason: 'told, but the authority doesn\'t yet know the answer arrived');
      // Its next report says which answer it last took in: now the address is anybody's.
      clock = clock.add(const Duration(minutes: 1));
      await node.tick();
      expect((await lease(3)).ip, '10.64.3.2');
      // And the node, asked to let the ended lease in after all, says no: no two peers on one address.
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => server.close(force: true));
      server.listen(node.handle);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      final req = await client.postUrl(Uri.parse('http://127.0.0.1:${server.port}/vpn-node/join'));
      req.add(utf8.encode(jsonEncode(a.lease)));
      final res = await req.close();
      expect((jsonDecode(await res.transform(utf8.decoder).join()) as Map)['error'], 'no_lease');
    });

    test('a node from before, which says no `after`, is believed at its third report', () async {
      final a = await lease(0);
      await ask('/vpn/end', {'lease': a.id}, hubs[0]);
      Future<Map<String, dynamic>> report() async => (await ask('/vpn/report', {'node': 'ewr', 'leases': <String, int>{}}, nodeKey, asNode: true)).$2;
      expect((await report())['cut'], contains(a.id));
      expect((await lease(1)).ip, '10.64.3.3');
      await report();
      expect((await lease(2)).ip, '10.64.3.4');
      await report();
      expect((await lease(3)).ip, '10.64.3.2');
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('M21 and L19: the payer key', () {
    final key = _scalar(61);
    const to = '0x00000000000000000000000000000000000000bb';
    final huge = BigInt.from(10).pow(24);
    String tx(int nonce, BigInt tip, BigInt maxFee, List<int> data, {int gas = 200000, List<int>? by, String at = to}) =>
        Eip712.hex0x(Eip1559Tx(chainId: 10143, nonce: nonce, maxPriorityFee: tip, maxFee: maxFee, gas: gas, to: at, data: data).signed(by ?? key));

    test('one RPC of three that lies moves nothing: the price and tip are the middle of what is said', () async {
      final rpcs = _Rpcs()
        ..price.addAll({'a': BigInt.from(100) * _gwei, 'b': BigInt.from(102) * _gwei, 'lying': huge})
        ..tip.addAll({'a': BigInt.from(2) * _gwei, 'b': BigInt.from(3) * _gwei, 'lying': huge});
      final payer = PayerKey(chainId: 10143, rpc: const ['a', 'lying', 'b'], key: key, post: rpcs.post);
      expect(await payer.send(to, const [1], 200000), isNotNull);
      expect(rpcs.raws.single, tx(5, BigInt.from(3) * _gwei, BigInt.from(207) * _gwei, const [1]));
    });

    test('of two answers the lower; and never over the ceiling: a dearer chain waits, nothing sent', () async {
      final rpcs = _Rpcs()
        ..price.addAll({'a': BigInt.from(100) * _gwei, 'lying': huge})
        ..tip.addAll({'a': BigInt.from(2) * _gwei, 'lying': huge});
      final payer = PayerKey(chainId: 10143, rpc: const ['a', 'lying'], key: key, post: rpcs.post);
      await payer.send(to, const [1], 200000);
      expect(rpcs.raws.single, tx(5, BigInt.from(2) * _gwei, BigInt.from(202) * _gwei, const [1]));

      // The chain itself at 300 gwei: twice that and the tip is over 500, so 500 is offered.
      rpcs
        ..raws.clear()
        ..count = 6
        ..price['a'] = BigInt.from(300) * _gwei
        ..price.remove('lying')
        ..tip.remove('lying');
      await payer.send(to, const [2], 200000);
      expect(rpcs.raws.single, tx(6, BigInt.from(2) * _gwei, BigInt.from(500) * _gwei, const [2]));

      // At 501 gwei: not sent at all, and said as a send that failed is.
      rpcs
        ..raws.clear()
        ..price['a'] = BigInt.from(501) * _gwei;
      expect(await payer.send(to, const [3], 200000), isNull);
      expect(rpcs.raws, isEmpty);

      // With every RPC lying, the most one claim can cost is 200,000 gas at the ceiling: 0.1 of the coin.
      rpcs.price['a'] = BigInt.from(400) * _gwei;
      rpcs.tip['a'] = huge;
      await payer.send(to, const [4], 200000);
      expect(rpcs.raws.single, tx(7, BigInt.from(500) * _gwei, BigInt.from(500) * _gwei, const [4]));
    });

    test('the ceiling is GHOST_STARDUST_MAX_GWEI, given to the payer by Stardust v2 from its settings', () {
      expect(ChainFees.maxGweiFrom(const {}), 500);
      expect(ChainFees.maxGweiFrom(const {'GHOST_STARDUST_MAX_GWEI': '800'}), 800);
      expect(ChainFees.maxGweiFrom(const {'GHOST_STARDUST_MAX_GWEI': 'lots'}), 500);
      expect(ChainFees.maxGweiFrom(const {'GHOST_STARDUST_MAX_GWEI': '0'}), 500);
      final payer = PayerKey(chainId: 10143, rpc: const ['a'], key: key, post: _Rpcs().post);
      expect(payer.ceiling, BigInt.from(500) * _gwei);
      StardustV2(
        config: StardustV2Config(chainId: 10143, rpc: const ['a'], token: '0x${'aa' * 20}', bridge: '0x${'bb' * 20}', signerKey: _scalar(62), payerKey: key, fromBlock: 1, maxGwei: 800),
        chain: _NoV2Chain(),
        payer: payer,
        walletOf: (_) => null,
        kinds: _NoKinds(),
      );
      expect(payer.ceiling, BigInt.from(800) * _gwei);
    });

    test('the guardian\'s pause: the middle too, four times the room, and sent even where the chain asks more', () async {
      final guardianKey = _scalar(63);
      final rpcs = _Rpcs()
        ..price.addAll({'a': BigInt.from(100) * _gwei, 'b': BigInt.from(100) * _gwei, 'lying': huge})
        ..tip.addAll({'a': BigInt.from(2) * _gwei, 'b': BigInt.from(2) * _gwei, 'lying': huge});
      final guardian = StardustGuardian(chainId: 10143, bridge: to, rpc: const ['a', 'b', 'lying'], key: guardianKey, post: rpcs.post);
      expect(await guardian.pause(), isNotNull);
      expect(rpcs.raws.single, tx(5, BigInt.from(2) * _gwei, BigInt.from(202) * _gwei, StardustGuardian.pauseCall, gas: StardustGuardian.gas, by: guardianKey));
      // A chain in trouble, 5000 gwei everywhere: the pause still goes, at 2000.
      rpcs
        ..raws.clear()
        ..price.updateAll((_, _) => BigInt.from(5000) * _gwei);
      expect(await guardian.pause(), isNotNull);
      expect(rpcs.raws.single, tx(5, BigInt.from(2) * _gwei, BigInt.from(2000) * _gwei, StardustGuardian.pauseCall, gas: StardustGuardian.gas, by: guardianKey));
    });

    test('L19: two sends at once take two nonces, one after the other', () async {
      final rpcs = _Rpcs()
        ..price['a'] = _gwei
        ..tip['a'] = _gwei
        ..wait = const Duration(milliseconds: 5);
      final payer = PayerKey(chainId: 10143, rpc: const ['a'], key: key, post: rpcs.post);
      final both = await Future.wait([payer.send(to, const [1], 100000), payer.send(to, const [2], 100000)]);
      expect(both, everyElement(isNotNull));
      expect(rpcs.raws, [tx(5, _gwei, BigInt.from(3) * _gwei, const [1], gas: 100000), tx(6, _gwei, BigInt.from(3) * _gwei, const [2], gas: 100000)]);
    });

    test('L19: a transaction the pool dropped leaves no gap: its nonce is taken again once it is plainly gone', () async {
      var clock = DateTime.utc(2026, 12, 11, 12);
      final rpcs = _Rpcs()
        ..price['a'] = _gwei
        ..tip['a'] = _gwei;
      final payer = PayerKey(chainId: 10143, rpc: const ['a'], key: key, post: rpcs.post, now: () => clock);
      String at(int nonce, int n) => tx(nonce, _gwei, BigInt.from(3) * _gwei, [n], gas: 100000);
      await payer.send(to, const [1], 100000);
      // The chain never counts it (dropped), but that can't be known yet: the next goes after it, as before.
      clock = clock.add(const Duration(seconds: 30));
      await payer.send(to, const [2], 100000);
      expect(rpcs.raws, [at(5, 1), at(6, 2)]);
      // Two minutes after nonce 5 was sent the chain still says 5: it is gone, and what is sent next takes its place
      // (before the fix: nonce 7, behind a gap nothing would ever fill).
      clock = clock.add(const Duration(minutes: 2));
      await payer.send(to, const [3], 100000);
      expect(rpcs.raws.last, at(5, 3));
      // The one after goes past everything sent so far.
      await payer.send(to, const [4], 100000);
      expect(rpcs.raws.last, at(7, 4));
      // And where the chain's count has moved on, that is the nonce.
      rpcs.count = 9;
      await payer.send(to, const [5], 100000);
      expect(rpcs.raws.last, at(9, 5));
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('L17: claiming a relay', () {
    late Directory dir;
    late HttpServer inner;
    late List<String> seen;
    var clock = DateTime.utc(2026, 12, 11, 12);
    final keeper = _scalar(51), stranger = _scalar(52);
    String idOf(List<int> scalar) => hexOf(sha256(P256.publicOf(scalar)).sublist(0, 16));
    var n = 0;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('audit_fix_e_rewards');
      seen = [];
      inner = await HttpServer.bind('127.0.0.1', 0);
      inner.listen((r) async {
        seen.add('${r.method} ${r.uri.path}');
        if (r.uri.path == '/reward') {
          r.response
            ..statusCode = 302
            ..headers.set('location', 'http://127.0.0.1:${inner.port}/elsewhere');
        }
        await r.response.close();
      });
    });
    tearDown(() async {
      await inner.close(force: true);
      dir.deleteSync(recursive: true);
    });

    Future<int> claim(int port, List<int>? by, String hub) async {
      clock = clock.add(const Duration(milliseconds: 1));
      final body = utf8.encode(jsonEncode({'hub': hub}));
      final time = clock.millisecondsSinceEpoch;
      final c = HttpClient();
      try {
        final req = await c.postUrl(Uri.parse('http://127.0.0.1:$port/rewards/claim'));
        if (by != null) {
          final words = Files.signedWords('POST', '/rewards/claim', time, hexOf(sha256(body)));
          req.headers
            ..set('x-ghost-key', base64Encode(P256.publicOf(by)))
            ..set('x-ghost-time', '$time')
            ..set('x-ghost-sig', base64Encode(P256.sign(by, utf8.encode(words), sha256([...by, ++n]))));
        }
        req.add(body);
        final res = await req.close();
        await res.drain<void>();
        return res.statusCode;
      } finally {
        c.close(force: true);
      }
    }

    Future<int> start(Rewards rewards) async {
      final relay = Relay(rewards: rewards);
      addTearDown(relay.stop);
      return relay.start(port: 0);
    }

    test('nobody is asked on the word of a key that is no established person', () async {
      // Local hosts let through, as a test may: the order alone is what keeps the stranger from a fetch.
      final port = await start(Rewards(dataDir: dir, give: (_, n, _) => n, here: (_) => false, personOf: (id) => id == idOf(keeper) ? 'phone|k' : null, localForTests: true, now: () => clock));
      expect(await claim(port, stranger, 'http://127.0.0.1:${inner.port}/hub'), 403);
      expect(seen, isEmpty);
      // The keeper's claim does ask, and goes no further than the first answer: no redirect is followed.
      expect(await claim(port, keeper, 'http://127.0.0.1:${inner.port}/hub'), 400);
      expect(seen, ['GET /reward']);
    });

    test('this machine and private networks are never asked, by name or by number, and never over plain http', () async {
      final port = await start(Rewards(dataDir: dir, give: (_, n, _) => n, here: (_) => false, now: () => clock));
      for (final hub in ['http://127.0.0.1:${inner.port}/hub', 'ws://localhost:${inner.port}/hub', 'wss://127.0.0.1:${inner.port}/hub', 'wss://localhost:${inner.port}/hub']) {
        expect(await claim(port, keeper, hub), 400, reason: hub);
      }
      expect(seen, isEmpty);
      for (final a in ['127.0.0.1', '10.1.2.3', '172.16.0.1', '172.31.255.255', '192.168.1.1', '169.254.169.254', '100.64.0.1', '0.0.0.0', '224.0.0.1', '255.255.255.255', '198.18.0.1', '::1', '::', 'fe80::1', 'fd00::1', 'fc00::1', 'ff02::1', '::ffff:127.0.0.1', '::ffff:10.0.0.1', '64:ff9b::a00:1']) {
        expect(Rewards.publicAddress(InternetAddress(a)), isFalse, reason: a);
      }
      for (final a in ['8.8.8.8', '149.248.35.3', '172.32.0.1', '100.128.0.1', '2606:4700::1111', '::ffff:8.8.8.8']) {
        expect(Rewards.publicAddress(InternetAddress(a)), isTrue, reason: a);
      }
    });

    test('unsigned asking keeps no keeper out: what is counted for everyone is counted after the signature', () async {
      final cards = <String, Map<String, dynamic>?>{'relay.example.org': {'relay': 'relayA', 'to': idOf(keeper)}};
      final port = await start(Rewards(dataDir: dir, give: (_, n, _) => n, here: (_) => false, fetch: (url) async => cards[url.host], now: () => clock));
      for (var i = 0; i < Rewards.claimsAMinute + 4; i++) {
        expect(await claim(port, null, 'wss://relay.example.org/hub'), 401);
      }
      expect(await claim(port, keeper, 'wss://relay.example.org/hub'), 201, reason: 'before, the 21st of the minute was refused whoever sent it');
      // One person's own askings are counted: the sixth in a minute waits.
      for (var i = 0; i < Rewards.claimsAMinuteEach - 1; i++) {
        expect(await claim(port, keeper, 'wss://relay.example.org/hub'), 200);
      }
      expect(await claim(port, keeper, 'wss://relay.example.org/hub'), 429);
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('L18: usernames on the chain', () {
    const contract = '0x5fbdb2315678afecb367f032d93f642f64180aa3';
    const registrar = '0x00000000000000000000000000000000000000aa';
    final alice = _scalar(41), aliceKey = P256.publicOf(alice), aliceId = idOfKey(aliceKey);
    final nameKey = Handles.nameKey('matt');
    late Directory dir;
    late DateTime clock;
    late FakeNames chain;
    late _Counted reads;
    var k = 0;
    int secs() => clock.millisecondsSinceEpoch ~/ 1000;

    List<int> sign(int op, int nonce, int deadline) => P256.sign(
      alice,
      NamesChain.signedBytes(chainId: 10143, contract: contract, op: op, nameKey: Eip712.unhex(nameKey), key: aliceKey, nonce: nonce, deadline: deadline),
      sha256([...alice, ++k]),
    );

    NamesChain open() => NamesChain(config: NamesChainConfig(chainId: 10143, rpc: const [], contract: contract), rpc: reads, payer: chain, dataDir: dir, now: () => clock)..load();

    setUp(() {
      dir = Directory.systemTemp.createTempSync('audit_fix_e_names');
      clock = DateTime.utc(2026, 12, 1, 12);
      chain = FakeNames(chainId: 10143, contract: contract, registrar: registrar, now: secs);
      reads = _Counted(chain);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('the day\'s three writes are still counted after a restart, and a file from before is read as it was', () async {
      var names = open();
      final deadline = secs() + 3600;
      for (final (op, nonce) in [(1, 0), (2, 1), (1, 2)]) {
        expect(await names.write(aliceId, op, nameKey, aliceKey, deadline, sign(op, nonce, deadline)), isNull);
        await names.tick();
        await names.tick();
      }
      expect(chain.sent, 3);
      names = open();
      expect(await names.write(aliceId, 2, nameKey, aliceKey, deadline, sign(2, 3, deadline)), 'limit', reason: 'the same day, the relay started again');
      expect(chain.sent, 3);
      final kept = jsonDecode(File('${dir.path}/names_chain.json').readAsStringSync()) as Map;
      expect((kept['sent'] as Map)[aliceId], hasLength(3));
      expect(kept.keys, containsAll(['writes', 'on']), reason: 'what a build from before reads is there as it was');
      // A day on, there is room again.
      clock = clock.add(const Duration(days: 1, minutes: 1));
      names = open();
      final later = secs() + 3600;
      expect(await names.write(aliceId, 2, nameKey, aliceKey, later, sign(2, 3, later)), isNull);
      await names.tick();
      await names.tick();
      // A file as the build before wrote it (no `sent`).
      File('${dir.path}/names_chain.json').writeAsStringSync(jsonEncode({'writes': [], 'on': {nameKey: aliceId}}));
      names = open();
      expect(names.knownOn(nameKey), isTrue);
    });

    test('the same claim said twice at once is sent once: the second is busy', () async {
      final names = open();
      final deadline = secs() + 3600;
      final sig = sign(1, 0, deadline);
      final both = await Future.wait([names.write(aliceId, 1, nameKey, aliceKey, deadline, sig), names.write(aliceId, 1, nameKey, aliceKey, deadline, sig)]);
      expect(both, [null, 'busy']);
      await names.tick();
      await names.tick();
      expect(chain.sent, 1);
      expect(chain.reverted, 0);
    });

    test('a signature that doesn\'t check out against the nonce the app was told costs no read of the chain', () async {
      final names = open();
      final deadline = secs() + 3600;
      expect((await names.statusOf(aliceId, nameKey))!.nonce, 0, reason: 'as `name` tells the app, kept here ten minutes');
      final before = reads.calls;
      for (var i = 0; i < NamesChain.unprovenAnHour + 3; i++) {
        expect(await names.write(aliceId, 1, nameKey, aliceKey, deadline, sign(2, 7, deadline)), 'signature');
      }
      expect(reads.calls - before, NamesChain.unprovenAnHour * 2, reason: 'six looks an hour for one whose nonce may have moved on, and no more (before: two reads for every one)');
      // A good one is still taken, with no look of its own needed to check it.
      expect(await names.write(aliceId, 1, nameKey, aliceKey, deadline, sign(1, 0, deadline)), isNull);
      await names.tick();
      await names.tick();
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('L27: a full list of signed requests', () {
    Map<String, String> signedBy(List<int> key, String words, int time) => {
      'x-ghost-key': base64Encode(P256.publicOf(key)),
      'x-ghost-time': '$time',
      'x-ghost-sig': base64Encode(P256.sign(key, utf8.encode(words), sha256([...key, ...utf8.encode(words)]))),
    };
    Future<int> post(Uri to, Map<String, String> headers, List<int> body) async {
      final c = HttpClient();
      try {
        final req = await c.postUrl(to);
        headers.forEach(req.headers.set);
        req.add(body);
        final res = await req.close();
        await res.drain<void>();
        return res.statusCode;
      } finally {
        c.close(force: true);
      }
    }

    test('the VPN: the oldest is let go, and the next person (and a node\'s report) is still heard', () async {
      VpnAuthority.replaysKept = 3;
      addTearDown(() => VpnAuthority.replaysKept = 20000);
      final nodeKey = _scalar(8);
      final listed = VpnNode(code: 'ewr', city: 'EWR', endpoint: 'ewr.example:51820', server: base64Encode(List.filled(32, 5)), key: P256.publicOf(nodeKey), api: 'https://ewr.example/vpn-node', subnet: 3);
      final relay = Relay(vpn: VpnAuthority(config: VpnConfig(key: _scalar(7), nodes: [listed]), madeDayOf: (_) => '2026-11-01'));
      addTearDown(relay.stop);
      final base = Uri.parse('http://127.0.0.1:${await relay.start(host: '127.0.0.1', port: 0)}');
      final time = DateTime.now().millisecondsSinceEpoch;
      final body = utf8.encode('{}');
      for (var i = 0; i < 5; i++) {
        expect(await post(base.replace(path: '/vpn/challenge'), signedBy(_scalar(100 + i), vpnAppWords('/vpn/challenge', time, hexOf(sha256(body))), time), body), 200, reason: 'asker $i (before: the fourth and all after it were refused)');
      }
      final report = utf8.encode(jsonEncode({'node': 'ewr', 'leases': <String, int>{}}));
      expect(await post(base.replace(path: '/vpn/report'), signedBy(nodeKey, vpnNodeWords('/vpn/report', time, hexOf(sha256(report))), time), report), 200);
      // One still remembered is still refused a second time.
      expect(await post(base.replace(path: '/vpn/report'), signedBy(nodeKey, vpnNodeWords('/vpn/report', time, hexOf(sha256(report))), time), report), 401);
    });

    test('sending Stardust: the same', () async {
      SoulsSend.replaysKept = 3;
      addTearDown(() => SoulsSend.replaysKept = 20000);
      final relay = Relay(souls: SoulsSend(send: (from, to, n, id) => throw StateError('not reached'), receiptOf: (_, _) => null, soulsOf: (_) => 0));
      addTearDown(relay.stop);
      final base = Uri.parse('http://127.0.0.1:${await relay.start(host: '127.0.0.1', port: 0)}');
      final time = DateTime.now().millisecondsSinceEpoch;
      final body = utf8.encode('{"not": "a sending"}');
      for (var i = 0; i < 5; i++) {
        expect(await post(base.replace(path: '/souls/send'), signedBy(_scalar(120 + i), SoulsSend.signedWords('/souls/send', time, hexOf(sha256(body))), time), body), isNot(401), reason: 'asker $i: read, where before the fourth was told its signature was bad');
      }
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('L28: the chain pass', () {
    test('one place has eight under way at most; the rest of the room is everyone else\'s', () async {
      final hold = Completer<void>();
      var under = 0;
      final relay = Relay(
        chain: ChainPass(
          send: (to, body, most) async {
            if (utf8.decode(body).contains('eth_blockNumber')) return (status: 200, type: 'application/json', body: Uint8List.fromList(utf8.encode('{}')));
            under++;
            await hold.future;
            return (status: 200, type: 'application/json', body: Uint8List.fromList(utf8.encode('{}')));
          },
        ),
      );
      final port = await relay.start(port: 0);
      addTearDown(relay.stop);
      final c = HttpClient()..maxConnectionsPerHost = 64;
      addTearDown(() => c.close(force: true));
      Future<int> post(String from, String method) async {
        final req = await c.postUrl(Uri.parse('http://127.0.0.1:$port/chain').replace(queryParameters: {'u': 'https://rpc.monad.xyz/'}));
        req.headers.set('x-forwarded-for', from);
        req.add(utf8.encode(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': []})));
        final res = await req.close();
        await res.drain<void>();
        return res.statusCode;
      }

      final held = [for (var i = 0; i < 8; i++) post('203.0.113.7', 'eth_call')];
      while (under < 8) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(await post('203.0.113.7', 'eth_call'), HttpStatus.serviceUnavailable, reason: 'the ninth from the place holding eight');
      // Before the fix one place could hold all 32, and this asker from elsewhere was the one refused.
      final more = [for (var i = 0; i < 24; i++) post('203.0.113.7', 'eth_call')];
      expect(await Future.wait(more), everyElement(HttpStatus.serviceUnavailable));
      expect(await post('198.51.100.9', 'eth_blockNumber'), 200);
      hold.complete();
      expect(await Future.wait(held), everyElement(200));
      expect(await post('203.0.113.7', 'eth_blockNumber'), 200, reason: 'and its own room is back once they end');
    });
  });

  // ---------------------------------------------------------------------------------------------------------------
  group('L29: the v1 bridge', () {
    test('a voucher that could not be written down is not handed out, and the Stardust is back', () {
      final tmp = Directory.systemTemp.createTempSync('audit_fix_e_bridge');
      addTearDown(() => tmp.deleteSync(recursive: true));
      // A data folder that can't be written: its parent is a file (a full disk does the same to every write).
      final blocker = File('${tmp.path}/not-a-folder')..writeAsStringSync('x');
      final signerKey = keccak256(utf8.encode('audit signer')), walletKey = keccak256(utf8.encode('audit wallet'));
      final wallet = Secp256k1.addressOfScalar(walletKey);
      final now = DateTime.utc(2026, 12, 8, 12);
      var free = 10000;
      final bridge = StardustBridge(
        config: StardustConfig(chainId: 10143, rpc: const ['http://127.0.0.1:1'], token: '0x${'aa' * 20}', bridge: '0x${'bb' * 20}', signerKey: signerKey, walletWait: Duration.zero),
        chain: _NoChain(),
        dataDir: Directory('${blocker.path}/data'),
        soulsOf: (_) => free,
        freeOf: (_) => free,
        takeFree: (_, n, _, _) {
          free -= n;
          return true;
        },
        creditFree: (_, n, _, _) => free += n,
        phoneKeyOf: (_) => 'p',
        whoOf: (_) => 'phone|p',
        sinceOf: (_) => DateTime.utc(2026, 1, 1),
        now: () => now,
      )..load();
      const id = 'a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1';
      final at = now.millisecondsSinceEpoch;
      bridge.link(id, wallet, at, Secp256k1.sign(walletKey, utf8.encode(StardustBridge.linkWords(wallet, id, at)), sha256(walletKey)));
      final done = bridge.withdraw(id, 1000, 'f' * 32);
      expect(done.voucher, isNull);
      expect(done.error, 'paused');
      expect(free, 10000);
      expect(bridge.vouchersOf(id), isEmpty);
    });
  });
}
