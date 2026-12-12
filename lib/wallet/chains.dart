/// The chains the Wallet plugin sends on, and the arithmetic of coins and addresses. Monad alone (Matt, 2026-12-10:
/// "Remove Ethereum from the app since we're operating on monad, it will just confuse users so just support Monad, USDC
/// monad and Stardust"): MON and USDC on Monad from a connected wallet, MON and Stardust from the built-in one. Nothing
/// here talks to anything: lib/wallet/rpc.dart reads a chain, and lib/wallet/wc/ asks a wallet to sign.
///
/// **Coins are whole numbers.** An amount is its count of the smallest unit (wei for MON: 18 places),
/// as a [BigInt]. It is never a double, anywhere: 0.1 has no double, and a sum of money must be the sum that was typed.
/// [parseCoins] reads what a person typed, [coinsWords] writes an amount back exactly, with nothing rounded.
///
/// **Addresses are checked.** An address written in mixed case carries a checksum in its capitals (EIP-55), and one
/// whose capitals are wrong is refused, since a single wrong letter would send coins to nobody.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/digests/keccak.dart';

/// A chain coins can be sent on: its number (EIP-155), what it and its coin are called, where it is read
/// ([rpc], tried in order), and where a person can look a transfer up.
@immutable
class WalletChain {
  const WalletChain._({required this.id, required this.name, required this.coin, required this.symbol, required this.rpc, required this.explorer, required this.explorerName, required this.deep, this.limitIsCharged = false});

  /// Its number (EIP-155): 143 for Monad.
  final int id;

  /// "Monad".
  final String name;

  /// "Monad": the coin's own name, where it is said in full.
  final String coin;

  /// "MON".
  final String symbol;

  /// The chain's public JSON-RPC addresses, asked in this order: the next where one fails or refuses.
  final List<String> rpc;

  /// The page a transfer can be looked up on, without a "/" at its end, and what that site is called.
  final String explorer;
  final String explorerName;

  /// How many blocks must stand on a transfer's block before a card says it is confirmed. Monad makes one in under half
  /// a second and calls a block final two blocks later, so three is past its finality and still about a second.
  final int deep;

  /// The chain charges for the gas a transfer is allowed, not the gas it uses (Monad: docs.monad.xyz, Gas pricing). A
  /// plain transfer to a person's address always uses 21,000, so that is what is asked for there ([plainGas]), or a
  /// wallet's own generous guess would be paid for in full.
  final bool limitIsCharged;

  /// What a transfer of coins to an address with no code in it uses, on every chain here.
  static const plainGas = 21000;

  /// MON has 18 places.
  static const places = 18;

  /// The chain as WalletConnect and CAIP-2 name it: "eip155:143".
  String get caip => 'eip155:$id';

  /// [text] as an address on this chain, checksummed, where it is one.
  String? tidyAddress(String text) => EthAddress.tidy(text);

  /// [text] as a transfer's hash on this chain; null where it is not one.
  String? tidyTx(String text) => EthAddress.hash(text);

  /// Whether coins sent to [address] could ever be spent: not the address nobody holds.
  bool spendable(String address) => !sameAddress(address, EthAddress.zero);

  /// Where [hash] can be looked up.
  String txPage(String hash) => '$explorer/tx/$hash';

  /// Where [address] can be looked up: what it holds and every transfer it has made (the wallet page's Activity).
  String addressPage(String address) => '$explorer/address/$address';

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

  /// Every chain the plugin sends on: Monad's main network alone. Ethereum, Base and Solana were offered until
  /// 2026-12-10; a card from an older build that names one of them is read as plain words.
  static const all = [monad];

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
    // Only the chains a connected wallet is asked for: an account it shares on Monad's testnet is not taken.
    final m = _caip.firstMatch(caip);
    final c = m == null ? null : of(int.parse(m.group(1)!));
    return c != null && all.contains(c) ? c : null;
  }

  static final _caip = RegExp(r'^eip155:([1-9][0-9]{0,8})$');

  @override
  String toString() => name;
}

/// Something that can be sent: a chain's own coin, or a token on a chain: MON, USDC on Monad and Stardust.
///
/// **USDC is named with its network.** USDC on another network never arrives as USDC on Monad, so it is never named
/// without "on Monad" anywhere in the app: [label] is "USDC on Monad", and every card, page and question uses it. It
/// is Circle's own USDC (developers.circle.com, USDC contract addresses), 6 places, read from the chain on 2026-11-28.
@immutable
class WalletAsset {
  const WalletAsset._({required this.chain, required this.symbol, required this.name, required this.places, this.contract});

  final WalletChain chain;

  /// "MON", "USDC", "SDUST".
  final String symbol;

  /// "Monad", "USD Coin", "Stardust".
  final String name;

  /// How many decimal places its smallest unit has.
  final int places;

  /// The token's contract, checksummed; null for the chain's own coin.
  final String? contract;

  bool get native => contract == null;

  /// Its name in kept data: "143", "143:usdc".
  String get id => native ? '${chain.id}' : '${chain.id}:${symbol.toLowerCase()}';

  /// "MON on Monad", "USDC on Monad": what it is called wherever it is shown.
  String get label => '$symbol on ${chain.name}';

  /// "25 USDC on Monad".
  String amount(BigInt units) => '${coinsWords(units, places: places)} $label';

  static const mon = WalletAsset._(chain: WalletChain.monad, symbol: 'MON', name: 'Monad', places: 18);
  static const usdcMonad = WalletAsset._(chain: WalletChain.monad, symbol: 'USDC', name: 'USD Coin', places: 6, contract: '0x754704Bc059F8C67012fEd69BC8A327a5aafb603');

  /// Everything a connected wallet sends: MON and USDC on Monad.
  static const all = [mon, usdcMonad];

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

  /// The CirclePasses deployed before a receipt named its post (the contracts' audit of 2026-12-11, L8), in lower case:
  /// what is signed for them has no post in it. Every other is the contract as it is now
  /// (lib/circles/paid_circle.dart, CirclePay.namesPosts).
  static const circlePassesBefore = {'0xa42dd249d9744c80c6354b27045bbae2b0662cb5', '0x0756914af1a02f5bfac391eaedece4d1c57eff05'};

  /// UplinkNames (contracts/stardust/src/UplinkNames.sol) on [chain]: usernames as records anyone can read
  /// (lib/me/name_chain.dart, docs/onchain_usernames.md): deployed 2026-12-10 (contracts/stardust/deployments/monad-testnet.json).
  /// Null would mean none: nothing is signed or read, and the relay's word stands alone. A test sets its own.
  static String? names = '0x012a2b1770c26b3134190013f3326D9935745407';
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

/// "0.05 MON".
String coinsOf(BigInt units, WalletChain chain) => '${coinsWords(units)} ${chain.symbol}';

/// Monad's addresses, written as Ethereum's are (Monad runs the same machine): "0x" and forty hex digits.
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

/// Whether the two are one address, however each is capitalised.
bool sameAddress(String a, String b) => EthAddress.same(a, b);

/// "0x5290…C8d2": enough of both ends to tell one from another at a glance.
String shortAddress(String address) => EthAddress.short(address);

/// Keccak-256, which addresses and checksums are made with (not the SHA-3 the standard became).
Uint8List keccak256(List<int> bytes) => KeccakDigest(256).process(Uint8List.fromList(bytes));

/// [v] as JSON-RPC writes a number: "0x0", "0xb1a2bc2ec50000".
String hexQuantity(BigInt v) => '0x${v.toRadixString(16)}';

/// The number [j] is where it is one as JSON-RPC writes them ("0x1a"); null for anything else.
BigInt? quantityOf(Object? j) {
  if (j is! String || !j.startsWith('0x') || j.length < 3 || j.length > 66) return null;
  return BigInt.tryParse(j.substring(2), radix: 16);
}
