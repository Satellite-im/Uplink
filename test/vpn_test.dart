import 'dart:convert';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/vpn/tunnel.dart';
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_messaging/wallet/wc/curve25519.dart';
import 'package:ghost_messaging/wallet/wc/wc_client.dart';

import 'support/vpn_harness.dart';
import 'support/wallet_harness.dart';

/// Uplink's VPN as the app runs it (lib/vpn/vpn.dart; Matt, 2026-12-08), against a stand-in authority and node that
/// keep to relay/lib/vpn_authority.dart's and vpn_node.dart's routes and check the hub key's signatures, a stand-in
/// wallet over WalletConnect (test/support/wallet_harness.dart), and a tunnel that only says what it was told.
void main() {
  late FakeWcRelay relay;
  late FakeWallet theirs;
  late MemoryVault walletVault;
  late MemoryVpnVault vault;
  late FakeAuthority authority;
  late FakeVpnTunnel tunnel;
  late KeysSigner signer;
  final wallets = <Wallet>[];
  final vpns = <Vpn>[];

  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<Wallet> connected() async {
    final w = Wallet(config: testConfig, vault: walletVault, dial: relay.dial, open: (_) async => true, rpc: (c) => FakeChain(c).rpc, write: (_, _) async => true);
    wallets.add(w);
    await w.startConnecting();
    theirs.pair(w.connectUri!);
    await settle();
    expect(w.session, isNotNull, reason: w.connectProblem);
    return w;
  }

  Vpn make(Wallet w, {bool offered = true}) {
    final v = Vpn(
      authority: Uri.parse('https://auth.test/vpn'),
      tunnel: tunnel,
      wallet: w,
      signer: () => signer,
      vault: vault,
      transport: authority.transport,
      offered: offered,
      usageEvery: const Duration(hours: 1),
    );
    vpns.add(v);
    return v;
  }

  /// A personal_sign answer: 65 bytes, as a wallet gives one.
  final walletSig = '0x${'ab' * 65}';

  setUp(() {
    relay = FakeWcRelay();
    theirs = FakeWallet(relay);
    theirs.onRequest = (chain, method, params) => walletSig;
    walletVault = MemoryVault();
    vault = MemoryVpnVault();
    authority = FakeAuthority();
    tunnel = FakeVpnTunnel();
    signer = KeysSigner(NetKeys.generate());
  });

  tearDown(() async {
    for (final v in vpns) {
      v.dispose();
    }
    vpns.clear();
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
  });

  test('turning on: the nodes, a challenge, the wallet signs the words the authority checks, a lease, the node, the tunnel', () async {
    final v = make(await connected());
    await v.turnOn();
    expect(v.problem, isNull);
    expect(v.phase, VpnPhase.on);

    // Each request to the authority was signed with the hub key over its path, time and body.
    expect(authority.asked, ['GET /vpn/nodes', 'POST /vpn/challenge', 'POST /vpn/lease', 'POST /node-ewr/join']);
    expect(authority.badSignatures, 0);

    // The wallet was asked to sign, on Ethereum, the very words the authority builds.
    final asked = theirs.requests.single;
    expect(asked.method, 'personal_sign');
    expect(asked.chain, 'eip155:1');
    final params = asked.params as List;
    final lease = authority.leaseAsked!;
    final words = vpnWalletWords(wallet: myAddress.toLowerCase(), node: 'ewr', device: lease['device'] as String, hubId: signer.id, nonce: authority.nonce);
    expect(params, ['0x${NetCrypto.hex(utf8.encode(words))}', myAddress]);
    expect(words, startsWith('Uplink VPN\n\nConnect this device to the ewr relay.'));
    expect(lease['wallet'], myAddress.toLowerCase());
    expect(lease['walletSig'], walletSig);
    expect(lease['node'], 'ewr');

    // The node was handed the lease as the authority signed it, and the tunnel brought up with its answer; the key in
    // the config is the one the lease is for.
    expect(authority.joined.single, authority.signedLease);
    final up = tunnel.ups.single;
    expect(up.name, 'Uplink');
    final private = RegExp(r'PrivateKey = (\S+)').firstMatch(up.config)!.group(1)!;
    expect(base64Encode(X25519.publicKey(base64Decode(private))), lease['device']);
    expect(up.config, contains('Address = 10.64.4.2/32'));
    expect(up.config, contains('DNS = 10.64.0.1'));
    expect(up.config, contains('PublicKey = ${FakeAuthority.serverKey}'));
    expect(up.config, contains('Endpoint = 203.0.113.4:51820'));
    expect(up.config, contains('AllowedIPs = 0.0.0.0/0, ::/0'));
    expect(v.usage!.limit, 5 * FakeAuthority.gb);
    expect(v.node!.city, 'New Jersey');
  });

  test('within the lease a dropped tunnel comes back without the wallet, and so does an app started again', () async {
    final w = await connected();
    final v = make(w);
    await v.turnOn();
    expect(theirs.requests, hasLength(1));

    // A network changed: the platform says the tunnel is off.
    tunnel.say(VpnTunnelState.off);
    await settle();
    expect(v.phase, VpnPhase.on);
    expect(tunnel.ups, hasLength(2));
    expect(authority.joined, hasLength(2));
    expect(theirs.requests, hasLength(1), reason: 'no new signature within the lease');

    // The app started again, the tunnel gone meanwhile.
    tunnel.current = VpnTunnelState.off;
    final again = make(w);
    await again.resume();
    expect(again.phase, VpnPhase.on);
    expect(tunnel.ups, hasLength(3));
    expect(theirs.requests, hasLength(1));
    expect(authority.asked.where((a) => a == 'POST /vpn/lease'), hasLength(1));
  });

  // Matt, 2026-12-08: "update the VPN to not need to be signed for every connection".
  test('turning off ends the lease, and the next connection needs no signature: the wallet signed once', () async {
    final v = make(await connected());
    await v.turnOn();
    await v.turnOff();
    expect(v.phase, VpnPhase.off);
    expect(tunnel.downs, 1);
    expect(authority.ended, [authority.leaseId]);
    expect(v.held, isNull);
    await v.turnOn();
    expect(v.phase, VpnPhase.on);
    expect(theirs.requests, hasLength(1), reason: 'the wallet is bound: asked once');
    expect(authority.leaseAsked!.containsKey('walletSig'), isFalse);
    // A wallet the authority forgot (or bound elsewhere) is asked again, with a challenge of its own.
    await v.turnOff();
    authority.bound = null;
    await v.turnOn();
    expect(v.phase, VpnPhase.on);
    expect(theirs.requests, hasLength(2));
    expect(authority.leaseAsked!['walletSig'], walletSig);
    // A new key for the new lease.
    String keyOf(String config) => RegExp(r'PrivateKey = (\S+)').firstMatch(config)!.group(1)!;
    expect(keyOf(tunnel.ups[0].config), isNot(keyOf(tunnel.ups[1].config)));
  });

  test('a relay picked: the connection goes there; a full one is passed over unless picked', () async {
    authority.nodes.first['full'] = true;
    final v = make(await connected());
    await v.loadNodes();
    expect(v.node!.code, 'lhr', reason: 'the first relay with room');
    await v.choose('lhr');
    await v.turnOn();
    expect(authority.leaseAsked!['node'], 'lhr');
    expect(authority.asked.last, 'POST /node-lhr/join');
  });

  for (final code in ['too_new', 'wallet_taken', 'wallet_other', 'out_of_data', 'node_full', 'no_account']) {
    test('the authority says $code: off, and said in the app\'s own words', () async {
      authority.leaseRefusal = code;
      final v = make(await connected());
      await v.turnOn();
      expect(v.phase, VpnPhase.off);
      expect(v.wanted, isFalse);
      expect(v.problem!.code, code);
      expect(vpnProblemWords(v.problem!), isNot(contains('_')));
      expect(tunnel.ups, isEmpty);
    });
  }

  test('a wallet connected before signing was asked for: it is asked to connect again, and is not asked to sign', () async {
    theirs.methods = const ['eth_sendTransaction'];
    final v = make(await connected());
    await v.turnOn();
    expect(v.problem!.code, 'wallet');
    expect(v.problem!.reconnect, isTrue);
    expect(theirs.requests, isEmpty);
  });

  test('a wallet that says no, no wallet, no leave from the system, a device without the VPN', () async {
    theirs.onRequest = (chain, method, params) => const FakeWalletRefusal(4001, 'User rejected.');
    final w = await connected();
    final v = make(w);
    await v.turnOn();
    expect(v.problem!.code, 'wallet');
    expect(v.problem!.message, 'You said no in your wallet.');
    expect(authority.asked, isNot(contains('POST /vpn/lease')));

    tunnel.allow = false;
    await v.turnOn();
    expect(v.problem!.code, 'permission');

    // A Mac or phone build made without the VPN's signing carries no tunnel: coming soon, not a failure.
    tunnel.allow = true;
    tunnel.failPrepare = PlatformException(code: 'not_offered');
    await v.turnOn();
    expect(v.problem!.code, 'not_offered');
    expect(vpnProblemWords(v.problem!), 'The VPN is coming soon on this device.');
    tunnel.failPrepare = PlatformException(code: 'save');
    await v.turnOn();
    expect(v.problem!.code, 'tunnel');
    tunnel.failPrepare = null;
    tunnel.allow = false;
    await v.turnOn();
    expect(v.problem!.code, 'permission');

    final none = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial, open: (_) async => true, rpc: (c) => FakeChain(c).rpc, write: (_, _) async => true);
    wallets.add(none);
    tunnel.allow = true;
    final nobody = make(none);
    await nobody.turnOn();
    expect(nobody.problem!.code, 'no_wallet');

    final elsewhere = make(w, offered: false);
    final asked = tunnel.prepares;
    await elsewhere.turnOn();
    expect(elsewhere.problem!.code, 'not_offered');
    expect(tunnel.prepares, asked, reason: 'a device without the VPN asks nothing of the system');
  });

  test('while on, the month is asked: spent, the tunnel comes down; taken by another device, it ends here', () async {
    final v = make(await connected());
    await v.turnOn();
    authority.used = 2 * FakeAuthority.gb;
    await v.pollUsage();
    expect(v.usage!.used, 2 * FakeAuthority.gb);
    expect(v.phase, VpnPhase.on);

    authority.liveLease = 'f' * 32;
    await v.pollUsage();
    expect(v.phase, VpnPhase.off);
    expect(v.problem!.code, 'ended_elsewhere');
    expect(authority.ended, isEmpty, reason: 'the lease was another device\'s');

    authority.liveLease = null;
    await v.turnOn();
    authority.used = 5 * FakeAuthority.gb;
    await v.pollUsage();
    expect(v.phase, VpnPhase.off);
    expect(v.problem!.code, 'out_of_data');
  });

  test('buying more with Stardust: the month grows by the pack, the account is told what it has left; asked again under the same name where the answer was lost', () async {
    final told = <int>[];
    var asked = 0;
    final v = Vpn(authority: Uri.parse('https://auth.test/vpn'), tunnel: tunnel, wallet: await connected(), signer: () => signer, vault: vault, transport: authority.transport, offered: true, onStardust: told.add, askStardust: () => asked++);
    vpns.add(v);
    await v.loadNodes();
    expect(v.stardustPerGb, 200);
    expect(v.packs, [1, 5, 20]);

    // Before the wallet is linked by a first connection.
    expect(await v.buy(1), isFalse);
    expect(v.buyProblem!.code, 'buy_no_wallet');

    await v.turnOn();
    authority.loseBuyAnswers = 1;
    expect(await v.buy(1), isTrue);
    expect(authority.buys.values, [1], reason: 'bought once though asked twice');
    expect(authority.asked.where((a) => a == 'POST /vpn/buy'), hasLength(3));
    // The answer to the second asking says it was bought before, not what is left: that is asked for.
    expect(told, isEmpty);
    expect(asked, 1);
    expect(v.usage!.extra, FakeAuthority.gb);
    expect(v.usage!.limit, 6 * FakeAuthority.gb);

    expect(await v.buy(20), isFalse);
    expect(v.buyProblem!.code, 'not_enough');
    expect(vpnProblemWords(v.buyProblem!), 'You don\'t have enough stardust.');
    expect(await v.buy(1), isTrue);
    expect(told, [600]);
    await v.turnOff();
  });

  test('Wallet.signMessage: personal_sign with the words in hex, and a wallet that doesn\'t sign words is asked to reconnect', () async {
    final w = await connected();
    final s = await w.signMessage('hello');
    expect(s.signature, walletSig);
    expect(s.address, myAddress);
    expect(theirs.requests.single.params, ['0x68656c6c6f', myAddress]);
    theirs.onRequest = (chain, method, params) => const FakeWalletRefusal(5101, 'Unsupported method.');
    await expectLater(w.signMessage('hello'), throwsA(isA<WalletError>().having((e) => e.reconnect, 'reconnect', isTrue)));
    expect(w.session!.allows(WcClient.signMethods.evm), isTrue);
  });

  test('the methods a session was approved with are kept; one kept from before has none', () async {
    final w = await connected();
    final kept = WcSession.fromJson(w.session!.toJson())!;
    expect(kept.methods, ['eth_sendTransaction', 'personal_sign']);
    final old = Map<String, Object?>.of(w.session!.toJson())..remove('m');
    expect(WcSession.fromJson(old)!.allows('personal_sign'), isFalse);
  });

  test('the core\'s tunnel (Uplink alone): no prompt; up starts it and sends the app through its proxy as one user, '
      'moves to another node on the same port; its states said as they change; down stops it and goes straight', () async {
    final started = <String>[];
    final routed = <(int?, String?)>[];
    var said = 0, stops = 0;
    final t = CoreVpnTunnel(
      core: CoreVpnCalls(
        start: (config, user) {
          started.add(config);
          said = 1;
          return 40123;
        },
        state: () => said,
        stats: () => (rx: 10, tx: 20),
        stop: () => stops++,
      ),
      route: (port, user) => routed.add((port, user)),
      every: const Duration(milliseconds: 10),
    );
    final heard = <VpnTunnelState>[];
    final sub = t.states.listen(heard.add);
    expect(await t.prepare(), isTrue);
    await t.up('[Interface]\nA', name: vpnTunnelName);
    expect(routed.single, (40123, CoreVpnTunnel.user));
    expect(CoreVpnTunnel.user, hasLength(48));
    expect(await t.state(), VpnTunnelState.connecting);
    said = 2;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(await t.state(), VpnTunnelState.on);
    expect(await t.stats(), (rx: 10, tx: 20));
    await t.up('[Interface]\nB', name: vpnTunnelName);
    expect(started, hasLength(2));
    said = 3;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await t.down();
    expect(routed.last, (null, null));
    expect(stops, 1);
    expect(await t.state(), VpnTunnelState.off);
    expect(await t.stats(), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(heard.first, VpnTunnelState.connecting);
    expect(heard, containsAllInOrder([VpnTunnelState.on, VpnTunnelState.error, VpnTunnelState.off]));
    await sub.cancel();
  });
}
