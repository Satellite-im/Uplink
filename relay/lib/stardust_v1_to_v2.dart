import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'eip712.dart';
import 'stardust_v2.dart';

/// Moving Stardust v1's token holders to v2 (the app's docs/stardust_token.md, "v2"; Matt, 2026-12-09: "yes make it
/// the only ledger"). Each v1 holder's balance, read at one block once v1's bridge is paused, is minted to the same
/// wallet on v2: queued in the relay's stardust_v2.json as its own mints (the relay signs and claims them from its
/// payer key, and its watcher knows their claims), so nothing on the chain is done by hand and no alarm fires. v1's
/// tokens stay where they are; v1 is no longer read by the app.
///
/// - **Who holds v1**: every wallet a v1 voucher was claimed to (stardust_bridge.json), every wallet the 2026-12-09
///   migration sent to (stardust_migrated.json), and any named on the command line. The plan is **whole** only where
///   their balances add up to v1's `totalSupply` at that block: then nobody was missed (a wallet that got v1 tokens from
///   another holder would make the sum short).
/// - **Once a holder**: stardust_v1_to_v2.json records each holder as it is planned, before anything is queued; a
///   holder in it is never planned again, and one recorded but not queued (a stop between) is queued under the same key.
class V1Holder {
  V1Holder({required this.wallet, required this.whole, required this.units, this.who});

  /// The wallet (lower case), its balance in whole Stardust (rounded down) and in the token's units, and the account
  /// that linked it, where one did.
  final String wallet;
  final int whole;
  final BigInt units;
  final String? who;

  Map<String, Object?> toJson() => {'wallet': wallet, 'n': whole, 'units': units.toString(), 'who': ?who};
}

class V1Plan {
  V1Plan({required this.block, required this.supply, required this.holders, required this.skipped, required this.done});
  final int block;
  final BigInt supply;
  final List<V1Holder> holders, skipped;

  /// Holders moved by an earlier run, by wallet.
  final Set<String> done;

  BigInt get held => [...holders, ...skipped].fold(BigInt.zero, (a, h) => a + h.units);

  /// Whether every v1 token is accounted for: the holders' balances add up to the supply.
  bool get whole => held == supply;

  List<V1Holder> get toMove => [for (final h in holders) if (h.whole > 0 && !done.contains(h.wallet)) h];

  Map<String, Object?> summary({int maxPerClaim = 50000}) {
    final move = toMove;
    final n = move.fold(0, (a, h) => a + h.whole);
    return {
      'block': block,
      'v1 supply': _whole(supply),
      'held by the wallets known': _whole(held),
      'every token accounted for': whole,
      'move': {'holders': move.length, 'stardust': n, 'vouchers': move.fold(0, (a, h) => a + (h.whole + maxPerClaim - 1) ~/ maxPerClaim)},
      'moved before': done.length,
      'skipped': {'holders': skipped.length, 'stardust': skipped.fold(0, (a, h) => a + h.whole)},
      'holders': [for (final h in move) {'wallet': h.wallet, 'n': h.whole, 'account': h.who == null ? 'none linked' : '${h.who!.substring(0, min(6, h.who!.length))}…'}],
      'part Stardust left behind': _whole(move.fold(BigInt.zero, (a, h) => a + h.units) - BigInt.from(n) * StardustV2.unit),
    };
  }

  static String _whole(BigInt units) {
    final w = units ~/ StardustV2.unit, rest = units % StardustV2.unit;
    return rest == BigInt.zero ? '$w' : '$w + ${rest * BigInt.from(1000) ~/ StardustV2.unit}/1000';
  }
}

/// The relay's files the move reads: the wallets accounts linked and the vouchers claimed (stardust_bridge.json), the
/// 2026-12-09 migration's record (stardust_migrated.json), and this move's own (stardust_v1_to_v2.json).
class V1Files {
  V1Files(this.dir);
  final Directory dir;

  Map _read(String name) {
    final f = File('${dir.path}/$name');
    return f.existsSync() ? jsonDecode(f.readAsStringSync()) as Map : {};
  }

  late final Map bridge = _read('stardust_bridge.json');
  late final Map migrated = _read('stardust_migrated.json');
  late final Map record = _read('stardust_v1_to_v2.json');

  /// Which account linked each wallet.
  Map<String, String> get accounts => {
    for (final e in (bridge['wallets'] as Map? ?? const {}).entries) ((e.value as Map)['a'] as String).toLowerCase(): e.key as String,
  };

  /// Every wallet known to have held v1.
  Set<String> get wallets {
    final out = <String>{};
    for (final v in (bridge['vouchers'] as List? ?? const [])) {
      if ((v as Map)['state'] == 'claimed') out.add((v['to'] as String).toLowerCase());
    }
    for (final m in (migrated['moved'] as Map? ?? const {}).values) {
      for (final v in ((m as Map)['vouchers'] as List? ?? const [])) {
        out.add(((v as Map)['to'] as String).toLowerCase());
      }
    }
    return out;
  }

  Map<String, Map<String, Object?>> get recorded => {
    for (final e in (record['holders'] as Map? ?? const {}).entries) e.key as String: (e.value as Map).cast<String, Object?>(),
  };

  void writeRecord(Map<String, Object?> j) {
    final f = File('${dir.path}/stardust_v1_to_v2.json');
    final tmp = File('${f.path}.tmp')..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(j));
    tmp.renameSync(f.path);
  }
}

/// Reads each wallet's v1 balance and v1's supply at [block]: the plan, or null where the chain didn't answer.
Future<V1Plan?> planV1Move({
  required StardustV2Chain chain,
  required String v1Token,
  required int block,
  required V1Files files,
  Iterable<String> extra = const [],
  Set<String> skip = const {},
}) async {
  final accounts = files.accounts;
  final wallets = {...files.wallets, for (final w in extra) w.toLowerCase()};
  final supply = await chain.read(v1Token, Abi.selector('totalSupply()'), block: block);
  if (supply == null) return null;
  final holders = <V1Holder>[], skipped = <V1Holder>[];
  for (final w in wallets.toList()..sort()) {
    final units = await chain.read(v1Token, [...Abi.selector('balanceOf(address)'), ...Eip712.addressWord(w)], block: block);
    if (units == null) return null;
    if (units == BigInt.zero) continue;
    final h = V1Holder(wallet: w, whole: (units ~/ StardustV2.unit).toInt(), units: units, who: accounts[w]);
    (skip.contains(w) ? skipped : holders).add(h);
  }
  return V1Plan(block: block, supply: supply, holders: holders, skipped: skipped, done: files.recorded.keys.toSet());
}

/// Queues [plan]'s moves in [v2] (its stardust_v2.json, the relay stopped): each holder recorded first, then queued,
/// then marked queued. A holder recorded but not queued (a stop between) is queued now under its recorded key. What
/// was queued now.
List<Map<String, Object?>> applyV1Move(V1Plan plan, V1Files files, StardustV2 v2, {required String v1Token, required Random random}) {
  final record = <String, Object?>{'v': 1, 'v1Token': v1Token.toLowerCase(), 'block': plan.block, ...files.record};
  final holders = <String, Object?>{...files.recorded};
  final made = <Map<String, Object?>>[];
  for (final h in plan.toMove) {
    final key = Eip712.hex0x([for (var i = 0; i < 32; i++) random.nextInt(256)]);
    holders[h.wallet] = {...h.toJson(), 'key': key, 'state': 'planned', 'block': plan.block};
  }
  record['holders'] = holders;
  files.writeRecord(record);
  for (final e in holders.entries) {
    final h = (e.value as Map).cast<String, Object?>();
    if (h['state'] != 'planned') continue;
    final who = h['who'] as String? ?? 'wallet:${e.key}';
    final key = h['key'] as String;
    if (!v2.hasMove(key)) v2.addV1(who, e.key, h['n'] as int, key);
    holders[e.key] = {...h, 'state': 'queued'};
    made.add({'wallet': e.key, 'n': h['n'], 'who': who});
  }
  files.writeRecord(record..['holders'] = holders);
  return made;
}
