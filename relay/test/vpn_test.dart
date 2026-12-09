import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/vpn_authority.dart';
import 'package:ghost_relay/vpn_lease.dart';
import 'package:ghost_relay/vpn_node.dart';
import 'package:test/test.dart';

/// The VPN (Matt, 2026-12-08): a wallet signs each connection, an account a week old, one wallet to an account, 5 GB a
/// month at 20 Mbit/s, each node so many at once and so much a month; the node trusts the authority's leases alone,
/// reports what each carried, and drops what has run out.
class _Person {
  _Person(int n)
      : hub = List.generate(32, (i) => (n * 37 + i * 11 + 3) & 0xff),
        wallet = List.generate(32, (i) => (n * 53 + i * 5 + 9) & 0xff) {
    id = FilesRoster.idOf(P256.publicOf(hub));
    address = Secp256k1.addressOfScalar(wallet);
    device = base64Encode(List.generate(32, (i) => (n * 13 + i) & 0xff));
  }
  final List<int> hub, wallet;
  late final String id, address, device;
  int _k = 1;

  String walletSig(String text) => hexOf(Secp256k1.sign(wallet, utf8.encode(text), sha256([...wallet, _k++, ...utf8.encode(text)])));
}

List<int> _scalar(int n) => List.generate(32, (i) => (n * 29 + i * 3 + 1) & 0xff);

void main() {
  final maya = _Person(1), kevin = _Person(2), newbie = _Person(3), nobody = _Person(4);
  final authorityKey = _scalar(7), nodeKey = _scalar(8), otherNodeKey = _scalar(9);
  final serverWg = base64Encode(List.filled(32, 5));
  late Directory dir;
  late DateTime clock;
  late Relay relay;
  late Uri base;
  late VpnNodeService node;
  late List<List<String>> ran;
  late Map<String, int> transfer;
  late Map<String, String> made;
  late Map<String, int> stardust;

  VpnNode nodeAt(String code, int subnet, List<int> key) => VpnNode(code: code, city: code.toUpperCase(), endpoint: '$code.example:51820', server: serverWg, key: P256.publicOf(key), api: 'https://$code.example/vpn-node', subnet: subnet);

  Future<void> open({int freeBytes = 5 * VpnConfig.gb, int nodeLeases = 100, int stardustGbMonth = 100}) async {
    final config = VpnConfig(key: authorityKey, nodes: [nodeAt('ewr', 3, nodeKey), nodeAt('lhr', 8, otherNodeKey)], freeBytes: freeBytes, nodeLeases: nodeLeases, stardustGbMonth: stardustGbMonth);
    relay = Relay(
        vpn: VpnAuthority(
            config: config,
            madeDayOf: (id) => made[id],
            spendStardust: (id, n, why) {
              if ((stardust[id] ?? 0) < n) return null;
              return stardust[id] = stardust[id]! - n;
            },
            dataDir: dir,
            now: () => clock));
    final port = await relay.start(host: '127.0.0.1', port: 0);
    base = Uri.parse('http://127.0.0.1:$port');
    ran = [];
    node = VpnNodeService(
      code: 'ewr',
      key: nodeKey,
      authorityKey: P256.publicOf(authorityKey),
      authority: base.replace(path: '/vpn'),
      subnet: 3,
      server: serverWg,
      endpoint: 'ewr.example:51820',
      now: () => clock,
      run: (program, args) async {
        ran.add([program, ...args]);
        if (program == 'wg' && args.length == 3 && args[0] == 'show') return [for (final e in transfer.entries) '${e.key}\t${e.value}\t0'].join('\n');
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
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('vpn_test');
    clock = DateTime.utc(2026, 12, 20, 12);
    transfer = {};
    stardust = {maya.id: 1500, kevin.id: 100};
    made = {maya.id: '2026-11-01', kevin.id: '2026-11-02', newbie.id: '2026-12-18'};
    await open();
  });

  tearDown(() async {
    await relay.stop();
    dir.deleteSync(recursive: true);
  });

  Future<(int, Map<String, dynamic>)> ask(String path, Map<String, Object?> body, _Person by) async {
    final bytes = utf8.encode(jsonEncode(body));
    // A moment later each time, as the app's signing is (two the same at once are one heard twice).
    clock = clock.add(const Duration(milliseconds: 1));
    final time = clock.millisecondsSinceEpoch;
    final client = HttpClient();
    try {
      final req = await client.postUrl(base.replace(path: path));
      vpnSignedHeaders(by.hub, vpnAppWords(path, time, hexOf(sha256(bytes))), time).forEach(req.headers.set);
      req.add(bytes);
      final res = await req.close();
      return (res.statusCode, (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, dynamic>());
    } finally {
      client.close(force: true);
    }
  }

  /// Asks for a lease on [code] the whole way: a challenge, the wallet's signature, the lease.
  Future<(int, Map<String, dynamic>)> lease(_Person p, {String code = 'ewr', _Person? signer, String? nonce}) async {
    final (_, c) = await ask('/vpn/challenge', {}, p);
    final n = nonce ?? c['nonce'] as String;
    final words = vpnWalletWords(wallet: p.address, node: code, device: p.device, hubId: p.id, nonce: n);
    return ask('/vpn/lease', {'nonce': n, 'node': code, 'device': p.device, 'wallet': p.address, 'walletSig': (signer ?? p).walletSig(words)}, p);
  }

  /// Hands a signed lease to the node, as the app does.
  Future<(int, Map<String, dynamic>)> join(Object? signed) async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    final at = Uri.parse('http://127.0.0.1:${server.port}/vpn-node/join');
    server.listen(node.handle);
    final client = HttpClient();
    try {
      final req = await client.postUrl(at);
      req.add(utf8.encode(jsonEncode(signed)));
      final res = await req.close();
      return (res.statusCode, (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, dynamic>());
    } finally {
      client.close(force: true);
      await server.close(force: true);
    }
  }

  test('a wallet signs, the node lets the device in at its speed, and the meter counts what it carried', () async {
    final (status, j) = await lease(maya);
    expect(status, 200, reason: '$j');
    final lease0 = VpnLease.check(j['lease'], P256.publicOf(authorityKey))!;
    expect(lease0.wallet, maya.address);
    expect(lease0.ip, startsWith('10.64.3.'));
    expect(lease0.mbit, 20);
    expect(lease0.bytes, 5 * VpnConfig.gb);
    expect(j['node']['endpoint'], 'ewr.example:51820');
    expect(j['node'].containsKey('key'), isFalse);

    final (js, joined) = await join(j['lease']);
    expect(js, 200, reason: '$joined');
    expect(joined['address'], '${lease0.ip}/32');
    expect(joined['server'], serverWg);
    expect(ran.any((c) => c.join(' ') == 'wg set wg0 peer ${maya.device} allowed-ips ${lease0.ip}/32'), isTrue);
    expect(ran.where((c) => c.first == 'tc' && c.contains('20mbit')), hasLength(2));

    transfer[maya.device] = 1234567;
    await node.tick();
    final (_, u) = await ask('/vpn/usage', {}, maya);
    expect(u['usage']['used'], 1234567);
    expect(u['usage']['limit'], 5 * VpnConfig.gb);
    expect(u['usage']['lease'], lease0.id);
    expect(u['usage']['resetsAt'], DateTime.utc(2027, 1, 1).millisecondsSinceEpoch);

    // The next report counts only what was carried since.
    transfer[maya.device] = 2000000;
    await node.tick();
    final (_, u2) = await ask('/vpn/usage', {}, maya);
    expect(u2['usage']['used'], 2000000);
  });

  test('an account under a week old, or none, is refused', () async {
    expect((await lease(newbie)).$2['error'], 'too_new');
    expect((await lease(nobody)).$2['error'], 'no_account');
  });

  test('one wallet to one account, both ways', () async {
    expect((await lease(maya)).$1, 200);
    // Kevin's account, signing with Maya's wallet.
    final (_, c) = await ask('/vpn/challenge', {}, kevin);
    final words = vpnWalletWords(wallet: maya.address, node: 'ewr', device: kevin.device, hubId: kevin.id, nonce: c['nonce']);
    final (s, j) = await ask('/vpn/lease', {'nonce': c['nonce'], 'node': 'ewr', 'device': kevin.device, 'wallet': maya.address, 'walletSig': maya.walletSig(words)}, kevin);
    expect((s, j['error']), (403, 'wallet_taken'));
    // Maya's account, with another wallet.
    final (_, c2) = await ask('/vpn/challenge', {}, maya);
    final words2 = vpnWalletWords(wallet: kevin.address, node: 'ewr', device: maya.device, hubId: maya.id, nonce: c2['nonce']);
    final (_, j2) = await ask('/vpn/lease', {'nonce': c2['nonce'], 'node': 'ewr', 'device': maya.device, 'wallet': kevin.address, 'walletSig': kevin.walletSig(words2)}, maya);
    expect(j2['error'], 'wallet_other');
  });

  test('the wallet\'s signature has to be the wallet\'s, over this challenge, once', () async {
    expect((await lease(maya, signer: kevin)).$2['error'], 'bad_wallet_signature');
    final (_, c) = await ask('/vpn/challenge', {}, maya);
    expect((await lease(maya, nonce: c['nonce'])).$1, 200);
    expect((await lease(maya, nonce: c['nonce'])).$2['error'], 'challenge');
    // Kevin can't use a challenge Maya was given.
    final (_, c2) = await ask('/vpn/challenge', {}, maya);
    expect((await lease(kevin, nonce: c2['nonce'])).$2['error'], 'challenge');
  });

  test('past the month\'s allowance the node drops the device and no lease is given, until the month turns', () async {
    await relay.stop();
    await open(freeBytes: 1000);
    final (_, j) = await lease(maya);
    expect((await join(j['lease'])).$1, 200);
    transfer[maya.device] = 1500;
    await node.tick();
    expect(ran.any((c) => c.join(' ') == 'wg set wg0 peer ${maya.device} remove'), isTrue);
    expect(node.leases, isEmpty);
    expect((await lease(maya)).$2['error'], 'out_of_data');
    // The lease can't come back to the node either.
    expect((await join(j['lease'])).$2['error'], 'no_lease');

    clock = DateTime.utc(2027, 1, 2);
    final (s, again) = await lease(maya);
    expect(s, 200, reason: '$again');
    expect(again['usage']['used'], 0);
  });

  test('a node at its limit of people is full, and says so in the list', () async {
    await relay.stop();
    await open(nodeLeases: 1);
    expect((await lease(maya)).$1, 200);
    expect((await lease(kevin)).$2['error'], 'node_full');
    expect((await lease(kevin, code: 'lhr')).$1, 200);
    final client = HttpClient();
    final res = await (await client.getUrl(base.replace(path: '/vpn/nodes'))).close();
    final list = (jsonDecode(await res.transform(utf8.decoder).join()) as Map)['nodes'] as List;
    client.close();
    expect({for (final n in list) n['code']: n['full']}, {'ewr': true, 'lhr': true});
  });

  test('the node takes only the authority\'s leases, for itself, not ended', () async {
    final (_, j) = await lease(maya);
    final l = VpnLease.from(j['lease']['lease'])!;
    // Signed by someone else.
    expect((await join(l.signedBy(_scalar(99)))).$2['error'], 'bad_lease');
    // Changed after signing.
    final changed = {'lease': {...l.json, 'mbit': 1000}, 'sig': j['lease']['sig']};
    expect((await join(changed)).$2['error'], 'bad_lease');
    // For another node.
    final (_, other) = await lease(kevin, code: 'lhr');
    expect((await join(other['lease'])).$2['error'], 'other_node');
    // Past its end.
    clock = clock.add(const Duration(hours: 25));
    expect((await join(j['lease'])).$2['error'], 'no_lease');
  });

  test('a new lease for the wallet ends the one before, which its node then drops', () async {
    final (_, first) = await lease(maya);
    expect((await join(first['lease'])).$1, 200);
    final (_, second) = await lease(maya, code: 'lhr');
    expect(second['ok'], isTrue);
    transfer[maya.device] = 10;
    await node.tick();
    expect(node.leases, isEmpty);
  });

  test('turning it off ends the lease, and only the asker\'s own', () async {
    final (_, j) = await lease(maya);
    final id = (j['lease']['lease'] as Map)['id'];
    expect((await ask('/vpn/end', {'lease': id}, kevin)).$2['error'], 'no_lease');
    expect((await ask('/vpn/end', {'lease': id}, maya)).$1, 200);
    final (_, u) = await ask('/vpn/usage', {}, maya);
    expect(u['usage'].containsKey('lease'), isFalse);
  });

  test('a report signed by another key is refused, and buying more is not on yet', () async {
    final body = utf8.encode(jsonEncode({'node': 'ewr', 'leases': {}}));
    final time = clock.millisecondsSinceEpoch;
    final client = HttpClient();
    final req = await client.postUrl(base.replace(path: '/vpn/report'));
    vpnSignedHeaders(otherNodeKey, vpnNodeWords('/vpn/report', time, hexOf(sha256(body))), time).forEach(req.headers.set);
    req.add(body);
    final res = await req.close();
    expect(res.statusCode, 401);
    await res.drain<void>();
    final (s, j) = await ask('/vpn/topup', {}, maya);
    expect((s, j['error']), (501, 'billing_off'));
    client.close();
  });

  test('what is counted is kept across a restart', () async {
    final (_, j) = await lease(maya);
    await join(j['lease']);
    transfer[maya.device] = 4242;
    await node.tick();
    await relay.stop();
    await open();
    final (_, u) = await ask('/vpn/usage', {}, maya);
    expect(u['usage']['used'], 4242);
    expect(u['usage']['wallet'], maya.address);
  });

  test('a wallet buys at most GHOST_VPN_STARDUST_GB_MONTH for Stardust in any 30 days', () async {
    String fresh(int n) => n.toRadixString(16).padLeft(32, '0');
    await relay.stop();
    await open(stardustGbMonth: 25);
    stardust[maya.id] = 100000;
    expect((await lease(maya)).$1, 200);
    expect((await ask('/vpn/buy', {'gb': 20, 'id': fresh(1)}, maya)).$1, 200);
    expect((await ask('/vpn/buy', {'gb': 5, 'id': fresh(2)}, maya)).$1, 200, reason: '25 GB, the most');
    final (s, j) = await ask('/vpn/buy', {'gb': 1, 'id': fresh(3)}, maya);
    expect((s, j['error']), (429, 'buy_cap'));
    expect(stardust[maya.id], 100000 - 25 * 200, reason: 'nothing taken for the refused one');
    clock = clock.add(const Duration(days: 31));
    expect((await ask('/vpn/buy', {'gb': 5, 'id': fresh(4)}, maya)).$1, 200, reason: 'the first buying is past 30 days');
  });

  test('more data is bought with Stardust, once for each buying, and kept past the month', () async {
    String fresh(int n) => n.toRadixString(16).padLeft(32, '0');
    // Before the wallet is linked there is nothing to add it to.
    expect((await ask('/vpn/buy', {'gb': 5, 'id': fresh(1)}, maya)).$2['error'], 'no_wallet');
    expect((await lease(maya)).$1, 200);
    expect((await ask('/vpn/buy', {'gb': 3, 'id': fresh(2)}, maya)).$2['error'], 'pack');
    final (s, j) = await ask('/vpn/buy', {'gb': 5, 'id': fresh(3)}, maya);
    expect(s, 200, reason: '$j');
    expect(j['stardust'], 500);
    expect(j['usage']['limit'], 10 * VpnConfig.gb);
    expect(j['usage']['extra'], 5 * VpnConfig.gb);
    expect(stardust[maya.id], 500);
    // The same buying asked again takes nothing.
    expect((await ask('/vpn/buy', {'gb': 5, 'id': fresh(3)}, maya)).$2['again'], isTrue);
    expect(stardust[maya.id], 500);
    // Too little Stardust: nothing taken, nothing added.
    expect((await ask('/vpn/buy', {'gb': 5, 'id': fresh(4)}, maya)).$2['error'], 'not_enough');
    expect(stardust[maya.id], 500);

    // 7 GB used this month: the 5 free and 2 of the bought; 3 bought carry into January.
    final (_, l) = await lease(maya);
    await join(l['lease']);
    transfer[maya.device] = 7 * VpnConfig.gb;
    await node.tick();
    clock = DateTime.utc(2027, 1, 3);
    final (_, u) = await ask('/vpn/usage', {}, maya);
    expect(u['usage']['used'], 0);
    expect(u['usage']['extra'], 3 * VpnConfig.gb);
    expect(u['usage']['limit'], 8 * VpnConfig.gb);
  });

  test('the wallet signs once: later leases for the bound wallet need only the account\'s key', () async {
    final first = await lease(maya);
    expect(first.$2['ok'], true);
    Future<(int, Map<String, dynamic>)> unsigned(_Person p, _Person w) async {
      final (_, c) = await ask('/vpn/challenge', {}, p);
      return ask('/vpn/lease', {'nonce': c['nonce'], 'node': 'ewr', 'device': p.device, 'wallet': w.address}, p);
    }
    final again = await unsigned(maya, maya);
    expect(again.$2['ok'], true);
    // Another account can't use a wallet it never signed for, and a new one must sign the first time.
    expect((await unsigned(kevin, maya)).$2['error'], 'wallet_sign');
    expect((await unsigned(kevin, kevin)).$2['error'], 'wallet_sign');
  });
}
