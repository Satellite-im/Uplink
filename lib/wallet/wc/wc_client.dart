/// The app's side of a WalletConnect session (WalletConnect 2.0, "Sign": specs.walletconnect.com, RPC methods): pairing
/// with a wallet, keeping the session the wallet approves, and asking it to sign. The line is lib/wallet/wc/wc_relay.dart
/// and the sealing lib/wallet/wc/wc_crypto.dart; what the app does with a session is lib/wallet/wallet.dart.
///
/// **Pairing.** [WcClient.connect] makes a pairing key and its `wc:` address, listens on the pairing's topic, and
/// leaves a proposal there: which chains and which methods (`eth_sendTransaction` and `personal_sign`; on Solana `solana_signAndSendTransaction` and `solana_signMessage`) the app would like, and a fresh
/// public key. The person opens the address in their wallet. The wallet answers on the same topic with its own public
/// key, or with a refusal; the two keys make the session's key, and on that key's topic the wallet says what it
/// approved (`wc_sessionSettle`): which accounts on which chains, and until when. The pairing is let go of then: one
/// pairing, one session.
///
/// **A session** is a topic and its key ([WcSession]), kept on this device by whoever owns this client. The wallet may
/// change what it approved, make it last longer, or end it, each a message on the topic that is answered here.
///
/// **Asking.** [WcClient.request] leaves `wc_sessionRequest` on the session's topic and waits for the wallet's answer
/// to that very request: a result (for a transfer, its hash) or an error (the person said no). Nothing is signed here
/// and no key of the wallet's is ever here: the wallet shows the person what is asked and they approve it there.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../chains.dart';
import 'curve25519.dart';
import 'wc_crypto.dart';
import 'wc_relay.dart';

/// What a wallet says of itself as it approves: its name, its site, and the link that brings it to the front.
class WcPeer {
  const WcPeer({required this.name, this.url = '', this.description = '', this.icon = '', this.universal = ''});
  final String name;
  final String url;
  final String description;
  final String icon;

  /// The wallet's own https link ("https://metamask.app.link"), where it gave one: opened to bring the wallet forward
  /// for a request. '' for none, and for anything that is not an https address.
  final String universal;

  Map<String, Object?> toJson() => {'n': name, 'u': url, 'd': description, 'i': icon, 'l': universal};

  static WcPeer fromJson(Object? j) => j is! Map ? const WcPeer(name: 'Wallet') : WcPeer(name: _words(j['n'], 60, 'Wallet'), url: _words(j['u'], 200), description: _words(j['d'], 200), icon: _words(j['i'], 300), universal: _https(j['l']));

  /// The wallet [metadata] describes, as a session's settlement carries it: nothing in it is trusted further than to be
  /// shown, each word cut to a length and stripped of what can't be drawn.
  static WcPeer ofMetadata(Object? metadata) {
    if (metadata is! Map) return const WcPeer(name: 'Wallet');
    final icons = metadata['icons'];
    final redirect = metadata['redirect'];
    return WcPeer(
      name: _words(metadata['name'], 60, 'Wallet'),
      url: _https(metadata['url']),
      description: _words(metadata['description'], 200),
      icon: icons is List && icons.isNotEmpty ? _https(icons.first) : '',
      universal: redirect is Map ? _https(redirect['universal']) : '',
    );
  }

  static final _unseen = RegExp(r'[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]', unicode: true);

  static String _words(Object? v, int most, [String fallback = '']) {
    if (v is! String) return fallback;
    final s = v.replaceAll(_unseen, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return fallback;
    return s.length > most ? s.substring(0, most).trim() : s;
  }

  static String _https(Object? v) {
    if (v is! String || v.length > 300) return '';
    final u = Uri.tryParse(v.trim());
    return u != null && u.scheme == 'https' && u.host.contains('.') && u.userInfo.isEmpty ? v.trim() : '';
  }
}

/// A session a wallet approved: where it is heard and with what key, who the wallet is, which accounts it shared
/// (each `eip155:<chain>:<address>`), and until when.
class WcSession {
  WcSession({required this.topic, required List<int> symKey, required this.peer, required List<String> accounts, required this.expiry, this.active = '', List<String> methods = const []})
      : symKey = Uint8List.fromList(symKey),
        accounts = List.unmodifiable(accounts),
        methods = List.unmodifiable(methods);

  final String topic;
  final Uint8List symKey;
  final WcPeer peer;
  final List<String> accounts;

  /// When it ends, in seconds since 1970.
  final int expiry;

  /// The address the wallet last said the person is using, where it is one of [accounts]; '' where it never said.
  final String active;

  /// The methods the wallet approved, on any chain (`eth_sendTransaction`, `personal_sign`, ...). Empty for a session
  /// kept from before they were kept: such a one is taken to have only what was asked for then, so a method added
  /// since ([WcClient.signMethods]) asks for the wallet to be connected again.
  final List<String> methods;

  /// Whether the wallet approved [method] on this session.
  bool allows(String method) => methods.contains(method);

  /// The methods [namespaces] approves, as a wallet's settlement or update says them: each once, in its own order.
  static List<String> methodsOf(Object? namespaces) {
    if (namespaces is! Map) return const [];
    final out = <String>[];
    for (final ns in namespaces.values) {
      final list = ns is Map ? ns['methods'] : null;
      if (list is! List) continue;
      for (final m in list.take(100)) {
        if (m is String && m.length <= 80 && !out.contains(m)) out.add(m);
      }
    }
    return out;
  }

  static final _account = RegExp(r'^(?:eip155:([1-9][0-9]{0,8}):(0x[0-9a-fA-F]{40})|solana:([1-9A-HJ-NP-Za-km-z]{32}):([1-9A-HJ-NP-Za-km-z]{32,44}))$');

  /// The chain an account is on, by the app's number for it ([WalletChain.id]); null for a Solana network the app
  /// doesn't send on (its test networks).
  static int? _chainOf(RegExpMatch m) {
    if (m.group(1) != null) return int.parse(m.group(1)!);
    return WalletChain.ofCaip('solana:${m.group(3)}')?.id;
  }

  static String _addressOf(RegExpMatch m) => m.group(2) ?? m.group(4)!;

  /// The accounts [namespaces] shares, as a wallet's settlement or update says them: every well-formed
  /// `eip155:<chain>:<address>` or `solana:<network>:<address>`, once each, in the wallet's own order.
  static List<String> accountsOf(Object? namespaces) {
    if (namespaces is! Map) return const [];
    final out = <String>[];
    for (final ns in namespaces.values) {
      final list = ns is Map ? ns['accounts'] : null;
      if (list is! List) continue;
      for (final a in list.take(200)) {
        if (a is String && _account.hasMatch(a) && !out.contains(a)) out.add(a);
      }
    }
    return out;
  }

  /// The numbers of the chains it shares an account on.
  Set<int> get chains => {for (final a in accounts) ?_chainOf(_account.firstMatch(a)!)};

  /// The address it shares on chain [chain]: the one the wallet last said is in use where that is shared there, else
  /// the first it listed. Null where it shares none on that chain.
  String? addressOn(int chain) {
    String? first;
    for (final a in accounts) {
      final m = _account.firstMatch(a)!;
      if (_chainOf(m) != chain) continue;
      final address = _addressOf(m);
      if (active.isNotEmpty && sameAddress(address, active)) return address;
      first ??= address;
    }
    return first;
  }

  bool expiredAt(DateTime now) => now.millisecondsSinceEpoch ~/ 1000 >= expiry;

  WcSession copyWith({List<String>? accounts, int? expiry, String? active, List<String>? methods}) =>
      WcSession(topic: topic, symKey: symKey, peer: peer, accounts: accounts ?? this.accounts, expiry: expiry ?? this.expiry, active: active ?? this.active, methods: methods ?? this.methods);

  Map<String, Object?> toJson() => {'t': topic, 'k': WcCrypto.hex(symKey), 'p': peer.toJson(), 'a': accounts, 'e': expiry, if (active.isNotEmpty) 'c': active, if (methods.isNotEmpty) 'm': methods};

  static WcSession? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'], k = j['k'], a = j['a'], e = j['e'], c = j['c'], m = j['m'];
    if (t is! String || k is! String || a is! List || e is! int) return null;
    final Uint8List key;
    try {
      key = WcCrypto.unhex(k);
    } catch (_) {
      return null;
    }
    if (key.length != 32 || WcCrypto.topicOf(key) != t) return null;
    final accounts = [for (final x in a) if (x is String && _account.hasMatch(x)) x];
    if (accounts.isEmpty) return null;
    return WcSession(topic: t, symKey: key, peer: WcPeer.fromJson(j['p']), accounts: accounts, expiry: e, active: c is String ? c : '', methods: m is List ? [for (final x in m) if (x is String) x] : const []);
  }
}

/// A wallet's answer that is an error, or no answer in time.
class WcError implements Exception {
  const WcError(this.code, this.message);
  final int code;
  final String message;

  /// The person said no in their wallet: EIP-1193's 4001, and WalletConnect's 5000 to 5003.
  bool get rejected => code == 4001 || (code >= 5000 && code <= 5003);

  /// The wallet doesn't do the method asked: JSON-RPC's -32601, and WalletConnect's 10001 and 5101.
  bool get unsupported => code == -32601 || code == 10001 || code == 5101;

  /// Codes of this app's own, below anything a wallet says.
  static const timedOut = WcError(-1, 'Your wallet didn\'t answer in time.');
  static const noSession = WcError(-2, 'No wallet is connected.');
  static const ended = WcError(-3, 'The wallet ended the connection.');
  static const nothingShared = WcError(-4, 'That wallet shared no account on Ethereum, Monad, Base or Solana.');
  static const cancelled = WcError(-5, 'Cancelled.');

  @override
  String toString() => message;
}

/// A pairing under way: the address to show the person, and the session once their wallet approves. [session] fails
/// with a [WcError] where the wallet refuses or five minutes pass, and with a [WcRelayError] where the relay is lost.
class WcConnecting {
  WcConnecting._(this.uri, this.session, this._cancel);
  final String uri;
  final Future<WcSession> session;
  final void Function() _cancel;

  /// Gives the pairing up: [session] fails as cancelled.
  void cancel() => _cancel();
}

class WcClient {
  WcClient({required this.relay, required this.metadata, DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _heard = relay.deliveries.listen(_deliver);
  }

  final WcRelay relay;

  /// What the wallet is shown of this app: its name, a line, its site and its icon.
  final Map<String, Object?> metadata;
  final DateTime Function() _now;
  late final StreamSubscription<WcDelivery> _heard;

  /// The session there is; set by whoever keeps it, before [attend].
  WcSession? session;

  /// Told when the session changes: settled, changed by the wallet, made longer, or ended (null).
  void Function(WcSession? session)? onSession;

  /// Told a wallet's answer to a request nobody waits for any more (the page was closed, or the app restarted
  /// meanwhile): the request's number, and its result or its error.
  void Function(int id, Object? result, WcError? error)? onLate;

  /// The methods that sign words rather than a transfer, by kind of chain: what the VPN's connection is signed with
  /// (lib/vpn/vpn.dart). Asked for in every pairing since 2026-12-08; a session from before has neither.
  static const signMethods = (evm: 'personal_sign', solana: 'solana_signMessage');

  static const _proposeTtl = 300, _requestTtl = 300, _day = 86400, _week = 604800;

  // What is waited for: answers to this client's own requests by their numbers, and the pairing under way.
  final Map<int, Completer<Object?>> _answers = {};
  _Pairing? _pairing;
  int _lastId = 0;

  int _seconds() => _now().millisecondsSinceEpoch ~/ 1000;

  int _nextId() {
    final id = _now().millisecondsSinceEpoch * 1000;
    _lastId = id > _lastId ? id : _lastId + 1;
    return _lastId;
  }

  /// A request's number, for one made later with [request]: said first, so it can be kept before the asking.
  int newRequestId() => _nextId();

  Future<void> close() async {
    _pairing?.fail(WcError.cancelled);
    await _heard.cancel();
  }

  /// Dials the relay and listens on the session's topic, so what the wallet said meanwhile is heard (that it ended the
  /// session, an answer to a request). A session past its time is let go of first. Throws a [WcRelayError] where the
  /// relay can't be reached.
  Future<void> attend() async {
    final s = session;
    if (s == null) return;
    if (s.expiredAt(_now())) {
      _end();
      return;
    }
    await relay.subscribe(s.topic);
    await relay.fetch();
    // Asked to last again once less than half its week is left, so a wallet in use doesn't have to be paired weekly:
    // asked at most once an hour and not waited for, since the wallet answers when it is next open. Its yes makes the
    // session a week long again here ([_heardSession]); a wallet that won't have it says so and nothing changes.
    final now = session;
    if (now != null && now.topic == s.topic && now.expiry - _seconds() < _week ~/ 2 && _seconds() - _askedLonger >= 3600) {
      _askedLonger = _seconds();
      final id = _nextId();
      _longer.add(id);
      unawaited(relay.publish(now.topic, WcCrypto.seal(now.symKey, jsonEncode({'id': id, 'jsonrpc': '2.0', 'method': 'wc_sessionExtend', 'params': const <String, Object?>{}})), tag: 1106, ttl: _day).catchError((_) {}));
    }
  }

  // The requests to last longer that wait for the wallet's word, and when the last was made.
  final Set<int> _longer = {};
  int _askedLonger = 0;

  /// Starts a pairing for an account on some of [chains] ("eip155:1", ...). One at a time: a pairing still under way
  /// is given up first.
  Future<WcConnecting> connect({required List<String> chains}) async {
    _pairing?.fail(WcError.cancelled);
    final offer = WcPairingOffer.fresh(_now());
    final private = WcCrypto.randomBytes(32);
    final id = _nextId();
    final pairing = _Pairing(offer: offer, privateKey: private, proposalId: id, chains: {for (final c in chains) c});
    _pairing = pairing;
    pairing.timer = Timer(const Duration(seconds: _proposeTtl), () => pairing.fail(WcError.timedOut));
    // Whatever ends the pairing, its topic is let go of and a half-made session's with it.
    unawaited(pairing.done.future.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_pairing, pairing)) _pairing = null;
      pairing.timer?.cancel();
      unawaited(relay.unsubscribe(offer.topic));
      final half = pairing.sessionTopic;
      if (half != null && session?.topic != half) unawaited(relay.unsubscribe(half));
    }));
    try {
      await relay.subscribe(offer.topic);
      final proposal = {
        'id': id,
        'jsonrpc': '2.0',
        'method': 'wc_sessionPropose',
        'params': {
          'requiredNamespaces': const <String, Object?>{},
          'optionalNamespaces': {
            if (chains.any((c) => c.startsWith('eip155:')))
              'eip155': {
                'chains': [for (final c in chains) if (c.startsWith('eip155:')) c],
                'methods': const ['eth_sendTransaction', 'personal_sign'],
                'events': const ['chainChanged', 'accountsChanged'],
              },
            if (chains.any((c) => c.startsWith('solana:')))
              'solana': {
                'chains': [for (final c in chains) if (c.startsWith('solana:')) c],
                'methods': const ['solana_signAndSendTransaction', 'solana_signTransaction', 'solana_signMessage'],
                'events': const <String>[],
              },
          },
          'relays': const [
            {'protocol': 'irn'},
          ],
          'proposer': {'publicKey': WcCrypto.hex(X25519.publicKey(private)), 'metadata': metadata},
          'expiryTimestamp': offer.expiry,
          'pairingTopic': offer.topic,
        },
      };
      await relay.publish(offer.topic, WcCrypto.seal(offer.symKey, jsonEncode(proposal)), tag: 1100, ttl: _proposeTtl, prompt: true);
    } catch (e) {
      pairing.fail(e);
      rethrow;
    }
    return WcConnecting._(offer.uri, pairing.done.future, () => pairing.fail(WcError.cancelled));
  }

  /// Asks the wallet [method] with [params] on [chain] ("eip155:143") and waits for its answer: the result, or a
  /// [WcError] where the wallet refuses or [wait] passes with no word. A request is good in the wallet for five
  /// minutes; [wait] is a little longer, so an approval given at the last moment is still heard. [id] is the
  /// request's number where one was made first ([newRequestId]).
  Future<Object?> request({required String chain, required String method, required Object? params, int? id, Duration wait = const Duration(seconds: _requestTtl + 30)}) async {
    final s = session;
    if (s == null) throw WcError.noSession;
    if (s.expiredAt(_now())) {
      _end();
      throw WcError.noSession;
    }
    await relay.subscribe(s.topic);
    return _ask(
      s,
      'wc_sessionRequest',
      {
        'request': {'method': method, 'params': params, 'expiryTimestamp': _seconds() + _requestTtl},
        'chainId': chain,
      },
      tag: 1108,
      ttl: _requestTtl,
      prompt: true,
      wait: wait,
      id: id,
    );
  }

  Future<Object?> _ask(WcSession s, String method, Map<String, Object?> params, {required int tag, required int ttl, required Duration wait, bool prompt = false, int? id}) async {
    final n = id ?? _nextId();
    final done = Completer<Object?>();
    _answers[n] = done;
    try {
      await relay.publish(s.topic, WcCrypto.seal(s.symKey, jsonEncode({'id': n, 'jsonrpc': '2.0', 'method': method, 'params': params})), tag: tag, ttl: ttl, prompt: prompt);
    } catch (_) {
      _answers.remove(n);
      rethrow;
    }
    try {
      return await done.future.timeout(wait);
    } on TimeoutException {
      _answers.remove(n);
      throw WcError.timedOut;
    }
  }

  /// Stops waiting for the answer to request [id]: whoever waited is told it was cancelled. The wallet may still
  /// answer, and that answer goes to [onLate].
  void stopWaiting(int id) {
    final w = _answers.remove(id);
    if (w != null && !w.isCompleted) w.completeError(WcError.cancelled);
  }

  /// Ends the session and tells the wallet so, where it can be told.
  Future<void> disconnect() async {
    final s = session;
    if (s == null) return;
    _end();
    try {
      await relay.publish(s.topic, WcCrypto.seal(s.symKey, jsonEncode({'id': _nextId(), 'jsonrpc': '2.0', 'method': 'wc_sessionDelete', 'params': const {'code': 6000, 'message': 'User disconnected.'}})), tag: 1112, ttl: _day);
    } catch (_) {
      // The wallet finds the session gone when it next tries it.
    }
  }

  void _set(WcSession s) {
    session = s;
    onSession?.call(s);
  }

  void _end() {
    final s = session;
    if (s == null) return;
    session = null;
    final waiting = Map.of(_answers);
    _answers.clear();
    for (final w in waiting.values) {
      if (!w.isCompleted) w.completeError(WcError.ended);
    }
    _longer.clear();
    // Nothing more is heard on its topic. (What is still to be said there, the wallet being told, needs no listening.)
    unawaited(relay.unsubscribe(s.topic));
    onSession?.call(null);
  }

  void _deliver(WcDelivery d) {
    final pairing = _pairing;
    final s = session;
    if (pairing != null && d.topic == pairing.offer.topic) return _heardPairing(pairing, d);
    if (pairing != null && d.topic == pairing.sessionTopic) return _heardSettling(pairing, d);
    if (s != null && d.topic == s.topic) return _heardSession(s, d);
  }

  static Map? _opened(String message, {List<int>? symKey, List<int>? privateKey}) {
    try {
      final j = jsonDecode(WcCrypto.open(message, symKey: symKey, privateKey: privateKey));
      return j is Map ? j : null;
    } catch (_) {
      return null;
    }
  }

  static WcError _errorOf(Object? e) => e is Map ? WcError(e['code'] is int ? e['code'] as int : 0, e['message'] is String && (e['message'] as String).trim().isNotEmpty ? (e['message'] as String).trim() : 'The wallet refused.') : const WcError(0, 'The wallet refused.');

  /// The wallet's answer to the proposal: its public key, from which the session's key and topic are made, or no.
  void _heardPairing(_Pairing p, WcDelivery d) {
    final j = _opened(d.message, symKey: p.offer.symKey, privateKey: p.privateKey);
    if (j == null || j['id'] != p.proposalId || p.sessionTopic != null) return;
    if (j['error'] != null) return p.fail(_errorOf(j['error']));
    final result = j['result'];
    final theirs = result is Map ? result['responderPublicKey'] : null;
    final Uint8List key;
    try {
      key = WcCrypto.unhex(theirs is String ? theirs : '!');
    } catch (_) {
      return;
    }
    if (key.length != 32) return;
    p.sessionKey = WcCrypto.deriveSymKey(p.privateKey, key);
    p.sessionTopic = WcCrypto.topicOf(p.sessionKey!);
    // The settlement was left on the session's topic as the wallet approved, perhaps before this: hearing the topic
    // brings it, and it is asked for once more a moment later in case the relay held it back.
    unawaited(() async {
      try {
        await relay.subscribe(p.sessionTopic!);
      } catch (e) {
        return p.fail(e);
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      try {
        if (!p.done.isCompleted) await relay.fetch();
      } catch (_) {
        // The line dropped meanwhile: whoever keeps it up dials again, and the topic is heard again then.
      }
    }());
  }

  /// What the wallet approved, on the new session's topic.
  void _heardSettling(_Pairing p, WcDelivery d) {
    final j = _opened(d.message, symKey: p.sessionKey);
    if (j == null || j['method'] != 'wc_sessionSettle' || p.done.isCompleted) return;
    final params = j['params'];
    if (params is! Map) return;
    final accounts = WcSession.accountsOf(params['namespaces']);
    final expiry = params['expiry'];
    final controller = params['controller'];
    final end = expiry is int && expiry > _seconds() ? (expiry < _seconds() + 400 * _day ? expiry : _seconds() + _week) : _seconds() + _week;
    _reply(p.sessionTopic!, p.sessionKey!, j['id'], tag: 1103, ttl: 300);
    // A wallet that approved, and shared an account on none of the chains asked for (it has neither network): the
    // session is ended again there and then, and the person is told why.
    if (!accounts.any((a) => p.chains.contains(a.substring(0, a.lastIndexOf(':'))))) {
      unawaited(relay.publish(p.sessionTopic!, WcCrypto.seal(p.sessionKey!, jsonEncode({'id': _nextId(), 'jsonrpc': '2.0', 'method': 'wc_sessionDelete', 'params': const {'code': 6000, 'message': 'User disconnected.'}})), tag: 1112, ttl: _day).catchError((_) {}));
      return p.fail(WcError.nothingShared);
    }
    final s = WcSession(topic: p.sessionTopic!, symKey: p.sessionKey!, peer: WcPeer.ofMetadata(controller is Map ? controller['metadata'] : null), accounts: accounts, expiry: end, methods: WcSession.methodsOf(params['namespaces']));
    _set(s);
    p.done.complete(s);
  }

  /// A message on the session's topic: an answer to something asked, or the wallet saying something of the session.
  void _heardSession(WcSession s, WcDelivery d) {
    final j = _opened(d.message, symKey: s.symKey);
    if (j == null) return;
    final id = j['id'], method = j['method'];
    if (method is! String) {
      if (id is! int) return;
      final error = j['error'] != null ? _errorOf(j['error']) : null;
      if (_longer.remove(id)) {
        if (error == null) _set(s.copyWith(expiry: _seconds() + _week));
        return;
      }
      final w = _answers.remove(id);
      if (w == null) return onLate?.call(id, j['result'], error);
      if (w.isCompleted) return;
      return error != null ? w.completeError(error) : w.complete(j['result']);
    }
    final params = j['params'];
    switch (method) {
      case 'wc_sessionDelete':
        _reply(s.topic, s.symKey, id, tag: 1113, ttl: _day);
        _end();
      case 'wc_sessionUpdate':
        final accounts = WcSession.accountsOf(params is Map ? params['namespaces'] : null);
        final methods = WcSession.methodsOf(params is Map ? params['namespaces'] : null);
        _reply(s.topic, s.symKey, id, tag: 1105, ttl: _day);
        if (accounts.isNotEmpty) _set(s.copyWith(accounts: accounts, methods: methods.isEmpty ? null : methods));
      case 'wc_sessionExtend':
        _reply(s.topic, s.symKey, id, tag: 1107, ttl: _day);
        _set(s.copyWith(expiry: _seconds() + _week));
      case 'wc_sessionPing':
        _reply(s.topic, s.symKey, id, tag: 1115, ttl: 30);
      case 'wc_sessionEvent':
        _reply(s.topic, s.symKey, id, tag: 1111, ttl: 300);
        final event = params is Map ? params['event'] : null;
        final data = event is Map && event['name'] == 'accountsChanged' ? event['data'] : null;
        final first = data is List && data.isNotEmpty && data.first is String ? (data.first as String).split(':').last : null;
        if (first != null && s.accounts.any((a) => a.toLowerCase().endsWith(':${first.toLowerCase()}')) && first.toLowerCase() != s.active.toLowerCase()) _set(s.copyWith(active: first));
    }
  }

  void _reply(String topic, List<int> key, Object? id, {required int tag, required int ttl}) {
    if (id is! int && id is! String) return;
    unawaited(relay.publish(topic, WcCrypto.seal(key, jsonEncode({'id': id, 'jsonrpc': '2.0', 'result': true})), tag: tag, ttl: ttl).catchError((_) {}));
  }
}

class _Pairing {
  _Pairing({required this.offer, required this.privateKey, required this.proposalId, required this.chains});
  final WcPairingOffer offer;

  /// The chains asked for ("eip155:1"): a session that shares an account on none of them is no use.
  final Set<String> chains;
  final Uint8List privateKey;
  final int proposalId;
  final Completer<WcSession> done = Completer<WcSession>();
  Timer? timer;
  Uint8List? sessionKey;
  String? sessionTopic;

  void fail(Object error) {
    if (!done.isCompleted) done.completeError(error);
  }
}
