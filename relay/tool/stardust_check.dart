import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/eth_tx.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/stardust_bridge.dart';

/// Runs lib/stardust_bridge.dart against the real contracts on a real chain, and says whether each step held: the check
/// made before the bridge's addresses are given to a relay (Matt, 2026-12-08: "Deploy it to Monad testnet and merge in
/// the PRs once it's all live and ready").
///
///     dart run tool/stardust_check.dart --rpc https://testnet-rpc.monad.xyz --token 0x… --bridge 0x… \
///       --from-block <the deploy block> --signer-key ~/.config/uplink/stardust/signer.key \
///       --mnemonic ~/.config/uplink/stardust/mnemonic.txt [--chain 10143] [--owner-index 0] [--holder-index 3] \
///       [--guardian-key ~/.config/uplink/stardust/guardian.key]
///
/// The relay's code is the one a relay runs (StardustBridge, RpcChain, the voucher's signing); only its ledger is kept
/// in memory here, one person with 10,000 free Stardust. Transactions go out with Foundry's `cast`, from the
/// mnemonic's owner index (the bridge's owner, who cancels and pays the holder's gas) and its holder index (the
/// person's wallet, which links, claims and deposits). Keys are read into memory and never printed.
///
/// What it checks, in order: a wallet links; a voucher is signed, claimed, and the tokens arrive; the same voucher is
/// refused the second time; the relay reads the claim as its own; a deposit with a code is credited once, and one with
/// a code nobody was given is kept aside; a voucher cancelled on the chain is given back; one left to lapse is given
/// back once a final block is past its deadline; a voucher signed with the key but not by this relay sounds the alarm
/// and stops the bridge here; and, given the guardian's key, the alarm pauses the contract (the owner unpauses it
/// after, so the bridge is left as it was found).
///
/// **Never against a bridge a relay is watching.** Every claim this makes is one that relay never signed: its alarm
/// stops it, and with the guardian's key it pauses the contract. Run it on fresh contracts, before any relay has
/// their addresses, and give the relay a `GHOST_STARDUST_FROM_BLOCK` after this run's last transaction.
Future<void> main(List<String> args) async {
  final a = _args(args);
  String need(String name) => a[name] ?? (throw ArgumentError('--$name is needed'));
  final rpc = need('rpc'), mnemonic = _home(need('mnemonic'));
  final chainId = int.parse(a['chain'] ?? '10143');
  final ownerIndex = a['owner-index'] ?? '0', holderIndex = a['holder-index'] ?? '3';
  final signerKey = Eip712.unhex(File(_home(need('signer-key'))).readAsStringSync().trim());
  final config = StardustConfig(
    chainId: chainId,
    rpc: [rpc],
    token: need('token'),
    bridge: need('bridge'),
    signerKey: signerKey,
    fromBlock: int.parse(need('from-block')),
    minAge: Duration.zero,
    walletWait: Duration.zero,
    voucherLife: const Duration(seconds: 90),
    deep: 3,
  );
  final cast = _Cast(rpc, mnemonic);
  final owner = await cast.address(ownerIndex), holder = (await cast.address(holderIndex)).toLowerCase();
  final holderKey = Eip712.unhex(await cast.privateKey(holderIndex));
  final guardianFile = a['guardian-key'];
  final guardian = guardianFile == null
      ? null
      : StardustGuardian(chainId: chainId, bridge: config.bridge, rpc: [rpc], key: Eip712.unhex(File(_home(guardianFile)).readAsStringSync().trim()));

  // One person's ledger, as handles.dart keeps it.
  const id = 'check-person';
  var free = 10000;
  final alarms = <String>[];
  final bridge = StardustBridge(
    config: config,
    chain: RpcChain([rpc]),
    soulsOf: (_) => free,
    freeOf: (_) => free,
    takeFree: (_, n, _, _) {
      if (free < n) return false;
      free -= n;
      return true;
    },
    creditFree: (_, n, _, _) {
      free += n;
      return n;
    },
    phoneKeyOf: (_) => 'checked',
    whoOf: (_) => 'check-someone',
    sinceOf: (_) => DateTime(2020),
    alarm: alarms.add,
    guardian: guardian,
  );

  _say('chain $chainId at $rpc; token ${config.token}, bridge ${config.bridge}');
  _say('signer ${config.signer}, owner $owner, holder $holder');
  final onChain = (await cast.call(config.bridge, 'signer()(address)')).toLowerCase();
  _check(onChain == config.signer.toLowerCase(), 'the bridge\'s signer is the relay\'s key ($onChain)');

  // Gas for the holder, from the owner.
  if (BigInt.parse(await cast.run(['balance', holder])) < BigInt.from(10).pow(17)) {
    await cast.send(ownerIndex, [holder, '--value', '0.2ether']);
    _say('sent the holder 0.2 for gas');
  }
  if (guardian != null) {
    final onChainGuardian = (await cast.call(config.bridge, 'guardian()(address)')).toLowerCase();
    _check(onChainGuardian == guardian.address.toLowerCase(), 'the bridge\'s guardian is the key given ($onChainGuardian)');
    if (BigInt.parse(await cast.run(['balance', guardian.address])) < BigInt.from(5) * BigInt.from(10).pow(16)) {
      await cast.send(ownerIndex, [guardian.address, '--value', '0.1ether']);
      _say('sent the guardian 0.1 for gas');
    }
  }

  // 1. A wallet links.
  final at = DateTime.now().millisecondsSinceEpoch;
  final linkSig = Secp256k1.signDigest(holderKey, Secp256k1.personalHash(utf8.encode(StardustBridge.linkWords(holder, id, at))));
  _check(bridge.link(id, holder, at, linkSig) == null, 'the wallet links with its personal signature');

  // 2. Withdrawn, claimed, arrived.
  final balance0 = await cast.balanceOf(config.token, holder);
  final w = bridge.withdraw(id, 1000, 'check-1');
  _check(w.error == null && free == 9000, 'a withdrawal of 1000 is signed and taken from free (${w.error ?? free})');
  final v = w.voucher!;
  final tuple = '(${v['to']},${v['amount']},${v['id']},${v['deadline']})';
  final digest = await cast.call(config.bridge, 'digest((address,uint256,bytes32,uint64))(bytes32)', [tuple]);
  final mine = Voucher(to: v['to'] as String, amount: BigInt.parse(v['amount'] as String), id: Eip712.unhex(v['id'] as String), deadline: v['deadline'] as int);
  _check(digest.toLowerCase() == Eip712.hex0x(mine.digest(chainId, config.bridge)), 'the bridge hashes the voucher as the relay does');
  final claimTx = await cast.send(holderIndex, [config.bridge, 'claim((address,uint256,bytes32,uint64),bytes)', tuple, v['sig'] as String]);
  _say('claimed in $claimTx');
  final balance1 = await cast.balanceOf(config.token, holder);
  _check(balance1 - balance0 == BigInt.from(1000) * StardustBridge.unit, 'the holder has 1000 more tokens');

  // 3. Never twice.
  final again = await cast.sendOrNull(holderIndex, [config.bridge, 'claim((address,uint256,bytes32,uint64),bytes)', tuple, v['sig'] as String]);
  _check(again == null, 'the same voucher is refused a second time');

  // 4. The relay reads its claim.
  await _until('the relay reads the claim as one it signed', () async {
    await bridge.tick();
    return bridge.vouchersOf(id).any((x) => x['id'] == v['id'] && x['state'] == 'claimed');
  });
  _check(alarms.isEmpty, 'no alarm for a claim the relay signed');

  // 5. A deposit, credited once; a code nobody was given, kept aside.
  final code = bridge.code(id)!['code'] as String;
  final before = free;
  final depositTx = await cast.send(holderIndex, [config.token, 'sendToApp(bytes32,uint256)', code, '${BigInt.from(400) * StardustBridge.unit}']);
  _say('deposited 400 in $depositTx');
  final stranger = Eip712.hex0x([for (var i = 0; i < 32; i++) Random.secure().nextInt(256)]);
  await cast.send(holderIndex, [config.token, 'sendToApp(bytes32,uint256)', stranger, '${StardustBridge.unit}']);
  await _until('the deposit is credited once it is final', () async {
    await bridge.tick();
    return free == before + 400;
  });
  await bridge.tick();
  await Future<void>.delayed(const Duration(seconds: 3));
  await bridge.tick();
  _check(free == before + 400, 'and only once ($free)');
  await _until('the deposit with an unknown code is kept aside', () async {
    await bridge.tick();
    return bridge.unknown.any((u) => u['code'] == stranger.toLowerCase());
  });
  _check(free == before + 400, 'nobody is credited for it');

  // 6. Cancelled on the chain, given back.
  final c = bridge.withdraw(id, 1000, 'check-2').voucher!;
  final afterCancelAsk = free;
  await cast.send(ownerIndex, [config.bridge, 'cancel(bytes32)', c['id'] as String]);
  await _until('a voucher the owner cancelled is given back', () async {
    await bridge.tick();
    return free == afterCancelAsk + 1000;
  });
  final cTuple = '(${c['to']},${c['amount']},${c['id']},${c['deadline']})';
  _check(await cast.sendOrNull(holderIndex, [config.bridge, 'claim((address,uint256,bytes32,uint64),bytes)', cTuple, c['sig'] as String]) == null, 'and can not be claimed');

  // 7. Left to lapse, given back once a final block is past its deadline.
  final l = bridge.withdraw(id, 1000, 'check-3').voucher!;
  final afterLapseAsk = free;
  _say('waiting for a voucher to lapse (deadline ${l['deadline']}, about 90 seconds)');
  await _until('a voucher not claimed in time is given back', () async {
    await bridge.tick();
    return free == afterLapseAsk + 1000;
  }, within: const Duration(minutes: 5));
  final lTuple = '(${l['to']},${l['amount']},${l['id']},${l['deadline']})';
  _check(await cast.sendOrNull(holderIndex, [config.bridge, 'claim((address,uint256,bytes32,uint64),bytes)', lTuple, l['sig'] as String]) == null, 'and the bridge refuses it after its deadline');

  // 8. A voucher signed with the key, but not by this relay: what a stolen key looks like.
  final stolen = Voucher(to: holder, amount: StardustBridge.unit, id: [for (var i = 0; i < 32; i++) Random.secure().nextInt(256)], deadline: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600);
  final stolenSig = Eip712.hex0x(Secp256k1.signDigest(signerKey, stolen.digest(chainId, config.bridge)));
  await cast.send(holderIndex, [config.bridge, 'claim((address,uint256,bytes32,uint64),bytes)', '($holder,${stolen.amount},${Eip712.hex0x(stolen.id)},${stolen.deadline})', stolenSig]);
  await _until('a claim this relay never signed sounds the alarm', () async {
    await bridge.tick();
    return alarms.isNotEmpty;
  });
  _say(alarms.first);
  _check(bridge.stopped != null && bridge.withdraw(id, 1000, 'check-4').error == 'paused', 'and the bridge here stops: nothing is withdrawn');
  if (guardian != null) {
    await _until('the guardian\'s key paused the contract', () async => (await cast.call(config.bridge, 'paused()(bool)')) == 'true');
    _say(alarms.last);
    await cast.send(ownerIndex, [config.bridge, 'unpause()']);
    _check((await cast.call(config.bridge, 'paused()(bool)')) == 'false', 'the owner unpaused it again');
  }

  _say('all held. The person ends with $free free (10000 - 1000 claimed + 400 deposited).');
  _check(free == 9400, 'the ledger adds up');
}

void _say(String s) => stdout.writeln(s);

void _check(bool ok, String what) {
  stdout.writeln('${ok ? 'ok  ' : 'FAIL'} $what');
  if (!ok) exit(1);
}

Future<void> _until(String what, Future<bool> Function() done, {Duration within = const Duration(minutes: 2)}) async {
  final end = DateTime.now().add(within);
  while (DateTime.now().isBefore(end)) {
    if (await done()) return _check(true, what);
    await Future<void>.delayed(const Duration(seconds: 3));
  }
  _check(false, '$what (not within ${within.inSeconds} s)');
}

Map<String, String> _args(List<String> args) {
  final out = <String, String>{};
  for (var i = 0; i + 1 < args.length; i += 2) {
    if (!args[i].startsWith('--')) throw ArgumentError('expected --name value, got ${args[i]}');
    out[args[i].substring(2)] = args[i + 1];
  }
  return out;
}

String _home(String path) => path.startsWith('~/') ? '${Platform.environment['HOME']}${path.substring(1)}' : path;

/// Foundry's cast, for what the relay never does itself: sending transactions.
class _Cast {
  _Cast(this.rpc, this.mnemonic);
  final String rpc, mnemonic;

  Future<String> run(List<String> args, {bool rpcToo = true}) async {
    final r = await Process.run('cast', [...args, if (rpcToo) ...['--rpc-url', rpc]]);
    if (r.exitCode != 0) throw StateError('cast ${args.first}: ${(r.stderr as String).trim()}');
    return (r.stdout as String).trim();
  }

  Future<String> address(String index) => run(['wallet', 'address', '--mnemonic', mnemonic, '--mnemonic-index', index], rpcToo: false);

  Future<String> privateKey(String index) => run(['wallet', 'private-key', '--mnemonic', mnemonic, '--mnemonic-index', index], rpcToo: false);

  Future<String> call(String to, String sig, [List<String> args = const []]) => run(['call', to, sig, ...args]);

  Future<BigInt> balanceOf(String token, String who) async => BigInt.parse((await call(token, 'balanceOf(address)(uint256)', [who])).split(' ').first);

  /// Sends from the mnemonic's [index], waits for the receipt, and returns the transaction's hash; throws where it fails.
  Future<String> send(String index, List<String> args) async {
    final out = await run(['send', ...args, '--mnemonic', mnemonic, '--mnemonic-index', index, '--json']);
    final receipt = jsonDecode(out) as Map;
    if (receipt['status'] != '0x1') throw StateError('reverted: ${receipt['transactionHash']}');
    return receipt['transactionHash'] as String;
  }

  /// As [send], but null where the chain refuses it (what the checks expect of a claim made twice).
  Future<String?> sendOrNull(String index, List<String> args) async {
    try {
      return await send(index, args);
    } on StateError {
      return null;
    }
  }
}
