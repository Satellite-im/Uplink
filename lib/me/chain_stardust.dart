/// Stardust where the chain is the only ledger (Stardust v2; Matt, 2026-12-09: "yes make it the only ledger", "move when
/// they link a wallet, show the stardust as 'locked' until they do"): what the relay says of this account's Stardust
/// on chain, with the souls message (`{"dir":"souls", …, "chain": {...}}`), sent only while v2 is on there.
///
/// ```
/// "chain": {"chain": 10143, "token": "0x…", "wallet": "0x…" | null, "balance": 1200, "coming": 50, "spending": 0,
///           "locked": 0, "held": [{"n": 20, "until": <ms>}]}
/// ```
///
/// The souls count beside it (`n`) is then `balance - spending`, and 0 with no wallet linked, when all of it is
/// [locked]. The welcome and referral locks (lib/me/locked_souls.dart) are said apart, as they were.
library;

import 'package:flutter/foundation.dart';

@immutable
class ChainStardust {
  const ChainStardust({required this.chain, required this.token, this.wallet, this.balance = 0, this.coming = 0, this.spending = 0, this.locked = 0, this.held = const []});

  /// The chain's number (EIP-155) and the v2 token's address there.
  final int chain;
  final String token;

  /// The wallet linked to the account, lower case; null with none, when the built-in wallet links itself.
  final String? wallet;

  /// Whole Stardust the wallet holds on chain (0 with no wallet).
  final int balance;

  /// Earned and on its way to the wallet: minted, not yet final.
  final int coming;

  /// Spent or sent, signed and not yet final.
  final int spending;

  /// Kept by the relay until a wallet is linked: the account's Stardust from before, which moves to the wallet then.
  final int locked;

  /// Earnings that mint once their 30 days are up, each with when.
  final List<({int n, DateTime until})> held;

  int get heldN => held.fold(0, (s, h) => s + h.n);

  /// The soonest of [held] to mint.
  DateTime? get heldUntil => held.isEmpty ? null : held.map((h) => h.until).reduce((a, b) => a.isBefore(b) ? a : b);

  static final _address = RegExp(r'^0x[0-9a-fA-F]{40}$');

  /// [j] as the relay says it; null where it isn't (no `chain`: v2 is off there).
  static ChainStardust? from(Object? j) {
    if (j is! Map) return null;
    final chain = j['chain'], token = j['token'], wallet = j['wallet'];
    if (chain is! int || token is! String || !_address.hasMatch(token)) return null;
    int count(Object? v) => v is int && v > 0 ? v : 0;
    return ChainStardust(
      chain: chain,
      token: token,
      wallet: wallet is String && _address.hasMatch(wallet) ? wallet.toLowerCase() : null,
      balance: count(j['balance']),
      coming: count(j['coming']),
      spending: count(j['spending']),
      locked: count(j['locked']),
      held: [
        for (final h in (j['held'] is List ? j['held'] as List : const []))
          if (h is Map && h['n'] is int && (h['n'] as int) > 0 && h['until'] is int) (n: h['n'] as int, until: DateTime.fromMillisecondsSinceEpoch(h['until'] as int, isUtc: true)),
      ],
    );
  }

  Map<String, Object?> toJson() => {
    'chain': chain,
    'token': token,
    'wallet': wallet,
    'balance': balance,
    'coming': coming,
    'spending': spending,
    'locked': locked,
    'held': [for (final h in held) {'n': h.n, 'until': h.until.millisecondsSinceEpoch}],
  };

  /// Whether [address] is the wallet linked.
  bool linkedTo(String? address) => wallet != null && address != null && wallet == address.toLowerCase();

  @override
  bool operator ==(Object other) =>
      other is ChainStardust &&
      chain == other.chain &&
      token == other.token &&
      wallet == other.wallet &&
      balance == other.balance &&
      coming == other.coming &&
      spending == other.spending &&
      locked == other.locked &&
      listEquals([for (final h in held) '${h.n}@${h.until.millisecondsSinceEpoch}'], [for (final h in other.held) '${h.n}@${h.until.millisecondsSinceEpoch}']);

  @override
  int get hashCode => Object.hash(chain, token, wallet, balance, coming, spending, locked, held.length);
}
