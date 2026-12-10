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
/// ([Me]); where the relay and the chain disagree, **the chain wins**: its key is the one written to, and the
/// disagreement is read again straight from Monad's own server ([direct]), not through the relay, which could forge
/// what it passes on.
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

  /// The record's page on the chain's explorer: the contract's, where the events of every name are.
  static String? explorerPage() => contract == null ? null : '${chain.explorer}/address/$contract';

  /// What the chain says of [name], through the relay ([via], the app's usual way) or, with [straight], from Monad's
  /// own server ([direct]). Null where it couldn't be asked.
  static Future<({String key, String id})?> holder(String nameKey, {ChainRpc? via}) async {
    final c = contract;
    if (c == null) throw const RpcError('no names contract');
    final r = await (via ?? ChainRpc.of(chain)).call('eth_call', [
      {'to': c, 'data': holderOfCall(nameKey)},
      'latest',
    ]);
    if (r is! String) throw const RpcError('no answer');
    return holderFrom(r);
  }

  /// How the relay's answer to `whois` ([relayId], [relayKey], and a move it came with, [move]) compares with the
  /// chain's record for [nameKey]. Read through the relay first; where that disagrees, read again from Monad's own
  /// server ([straight], [direct] unless a test gives its own), and that answer is the one taken.
  /// How long a lookup waits on each read of the chain before going on with the relay's word alone ([NameChainVerdict.unknown]).
  static const wait = Duration(seconds: 6);

  static Future<NameOnChain> compare(String nameKey, {required String relayId, required String relayKey, Object? move, ChainRpc? via, ChainRpc? straight}) async {
    if (contract == null) return const NameOnChain(NameChainVerdict.off);
    ({String key, String id})? said;
    try {
      said = await holder(nameKey, via: via).timeout(wait);
    } catch (_) {
      return const NameOnChain(NameChainVerdict.unknown);
    }
    NameOnChain judge(({String key, String id})? on, {required bool direct}) {
      if (on == null) return NameOnChain(NameChainVerdict.notOnChain, direct: direct);
      if (on.id == relayId && on.key == relayKey) return NameOnChain(NameChainVerdict.same, chainId: on.id, chainKey: on.key, direct: direct);
      // The relay names the new keys of a move from the chain's: the move is on its way there (it is sent once its
      // 24 hours are over), and checks out here.
      final m = MoveStatement.check(move, forOld: on.id);
      if (m != null && base64Encode(m.ok) == on.key && m.n == relayId && base64Encode(m.nk) == relayKey) {
        return NameOnChain(NameChainVerdict.moving, chainId: on.id, chainKey: on.key, direct: direct);
      }
      return NameOnChain(NameChainVerdict.differs, chainId: on.id, chainKey: on.key, direct: direct);
    }

    final first = judge(said, direct: false);
    if (first.verdict == NameChainVerdict.same || first.verdict == NameChainVerdict.notOnChain || first.verdict == NameChainVerdict.moving) return first;
    try {
      return judge(await holder(nameKey, via: straight ?? direct()).timeout(wait), direct: true);
    } catch (_) {
      return first;
    }
  }

  /// Monad's own server, asked straight from this device: only for a disagreement, or "Check on Monad" (Matt's choice:
  /// the server sees this device's address and the name's hash, and the relay can't stand in the way).
  static ChainRpc direct() => ChainRpc(chain, post: _straight);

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
        if (read.length > 64 * 1024) throw const RpcError('an answer too long to read');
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
  const NameOnChain(this.verdict, {this.chainId, this.chainKey, this.direct = false});
  final NameChainVerdict verdict;

  /// The chain's holder, where it has one.
  final String? chainId, chainKey;

  /// Whether this was read straight from Monad's server, not through the relay.
  final bool direct;
}
