/// Whether a payment card is true, and whose address is whose (lib/wallet/pay_card.dart is how they are written).
///
/// **[Payments]: a card against the chain.** Anyone can write "I sent you 0.05 ETH", so a card says coins were sent
/// only once the chain shows it: the transfer of that hash exists, it carried those coins straight to that address,
/// it went through, and enough blocks stand on it ([WalletChain.deep]). Until then a card says where it stands:
///
/// - [PaymentState.confirmed]: all of the above. Kept with the app's choices, so a card is looked up once a device.
/// - [PaymentState.pending]: the chain has the transfer, or may yet: not in a block, or not deep enough.
/// - [PaymentState.failed]: it is in a block and did not go through. No coins moved.
/// - [PaymentState.unmatched]: the chain has a transfer of that hash, and it does not show those coins going to that
///   address. That is what a false card looks like. A smart account's coins move inside the transfer's calls
///   (MetaMask's on Monad, Matt's first real sends, 2026-11-29), so where the transfer itself doesn't carry them the
///   chain's call tracer is asked; a chain whose servers offer none can't tell, and the card says it isn't confirmed
///   and offers the transfer's page.
/// - [PaymentState.missing]: asked several times over ten minutes and the chain has no such transfer.
/// - [PaymentState.unknown]: not asked yet, or the chain couldn't be reached.
///
/// **[WalletBook]: addresses.** A friend's address is the one in the newest address card they sent, by their Uplink
/// id; this account's own are the ones it has shared. Kept with the app's choices on this device.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import 'chains.dart';
import 'pay_card.dart';
import 'rpc.dart';

enum PaymentState { confirmed, pending, failed, unmatched, missing, unknown }

class Payments extends ChangeNotifier {
  Payments({AppState? app, DateTime Function()? now, ChainRpc Function(WalletChain chain)? rpc})
      : _app = app,
        _now = now ?? DateTime.now,
        _rpc = rpc ?? ChainRpc.of;

  static Payments instance = Payments();

  AppState? _app;
  final DateTime Function() _now;
  final ChainRpc Function(WalletChain chain) _rpc;

  /// Where what is confirmed is kept ('wallet_paid'): given by the first card drawn.
  void attach(AppState app) {
    if (identical(_app, app)) return;
    _app = app;
    _kept = null;
  }

  static const mostKept = 400;

  /// How long a transfer the chain doesn't have is still thought to be on its way, from the first time it was asked
  /// about here.
  static const giveUp = Duration(minutes: 10);

  // The claims found true, oldest first: kept. What is settled the other way, and what was last found, are kept until
  // the app closes: a card is asked about again the next time the app is opened.
  List<String>? _kept;
  final Map<String, PaymentState> _found = {};
  final Map<String, DateTime> _firstAsked = {};
  final Map<String, DateTime> _lastAsked = {};
  final Set<String> _asking = {};

  List<String> get _all {
    final have = _kept;
    if (have != null) return have;
    final read = <String>[];
    try {
      final j = jsonDecode(_app?.choice('wallet_paid', '[]') ?? '[]');
      if (j is List) read.addAll(j.whereType<String>());
    } catch (_) {}
    return _kept = read;
  }

  /// Where [card] stands, as last found.
  PaymentState stateOf(WalletPayment card) => _all.contains(card.claim) ? PaymentState.confirmed : (_found[card.claim] ?? PaymentState.unknown);

  /// Whether anything more can be learned of [card]: not once it is confirmed, failed or unmatched.
  bool settled(WalletPayment card) => const {PaymentState.confirmed, PaymentState.failed, PaymentState.unmatched}.contains(stateOf(card));

  /// How long to leave [card] before asking the chain again, by how long it has been asked about: every few seconds
  /// at first, when a transfer is on its way, then every half minute, then now and then.
  Duration againAfter(WalletPayment card) {
    final first = _firstAsked[card.claim];
    if (first == null) return Duration.zero;
    final since = _now().difference(first);
    if (since < const Duration(minutes: 1)) return const Duration(seconds: 4);
    return since < giveUp ? const Duration(seconds: 30) : const Duration(minutes: 5);
  }

  void _set(WalletPayment card, PaymentState state) {
    if (state == PaymentState.confirmed) {
      final all = _all;
      if (!all.contains(card.claim)) {
        all.add(card.claim);
        while (all.length > mostKept) {
          all.removeAt(0);
        }
        _app?.keep('wallet_paid', jsonEncode(all));
      }
      _found.remove(card.claim);
      notifyListeners();
      return;
    }
    if (_found[card.claim] == state) return;
    _found[card.claim] = state;
    notifyListeners();
  }

  /// Asks the chain about [card], where there is more to learn and it was not asked just now: where it stands after.
  /// Never throws: a chain that can't be reached leaves the card as it was.
  Future<PaymentState> check(WalletPayment card) async {
    final claim = card.claim;
    if (settled(card) || _asking.contains(claim)) return stateOf(card);
    final last = _lastAsked[claim];
    if (last != null && _now().difference(last) < againAfter(card)) return stateOf(card);
    _asking.add(claim);
    _firstAsked.putIfAbsent(claim, _now);
    _lastAsked[claim] = _now();
    try {
      final rpc = _rpc(card.chain);
      if (card.chain.isSolana) {
        _set(card, await _checkSolana(rpc, card, claim));
        return stateOf(card);
      }
      final tx = await rpc.transaction(card.tx);
      if (tx == null) {
        _set(card, _now().difference(_firstAsked[claim]!) >= giveUp ? PaymentState.missing : PaymentState.pending);
        return stateOf(card);
      }
      final to = tx.to;
      final plain = to != null && EthAddress.same(to, card.to) && tx.value == card.value;
      final receipt = await rpc.receipt(card.tx);
      if (receipt == null) {
        _set(card, PaymentState.pending);
        return stateOf(card);
      }
      if (!receipt.ok) {
        _set(card, PaymentState.failed);
        return stateOf(card);
      }
      // A coin sent from a smart account moves inside the transfer's calls, not in the transfer itself: read from the
      // chain's call tracer. A chain that offers none leaves such a card unmatched, as before.
      if (card.asset.native && !plain && !await _movedInside(rpc, card)) {
        _set(card, PaymentState.unmatched);
        return stateOf(card);
      }
      // A token's coins move in its contract, and the contract says so in an event: that exact token, to that
      // address, that many. Read from the receipt, so it holds whoever made the call (a contract wallet's too).
      if (!card.asset.native && !_tokenMoved(receipt, card)) {
        _set(card, PaymentState.unmatched);
        return stateOf(card);
      }
      _set(card, await rpc.head() >= receipt.block + card.chain.deep ? PaymentState.confirmed : PaymentState.pending);
    } on RpcError {
      // Not asked: it stays as it was, and is asked again later.
    } catch (_) {
      // An answer that made no sense is no answer.
    } finally {
      _asking.remove(claim);
    }
    return stateOf(card);
  }
}

extension on Payments {
  /// Where a Solana card stands: the transfer went through and left exactly the card's coins with the card's address
  /// (SOL at the address; USDC with its owner, in any token account of theirs), and is finalized.
  Future<PaymentState> _checkSolana(ChainRpc rpc, WalletPayment card, String claim) async {
    final moves = await rpc.solMoves(card.tx);
    if (moves == null) return _now().difference(_firstAsked[claim]!) >= Payments.giveUp ? PaymentState.missing : PaymentState.pending;
    if (!moves.ok) return PaymentState.failed;
    final got = card.asset.native ? moves.sol[card.to] : moves.tokens['${card.to}:${card.asset.contract}'];
    if (got != card.value) return PaymentState.unmatched;
    return await rpc.solFinal(card.tx) ? PaymentState.confirmed : PaymentState.pending;
  }
}

/// Whether one of the calls inside [card]'s transfer carried exactly [card]'s coins to [card]'s address. False where
/// the chain can't say.
Future<bool> _movedInside(ChainRpc rpc, WalletPayment card) async {
  try {
    return (await rpc.innerMoves(card.tx)).any((m) => EthAddress.same(m.to, card.to) && m.value == card.value);
  } on RpcError {
    return false;
  }
}

/// Whether [receipt] holds [card]'s token's own `Transfer` event to [card]'s address for [card]'s value.
bool _tokenMoved(ChainReceipt receipt, WalletPayment card) {
  final contract = card.asset.contract!.toLowerCase(), to = addressWord(card.to);
  for (final l in receipt.logs) {
    if (l.address != contract || l.topics.length != 3 || l.topics[0] != erc20TransferTopic || l.topics[2] != to) continue;
    if (quantityOf(l.data) == card.value) return true;
  }
  return false;
}

/// A friend's address as last shared: the address card, and when its message was written (ms since 1970).
typedef BookEntry = ({WalletAddress card, int at});

class WalletBook extends ChangeNotifier {
  WalletBook({AppState? app}) : _app = app;

  static WalletBook instance = WalletBook();

  AppState? _app;

  /// Where the book is kept ('wallet_book', 'wallet_mine'): given by the first card drawn or the first page opened.
  void attach(AppState app) {
    if (identical(_app, app)) return;
    _app = app;
    _friends = null;
    _mine = null;
  }

  static const mostFriends = 500, mostMine = 40;

  Map<String, BookEntry>? _friends;
  List<String>? _mine;

  Map<String, BookEntry> get _book {
    final have = _friends;
    if (have != null) return have;
    final read = <String, BookEntry>{};
    try {
      final j = jsonDecode(_app?.choice('wallet_book', '{}') ?? '{}');
      if (j is Map) {
        j.forEach((id, v) {
          if (id is! String || v is! Map) return;
          final a = v['a'], c = v['c'], at = v['at'], sol = v['s'];
          if (a is! String || c is! List || at is! int) return;
          final card = WalletAddress.of(WalletAddress(address: a, solana: sol is String ? sol : '', chains: [for (final x in c) if (x is int) x]).words);
          if (card != null) read[id] = (card: card, at: at);
        });
      }
    } catch (_) {}
    return _friends = read;
  }

  List<String> get _own {
    final have = _mine;
    if (have != null) return have;
    final read = <String>[];
    try {
      final j = jsonDecode(_app?.choice('wallet_mine', '[]') ?? '[]');
      if (j is List) read.addAll(j.whereType<String>());
    } catch (_) {}
    return _mine = read;
  }

  /// The address the friend [id] (their Uplink id) last shared; null where they have shared none here.
  BookEntry? of(String id) => _book[id];

  /// The friend [id] shared [card] in a message written at [at]: kept where it is newer than what is held for them.
  void learn(String id, WalletAddress card, int at) {
    if (id.isEmpty) return;
    final book = _book;
    final had = book[id];
    if (had != null && (had.at > at || (had.at == at && had.card == card))) return;
    book.remove(id);
    book[id] = (card: card, at: at);
    while (book.length > mostFriends) {
      book.remove(book.keys.first);
    }
    _app?.keep('wallet_book', jsonEncode({for (final e in book.entries) e.key: {'a': e.value.card.address, 'c': e.value.card.chains, if (e.value.card.solana.isNotEmpty) 's': e.value.card.solana, 'at': e.value.at}}));
    notifyListeners();
  }

  /// This account shared [address] as its own: kept, so a payment to it is known to be to this account.
  void shared(String address) {
    final own = _own;
    if (own.any((a) => sameAddress(a, address))) return;
    own.add(address);
    while (own.length > mostMine) {
      own.removeAt(0);
    }
    _app?.keep('wallet_mine', jsonEncode(own));
    notifyListeners();
  }

  /// Whether [address] is one this account shared from this device, or was seen sharing in a conversation here.
  bool isMine(String address) => _own.any((a) => sameAddress(a, address));
}
