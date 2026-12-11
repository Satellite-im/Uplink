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

/// A bridge Stardust's vouchers are claimed on, and the version of its EIP-712 domain: what a voucher naming it is
/// hashed and signed under. The version is the contract's, as its constructor gives it, so it is known by which bridge
/// it is, never guessed: [v1] for contracts/stardust/src/StardustBridge.sol, [v2] for StardustBridgeV2.sol
/// (test/stardust_voucher_test.dart holds both to the sources, test/live/chain_live_test.dart to the chain).
@immutable
class StardustBridgeAt {
  const StardustBridgeAt(this.address, this.version);

  /// The bridge, checksummed.
  final String address;

  /// Its domain's version: [v1] or [v2].
  final String version;

  /// `EIP712("Stardust Bridge", "1")`: v1's StardustBridge, for v1's token (paused since v2, 2026-12-09).
  static const v1 = '1';

  /// `EIP712("Stardust Bridge", "2")`: StardustBridgeV2, for Stardust v2's token. "A v1 voucher is no good here."
  static const v2 = '2';

  @override
  String toString() => '$address ($version)';
}

/// A chain the Stardust token is on: its number (EIP-155), what it is called, where it is read, and the two contracts
/// once they are deployed there.
@immutable
class StardustChain {
  const StardustChain._({required this.id, required this.name, required List<String> rpc, required this.explorer, required this.explorerName, this.wallet, this.token, this.bridge, this.bridges = const []}) : _rpc = rpc;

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

  /// The bridge that mints against the relay's vouchers now (contracts/stardust/src/StardustBridgeV2.sol),
  /// checksummed; null until it is deployed here. A voucher names its bridge, and is only good on that one.
  final String? bridge;

  /// Every bridge deployed here, [bridge] and those before it, each with its domain's version: how a voucher naming
  /// one is hashed ([bridgeVersion]).
  final List<StardustBridgeAt> bridges;

  /// The version of the EIP-712 domain of the bridge at [address] here ([StardustBridgeAt.v1] or [StardustBridgeAt.v2]);
  /// null for a bridge this app doesn't know, whose vouchers it can't check.
  String? bridgeVersion(String address) {
    for (final b in bridges) {
      if (EthAddress.same(b.address, address)) return b.version;
    }
    return null;
  }

  /// The chain's block explorer, where anyone can look at a transaction, an address or a contract (Matt, 2026-12-09:
  /// "add buttons to view transactions on chain and view the contract and such in app"), and what it is called.
  final String explorer, explorerName;

  /// A transaction's page on [explorer].
  String txPage(String hash) => '$explorer/tx/$hash';

  /// An address's page on [explorer]: a wallet, or a contract's own page.
  String addressPage(String address) => '$explorer/address/$address';

  /// The token's page on [explorer]: its supply, holders and transfers; null until it is deployed here.
  String? get tokenPage => token == null ? null : '$explorer/token/$token';

  /// The Stardust transfers to and from [address] alone, on the token's page; null until it is deployed here.
  String? holdingsPage(String address) => token == null ? null : '$explorer/token/$token?a=$address';

  /// Whether both contracts are on this chain, so a voucher can be claimed and tokens sent to the app.
  bool get deployed => token != null && bridge != null;

  /// Monad's test network (chain 10143; docs.monad.xyz, Network information), with tokens worth nothing, for testers
  /// only. Stardust v2 (the chain the only ledger), deployed 2026-12-09 from block 86764027; v1's token and bridge
  /// (0x8df9…adB, 0x930E…2693, from 2026-12-08) are paused and moved over (contracts/stardust/deployments/monad-testnet.json).
  /// Its bridges: v2's, v1's, and the two v1 bridges replaced on 2026-12-08 (the record's `replaced`), all paused but
  /// v2's.
  static const monadTestnet = StardustChain._(
    id: 10143,
    name: 'Monad testnet',
    rpc: ['https://testnet-rpc.monad.xyz'],
    explorer: 'https://testnet.monadscan.com',
    explorerName: 'Monadscan',
    token: '0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab',
    bridge: '0x792F43eF83F90c3577ee06D5C96921568E7e948D',
    bridges: [
      StardustBridgeAt('0x792F43eF83F90c3577ee06D5C96921568E7e948D', StardustBridgeAt.v2),
      StardustBridgeAt('0x930E25719b31b4FF3f3F6169518409bfd3Fe2693', StardustBridgeAt.v1),
      StardustBridgeAt('0x0D6ed01CE3eDCbc19c52be58CEBCdae12C8c255d', StardustBridgeAt.v1),
      StardustBridgeAt('0x76210Ae6b7b7527da46ec1211ef656bB95590203', StardustBridgeAt.v1),
    ],
  );

  /// Monad's main network (chain 143), the Wallet plugin's [WalletChain.monad]: after an audit of the contracts.
  static const monad = StardustChain._(id: 143, name: 'Monad', rpc: [], explorer: 'https://monadscan.com', explorerName: 'Monadscan', wallet: WalletChain.monad, token: null, bridge: null);

  /// [base] with the contracts the relay names (Stardust v2, deployed apart from v1's: lib/stardust/stardust_typed.dart).
  /// The bridges known are [base]'s: one the relay names that isn't among them has no domain version here.
  factory StardustChain.withContracts(StardustChain base, {required String token, String? bridge}) => StardustChain._(
    id: base.id,
    name: base.name,
    rpc: base._rpc,
    explorer: base.explorer,
    explorerName: base.explorerName,
    wallet: base.wallet,
    token: EthAddress.tidy(token) ?? token,
    bridge: bridge == null ? null : (EthAddress.tidy(bridge) ?? bridge),
    bridges: base.bridges,
  );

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
