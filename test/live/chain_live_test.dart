// ignore_for_file: avoid_print
/// Everything of Uplink's on Monad's testnet (chain 10143), against the real chain and the real relays: the app's chain
/// reader (lib/wallet/rpc.dart) straight and through the relay's /chain, Stardust v2 and its bridge
/// (lib/stardust/), usernames on Monad (lib/me/name_chain.dart), paid circles' CirclePass (lib/circles/paid_circle.dart),
/// the built-in wallet (lib/wallet/own_wallet.dart) and the VPN's authority (lib/vpn/vpn.dart).
///
///     UPLINK_LIVE=1 flutter test test/live/chain_live_test.dart
///
/// **Reads only; nothing is sent.** Where a test needs to know the contract would take what the app signs, it asks the
/// chain to run the call as the relay's payer would send it (`eth_call` with `from` the payer, the token's spender and
/// UplinkNames' registrar): the chain runs every check, signatures included, and keeps nothing. A call that would get
/// past the signature and stop on a balance this test's fresh wallet hasn't got (ERC20InsufficientBalance) is the
/// signature taken. No key under ~/.config is read; every wallet and identity here is made fresh by the test.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/paid_circle.dart';
import 'package:ghost_messaging/me/chain_stardust.dart';
import 'package:ghost_messaging/me/me.dart' show Me;
import 'package:ghost_messaging/me/name_chain.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/relay_web.dart';
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/stardust/stardust_bridge_api.dart';
import 'package:ghost_messaging/stardust/stardust_chain.dart';
import 'package:ghost_messaging/stardust/stardust_typed.dart';
import 'package:ghost_messaging/stardust/stardust_voucher.dart';
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/eth_tx.dart';
import 'package:ghost_messaging/wallet/own_wallet.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart' show WalletError;
import 'package:pointycastle/export.dart' show ECCurve_secp256r1;

import 'live_kit.dart';

// --- what the deployment record says (contracts/stardust/deployments/monad-testnet.json) ------------------------------

Map<String, Object?> get _d => Testnet.deployments;
Map<String, Object?> _at(Map<String, Object?> m, String path) {
  Object? v = m;
  for (final p in path.split('.')) {
    v = (v! as Map)[p];
  }
  return (v! as Map).cast<String, Object?>();
}

String _s(Map<String, Object?> m, String path) {
  final parts = path.split('.');
  final last = parts.removeLast();
  final holder = parts.isEmpty ? m : _at(m, parts.join('.'));
  return holder[last]! as String;
}

String get v2Token => _s(_d, 'v2.token.address');
String get v2Bridge => _s(_d, 'v2.bridge.address');
String get v1Token => _s(_d, 'token.address');
String get v1Bridge => _s(_d, 'bridge.address');
String get payer => _s(_d, 'v2.spender.address');
String get circlePass => _s(_d, 'circlePass.address');
String get names => _s(_d, 'names.address');
String get owner => _s(_d, 'v2.roles.owner');
String get guardian => _s(_d, 'v2.roles.guardian');
String get bridgeSigner => _s(_d, 'v2.roles.signer');

/// The first username on the chain (Matt's, 2026-12-10), and its claim as the record has it (names.firstClaim).
const firstName = 'matt';
String get firstClaimTx => _s(_d, 'names.firstClaim.tx');
int get firstClaimBlock => _at(_d, 'names.firstClaim')['block']! as int;

// --- ABI, as little as these reads need -------------------------------------------------------------------------------

String sel(String signature) => StardustCalls.hexOf(StardustCalls.selector(signature));
String word(BigInt v) => v.toRadixString(16).padLeft(64, '0');
String wordN(int v) => word(BigInt.from(v));
String wordA(String address) => address.substring(2).toLowerCase().padLeft(64, '0');
String wordB(List<int> b32) {
  expect(b32.length, 32);
  return NetCrypto.hex(b32);
}

Uint8List bytesOf(String hex) {
  final h = hex.startsWith('0x') ? hex.substring(2) : hex;
  return NetCrypto.unhex(h.length.isOdd ? '0$h' : h);
}

BigInt wordAt(List<int> b, int i) => b.sublist(i * 32, i * 32 + 32).fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x));
String addressAt(List<int> b, int i) => EthAddress.tidy('0x${NetCrypto.hex(b.sublist(i * 32 + 12, i * 32 + 32))}')!;

/// A `bytes` or `string` returned alone: its offset, its length, its bytes.
Uint8List dynamicAt(List<int> b, int i) {
  final at = wordAt(b, i).toInt();
  final n = wordAt(b.sublist(at), 0).toInt();
  return Uint8List.fromList(b.sublist(at + 32, at + 32 + n));
}

/// A `bytes` argument in the tail: its length and its bytes padded to words.
String tailBytes(List<int> b) => '${wordN(b.length)}${NetCrypto.hex(b)}${'00' * ((32 - b.length % 32) % 32)}';

/// Reads [signature] (no arguments) of [to], straight from Monad's server.
Future<Uint8List> read(String to, String signature, [String args = '']) async => bytesOf(await Testnet.ethCall(to, '${sel(signature)}$args'));
Future<BigInt> readN(String to, String signature, [String args = '']) async => wordAt(await read(to, signature, args), 0);
Future<String> readA(String to, String signature, [String args = '']) async => addressAt(await read(to, signature, args), 0);
Future<String> readW(String to, String signature, [String args = '']) async => '0x${NetCrypto.hex((await read(to, signature, args)).sublist(0, 32))}';

/// One JSON-RPC call to Monad's own server, its result or its error as it came (a revert's data with it).
Future<({Object? result, Map<String, Object?>? error})> rawRpc(String method, List<Object?> params) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(Uri.parse(Testnet.rpcUrl));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final m = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, Object?>;
    final e = m['error'];
    return (result: m['result'], error: e is Map ? e.cast<String, Object?>() : null);
  } finally {
    client.close(force: true);
  }
}

/// Runs [data] on [to] as [from] would send it, keeping nothing: null where it would go through, else the revert's
/// data ("0x…", the custom error's selector and arguments).
Future<String?> simulate(String to, String data, {required String from}) async {
  final r = await rawRpc('eth_call', [
    {'from': from, 'to': to, 'data': data},
    'latest',
  ]);
  final e = r.error;
  if (e == null) return null;
  final d = e['data'];
  if (d is! String) fail('eth_call failed without a revert: $e');
  return d.toLowerCase();
}

/// The address Monad's ecrecover (precompile 0x01) gets from [digest] and a 65-byte r‖s‖v [sig].
Future<String> ecrecoverOnChain(List<int> digest, List<int> sig) async {
  final v = sig[64] < 27 ? sig[64] + 27 : sig[64];
  final r = await Testnet.ethCall('0x0000000000000000000000000000000000000001', '0x${NetCrypto.hex(digest)}${wordN(v)}${NetCrypto.hex(sig.sublist(0, 32))}${NetCrypto.hex(sig.sublist(32, 64))}');
  expect(r.length, 66, reason: 'ecrecover gave no address: $r');
  return EthAddress.tidy('0x${r.substring(r.length - 40)}')!;
}

/// A P-256 key's (x, y), from the 33 bytes the app keeps.
({Uint8List x, Uint8List y}) uncompressed(List<int> compressed) {
  final p = ECCurve_secp256r1().curve.decodePoint(compressed)!.getEncoded(false);
  return (x: Uint8List.fromList(p.sublist(1, 33)), y: Uint8List.fromList(p.sublist(33, 65)));
}

/// A fresh built-in wallet, made as the app makes it: new recovery words, BIP-39's seed, m/44'/60'/0'/0/1; with its key
/// worked out the same way, for a transaction signed as OwnWallet.send signs it.
Future<({OwnWallet wallet, Uint8List key, List<String> words})> freshWallet() async {
  final words = AccountCrypto.newWords();
  final w = (await OwnWallet.fromWords(words))!;
  final key = AccountCrypto.derive(AccountCrypto.seedOf(words), OwnWallet.path);
  expect(AccountCrypto.addressOf(AccountCrypto.publicOf(key)), w.address, reason: 'the key worked out again makes the same wallet');
  return (wallet: w, key: key, words: words);
}

/// The app's chain reader through [r]'s /chain (as a device on that relay asks), counting what it asks.
class CountingRpc {
  CountingRpc();
  final List<String> methods = [];
  late final ChainRpc rpc = ChainRpc(OwnChain.chain, post: (url, body) {
    methods.add((jsonDecode(body) as Map)['method'] as String);
    return ChainRpc.post(url, body);
  });
}

/// The app's chain reader through the relay in use ([ChainRpc.relayHub], the box here).
ChainRpc viaRelay() => ChainRpc(OwnChain.chain);

/// The app's own straight reader (Monad's server asked from this device: NameChain.direct).
ChainRpc straight() => NameChain.direct();

String hexBlock(int n) => '0x${n.toRadixString(16)}';

/// Custom errors' selectors.
final errInsufficient = sel('ERC20InsufficientBalance(address,uint256,uint256)');
final errWrongSigner2 = sel('WrongSigner(address,address)');
final errWrongSigner1 = sel('WrongSigner(address)');
final errNotSpender = sel('NotSpender(address)');
final errNotRegistrar = sel('NotRegistrar(address)');
final errBadSignature = sel('BadSignature()');
final errNotHeld = sel('NotHeld(bytes32)');
final errNoTerms = sel('NoTerms()');
final errNothingDeposited = sel('NothingDeposited()');

void main() {
  final namesWas = OwnChain.names;
  setUpAll(() async {
    openNetwork();
    ChainRpc.relayHub = () => box.hub;
    ChainRpc.forget();
    NameChain.forgetProofs();
    // test/flutter_test_config.dart turns usernames on Monad off for every test; these name the contract the app ships
    // with (checked against lib/wallet/chains.dart's own text below).
    OwnChain.names = names;
    // As the app does at start (the way off): the tunnel has read its settings, so a connection isn't held 10 s for them
    // (Tunnel.connect, which the VPN's own asks go through).
    await Tunnel.instance.useForApp(AppState(), install: false);
  });
  tearDownAll(() => OwnChain.names = namesWas);

  // --- 1. the app's chain reader ---------------------------------------------------------------------------------------

  group('ChainRpc', () {
    test('Monad testnet is chain 10143 everywhere the app names it, and its server says so', () async {
      final id = hexNumber((await Testnet.call('eth_chainId', []))! as String).toInt();
      expect(id, Testnet.chainId);
      expect(OwnChain.chain.id, id);
      expect(StardustChain.monadTestnet.id, id);
      expect(_d['chain'], id);
      expect(OwnChain.chain.rpc, contains(Testnet.rpcUrl));
      expect(OwnChain.stardustToken, v2Token, reason: 'the built-in wallet reads v2\'s token');
      expect(StardustChain.monadTestnet.token, v2Token);
      expect(StardustChain.monadTestnet.bridge, v2Bridge);
      expect(OwnChain.circlePass, circlePass);
      // OwnChain.names as the app ships it (a test turns it off: test/flutter_test_config.dart).
      final shipped = RegExp(r"static String\? names = '(0x[0-9a-fA-F]{40})'").firstMatch(File('lib/wallet/chains.dart').readAsStringSync())?.group(1);
      expect(shipped, names);
    }, skip: unlessLive);

    test('through the relay and straight, the app reads the same chain (fixed block)', () async {
      final relay = viaRelay(), direct = straight();
      final heads = await timed('head through the relay and straight', () => Future.wait([relay.head(), direct.head()]));
      print('head: relay ${heads[0]}, straight ${heads[1]}');
      expect((heads[0] - heads[1]).abs(), lessThan(200), reason: 'the relay passes on the same chain, not one far behind');
      final at = hexBlock(heads[1] - 5);
      for (final ask in <(String, List<Object?>)>[
        ('eth_getBalance', [payer, at]),
        ('eth_getTransactionCount', [payer, at]),
        ('eth_call', [{'to': v2Token, 'data': sel('totalSupply()')}, at]),
        ('eth_getCode', [names, at]),
        ('eth_getBlockByNumber', [at, false]),
      ]) {
        final a = await relay.call(ask.$1, ask.$2), b = await direct.call(ask.$1, ask.$2);
        expect(jsonEncode(a), jsonEncode(b), reason: '${ask.$1} through the relay and straight');
      }
      // The app's own helpers, through the relay.
      expect(await relay.balance(payer), greaterThan(BigInt.zero));
      expect(await relay.hasCode(v2Token), isTrue);
      expect(await relay.hasCode(payer), isFalse);
      expect(await relay.tokenBalance(v2Token, EthAddress.zero), BigInt.zero);
      expect(await relay.nonce(payer), greaterThan(BigInt.zero));
      expect(await relay.baseFee(), greaterThan(BigInt.zero));
      expect(await relay.priorityFee(), greaterThanOrEqualTo(BigInt.zero));
      final gas = await relay.estimateGas({'from': payer, 'to': '0x000000000000000000000000000000000000dEaD', 'value': '0x1', 'data': '0x'});
      print('a plain transfer\'s gas: $gas (WalletChain.plainGas ${WalletChain.plainGas})');
      expect(gas, BigInt.from(WalletChain.plainGas));
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

    test('the relay refuses eth_getLogs, and the app sees a refusal (RpcError), not an answer', () async {
      final head = await straight().head();
      final logs = [
        {'fromBlock': hexBlock(head - 10), 'toBlock': hexBlock(head), 'address': names},
      ];
      // Monad's own server answers it (the relay is what refuses)…
      final r = await rawRpc('eth_getLogs', logs);
      expect(r.error, isNull, reason: 'Monad itself answers eth_getLogs');
      // …and the relay doesn't pass it on.
      await expectLater(viaRelay().call('eth_getLogs', logs), throwsA(isA<RpcError>()));
      // Nor anything it doesn't list (eth_chainId isn't one the app asks).
      await expectLater(viaRelay().call('eth_chainId', const []), throwsA(isA<RpcError>()));
      // The relay names itself as what passed (or refused) it: x-relay-pass: chain.
      final url = relayHttpAt(box.hub, '/chain', query: {'u': Testnet.rpcUrl})!;
      final client = HttpClient();
      try {
        final req = await client.postUrl(url);
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'eth_getLogs', 'params': logs}));
        final res = await req.close();
        await res.drain<void>();
        expect(res.statusCode, HttpStatus.badRequest);
        expect(res.headers.value(relayPassHeader), 'chain');
      } finally {
        client.close(force: true);
      }
    }, skip: unlessLive);

    test('every official relay passes the app\'s chain reads on (a device asks its nearest)', () async {
      final head = await straight().head();
      final problems = <String>[];
      final was = ChainRpc.relayHub;
      try {
        for (final r in liveRelays) {
          ChainRpc.relayHub = () => r.hub;
          final t0 = DateTime.now();
          try {
            final h = await ChainRpc(OwnChain.chain).head();
            final ms = DateTime.now().difference(t0).inMilliseconds;
            print('${r.code} /chain: head $h in $ms ms');
            if ((h - head).abs() > 400) problems.add('${r.code}: head $h, straight $head');
          } catch (e) {
            problems.add('${r.code}: $e');
          }
        }
      } finally {
        ChainRpc.relayHub = was;
      }
      expect(problems, isEmpty);
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

    test('a transfer and its receipt read through the relay as straight, and the trace the app asks for', () async {
      final proof = await NameChain.proof(Me.nameKeyOf(firstName));
      final hash = proof?.tx;
      expect(hash, isNotNull, reason: 'the first claim is found');
      final relay = viaRelay(), direct = straight();
      final t = await relay.transaction(hash!), t2 = await direct.transaction(hash);
      expect(t, isNotNull);
      expect(t!.from.toLowerCase(), payer.toLowerCase(), reason: 'the registrar (the relay\'s payer) sent it');
      expect(t.to!.toLowerCase(), names.toLowerCase());
      expect(t.value, BigInt.zero);
      expect(t2!.from, t.from);
      final rc = await relay.receipt(hash);
      expect(rc, isNotNull);
      expect(rc!.ok, isTrue);
      expect(rc.block, firstClaimBlock);
      expect(rc.logs.any((l) => l.address == names.toLowerCase() && l.topics.first == NameChain.claimedTopic), isTrue);
      // debug_traceTransaction (ChainRpc.innerMoves, for a smart account's payment): one with no coins moves none.
      try {
        final moves = await relay.innerMoves(hash);
        print('innerMoves of the claim: $moves');
        expect(moves, isEmpty);
      } on RpcError catch (e) {
        print('debug_traceTransaction not offered through the relay: $e');
        fail('the relay lists debug_traceTransaction and the app asks it for smart-account payments: $e');
      }
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));
  });

  // --- 2. Stardust v2 --------------------------------------------------------------------------------------------------

  group('Stardust v2', () {
    test('the token reads as the app expects: name, symbol, 18 places, cap, roles, type hashes', () async {
      final name = utf8.decode(dynamicAt(await read(v2Token, 'name()'), 0));
      final symbol = utf8.decode(dynamicAt(await read(v2Token, 'symbol()'), 0));
      final decimals = await readN(v2Token, 'decimals()');
      final supply = await readN(v2Token, 'totalSupply()');
      final cap = await readN(v2Token, 'cap()');
      print('Stardust v2: $name ($symbol), $decimals places, supply ${StardustUnits.words(supply)} of ${StardustUnits.words(cap)}');
      expect(name, _s(_d, 'v2.token.name'));
      expect(symbol, _s(_d, 'v2.token.symbol'));
      expect(decimals.toInt(), StardustUnits.places);
      expect(cap, StardustUnits.ofWhole(BigInt.parse(_s(_d, 'v2.token.cap'))));
      expect(supply <= cap, isTrue);
      expect(StardustUnits.wholeOf(supply), isNotNull, reason: 'only whole Stardust is ever minted');
      expect(await readN(v2Token, 'WHOLE()'), StardustUnits.one);
      expect(await readW(v2Token, 'SPEND_TYPEHASH()'), '0x${NetCrypto.hex(StardustTypes.spendHash)}');
      expect(await readW(v2Token, 'TRANSFER_TYPEHASH()'), '0x${NetCrypto.hex(StardustTypes.transferHash)}');
      expect(await readA(v2Token, 'minter()'), v2Bridge);
      expect(await readA(v2Token, 'spender()'), payer);
      expect(await readA(v2Token, 'owner()'), owner);
      expect(await readA(v2Token, 'guardian()'), guardian);
      expect(await readN(v2Token, 'paused()'), BigInt.zero, reason: 'Stardust v2 is not paused');
    }, skip: unlessLive);

    test('the domain the app signs spends and sends under is the token\'s DOMAIN_SEPARATOR', () async {
      final chain = await readW(v2Token, 'domainSeparator()');
      final app = '0x${NetCrypto.hex(StardustTypes.domain(chainId: Testnet.chainId, token: v2Token))}';
      expect(app, chain);
      expect(chain, _s(_d, 'v2.token.domainSeparator'));
      // EIP-5267's eip712Domain(), where the token has it (OpenZeppelin's EIP712 does): name, version, chain, contract.
      final d = await read(v2Token, 'eip712Domain()');
      expect(utf8.decode(dynamicAt(d, 1)), StardustTypes.domainName);
      expect(utf8.decode(dynamicAt(d, 2)), StardustTypes.domainVersion);
      expect(wordAt(d, 3).toInt(), Testnet.chainId);
      expect(addressAt(d, 4), v2Token);
    }, skip: unlessLive);

    test('a Spend and a Transfer the built-in wallet signs are taken by the token (run as the payer would send them)', () async {
      final me = await freshWallet(), friend = await freshWallet();
      final from = me.wallet.address;
      final nonce = await readN(v2Token, 'nonces(address)', wordA(from));
      expect(nonce, BigInt.zero, reason: 'a fresh wallet has used no nonce');
      final deadline = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600;
      const n = 3;

      // A Spend as the relay asks it (relay/lib/stardust_v2.dart's `typed`), read and checked as the app reads it.
      final spendJson = {
        'domain': {'name': 'Stardust', 'version': '2', 'chainId': Testnet.chainId, 'verifyingContract': v2Token.toLowerCase()},
        'primaryType': 'Spend',
        'message': {'from': from.toLowerCase(), 'amount': StardustUnits.of(n).toString(), 'what': '0x${NetCrypto.hex(StardustTypes.what('shop:e2e-live'))}', 'nonce': '$nonce', 'deadline': deadline},
      };
      final spend = StardustTyped.fromJson(spendJson)!;
      expect(spend.problemFor(wallet: from, chain: Testnet.chainId, token: v2Token, n: n, what: 'shop:e2e-live', now: DateTime.now()), isNull);
      final spendArgs = '${wordA(from)}${word(StardustUnits.of(n))}${wordB(StardustTypes.what('shop:e2e-live'))}${word(nonce)}${wordN(deadline)}';
      expect(await readW(v2Token, 'spendDigest((address,uint256,bytes32,uint256,uint64))', spendArgs), '0x${NetCrypto.hex(spend.digest)}', reason: 'the app\'s Spend digest is the token\'s');
      final spendSig = bytesOf(me.wallet.signDigestHex(spend.digest));
      expect(Eip712.signer(spend.digest, spendSig), from);
      expect(await ecrecoverOnChain(spend.digest, spendSig), from, reason: 'Monad\'s ecrecover gets the wallet from the app\'s signature');
      String spendCall(List<int> sig) => '${sel('spendWithSig((address,uint256,bytes32,uint256,uint64),bytes)')}$spendArgs${wordN(6 * 32)}${tailBytes(sig)}';
      // As the payer: past the signature, and stopped only by the fresh wallet's empty balance.
      final asPayer = await simulate(v2Token, spendCall(spendSig), from: payer);
      expect(asPayer, startsWith(errInsufficient), reason: 'the signature is taken; the burn finds no balance');
      expect(addressAt(bytesOf(asPayer!.substring(10)), 0), from);
      // A signature over anything else is refused as WrongSigner, from anyone but the payer as NotSpender.
      final other = bytesOf(friend.wallet.signDigestHex(spend.digest));
      expect(await simulate(v2Token, spendCall(other), from: payer), startsWith(errWrongSigner2));
      expect(await simulate(v2Token, spendCall(spendSig), from: from), startsWith(errNotSpender));

      // A Transfer to a friend's wallet.
      final to = friend.wallet.address;
      final transferJson = {
        'domain': {'name': 'Stardust', 'version': '2', 'chainId': Testnet.chainId, 'verifyingContract': v2Token},
        'primaryType': 'Transfer',
        'message': {'from': from, 'to': to, 'amount': StardustUnits.of(n).toString(), 'nonce': '$nonce', 'deadline': deadline},
      };
      final transfer = StardustTyped.fromJson(transferJson)!;
      expect(transfer.problemFor(wallet: from, chain: Testnet.chainId, token: v2Token, n: n, what: 'send:e2e', send: true, to: to, now: DateTime.now()), isNull);
      final transferArgs = '${wordA(from)}${wordA(to)}${word(StardustUnits.of(n))}${word(nonce)}${wordN(deadline)}';
      expect(await readW(v2Token, 'transferDigest((address,address,uint256,uint256,uint64))', transferArgs), '0x${NetCrypto.hex(transfer.digest)}');
      final transferSig = bytesOf(me.wallet.signDigestHex(transfer.digest));
      final asPayer2 = await simulate(v2Token, '${sel('transferWithSig((address,address,uint256,uint256,uint64),bytes)')}$transferArgs${wordN(6 * 32)}${tailBytes(transferSig)}', from: payer);
      expect(asPayer2, startsWith(errInsufficient), reason: 'the send\'s signature is taken; the move finds no balance');
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

    test('the bridge (v2) reads as the record and the relay say: token, signer, limits, not paused', () async {
      expect(await readA(v2Bridge, 'token()'), v2Token);
      expect(await readA(v2Bridge, 'signer()'), bridgeSigner);
      expect(await readA(v2Bridge, 'guardian()'), guardian);
      expect(await readA(v2Bridge, 'owner()'), owner);
      expect(await readN(v2Bridge, 'paused()'), BigInt.zero);
      final most = await readN(v2Bridge, 'maxPerClaim()'), day = await readN(v2Bridge, 'dailyMintCap()'), hard = await readN(v2Bridge, 'hardDailyCap()');
      expect(most, StardustUnits.ofWhole(BigInt.parse(_s(_d, 'v2.bridge.maxPerClaim'))));
      expect(day, StardustUnits.ofWhole(BigInt.parse(_s(_d, 'v2.bridge.dailyMintCap'))));
      expect(hard, StardustUnits.ofWhole(BigInt.parse(_s(_d, 'v2.bridge.hardDailyCap'))));
      final left = await readN(v2Bridge, 'mintable()');
      print('bridge v2: ${StardustUnits.words(left)} mintable now of ${StardustUnits.words(day)} a day');
      expect(left <= day, isTrue);
      expect(await readW(v2Bridge, 'VOUCHER_TYPEHASH()'), '0x${NetCrypto.hex(StardustVoucher.typeHash)}');
      expect(await readW(v2Bridge, 'domainSeparator()'), _s(_d, 'v2.bridge.domainSeparator'));
      expect(await readN(v1Bridge, 'paused()'), BigInt.one, reason: 'v1\'s bridge was paused when v2 went live');
      expect(await readW(v1Bridge, 'domainSeparator()'), _s(_d, 'bridge.domainSeparator'));
      // Every bridge the app knows, v2's and the paused v1 ones: the domain it has on the chain is the one the app
      // hashes a voucher naming it under, so an old v1 voucher still checks against v1's bridge.
      expect(StardustChain.monadTestnet.bridges.map((b) => b.address), containsAll([v2Bridge, v1Bridge]));
      for (final b in StardustChain.monadTestnet.bridges) {
        final there = StardustVoucher(to: payer, amount: StardustUnits.one, id: '0x${'01' * 32}', deadline: 1767225600, chain: Testnet.chainId, bridge: b.address);
        expect(await readW(b.address, 'domainSeparator()'), '0x${NetCrypto.hex(there.domainSeparator!)}', reason: '$b');
        expect(await readN(b.address, 'paused()'), EthAddress.same(b.address, v2Bridge) ? BigInt.zero : BigInt.one, reason: '$b');
      }
    }, skip: unlessLive);

    test('a voucher for the bridge the app names is hashed under that bridge\'s own domain', () async {
      // StardustChain.monadTestnet names v2's bridge; a voucher the app checks (StardustBridgeApi.checked, the open
      // vouchers' Claim on the Withdraw screen) must hash as that bridge does, or a good voucher reads as forged.
      final bridge = StardustChain.monadTestnet.bridge!;
      expect(bridge, v2Bridge);
      final chainDomain = await readW(bridge, 'domainSeparator()');
      final holder = await freshWallet();
      final v = StardustVoucher(to: holder.wallet.address, amount: StardustUnits.of(5), id: '0x${NetCrypto.hex(NetCrypto.randomBytes(32))}', deadline: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600, chain: Testnet.chainId, bridge: bridge);
      final chainDigest = await readW(bridge, 'digest((address,uint256,bytes32,uint64))', '${wordA(v.to)}${word(v.amount)}${wordB(v.idBytes)}${wordN(v.deadline)}');
      // The struct is right: hashed under the bridge's real domain ("Stardust Bridge", "2") the app's struct hash
      // gives the bridge's digest.
      final underV2 = Eip712.digest(Eip712.domainSeparator(name: 'Stardust Bridge', version: '2', chainId: Testnet.chainId, verifyingContract: bridge), v.structHash);
      expect('0x${NetCrypto.hex(underV2)}', chainDigest);
      // The claim call the app makes decodes on the bridge: signed by a key of this test's over the bridge's digest, the
      // bridge gets as far as the signer, and names this test's key (WrongSigner(recovered)).
      final signed = v.withSignature(AccountCrypto.signHash(holder.key, underV2));
      final r = await simulate(bridge, signed.claimCall(), from: holder.wallet.address);
      expect(r, startsWith(errWrongSigner1));
      expect(addressAt(bytesOf(r!.substring(10)), 0), holder.wallet.address, reason: 'the app\'s claim call data is what the bridge reads');
      // What the app hashes: the domain of the bridge the voucher names, v2's ("Stardust Bridge", "2"). Until
      // 2026-12-11 it hashed every voucher under v1's "1", so a good v2 voucher read as signed by nobody.
      expect(v.domainVersion, StardustBridgeAt.v2);
      expect('0x${NetCrypto.hex(v.domainSeparator!)}', chainDomain, reason: 'StardustVoucher hashes under ("Stardust Bridge", "${v.domainVersion}"); the v2 bridge it names is ("Stardust Bridge", "2")');
      expect('0x${NetCrypto.hex(v.digest!)}', chainDigest);
      expect(signed.signer(), holder.wallet.address, reason: 'the app reads the signer the bridge reads');
    }, skip: unlessLive);

    test('GET /stardust agrees with the chain, read with the app\'s own StardustBridgeApi', () async {
      final r = await relayGet(box, '/stardust');
      expect(r.status, 200);
      final j = (r.body! as Map).cast<String, Object?>();
      print('GET /stardust: ${r.text}');
      expect(j['on'], isTrue);
      final api = StardustBridgeApi(hubUrl: box.hub, signer: null);
      final v2 = await api.v2();
      expect(v2, isNotNull, reason: 'the relay says v2 is on');
      expect(v2!.chain, Testnet.chainId);
      expect(v2.token, v2Token);
      expect(v2.bridge, v2Bridge);
      expect(v2.spender, payer);
      // The chain's own word for each.
      expect(await readA(v2Token, 'minter()'), v2.bridge);
      expect(await readA(v2Token, 'spender()'), v2.spender);
      expect(await readA(v2Bridge, 'token()'), v2.token);
      expect(v2.onChain.token, StardustChain.monadTestnet.token);
      expect(v2.onChain.bridge, StardustChain.monadTestnet.bridge);
      // The signer the app checks vouchers against is the bridge's (both bridges').
      final signer = await api.bridgeSigner();
      expect(EthAddress.tidy(signer), await readA(v2Bridge, 'signer()'));
      expect(EthAddress.tidy(signer), await readA(v1Bridge, 'signer()'));
      // The top level still names v1's token and bridge (withdraw and deposit, refused under v2: chain_only).
      expect(EthAddress.tidy(j['token']! as String), v1Token);
      expect(EthAddress.tidy(j['bridge']! as String), v1Bridge);
      expect(j['chain'], Testnet.chainId);
      final rules = (j['rules']! as Map).cast<String, Object?>();
      expect(StardustUnits.of(rules['most']! as int), await readN(v2Bridge, 'maxPerClaim()'), reason: 'the most one withdrawal may be is the bridge\'s maxPerClaim');
      expect(rules['walletWaitFreeLeft'], isA<int>());
      print('places left without the wallet wait: ${rules['walletWaitFreeLeft']}');
    }, skip: unlessLive);

    test('a fresh identity asks the relay as the app does: its Stardust on chain, and a spend refused (no wallet)', () async {
      final keys = NetKeys.generate();
      final api = StardustBridgeApi(hubUrl: box.hub, signer: KeysSigner(keys));
      final souls = await timed('POST /stardust/souls', api.souls);
      print('souls for a fresh identity: $souls');
      final chain = ChainStardust.from(souls['chain']);
      expect(chain, isNotNull, reason: 'v2 is on, so the souls message says the chain');
      expect(chain!.chain, Testnet.chainId);
      expect(EthAddress.tidy(chain.token), v2Token);
      expect(chain.wallet, isNull);
      expect(chain.balance, 0);
      // A spend with no wallet linked: refused before anything is signed or sent.
      await expectLater(api.spend({'kind': 'shop', 'item': 'frame:galaxy'}), throwsA(isA<StardustMoveError>().having((e) => e.code, 'code', 'no_wallet')));
      // Withdrawing (v1's way) is closed under v2.
      await expectLater(api.withdraw(1000, to: (await freshWallet()).wallet.address), throwsA(isA<StardustMoveError>().having((e) => e.code, 'code', 'chain_only')));
    }, skip: unlessLive);
  });

  // --- 3. usernames on Monad -------------------------------------------------------------------------------------------

  group('usernames on Monad', () {
    test('UplinkNames reads as the record says: registrar the payer, not paused, its words the app\'s', () async {
      expect(await readA(names, 'registrar()'), payer);
      expect(await readA(names, 'guardian()'), _s(_d, 'names.guardian'));
      expect(await readA(names, 'owner()'), _s(_d, 'names.owner'));
      expect(await readN(names, 'paused()'), BigInt.zero);
      expect(utf8.decode(dynamicAt(await read(names, 'WORDS()'), 0)), NameChain.words);
      expect((await readN(names, 'CLAIM()')).toInt(), NameChain.claimOp);
      expect((await readN(names, 'RELEASE()')).toInt(), NameChain.releaseOp);
      expect(NameChain.holderOfCall('00' * 32).substring(0, 10), sel('holderOf(bytes32)'));
      expect(NameChain.claimedTopic, '0x${NetCrypto.hex(keccak256(utf8.encode('Claimed(bytes32,bytes16,bytes)')))}');
    }, skip: unlessLive);

    test('@matt\'s record reads back through the relay and straight, and its claim is found without eth_getLogs', () async {
      final nameKey = Me.nameKeyOf(firstName);
      final relayHolder = await NameChain.holder(nameKey, via: viaRelay());
      final straightHolder = await NameChain.holder(nameKey, via: straight());
      expect(relayHolder, isNotNull);
      expect(relayHolder, straightHolder);
      final key = base64Decode(relayHolder!.key);
      expect(NetCrypto.idOf(key), relayHolder.id, reason: 'the key makes its id');
      final xy = uncompressed(key);
      final onChainId = await read(names, 'idOf(uint8,bytes32)', '${wordN(key[0])}${wordB(xy.x)}');
      expect(NetCrypto.hex(onChainId.sublist(0, 16)), relayHolder.id, reason: 'the contract makes the same id');
      final raw = await Testnet.ethCall(names, NameChain.holderOfCall(nameKey));
      final since = NameChain.sinceFrom(raw)!;
      print('@$firstName: id ${relayHolder.id}, since $since');

      NameChain.forgetProofs();
      final counted = CountingRpc();
      final proof = await timed('NameChain.proof (through the relay)', () => NameChain.proof(nameKey, via: counted.rpc));
      print('proof read ${counted.methods.length} times: ${counted.methods.join(', ')}');
      expect(proof, isNotNull);
      expect(proof!.id, relayHolder.id);
      expect(proof.since, since);
      expect(proof.searched, isTrue);
      expect(proof.tx, firstClaimTx);
      expect(proof.id, _s(_d, 'names.firstClaim.id'));
      expect(proof.page, NameChain.txPage(proof.tx!));
      expect(counted.methods, isNot(contains('eth_getLogs')));
      expect(counted.methods.length, lessThanOrEqualTo(30), reason: 'about eleven reads, far under the search\'s 48 + 16');
      final rc = await straight().receipt(proof.tx!);
      expect(rc!.block, firstClaimBlock);
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

    test('the relay\'s whois for @matt agrees with the chain (the "Verified on Monad" pill\'s reading)', () async {
      final me = await LiveInstall.up(box);
      final said = Completer<Map<String, dynamic>>();
      final sub = me.hub.handles.listen((m) {
        if (m['dir'] == 'whois' && !said.isCompleted) said.complete(m);
      });
      addTearDown(sub.cancel);
      expect(me.hub.sayHandles({'dir': 'whois', 'name': firstName}), isTrue);
      final w = await said.future.timeout(const Duration(seconds: 20));
      print('whois $firstName: id ${w['id']}, chain ${w['chain']}');
      expect(w['id'], isA<String>());
      expect(w['chain'], isTrue, reason: 'the relay knows @$firstName is on the chain');
      final verdict = await NameChain.compare(Me.nameKeyOf(firstName), relayId: w['id'] as String, relayKey: w['key'] as String, move: w['move'], via: straight());
      expect(verdict.verdict, NameChainVerdict.same);
      expect(verdict.chainId, w['id']);
      // A name nobody holds reads as not on the chain.
      final nobody = await NameChain.compare(Me.nameKeyOf('e2e_${NetCrypto.hex(NetCrypto.randomBytes(5))}'), relayId: '', relayKey: '', via: straight());
      expect(nobody.verdict, NameChainVerdict.notOnChain);
    }, skip: unlessLive);

    test('the bytes a fresh identity signs for a claim and a release are the contract\'s, and its claim would be taken', () async {
      final keys = NetKeys.generate();
      final signer = KeysSigner(keys);
      final name = 'e2e_${NetCrypto.hex(NetCrypto.randomBytes(5))}';
      final nameKey = NetCrypto.unhex(Me.nameKeyOf(name));
      final key = signer.publicKey;
      final xy = uncompressed(key);
      final id = NetCrypto.idOf(key);
      final nonce = (await readN(names, 'nonceOf(bytes16)', '$id${'00' * 16}')).toInt();
      expect(nonce, 0, reason: 'a fresh identity has signed nothing');
      final deadline = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      for (final op in [NameChain.claimOp, NameChain.releaseOp]) {
        final app = NameChain.signedBytes(chainId: Testnet.chainId, contract: names, op: op, nameKey: nameKey, key: key, nonce: nonce, deadline: deadline);
        final chain = dynamicAt(await read(names, 'signedBytes(uint8,bytes32,uint8,bytes32,uint64,uint64)', '${wordN(op)}${wordB(nameKey)}${wordN(key[0])}${wordB(xy.x)}${wordN(nonce)}${wordN(deadline)}'), 0);
        expect(NetCrypto.hex(app), NetCrypto.hex(chain), reason: 'op $op: the app\'s signed bytes are the contract\'s');
      }
      final bytes = NameChain.signedBytes(chainId: Testnet.chainId, contract: names, op: NameChain.claimOp, nameKey: nameKey, key: key, nonce: nonce, deadline: deadline);
      final sig = await signer.sign(bytes); // as Me._toChain signs it: the identity key, r‖s
      expect(sig.length, 64);
      // Monad's P256VERIFY (0x100), which the contract's check uses.
      final p256 = await Testnet.ethCall('0x0000000000000000000000000000000000000100', '0x${NetCrypto.hex(NetCrypto.sha256(bytes))}${NetCrypto.hex(sig)}${NetCrypto.hex(xy.x)}${NetCrypto.hex(xy.y)}');
      expect(hexNumber(p256), BigInt.one, reason: 'P256VERIFY takes the identity key\'s signature');
      // The claim as the relay sends it (claim(nameKey, x, y, deadline, r, s)), run as the registrar: it would go through.
      String claim(List<int> s) => '${sel('claim(bytes32,bytes32,bytes32,uint64,bytes32,bytes32)')}${wordB(nameKey)}${wordB(xy.x)}${wordB(xy.y)}${wordN(deadline)}${NetCrypto.hex(s)}';
      expect(await simulate(names, claim(sig), from: payer), isNull, reason: 'UplinkNames would take this claim from the registrar');
      // Signed over other bytes, refused; sent by anyone else, refused.
      final wrong = await signer.sign(NameChain.signedBytes(chainId: Testnet.chainId, contract: names, op: NameChain.claimOp, nameKey: nameKey, key: key, nonce: nonce + 1, deadline: deadline));
      expect(await simulate(names, claim(wrong), from: payer), errBadSignature);
      expect(await simulate(names, claim(sig), from: (await freshWallet()).wallet.address), startsWith(errNotRegistrar));
      // A release of a name nobody holds is refused as not held (anyone may send a release).
      final release = NameChain.signedBytes(chainId: Testnet.chainId, contract: names, op: NameChain.releaseOp, nameKey: nameKey, key: key, nonce: nonce, deadline: deadline);
      final rs = await signer.sign(release);
      expect(await simulate(names, '${sel('release(bytes32,bytes32,uint64,bytes32,bytes32)')}${wordB(nameKey)}${wordB(xy.y)}${wordN(deadline)}${NetCrypto.hex(rs)}', from: payer), startsWith(errNotHeld));
    }, skip: unlessLive);
  });

  // --- 4. CirclePass ---------------------------------------------------------------------------------------------------

  group('CirclePass', () {
    test('its parameters: v2\'s token, a 5% fee to the treasury, the owner, its constants and domain', () async {
      expect(await readA(circlePass, 'token()'), v2Token, reason: 'paid in Stardust v2');
      expect((await readN(circlePass, 'feeBps()')).toInt(), 500);
      expect(await readA(circlePass, 'treasury()'), _s(_d, 'circlePass.treasury'));
      expect(await readA(circlePass, 'owner()'), _s(_d, 'circlePass.owner'));
      expect(await readN(circlePass, 'NOTICE()'), BigInt.from(7 * 86400));
      expect((await readN(circlePass, 'MAX_FEE_BPS()')).toInt(), 1000);
      expect((await readN(circlePass, 'MAX_PERIODS()')).toInt(), 3650);
      expect(await readN(circlePass, 'FOREVER()'), PaidAccess.forever);
      // The receipt it takes, as the app chooses it: one that names its post, but for the passes from before those.
      final before = OwnChain.circlePassesBefore.contains(circlePass.toLowerCase());
      expect(await readW(circlePass, 'SPEND_TYPEHASH()'), '0x${NetCrypto.hex(before ? SpendReceipt.typeHashBefore : SpendReceipt.typeHash)}');
      final domain = await readW(circlePass, 'domainSeparator()');
      expect(domain, _s(_d, 'circlePass.domainSeparator'));
      expect('0x${NetCrypto.hex(Eip712.domainSeparator(name: 'Uplink Circle Pass', version: '1', chainId: Testnet.chainId, verifyingContract: OwnChain.circlePass!))}', domain);
    }, skip: unlessLive);

    test('the app\'s CirclePass calls decode on the real contract, its reads through the relay, a receipt it signs', () async {
      final circleOwner = await freshWallet(), member = await freshWallet();
      final p = CirclePay(owner: circleOwner.wallet.address, tag: CirclePay.newTag(), chain: Testnet.chainId, contract: OwnChain.circlePass!, price: StardustUnits.of(10), periodDays: 30, postPrice: StardustUnits.of(1));
      expect(p.here, isTrue);
      final id = NetKeys.generate().id;
      // Read as the app reads: PaidAccess through the relay's /chain.
      final access = PaidAccess();
      expect(await access.until(p, id), 0, reason: 'never bought');
      final a = await access.account(p, id, member.wallet.address);
      expect([a.deposited, a.collected, a.leavingAt, a.epoch], [BigInt.zero, BigInt.zero, 0, 0]);
      final t = await access.terms(p);
      expect(t.payee, EthAddress.zero, reason: 'no terms yet');
      expect(t.price, BigInt.zero);
      // circleOf, as the contract keys a circle (keccak(abi.encode(owner, tag))).
      expect(await readW(circlePass, 'circleOf(address,bytes32)', '${wordA(p.owner)}${wordB(p.tagBytes)}'), '0x${NetCrypto.hex(keccak256([...bytesOf(wordA(p.owner)), ...p.tagBytes]))}');
      // setTerms as the owner's wallet sends it would go through (the selector and arguments are the contract's).
      expect(await simulate(circlePass, PassCalls.setTermsCall(p, circleOwner.wallet.address), from: circleOwner.wallet.address), isNull);
      // With no terms on the chain, buying and depositing stop at NoTerms; collecting at NothingDeposited.
      expect(await simulate(circlePass, PassCalls.buyCall(p, id, 1, p.price), from: member.wallet.address), errNoTerms);
      expect(await simulate(circlePass, PassCalls.depositCall(p, id, p.postPrice), from: member.wallet.address), errNoTerms);
      // A post's receipt: the app's digest is the contract's, and Monad's ecrecover gets the member's wallet from it.
      final total = StardustUnits.of(2);
      final r = SpendReceipt.sign(p, id, 'e2e', member.wallet.address, 0, total, member.wallet.signDigest);
      expect(r.signedFor(p, id, 'e2e'), isTrue);
      // Whichever CirclePass is deployed: the ones from before receipts named their post, or the one that does.
      final post = r.post;
      final chainDigest = await readW(circlePass, 'spendDigest(address,bytes32,bytes32,uint32,uint256${post == null ? '' : ',bytes32'})', '${wordA(p.owner)}${wordB(p.tagBytes)}${wordB(memberOf(p.tag, id))}${wordN(0)}${word(total)}${post == null ? '' : wordB(post)}');
      expect('0x${NetCrypto.hex(SpendReceipt.digest(p, id, 0, total, post: post))}', chainDigest);
      expect(await ecrecoverOnChain(bytesOf(chainDigest), r.sig), member.wallet.address);
      expect(SpendReceipt.fromJson(r.toJson()), isNotNull, reason: 'v 27 or 28, as the contract takes');
      expect(await simulate(circlePass, PassCalls.collectCall(p, id, r), from: circleOwner.wallet.address), errNothingDeposited);
    }, skip: unlessLive);
  });

  // --- 5. the built-in wallet ------------------------------------------------------------------------------------------

  group('built-in wallet', () {
    test('a fresh wallet: its address from the recovery words, a personal-sign and an EIP-712 digest recovered by Monad', () async {
      final w = await freshWallet();
      expect(AccountCrypto.goodAddress(w.wallet.address), isTrue);
      expect(await viaRelay().balance(w.wallet.address), BigInt.zero);
      // personal_sign (the wallet link, the VPN): Monad's ecrecover over the EIP-191 hash gets the wallet.
      const text = 'Uplink e2e: a fresh wallet signs';
      final personal = bytesOf(w.wallet.signText(text));
      expect(personal.length, 65);
      expect(personal[64], anyOf(27, 28));
      expect(await ecrecoverOnChain(AccountCrypto.personalHash(utf8.encode(text)), personal), w.wallet.address);
      // A Stardust link's words signed, as the relay checks them.
      final linkSig = bytesOf(w.wallet.signText(stardustLinkWords(w.wallet.address, NetKeys.generate().id, DateTime.now().millisecondsSinceEpoch)));
      expect(linkSig.length, 65);
      // An EIP-712 digest under the token's domain.
      final digest = Eip712.digest(StardustTypes.domain(chainId: Testnet.chainId, token: v2Token), keccak256(utf8.encode('e2e')));
      expect(await ecrecoverOnChain(digest, bytesOf(w.wallet.signDigestHex(digest))), w.wallet.address);
    }, skip: unlessLive);

    test('a transfer from it is worked out through the relay, and Monad reads its signed bytes (and refuses: no MON)', () async {
      final w = await freshWallet();
      final rpc = viaRelay();
      // OwnWallet.quote asks the nonce, the fee and the balance through the relay, then says it holds too little.
      await expectLater(w.wallet.quote(rpc, WalletAsset.monTestnet, to: payer, value: BigInt.one), throwsA(isA<WalletError>()));
      // The transaction it would sign, signed as OwnWallet.send signs it and handed to Monad through the relay.
      final base = await rpc.baseFee(), tip = await rpc.priorityFee();
      final tx = Eip1559Tx(chainId: Testnet.chainId, nonce: BigInt.zero, maxPriorityFeePerGas: tip, maxFeePerGas: base * BigInt.two + tip, gasLimit: BigInt.from(WalletChain.plainGas), to: payer, value: BigInt.one);
      final raw = tx.signedWith(w.key);
      try {
        final hash = await rpc.sendRaw(hexOf(raw));
        fail('Monad took a transfer from a wallet with nothing in it: $hash');
      } on RpcError catch (e) {
        print('Monad on a signed transfer from an empty wallet: ${e.message}');
        expect(e.message.toLowerCase(), isNot(anyOf(contains('signature'), contains('chain id'), contains('chainid'), contains('rlp'), contains('decode'))), reason: 'refused for its balance, not its encoding');
        expect(e.message.toLowerCase(), anyOf(contains('balance'), contains('fund')));
        expect(e.message, startsWith('${OwnChain.chain.name} refused it ('), reason: 'Monad answered: what it said, not that it couldn\'t be reached');
      }
      expect(await rpc.transaction(txHashOf(raw)), isNull, reason: 'nothing was sent');
    }, skip: unlessLive);
  });

  // --- 6. the VPN's authority ------------------------------------------------------------------------------------------

  group('VPN', () {
    Future<Map<String, Object?>> askSigned(NetKeys keys, String what, Map<String, Object?> body) async {
      final url = Uri.parse('$_vpn/$what');
      final bytes = utf8.encode(jsonEncode(body));
      final time = DateTime.now().millisecondsSinceEpoch;
      final sig = NetCrypto.sign(keys, utf8.encode(vpnAppWords(url.path, time, NetCrypto.hex(NetCrypto.sha256(bytes)))));
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      try {
        final req = await client.postUrl(url);
        req.headers
          ..set('content-type', 'application/json; charset=utf-8')
          ..set('x-ghost-key', base64Encode(keys.public))
          ..set('x-ghost-time', '$time')
          ..set('x-ghost-sig', base64Encode(sig));
        req.add(bytes);
        final res = await req.close().timeout(const Duration(seconds: 20));
        return (jsonDecode(await res.transform(utf8.decoder).join()) as Map).cast<String, Object?>()..['_status'] = res.statusCode;
      } finally {
        client.close(force: true);
      }
    }

    test('the authority lists its nodes as the app reads them, and its usage for a fresh identity', () async {
      final keys = NetKeys.generate();
      final vpn = Vpn(signer: () => KeysSigner(keys), vault: MemoryVpnVault(), offered: false, onStardust: (_) {}, askStardust: () {});
      expect(vpn.authority.toString(), 'https://${box.host}/vpn');
      await timed('Vpn.loadNodes', vpn.loadNodes);
      expect(vpn.problem, isNull);
      final raw = await relayGet(box, '/vpn/nodes');
      final listed = ((raw.body! as Map)['nodes']! as List);
      print('VPN: ${vpn.nodes.length} nodes (${vpn.nodes.map((n) => n.code).join(' ')}), ${vpn.stardustPerGb} Stardust a GB, packs ${vpn.packs}, free ${vpn.usage?.free}');
      expect(vpn.nodes.length, listed.length, reason: 'every node the authority lists is one the app reads');
      expect(vpn.nodes, isNotEmpty);
      final codes = {for (final r in officialRelays) r.code};
      for (final n in vpn.nodes) {
        expect(codes, contains(n.code), reason: '${n.code} is an official relay');
        expect(isWireGuardKey(n.server), isTrue);
        expect(Uri.parse(n.api).scheme, 'https');
      }
      expect(vpn.node, isNotNull, reason: 'one not full to connect to');
      expect(vpn.usage?.free, greaterThan(0));
      await vpn.refreshUsage();
      final u = vpn.usage!;
      print('usage of a fresh identity: used ${u.used} of ${u.limit}, wallet ${u.wallet}');
      expect(u.used, 0);
      expect(u.wallet, isNull);
      expect((await relayGet(box, '/vpn/health')).body, containsPair('nodes', listed.length));
    }, skip: unlessLive);

    test('a lease asked with the built-in wallet\'s signature: the signature checks, and a fresh account is refused', () async {
      final keys = NetKeys.generate();
      final w = await freshWallet();
      final address = w.wallet.address.toLowerCase();
      final vpn = Vpn(signer: () => KeysSigner(keys), vault: MemoryVpnVault(), offered: false, onStardust: (_) {}, askStardust: () {});
      await vpn.loadNodes();
      final node = vpn.node!;
      final device = base64Encode(NetCrypto.randomBytes(32));
      // Without the wallet's signature: it has to sign (nothing bound yet).
      final c0 = await askSigned(keys, 'challenge', {});
      expect(c0['ok'], isTrue);
      expect(c0['id'], keys.id);
      final unsigned = await askSigned(keys, 'lease', {'nonce': c0['nonce'], 'node': node.code, 'device': device, 'wallet': address});
      expect(unsigned['error'], 'wallet_sign');
      // With it, as Vpn._newLease asks: past the signature, refused for the account.
      final c1 = await askSigned(keys, 'challenge', {});
      final words = vpnWalletWords(wallet: address, node: node.code, device: device, hubId: c1['id']! as String, nonce: c1['nonce']! as String);
      final signed = await askSigned(keys, 'lease', {'nonce': c1['nonce'], 'node': node.code, 'device': device, 'wallet': address, 'walletSig': w.wallet.signText(words)});
      print('lease for a fresh identity: ${signed['_status']} ${signed['error']}');
      expect(signed['error'], anyOf('no_account', 'too_new'), reason: 'the wallet\'s signature is taken; only the account stops it');
      expect(vpnProblemWords(VpnError(signed['error']! as String)), isNot(contains('Try again.')));
      // A signature over other words is the wallet's signature refused.
      final c2 = await askSigned(keys, 'challenge', {});
      final bad = await askSigned(keys, 'lease', {'nonce': c2['nonce'], 'node': node.code, 'device': device, 'wallet': address, 'walletSig': w.wallet.signText('$words.')});
      expect(bad['error'], 'bad_wallet_signature');
      // Buying data isn't the authority's under v2 (`chain`: bought by a Spend on the token); nothing is bought.
      final buy = await askSigned(keys, 'buy', {'gb': vpn.packs.isEmpty ? 5 : vpn.packs.first, 'id': NetCrypto.hex(NetCrypto.randomBytes(16))});
      print('buy: ${buy['_status']} ${buy['error']}');
      expect(buy['ok'], isFalse);
      expect(buy['error'], anyOf('chain', 'no_wallet', 'billing_off'));
    }, skip: unlessLive);

    test('every node the authority lists answers where the app hands it a lease (its /join), and refuses a forged one', () async {
      final vpn = Vpn(signer: () => KeysSigner(NetKeys.generate()), vault: MemoryVpnVault(), offered: false, onStardust: (_) {}, askStardust: () {});
      await vpn.loadNodes();
      final problems = <String>[];
      for (final n in vpn.nodes) {
        final api = Uri.parse(n.api);
        final health = api.replace(pathSegments: [...api.pathSegments.where((s) => s.isNotEmpty), 'health']);
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
        try {
          final res = await (await client.getUrl(health)).close().timeout(const Duration(seconds: 15));
          final j = jsonDecode(await res.transform(utf8.decoder).join());
          if (res.statusCode != 200 || j is! Map || j['ok'] != true || j['node'] != n.code) problems.add('${n.code}: ${res.statusCode} $j');
        } catch (e) {
          problems.add('${n.code}: $e');
        } finally {
          client.close(force: true);
        }
      }
      print('VPN nodes answering at their api: ${vpn.nodes.length - problems.length} of ${vpn.nodes.length}');
      expect(problems, isEmpty);
      // A lease the authority never signed, handed to a node as Vpn._join hands one: refused in the app's shape.
      final node = vpn.node!;
      final api = Uri.parse(node.api);
      final join = api.replace(pathSegments: [...api.pathSegments.where((s) => s.isNotEmpty), 'join']);
      final client = HttpClient();
      try {
        final req = await client.postUrl(join);
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode({
          'lease': {'id': NetCrypto.hex(NetCrypto.randomBytes(16)), 'node': node.code, 'wallet': EthAddress.zero, 'until': DateTime.now().millisecondsSinceEpoch + 60000},
          'sig': base64Encode(NetCrypto.randomBytes(64)),
        }));
        final res = await req.close();
        final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
        print('a forged lease at ${node.code}: ${res.statusCode} $j');
        expect(j['ok'], isFalse);
        expect(j['error'], 'bad_lease');
      } finally {
        client.close(force: true);
      }
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));
  });
}

/// The VPN's authority, where the app asks it (Vpn.authority).
final String _vpn = '$backendUrlForTest/vpn';
String get backendUrlForTest => 'https://${box.host}';
