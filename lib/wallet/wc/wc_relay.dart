/// The app's line to WalletConnect's relay: the server a wallet and the app leave each other sealed messages on
/// (WalletConnect 2.0, "Relay server RPC"). The relay is a third party, WalletConnect's own (now Reown's), and the only
/// one the wallet connection talks to; it is dialled only while the Wallet plugin has something to say or to wait for.
///
/// **What it is told.** A project's id (the app's, from Reown's dashboard: [WcRelayConfig.projectId]), a token signed
/// by a key of this install's own that names nobody ([WcCrypto.relayToken]), and topics: the SHA-256 of keys it never
/// sees. What is published is sealed with those keys, so it carries messages it cannot read. It does see this device's
/// internet address, and when and how much a topic is used.
///
/// **How it speaks.** JSON-RPC over one WebSocket. The app asks `irn_subscribe` (a topic to hear), `irn_publish` (a
/// sealed message for a topic, with how long to hold it and a number saying what kind it is) and
/// `irn_batchFetchMessages` (what waits on topics). The relay asks `irn_subscription` (here is a message), which is
/// answered `true` so it is not sent again. A message published while the other side is away waits on the relay for
/// its time, which is how an answer given in a wallet reaches an app that was in the background meanwhile.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import '../../net/hub_link.dart';
import 'wc_crypto.dart';

/// Where and as whom the relay is dialled.
class WcRelayConfig {
  const WcRelayConfig({required this.projectId, this.url = 'wss://relay.walletconnect.org', this.userAgent = 'wc-2/uplink-dart-1.0.0/unknown/unknown', this.app = const {}});

  /// The app's project at Reown (dashboard.reown.com): 32 hex digits, public (every site that uses WalletConnect
  /// ships its own in its pages). Empty where this build was given none, and then nothing can be dialled.
  final String projectId;
  final String url;

  /// What kind of client this is, for the relay's own counting: protocol, client, system, kind of device.
  final String userAgent;

  /// One more word about the app for the relay's allowlist, where the project has one: `packageName` on Android,
  /// `bundleId` on an iPhone, `origin` on a computer, each with the app's id.
  final Map<String, String> app;

  bool get ready => RegExp(r'^[0-9a-f]{32}$').hasMatch(projectId);

  /// The address to dial, with [token] in it.
  String address(String token) {
    final q = {'auth': token, 'projectId': projectId, 'ua': userAgent, ...app};
    return '${url.endsWith('/') ? url.substring(0, url.length - 1) : url}/?${q.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
  }
}

/// A sealed message as the relay hands it over: the topic it was left on, the envelope, and the number that says
/// what kind of message it is (null where the relay did not say).
class WcDelivery {
  const WcDelivery({required this.topic, required this.message, this.tag});
  final String topic;
  final String message;
  final int? tag;
}

/// The relay refused, answered with an error, or could not be reached.
class WcRelayError implements Exception {
  const WcRelayError(this.code, this.message);

  /// The relay's own code, or one of: 'offline' (no connection, or it dropped before an answer), 'timeout',
  /// 'not_set_up' (this build has no project id), 'refused' (the relay closed the door: a wrong project id).
  final String code;
  final String message;

  static const offline = WcRelayError('offline', 'Couldn\'t reach WalletConnect\'s relay. Check your connection and try again.');
  static const notSetUp = WcRelayError('not_set_up', 'Wallet connections aren\'t set up in this build of Uplink.');

  @override
  String toString() => message;
}

class WcRelay {
  WcRelay({required this.config, required List<int> seed, HubDial? dial, DateTime Function()? now, this.answerWithin = const Duration(seconds: 15)})
      : _seed = List.unmodifiable(seed),
        _dial = dial ?? dialHub,
        _now = now ?? DateTime.now;

  final WcRelayConfig config;
  final List<int> _seed;
  final HubDial _dial;
  final DateTime Function() _now;

  /// How long an answer from the relay is waited for.
  final Duration answerWithin;

  HubLink? _link;
  StreamSubscription<Object>? _heard;
  Future<void>? _connecting;
  bool _closed = false;

  /// The topics to hear, each with the relay's name for the subscription once it has one ('' until then).
  final Map<String, String> _topics = {};
  final Map<int, Completer<Object?>> _waiting = {};
  final StreamController<WcDelivery> _deliveries = StreamController.broadcast();

  // What has been handed over already, so a message the relay gives twice (on subscribing again, on fetching) is acted
  // on once: by its topic and the hash of its envelope, the newest few hundred.
  final Set<String> _seen = {};
  final List<String> _seenOrder = [];
  int _lastId = 0;

  /// Every message the relay hands over, once each.
  Stream<WcDelivery> get deliveries => _deliveries.stream;

  bool get connected => _link != null;

  /// Told when the line goes up or down.
  void Function(bool up)? onLine;

  /// A request's number as WalletConnect's clients make them: the time in milliseconds, three more digits after it.
  int _nextId() {
    final id = _now().millisecondsSinceEpoch * 1000;
    _lastId = id > _lastId ? id : _lastId + 1;
    return _lastId;
  }

  /// Dials the relay where it is not dialled, and asks to hear every topic again. Throws a [WcRelayError] where it
  /// can't.
  Future<void> connect() {
    if (_closed) return Future.error(WcRelayError.offline);
    if (_link != null) return Future.value();
    return _connecting ??= _connect().whenComplete(() => _connecting = null);
  }

  Future<void> _connect() async {
    if (!config.ready) throw WcRelayError.notSetUp;
    final HubLink link;
    try {
      link = await _dial(config.address(WcCrypto.relayToken(seed: _seed, relay: config.url, now: _now())));
    } catch (e) {
      // Reached, and turned away at the door (a project id the relay doesn't know, or an allowlist this app isn't on):
      // not the person's connection, and trying again won't help.
      if (dialProblem(e).contains('not upgraded')) throw const WcRelayError('refused', 'WalletConnect\'s relay turned this build of Uplink away. Its project id may be wrong, or not allowed for this app.');
      throw WcRelayError.offline;
    }
    if (_closed) {
      unawaited(link.close());
      throw WcRelayError.offline;
    }
    _link = link;
    _heard = link.said.listen((data) => _hear(link, data), onError: (_) => _dropped(link), onDone: () => _dropped(link), cancelOnError: true);
    onLine?.call(true);
    if (_topics.isNotEmpty) {
      try {
        final topics = _topics.keys.toList();
        final ids = await _ask('irn_batchSubscribe', {'topics': topics});
        if (ids is List) {
          for (var i = 0; i < topics.length && i < ids.length; i++) {
            if (_topics.containsKey(topics[i]) && ids[i] is String) _topics[topics[i]] = ids[i] as String;
          }
        }
      } on WcRelayError {
        _dropped(link);
        rethrow;
      }
    }
  }

  void _dropped(HubLink link) {
    if (!identical(_link, link)) return;
    _link = null;
    unawaited(_heard?.cancel());
    _heard = null;
    unawaited(link.close().catchError((_) {}));
    // A WebSocket's close code where it gave one: 3000 and the 4000s are the relay refusing this client.
    final code = link is HubLinkEnd ? (link as HubLinkEnd).closeCode : null;
    final error = code != null && (code == 3000 || code == 4010 || code == 4003 || code == 4001) ? WcRelayError('refused', 'WalletConnect\'s relay refused this build of Uplink (code $code).') : WcRelayError.offline;
    final waiting = Map.of(_waiting);
    _waiting.clear();
    for (final w in waiting.values) {
      if (!w.isCompleted) w.completeError(error);
    }
    for (final t in _topics.keys.toList()) {
      _topics[t] = '';
    }
    onLine?.call(false);
  }

  /// Hangs up, and stays hung up.
  Future<void> close() async {
    _closed = true;
    final link = _link;
    if (link != null) _dropped(link);
    await _deliveries.close();
  }

  /// Hangs up; [connect] dials again.
  void hangUp() {
    final link = _link;
    if (link != null) _dropped(link);
  }

  Future<Object?> _ask(String method, Map<String, Object?> params) async {
    final link = _link;
    if (link == null) throw WcRelayError.offline;
    final id = _nextId();
    final done = Completer<Object?>();
    _waiting[id] = done;
    try {
      link.say(jsonEncode({'id': id, 'jsonrpc': '2.0', 'method': method, 'params': params}));
    } catch (_) {
      _waiting.remove(id);
      _dropped(link);
      throw WcRelayError.offline;
    }
    try {
      return await done.future.timeout(answerWithin);
    } on TimeoutException {
      _waiting.remove(id);
      // A relay that has stopped answering is a line that has died without saying so.
      _dropped(link);
      throw const WcRelayError('timeout', 'WalletConnect\'s relay didn\'t answer. Try again.');
    }
  }

  /// Asks to hear [topic], dialling first where needed, and goes on hearing it across every reconnection until
  /// [unsubscribe]. What already waits on the topic is handed over as it comes.
  Future<void> subscribe(String topic) async {
    _topics.putIfAbsent(topic, () => '');
    await connect();
    if ((_topics[topic] ?? '').isNotEmpty) return;
    final id = await _ask('irn_subscribe', {'topic': topic});
    if (_topics.containsKey(topic) && id is String) _topics[topic] = id;
  }

  /// Stops hearing [topic]. Quiet where the relay can't be told: a subscription ends with its connection anyway.
  Future<void> unsubscribe(String topic) async {
    final id = _topics.remove(topic);
    if (id == null || id.isEmpty || _link == null) return;
    try {
      await _ask('irn_unsubscribe', {'topic': topic, 'id': id});
    } on WcRelayError {
      // Nothing to undo.
    }
  }

  /// Leaves [message] (an envelope) on [topic] for [ttl] seconds, as a message of kind [tag]; [prompt] asks the relay
  /// to wake the other side's device where it can. Throws a [WcRelayError] where the relay did not take it.
  Future<void> publish(String topic, String message, {required int tag, required int ttl, bool prompt = false}) async {
    await connect();
    final ok = await _ask('irn_publish', {'topic': topic, 'message': message, 'ttl': ttl, 'prompt': prompt, 'tag': tag});
    if (ok != true) throw const WcRelayError('refused', 'WalletConnect\'s relay didn\'t take the message.');
  }

  /// Hands over whatever waits on the topics heard, where the relay holds something it has not yet given: asked on
  /// coming back to the front, when a wallet may have answered while this app could not listen. Also proves the line
  /// is alive: one that has died is found out here and dialled again by the next [connect].
  Future<void> fetch() async {
    if (_topics.isEmpty) return;
    await connect();
    for (var round = 0; round < 8; round++) {
      final Object? r;
      try {
        r = await _ask('irn_batchFetchMessages', {'topics': _topics.keys.toList()});
      } on WcRelayError catch (e) {
        // A relay that answers, and says it won't do this, has still answered: what it holds comes by the
        // subscriptions alone. Only a line that is down is a failure.
        if (int.tryParse(e.code) != null) return;
        rethrow;
      }
      if (r is! Map) return;
      final list = r['messages'];
      if (list is List) {
        for (final m in list) {
          if (m is Map) _deliver(m);
        }
      }
      if (r['hasMore'] != true) return;
    }
  }

  static final _longId = RegExp(r'"id"\s*:\s*(\d{16,})');

  void _hear(HubLink link, Object data) {
    if (!identical(_link, link) || data is! String) return;
    final Object? j;
    try {
      j = jsonDecode(data);
    } catch (_) {
      return;
    }
    if (j is! Map) return;
    final id = j['id'];
    if (j['method'] is String) {
      // The relay asking something of this client. Its number is said back exactly as it was written: one too long for
      // a whole number here is read from the text itself.
      final said = id is String ? jsonEncode(id) : (id is int ? '$id' : (_longId.firstMatch(data)?.group(1) ?? 'null'));
      try {
        link.say('{"id":$said,"jsonrpc":"2.0","result":true}');
      } catch (_) {}
      if (j['method'] == 'irn_subscription') {
        final params = j['params'];
        final d = params is Map ? params['data'] : null;
        if (d is Map) _deliver(d);
      }
      return;
    }
    // An answer to something asked here, by its number: said back as a number, or as its digits in a string.
    final n = id is int ? id : (id is String ? int.tryParse(id) : null);
    final done = n == null ? null : _waiting.remove(n);
    if (done == null || done.isCompleted) return;
    final error = j['error'];
    if (error is Map) {
      done.completeError(WcRelayError('${error['code'] ?? 'error'}', '${error['message'] ?? 'WalletConnect\'s relay refused that.'}'));
    } else {
      done.complete(j['result']);
    }
  }

  void _deliver(Map d) {
    final topic = d['topic'], message = d['message'], tag = d['tag'];
    if (topic is! String || message is! String || !_topics.containsKey(topic)) return;
    final mark = '$topic:${WcCrypto.hex(sha256.convert(utf8.encode(message)).bytes.sublist(0, 12))}';
    if (!_seen.add(mark)) return;
    _seenOrder.add(mark);
    if (_seenOrder.length > 400) _seen.remove(_seenOrder.removeAt(0));
    if (!_deliveries.isClosed) _deliveries.add(WcDelivery(topic: topic, message: message, tag: tag is int ? tag : null));
  }
}
