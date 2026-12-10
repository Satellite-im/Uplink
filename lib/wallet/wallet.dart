/// The wallet the Wallet plugin connects to (Matt, 2026-11-28: "a plugin to enable a crypto wallet in app through
/// wallet connect or metamask or something with the ability to send crypto between friends within the app"; "Support
/// Monad and Ethereum sends").
///
/// **Two kinds of wallet.** One the person already has (MetaMask, Rainbow, Trust and the rest), connected over
/// WalletConnect (lib/wallet/wc/): a transfer is asked of it, it shows it and signs it once the person approves it
/// there, and Uplink holds none of its keys. And the built-in wallet, made from the account's recovery words, on Monad
/// alone (lib/wallet/own_wallet.dart; Matt, 2026-12-08: "we need a way to generate a wallet from our account so we
/// don't have to use an external account"): its key is made on the device from the words it keeps and never leaves it,
/// and a transfer goes only once the person approves the app's own sheet. The built-in wallet is used where the
/// account has one and no wallet is connected; a connected wallet takes over, and the person can switch back
/// ([useOwn]). Callers (the VPN, a chat's payments) ask this class either way: [addressOn], [signMessage], [balance],
/// [send].
///
/// **What is kept, and where.** One connection a device: the session's topic and key, the wallet's name and the
/// accounts it shared, kept where the install keeps its keys ([WalletVault]: Android's vault, the Keychain), never in
/// the preferences and never synced to the account's other devices, each of which connects a wallet of its own. With
/// it, the key this install signs in to WalletConnect's relay with, and the transfers asked for that have not been
/// answered ([PendingSend]), so an approval given while the app was away still puts its card in the chat.
///
/// **Who is talked to.** WalletConnect's relay, while a wallet is being connected or asked ([WcRelay]); and the chains'
/// public servers, to read them (lib/wallet/rpc.dart). Neither is reached until the plugin is added and used.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../friends/friends.dart';
import '../net/hub_link.dart';
import '../platform_info.dart';
import '../sms.dart';
import '../account/account.dart';
import 'chains.dart';
import 'own_wallet.dart';
import 'pay_card.dart';
import 'rpc.dart';
import 'solana.dart';
import 'wc/wc_client.dart';
import 'wc/wc_crypto.dart';
import 'wc/wc_relay.dart';
import '../site.dart';

/// Where the connection is kept on this device, as one line of JSON.
abstract interface class WalletVault {
  Future<String?> read();
  Future<void> write(String value);
}

class _DeviceVault implements WalletVault {
  const _DeviceVault();
  static const name = 'wallet';
  @override
  Future<String?> read() => Sms.instance.secretRead(name);
  @override
  Future<void> write(String value) => Sms.instance.secretKeep(name, value);
}

/// Why something the wallet was asked for didn't happen, in words for the person. [unsure]: it is not known whether
/// coins went (the wallet was asked and no answer was heard), so nothing must be sent again without looking first.
class WalletError implements Exception {
  const WalletError(this.message, {this.unsure = false, this.reconnect = false});
  final String message;
  final bool unsure;

  /// The connection can't do what was asked (a session from before signing was asked for, or a wallet that refused
  /// the method): connecting the wallet again is the way on.
  final bool reconnect;
  @override
  String toString() => message;
}

/// What a wallet signed ([Wallet.signMessage]): the chain and address it signed as, and the signature as that chain
/// writes one (Ethereum: 0x and 65 bytes in hex, r s v; Solana: 64 bytes in base58).
@immutable
class WalletSignature {
  const WalletSignature({required this.chain, required this.address, required this.signature});
  final WalletChain chain;
  final String address;
  final String signature;
}

/// A transfer the wallet was asked for and has not answered: enough to write its card when the answer comes.
class PendingSend {
  PendingSend({required this.id, required this.chain, required this.to, required this.value, required this.address, required this.at, this.note = '', WalletAsset? asset, this.request}) : asset = asset ?? WalletAsset.nativeOf(chain);

  /// The friend's request it pays, where it pays one.
  final String? request;

  /// The request's number.
  final int id;
  final WalletChain chain;

  /// What was asked for: the chain's own coin, or USDC on it.
  final WalletAsset asset;
  final String to;
  final BigInt value;

  /// The conversation the card goes into: the friend's address in the app ("@maya"); '' for none (Withdraw's).
  final String address;
  final String note;

  /// When it was asked, ms since 1970.
  final int at;

  Map<String, Object?> toJson() => {'i': id, 'c': chain.id, if (!asset.native) 'k': asset.id, 'r': ?request, 'to': to, 'v': '$value', 'a': address, 'n': note, 'at': at};

  static PendingSend? fromJson(Object? j) {
    if (j is! Map) return null;
    final i = j['i'], c = j['c'], to = j['to'], v = j['v'], a = j['a'], n = j['n'], at = j['at'];
    if (i is! int || c is! int || to is! String || v is! String || a is! String || at is! int) return null;
    final chain = WalletChain.of(c), address = chain?.tidyAddress(to), value = BigInt.tryParse(v);
    if (chain == null || address == null || value == null || value <= BigInt.zero) return null;
    final k = j['k'];
    final asset = k is String ? WalletAsset.ofId(k) : WalletAsset.nativeOf(chain);
    if (asset == null || asset.chain != chain) return null;
    final r = j['r'];
    return PendingSend(id: i, chain: chain, to: address, value: value, address: a, at: at, note: n is String ? n : '', asset: asset, request: r is String && WalletRequest.goodId(r) ? r : null);
  }
}

/// A wallet app that opens a pairing from a link of its own: where a phone has it, the pairing opens in it at a press.
class WalletApp {
  const WalletApp(this.name, this.universal);
  final String name;
  final String universal;

  /// The link that hands [uri] (a pairing's `wc:` address) to this wallet.
  String pairLink(String uri) => '$universal/wc?uri=${Uri.encodeComponent(uri)}';

  /// The wallets offered by name on a phone. Any other is paired with the QR code or the copied link.
  static const known = [WalletApp('MetaMask', 'https://metamask.app.link'), WalletApp('Trust Wallet', 'https://link.trustwallet.com'), WalletApp('Rainbow', 'https://rnbwapp.com')];

  /// Wallets named on the Wallet page as ones that connect (GMFB-129, tintin: "add option to connect to coinbase wallet,
  /// binance, kraken, ...?"; Matt: name them in the connect sheet): each pairs over WalletConnect, by the QR code or the
  /// copied link, as any other does. Exchange accounts are not wallets and cannot.
  static const worksWith = ['Coinbase Wallet', 'MetaMask', 'Phantom', 'Trust Wallet', 'Binance Wallet', 'Kraken Wallet', 'OKX Wallet', 'Rainbow', 'Ledger Live'];
}

class Wallet extends ChangeNotifier {
  Wallet({WcRelayConfig? config, WalletVault? vault, HubDial? dial, DateTime Function()? now, Future<bool> Function(String url)? open, ChainRpc Function(WalletChain chain)? rpc, Future<bool> Function(String address, String words)? write, bool? phone, Future<List<String>?> Function()? words})
      : config = config ?? defaultConfig(),
        _words = words,
        _vault = vault ?? const _DeviceVault(),
        _dial = dial,
        _now = now ?? DateTime.now,
        _open = open ?? ((url) => Sms.instance.openLink(url)),
        _rpc = rpc ?? ChainRpc.of,
        _write = write ?? ((address, words) => Friends.instance.sendText(address, words)),
        _phone = phone ?? (!PlatformInfo.isWeb && (PlatformInfo.isAndroid || PlatformInfo.isIOS));

  static Wallet instance = Wallet();

  /// The app's project at Reown (dashboard.reown.com), given to a build as it is made
  /// (`--dart-define=WALLETCONNECT_PROJECT_ID=…`, tool/telegram-defines.mjs). A build without one connects no wallet,
  /// and says so.
  static const projectId = String.fromEnvironment('WALLETCONNECT_PROJECT_ID');

  /// The app's own ids, for the allowlist a project at Reown may have.
  static const _appId = 'com.infamousvague.ghostmessaging';

  static WcRelayConfig defaultConfig() {
    if (PlatformInfo.isWeb) return const WcRelayConfig(projectId: '');
    final os = PlatformInfo.operatingSystem;
    return WcRelayConfig(
      projectId: projectId,
      userAgent: 'wc-2/uplink-dart-1.0.0/$os/$os',
      // The relay checks an Android package or an iPhone bundle against the project's allowlist, and refuses any
      // `origin` a project hasn't listed (403, "origin not allowed": tried 2026-11-28), so a computer says none.
      app: PlatformInfo.isAndroid ? const {'packageName': _appId} : (PlatformInfo.isIOS ? const {'bundleId': _appId} : const {}),
    );
  }

  /// What a wallet is shown of this app as it is asked to connect.
  static const metadata = <String, Object?>{
    'name': 'Uplink',
    'description': 'Private messages and calls. Sends coins to a friend from your own wallet.',
    'url': siteUrl,
    'icons': ['$siteUrl/icon.png'],
  };

  final WcRelayConfig config;
  final WalletVault _vault;
  final HubDial? _dial;
  final DateTime Function() _now;
  final Future<bool> Function(String url) _open;
  final ChainRpc Function(WalletChain chain) _rpc;
  final Future<bool> Function(String address, String words) _write;
  final bool _phone;

  /// Where the built-in wallet's words come from: a test's, or the account's ([Account.walletWords]).
  final Future<List<String>?> Function()? _words;

  WcRelay? _relay;
  WcClient? _client;
  Future<void>? _loading;
  bool _loaded = false;
  WcConnecting? _connecting;
  String? _problem;
  final Map<int, PendingSend> _pending = {};
  int? _asked;
  int _holders = 0;
  Timer? _again;
  Timer? _rest;
  int _tries = 0;

  /// Whether this build can connect a wallet at all: it was given a project id, and is not a page in a browser.
  bool get setUp => config.ready && !PlatformInfo.isWeb;

  /// Whether this device is a phone: a wallet is another app here, opened by a link, where a computer shows a code.
  bool get onPhone => _phone;

  bool get loaded => _loaded;

  /// The connection there is; null with none.
  WcSession? get session => _client?.session;

  /// The pairing's `wc:` address while a wallet is being connected: shown as a QR code and a link.
  String? get connectUri => _connecting?.uri;
  bool get connecting => _connecting != null;

  /// Why the last try at connecting came to nothing, until the next.
  String? get connectProblem => _problem;

  /// The request the wallet is being asked now; null with none.
  int? get asking => _asked;

  /// Reads what is kept, once: the relay's key (made the first time), the connection and what waits.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    Map? j;
    try {
      final kept = await _vault.read();
      final read = kept == null || kept.isEmpty ? null : jsonDecode(kept);
      if (read is Map) j = read;
    } catch (_) {}
    List<int>? seed;
    try {
      final s = j?['seed'];
      if (s is String && s.length == 64) seed = WcCrypto.unhex(s);
    } catch (_) {}
    final fresh = seed == null;
    seed ??= WcCrypto.randomBytes(32);
    final relay = _relay = WcRelay(config: config, seed: seed, dial: _dial, now: _now);
    relay.onLine = _line;
    final client = _client = WcClient(relay: relay, metadata: metadata, now: _now);
    final kept = WcSession.fromJson(j?['session']);
    if (kept != null && !kept.expiredAt(_now())) client.session = kept;
    final waits = j?['pending'];
    if (waits is List) {
      for (final w in waits) {
        final p = PendingSend.fromJson(w);
        // An approval comes within the five minutes a request is good for; one from longer ago will not come now.
        if (p != null && client.session != null && _now().millisecondsSinceEpoch - p.at < 15 * 60 * 1000) _pending[p.id] = p;
      }
    }
    _seed = seed;
    _preferOwn = j?['own'] == true;
    client.onSession = _sessionChanged;
    client.onLate = _late;
    await _loadOwn();
    if (_words == null) {
      try {
        _account = Account.instance..addListener(_accountChanged);
      } catch (_) {}
    }
    _loaded = true;
    if (fresh || _pending.length != (waits is List ? waits.length : 0)) await _save();
    notifyListeners();
    // Something was asked before the app closed: its answer may be waiting on the relay.
    if (_pending.isNotEmpty) unawaited(wake());
  }

  List<int> _seed = const [];

  Future<void> _save() async {
    try {
      await _vault.write(jsonEncode({'seed': WcCrypto.hex(_seed), 'session': ?session?.toJson(), if (_pending.isNotEmpty) 'pending': [for (final p in _pending.values) p.toJson()], if (_preferOwn) 'own': true}));
    } catch (_) {
      // A vault that can't be written keeps nothing: the wallet is connected until the app closes.
    }
  }

  void _sessionChanged(WcSession? s) {
    if (s == null) {
      _pending.clear();
      _asked = null;
    } else {
      // A wallet connected just now is the one wanted.
      _preferOwn = false;
    }
    unawaited(_save());
    notifyListeners();
  }

  /// A wallet's answer to a transfer nobody waits for any more: where it went through, its card is written into the
  /// conversation it was for, as it would have been.
  void _late(int id, Object? result, WcError? error) {
    final p = _pending.remove(id);
    if (p == null) return;
    unawaited(_save());
    final hash = error == null ? _txOf(p.chain, result) : null;
    // A transfer to an address pasted in (the wallet page's Withdraw) is for no conversation: no card to write.
    if (hash != null && p.address.isNotEmpty) unawaited(_write(p.address, WalletPayment(chain: p.chain, value: p.value, to: p.to, tx: hash, note: p.note, asset: p.asset, request: p.request).words).then<void>((_) {}, onError: (_) {}));
    notifyListeners();
  }

  // --- the built-in wallet ----------------------------------------------------------------------------------------------

  OwnWallet? _own;
  bool _preferOwn = false;
  Account? _account;
  String? _ownFor;

  /// The built-in wallet, where the account has one here; null in a browser, and with no account.
  OwnWallet? get own => _own;

  /// Whether the built-in wallet is the one in use: there is one, and no wallet is connected or the person chose it.
  bool get usingOwn => _own != null && (session == null || _preferOwn);

  /// Whether there is a wallet to use, built in or connected.
  bool get ready => session != null || _own != null;

  /// What the wallet in use is called: the connected wallet's own name, or "Uplink wallet".
  String get walletName => usingOwn ? 'Uplink wallet' : (session?.peer.name ?? 'your wallet');

  /// Chooses the built-in wallet over the connected one ([yes]), or the connected one back.
  Future<void> useOwn(bool yes) async {
    if (_preferOwn == yes) return;
    _preferOwn = yes;
    await _save();
    notifyListeners();
  }

  /// What can be sent and asked for on [chain] with the wallet in use: the built-in wallet's MON and Stardust alone.
  List<WalletAsset> assetsOn(WalletChain chain) => usingOwn ? [for (final a in WalletAsset.builtIn) if (a.chain == chain) a] : WalletAsset.on(chain);

  /// Makes the built-in wallet from the words again: as the wallet loads, and as the account changes.
  Future<void> refreshOwn() => _loadOwn();

  Future<void> _loadOwn() async {
    List<String>? words;
    try {
      words = await (_words ?? () => Account.instance.walletWords())();
    } catch (_) {}
    _ownFor = _words == null ? _accountAddress() : null;
    final made = words == null ? null : await OwnWallet.fromWords(words);
    if (made != null && made.address == _own?.address) {
      made.forget();
      return;
    }
    _own?.forget();
    _own = made;
    notifyListeners();
  }

  static String? _accountAddress() {
    try {
      return Account.instance.address;
    } catch (_) {
      return null;
    }
  }

  /// The account was signed in to, or out of: the built-in wallet follows it.
  void _accountChanged() {
    if (_accountAddress() != _ownFor) unawaited(_loadOwn());
  }

  // --- the line ---------------------------------------------------------------------------------------------------------

  /// A page that shows or uses the wallet is open: the line to the relay is kept up, and dialled again where it drops.
  void hold() {
    _holders++;
    _rest?.cancel();
    _rest = null;
  }

  /// That page closed. With none left and nothing asked, the line is let go of a little later.
  void release() {
    if (_holders > 0) _holders--;
    if (_holders > 0) return;
    _rest?.cancel();
    _rest = Timer(const Duration(seconds: 45), () {
      if (_holders == 0 && _connecting == null && _asked == null) {
        _again?.cancel();
        _relay?.hangUp();
      }
    });
  }

  void _line(bool up) {
    if (up) {
      _tries = 0;
      _again?.cancel();
      return;
    }
    _dialAgain();
  }

  /// Whether anything waits on the line: a page that shows the wallet, a pairing, or a request not yet answered.
  bool get _wanted => _holders > 0 || _asked != null || _connecting != null;

  /// The line dropped, or could not be dialled, while something waits on it: dialled again, a little later each time,
  /// for as long as something does.
  void _dialAgain() {
    _again?.cancel();
    if (!_wanted) return;
    const waits = [1, 2, 5, 10, 20, 30];
    _again = Timer(Duration(seconds: waits[_tries < waits.length ? _tries : waits.length - 1]), () => unawaited(wake()));
    _tries++;
  }

  /// Dials the relay and hears what the wallet said meanwhile: asked as a page opens and as the app comes back to the
  /// front, when a wallet may just have answered. True where the relay was reached (or there is nothing to hear).
  Future<bool> wake() async {
    await load();
    final client = _client;
    if (client == null || !setUp) return false;
    try {
      if (client.session != null) {
        await client.attend();
      } else if (_connecting != null) {
        await _relay!.connect();
        await _relay!.fetch();
      }
      return true;
    } catch (_) {
      _dialAgain();
      return false;
    }
  }

  // --- connecting -------------------------------------------------------------------------------------------------------

  /// Starts connecting a wallet: [connectUri] is there to show once this returns, and [session] once the person's
  /// wallet approves. Where it can't start, [connectProblem] says why.
  Future<void> startConnecting() async {
    await load();
    cancelConnecting();
    _problem = null;
    if (!setUp) {
      _problem = PlatformInfo.isWeb ? 'A wallet can\'t be connected from a browser yet. Use the app on a phone or a computer.' : WcRelayError.notSetUp.message;
      notifyListeners();
      return;
    }
    try {
      final c = await _client!.connect(chains: [for (final chain in WalletChain.all) chain.caip]);
      _connecting = c;
      notifyListeners();
      unawaited(c.session.then<void>((_) {
        if (!identical(_connecting, c)) return;
        _connecting = null;
        notifyListeners();
      }, onError: (Object e) {
        if (!identical(_connecting, c)) return;
        _connecting = null;
        _problem = e == WcError.cancelled ? null : _connectWords(e);
        notifyListeners();
      }));
    } catch (e) {
      _problem = _connectWords(e);
      notifyListeners();
    }
  }

  static String _connectWords(Object e) {
    if (e is WcRelayError) return e.message;
    if (e is WcError) {
      if (e.rejected) return 'The wallet said no. Nothing was connected.';
      if (e == WcError.timedOut) return 'No wallet answered within five minutes. Try again.';
      return e.message;
    }
    return 'That didn\'t work. Try again.';
  }

  /// Gives up connecting, where a wallet is being connected.
  void cancelConnecting() {
    final c = _connecting;
    if (c == null) return;
    _connecting = null;
    c.cancel();
    notifyListeners();
  }

  /// Opens [uri], a pairing's address, in the wallet app [app]; true where something took the link.
  Future<bool> openIn(WalletApp app, String uri) => _open(app.pairLink(uri));

  /// Ends the connection, here and (where it can be told) in the wallet.
  Future<void> disconnect() async {
    await load();
    await _client?.disconnect();
  }

  // --- what is connected ------------------------------------------------------------------------------------------------

  /// This account's address on [chain], as the connected wallet shared it, or the built-in wallet's on Monad; null
  /// where there is none there.
  String? addressOn(WalletChain chain) {
    if (usingOwn) return chain == OwnChain.chain ? _own!.address : null;
    final a = session?.addressOn(chain.id);
    return a == null ? null : chain.tidyAddress(a);
  }

  /// The transfer a wallet's answer names on [chain]: a hash on Ethereum's chains; on Solana `{signature}`.
  static String? _txOf(WalletChain chain, Object? result) {
    if (chain.isSolana) {
      final sig = result is Map ? result['signature'] : result;
      return sig is String ? SolAddress.signature(sig) : null;
    }
    return result is String ? EthAddress.hash(result) : null;
  }

  /// The chains the connected wallet shared an account on, in the order they are offered.
  List<WalletChain> get chains => usingOwn ? const [OwnChain.chain] : [for (final c in WalletChain.all) if (addressOn(c) != null) c];

  /// The address to tell a friend, and the chains it is this account's on: the first chain's address, with every
  /// chain the wallet shared that same address on. Null with no wallet connected.
  WalletAddress? get shareable {
    final evm = [for (final c in chains) if (!c.isSolana) c];
    final address = evm.isEmpty ? '' : addressOn(evm.first)!;
    final solana = addressOn(WalletChain.solana) ?? '';
    if (address.isEmpty && solana.isEmpty) return null;
    return WalletAddress(address: address, solana: solana, chains: [
      for (final c in chains)
        if (c.isSolana || EthAddress.same(addressOn(c)!, address)) c.id,
    ]);
  }

  /// What this account's address holds of [chain]'s own coin, or of [asset] where it is given (USDC); null where there is
  /// no address there, or the chain couldn't be asked.
  Future<BigInt?> balance(WalletChain chain, {WalletAsset? asset}) async {
    final a = addressOn(chain);
    if (a == null) return null;
    try {
      final token = asset?.contract;
      return token == null ? await _rpc(chain).balance(a) : await _rpc(chain).tokenBalance(token, a);
    } catch (_) {
      return null;
    }
  }

  // --- sending ----------------------------------------------------------------------------------------------------------

  /// Asks the connected wallet to send [value] of [chain]'s coin to [to], and waits for the person to approve it
  /// there: the transfer's hash. [address] is the conversation its card is for ('' for none: an address pasted into the
  /// wallet page's Withdraw), and [note] the card's note, kept so that an approval heard only later still writes the
  /// card ([_late]).
  ///
  /// Throws a [WalletError]: with `unsure` where the wallet was asked and nothing was heard back, so coins may yet go.
  ///
  /// With the built-in wallet, the transfer is worked out (its fee too) and [approve] is asked with it: nothing is sent
  /// unless it says yes, and nothing at all where it isn't given.
  Future<String> send({WalletChain? chain, WalletAsset? asset, required String to, required BigInt value, required String address, String note = '', String? request, Future<bool> Function(OwnSendQuote quote)? approve}) async {
    final what = asset ?? WalletAsset.nativeOf(chain!);
    await load();
    if (usingOwn) return _sendOwn(_own!, what, to: to, value: value, approve: approve);
    return _send(what, to: to, value: value, address: address, note: note, request: request);
  }

  /// Whether the built-in wallet is sending now, from working the transfer out to Monad's answer.
  bool get sendingOwn => _sendingOwn;
  bool _sendingOwn = false;

  Future<String> _sendOwn(OwnWallet own, WalletAsset asset, {required String to, required BigInt value, Future<bool> Function(OwnSendQuote quote)? approve}) async {
    final chain = asset.chain;
    if (!WalletAsset.builtIn.contains(asset)) throw WalletError('Your Uplink wallet sends only MON and Stardust, on ${OwnChain.chain.name}.');
    final target = chain.tidyAddress(to);
    if (target == null || !chain.spendable(target)) throw const WalletError('That isn\'t an address coins can be sent to.');
    if (sameAddress(own.address, target)) throw const WalletError('That is your own address.');
    if (asset.contract != null && sameAddress(asset.contract!, target)) throw WalletError('That is the ${asset.label} contract itself, not a person\'s address.');
    if (value <= BigInt.zero) throw const WalletError('Say how much to send.');
    if (approve == null) throw const WalletError('Nothing was sent: it wasn\'t approved.');
    if (_sendingOwn) throw const WalletError('Your Uplink wallet is already sending something. Wait for it, then try again.');
    _sendingOwn = true;
    notifyListeners();
    try {
      final OwnSendQuote quote;
      try {
        quote = await own.quote(_rpc(chain), asset, to: target, value: value);
      } on RpcError catch (e) {
        throw WalletError('${e.message} Nothing was sent.');
      }
      if (!await approve(quote)) throw const WalletError('You said no. Nothing was sent.');
      return await own.send(_rpc(chain), quote);
    } finally {
      _sendingOwn = false;
      notifyListeners();
    }
  }

  /// Calls [contract] with [data] from the built-in wallet, once [approve] says yes to the sheet that shows [value] of
  /// [asset] going to [to] (lib/stardust/stardust_bridge_api.dart: a voucher claimed, Stardust sent into the app): the
  /// transaction's hash. Throws a [WalletError] where nothing was sent, `unsure` where that isn't known.
  Future<String> callOwn({required WalletAsset asset, required String contract, required String data, required String to, required BigInt value, required String call, required Future<bool> Function(OwnSendQuote quote) approve}) async {
    await load();
    final own = _own;
    if (own == null) throw const WalletError('There is no Uplink wallet on this device.');
    if (_sendingOwn) throw const WalletError('Your Uplink wallet is already sending something. Wait for it, then try again.');
    _sendingOwn = true;
    notifyListeners();
    try {
      final OwnSendQuote quote;
      try {
        quote = await own.quoteCall(_rpc(asset.chain), asset, contract: contract, data: data, to: to, value: value, call: call);
      } on RpcError catch (e) {
        throw WalletError('${e.message} Nothing was sent.');
      }
      if (!await approve(quote)) throw const WalletError('You said no. Nothing was sent.');
      return await own.send(_rpc(asset.chain), quote);
    } finally {
      _sendingOwn = false;
      notifyListeners();
    }
  }

  Future<String> _send(WalletAsset asset, {required String to, required BigInt value, required String address, String note = '', String? request}) async {
    final chain = asset.chain;
    await load();
    final client = _client, s = session;
    if (client == null || s == null) throw const WalletError('Connect a wallet first.');
    final from = addressOn(chain);
    if (from == null) throw WalletError('${s.peer.name} shared no account on ${chain.name}. Connect it again with ${chain.name} switched on.');
    final target = chain.tidyAddress(to);
    if (target == null || !chain.spendable(target)) throw const WalletError('That isn\'t an address coins can be sent to.');
    if (sameAddress(from, target)) throw const WalletError('That is your own address.');
    if (asset.contract != null && sameAddress(asset.contract!, target)) throw WalletError('That is the ${asset.label} contract itself, not a person\'s address.');
    if (value <= BigInt.zero) throw const WalletError('Say how much to send.');
    if (chain.isSolana) return _sendSolana(client, s, asset, from: from, to: target, value: value, address: address, note: note, request: request);
    // A chain's own coin goes straight to the address; a token is a call to its contract, which moves it, and the
    // wallet works out that call's gas.
    final token = asset.contract;
    final Map<String, Object?> tx = token == null
        ? <String, Object?>{'from': from, 'to': target, 'value': hexQuantity(value), 'data': '0x'}
        : <String, Object?>{'from': from, 'to': token, 'value': '0x0', 'data': erc20Transfer(target, value)};
    if (token == null && chain.limitIsCharged) {
      // Where the whole gas limit is paid for, a plain transfer asks for exactly what it uses. Only to an address with
      // no code in it: a contract's may need more, and then the wallet works the number out.
      try {
        if (!await _rpc(chain).hasCode(target).timeout(const Duration(seconds: 5))) tx['gas'] = hexQuantity(BigInt.from(WalletChain.plainGas));
      } catch (_) {}
    }
    // What was asked long ago and never answered will not be answered now.
    _pending.removeWhere((_, p) => _now().millisecondsSinceEpoch - p.at > 15 * 60 * 1000);
    final id = client.newRequestId();
    _pending[id] = PendingSend(id: id, chain: chain, to: target, value: value, address: address, at: _now().millisecondsSinceEpoch, note: WalletPayment.tidyNote(note), asset: asset, request: request);
    await _save();
    _asked = id;
    notifyListeners();
    try {
      final result = await client.request(chain: chain.caip, method: 'eth_sendTransaction', params: [tx], id: id);
      final hash = result is String ? EthAddress.hash(result) : null;
      _pending.remove(id);
      if (hash == null) throw const WalletError('Your wallet answered, but not with a transfer. Look in your wallet before sending again.', unsure: true);
      return hash;
    } on WcRelayError catch (e) {
      // The request never left: nothing was asked of the wallet.
      _pending.remove(id);
      throw WalletError('${e.message} Nothing was sent.');
    } on WcError catch (e) {
      if (e == WcError.timedOut || e == WcError.cancelled) {
        // Asked, and no word: the request stays kept, so an approval given later still writes its card.
        throw const WalletError('Your wallet hasn\'t answered. If you approve it there, the card is still put in the chat. Look in your wallet before sending again.', unsure: true);
      }
      _pending.remove(id);
      if (e.rejected) throw const WalletError('You said no in your wallet. Nothing was sent.');
      if (e == WcError.ended || e == WcError.noSession) throw const WalletError('The wallet isn\'t connected any more. Nothing was sent.');
      throw WalletError('${s.peer.name} couldn\'t send it: ${e.message}');
    } finally {
      if (_asked == id) _asked = null;
      unawaited(_save());
      notifyListeners();
    }
  }

  /// A Solana transfer: made here on a recent block (SOL straight to the address; USDC into their token account, made
  /// first where they have none), signed and sent by the wallet. A wallet that only signs gives it back, and it is sent
  /// from here.
  Future<String> _sendSolana(WcClient client, WcSession s, WalletAsset asset, {required String from, required String to, required BigInt value, required String address, required String note, String? request}) async {
    final chain = asset.chain;
    final String transaction;
    try {
      final blockhash = await _rpc(chain).latestBlockhash();
      final ix = asset.native ? solTransfer(from: from, to: to, lamports: value) : solTokenTransfer(from: from, to: to, mint: asset.contract!, decimals: asset.places, amount: value);
      transaction = base64Encode(solUnsigned(solMessage(payer: from, blockhash: blockhash, instructions: ix)));
    } on RpcError catch (e) {
      throw WalletError('${e.message} Nothing was sent.');
    }
    _pending.removeWhere((_, p) => _now().millisecondsSinceEpoch - p.at > 15 * 60 * 1000);
    final id = client.newRequestId();
    _pending[id] = PendingSend(id: id, chain: chain, to: to, value: value, address: address, at: _now().millisecondsSinceEpoch, note: WalletPayment.tidyNote(note), asset: asset, request: request);
    await _save();
    _asked = id;
    notifyListeners();
    try {
      Object? result;
      try {
        result = await client.request(chain: chain.caip, method: 'solana_signAndSendTransaction', params: {'transaction': transaction}, id: id);
      } on WcError catch (e) {
        if (!e.unsupported) rethrow;
        // Signed and handed back: sent from here.
        final signed = await client.request(chain: chain.caip, method: 'solana_signTransaction', params: {'transaction': transaction});
        final raw = signed is Map ? signed['transaction'] : null;
        if (raw is! String) throw const WalletError('Your wallet signed it but didn\'t give it back. Look in your wallet before sending again.', unsure: true);
        result = {'signature': await _rpc(chain).sendSigned(raw)};
      }
      final sig = _txOf(chain, result);
      _pending.remove(id);
      if (sig == null) throw const WalletError('Your wallet answered, but not with a transfer. Look in your wallet before sending again.', unsure: true);
      return sig;
    } on RpcError catch (e) {
      _pending.remove(id);
      throw WalletError('${chain.name} didn\'t take the signed transfer (${e.message}). Look in your wallet before sending again.', unsure: true);
    } on WcRelayError catch (e) {
      _pending.remove(id);
      throw WalletError('${e.message} Nothing was sent.');
    } on WcError catch (e) {
      if (e == WcError.timedOut || e == WcError.cancelled) {
        throw const WalletError('Your wallet hasn\'t answered. If you approve it there, the card is still put in the chat. Look in your wallet before sending again.', unsure: true);
      }
      _pending.remove(id);
      if (e.rejected) throw const WalletError('You said no in your wallet. Nothing was sent.');
      if (e == WcError.ended || e == WcError.noSession) throw const WalletError('The wallet isn\'t connected any more. Nothing was sent.');
      throw WalletError('${s.peer.name} couldn\'t send it: ${e.message}');
    } finally {
      if (_asked == id) _asked = null;
      unawaited(_save());
      notifyListeners();
    }
  }

  // --- signing words -----------------------------------------------------------------------------------------------------

  /// Asks the connected wallet to sign [text] as words, which it shows the person as they are: `personal_sign`
  /// (EIP-191) with its Ethereum address, or on Solana ([solana]) `solana_signMessage`. Nothing is sent or spent. The
  /// VPN's first connection is signed this way (lib/vpn/vpn.dart).
  ///
  /// Throws a [WalletError]: `reconnect` where the session was approved before signing was asked for, or the wallet
  /// says it doesn't sign words, so the person connects it again.
  ///
  /// The built-in wallet signs here, at once, with its key on Monad (it has no Solana account).
  Future<WalletSignature> signMessage(String text, {bool solana = false}) async {
    await load();
    if (usingOwn) {
      if (solana) throw const WalletError('Your Uplink wallet has no Solana account.');
      final own = _own!;
      return WalletSignature(chain: OwnChain.chain, address: own.address, signature: own.signText(text));
    }
    final client = _client, s = session;
    if (client == null || s == null) throw const WalletError('Connect a wallet first.');
    final method = solana ? WcClient.signMethods.solana : WcClient.signMethods.evm;
    final chain = solana ? (addressOn(WalletChain.solana) == null ? null : WalletChain.solana) : chains.where((c) => !c.isSolana).firstOrNull;
    final address = chain == null ? null : addressOn(chain);
    if (chain == null || address == null) throw WalletError(solana ? '${s.peer.name} shared no Solana account. Connect it again with Solana switched on.' : '${s.peer.name} shared no Ethereum account. Connect it again with Ethereum switched on.');
    final reconnect = WalletError('${s.peer.name} was connected before Uplink asked wallets to sign. Disconnect it and connect it again.', reconnect: true);
    if (!s.allows(method)) throw reconnect;
    final bytes = utf8.encode(text);
    final id = client.newRequestId();
    _asked = id;
    notifyListeners();
    try {
      final result = await client.request(chain: chain.caip, method: method, params: solana ? {'message': base58Encode(bytes), 'pubkey': address} : ['0x${WcCrypto.hex(bytes)}', address], id: id);
      final said = solana && result is Map ? result['signature'] : result;
      final signature = said is! String
          ? null
          : solana
              ? (base58Decode(said)?.length == 64 ? said : null)
              : (RegExp(r'^0x[0-9a-fA-F]{130}$').hasMatch(said) ? said.toLowerCase() : null);
      if (signature == null) throw const WalletError('Your wallet answered, but not with a signature. Try again.');
      return WalletSignature(chain: chain, address: address, signature: signature);
    } on WcRelayError catch (e) {
      throw WalletError(e.message);
    } on WcError catch (e) {
      if (e.unsupported) throw reconnect;
      if (e.rejected) throw const WalletError('You said no in your wallet.');
      if (e == WcError.timedOut || e == WcError.cancelled) throw const WalletError('Your wallet didn\'t answer. Try again.');
      if (e == WcError.ended || e == WcError.noSession) throw const WalletError('The wallet isn\'t connected any more.');
      throw WalletError('${s.peer.name} couldn\'t sign it: ${e.message}');
    } finally {
      if (_asked == id) _asked = null;
      notifyListeners();
    }
  }

  /// Stops waiting for the wallet's answer to what is being asked. The request can't be taken back from the wallet:
  /// approved there afterwards, it still sends, and its card is still written.
  void stopWaiting() {
    final id = _asked;
    if (id != null) _client?.stopWaiting(id);
  }

  /// The link that brings the connected wallet to the front for what is being asked, on a phone, where the wallet
  /// gave one; null on a computer (the wallet is on the person's phone) and for a wallet that gave none.
  String? get walletLink {
    final s = session, id = _asked;
    if (!_phone || s == null || usingOwn || s.peer.universal.isEmpty) return null;
    final base = s.peer.universal.endsWith('/') ? s.peer.universal.substring(0, s.peer.universal.length - 1) : s.peer.universal;
    return id == null ? base : '$base/wc?requestId=$id&sessionTopic=${s.topic}';
  }

  /// Opens the connected wallet ([walletLink]); false where there is no link or nothing took it.
  Future<bool> openWallet() async {
    final link = walletLink;
    if (link == null) return false;
    try {
      return await _open(link);
    } catch (_) {
      return false;
    }
  }

  /// Lets go of everything (a test's, and as the app signs out).
  Future<void> shut() async {
    _account?.removeListener(_accountChanged);
    _account = null;
    _own?.forget();
    _own = null;
    _again?.cancel();
    _rest?.cancel();
    await _client?.close();
    await _relay?.close();
  }
}
