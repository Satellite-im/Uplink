/// What the Wallet plugin says in a conversation with a friend, as words (Matt, 2026-11-28: "the ability to send
/// crypto between friends within the app"). A message between friends is words and nothing else, kept and copied to
/// one's other devices as words (lib/friends/file_card.dart, lib/souls/souls_send.dart), so each of these is words
/// too: a first line anyone can read, in a build with no Wallet plugin or from before it, and a last line for the app.
///
/// - [WalletAsk]: "What's your wallet address?" A friend with the plugin answers it with a press.
/// - [WalletAddress]: "My wallet address is 0x…", and which chains it is good on. This is how a friend's address is
///   learned: from the friend, in the sealed conversation with them, never typed and never looked up anywhere.
/// - [WalletPayment]: "I sent you 0.05 ETH on Ethereum.", with the transfer's hash. Anyone can write those words, so
///   a card says coins were sent only once the chain itself shows that transfer (lib/wallet/payments.dart).
///
/// A card is the whole of a message or it is no card: words with one of these lines somewhere in them are words.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chains.dart';

/// The longest note that goes with a payment, as souls' is.
const walletNoteMost = 80;

final _marker = RegExp(r'\n(?:Wallet payment|Wallet address|Wallet ask): [^\n]*\s*$');

/// [text] as a list's preview shows it: one of these cards without its last line, which is for the app and not for
/// reading. Any other words come back as they are.
String walletPreview(String text) {
  if (!text.startsWith('I sent you ') && !text.startsWith('My wallet address is ') && !text.startsWith(WalletAsk.line)) return text;
  return text.replaceFirst(_marker, '');
}

/// Whether [body] may be one of these cards, by how it starts: asked before any of them is parsed.
bool walletCardLike(String body) {
  final t = body.trimLeft();
  return t.startsWith('I sent you ') || t.startsWith('My wallet address is ') || t.startsWith(WalletAsk.line);
}

Map? _json(String line, String mark) {
  if (!line.startsWith(mark)) return null;
  try {
    final j = jsonDecode(line.substring(mark.length));
    return j is Map ? j : null;
  } catch (_) {
    return null;
  }
}

/// Asking a friend for their wallet address.
@immutable
class WalletAsk {
  const WalletAsk();

  static const line = 'What\'s your wallet address? I\'d like to send you some coins.';
  static const _mark = 'Wallet ask: 1';

  String get words => '$line\n$_mark';

  static WalletAsk? of(String body) => body.trim() == '$line\n$_mark' ? const WalletAsk() : null;
}

/// A wallet address someone shared, and the chains it is theirs on.
@immutable
class WalletAddress {
  const WalletAddress({required this.address, required this.chains});

  /// The address, checksummed.
  final String address;

  /// The chains it is theirs on, by number, in the order [WalletChain.all] has them: at least one. An address made by
  /// a contract can be someone's on one chain and nobody's on another, so coins are only ever sent to an address on a
  /// chain its owner named.
  final List<int> chains;

  static const _mark = 'Wallet address: ';

  String get words => 'My wallet address is $address.\n$_mark${jsonEncode({'a': address, 'c': chains})}';

  /// The chains as words: "Ethereum and Monad".
  String get chainWords => [for (final c in chains) WalletChain.of(c)!.name].join(' and ');

  /// What it receives, network by network: "ETH and USDC on Ethereum · MON and USDC on Monad".
  String get receiveWords => [
        for (final c in chains)
          '${[for (final a in WalletAsset.on(WalletChain.of(c)!)) a.symbol].join(' and ')} on ${WalletChain.of(c)!.name}',
      ].join(' · ');

  bool goodOn(WalletChain chain) => chains.contains(chain.id);

  static WalletAddress? of(String body) {
    final lines = body.trim().split('\n');
    if (lines.length != 2) return null;
    final j = _json(lines[1], _mark);
    final a = j?['a'], c = j?['c'];
    if (j == null || j.length != 2 || a is! String || c is! List || c.isEmpty || c.length > WalletChain.all.length) return null;
    final address = EthAddress.tidy(a);
    if (address == null || address != a || EthAddress.same(address, EthAddress.zero)) return null;
    final chains = <int>[];
    for (final chain in WalletChain.all) {
      if (c.contains(chain.id)) chains.add(chain.id);
    }
    // Every chain it names is one this build knows, each once: a card that names another is read by a build that
    // knows it.
    if (chains.length != c.length || lines[0] != 'My wallet address is $address.') return null;
    return WalletAddress(address: address, chains: chains);
  }

  @override
  bool operator ==(Object other) => other is WalletAddress && other.address == address && listEquals(other.chains, chains);
  @override
  int get hashCode => Object.hash(address, Object.hashAll(chains));
}

/// Coins sent to a friend: what ([asset]: a chain's own coin, or USDC on it), how many, to which address, the
/// transfer's hash, and a note ('' for none).
@immutable
class WalletPayment {
  WalletPayment({required this.chain, required this.value, required this.to, required this.tx, this.note = '', WalletAsset? asset})
      : asset = asset ?? WalletAsset.nativeOf(chain),
        assert(asset == null || asset.chain == chain);
  final WalletChain chain;

  /// What was sent; the chain's own coin unless it says otherwise.
  final WalletAsset asset;

  /// How many, in the smallest unit: more than none.
  final BigInt value;

  /// The address they went to, checksummed.
  final String to;

  /// The transfer's hash: "0x" and 64 hex digits, in lower case.
  final String tx;
  final String note;

  static const _mark = 'Wallet payment: ';
  static final _first = RegExp(r'^I sent you ([0-9]+(?:\.[0-9]+)?) ([A-Z]{2,6}) on ([A-Za-z]{2,20})\.$');
  static final _digits = RegExp(r'^[1-9][0-9]{0,40}$');

  /// A note as it is sent: one line, its ends trimmed, [walletNoteMost] characters at most.
  static String tidyNote(String note) {
    final one = note.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length > walletNoteMost ? one.substring(0, walletNoteMost).trim() : one;
  }

  /// "0.05 ETH", "25 USDC".
  String get amount => '${coinsWords(value, places: asset.places)} ${asset.symbol}';

  /// "0.05 ETH on Ethereum", "25 USDC on Monad": the amount with its network, as it is shown everywhere.
  String get label => asset.amount(value);

  String get words => 'I sent you $label.\n${note.isEmpty ? '' : '${tidyNote(note)}\n'}$_mark${jsonEncode({'c': chain.id, if (!asset.native) 't': asset.contract, 'to': to, 'tx': tx, 'v': '$value'})}';

  /// What this card claims, as one line: two cards that say the same of the same transfer are one claim.
  String get claim => '${chain.id}:${asset.native ? '' : asset.contract!.toLowerCase()}:$tx:${to.toLowerCase()}:$value';

  static WalletPayment? of(String body) {
    final lines = body.trim().split('\n');
    if (lines.length != 2 && lines.length != 3) return null;
    final j = _json(lines.last, _mark);
    final c = j?['c'], t = j?['t'], to = j?['to'], tx = j?['tx'], v = j?['v'];
    if (j == null || j.length != (j.containsKey('t') ? 5 : 4) || c is! int || to is! String || tx is! String || v is! String || !_digits.hasMatch(v)) return null;
    final chain = WalletChain.of(c);
    final address = EthAddress.tidy(to);
    if (chain == null || address == null || address != to || EthAddress.hash(tx) != tx) return null;
    // A token is one this build sends on that chain, named by its contract exactly as the app names it.
    final asset = t == null ? WalletAsset.nativeOf(chain) : (t is String ? WalletAsset.token(c, t) : null);
    if (asset == null || (t != null && t != asset.contract)) return null;
    final value = BigInt.parse(v);
    // The line a person reads must say what the line for the app says: the same coins on the same chain.
    final m = _first.firstMatch(lines.first);
    if (m == null || m.group(2) != asset.symbol || m.group(3) != chain.name || parseCoins(m.group(1)!, places: asset.places) != value) return null;
    final note = lines.length == 3 ? lines[1] : '';
    if (note.length > walletNoteMost || note != tidyNote(note) || (lines.length == 3 && note.isEmpty)) return null;
    return WalletPayment(chain: chain, value: value, to: address, tx: tx, note: note, asset: asset);
  }
}
