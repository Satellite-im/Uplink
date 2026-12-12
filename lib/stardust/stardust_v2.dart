/// Stardust with the chain as the only ledger (Stardust v2; Matt, 2026-12-09: "yes make it the only ledger", "migrate
/// the gifted stardust to on chain", gas "Relay pays", "Stardust off iPhone"). The relay's side is its `/stardust`
/// routes; the contracts are contracts/stardust/src/StardustV2.sol.
///
/// - **Linking.** The built-in Uplink wallet (lib/wallet/own_wallet.dart) links itself to the account, one
///   personal-sign and no prompt, on any device with the recovery words, once the relay says v2 is on and no wallet is
///   linked ([autoLink]). The account's Stardust kept by the relay moves to it then. Where another wallet is linked,
///   nothing can be spent from here until this one is linked instead ([link], one press).
/// - **Spending and sending.** The shop, VPN data and Stardust sent to a friend: the relay is asked
///   (`POST /stardust/spend`), its typed data checked (lib/stardust/stardust_typed.dart: this wallet's, the token and
///   chain this build knows, the amount the person was shown, the thing asked for, and for a send the wallet the friend
///   signed as theirs), the EIP-712 digest signed with the built-in wallet's key,
///   handed back (`POST /stardust/sign`), and followed until the chain has made it final: the websocket's
///   `stardust-spent`, or `POST /stardust/spent` asked now and then. No fee sheet: the relay pays the network's fee, and
///   what the person approved is what is spent.
/// - **Old relays.** Where the relay says nothing of v2 (no `chain` in the souls message), the old routes are used as
///   before (the websocket's `shop-buy`, `/souls/send`, `/vpn/buy`); where one of those says `chain`, this is.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/words.dart';
import '../me/chain_stardust.dart';
import '../me/me.dart';
import '../wallet/chains.dart' show OwnChain;
import '../wallet/own_wallet.dart';
import '../wallet/wallet.dart';
import 'stardust_bridge_api.dart';
import 'stardust_chain.dart';
import 'stardust_typed.dart';

/// Why a spend or a send didn't go, in words for the person; [code] is the relay's name for it, or the app's own.
class StardustSpendError implements Exception {
  const StardustSpendError(this.code, this.message);
  final String code;
  final String message;

  static StardustSpendError of(String code) => StardustSpendError(code, stardustSpendWords(code));

  @override
  String toString() => message;
}

/// The words for each refusal of a spend or a send: the relay's codes (`/stardust/spend`, `/stardust/sign`) and the
/// app's own.
String stardustSpendWords(String code) => switch (code) {
  'no_wallet' => 'Link your Uplink wallet first. It links itself on a device that has your recovery words.'.t,
  'friend_wallet' => 'The relay named a different wallet from the one your friend\'s app says is theirs. Nothing was sent.'.t,
  'other_wallet' => 'Another wallet is linked to your account, so Stardust can\'t be spent from here. Link this one instead.'.t,
  'no_own_wallet' => 'This device has no Uplink wallet to sign with. Spend from a device that has your recovery words.'.t,
  'not_enough' => 'You don\'t have enough Stardust for that yet.'.t,
  'item' => 'That isn\'t sold in the shop.'.t,
  'needs' => 'Level it up one level at a time.'.t,
  'pack' => 'Pick one of the sizes on offer.'.t,
  'buy_cap' => 'That\'s more VPN data than a wallet can buy in 30 days.'.t,
  'amount' => 'Send a whole number of Stardust, within the limits.'.t,
  'yourself' => 'You can\'t send Stardust to yourself.'.t,
  'no_receiver' => 'They can\'t be sent Stardust yet.'.t,
  'daily_limit' => 'That\'s all the Stardust you can send today.'.t,
  'id_used' => 'That was asked for already. Nothing more was spent.'.t,
  'paused' => 'Stardust is paused while something is checked. Your Stardust is safe; try again later.'.t,
  'off' || 'chain_only' => 'Stardust can\'t be spent this way on this relay yet.'.t,
  'stale' => 'Another spend went first. Try again.'.t,
  'expired' => 'That took too long. Try again.'.t,
  'failed' => 'It didn\'t go through on the chain. Nothing was spent.'.t,
  'moving' => 'Stardust is moving to the chain. Try again in a moment.'.t,
  'bad_ask' => 'The relay asked for a signature that wasn\'t for what you chose. Nothing was signed.'.t,
  _ => StardustMoveError.wordsFor(code),
};

/// A spend or a send as it ended here: "done" (final on the chain), or "sent" (handed to the chain and not yet heard of
/// as final: it shows once it is). [owned]: the piece was theirs already, and nothing was spent.
class StardustSpent {
  const StardustSpent({required this.state, this.tx, this.ask, this.owned = false});
  final String state;
  final String? tx, ask;
  final bool owned;
  bool get done => state == 'done';
}

class StardustV2 extends ChangeNotifier {
  StardustV2({Me? me, Wallet? wallet, StardustBridgeApi Function()? api, DateTime Function()? now, Future<void> Function(Duration)? wait, this.every = const Duration(seconds: 2), this.tries = 30})
    : _me = me,
      _walletGiven = wallet,
      _apiMake = api ?? StardustBridgeApi.live,
      _now = now ?? DateTime.now,
      _wait = wait ?? Future<void>.delayed;

  static StardustV2 instance = StardustV2();

  final Me? _me;
  final Wallet? _walletGiven;
  final StardustBridgeApi Function() _apiMake;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  /// How often a spend is asked after, and how many times, before it is left to show once final.
  final Duration every;
  final int tries;

  Me get me => _me ?? Me.instance;
  Wallet get wallet => _walletGiven ?? Wallet.instance;

  StardustBridgeApi? _apiHad;
  String? _apiFor;

  /// The relay asked, made again when the account's id changes.
  StardustBridgeApi get api {
    final a = _apiHad;
    if (a != null && (_walletGiven != null || a.me == _apiFor)) return a;
    final made = _apiMake();
    _apiFor = made.me;
    return _apiHad = made;
  }

  /// What the relay says of Stardust on chain; null where v2 is off there.
  ChainStardust? get chain => me.chain;

  /// Whether the chain is the only ledger at this account's relay.
  bool get on => chain != null;

  OwnWallet? get own => wallet.own;

  /// Whether this device's Uplink wallet is the one linked: spends can be signed here.
  bool get linkedHere => chain?.linkedTo(own?.address) ?? false;

  /// Whether another wallet is linked than this device's Uplink wallet, which could be linked instead.
  bool get otherLinked => chain?.wallet != null && own != null && !linkedHere;

  StardustV2Info? _info;

  /// The chain with v2's contracts, for its explorer's pages: v1's where the relay hasn't named them yet.
  StardustChain get onChain => on ? stardustChainWith(token: chain!.token, bridge: _info?.bridge) : StardustChain.monadTestnet;

  bool _linking = false;
  bool get linking => _linking;
  String? _triedFor;
  DateTime? _triedAt;
  StreamSubscription<Map<String, dynamic>>? _heardSub;

  /// Starts following the account: links the Uplink wallet itself when it's due, and hears spends end.
  void watch() {
    if (_heardSub != null) return;
    _heardSub = me.stardustSpent.stream.listen(_heard);
    me.addListener(_changed);
    wallet.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    unawaited(_heardSub?.cancel());
    _heardSub = null;
    me.removeListener(_changed);
    wallet.removeListener(_changed);
    super.dispose();
  }

  /// Told this account's wallet each time it is seen linked here, this device holding its key: friends are told it is
  /// theirs (lib/main.dart; Buddies.sayWallet).
  void Function(int chain, String address)? onLinkedHere;

  void _changed() {
    notifyListeners();
    if (linkedHere) onLinkedHere?.call(chain!.chain, own!.address);
    unawaited(autoLink());
  }

  /// Links the Uplink wallet with no prompt, where v2 is on, the account has no wallet linked, and this device has the
  /// recovery words: true where it did. Tried once in ten minutes for each wallet.
  Future<bool> autoLink() async {
    final c = chain;
    if (c == null || c.wallet != null || _linking) return false;
    final now = _now();
    try {
      await wallet.load();
    } catch (_) {}
    final address = own?.address;
    if (address == null || chain?.wallet != null) return false;
    if (_triedFor == address && _triedAt != null && now.difference(_triedAt!) < const Duration(minutes: 10)) return false;
    _triedFor = address;
    _triedAt = now;
    try {
      // GET /stardust's `v2`: what says the relay takes a wallet linked for the chain to hold Stardust.
      if ((_info = await api.v2()) == null) return false;
      await link();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Links this device's Uplink wallet to the account (in place of another, where one is linked): what was moved to
  /// it. Throws a [StardustSpendError] where it couldn't.
  Future<int> link() async {
    final o = own;
    if (o == null) throw StardustSpendError.of('no_own_wallet');
    if (_linking) return 0;
    _linking = true;
    notifyListeners();
    try {
      final r = await api.linkWith(o.address, o.signText);
      // The relay says the account's Stardust afresh (the wallet, what moved): asked for at once.
      me.askSouls();
      return r.moved;
    } on StardustMoveError catch (e) {
      throw StardustSpendError(e.code, e.code == 'bad_wallet' || e.code == 'unreachable' ? e.message : stardustSpendWords(e.code));
    } finally {
      _linking = false;
      notifyListeners();
    }
  }

  /// Buys [item] (`<kind>:<id>`, the shop's) for [price], the price shown.
  Future<StardustSpent> buy(String item, int price) => spend({'kind': 'shop', 'item': item}, n: price);

  /// Buys [gb] more VPN data for [price], under [id] (32 hex), the name the relay buys it once by.
  Future<StardustSpent> buyVpn(int gb, int price, String id) => spend({'kind': 'vpn', 'gb': gb, 'id': id}, n: price);

  /// Sends [n] to [to] (an Uplink id), under [id] (32 hex); [wallet] the one they signed as theirs, where they did: a
  /// relay that names another is refused.
  Future<StardustSpent> send(String to, int n, String id, {String? wallet}) => spend({'kind': 'send', 'to': to, 'n': n, 'id': id}, n: n, to: wallet);

  /// Asks the relay for [what], checks what it asks to be signed against [n], [what] (and [to] for a send), signs it and
  /// follows it to the chain. Throws a [StardustSpendError] where it didn't go.
  Future<StardustSpent> spend(Map<String, Object?> what, {required int n, String? to}) async {
    if (!linkedHere) {
      if (own == null) throw StardustSpendError.of('no_own_wallet');
      if (otherLinked) throw StardustSpendError.of('other_wallet');
      if (!await autoLink() && !linkedHere) throw StardustSpendError.of('no_wallet');
    }
    final o = own!;
    StardustV2Info? info;
    try {
      info = _info ??= await api.v2();
    } on StardustMoveError catch (e) {
      throw StardustSpendError.of(e.code);
    }
    if (info == null) throw StardustSpendError.of('off');
    // The token and chain this build knows, which the relay's GET /stardust and its souls message must name too (the
    // contracts' audit, 2026-12-11, L7).
    final c = chain;
    if (info.chain != StardustChain.monadTestnet.id || (c != null && (c.chain != info.chain || !_sameAddress(c.token, info.token))) || !_sameAddress(info.token, OwnChain.stardustToken!)) throw StardustSpendError.of('bad_ask');
    for (var round = 0; ; round++) {
      final StardustAsk ask;
      try {
        ask = await api.spend(what);
      } on StardustMoveError catch (e) {
        // Already theirs: nothing spent, and it shows as theirs.
        if (e.code == 'owned') {
          me.askSouls();
          return const StardustSpent(state: 'done', owned: true);
        }
        throw StardustSpendError.of(e.code);
      }
      final send = what['kind'] == 'send';
      final name = what['kind'] == 'shop' ? 'shop:${what['item']}' : '${what['kind']}:${what['id']}';
      final wrong = ask.n != n ? 'amount' : ask.typed.problemFor(wallet: o.address, chain: info.chain, token: info.token, n: n, what: name, send: send, to: to, now: _now());
      if (wrong != null) throw StardustSpendError.of(wrong == 'to' ? 'friend_wallet' : 'bad_ask');
      final String sig;
      try {
        sig = o.signDigestHex(ask.typed.digest);
      } on WalletError catch (e) {
        throw StardustSpendError('no_own_wallet', e.message);
      }
      try {
        final r = await api.sign(ask.ask, sig);
        notifyListeners();
        return await _follow(ask.ask, r.tx);
      } on StardustMoveError catch (e) {
        // Another spend took the nonce first: asked again once, with the next.
        if (e.code == 'stale' && round == 0) continue;
        throw StardustSpendError.of(e.code);
      }
    }
  }

  static bool _sameAddress(String a, String b) => a.toLowerCase() == b.toLowerCase();

  /// What the websocket said of each spend lately, by its ask.
  final Map<String, Map<String, dynamic>> _said = {};
  final Map<String, Completer<Map<String, dynamic>>> _waiting = {};

  void _heard(Map<String, dynamic> m) {
    final ask = m['ask'];
    if (ask is! String) return;
    _said[ask] = m;
    if (_said.length > 32) _said.remove(_said.keys.first);
    final w = _waiting.remove(ask);
    if (w != null && !w.isCompleted) w.complete(m);
  }

  /// Follows [ask] until it is final or failed: the websocket's word, or the relay asked every [every].
  Future<StardustSpent> _follow(String ask, String? tx) async {
    for (var i = 0; i < tries; i++) {
      var m = _said.remove(ask);
      if (m == null) {
        final heard = _waiting[ask] ??= Completer<Map<String, dynamic>>();
        m = await Future.any<Map<String, dynamic>?>([heard.future, _wait(every).then((_) => null)]);
      }
      String state;
      if (m != null) {
        state = m['state'] is String ? m['state'] as String : 'sent';
        if (m['tx'] is String) tx = m['tx'] as String;
      } else {
        try {
          final r = await api.spent(ask);
          state = r.state;
          tx = r.tx ?? tx;
        } catch (_) {
          continue;
        }
      }
      if (state == 'done') {
        _waiting.remove(ask);
        me.askSouls();
        notifyListeners();
        return StardustSpent(state: 'done', tx: tx, ask: ask);
      }
      if (state == 'failed') {
        _waiting.remove(ask);
        me.askSouls();
        throw StardustSpendError.of('failed');
      }
    }
    _waiting.remove(ask);
    return StardustSpent(state: 'sent', tx: tx, ask: ask);
  }

  /// For a test: a spend heard of on the websocket.
  @visibleForTesting
  void hear(Map<String, dynamic> m) => _heard(m);
}

/// Buys [item] with Stardust for [price]: by signature where the chain is the only ledger ([StardustV2]), else the
/// relay's own way (Me.buy). Throws a [MeError] or a [StardustSpendError] saying why where it didn't go.
Future<StardustSpent> buyWithStardust(String item, int price, {StardustV2? v2}) async {
  final s = v2 ?? StardustV2.instance;
  if (s.on) return s.buy(item, price);
  try {
    await s.me.buy(item);
    return const StardustSpent(state: 'done');
  } on MeError catch (e) {
    // The relay went over to v2 before its souls message said so: asked for it, and tried again once it comes.
    if (e.code == 'chain') {
      s.me.askSouls();
      throw StardustSpendError.of('moving');
    }
    rethrow;
  }
}
