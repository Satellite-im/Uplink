import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/stardust_v1_to_v2.dart';
import 'package:ghost_relay/stardust_v2.dart';

/// Moves Stardust v1's token holders to v2 (lib/stardust_v1_to_v2.dart says how, and why each holder moves once).
///
///     dart run tool/stardust_v1_to_v2.dart --data <dir> --rpc https://testnet-rpc.monad.xyz \
///       --v1-token 0x8df9… [--v1-bridge 0x930E…] [--holder 0x…]… [--skip 0x…]… [--block N]      # dry run
///     … --apply --v2-token 0x… --v2-bridge 0x… --v2-from-block N                                 # the relay STOPPED
///
/// The dry run reads the chain (eth_call only) and the data folder, and writes and sends nothing. `--apply` refuses
/// unless v1's bridge reads paused, every v1 token is accounted for (`--partial` to go on without), and the ghost-relay
/// service is stopped (`--relay-stopped` where there is no systemd); it then queues the moves in stardust_v2.json, which
/// the relay, started again, mints from its payer key. `--block` is the block read (the newest less 3 where not given;
/// give the same one to --apply as the dry run showed). No key is read: the relay signs as it sends.
Future<void> main(List<String> args) async {
  final a = <String, List<String>>{};
  for (var i = 0; i < args.length; i++) {
    if (!args[i].startsWith('--')) continue;
    final name = args[i].substring(2);
    (a[name] ??= []).add(i + 1 < args.length && !args[i + 1].startsWith('--') ? args[++i] : 'true');
  }
  String? one(String name) => a[name]?.last;
  String need(String name) => one(name) ?? (throw ArgumentError('--$name is needed'));
  String home(String p) => p.startsWith('~/') ? '${Platform.environment['HOME']}${p.substring(1)}' : p;

  final files = V1Files(Directory(home(need('data'))));
  final chain = RpcChainV2(need('rpc').split(','));
  final v1Token = need('v1-token').toLowerCase();
  var block = int.tryParse(one('block') ?? '');
  if (block == null) {
    final head = await chain.head();
    if (head == null) throw StateError('the RPC gave no head');
    block = head - 3;
  }
  final plan = await planV1Move(
    chain: chain,
    v1Token: v1Token,
    block: block,
    files: files,
    extra: a['holder'] ?? const [],
    skip: {for (final s in a['skip'] ?? const <String>[]) s.toLowerCase()},
  );
  if (plan == null) throw StateError('the chain did not answer every balance');
  final maxPerClaim = int.parse(one('max-per-claim') ?? '50000');
  final v1Bridge = one('v1-bridge');
  final paused = v1Bridge == null ? null : await chain.read(v1Bridge, Abi.selector('paused()'));
  stdout.writeln(const JsonEncoder.withIndent('  ').convert({
    ...plan.summary(maxPerClaim: maxPerClaim),
    'v1 bridge paused': paused == null ? 'not read' : paused == BigInt.one,
  }));
  if (one('apply') != 'true') {
    stdout.writeln('Dry run: nothing written, nothing sent.');
    return;
  }
  if (paused != BigInt.one) return _no('v1\'s bridge must read paused first (--v1-bridge, and pause() from its owner).');
  if (!plan.whole && one('partial') != 'true') return _no('Not every v1 token is accounted for: name the missing holders with --holder, or --partial.');
  if (one('relay-stopped') != 'true') {
    final r = await Process.run('systemctl', ['is-active', 'ghost-relay']);
    if ((r.stdout as String).trim() == 'active') return _no('ghost-relay is running: stop it first (it would write over stardust_v2.json).');
  }
  final v2 = StardustV2(
    config: StardustV2Config(
      chainId: int.parse(one('chain') ?? '10143'),
      rpc: need('rpc').split(','),
      token: need('v2-token'),
      bridge: need('v2-bridge'),
      // The move queues mints and signs nothing: the relay signs each as it sends it, with its own keys.
      signerKey: List.filled(32, 1),
      payerKey: List.filled(32, 2),
      fromBlock: int.parse(need('v2-from-block')),
      maxPerClaim: maxPerClaim,
    ),
    chain: chain,
    payer: _NoSend(),
    walletOf: (_) => null,
    kinds: StardustKindsOf(
      shop: (_, _) => const SpendQuote.refused('off'),
      shopDone: (_, _, _) {},
      send: (_, _) => const SpendQuote.refused('off'),
      sendDone: (_, _, _, _, {toWallet}) {},
    ),
    dataDir: files.dir,
  )..load();
  if (v2.broken) return _no('stardust_v2.json could not be read.');
  final made = applyV1Move(plan, files, v2, v1Token: v1Token, random: Random.secure());
  stdout.writeln('Queued: ${made.length} holders, ${made.fold<int>(0, (s, m) => s + (m['n'] as int))} Stardust. Start the relay: it mints them.');
}

void _no(String words) {
  stderr.writeln(words);
  exitCode = 2;
}

class _NoSend implements StardustSend {
  @override
  String get address => Eip712.hex0x(List.filled(20, 0));
  @override
  Future<String?> send(String to, List<int> data, int gas) async => null;
}
