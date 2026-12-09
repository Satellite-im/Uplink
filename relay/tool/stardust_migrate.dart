import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/eip712.dart';
import 'package:ghost_relay/stardust_migration.dart';

/// Moves the relay's Stardust balances onto the token (lib/stardust_migration.dart says how, and why it moves each
/// balance once at most).
///
///     dart run tool/stardust_migrate.dart --data /var/lib/ghost-relay                       # dry run: the report only
///     dart run tool/stardust_migrate.dart --data /var/lib/ghost-relay --apply \
///       --signer-key /var/lib/ghost-relay/stardust/signer.key --chain 10143 --bridge 0x930E…   # the relay STOPPED
///     dart run tool/stardust_migrate.dart --data <dir> --claim --rpc https://testnet-rpc.monad.xyz \
///       --mnemonic ~/.config/uplink/stardust/mnemonic.txt [--payer-index 0]                  # the relay running again
///
/// Without `--apply` or `--claim` nothing is written and nothing sent. `--apply` refuses while the ghost-relay service
/// is active (`--relay-stopped` to say so where there is no systemd). `--claim` sends `claim(voucher, sig)` for each
/// migration voucher the bridge still reads open, from the mnemonic's payer index (it pays the gas; only the voucher's
/// wallet receives), with Foundry's `cast`; a voucher already claimed is skipped. Keys are never printed.
Future<void> main(List<String> args) async {
  final a = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    if (!args[i].startsWith('--')) continue;
    final name = args[i].substring(2);
    a[name] = i + 1 < args.length && !args[i + 1].startsWith('--') ? args[++i] : 'true';
  }
  String need(String name) => a[name] ?? (throw ArgumentError('--$name is needed'));
  String home(String p) => p.startsWith('~/') ? '${Platform.environment['HOME']}${p.substring(1)}' : p;
  final dir = Directory(home(need('data')));
  final maxPerClaim = int.parse(a['max-per-claim'] ?? '50000');

  if (a['claim'] == 'true') return _claim(dir, rpc: need('rpc'), mnemonic: home(need('mnemonic')), payer: a['payer-index'] ?? '0');

  final f = readMigrationFiles(dir);
  final plan = planMigration(handles: f['handles']!, buckets: f['buckets']!, bridge: f['bridge']!, locks: f['locks']!, record: f['record']!, maxPerClaim: maxPerClaim);
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(plan.summary()));
  if (a['apply'] != 'true') {
    stdout.writeln('Dry run: nothing written, nothing sent.');
    return;
  }
  if (a['relay-stopped'] != 'true') {
    final r = await Process.run('systemctl', ['is-active', 'ghost-relay']);
    if ((r.stdout as String).trim() == 'active') {
      stderr.writeln('ghost-relay is running: stop it first (it keeps these files in memory and would write over the move).');
      exitCode = 2;
      return;
    }
  }
  final made = applyMigration(
    dir,
    signerKey: Eip712.unhex(File(home(need('signer-key'))).readAsStringSync().trim()),
    chainId: int.parse(need('chain')),
    bridgeAddress: need('bridge'),
    maxPerClaim: maxPerClaim,
  );
  stdout.writeln('Moved: ${made.length} vouchers, ${made.fold<int>(0, (s, v) => s + (v['n'] as int))} Stardust. Start the relay, then run --claim.');
}

Future<void> _claim(Directory dir, {required String rpc, required String mnemonic, required String payer}) async {
  final record = readMigrationFiles(dir)['record']!;
  Future<String> cast(List<String> args, {bool rpcToo = true}) async {
    final r = await Process.run('cast', [...args, if (rpcToo) ...['--rpc-url', rpc]]);
    if (r.exitCode != 0) throw StateError('cast ${args.first}: ${(r.stderr as String).trim()}');
    return (r.stdout as String).trim();
  }

  var sent = 0, skipped = 0;
  for (final m in (record['moved'] as Map? ?? const {}).values) {
    if ((m as Map)['state'] != 'moved') continue;
    for (final v in (m['vouchers'] as List).cast<Map>()) {
      final bridge = v['bridge'] as String;
      final status = int.parse((await cast(['call', bridge, 'statusOf(bytes32)(uint8)', v['id'] as String])).split(' ').first);
      if (status != 0) {
        skipped++;
        continue;
      }
      final amount = (BigInt.from(v['n'] as int) * BigInt.from(10).pow(18)).toString();
      final out = await cast([
        'send', bridge, 'claim((address,uint256,bytes32,uint64),bytes)', '(${v['to']},$amount,${v['id']},${v['deadline']})', v['sig'] as String,
        '--mnemonic', mnemonic, '--mnemonic-index', payer, '--gas-limit', '200000', '--json',
      ]);
      final receipt = jsonDecode(out) as Map;
      if (receipt['status'] != '0x1') throw StateError('claim reverted: ${receipt['transactionHash']}');
      stdout.writeln('claimed ${v['n']} to ${v['to']}: ${receipt['transactionHash']}');
      sent++;
    }
  }
  stdout.writeln('Claimed $sent, already claimed or cancelled $skipped.');
}
