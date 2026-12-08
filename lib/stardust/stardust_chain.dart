/// Where Stardust lives as a token, and how many of the token's units make one Stardust (docs/stardust_token.md).
///
/// **Stardust is app points first.** Earning and spending stay in the relay's own ledger, free and instant; the chain
/// only comes in when someone withdraws free Stardust as tokens (a voucher the relay signs, claimed on the bridge) or
/// deposits tokens back (burned by `sendToApp`). Nothing here talks to a chain: it says which chain, which contracts,
/// and turns counts into the token's units and back.
///
/// **Monad**, for now: about a hundredth of a cent to move a token and nothing extra for a new holder, and the Wallet
/// plugin already speaks to it (lib/wallet/chains.dart). Its testnet first, then its main network. The contracts are
/// plain ERC-20 and EIP-712, so they deploy unchanged elsewhere (Base) should Monad falter.
///
/// **Amounts are whole numbers.** The token has 18 places, as ETH and MON do, and an amount on the chain is its count
/// of the smallest unit as a [BigInt]: one Stardust is 10^18 of them. It is never a double. The app counts whole
/// Stardust, so a count of units that is not a whole number of Stardust is refused, never rounded.
library;

import 'package:flutter/foundation.dart';

import '../wallet/chains.dart';

/// A chain the Stardust token is on: its number (EIP-155), what it is called, where it is read, and the two contracts
/// once they are deployed there.
@immutable
class StardustChain {
  const StardustChain._({required this.id, required this.name, required List<String> rpc, this.wallet, this.token, this.bridge}) : _rpc = rpc;

  /// Its number, which every voucher's EIP-712 domain carries, so a voucher for one chain is no use on another.
  final int id;

  /// "Monad testnet", "Monad".
  final String name;

  /// The Wallet plugin's chain where this is one it sends on (Monad's main network); null for a testnet.
  final WalletChain? wallet;

  final List<String> _rpc;

  /// The chain's public JSON-RPC addresses, asked in this order: the Wallet plugin's own where it has the chain.
  List<String> get rpc => wallet?.rpc ?? _rpc;

  /// The Stardust token (contracts/stardust/src/Stardust.sol), checksummed; null until it is deployed here.
  final String? token;

  /// The bridge that mints against the relay's vouchers (contracts/stardust/src/StardustBridge.sol), checksummed;
  /// null until it is deployed here. A voucher names its bridge, and is only good on that one.
  final String? bridge;

  /// Whether both contracts are on this chain, so a voucher can be claimed and tokens sent to the app.
  bool get deployed => token != null && bridge != null;

  /// Monad's test network (chain 10143; docs.monad.xyz, Network information), with tokens worth nothing, for testers
  /// only. Deployed 2026-12-08 from block 86469255, after the day's audit (contracts/stardust/deployments/monad-testnet.json).
  static const monadTestnet = StardustChain._(
    id: 10143,
    name: 'Monad testnet',
    rpc: ['https://testnet-rpc.monad.xyz'],
    token: '0x8df96Ad3F991B50A23D94b5ab51ed87a266b5adB',
    bridge: '0x930E25719b31b4FF3f3F6169518409bfd3Fe2693',
  );

  /// Monad's main network (chain 143), the Wallet plugin's [WalletChain.monad]: after an audit of the contracts.
  static const monad = StardustChain._(id: 143, name: 'Monad', rpc: [], wallet: WalletChain.monad, token: null, bridge: null);

  /// Every chain Stardust may be on, the testnet first.
  static const all = [monadTestnet, monad];

  /// The chain numbered [id], where Stardust may be on it.
  static StardustChain? of(int id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  String toString() => name;
}

/// Whole Stardust and the token's units: 18 places, so one Stardust is 10^18 units.
abstract final class StardustUnits {
  /// The token's decimals, as `Stardust.decimals()` returns them.
  static const places = 18;

  /// One Stardust in the token's units: 10^18.
  static final BigInt one = BigInt.from(10).pow(places);

  /// [whole] Stardust in the token's units. A negative count is no amount at all and throws.
  static BigInt ofWhole(BigInt whole) {
    if (whole.isNegative) throw ArgumentError.value(whole, 'whole', 'a count of Stardust is never negative');
    return whole * one;
  }

  /// [whole] Stardust, as the app's ledger counts them (an int), in the token's units.
  static BigInt of(int whole) => ofWhole(BigInt.from(whole));

  /// Whether [units] is a whole number of Stardust, and not below nothing: what `sendToApp` takes and a voucher should
  /// carry.
  static bool isWhole(BigInt units) => !units.isNegative && units.remainder(one) == BigInt.zero;

  /// [units] as whole Stardust; null where it is negative or has a part of a Stardust, which the app has no way to
  /// count and never rounds away.
  static BigInt? wholeOf(BigInt units) => isWhole(units) ? units ~/ one : null;

  /// [units] written out exactly as Stardust, "1000" or "0.5", never rounded: for a log or a line that says what the
  /// chain holds.
  static String words(BigInt units) => coinsWords(units, places: places);
}
