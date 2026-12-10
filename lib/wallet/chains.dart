/// The chains the Wallet plugin sends on, and the arithmetic of coins and addresses (Matt, 2026-11-28: "Support Monad
/// and Ethereum sends"). Nothing here talks to anything: lib/wallet/rpc.dart reads a chain, and
/// lib/wallet/wc/ asks a wallet to sign.
///
/// **Coins are whole numbers.** An amount is its count of the chain's smallest unit (wei: 18 places for both coins),
/// as a [BigInt]. It is never a double, anywhere: 0.1 has no double, and a sum of money must be the sum that was typed.
/// [parseCoins] reads what a person typed, [coinsWords] writes an amount back exactly, with nothing rounded.
///
/// **Addresses are checked.** An address written in mixed case carries a checksum in its capitals (EIP-55), and one
/// whose capitals are wrong is refused, since a single wrong letter would send coins to nobody.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/digests/keccak.dart';

import 'solana.dart';

/// How a chain works: Ethereum's way (addresses "0x…", eth_sendTransaction) or Solana's (lib/wallet/solana.dart).
enum ChainKind { evm, solana }

/// A chain coins can be sent on: its number (EIP-155), what it and its coin are called, where it is read
/// ([rpc], tried in order), and where a person can look a transfer up.
@immutable
class WalletChain {
  const WalletChain._({required this.id, required this.name, required this.coin, required this.symbol, required this.rpc, required this.explorer, required this.explorerName, required this.deep, this.limitIsCharged = false, this.kind = ChainKind.evm, this.reference = ''});

  /// Its number: EIP-155's on Ethereum's chains; on Solana, which has none, the app's own (101, as wallets long called
  /// its main network).
  final int id;

  /// Ethereum's way or Solana's.
  final ChainKind kind;

  /// Solana's name for the network in CAIP-2 (its genesis hash, cut); '' on Ethereum's chains.
  final String reference;

  bool get isSolana => kind == ChainKind.solana;

  /// "Ethereum", "Monad".
  final String name;

  /// "Ether", "Monad": the coin's own name, where it is said in full.
  final String coin;

  /// "ETH", "MON".
  final String symbol;

  /// The chain's public JSON-RPC addresses, asked in this order: the next where one fails or refuses.
  final List<String> rpc;

  /// The page a transfer can be looked up on, without a "/" at its end, and what that site is called.
  final String explorer;
  final String explorerName;

  /// How many blocks must stand on a transfer's block before a card says it is confirmed. Ethereum makes a block every
  /// twelve seconds and almost never takes one back once two more stand on it; Monad makes one in under half a second
  /// and calls a block final two blocks later, so three there is past its finality and still about a second.
  final int deep;

  /// The chain charges for the gas a transfer is allowed, not the gas it uses (Monad: docs.monad.xyz, Gas pricing). A
  /// plain transfer to a person's address always uses 21,000, so that is what is asked for there ([plainGas]), or a
  /// wallet's own generous guess would be paid for in full.
  final bool limitIsCharged;

  /// What a transfer of coins to an address with no code in it uses, on every chain here.
  static const plainGas = 21000;

  /// Coins have 18 places on both chains.
  static const places = 18;

  /// The chain as WalletConnect and CAIP-2 name it: "eip155:1".
  String get caip => isSolana ? 'solana:$reference' : 'eip155:$id';

  /// [text] as an address on this chain, where it is one: checksummed on Ethereum's, base58 for 32 bytes on Solana.
  String? tidyAddress(String text) => isSolana ? SolAddress.tidy(text) : EthAddress.tidy(text);

  /// [text] as a transfer's id on this chain: a hash on Ethereum's, a signature on Solana; null where it is not one.
  String? tidyTx(String text) => isSolana ? SolAddress.signature(text) : EthAddress.hash(text);

  /// Whether coins sent to [address] could ever be spent: not the address nobody holds.
  bool spendable(String address) => !sameAddress(address, isSolana ? SolAddress.system : EthAddress.zero);

  /// Where [hash] can be looked up.
  String txPage(String hash) => '$explorer/tx/$hash';

  /// Where [address] can be looked up: what it holds and every transfer it has made (the wallet page's Activity).
  String addressPage(String address) => isSolana ? '$explorer/account/$address' : '$explorer/address/$address';

  static const ethereum = WalletChain._(
    id: 1,
    name: 'Ethereum',
    coin: 'Ether',
    symbol: 'ETH',
    rpc: ['https://ethereum-rpc.publicnode.com', 'https://eth.drpc.org', 'https://mainnet.gateway.tenderly.co'],
    explorer: 'https://etherscan.io',
    explorerName: 'Etherscan',
    deep: 2,
  );

  /// Monad's main network (chain 143; docs.monad.xyz, Network information). Its public addresses are rate-limited and
  /// meant for light use, which a card looked up now and then is.
  static const monad = WalletChain._(
    id: 143,
    name: 'Monad',
    coin: 'Monad',
    symbol: 'MON',
    rpc: ['https://rpc.monad.xyz', 'https://rpc1.monad.xyz', 'https://rpc3.monad.xyz'],
    explorer: 'https://monadscan.com',
    explorerName: 'Monadscan',
    deep: 3,
    limitIsCharged: true,
  );

  /// Base, Coinbase's network on Ethereum (chain 8453; docs.base.org, Network information): ETH and USDC for fees of a
  /// cent or less. A block every two seconds; five standing on one is about ten seconds, past where its sequencer has
  /// ever taken one back.
  static const base = WalletChain._(
    id: 8453,
    name: 'Base',
    coin: 'Ether',
    symbol: 'ETH',
    rpc: ['https://mainnet.base.org', 'https://base-rpc.publicnode.com', 'https://base.drpc.org'],
    explorer: 'https://basescan.org',
    explorerName: 'Basescan',
    deep: 5,
  );

  /// Solana's main network (CAIP-2 `solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp`): SOL and USDC, fees of a fraction of a
  /// cent. A transfer is final once the network has finalized its block, about thirteen seconds; [deep] is not used.
  static const solana = WalletChain._(
    id: 101,
    name: 'Solana',
    coin: 'Sol',
    symbol: 'SOL',
    rpc: ['https://api.mainnet-beta.solana.com', 'https://solana-rpc.publicnode.com'],
    explorer: 'https://solscan.io',
    explorerName: 'Solscan',
    deep: 0,
    kind: ChainKind.solana,
    reference: '5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp',
  );

  /// Monad's test network (chain 10143; docs.monad.xyz, Network information), with coins worth nothing: where the
  /// built-in wallet and Stardust are for now ([OwnChain]). Not asked of a connected wallet, and not in [all].
  static const monadTestnet = WalletChain._(
    id: 10143,
    name: 'Monad testnet',
    coin: 'Monad',
    symbol: 'MON',
    rpc: ['https://testnet-rpc.monad.xyz'],
    explorer: 'https://testnet.monadscan.com',
    explorerName: 'Monadscan',
    deep: 3,
    limitIsCharged: true,
  );

  /// Every chain the plugin sends on, in the order they are offered.
  static const all = [ethereum, monad, base, solana];

  /// Every chain a card or a kept transfer may name: [all], and the built-in wallet's where it is another.
  static final List<WalletChain> known = [...all, if (!all.contains(OwnChain.chain)) OwnChain.chain];

  /// Monad's main network or its testnet: drawn with Monad's mark.
  bool get isMonad => this == monad || this == monadTestnet;

  static WalletChain? of(int id) {
    for (final c in known) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// The chain `eip155:<id>` names, where it is one of [all].
  static WalletChain? ofCaip(String caip) {
    for (final c in all) {
      if (c.isSolana && c.caip == caip) return c;
    }
    // Only the chains a connected wallet is asked for: an account it shares on Monad's testnet is not taken.
    final m = _caip.firstMatch(caip);
    final c = m == null ? null : of(int.parse(m.group(1)!));
    return c != null && all.contains(c) ? c : null;
  }

  static final _caip = RegExp(r'^eip155:([1-9][0-9]{0,8})$');

  @override
  String toString() => name;
}

/// Something that can be sent: a chain's own coin, or a token on a chain (Matt, 2026-11-28: "Make sure we support
/// USDC on Ethereum and Monad USDC with clear distinctions about how to deposit each so we dont get confused").
///
/// **USDC on Ethereum and USDC on Monad are two different assets.** One address receives both, but each stays on the
/// network it was sent on, and a wallet shows them apart; moving one to the other takes a bridge. So USDC is never
/// named without its network anywhere in the app: [label] is "USDC on Monad", and every card, page and question uses it.
/// Both are Circle's own USDC (developers.circle.com, USDC contract addresses), 6 places each, read from the chains
/// themselves on 2026-11-28.
@immutable
class WalletAsset {
  const WalletAsset._({required this.chain, required this.symbol, required this.name, required this.places, this.contract});

  final WalletChain chain;

  /// "ETH", "MON", "USDC".
  final String symbol;

  /// "Ether", "Monad", "USD Coin".
  final String name;

  /// How many decimal places its smallest unit has.
  final int places;

  /// The token's contract, checksummed (on Solana its mint); null for the chain's own coin.
  final String? contract;

  bool get native => contract == null;

  /// Its name in kept data: "1", "143:usdc".
  String get id => native ? '${chain.id}' : '${chain.id}:${symbol.toLowerCase()}';

  /// "ETH on Ethereum", "USDC on Monad": what it is called wherever it is shown.
  String get label => '$symbol on ${chain.name}';

  /// "25 USDC on Monad".
  String amount(BigInt units) => '${coinsWords(units, places: places)} $label';

  static const eth = WalletAsset._(chain: WalletChain.ethereum, symbol: 'ETH', name: 'Ether', places: 18);
  static const usdcEthereum = WalletAsset._(chain: WalletChain.ethereum, symbol: 'USDC', name: 'USD Coin', places: 6, contract: '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48');
  static const mon = WalletAsset._(chain: WalletChain.monad, symbol: 'MON', name: 'Monad', places: 18);
  static const usdcMonad = WalletAsset._(chain: WalletChain.monad, symbol: 'USDC', name: 'USD Coin', places: 6, contract: '0x754704Bc059F8C67012fEd69BC8A327a5aafb603');

  /// ETH on Base is Ether, but not the Ether on Ethereum: as with USDC, each stays on the network it was sent on.
  static const ethBase = WalletAsset._(chain: WalletChain.base, symbol: 'ETH', name: 'Ether', places: 18);

  /// Circle's own USDC on Base (developers.circle.com, USDC contract addresses), 6 places.
  static const usdcBase = WalletAsset._(chain: WalletChain.base, symbol: 'USDC', name: 'USD Coin', places: 6, contract: '0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913');

  /// SOL, 9 places (lamports).
  static const sol = WalletAsset._(chain: WalletChain.solana, symbol: 'SOL', name: 'Sol', places: 9);

  /// Circle's own USDC on Solana, by its mint (developers.circle.com, USDC contract addresses), 6 places.
  static const usdcSolana = WalletAsset._(chain: WalletChain.solana, symbol: 'USDC', name: 'USD Coin', places: 6, contract: 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v');

  /// Everything that can be sent, grouped by network in the order the networks are offered.
  static const all = [eth, usdcEthereum, mon, usdcMonad, ethBase, usdcBase, sol, usdcSolana];

  /// MON on Monad's testnet, where the built-in wallet is for now ([OwnChain]).
  static const monTestnet = WalletAsset._(chain: WalletChain.monadTestnet, symbol: 'MON', name: 'Monad', places: 18);

  /// Stardust, the token ("Stardust", SDUST, 18 places), on [OwnChain.chain]; null where it has no address there.
  static const WalletAsset? stardust = OwnChain.stardustToken == null ? null : WalletAsset._(chain: OwnChain.chain, symbol: 'SDUST', name: 'Stardust', places: 18, contract: OwnChain.stardustToken);

  /// What the built-in wallet holds and sends (Matt, 2026-12-08: "Only stardust and monad so we can fund
  /// transactions"): MON on its chain, which pays each transfer's fee, and Stardust.
  static List<WalletAsset> get builtIn => [nativeOf(OwnChain.chain), ?stardust];

  /// Everything a card or a kept transfer may name: [all], and the built-in wallet's where they are others.
  static final List<WalletAsset> known = [...all, if (!all.contains(nativeOfAll(OwnChain.chain))) monTestnet, ?stardust];

  static WalletAsset? nativeOfAll(WalletChain chain) => all.where((a) => a.chain == chain && a.native).firstOrNull;

  /// What can be sent on [chain]: its own coin first.
  static List<WalletAsset> on(WalletChain chain) => [for (final a in all) if (a.chain == chain) a];

  /// [chain]'s own coin.
  static WalletAsset nativeOf(WalletChain chain) => known.firstWhere((a) => a.chain == chain && a.native);

  /// The token at [contract] on chain [chainId], where it is one this app sends; null for any other.
  static WalletAsset? token(int chainId, String contract) {
    for (final a in known) {
      if (!a.native && a.chain.id == chainId && sameAddress(a.contract!, contract)) return a;
    }
    return null;
  }

  static WalletAsset? ofId(String id) {
    for (final a in known) {
      if (a.id == id) return a;
    }
    return null;
  }

  @override
  String toString() => label;
}

/// Where the built-in wallet (lib/wallet/own_wallet.dart) and the Stardust token are: the one place to change when
/// they move (Matt, 2026-12-08: Stardust on Monad's testnet, "Yes, testnet only"). To go to Monad's main network, set
/// [chain] to WalletChain.monad and [stardustToken] to the token's address there.
///
/// The stardust-token branch (lib/stardust/stardust_chain.dart, StardustChain.monadTestnet) names the same token and
/// its bridge; once it is merged, it should read the token from here, or this from it, so the address is written once.
abstract final class OwnChain {
  /// Monad's testnet for now.
  static const WalletChain chain = WalletChain.monadTestnet;

  /// The Stardust token (contracts/stardust/src/Stardust.sol) on [chain]: lib/stardust/stardust_chain.dart's
  /// `StardustChain.monadTestnet.token`, written out again because a constant can't read another's field
  /// (test/own_wallet_test.dart holds the two the same). Null where there is none on [chain].
  // ignore: unnecessary_nullable_for_final_variable_declarations
  static const String? stardustToken = '0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab';

  /// The CirclePass (contracts/stardust/src/CirclePass.sol) on [chain], that paid circles are paid through
  /// (lib/circles/paid_circle.dart), paid in Stardust v2: deployed 2026-12-09 (contracts/stardust/deployments/monad-testnet.json). Null
  /// would mean none: no circle can be made paid, and the screens say so. A test sets its own.
  static String? circlePass = '0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05';
}

/// An ERC-20 token's `Transfer(from, to, value)` event, as its first topic: what a token transfer leaves in its receipt.
const erc20TransferTopic = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';

/// [address] as a 32-byte word, in lower-case hex with "0x": how an event's topic carries it.
String addressWord(String address) => '0x${address.substring(2).toLowerCase().padLeft(64, '0')}';

/// The call data of an ERC-20 `transfer(to, amount)`.
String erc20Transfer(String to, BigInt amount) => '0xa9059cbb${to.substring(2).toLowerCase().padLeft(64, '0')}${amount.toRadixString(16).padLeft(64, '0')}';

/// The call data of an ERC-20 `approve(spender, amount)`.
String erc20Approve(String spender, BigInt amount) => '0x095ea7b3${spender.substring(2).toLowerCase().padLeft(64, '0')}${amount.toRadixString(16).padLeft(64, '0')}';

/// The call data of an ERC-20 `balanceOf(owner)`.
String erc20BalanceOf(String owner) => '0x70a08231${owner.substring(2).toLowerCase().padLeft(64, '0')}';

final _typed = RegExp(r'^[0-9]{0,30}(?:[.,][0-9]{0,30})?$');

/// What [typed] is in the smallest unit: "0.05" is 50000000000000000. Digits with at most one "." or "," before the
/// decimals (some keyboards have only the comma), and no more than [places] of them; nothing else, so "1,000" is one
/// and no thousand, and what is about to be sent is always shown back in [coinsWords] before it goes. Null for
/// anything that is not an amount, and for nothing at all.
BigInt? parseCoins(String typed, {int places = WalletChain.places}) {
  final s = typed.trim();
  if (s.isEmpty || !_typed.hasMatch(s)) return null;
  final cut = s.indexOf(RegExp('[.,]'));
  final whole = cut < 0 ? s : s.substring(0, cut);
  final part = cut < 0 ? '' : s.substring(cut + 1);
  if (whole.isEmpty && part.isEmpty) return null;
  if (part.length > places) return null;
  return BigInt.parse('${whole.isEmpty ? '0' : whole}${part.padRight(places, '0')}');
}

/// [units] written out exactly: "0.05", "1", "1234.000000000000000001". Never rounded and never grouped, so it reads
/// the same everywhere and [parseCoins] reads it back to the same number.
String coinsWords(BigInt units, {int places = WalletChain.places}) {
  if (units.isNegative) return '-${coinsWords(-units, places: places)}';
  final digits = units.toString().padLeft(places + 1, '0');
  final whole = digits.substring(0, digits.length - places);
  final part = digits.substring(digits.length - places).replaceFirst(RegExp(r'0+$'), '');
  return part.isEmpty ? whole : '$whole.$part';
}

/// [units] for a line that only says roughly how much is held: cut (never rounded up) to [most] decimals, "0.1234".
String coinsAbout(BigInt units, {int places = WalletChain.places, int most = 4}) {
  final step = BigInt.from(10).pow(places - most);
  return coinsWords(units - units.remainder(step), places: places);
}

/// "0.05 ETH".
String coinsOf(BigInt units, WalletChain chain) => '${coinsWords(units)} ${chain.symbol}';

/// Ethereum's addresses, as both chains here write them: "0x" and forty hex digits.
abstract final class EthAddress {
  static final _shape = RegExp(r'^0x[0-9a-fA-F]{40}$');
  static final _hash = RegExp(r'^0x[0-9a-f]{64}$');

  /// The address nothing can spend from: coins sent to it are gone.
  static const zero = '0x0000000000000000000000000000000000000000';

  /// [address] with its checksum in its capitals (EIP-55): what is shown, sent and kept.
  static String checksummed(String address) {
    final lower = address.substring(2).toLowerCase();
    final hash = keccak256(ascii.encode(lower));
    final out = StringBuffer('0x');
    for (var i = 0; i < 40; i++) {
      final nibble = i.isEven ? hash[i ~/ 2] >> 4 : hash[i ~/ 2] & 0x0f;
      out.write(nibble >= 8 ? lower[i].toUpperCase() : lower[i]);
    }
    return out.toString();
  }

  /// [text] as an address, checksummed; null where it is not one. Written all in one case it carries no checksum and
  /// is taken as it is; written in mixed case its capitals must be the checksum's.
  static String? tidy(String text) {
    final s = text.trim();
    if (!_shape.hasMatch(s)) return null;
    final body = s.substring(2);
    final sum = checksummed(s);
    if (body == body.toLowerCase() || body == body.toUpperCase()) return sum;
    return sum == s ? sum : null;
  }

  /// Whether the two are one address, however each is capitalised.
  static bool same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  /// "0x52908400…C8d2": enough of both ends to tell one from another at a glance. A whole address is shown wherever
  /// one is about to be paid.
  static String short(String address) => address.length < 12 ? address : '${address.substring(0, 6)}…${address.substring(address.length - 4)}';

  /// [text] as a transfer's hash ("0x" and 64 hex digits), in lower case; null where it is not one.
  static String? hash(String text) {
    final s = text.trim().toLowerCase();
    return _hash.hasMatch(s) ? s : null;
  }
}

/// Whether the two are one address: on Ethereum's chains however each is capitalised, on Solana exactly (base58's
/// capitals are part of it).
bool sameAddress(String a, String b) => a.startsWith('0x') && b.startsWith('0x') ? EthAddress.same(a, b) : a == b;

/// "0x5290…C8d2", "5Q54…e4j1": enough of both ends to tell one from another at a glance.
String shortAddress(String address) => address.startsWith('0x') ? EthAddress.short(address) : (address.length < 12 ? address : '${address.substring(0, 4)}…${address.substring(address.length - 4)}');

/// Keccak-256, which Ethereum's addresses and checksums are made with (not the SHA-3 the standard became).
Uint8List keccak256(List<int> bytes) => KeccakDigest(256).process(Uint8List.fromList(bytes));

/// [v] as JSON-RPC writes a number: "0x0", "0xb1a2bc2ec50000".
String hexQuantity(BigInt v) => '0x${v.toRadixString(16)}';

/// The number [j] is where it is one as JSON-RPC writes them ("0x1a"); null for anything else.
BigInt? quantityOf(Object? j) {
  if (j is! String || !j.startsWith('0x') || j.length < 3 || j.length > 66) return null;
  return BigInt.tryParse(j.substring(2), radix: 16);
}
