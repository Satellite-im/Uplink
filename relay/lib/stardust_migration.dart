import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'eip712.dart';
import 'secp256k1.dart';
import 'stardust_bridge.dart';

/// Moving every Stardust balance the relay keeps onto the token (Matt, 2026-12-09: "Please migrate all stardust balances
/// from the relay to on contract"). tool/stardust_migrate.dart runs it; this is the part that can be tested.
///
/// How a balance moves: the relay signs vouchers for it, as a withdrawal does (stardust_bridge.dart), to the wallet the
/// account linked, and takes it out of the account. The vouchers are written into `stardust_bridge.json` like any
/// other, so the relay's watcher knows each `Claimed` as its own (one it never signed would stop the relay and pause the
/// contract). Each voucher mints at most the bridge's `maxPerClaim`, so a balance above it is split.
///
/// - **Who moves:** every account with Stardust and a linked wallet. Bound Stardust moves too: that is what was asked,
///   and it is the whole of every balance today. An account with no wallet linked is listed and left as it is; it moves
///   when it links one and the tool runs again.
/// - **Locked** Stardust (stardust_locks.dart: a welcome waiting for its account and number to be a month old) is not
///   part of anyone's total and is not moved; it is counted in the report.
/// - **Exactly once.** A record (`stardust_migrated.json`) is written before anything else changes, with each
///   account's vouchers and its balance as it was. An account in the record is never planned again. A run stopped
///   partway is finished from the record, never begun again: each file's change is made only where that file is still
///   as it was before ([applyMigration]). On the chain, a voucher id mints once at most (the bridge's `statusOf`).
/// - **Only with the relay stopped.** The relay keeps these files in memory and writes them whole; changed under a
///   running relay, its next write would undo the move but not the vouchers.

/// One account's place in the migration.
class MigrationItem {
  MigrationItem({required this.id, required this.n, required this.wallet, required this.bound, required this.status, this.chunks = const []});

  /// The relay's install id, the balance (handles.json's souls), the wallet linked (or null) and how much of the
  /// balance is bound (stardust.json).
  final String id;
  final int n, bound;
  final String? wallet;

  /// `move` (it will), `no_wallet` (it can't yet), `done` (it has, by the record).
  final String status;

  /// What each voucher mints, in whole Stardust, for `move`.
  final List<int> chunks;
}

class MigrationPlan {
  MigrationPlan(this.items, {required this.locked, required this.lockedAccounts, required this.maxPerClaim, required this.dailyCap});
  final List<MigrationItem> items;
  final int locked, lockedAccounts, maxPerClaim, dailyCap;

  Iterable<MigrationItem> where(String status) => items.where((i) => i.status == status);
  int total(String status) => where(status).fold<int>(0, (a, i) => a + i.n);

  /// The plan in numbers, for the report and Matt's go-ahead. Ids are shortened; wallets shown in part.
  Map<String, Object?> summary() {
    final move = where('move').toList();
    final vouchers = move.fold<int>(0, (a, i) => a + i.chunks.length);
    return {
      'accounts': items.length,
      'stardust': items.fold<int>(0, (a, i) => a + i.n),
      'move': {'accounts': move.length, 'stardust': total('move'), 'vouchers': vouchers},
      'no_wallet': {'accounts': where('no_wallet').length, 'stardust': total('no_wallet')},
      'done': {'accounts': where('done').length, 'stardust': total('done')},
      'locked_not_moved': {'accounts': lockedAccounts, 'stardust': locked},
      'maxPerClaim': maxPerClaim,
      'dailyCap': dailyCap,
      'days': total('move') == 0 ? 0 : (total('move') / dailyCap).ceil(),
      'moving': [
        for (final i in move) {'id': '${i.id.substring(0, min(6, i.id.length))}…', 'wallet': '${i.wallet!.substring(0, 6)}…${i.wallet!.substring(i.wallet!.length - 4)}', 'n': i.n, 'bound': i.bound, 'vouchers': i.chunks},
      ],
    };
  }
}

/// The plan from the relay's files as read ([handles] is handles.json, [buckets] stardust.json, [bridge]
/// stardust_bridge.json, [locks] stardust_locks.json, [record] stardust_migrated.json; any may be empty).
MigrationPlan planMigration({
  required Map handles,
  required Map buckets,
  required Map bridge,
  required Map locks,
  required Map record,
  int maxPerClaim = 50000,
  int dailyCap = 500000,
}) {
  final souls = (handles['souls'] as Map? ?? const {});
  final bound = (buckets['bound'] as Map? ?? const {});
  final wallets = (bridge['wallets'] as Map? ?? const {});
  final done = (record['moved'] as Map? ?? const {});
  final items = <MigrationItem>[];
  final ids = souls.keys.cast<String>().toList()..sort();
  for (final id in ids) {
    final n = (souls[id] as num).toInt();
    final b = (bound[id] as num?)?.toInt() ?? 0;
    final w = (wallets[id] as Map?)?['a'] as String?;
    if (done.containsKey(id)) {
      items.add(MigrationItem(id: id, n: ((done[id] as Map)['n'] as num).toInt(), wallet: w, bound: b, status: 'done'));
    } else if (n <= 0) {
      continue;
    } else if (w == null) {
      items.add(MigrationItem(id: id, n: n, wallet: null, bound: b, status: 'no_wallet'));
    } else {
      items.add(MigrationItem(id: id, n: n, wallet: w.toLowerCase(), bound: b, status: 'move', chunks: [for (var left = n; left > 0; left -= min(left, maxPerClaim)) min(left, maxPerClaim)]));
    }
  }
  var locked = 0, lockedAccounts = 0;
  (locks['locks'] as Map? ?? const {}).forEach((id, list) {
    final n = (list as List).fold<int>(0, (a, l) => a + ((l as Map)['n'] as num).toInt());
    if (n > 0) {
      locked += n;
      lockedAccounts++;
    }
  });
  return MigrationPlan(items, locked: locked, lockedAccounts: lockedAccounts, maxPerClaim: maxPerClaim, dailyCap: dailyCap);
}

/// The relay's files in [dir], read whole; a file that isn't there reads as empty.
Map<String, Map> readMigrationFiles(Directory dir) {
  Map read(String name) {
    final f = File('${dir.path}/$name');
    return f.existsSync() ? jsonDecode(f.readAsStringSync()) as Map : <String, Object?>{};
  }

  return {
    'handles': read('handles.json'),
    'buckets': read('stardust.json'),
    'bridge': read('stardust_bridge.json'),
    'locks': read('stardust_locks.json'),
    'record': read('stardust_migrated.json'),
  };
}

void _write(File file, Map j) {
  final tmp = File('${file.path}.tmp')..writeAsStringSync(jsonEncode(j));
  tmp.renameSync(file.path);
}

/// Moves what [planMigration] plans, in the relay's files in [dir], the relay stopped: signs each voucher with
/// [signerKey] for [chainId] and [bridgeAddress], good until [life] from now. Answers the vouchers made or finished,
/// as the record keeps them.
///
/// In this order, each step safe to run again: (1) the record, with every account's vouchers and its balance and bound
/// as they were, state `signed`; (2) stardust_bridge.json, each voucher added where its id isn't there; (3)
/// handles.json, the balance lowered where it is still what the record says it was, with a line in its grants; (4)
/// stardust.json, the bound lowered likewise; (5) the record, state `moved`. A record entry still `signed` is finished
/// from step 2 on the next run, with the vouchers it already has.
List<Map<String, Object?>> applyMigration(
  Directory dir, {
  required List<int> signerKey,
  required int chainId,
  required String bridgeAddress,
  int maxPerClaim = 50000,
  Duration life = const Duration(days: 30),
  DateTime Function()? now,
  Random? random,
}) {
  final clock = now ?? DateTime.now;
  final rand = random ?? Random.secure();
  final files = readMigrationFiles(dir);
  final record = files['record']!;
  final moved = (record['moved'] as Map? ?? <String, Object?>{}).cast<String, Object?>();
  record['v'] = 1;
  record['moved'] = moved;
  final plan = planMigration(handles: files['handles']!, buckets: files['buckets']!, bridge: files['bridge']!, locks: files['locks']!, record: record, maxPerClaim: maxPerClaim);

  // (1) Sign and record, before anything else changes.
  final at = clock().millisecondsSinceEpoch;
  for (final item in plan.where('move')) {
    final vouchers = <Map<String, Object?>>[];
    for (final (k, n) in item.chunks.indexed) {
      final voucher = Voucher(
        to: item.wallet!,
        amount: BigInt.from(n) * StardustBridge.unit,
        id: [for (var i = 0; i < 32; i++) rand.nextInt(256)],
        deadline: clock().add(life).millisecondsSinceEpoch ~/ 1000,
      );
      final sig = Secp256k1.signDigest(signerKey, voucher.digest(chainId, bridgeAddress));
      vouchers.add({'id': Eip712.hex0x(voucher.id), 'who': item.id, 'someone': item.id, 'n': n, 'to': item.wallet, 'deadline': voucher.deadline, 'at': at, 'sig': Eip712.hex0x(sig), 'ask': 'migration-$k', 'state': 'open', 'chain': chainId, 'bridge': bridgeAddress});
    }
    moved[item.id] = {'n': item.n, 'bound': item.bound, 'to': item.wallet, 'at': at, 'state': 'signed', 'vouchers': vouchers};
  }
  _write(File('${dir.path}/stardust_migrated.json'), record);

  final pending = {for (final e in moved.entries) if ((e.value as Map)['state'] == 'signed') e.key: e.value as Map};
  if (pending.isEmpty) return const [];

  // (2) The vouchers, into the bridge's file.
  final bridge = files['bridge']!;
  final kept = (bridge['vouchers'] as List? ?? <Object?>[]);
  bridge['vouchers'] = kept;
  final there = {for (final v in kept) (v as Map)['id']};
  for (final m in pending.values) {
    for (final v in (m['vouchers'] as List).cast<Map>()) {
      if (there.add(v['id'])) kept.add(v);
    }
  }
  _write(File('${dir.path}/stardust_bridge.json'), bridge);

  // (3) The balances, where each is still what it was.
  final handles = files['handles']!;
  final souls = (handles['souls'] as Map).cast<String, Object?>();
  final grants = (handles['grants'] as List? ?? <Object?>[]);
  handles['grants'] = grants;
  pending.forEach((id, m) {
    final was = (m['n'] as num).toInt(), have = (souls[id] as num?)?.toInt() ?? 0;
    if (have == was) {
      souls[id] = 0;
      grants.add({'at': DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).toIso8601String(), 'to': id, 'souls': -was, 'why': 'Moved to your wallet ${m['to']}', 'by': 'chain'});
    } else if (have != 0) {
      throw StateError('$id has $have Stardust, not the $was the record says it had: was the relay running?');
    }
  });
  _write(File('${dir.path}/handles.json'), handles);

  // (4) The bound, likewise.
  final buckets = files['buckets']!;
  if (buckets.isNotEmpty) {
    final bound = (buckets['bound'] as Map? ?? <String, Object?>{}).cast<String, Object?>();
    buckets['bound'] = bound;
    pending.forEach((id, m) {
      final was = (m['bound'] as num).toInt();
      if (((bound[id] as num?)?.toInt() ?? 0) == was && was > 0) bound.remove(id);
    });
    _write(File('${dir.path}/stardust.json'), buckets);
  }

  // (5) Done.
  for (final m in pending.values) {
    m['state'] = 'moved';
  }
  _write(File('${dir.path}/stardust_migrated.json'), record);
  return [for (final m in pending.values) ...(m['vouchers'] as List).cast<Map<String, Object?>>()];
}
