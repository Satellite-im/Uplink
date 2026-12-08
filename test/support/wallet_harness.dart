import 'dart:async';
import 'dart:convert';

import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/solana.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_messaging/wallet/wc/curve25519.dart';
import 'package:ghost_messaging/wallet/wc/wc_crypto.dart';
import 'package:ghost_messaging/wallet/wc/wc_relay.dart';

/// Stand-ins for what the Wallet plugin talks to (lib/wallet): WalletConnect's relay, a wallet on the other side of
/// it, a chain's server, and the device's vault. Each keeps to what the real one does as its specification says
/// (specs.walletconnect.com), so the app's own side is exercised end to end with nothing dialled.

/// A project id of the right shape, for a relay that asks for one.
const testProjectId = '0123456789abcdef0123456789abcdef';

const testConfig = WcRelayConfig(projectId: testProjectId, userAgent: 'wc-2/uplink-dart-test/test/test', app: {'origin': 'test'});

/// Two addresses with their checksums in their capitals (EIP-55's own examples).
const mayaAddress = '0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed';
const myAddress = '0xfB6916095ca1df60bB79Ce92cE3Ea74c37c5d359';

/// One party on the relay: a set of topics it hears, and what is done with a message for it.
class RelayParty {
  RelayParty(this.deliver);
  final void Function(String topic, String message, int tag) deliver;
  final Set<String> topics = {};
}

/// WalletConnect's relay, in memory: topics, messages left on them with their kind and how long to hold them, handed
/// to whoever hears the topic (never back to who left them), and held for whoever hears it later.
class FakeWcRelay {
  final List<RelayConn> conns = [];
  final List<String> dialled = [];
  final List<({String topic, int tag, int ttl, bool prompt})> published = [];

  /// Refuses to be dialled.
  bool down = false;

  /// Holds what is published instead of handing it over as it comes: only a fetch gives it (a relay that kept a
  /// message back).
  bool lazy = false;

  /// The number the relay's next request to a client carries. One too long for a 64-bit integer by default, as the
  /// real relay's 19 digits may be.
  String nextRequestId = '9999999999999999901';

  final List<RelayParty> _parties = [];
  final List<({RelayParty from, String topic, String message, int tag})> _held = [];

  Future<HubLink> dial(String url) async {
    if (down) throw StateError('no route');
    dialled.add(url);
    final c = RelayConn(this);
    conns.add(c);
    _parties.add(c.party);
    return c;
  }

  /// A party that is not a WebSocket: the test's wallet.
  RelayParty join(void Function(String topic, String message, int tag) deliver) {
    final p = RelayParty(deliver);
    _parties.add(p);
    return p;
  }

  void _publish(RelayParty from, String topic, String message, int tag) {
    final to = lazy ? const <RelayParty>[] : [for (final p in _parties) if (!identical(p, from) && p.topics.contains(topic)) p];
    if (to.isEmpty) {
      _held.add((from: from, topic: topic, message: message, tag: tag));
      return;
    }
    for (final p in to) {
      p.deliver(topic, message, tag);
    }
  }

  void _subscribed(RelayParty p, String topic) {
    p.topics.add(topic);
    if (lazy) return;
    for (final h in _take(p, [topic])) {
      p.deliver(h.topic, h.message, h.tag);
    }
  }

  List<({RelayParty from, String topic, String message, int tag})> _take(RelayParty p, List<String> topics) {
    final mine = [for (final h in _held) if (!identical(h.from, p) && topics.contains(h.topic)) h];
    _held.removeWhere(mine.contains);
    return mine;
  }

  /// Drops every client's connection, as a network that went away does.
  void dropAll() {
    for (final c in List.of(conns)) {
      c.drop();
    }
  }

  /// How many messages wait for someone to hear their topic.
  int get held => _held.length;
}

/// A client's connection, as the relay's side of it: JSON-RPC in, answers and `irn_subscription` out.
class RelayConn implements HubLink, HubLinkEnd {
  RelayConn(this.relay) {
    party = RelayParty(_deliver);
  }
  final FakeWcRelay relay;
  late final RelayParty party;
  final StreamController<Object> _out = StreamController<Object>();
  bool closed = false;
  int _subs = 0;

  /// What the client answered the relay's own requests with, by the request's number as text.
  final Map<String, String> acks = {};

  @override
  int? closeCode;

  @override
  Stream<Object> get said => _out.stream;

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    relay._parties.remove(party);
    relay.conns.remove(this);
    await _out.close();
  }

  void drop() => unawaited(close());

  void _send(Object j) {
    if (!closed) _out.add(j is String ? j : jsonEncode(j));
  }

  void _deliver(String topic, String message, int tag) {
    final id = relay.nextRequestId;
    relay.nextRequestId = '${BigInt.parse(id) + BigInt.one}';
    // Written by hand, so a number too long for this language's integers goes out as the digits it is.
    _send('{"id":$id,"jsonrpc":"2.0","method":"irn_subscription","params":{"id":"sub","data":${jsonEncode({'topic': topic, 'message': message, 'publishedAt': 1764000000000, 'tag': tag})}}}');
  }

  @override
  void say(Object message) {
    if (closed) throw StateError('closed');
    scheduleMicrotask(() => _heard(message as String));
  }

  void _heard(String text) {
    if (closed) return;
    final j = jsonDecode(text) as Map;
    final method = j['method'];
    if (method == null) {
      // An answer to one of the relay's own requests: kept as it was written.
      final id = RegExp(r'"id"\s*:\s*("?[^,"}]+"?)').firstMatch(text)!.group(1)!;
      acks[id] = text;
      return;
    }
    final p = j['params'] as Map;
    Object? result;
    switch (method) {
      case 'irn_subscribe':
        result = 'sub-${++_subs}';
        _send({'id': j['id'], 'jsonrpc': '2.0', 'result': result});
        relay._subscribed(party, p['topic'] as String);
        return;
      case 'irn_batchSubscribe':
        final topics = (p['topics'] as List).cast<String>();
        _send({'id': j['id'], 'jsonrpc': '2.0', 'result': [for (final _ in topics) 'sub-${++_subs}']});
        for (final t in topics) {
          relay._subscribed(party, t);
        }
        return;
      case 'irn_unsubscribe':
        party.topics.remove(p['topic']);
        result = true;
      case 'irn_publish':
        relay.published.add((topic: p['topic'] as String, tag: p['tag'] as int, ttl: p['ttl'] as int, prompt: p['prompt'] == true));
        _send({'id': j['id'], 'jsonrpc': '2.0', 'result': true});
        relay._publish(party, p['topic'] as String, p['message'] as String, p['tag'] as int);
        return;
      case 'irn_batchFetchMessages':
        final mine = relay._take(party, (p['topics'] as List).cast<String>());
        result = {
          'messages': [for (final h in mine) {'topic': h.topic, 'message': h.message, 'publishedAt': 1764000000000, 'tag': h.tag}],
          'hasMore': false,
        };
      default:
        _send({'id': j['id'], 'jsonrpc': '2.0', 'error': {'code': -32601, 'message': 'no such method'}});
        return;
    }
    _send({'id': j['id'], 'jsonrpc': '2.0', 'result': result});
  }
}

/// A wallet on the other side of the relay, as WalletConnect's own answer a dapp: it is given a pairing's address,
/// reads the proposal, approves or refuses, settles a session with its accounts, and answers what is asked on it.
class FakeWallet {
  FakeWallet(this.relay, {this.accounts = const ['eip155:1:$myAddress', 'eip155:143:$myAddress'], this.name = 'Test Wallet', this.universal = 'https://wallet.example/'}) {
    _party = relay.join(_heard);
  }

  final FakeWcRelay relay;
  final String name;
  final String universal;

  /// The accounts it shares as it approves.
  List<String> accounts;

  /// Whether it approves a proposal: false refuses with WalletConnect's "User rejected.".
  bool approve = true;

  /// The methods it approves on Ethereum's chains as it settles: a wallet from before signing was asked for has
  /// `eth_sendTransaction` alone.
  List<String> methods = const ['eth_sendTransaction', 'personal_sign'];

  /// What it answers a request with, by its method: a result, or a [FakeWalletRefusal]. With none set, a request
  /// waits until [answer] or [refuse].
  Object? Function(String chain, String method, Object? params)? onRequest;

  late final RelayParty _party;
  List<int>? _pairKey;
  String? _pairTopic;
  List<int>? sessionKey;
  String? sessionTopic;

  /// The proposal it was shown, and every request asked of it, newest last.
  Map? proposal;
  final List<({int id, String chain, String method, Object? params, int? expiry})> requests = [];

  /// Whether the app answered the settlement, and whether it said the session was over.
  bool settled = false;
  bool ended = false;
  int extended = 0;

  /// Opens a pairing's address, as scanning its code does.
  void pair(String uri) {
    final u = Uri.parse(uri);
    _pairTopic = u.path.split('@').first;
    _pairKey = WcCrypto.unhex(u.queryParameters['symKey']!);
    relay._subscribed(_party, _pairTopic!);
  }

  void _say(String topic, List<int> key, Object j, int tag) => relay._publish(_party, topic, WcCrypto.seal(key, jsonEncode(j)), tag);

  void _heard(String topic, String message, int tag) {
    if (topic == _pairTopic) {
      final j = jsonDecode(WcCrypto.open(message, symKey: _pairKey)) as Map;
      if (j['method'] != 'wc_sessionPropose') return;
      proposal = j;
      if (!approve) return _say(topic, _pairKey!, {'id': j['id'], 'jsonrpc': '2.0', 'error': {'code': 5000, 'message': 'User rejected.'}}, 1120);
      final private = WcCrypto.randomBytes(32);
      final theirs = WcCrypto.unhex(((j['params'] as Map)['proposer'] as Map)['publicKey'] as String);
      sessionKey = WcCrypto.deriveSymKey(private, theirs);
      sessionTopic = WcCrypto.topicOf(sessionKey!);
      relay._subscribed(_party, sessionTopic!);
      final public = WcCrypto.hex(X25519.publicKey(private));
      _say(topic, _pairKey!, {'id': j['id'], 'jsonrpc': '2.0', 'result': {'relay': {'protocol': 'irn'}, 'responderPublicKey': public}}, 1101);
      _say(sessionTopic!, sessionKey!, {
        'id': 1764000000000111,
        'jsonrpc': '2.0',
        'method': 'wc_sessionSettle',
        'params': {
          'relay': {'protocol': 'irn'},
          'controller': {
            'publicKey': public,
            'metadata': {'name': name, 'description': 'A wallet for tests', 'url': 'https://wallet.example', 'icons': ['https://wallet.example/icon.png'], 'redirect': {'native': 'testwallet://', 'universal': universal}},
          },
          'namespaces': {
            'eip155': {'accounts': accounts, 'methods': methods, 'events': ['chainChanged', 'accountsChanged']},
          },
          'expiry': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 604800,
        },
      }, 1102);
      return;
    }
    if (topic != sessionTopic) return;
    final j = jsonDecode(WcCrypto.open(message, symKey: sessionKey)) as Map;
    final id = j['id'] as int;
    switch (j['method']) {
      case null:
        if (id == 1764000000000111 && j['result'] == true) settled = true;
      case 'wc_sessionRequest':
        final p = j['params'] as Map, r = p['request'] as Map;
        requests.add((id: id, chain: p['chainId'] as String, method: r['method'] as String, params: r['params'], expiry: r['expiryTimestamp'] as int?));
        final handler = onRequest;
        if (handler == null) return;
        final said = handler(p['chainId'] as String, r['method'] as String, r['params']);
        said is FakeWalletRefusal ? refuse(id, said.code, said.message) : answer(id, said);
      case 'wc_sessionDelete':
        ended = true;
        _say(topic, sessionKey!, {'id': id, 'jsonrpc': '2.0', 'result': true}, 1113);
      case 'wc_sessionExtend':
        extended++;
        _say(topic, sessionKey!, {'id': id, 'jsonrpc': '2.0', 'result': true}, 1107);
    }
  }

  /// Approves request [id] with [result] (a transfer's hash).
  void answer(int id, Object? result) => _say(sessionTopic!, sessionKey!, {'id': id, 'jsonrpc': '2.0', 'result': result}, 1109);

  /// Refuses request [id].
  void refuse(int id, [int code = 5000, String message = 'User rejected.']) => _say(sessionTopic!, sessionKey!, {'id': id, 'jsonrpc': '2.0', 'error': {'code': code, 'message': message}}, 1109);

  /// Says something of the session, as a wallet does by itself: 'wc_sessionDelete', 'wc_sessionUpdate', ...
  void tell(String method, Object? params) => _say(sessionTopic!, sessionKey!, {'id': DateTime.now().microsecondsSinceEpoch, 'jsonrpc': '2.0', 'method': method, 'params': params}, 1100);
}

class FakeWalletRefusal {
  const FakeWalletRefusal([this.code = 5000, this.message = 'User rejected.']);
  final int code;
  final String message;
}

/// A vault in memory.
class MemoryVault implements WalletVault {
  String? kept;
  int writes = 0;
  @override
  Future<String?> read() async => kept;
  @override
  Future<void> write(String value) async {
    kept = value;
    writes++;
  }
}

/// A chain's server, in memory: the transfers it has, each with what became of it, and how far the chain has got.
class FakeChain {
  FakeChain(this.chain);
  final WalletChain chain;

  /// The newest block's number.
  int head = 1000;

  /// It answers nothing.
  bool down = false;
  final Map<String, ({String from, String? to, BigInt value, int? block, bool ok})> txs = {};

  /// The events each transfer left, by its hash: a token transfer's Transfer event.
  final Map<String, List<Map<String, Object?>>> logs = {};

  /// What each address holds of each token, by the token's contract and then the address, both in lower case.
  final Map<String, Map<String, BigInt>> tokens = {};
  final Map<String, BigInt> balances = {};
  final Set<String> contracts = {};
  final List<String> asked = [];

  /// What a call tracer says of each transfer, by its hash: its tree of calls. A hash with none here, the server has
  /// no tracer for.
  final Map<String, Map<String, Object?>> traces = {};

  /// A smart account's payment, as MetaMask sends one on Monad: a relayer's call, carrying no coin, to the delegation
  /// manager, which calls the account, which pays [value] to [to]. [failed] makes the account's call fail.
  void putSmart(String hash, {required String to, required BigInt value, int? block, bool failed = false}) {
    const manager = '0xdb9b1e94b5b69df7e401ddbede43491141047db3', relayer = '0xb01caea8c6c47bbf4f4b4c5080ca642043359c2e';
    txs[hash] = (from: relayer, to: manager, value: BigInt.zero, block: block, ok: true);
    traces[hash] = {
      'type': 'CALL', 'from': relayer, 'to': manager, 'value': '0x0',
      'calls': [
        {'type': 'STATICCALL', 'from': manager, 'to': '0x04658b29f6b82ed55274221a06fc97d318e25416'},
        {
          'type': 'CALL', 'from': manager, 'to': myAddress.toLowerCase(), 'value': '0x0',
          if (failed) 'error': 'execution reverted',
          'calls': [
            {'type': 'CALL', 'from': myAddress.toLowerCase(), 'to': to.toLowerCase(), 'value': hexQuantity(value)},
          ],
        },
      ],
    };
  }

  /// A transfer in block [block] (null: sent and in no block yet), gone through unless [ok] is false.
  void put(String hash, {required String? to, required BigInt value, String from = myAddress, int? block, bool ok = true}) => txs[hash] = (from: from, to: to, value: value, block: block, ok: ok);

  /// A token transfer of [value] of the token at [contract] to [to], as a wallet sends one: a call to the contract,
  /// carrying no coin, whose receipt holds the contract's Transfer event. [event] false leaves the event out (a call
  /// that moved nothing); [eventTo] and [eventValue] make it say something else.
  void putToken(String hash, {required String contract, required String to, required BigInt value, String from = myAddress, int? block, bool ok = true, bool event = true, String? eventTo, BigInt? eventValue}) {
    txs[hash] = (from: from, to: contract, value: BigInt.zero, block: block, ok: ok);
    logs[hash] = [
      if (event)
        {
          'address': contract.toLowerCase(),
          'topics': [erc20TransferTopic, addressWord(from), addressWord(eventTo ?? to)],
          'data': '0x${(eventValue ?? value).toRadixString(16).padLeft(64, '0')}',
        },
    ];
  }

  Future<({int status, String body})> post(Uri url, String body) async {
    if (down) throw StateError('unreachable');
    final j = jsonDecode(body) as Map;
    final method = j['method'] as String, params = j['params'] as List;
    asked.add(method);
    Object? result;
    switch (method) {
      case 'eth_blockNumber':
        result = '0x${head.toRadixString(16)}';
      case 'eth_getTransactionByHash':
        final t = txs[params[0]];
        result = t == null ? null : {'from': t.from, 'to': t.to, 'value': hexQuantity(t.value), 'blockNumber': t.block == null ? null : '0x${t.block!.toRadixString(16)}'};
      case 'eth_getTransactionReceipt':
        final t = txs[params[0]];
        result = t?.block == null ? null : {'status': t!.ok ? '0x1' : '0x0', 'blockNumber': '0x${t.block!.toRadixString(16)}', 'logs': logs[params[0]] ?? const []};
      case 'eth_getBalance':
        result = hexQuantity(balances[(params[0] as String).toLowerCase()] ?? BigInt.zero);
      case 'eth_call':
        final call = params[0] as Map;
        final data = call['data'] as String;
        if (!data.startsWith('0x70a08231')) return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': j['id'], 'error': {'code': 3, 'message': 'execution reverted'}}));
        final owner = '0x${data.substring(data.length - 40)}';
        result = hexQuantity(tokens[(call['to'] as String).toLowerCase()]?[owner.toLowerCase()] ?? BigInt.zero);
      case 'eth_getCode':
        result = contracts.contains((params[0] as String).toLowerCase()) ? '0x6080' : '0x';
      case 'debug_traceTransaction' when traces.containsKey(params[0]):
        result = traces[params[0]];
      default:
        return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': j['id'], 'error': {'code': -32601, 'message': 'no such method'}}));
    }
    return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': j['id'], 'result': result}));
  }

  ChainRpc get rpc => ChainRpc(chain, post: post);
}

/// A hash for a test's transfer: "0x" and the digit [n] 64 times.
String txHash(int n) => '0x${'$n' * 64}';

// --- Solana (test/wallet_solana_test.dart, the panel's Solana shot) ---------------------------------------------------

const mySol = 'Dz9e2cM3pKnSGGRtEhWyZ6RbtJ2Fq6m2hUHyHNPxB9jq';
const mayaSol = '5Q544fKrFoe6tsEbD7S8EmxGTJYAKtTVhAW5Q5pge4j1';
final blockhash = base58Encode(List.filled(32, 9));
String sig(int n) => base58Encode(List.filled(64, n));

/// A Solana server for a test: the transfers it has, by signature, and which are finalized.
class FakeSolana {
  final Map<String, Map<String, Object?>> txs = {};
  final Set<String> finalized = {};
  final Map<String, int> lamports = {};
  final Map<String, String> tokenAccounts = {};
  final List<String> sent = [];

  void put(String signature, {String from = mySol, String? to, BigInt? lamportsTo, String? owner, String? mint, BigInt? tokens, bool ok = true}) {
    txs[signature] = {
      'meta': {
        'err': ok ? null : {'InstructionError': [0, 'Custom']},
        'preBalances': [100000000, 5],
        'postBalances': [100000000 - (lamportsTo?.toInt() ?? 0) - 5000, 5 + (lamportsTo?.toInt() ?? 0)],
        'preTokenBalances': const [],
        'postTokenBalances': [
          if (owner != null) {'accountIndex': 1, 'mint': mint, 'owner': owner, 'uiTokenAmount': {'amount': '$tokens', 'decimals': 6}},
        ],
      },
      'transaction': {
        'message': {
          'accountKeys': [
            {'pubkey': from, 'signer': true, 'writable': true},
            {'pubkey': to ?? 'Other1111111111111111111111111111111111111', 'signer': false, 'writable': true},
          ],
        },
      },
    };
  }

  Future<({int status, String body})> post(Uri url, String body) async {
    final j = jsonDecode(body) as Map;
    final params = j['params'] as List;
    Object? result;
    switch (j['method']) {
      case 'getLatestBlockhash':
        result = {'value': {'blockhash': blockhash, 'lastValidBlockHeight': 1}};
      case 'getTransaction':
        result = txs[params[0]];
      case 'getSignatureStatuses':
        final s = (params[0] as List).single as String;
        result = {'value': [txs.containsKey(s) ? {'confirmationStatus': finalized.contains(s) ? 'finalized' : 'confirmed'} : null]};
      case 'getBalance':
        result = {'value': lamports[params[0]] ?? 0};
      case 'getAccountInfo':
        final amount = tokenAccounts[params[0]];
        result = {'value': amount == null ? null : {'data': {'parsed': {'info': {'tokenAmount': {'amount': amount}}}}}};
      case 'sendTransaction':
        sent.add(params[0] as String);
        result = sig(7);
      default:
        return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'error': {'code': -32601, 'message': 'no such method'}}));
    }
    return (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}));
  }

  ChainRpc get rpc => ChainRpc(WalletChain.solana, post: post);
}
