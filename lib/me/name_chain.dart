import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../net/crypto.dart';
import '../net/move_statement.dart';
import '../wallet/chains.dart';
import '../wallet/rpc.dart';

/// Usernames as records on Monad (Matt, 2026-12-10: "Anyone could look up a username's owner without trusting the
/// relay"; docs/onchain_usernames.md). The contract (contracts/stardust/src/UplinkNames.sol, [OwnChain.names]) keeps a
/// username's hash and the P-256 identity key that holds it, changed only with that key's own signature. The relay sends
/// and pays; this file makes the bytes this device's key signs, reads a record, and says how it compares with what the
/// relay said.
///
/// Matt's choices (2026-12-10): a name goes on the chain once it has been held 7 days, signed in the background
/// ([Me]); where the relay and the chain disagree, **the chain wins**: its key is the one written to. Every reading here
/// is asked straight of Monad's own server ([direct]), never through the relay, which could forge what it passes on and
/// so make the chain agree with it (Matt, 2026-12-11, "Straight from Monad", after the contracts' audit, M2: until then
/// only a disagreement was read straight). Monad's server sees this device's address and the name's hash; through
/// Tor or the VPN it sees theirs. A hop carries only connections to relays (lib/net/tunnel/tunnel.dart), so not this.
abstract final class NameChain {
  static const words = 'ghost-name-chain v1\n';
  static const claimOp = 1, releaseOp = 2;

  /// The contract, where there is one ([OwnChain.names]), and its chain.
  static String? get contract => OwnChain.names;
  static WalletChain get chain => OwnChain.chain;

  /// What a claim or release signs, as UplinkNames.signedBytes lays it out: the words, the chain id (32 bytes), the
  /// contract (20), the op (1), the name hash (32), the compressed key (33), the nonce (8) and the deadline (8). Held to
  /// test/vectors/name_chain_v1.json, as the contract and the relay are.
  static Uint8List signedBytes({required int chainId, required String contract, required int op, required List<int> nameKey, required List<int> key, required int nonce, required int deadline}) {
    final b = BytesBuilder()
      ..add(utf8.encode(words))
      ..add(NetCrypto.unhex(chainId.toRadixString(16).padLeft(64, '0')))
      ..add(NetCrypto.unhex(contract.substring(2).toLowerCase()))
      ..addByte(op)
      ..add(nameKey)
      ..add(key)
      ..add((ByteData(8)..setUint64(0, nonce)).buffer.asUint8List())
      ..add((ByteData(8)..setUint64(0, deadline)).buffer.asUint8List());
    return b.toBytes();
  }

  /// `holderOf(bytes32)`'s call data for the name hash [nameKey] (hex, 64 characters).
  static String holderOfCall(String nameKey) => '0xfe6a9a8c$nameKey';

  /// The holder an answer of `holderOf` names: its compressed key (base64) and hub id, or null for nobody. Throws a
  /// [FormatException] on an answer that isn't one.
  static ({String key, String id})? holderFrom(String hex) {
    final b = NetCrypto.unhex(hex.startsWith('0x') ? hex.substring(2) : hex);
    if (b.length < 128) throw const FormatException('a short answer');
    int word(int at) => b.sublist(at, at + 32).fold(0, (v, x) => (v << 8) | x);
    final id = b.sublist(32, 48);
    final at = word(0);
    if (at + 32 > b.length) throw const FormatException('an offset past the end');
    final length = word(at);
    if (length == 0 && id.every((x) => x == 0)) return null;
    if (length != 33 || at + 32 + 33 > b.length) throw const FormatException('a key that isn\'t one');
    final key = b.sublist(at + 32, at + 32 + 33);
    if (NetCrypto.hex(NetCrypto.sha256(key).sublist(0, 16)) != NetCrypto.hex(id)) throw const FormatException('a key that doesn\'t make its id');
    return (key: base64Encode(key), id: NetCrypto.hex(id));
  }

  /// Since when an answer of `holderOf` says its holder has held the name (Unix seconds): the block of a claim, or a
  /// move statement's own time. Null for an answer too short to say.
  static int? sinceFrom(String hex) {
    final b = NetCrypto.unhex(hex.startsWith('0x') ? hex.substring(2) : hex);
    if (b.length < 96) return null;
    final w = b.sublist(64, 96);
    if (w.take(24).any((x) => x != 0)) return null;
    return w.skip(24).fold<int>(0, (v, x) => (v << 8) | x);
  }

  /// `Claimed(bytes32 indexed nameKey, bytes16 indexed id, bytes key)`'s topic.
  static const claimedTopic = '0xb1947c4d0ce8f7bb93560a42135d90d296d74a39e8f24a83ee77ec1cf5f995f1';

  /// A name's record on the chain with the transaction that put it there, as a profile shows it (Matt, 2026-12-10:
  /// "when a username is backed on monad the profile shows a verified pill with a link to open the transaction on
  /// monad"), by name hash. The record is read each time (one call); the search for its transaction only where the
  /// record is new to this run of the app (another holder or another time).
  static final Map<String, NameProof?> _proofs = {};
  static final Map<String, Future<NameProof?>> _proving = {};

  /// What was found of [nameKey] already, without asking.
  static NameProof? provenNow(String nameKey) => _proofs[nameKey];

  /// Forgets what was found (a test's).
  static void forgetProofs() {
    _proofs.clear();
    _proving.clear();
  }

  /// [nameKey]'s holder on the chain, read straight from Monad ([direct]; [via] for a test), with the
  /// transaction of its claim ([claimTx]) where it can be found. Null where nobody holds it there; throws where the
  /// chain couldn't be read.
  static Future<NameProof?> proof(String nameKey, {ChainRpc? via}) => _proving[nameKey] ??= () async {
        try {
          final c = contract;
          if (c == null) return null;
          final rpc = via ?? direct();
          final r = await rpc.call('eth_call', [
            {'to': c, 'data': holderOfCall(nameKey)},
            'latest',
          ]).timeout(wait);
          if (r is! String) throw const RpcError('no answer');
          final h = holderFrom(r), since = sinceFrom(r);
          if (h == null || since == null) return _proofs[nameKey] = null;
          final kept = _proofs[nameKey];
          if (kept != null && kept.since == since && kept.id == h.id && kept.searched) return kept;
          String? tx;
          var searched = false;
          try {
            tx = await claimTx(nameKey, id: h.id, since: since, via: rpc).timeout(const Duration(seconds: 40));
            searched = true;
          } catch (_) {}
          return _proofs[nameKey] = NameProof(id: h.id, key: h.key, since: since, tx: tx, searched: searched);
        } finally {
          // Off the event loop's turn, so a caller that asks again at once gets a new reading, not this one.
          // Nothing is returned: what is removed is this very reading, and one that failed would fail here again, with
          // nobody to hear it.
          unawaited(Future<void>(() {
            _proving.remove(nameKey);
          }));
        }
      }();

  /// The transaction that claimed [nameKey] for [id] at [since] (a block's time, which `holderOf` gives): the first
  /// block of that second is found by its time ([firstBlockAt]); the blocks of that second are read whole for a call
  /// to the contract for this name, and its receipt must have gone through and said Claimed for this name and id. Null
  /// where there is none (a name moved to new keys, whose time is its statement's, not a block's).
  static Future<String?> claimTx(String nameKey, {required String id, required int since, ChainRpc? via}) async {
    final c = contract;
    if (c == null) return null;
    final rpc = via ?? direct();
    final first = await firstBlockAt(since, rpc);
    if (first == null) return null;
    final to = c.toLowerCase(), call = nameKey.toLowerCase();
    for (var n = first; n < first + 16; n++) {
      final b = await rpc.call('eth_getBlockByNumber', ['0x${n.toRadixString(16)}', true]);
      if (b is! Map) return null;
      if (_quantity(b['timestamp']) != since) return null;
      final txs = b['transactions'];
      if (txs is! List) continue;
      for (final x in txs) {
        if (x is! Map) continue;
        final hash = x['hash'], dest = x['to'], input = x['input'];
        if (hash is! String || dest is! String || input is! String) continue;
        if (dest.toLowerCase() != to || input.length < 74 || input.substring(10, 74).toLowerCase() != call) continue;
        final r = await rpc.receipt(hash);
        if (r == null || !r.ok) continue;
        final said = r.logs.any((l) => l.address == to && l.topics.length >= 3 && l.topics[0] == claimedTopic && l.topics[1] == '0x$call' && l.topics[2].startsWith('0x${id.toLowerCase()}'));
        if (said) return hash;
      }
    }
    return null;
  }

  /// The number of the first block whose time is [since] or later, found by its time: back from the newest block in
  /// steps that double, then halved between the two blocks either side, guessing from the blocks' pace each time.
  /// Null where no block is that late yet or the chain stops answering sense; at most [reads] blocks are read.
  static Future<int?> firstBlockAt(int since, ChainRpc rpc, {int reads = 48}) async {
    var left = reads;
    Future<int?> timeOf(Object n) async {
      if (left-- <= 0) return null;
      final b = await rpc.call('eth_getBlockByNumber', [n is int ? '0x${n.toRadixString(16)}' : n, false]);
      return b is Map ? _quantity(b['timestamp']) : null;
    }

    final top = await rpc.call('eth_getBlockByNumber', ['latest', false]);
    if (top is! Map) return null;
    final topN = _quantity(top['number']), topT = _quantity(top['timestamp']);
    if (topN == null || topT == null || topT < since) return null;
    var hiN = topN, hiT = topT;
    // Back from the newest, guessing two and a half blocks a second, until a block before [since].
    int loN, loT;
    var step = ((hiT - since) * 5 ~/ 2).clamp(1, hiN == 0 ? 1 : hiN);
    while (true) {
      final g = (hiN - step).clamp(0, hiN);
      final t = await timeOf(g);
      if (t == null) return null;
      if (t < since) {
        loN = g;
        loT = t;
        break;
      }
      hiN = g;
      hiT = t;
      if (g == 0) return 0;
      step *= 2;
    }
    // Between them: guessed from the pace, every other step halved, so it ends whatever the pace.
    var guess = true;
    while (hiN - loN > 1) {
      var m = guess && hiT > loT ? loN + ((since - loT) * (hiN - loN) / (hiT - loT)).floor() : loN + (hiN - loN) ~/ 2;
      m = m.clamp(loN + 1, hiN - 1);
      guess = !guess;
      final t = await timeOf(m);
      if (t == null) return null;
      if (t < since) {
        loN = m;
        loT = t;
      } else {
        hiN = m;
        hiT = t;
      }
    }
    return hiN;
  }

  static int? _quantity(Object? v) => v is String && v.startsWith('0x') ? int.tryParse(v.substring(2), radix: 16) : null;

  /// A transaction's page on the chain's explorer.
  static String txPage(String hash) => chain.txPage(hash);

  /// The record's page on the chain's explorer: the contract's, where the events of every name are.
  static String? explorerPage() => contract == null ? null : '${chain.explorer}/address/$contract';

  /// Who the chain says holds [nameKey], from Monad's own server ([direct]; [via] for a test): null for nobody. Throws
  /// where it couldn't be asked.
  static Future<({String key, String id})?> holder(String nameKey, {ChainRpc? via}) async {
    final c = contract;
    if (c == null) throw const RpcError('no names contract');
    final r = await (via ?? direct()).call('eth_call', [
      {'to': c, 'data': holderOfCall(nameKey)},
      'latest',
    ]);
    if (r is! String) throw const RpcError('no answer');
    return holderFrom(r);
  }

  /// What the chain says of the identity [id] (a hub id, hex): the hash of the name it holds there, or null for none,
  /// and the nonce its next claim signs. From Monad's own server ([direct]; [via] for a test): the relay's word on
  /// either is never what a claim is signed on. Throws where it couldn't be asked.
  static Future<({String? name, int nonce})> holding(String id, {ChainRpc? via}) async {
    final c = contract;
    if (c == null) throw const RpcError('no names contract');
    final rpc = via ?? direct();
    Future<String> word(String selector) async {
      final r = await rpc.call('eth_call', [
        {'to': c, 'data': '$selector${id.padRight(64, '0')}'},
        'latest',
      ]);
      if (r is! String || !RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(r)) throw const RpcError('no answer');
      return r.substring(2).toLowerCase();
    }

    final name = await word(nameOfSelector), nonce = await word(nonceOfSelector);
    if (!nonce.startsWith('0' * 50)) throw const RpcError('a nonce that isn\'t one');
    return (name: name == '0' * 64 ? null : name, nonce: int.parse(nonce.substring(50), radix: 16));
  }

  /// `nameOf(bytes16)` and `nonceOf(bytes16)`.
  static const nameOfSelector = '0xcf1d369e', nonceOfSelector = '0xfdf545a4';

  /// How the relay's answer to `whois` ([relayId], [relayKey], and a move it came with, [move]) compares with the
  /// chain's record for [nameKey], read straight from Monad's own server ([direct]; [via] for a test).
  static Future<NameOnChain> compare(String nameKey, {required String relayId, required String relayKey, Object? move, ChainRpc? via}) async {
    if (contract == null) return const NameOnChain(NameChainVerdict.off);
    final ({String key, String id})? on;
    try {
      on = await holder(nameKey, via: via).timeout(wait);
    } catch (_) {
      return const NameOnChain(NameChainVerdict.unknown);
    }
    if (on == null) return const NameOnChain(NameChainVerdict.notOnChain);
    if (on.id == relayId && on.key == relayKey) return NameOnChain(NameChainVerdict.same, chainId: on.id, chainKey: on.key);
    // The relay names the new keys of a move from the chain's: the move is on its way there (it is sent once its 24
    // hours are over), and checks out here.
    final m = MoveStatement.check(move, forOld: on.id);
    if (m != null && base64Encode(m.ok) == on.key && m.n == relayId && base64Encode(m.nk) == relayKey) {
      return NameOnChain(NameChainVerdict.moving, chainId: on.id, chainKey: on.key);
    }
    return NameOnChain(NameChainVerdict.differs, chainId: on.id, chainKey: on.key);
  }

  /// How long a lookup waits on each read of the chain before going on with the relay's word alone ([NameChainVerdict.unknown]).
  static const wait = Duration(seconds: 6);

  /// Monad's own server, asked straight from this device: the relay can't stand in the way (the server sees this
  /// device's address and the name's hash).
  static ChainRpc direct() => ChainRpc(chain, post: straight);

  /// How [direct] asks. A test puts its own here.
  static RpcPost straight = _straight;

  static Future<({int status, String body})> _straight(Uri url, String body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(url);
      req.headers.set('content-type', 'application/json');
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close();
      final read = BytesBuilder(copy: false);
      await for (final piece in res) {
        read.add(piece);
        // Whole blocks are read for a claim's transaction ([claimTx]): as much as the relay lets through for one.
        if (read.length > 512 * 1024) throw const RpcError('an answer too long to read');
      }
      return (status: res.statusCode, body: utf8.decode(read.takeBytes(), allowMalformed: true));
    } finally {
      client.close(force: true);
    }
  }
}

/// How a name stands on the chain beside the relay: [same] the chain's key is the relay's; [notOnChain] nothing there
/// yet (a name newer than a week, or held from before); [moving] a move to new keys the relay took and the chain hasn't
/// yet; [differs] the chain names another key (the chain wins); [unknown] the chain couldn't be read; [off] no contract.
enum NameChainVerdict { same, notOnChain, moving, differs, unknown, off }

class NameOnChain {
  const NameOnChain(this.verdict, {this.chainId, this.chainKey});
  final NameChainVerdict verdict;

  /// The chain's holder, where it has one.
  final String? chainId, chainKey;
}

/// A name's holder on the chain ([NameChain.proof]): its hub [id] and compressed [key], [since] when, and the
/// transaction that claimed it ([tx]), where it was found.
class NameProof {
  const NameProof({required this.id, required this.key, required this.since, this.tx, this.searched = true});
  final String id, key;
  final int since;
  final String? tx;

  /// Whether the search for [tx] ended (found or not), not cut short by the chain going quiet: one cut short is tried
  /// again on the next reading.
  final bool searched;

  /// Where a press goes: the claim's own page on the explorer, else the contract's, where every name's events are.
  String? get page => tx != null ? NameChain.txPage(tx!) : NameChain.explorerPage();
}
