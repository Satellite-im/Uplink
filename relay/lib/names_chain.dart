import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'eip712.dart';
import 'keccak.dart';
import 'move.dart';
import 'p256.dart';
import 'secp256k1.dart';
import 'sha256.dart';
import 'stardust_v2.dart';

/// Usernames as records on the chain (Matt, 2026-12-10: "Anyone could look up a username's owner without trusting the
/// relay"; the app's docs/onchain_usernames.md). The contract is the app's contracts/stardust/src/UplinkNames.sol: a
/// username's hash to the identity's P-256 key, changed only with that key's own signature. This relay keeps its rules
/// and pays the gas, from the contract's `registrar`: a key of its own ([NamesChainConfig.registrarKey]), or Stardust
/// v2's payer key where none is given, which only a testnet takes:
///
/// - **A claim** goes on the chain once the name has been held here [NamesChainConfig.holdDays] (Matt's choice: 7). The
///   app is told it may (`name`'s `chain.ready`), signs [signedBytes] with its identity key and says
///   `{"dir": "name-chain", "op": "claim", "deadline", "sig"}`. The signature is checked here exactly as the contract
///   checks it, then the claim is tried as a call ([NamesChainRpc.call], from the payer: nothing is sent that would
///   fail and burn gas) and sent.
/// - **A release** of a name on the chain needs the holder's release signature (`chain: {deadline, sig}` with
///   `release`, or with `claim` of another name): without it this relay would give out a name the chain still gives to
///   someone else, and the chain wins (Matt's choice). Sent the same way; anyone may send one, the payer does here.
/// - **A move** to new keys goes on the chain as it settles (the hub's onSettled: the 24 hours over with no contest, or
///   a contest given up to one claimant), with the `ghost-move v1` statement the app made, which the contract checks.
///
/// What is kept (`names_chain.json`): what was sent and how it ended, and the names this relay knows are on the chain
/// (`on`: name hash → hub id), told in `whois` as a hint only; the app reads the chain itself. A name, a number or an
/// account is never on the chain or in this file, only hashes and hub ids, as handles.json.
class NamesChain {
  NamesChain({required this.config, required this.rpc, required this.payer, this.dataDir, DateTime Function()? now, this.say})
    : _now = now ?? DateTime.now;

  final NamesChainConfig config;
  final NamesChainRpc rpc;
  final StardustSend payer;
  final Directory? dataDir;
  final DateTime Function() _now;

  /// Tells a connected identity how its write ended: `{"dir": "name-chain", op, state, tx?, err?}`.
  void Function(String id, Map<String, Object?> what)? say;

  static const claimOp = 1, releaseOp = 2;
  static const words = 'ghost-name-chain v1\n';

  /// How long an asked status is kept before the chain is read again, and how long a sent transaction is waited for
  /// before it is sent again.
  static const statusLife = Duration(minutes: 10);
  static const resendAfter = Duration(minutes: 3);

  /// The most times a write that couldn't yet go (a move whose earlier hop isn't mined, an RPC down) is tried.
  static const mostTries = 40;

  final List<_Write> _writes = [];
  final Map<String, String> _on = {};
  final Map<String, ({NameStatus status, DateTime at})> _status = {};
  // When each write was let through, by identity and in all, for the day's caps ([_room]). Kept in names_chain.json
  // since the audit of 2026-12-11 (L18): in memory alone, every restart gave each identity three more transactions at
  // the payer's cost and started the 2000 again.
  final Map<String, List<DateTime>> _byId = {};
  final List<DateTime> _all = [];

  /// Identities with a [write] being looked at now: a second from the same one is `busy` (L18).
  final Set<String> _writing = {};

  /// When each identity last had the chain read for a write whose signature could not be checked first ([write]).
  final Map<String, List<DateTime>> _unproven = {};

  /// How many such reads an identity may have in an hour. An app asks `name` (which keeps the nonce here ten minutes)
  /// and then signs, so its signature is checked with no read at all; one that signs later than that, or after
  /// another relay wrote for it, is the rare honest case, a few times a day at the very most.
  static const unprovenAnHour = 6;
  Timer? _timer;
  Future<void>? _ticking;

  // --- the bytes ----------------------------------------------------------------------------------------------------

  /// What a claim or release signs, as UplinkNames.signedBytes lays it out: the words, the chain id (32 bytes), the
  /// contract (20), the op (1), the name hash (32), the compressed key (33), the nonce (8) and the deadline (8). Held to
  /// test/vectors/name_chain_v1.json.
  static Uint8List signedBytes({required int chainId, required String contract, required int op, required List<int> nameKey, required List<int> key, required int nonce, required int deadline}) =>
      (BytesBuilder()
            ..add(utf8.encode(words))
            ..add(Eip712.uintWord(BigInt.from(chainId)))
            ..add(Eip712.addressBytes(contract))
            ..addByte(op)
            ..add(nameKey)
            ..add(key)
            ..add(_u64(nonce))
            ..add(_u64(deadline)))
          .toBytes();

  static List<int> _u64(int v) => (ByteData(8)..setUint64(0, v)).buffer.asUint8List();

  /// Whether [sig] (r then s, 64 bytes) is [key]'s over these bytes: what the contract checks, either s.
  bool signed({required int op, required List<int> nameKey, required List<int> key, required int nonce, required int deadline, required List<int> sig}) =>
      P256.verify(key, signedBytes(chainId: config.chainId, contract: config.contract, op: op, nameKey: nameKey, key: key, nonce: nonce, deadline: deadline), sig);

  // --- the calls ----------------------------------------------------------------------------------------------------

  static List<int> _sel(String s) => keccak256(utf8.encode(s)).sublist(0, 4);
  static final claimSel = _sel('claim(bytes32,bytes32,bytes32,uint64,bytes32,bytes32)');
  static final releaseSel = _sel('release(bytes32,bytes32,uint64,bytes32,bytes32)');
  static final moveSel = _sel('move((bytes16,bytes32,bytes32,bytes16,bytes32,bytes32,uint64,bytes,bytes32,bytes32,bytes32,bytes32))');
  static final holderOfSel = _sel('holderOf(bytes32)');
  static final nonceOfSel = _sel('nonceOf(bytes16)');

  static List<int> _left(List<int> b) => [...b, ...List.filled(32 - b.length, 0)];
  static List<int> _word(int v) => Eip712.uintWord(BigInt.from(v));

  /// `claim(nameKey, x, y, deadline, r, s)`.
  static List<int> claimCall(List<int> nameKey, List<int> key, int deadline, List<int> sig) {
    final xy = P256.uncompressed(key)!;
    return [...claimSel, ...nameKey, ...xy, ..._word(deadline), ...sig];
  }

  /// `release(nameKey, y, deadline, r, s)`.
  static List<int> releaseCall(List<int> nameKey, List<int> key, int deadline, List<int> sig) {
    final xy = P256.uncompressed(key)!;
    return [...releaseSel, ...nameKey, ...xy.sublist(32), ..._word(deadline), ...sig];
  }

  /// `move(Move)`: the statement's fields, each key whole, the device id as bytes at the tuple's end.
  static List<int> moveCall(MoveStatement m) {
    final ok = P256.uncompressed(m.ok)!, nk = P256.uncompressed(m.nk)!;
    final d = ascii.encode(m.d);
    return [
      ...moveSel,
      ..._word(32),
      ..._left(Eip712.unhex(m.o)), ...ok,
      ..._left(Eip712.unhex(m.n)), ...nk,
      ..._word(m.t),
      ..._word(12 * 32),
      ...m.so, ...m.sn,
      ..._word(d.length), ...d, ...List.filled((32 - d.length % 32) % 32, 0),
    ];
  }

  // --- what the chain says --------------------------------------------------------------------------------------------

  /// What the chain says of [id] and the name hash [nameKey] it holds here: whether it holds it there, the nonce its
  /// next signature signs, and whether a write of its is on the way. Kept [statusLife]; null where the chain couldn't
  /// be read.
  Future<NameStatus?> statusOf(String id, String nameKey, {bool fresh = false}) async {
    final kept = _status[id];
    if (!fresh && kept != null && kept.status.nameKey == nameKey && _now().difference(kept.at) < statusLife) return kept.status;
    final holder = await rpc.call(payer.address, config.contract, [...holderOfSel, ...Eip712.unhex(nameKey)]);
    final nonce = await rpc.call(payer.address, config.contract, [...nonceOfSel, ..._left(Eip712.unhex(id))]);
    if (holder.data == null || nonce.data == null) return null;
    final String? holds;
    final int n;
    try {
      final h = Eip712.unhex(holder.data!);
      holds = h.length >= 96 && h.sublist(32, 48).any((b) => b != 0) ? Eip712.hex0x(h.sublist(32, 48)).substring(2) : null;
      n = BigInt.parse(nonce.data!.substring(2), radix: 16).toInt();
    } catch (_) {
      return null;
    }
    if (holds == null) {
      if (_on[nameKey] != null) _forget(nameKey);
    } else {
      _on[nameKey] = holds;
    }
    final status = NameStatus(nameKey: nameKey, on: holds == id, other: holds != null && holds != id, nonce: n, pending: _pendingFor(id) != null);
    _status[id] = (status: status, at: _now());
    return status;
  }

  /// Whether this relay knows [nameKey] to be on the chain: a hint for `whois`.
  bool knownOn(String nameKey) => _on.containsKey(nameKey);

  /// Whether [id] holds a name here this relay knows to be on the chain under it.
  bool onChainFor(String id, String nameKey) => _on[nameKey] == id;

  _Write? _pendingFor(String id) {
    for (final w in _writes) {
      if (w.id == id && !w.ended) return w;
    }
    return null;
  }

  // --- writes ---------------------------------------------------------------------------------------------------------

  /// Whether [id] may have another write sent today: [NamesChainConfig.perIdADay] of its own, [NamesChainConfig.aDay]
  /// for everyone.
  bool _room(String id) {
    final now = _now();
    final cutoff = now.subtract(const Duration(days: 1));
    _all.removeWhere((t) => t.isBefore(cutoff));
    final mine = _byId[id] ??= [];
    mine.removeWhere((t) => t.isBefore(cutoff));
    if (mine.length >= config.perIdADay || _all.length >= config.aDay) return false;
    mine.add(now);
    _all.add(now);
    return true;
  }

  /// A claim or release [id] signed for [nameKey] with its key [key] (33 bytes): checked against the nonce the chain
  /// says and sent. Null where it is on its way; else why not: `chain` (the chain couldn't be read), `signature`,
  /// `deadline`, `busy` (one is on its way already), `limit`, `held` (a claim of a name the chain gives it already),
  /// `taken` (a claim of a name the chain gives another), `not-held` (a release of a name the chain doesn't give it).
  Future<String?> write(String id, int op, String nameKey, List<int> key, int deadline, List<int> sig) async {
    final now = _now().millisecondsSinceEpoch ~/ 1000;
    if (deadline <= now + 60 || deadline > now + 7 * 86400) return 'deadline';
    // One at a time for an identity, said before anything is waited for: two of the same claim said at once both
    // passed this look, both were sent, and the second reverted at the payer's cost (audit of 2026-12-11, L18).
    if (_pendingFor(id) != null || !_writing.add(id)) return 'busy';
    try {
      final nk = Eip712.unhex(nameKey);
      // The signature is checked before the chain is read, against the nonce last read for this identity (what
      // `name` told the app, which it then signed). Before (L18) every write, signed or not, cost two reads of the
      // chain first. Where no nonce is kept here, or the signature isn't over the kept one (the nonce moved on:
      // another relay wrote for it), only the chain can say, and an identity gets [unprovenAnHour] such reads.
      final kept = _status[id];
      final proven = kept != null && kept.status.nameKey == nameKey && signed(op: op, nameKey: nk, key: key, nonce: kept.status.nonce, deadline: deadline, sig: sig);
      if (!proven) {
        final at = _now();
        final reads = _unproven[id] ??= [];
        reads.removeWhere((t) => at.difference(t) >= const Duration(hours: 1));
        if (reads.length >= unprovenAnHour) return 'signature';
        reads.add(at);
        if (_unproven.length > 20000) _unproven.remove(_unproven.keys.first);
      }
      final status = await statusOf(id, nameKey, fresh: true);
      if (status == null) return 'chain';
      if (op == claimOp && status.on) return 'held';
      if (op == claimOp && status.other) return 'taken';
      if (op == releaseOp && !status.on) return 'not-held';
      if (!signed(op: op, nameKey: nk, key: key, nonce: status.nonce, deadline: deadline, sig: sig)) return 'signature';
      if (_pendingFor(id) != null) return 'busy';
      if (!_room(id)) return 'limit';
      final call = op == claimOp ? claimCall(nk, key, deadline, sig) : releaseCall(nk, key, deadline, sig);
      _add(_Write(kind: op == claimOp ? 'claim' : 'release', id: id, nameKey: nameKey, call: Eip712.hex0x(call), at: _now().millisecondsSinceEpoch, gas: op == claimOp ? config.claimGas : config.releaseGas));
      _status.remove(id);
      return null;
    } finally {
      _writing.remove(id);
    }
  }

  /// A move settled here: its statement goes on the chain, where the old id holds a name there (the call tried first
  /// says so; one that holds none is dropped).
  void settled(MoveStatement m) {
    if (_writes.any((w) => w.kind == 'move' && w.id == m.o)) return;
    _add(_Write(kind: 'move', id: m.o, to: m.n, nameKey: '', call: Eip712.hex0x(moveCall(m)), at: _now().millisecondsSinceEpoch, gas: config.moveGas));
  }

  void _add(_Write w) {
    _writes.add(w);
    save();
    unawaited(tick());
  }

  /// Sends what waits and reads the receipts of what was sent; one at a time.
  Future<void> tick() => _ticking ??= _tick().whenComplete(() => _ticking = null);

  Future<void> _tick() async {
    final now = _now().millisecondsSinceEpoch;
    for (final w in _writes.where((w) => !w.ended).toList()) {
      if (w.tx != null) {
        final r = await rpc.receipt(w.tx!);
        if (r == 1) {
          _done(w);
          continue;
        }
        if (r == 0) {
          _failed(w, 'reverted');
          continue;
        }
        if (now - w.sentAt < resendAfter.inMilliseconds) continue;
      }
      if (w.retryAt > now) continue;
      // Tried as a call from the payer first: a write the contract would refuse is never sent (Monad bills a reverted
      // transaction's whole gas limit).
      final tried = await rpc.call(payer.address, config.contract, Eip712.unhex(w.call));
      if (tried.data == null) {
        final why = tried.revert;
        if (why != null && w.tx == null) {
          // A move whose earlier hop isn't on the chain yet is tried again later; anything else refused is over.
          if (w.kind == 'move' && w.tries < mostTries && _waitingOnEarlier(w)) {
            w.tries++;
            w.retryAt = now + 60000;
            continue;
          }
          _failed(w, why);
          continue;
        }
        // The RPC couldn't be asked, or a sent one went through meanwhile (its receipt is read next time).
        if (++w.tries >= mostTries) _failed(w, 'chain');
        w.retryAt = now + 60000;
        continue;
      }
      final tx = await payer.send(config.contract, Eip712.unhex(w.call), w.gas);
      if (tx == null) {
        if (++w.tries >= mostTries) _failed(w, 'send');
        w.retryAt = now + 60000;
        continue;
      }
      w
        ..tx = tx
        ..sentAt = now
        ..state = 'sent';
      say?.call(w.id, {'dir': 'name-chain', 'op': w.kind, 'state': 'sent', 'tx': tx});
    }
    _trim();
    save();
  }

  /// Whether the move [w] waits on another move to its old id that is still on its way.
  bool _waitingOnEarlier(_Write w) => _writes.any((o) => o.kind == 'move' && o.to == w.id && !o.ended);

  void _done(_Write w) {
    w.state = 'done';
    switch (w.kind) {
      case 'claim':
        _on.removeWhere((k, v) => v == w.id);
        _on[w.nameKey] = w.id;
      case 'release':
        _forget(w.nameKey);
      case 'move':
        for (final e in _on.entries.toList()) {
          if (e.value == w.id) _on[e.key] = w.to!;
        }
    }
    _status.remove(w.id);
    if (w.to != null) _status.remove(w.to);
    final who = w.kind == 'move' ? w.to! : w.id;
    say?.call(who, {'dir': 'name-chain', 'op': w.kind, 'state': 'done', 'tx': w.tx});
  }

  void _failed(_Write w, String why) {
    w
      ..state = 'failed'
      ..err = why;
    _status.remove(w.id);
    stderr.writeln('names chain: a ${w.kind} for ${w.id.substring(0, min(6, w.id.length))} failed: $why');
    say?.call(w.kind == 'move' ? w.to! : w.id, {'dir': 'name-chain', 'op': w.kind, 'state': 'failed', 'err': why});
  }

  void _forget(String nameKey) => _on.remove(nameKey);

  /// Ended writes are kept a week, for a look at what happened.
  void _trim() {
    final cutoff = _now().millisecondsSinceEpoch - const Duration(days: 7).inMilliseconds;
    _writes.removeWhere((w) => w.ended && w.at < cutoff);
  }

  /// Every write, for a test or the admin.
  List<Map<String, Object?>> get writes => [for (final w in _writes) w.toJson()];

  // --- kept -----------------------------------------------------------------------------------------------------------

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/names_chain.json');

  void load() {
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map;
      _writes
        ..clear()
        ..addAll([for (final w in (j['writes'] as List? ?? const [])) _Write.fromJson(w as Map)]);
      _on
        ..clear()
        ..addAll((j['on'] as Map? ?? const {}).cast<String, String>());
      // The day's caps (L18); a file from before has none, and starts as it always did.
      final cutoff = _now().subtract(const Duration(days: 1));
      _all.clear();
      _byId.clear();
      final sent = j['sent'];
      if (sent is Map) {
        for (final e in sent.entries) {
          final times = [for (final t in (e.value is List ? e.value as List : const [])) if (t is int) DateTime.fromMillisecondsSinceEpoch(t)].where((t) => !t.isBefore(cutoff)).toList();
          if (e.key is String && times.isNotEmpty) _byId[e.key as String] = times;
          _all.addAll(times);
        }
        _all.sort();
      }
    } catch (e) {
      stderr.writeln('names chain: names_chain.json unreadable: $e');
    }
  }

  void save() {
    final f = _file;
    if (f == null) return;
    final tmp = File('${f.path}.tmp');
    // `sent`: when each identity's writes of the last day were let through (the caps; all of them together are the
    // whole day's). A build from before reads `writes` and `on` and leaves this be.
    final cutoff = _now().subtract(const Duration(days: 1));
    final sent = {for (final e in _byId.entries) if (e.value.any((t) => !t.isBefore(cutoff))) e.key: [for (final t in e.value) if (!t.isBefore(cutoff)) t.millisecondsSinceEpoch]};
    tmp.writeAsStringSync(jsonEncode({'writes': writes, 'on': _on, 'sent': sent}));
    tmp.renameSync(f.path);
  }

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// What `name` says of the chain to the app: the contract, whether the name is on it, the nonce to sign, and whether
  /// it may be put there now (held [NamesChainConfig.holdDays], not there, nothing on its way). Null where the chain
  /// couldn't be read.
  Future<Map<String, Object?>?> said(String id, String nameKey, DateTime? heldSince) async {
    final s = await statusOf(id, nameKey);
    if (s == null) return null;
    final old = heldSince != null && _now().difference(heldSince) >= Duration(days: config.holdDays);
    return {
      'chainId': config.chainId,
      'contract': config.contract,
      'on': s.on,
      if (s.other) 'other': true,
      'nonce': s.nonce,
      'ready': old && !s.on && !s.other && !s.pending,
      if (s.pending) 'pending': true,
    };
  }
}

/// What the chain says of an identity's name: [on] it holds it there, [other] another does, [nonce] its next one.
class NameStatus {
  const NameStatus({required this.nameKey, required this.on, required this.other, required this.nonce, required this.pending});
  final String nameKey;
  final bool on, other, pending;
  final int nonce;
}

/// One write: [kind] claim, release or move; [id] the identity it is for (a move's old id), [to] a move's new id;
/// [state] waiting, sent, done or failed.
class _Write {
  _Write({required this.kind, required this.id, required this.nameKey, required this.call, required this.at, required this.gas, this.to});
  final String kind, id, nameKey, call;
  final String? to;
  final int at, gas;
  String state = 'waiting';
  String? tx, err;
  int sentAt = 0, retryAt = 0, tries = 0;

  bool get ended => state == 'done' || state == 'failed';

  Map<String, Object?> toJson() => {
    'kind': kind, 'id': id, 'to': ?to, 'nameKey': nameKey, 'call': call, 'at': at, 'gas': gas,
    'state': state, 'tx': ?tx, 'err': ?err, 'sentAt': sentAt, 'retryAt': retryAt, 'tries': tries,
  };

  factory _Write.fromJson(Map j) => _Write(
    kind: j['kind'] as String,
    id: j['id'] as String,
    to: j['to'] as String?,
    nameKey: j['nameKey'] as String,
    call: j['call'] as String,
    at: (j['at'] as num).toInt(),
    gas: (j['gas'] as num).toInt(),
  )
    ..state = j['state'] as String
    ..tx = j['tx'] as String?
    ..err = j['err'] as String?
    ..sentAt = (j['sentAt'] as num?)?.toInt() ?? 0
    ..retryAt = (j['retryAt'] as num?)?.toInt() ?? 0
    ..tries = (j['tries'] as num?)?.toInt() ?? 0;
}

/// What a write's try and its receipt read of the chain.
abstract class NamesChainRpc {
  /// `eth_call` from [from] to [to] with [data]: its answer (`data`, hex), or `revert` (its error data or message)
  /// where the contract refused, or neither where no RPC could be asked.
  Future<({String? data, String? revert})> call(String from, String to, List<int> data);

  /// A transaction's receipt: 1 where it went through, 0 where it reverted, null where there is none yet.
  Future<int?> receipt(String tx);
}

/// The chain over JSON-RPC: the first of [urls] that answers.
class RpcNamesChain implements NamesChainRpc {
  RpcNamesChain(this.urls, {Future<Map?> Function(String url, Map<String, Object?> body)? post}) : _post = post ?? _defaultPost;
  final List<String> urls;
  final Future<Map?> Function(String url, Map<String, Object?> body) _post;
  int _n = 0;

  static Future<Map?> _defaultPost(String url, Map<String, Object?> body) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await http.postUrl(Uri.parse(url)).timeout(const Duration(seconds: 10));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (text.length > 1 << 20) return null;
      final j = jsonDecode(text);
      return j is Map ? j : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  @override
  Future<({String? data, String? revert})> call(String from, String to, List<int> data) async {
    for (final url in urls) {
      final j = await _post(url, {
        'jsonrpc': '2.0',
        'id': ++_n,
        'method': 'eth_call',
        'params': [
          {'from': from, 'to': to, 'data': Eip712.hex0x(data)},
          'latest',
        ],
      });
      if (j == null) continue;
      final r = j['result'];
      if (r is String) return (data: r, revert: null);
      final e = j['error'];
      if (e is Map) {
        final msg = '${e['message'] ?? ''}'.toLowerCase();
        // An execution revert is the contract's answer; anything else (rate limits, the node) is no answer.
        if (msg.contains('revert') || e['data'] is String) return (data: null, revert: e['data'] is String ? e['data'] as String : msg);
      }
    }
    return (data: null, revert: null);
  }

  @override
  Future<int?> receipt(String tx) async {
    for (final url in urls) {
      final j = await _post(url, {'jsonrpc': '2.0', 'id': ++_n, 'method': 'eth_getTransactionReceipt', 'params': [tx]});
      final r = j?['result'];
      if (r is Map && r['status'] is String) return int.tryParse((r['status'] as String).substring(2), radix: 16);
    }
    return null;
  }
}

/// Where the contract is and the rules: from the environment where `GHOST_NAMES_CHAIN_CONTRACT` is set and Stardust
/// v2 is on (its chain and RPCs are used); null otherwise, and names stay off the chain. What sends is the key in
/// `GHOST_NAMES_REGISTRAR_KEY_FILE`, else v2's payer key. On Monad's main network it must be a key of its own (Matt,
/// 2026-12-11; the contracts' audit, M3): without one, or with one that is the payer's or the signer's, names stay off.
class NamesChainConfig {
  NamesChainConfig({
    required this.chainId,
    required this.rpc,
    required String contract,
    this.holdDays = 7,
    this.perIdADay = 3,
    this.aDay = 2000,
    this.claimGas = 400000,
    this.releaseGas = 250000,
    this.moveGas = 500000,
    this.registrarKey,
  }) : contract = contract.toLowerCase();

  final int chainId;
  final List<String> rpc;
  final String contract;

  /// How long a name is held here before it may go on the chain (Matt's choice, 2026-12-10: 7 days); how many writes
  /// one identity, and everyone, may have sent in a day.
  final int holdDays, perIdADay, aDay;

  /// The gas each is given. Monad bills the whole limit, so these come down to what a testnet run takes.
  final int claimGas, releaseGas, moveGas;

  /// The registrar's own key; null where v2's payer sends for it.
  final List<int>? registrarKey;

  /// Monad's main network.
  static const mainnet = 143;

  static NamesChainConfig? from(Map<String, String> env, StardustV2Config? v2) {
    if (v2 == null) return null;
    final contract = (env['GHOST_NAMES_CHAIN_CONTRACT'] ?? '').trim();
    if (!Eip712.isAddress(contract)) return null;
    final keyFile = (env['GHOST_NAMES_REGISTRAR_KEY_FILE'] ?? '').trim();
    List<int>? key;
    if (keyFile.isNotEmpty) {
      // Asked for and not readable: off, never another key in its place.
      try {
        key = Eip712.unhex(File(keyFile).readAsStringSync().trim());
        if (key.length != 32) return null;
        final address = Secp256k1.addressOfScalar(key);
        if (address == v2.payer || address == Secp256k1.addressOfScalar(v2.signerKey)) return null;
      } catch (_) {
        return null;
      }
    }
    if (key == null && v2.chainId == mainnet) return null;
    int number(String name, int or) => int.tryParse((env[name] ?? '').trim()) ?? or;
    return NamesChainConfig(
      chainId: v2.chainId,
      rpc: v2.rpc,
      contract: contract,
      holdDays: number('GHOST_NAMES_CHAIN_DAYS', 7),
      perIdADay: number('GHOST_NAMES_CHAIN_PER_ID', 3),
      aDay: number('GHOST_NAMES_CHAIN_A_DAY', 2000),
      claimGas: number('GHOST_NAMES_CHAIN_CLAIM_GAS', 400000),
      releaseGas: number('GHOST_NAMES_CHAIN_RELEASE_GAS', 250000),
      moveGas: number('GHOST_NAMES_CHAIN_MOVE_GAS', 500000),
      registrarKey: key,
    );
  }
}

/// The SHA-256 a hub id is made of: the first 16 bytes of the compressed key's, in hex.
String idOfKey(List<int> key) => Eip712.hex0x(sha256(key).sublist(0, 16)).substring(2);
