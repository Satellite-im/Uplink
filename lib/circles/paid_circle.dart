/// Paid circles (Matt, 2026-12-09: "paid circles where users can deposit crypto into a contract (for now use stardust)
/// in able to get access forever or for time gated (x tokens per days) so that traders and such can share trades with
/// users that pay to view the content"; of paying by the post: "deposit a disposable balance and each post a member
/// makes takes a fraction of stardust (for announcement based channels don't bill people for replies)"). The design is
/// docs/paid_circles.md; the contract is contracts/stardust/src/CirclePass.sol.
///
/// **Who may read is who is handed the circle's key.** A circle's words are sealed under its newest key
/// (lib/circles/circle_keys.dart), and the one gate on who is handed it, when it is made and when a device asks, is
/// Circles.mayHaveKey. In a paid circle that gate also asks [PaidAccess]: the owner, an admin, someone the owner let in
/// free ([CircleManifest.comped]), or someone whose time bought on the chain hasn't run out. Making a circle paid gives
/// it a new key; once a day its owner's or an admin's device gives it another where someone's time ran out under the
/// newest (Circles.lookRenewKeys). Someone whose time ran out keeps what they read before, as anyone put out does.
///
/// **Posts that cost** carry a receipt ([SpendReceipt]): the poster's wallet signing "with this post I have spent
/// `total` here, all told". Every reader checks it against the poster's balance on the chain, and a post without a good one is not shown.
/// The circle's payee collects the newest receipt on the chain.
///
/// Nothing here sends a transaction: the screens do, through the built-in wallet's approval sheet.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../account/account_crypto.dart';
import '../net/crypto.dart';
import '../stardust/stardust_voucher.dart';
import '../wallet/chains.dart';
import '../wallet/rpc.dart';

/// A circle's terms, as its manifest says them (`pay`). The owner alone sets them, and signs them with their identity
/// ([sig], `g`): an admin can sign the manifest, but not name where payments go (review M-3). The chain's own record
/// (`CirclePass.termsOf`) is what money moves by; this is what the screens show, and where to look.
@immutable
class CirclePay {
  const CirclePay({required this.owner, required this.tag, required this.chain, required this.contract, required this.price, required this.periodDays, required this.postPrice, this.sig});

  /// The circle owner's wallet, which set the terms on the chain (checksummed).
  final String owner;

  /// The circle's tag on the chain: 32 random bytes, "0x" and 64 hex digits, made when it first went paid, so the
  /// chain can't be read for which circle is which.
  final String tag;

  /// The chain (EIP-155) and the CirclePass there.
  final int chain;
  final String contract;

  /// For access, in the token's units; zero where access isn't sold (reading is free).
  final BigInt price;

  /// The days [price] buys; 0: [price] once, for access forever.
  final int periodDays;

  /// For each post a member makes, in the token's units; zero where posts cost nothing.
  final BigInt postPrice;

  /// The owner's identity signature over [signedText] (hex); null before it is signed.
  final String? sig;

  bool get sellsAccess => price > BigInt.zero;
  bool get forever => periodDays == 0;
  bool get billsPosts => postPrice > BigInt.zero;

  /// Whether these terms are on the chain and CirclePass this build pays through: terms naming any other contract are
  /// never paid or believed (review M-3).
  bool get here => OwnChain.circlePass != null && chain == OwnChain.chain.id && contract.toLowerCase() == OwnChain.circlePass!.toLowerCase();

  Uint8List get tagBytes => NetCrypto.unhex(tag.substring(2));

  /// A fresh tag.
  static String newTag() => '0x${NetCrypto.hex(NetCrypto.randomBytes(32))}';

  Map<String, Object> _terms() => {'o': owner, 't': tag, 'c': chain, 'a': contract, 'p': price.toString(), 'd': periodDays, 'pp': postPrice.toString()};

  /// What the owner signs.
  List<int> get signedText => utf8.encode('Uplink circle pay ${jsonEncode(_terms())}');

  /// Whether [sig] is the identity signature of the owner whose public key is [ownerKey] (hex).
  bool signedBy(String ownerKey) {
    final g = sig;
    if (g == null || ownerKey.isEmpty) return false;
    try {
      return NetCrypto.verify(NetCrypto.unhex(ownerKey), signedText, NetCrypto.unhex(g));
    } catch (_) {
      return false;
    }
  }

  CirclePay signedWith(String g) => CirclePay(owner: owner, tag: tag, chain: chain, contract: contract, price: price, periodDays: periodDays, postPrice: postPrice, sig: g);

  Map<String, Object> toJson() => {..._terms(), 'g': ?sig};

  /// From a manifest's `pay`; null where it isn't terms at all. Whether they are the owner's, and on a contract this
  /// build knows, is asked apart ([signedBy], [here]).
  static CirclePay? fromJson(Object? j) {
    if (j is! Map) return null;
    final o = j['o'], t = j['t'], c = j['c'], a = j['a'], d = j['d'], g = j['g'];
    final p = j['p'] is String ? BigInt.tryParse(j['p'] as String) : null;
    final pp = j['pp'] is String ? BigInt.tryParse(j['pp'] as String) : null;
    if (o is! String || !_address.hasMatch(o) || t is! String || !_word.hasMatch(t) || c is! int || a is! String || !_address.hasMatch(a)) return null;
    if (d is! int || d < 0 || d > 3650 || p == null || p.isNegative || pp == null || pp.isNegative) return null;
    if (p > _most || pp > _most) return null;
    return CirclePay(
      owner: AccountCrypto.checksummed(o.substring(2)),
      tag: t.toLowerCase(),
      chain: c,
      contract: AccountCrypto.checksummed(a.substring(2)),
      price: p,
      periodDays: d,
      postPrice: pp,
      sig: g is String && RegExp(r'^[0-9a-f]{2,200}$').hasMatch(g) ? g : null,
    );
  }

  /// Whether receipts for this contract name the post they pay for: every CirclePass but those deployed before it did
  /// ([OwnChain.circlePassesBefore]).
  bool get namesPosts => !OwnChain.circlePassesBefore.contains(contract.toLowerCase());

  static final _address = RegExp(r'^0x[0-9a-fA-F]{40}$');
  static final _word = RegExp(r'^0x[0-9a-fA-F]{64}$');
  static final _most = BigInt.from(10).pow(30);

  @override
  bool operator ==(Object other) => other is CirclePay && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// Who someone is on the chain for a circle: the Keccak-256 of the circle's tag and their Uplink id, so the chain shows
/// that a wallet paid for something, never who in Uplink.
Uint8List memberOf(String tag, String id) => keccak256([...NetCrypto.unhex(tag.substring(2)), ...utf8.encode(id)]);

BigInt _word256(List<int> b, int i) => b.sublist(i * 32, i * 32 + 32).fold(BigInt.zero, (v, x) => (v << 8) | BigInt.from(x));

/// The CirclePass's call data (the ABI's: a selector, then 32-byte words).
abstract final class PassCalls {
  static final setTerms = StardustCalls.selector('setTerms(bytes32,address,uint256,uint32,uint256)');
  static final buy = StardustCalls.selector('buy(address,bytes32,bytes32,uint256,uint32,uint256)');
  static final accessUntil = StardustCalls.selector('accessUntil(address,bytes32,bytes32)');
  static final termsOf = StardustCalls.selector('termsOf(address,bytes32)');
  static final deposit = StardustCalls.selector('deposit(address,bytes32,bytes32,uint256)');
  static final accountOf = StardustCalls.selector('accountOf(address,bytes32,bytes32,address)');
  static final leave = StardustCalls.selector('leave(address,bytes32,bytes32)');
  static final withdraw = StardustCalls.selector('withdraw(address,bytes32,bytes32)');
  static final collect = StardustCalls.selector('collect(address,bytes32,bytes32,address,uint256,bytes32,bytes)');
  static final collectBefore = StardustCalls.selector('collect(address,bytes32,bytes32,address,uint256,bytes)');
  static final approve = StardustCalls.selector('approve(address,uint256)');

  static List<int> _who(CirclePay p, String id) => [...Eip712.address(p.owner), ...Eip712.bytes32(p.tagBytes), ...Eip712.bytes32(memberOf(p.tag, id))];

  static String setTermsCall(CirclePay p, String payee) =>
      StardustCalls.hexOf([...setTerms, ...Eip712.bytes32(p.tagBytes), ...Eip712.address(payee), ...Eip712.uint(p.price), ...Eip712.uint(BigInt.from(p.periodDays)), ...Eip712.uint(p.postPrice)]);

  /// Buys [id] [periods] periods (or forever) of the period the payer was shown, paying at most [maxCost].
  static String buyCall(CirclePay p, String id, int periods, BigInt maxCost) =>
      StardustCalls.hexOf([...buy, ..._who(p, id), ...Eip712.uint(BigInt.from(periods)), ...Eip712.uint(BigInt.from(p.periodDays)), ...Eip712.uint(maxCost)]);

  static String accessUntilCall(CirclePay p, String id) => StardustCalls.hexOf([...accessUntil, ..._who(p, id)]);
  static String termsOfCall(CirclePay p) => StardustCalls.hexOf([...termsOf, ...Eip712.address(p.owner), ...Eip712.bytes32(p.tagBytes)]);
  static String depositCall(CirclePay p, String id, BigInt amount) => StardustCalls.hexOf([...deposit, ..._who(p, id), ...Eip712.uint(amount)]);
  static String accountOfCall(CirclePay p, String id, String wallet) => StardustCalls.hexOf([...accountOf, ..._who(p, id), ...Eip712.address(wallet)]);
  static String leaveCall(CirclePay p, String id) => StardustCalls.hexOf([...leave, ..._who(p, id)]);
  static String withdrawCall(CirclePay p, String id) => StardustCalls.hexOf([...withdraw, ..._who(p, id)]);

  /// Collects [r], [id]'s: its `bytes` written after the seven head words (six with no post), at their offset.
  static String collectCall(CirclePay p, String id, SpendReceipt r) => StardustCalls.hexOf([
    ...(r.post == null ? collectBefore : collect),
    ..._who(p, id),
    ...Eip712.address(r.wallet),
    ...Eip712.uint(r.total),
    if (r.post != null) ...Eip712.bytes32(r.post!),
    ...Eip712.uint(BigInt.from((r.post == null ? 6 : 7) * 32)),
    ...Eip712.uint(BigInt.from(r.sig.length)),
    ...r.sig,
    ...List<int>.filled((32 - r.sig.length % 32) % 32, 0),
  ]);

  static String approveCall(String spender, BigInt amount) => StardustCalls.hexOf([...approve, ...Eip712.address(spender), ...Eip712.uint(amount)]);
}

/// A circle's terms as the chain holds them (`termsOf`): what a post's receipt is signed against (review M-4).
@immutable
class PassTerms {
  const PassTerms({required this.payee, required this.price, required this.periodDays, required this.postPrice});
  final String payee;
  final BigInt price;
  final int periodDays;
  final BigInt postPrice;

  static PassTerms? fromWords(List<int> b) {
    if (b.length < 128) return null;
    return PassTerms(payee: AccountCrypto.checksummed(NetCrypto.hex(b.sublist(12, 32))), price: _word256(b, 1), periodDays: _word256(b, 2).toInt(), postPrice: _word256(b, 3));
  }
}

/// A member's balance for posts from one wallet, as `CirclePass.accountOf` gives it.
@immutable
class PassAccount {
  const PassAccount({required this.deposited, required this.collected, required this.leavingAt, required this.epoch});
  static final none = PassAccount(deposited: BigInt.zero, collected: BigInt.zero, leavingAt: 0, epoch: 0);

  final BigInt deposited;
  final BigInt collected;

  /// When the rest may be withdrawn (s); 0: not leaving.
  final int leavingAt;

  /// Receipts are good only in this; one on from each withdraw.
  final int epoch;

  bool get open => deposited > BigInt.zero && leavingAt == 0;

  /// The four words `accountOf` answers.
  static PassAccount? fromWords(List<int> b) {
    if (b.length < 128) return null;
    return PassAccount(deposited: _word256(b, 0), collected: _word256(b, 1), leavingAt: _word256(b, 2).toInt(), epoch: _word256(b, 3).toInt());
  }
}

/// Where a post balance stands for taking it back: [rest] is what would come back now (less what the payee may still
/// collect in the notice); [days] the days of notice left, while [waiting].
typedef TakeBack = ({bool open, bool waiting, bool ready, BigInt rest, int days});

/// [a] at [now] (s); null where nothing is left in it.
TakeBack? takeBackOf(PassAccount a, int now) {
  if (a.deposited <= a.collected) return null;
  final rest = a.deposited - a.collected;
  if (a.leavingAt == 0) return (open: true, waiting: false, ready: false, rest: rest, days: 0);
  if (a.leavingAt > now) return (open: false, waiting: true, ready: false, rest: rest, days: ((a.leavingAt - now) / 86400).ceil());
  return (open: false, waiting: false, ready: true, rest: rest, days: 0);
}

/// A post's receipt: [wallet] signing `Spend(circleOwner, tag, member, epoch, total, post)`, EIP-712 under the domain
/// ("Uplink Circle Pass", "2", chain, contract). Travels in the post as `pr`:
/// `{"n": "<total>", "e": <epoch>, "w": "0x…wallet", "s": "0x…130 hex", "p": "0x…post"}`. For a contract from before
/// receipts named their post ([CirclePay.namesPosts]): no `post`, no `p`, and version "1".
@immutable
class SpendReceipt {
  const SpendReceipt({required this.wallet, required this.epoch, required this.total, required this.sig, this.post});
  final String wallet;
  final int epoch;
  final BigInt total;
  final Uint8List sig;

  /// The post it pays for, as [postOf] makes it; null for a contract from before.
  final Uint8List? post;

  static const typeString = 'Spend(address circleOwner,bytes32 tag,bytes32 member,uint32 epoch,uint256 total,bytes32 post)';
  static const typeStringBefore = 'Spend(address circleOwner,bytes32 tag,bytes32 member,uint32 epoch,uint256 total)';
  static final typeHash = Eip712.typeHash(typeString), typeHashBefore = Eip712.typeHash(typeStringBefore);

  /// What a receipt names the post [postId] by (its space's room and its id there: Circles.wirePaidPosts): a hash, so
  /// the chain shows neither when one is collected.
  static Uint8List postOf(String postId) => keccak256(utf8.encode('uplink-post v1\n$postId'));

  static Uint8List digest(CirclePay p, String id, int epoch, BigInt total, {List<int>? post}) => digestOf(p, memberOf(p.tag, id), epoch, total, post: post);

  /// As [digest], for a member already hashed: what the contract's tests and this app's share a vector by.
  static Uint8List digestOf(CirclePay p, List<int> member, int epoch, BigInt total, {List<int>? post}) => Eip712.digest(
    Eip712.domainSeparator(name: 'Uplink Circle Pass', version: post == null ? '1' : '2', chainId: p.chain, verifyingContract: p.contract),
    Eip712.hashStruct(post == null ? typeHashBefore : typeHash, [Eip712.address(p.owner), Eip712.bytes32(p.tagBytes), Eip712.bytes32(member), Eip712.uint(BigInt.from(epoch)), Eip712.uint(total), if (post != null) Eip712.bytes32(post)]),
  );

  /// [id]'s receipt on the post [postId] for [total] in [epoch], from [wallet], signed with [signHash] (the built-in
  /// wallet's key).
  static SpendReceipt sign(CirclePay p, String id, String postId, String wallet, int epoch, BigInt total, Uint8List Function(Uint8List digest) signHash) {
    final post = p.namesPosts ? postOf(postId) : null;
    return SpendReceipt(wallet: wallet, epoch: epoch, total: total, sig: signHash(digest(p, id, epoch, total, post: post)), post: post);
  }

  /// Whether [wallet] signed it for [id] and the post [postId], as the contract checks it: a receipt with no post is
  /// good only for a contract from before they were named.
  bool signedFor(CirclePay p, String id, String postId) {
    if (p.namesPosts ? !listEquals(post, postOf(postId)) : post != null) return false;
    return Eip712.signer(digest(p, id, epoch, total, post: post), sig)?.toLowerCase() == wallet.toLowerCase();
  }

  Map<String, Object> toJson() => {'n': total.toString(), 'e': epoch, 'w': wallet, 's': '0x${NetCrypto.hex(sig)}', if (post != null) 'p': '0x${NetCrypto.hex(post!)}'};

  /// One as a post carries it; null where it isn't one the contract would take: v other than 27 or 28 included, which
  /// OpenZeppelin's ECDSA refuses though a recovery here would read it (review L-1).
  static SpendReceipt? fromJson(Object? j) {
    if (j is! Map || j['n'] is! String || j['s'] is! String || j['w'] is! String || j['e'] is! int) return null;
    final n = BigInt.tryParse(j['n'] as String), s = j['s'] as String, w = j['w'] as String, e = j['e'] as int;
    if (n == null || n <= BigInt.zero || e < 0 || !RegExp(r'^0x[0-9a-fA-F]{130}$').hasMatch(s) || !RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(w)) return null;
    final sig = NetCrypto.unhex(s.substring(2).toLowerCase());
    if (sig[64] != 27 && sig[64] != 28) return null;
    final p = j['p'];
    if (p != null && (p is! String || !RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(p))) return null;
    return SpendReceipt(wallet: AccountCrypto.checksummed(w.substring(2)), epoch: e, total: n, sig: sig, post: p == null ? null : NetCrypto.unhex((p as String).substring(2).toLowerCase()));
  }
}

/// Reads who has paid, and the terms, from the chain, and keeps them a while: [reads] answers at once from what it
/// holds (null where it holds nothing yet, and asks); [until], [account] and [terms] wait for the chain. Asked through
/// the relay's /chain, as the app asks every chain (ChainRpc): a relay that lies could say someone paid who didn't
/// (docs/paid_circles.md, review L-4).
class PaidAccess extends ChangeNotifier {
  PaidAccess({Future<List<int>> Function(int chain, String to, String data)? call, int Function()? clock})
    : _call = call ?? _rpcCall,
      clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch);

  static PaidAccess instance = PaidAccess();

  final Future<List<int>> Function(int chain, String to, String data) _call;

  /// The time in ms: a test sets its own.
  int Function() clock;

  /// How long an answer is kept before it is asked again.
  static const keepFor = Duration(minutes: 5);

  /// `accessUntil`'s answer meaning forever.
  static final forever = BigInt.two.pow(64) - BigInt.one;

  final Map<String, ({Object value, int at})> _held = {};
  final Map<String, Future<Object>> _asking = {};

  static String _key(CirclePay p, String what) => '${p.chain}:${p.contract}:${p.owner}:${p.tag}:$what';

  /// Asks the chain [data] for [key], kept [keepFor]; what was held, where the chain can't be asked.
  Future<T> _ask<T extends Object>(CirclePay p, String what, String data, T Function(List<int>) read, {bool fresh = false}) async {
    final key = _key(p, what);
    final held = _held[key];
    if (!fresh && held != null && clock() - held.at < keepFor.inMilliseconds) return held.value as T;
    final asked = _asking[key] ??= _call(p.chain, p.contract, data).then<Object>((b) {
      final v = read(b);
      final was = _held[key]?.value;
      _held[key] = (value: v, at: clock());
      if (was == null || !_same(was, v)) notifyListeners();
      return v;
    }).whenComplete(() {
      _asking.remove(key);
    });
    try {
      return (await asked) as T;
    } on Object {
      if (held != null) return held.value as T;
      rethrow;
    }
  }

  static bool _same(Object a, Object b) => a is PassAccount && b is PassAccount
      ? a.deposited == b.deposited && a.collected == b.collected && a.leavingAt == b.leavingAt && a.epoch == b.epoch
      : (a is PassTerms && b is PassTerms ? a.postPrice == b.postPrice && a.price == b.price && a.periodDays == b.periodDays && a.payee == b.payee : a == b);

  /// When [id]'s access to the circle ends, in seconds (`-1` forever, 0 never bought). Throws an [RpcError] where the
  /// chain couldn't be asked and nothing was held.
  Future<int> until(CirclePay p, String id, {bool fresh = false}) => _ask<int>(p, 'u:$id', PassCalls.accessUntilCall(p, id), (b) {
    final v = b.length >= 32 ? _word256(b, 0) : BigInt.zero;
    return v >= forever ? -1 : v.toInt();
  }, fresh: fresh);

  /// [id]'s balance for posts from [wallet].
  Future<PassAccount> account(CirclePay p, String id, String wallet, {bool fresh = false}) =>
      _ask<PassAccount>(p, 'a:$id:${wallet.toLowerCase()}', PassCalls.accountOfCall(p, id, wallet), (b) => PassAccount.fromWords(b) ?? PassAccount.none, fresh: fresh);

  /// The circle's terms on the chain.
  Future<PassTerms> terms(CirclePay p, {bool fresh = false}) => _ask<PassTerms>(p, 'terms', PassCalls.termsOfCall(p), (b) {
    final t = PassTerms.fromWords(b);
    if (t == null) throw RpcError('No terms.');
    return t;
  }, fresh: fresh);

  /// Whether [id]'s bought time covers now, from what is held; null where nothing is held yet (it is asked, and
  /// listeners told when it comes). True where the circle sells no access.
  bool? reads(CirclePay p, String id) {
    if (!p.sellsAccess) return true;
    final held = _held[_key(p, 'u:$id')];
    if (held == null || clock() - held.at >= keepFor.inMilliseconds) unawaited(until(p, id).then((_) {}, onError: (_) {}));
    if (held == null) return null;
    final u = held.value as int;
    return u == -1 || u * 1000 > clock();
  }

  /// What is held of [id]'s access without asking: for the look at whose time ran out.
  int? heldUntil(CirclePay p, String id) => _held[_key(p, 'u:$id')]?.value as int?;

  /// The account held for [id] and [wallet] without asking (and asked where none or old), or null.
  PassAccount? heldAccount(CirclePay p, String id, String wallet) {
    final held = _held[_key(p, 'a:$id:${wallet.toLowerCase()}')];
    if (held == null || clock() - held.at >= keepFor.inMilliseconds) unawaited(account(p, id, wallet).then((_) {}, onError: (_) {}));
    return held?.value as PassAccount?;
  }

  /// The terms held without asking (and asked where none or old), or null.
  PassTerms? heldTerms(CirclePay p) {
    final held = _held[_key(p, 'terms')];
    if (held == null || clock() - held.at >= keepFor.inMilliseconds) unawaited(terms(p).then((_) {}, onError: (_) {}));
    return held?.value as PassTerms?;
  }

  /// For a test: an answer as if the chain gave it.
  @visibleForTesting
  void hold(CirclePay p, String id, {int? until, PassAccount? account, String? wallet, PassTerms? terms}) {
    if (until != null) _held[_key(p, 'u:$id')] = (value: until, at: clock());
    if (account != null) _held[_key(p, 'a:$id:${wallet!.toLowerCase()}')] = (value: account, at: clock());
    if (terms != null) _held[_key(p, 'terms')] = (value: terms, at: clock());
    notifyListeners();
  }

  void forget() => _held.clear();

  static Future<List<int>> _rpcCall(int chain, String to, String data) async {
    final c = chain == OwnChain.chain.id ? OwnChain.chain : null;
    if (c == null) throw RpcError('No chain $chain here.');
    final r = await ChainRpc.of(c).call('eth_call', [
      {'to': to, 'data': data},
      'latest',
    ]);
    if (r is! String || !r.startsWith('0x')) throw RpcError('${c.name} didn\'t answer.');
    return NetCrypto.unhex(r.substring(2).length.isOdd ? '0${r.substring(2)}' : r.substring(2));
  }
}

/// Posts that cost, in every paid circle: the totals this identity has signed for (so the next is higher, across
/// restarts), the totals each poster's receipts said and the posts they paid for (across restarts too, so one payment
/// pays for one post), and the newest receipt of each, for the payee to collect ([toCollect]).
class PaidPosts {
  PaidPosts({PaidAccess? access}) : access = access ?? PaidAccess.instance;

  static PaidPosts instance = PaidPosts();

  final PaidAccess access;

  /// The highest total signed, or seen signed by this identity, by circle tag, wallet and epoch.
  final Map<String, BigInt> _spent = {};

  /// The totals seen in each circle by poster, wallet and epoch, each with the post it paid for (a short hash of it)
  /// and what a post cost then: the newest [seenKept] of each, kept across restarts.
  final Map<String, Map<BigInt, ({String post, BigInt price})>> _seen = {};

  /// The most totals kept of one poster's account.
  static const seenKept = 300;

  /// Told a moment after [_seen] changes, to keep it: at once for what was seen together.
  void Function(Map<String, Object?> seen)? onSeen;
  Timer? _keepingSeen;

  static String _short(String postId) => NetCrypto.hex(NetCrypto.sha256(utf8.encode(postId)).sublist(0, 8));

  void loadSeen(Map<String, Object?> kept) {
    for (final a in kept.entries) {
      if (a.value is! Map) continue;
      for (final e in (a.value as Map).entries) {
        final t = BigInt.tryParse('${e.key}'), v = e.value;
        final price = v is List && v.length == 2 ? BigInt.tryParse('${v[1]}') : null;
        if (t != null && price != null && v is List && v[0] is String) (_seen[a.key] ??= {})[t] = (post: v[0] as String, price: price);
      }
    }
  }

  void _keepSeen() {
    if (onSeen == null) return;
    _keepingSeen ??= Timer(const Duration(seconds: 1), keepSeenNow);
  }

  /// Keeps what was seen now, where it changed and wasn't yet.
  void keepSeenNow() {
    if (_keepingSeen == null) return;
    _keepingSeen!.cancel();
    _keepingSeen = null;
    onSeen?.call({
      for (final a in _seen.entries) a.key: {for (final e in a.value.entries) '${e.key}': [e.value.post, '${e.value.price}']},
    });
  }

  /// Whether the payment up to [total] for the post [postId], at [price], is one of its own among [seen]: each post
  /// takes the stretch of Stardust that ends at its total, as long as a post cost then, and no two may share any of it.
  /// So a price changed between posts is no matter, nor is the order they come in; and a total signed again for another
  /// post, or a step shorter than the price, is refused.
  static bool _ownStretch(Map<BigInt, ({String post, BigInt price})> seen, BigInt total, String post, BigInt price) {
    if (total < price) return false;
    final had = seen[total];
    if (had != null) return had.post == post;
    for (final e in seen.entries) {
      if (e.key < total ? total - e.key < price : e.key - total < e.value.price) return false;
    }
    return true;
  }

  /// The newest receipt seen of each poster and wallet, by circle tag: what the payee collects.
  final Map<String, Map<String, ({String id, SpendReceipt r})>> _newest = {};

  /// Told each time [_spent] changes, to keep it.
  void Function(Map<String, String> spent)? onSpent;

  /// Told each time a newer receipt is seen, to keep them.
  void Function(Map<String, Object?> receipts)? onReceipts;

  static String _account(CirclePay p, String wallet, int epoch) => '${p.tag}:${wallet.toLowerCase()}:$epoch';

  void load(Map<String, String> kept) {
    for (final e in kept.entries) {
      final n = BigInt.tryParse(e.value);
      if (n != null) _spent[e.key] = n;
    }
  }

  void loadReceipts(Map<String, Object?> kept) {
    for (final t in kept.entries) {
      if (t.value is! Map) continue;
      for (final e in (t.value as Map).entries) {
        final v = e.value;
        final r = v is Map ? SpendReceipt.fromJson(v['r']) : null;
        if (r != null && v is Map && v['i'] is String) (_newest[t.key] ??= {})['${e.key}'] = (id: v['i'] as String, r: r);
      }
    }
  }

  void _keepReceipts() => onReceipts?.call({
    for (final t in _newest.entries) t.key: {for (final e in t.value.entries) e.key: {'i': e.value.id, 'r': e.value.r.toJson()}},
  });

  BigInt _spentIn(CirclePay p, String wallet, PassAccount a) {
    final s = _spent[_account(p, wallet, a.epoch)] ?? BigInt.zero;
    return s > a.collected ? s : a.collected;
  }

  /// What [me] has left to post with from [wallet] (null: nothing held yet; it is asked).
  BigInt? left(CirclePay p, String me, String wallet) {
    final a = access.heldAccount(p, me, wallet);
    if (a == null) return null;
    if (!a.open) return BigInt.zero;
    final rest = a.deposited - _spentIn(p, wallet, a);
    return rest.isNegative ? BigInt.zero : rest;
  }

  /// Whether [me] may post once more from [wallet]: its balance holds a post's price, and the price the circle's
  /// manifest says is the one on the chain (review M-4: a price raised in the manifest alone is never signed for).
  bool mayPost(CirclePay p, String me, String wallet) {
    final t = access.heldTerms(p);
    if (t == null || t.postPrice != p.postPrice) return false;
    return (left(p, me, wallet) ?? BigInt.zero) >= p.postPrice;
  }

  /// The receipt for [me]'s next post, [postId], from [wallet], signed with [signHash], and counted as spent; null where
  /// it may not ([mayPost]).
  SpendReceipt? next(CirclePay p, String me, String postId, String wallet, Uint8List Function(Uint8List digest) signHash) {
    if (!mayPost(p, me, wallet)) return null;
    final a = access.heldAccount(p, me, wallet)!;
    final total = _spentIn(p, wallet, a) + p.postPrice;
    final r = SpendReceipt.sign(p, me, postId, wallet, a.epoch, total, signHash);
    _spent[_account(p, wallet, a.epoch)] = total;
    onSpent?.call({for (final e in _spent.entries) e.key: e.value.toString()});
    return r;
  }

  /// Whether [r], on the post [postId] by [from], pays for it: signed for that post by the wallet it names in that
  /// account's current epoch, within what is deposited, while it isn't leaving, and a post's price on from every other
  /// payment seen ([_ownStretch]). Waits for the chain where nothing is held. [me] (this identity) learns from its own posts how
  /// far it got.
  Future<bool> pays(CirclePay p, String from, String postId, SpendReceipt? r, {String? me}) async {
    if (!p.billsPosts) return true;
    if (r == null || r.total < p.postPrice) return false;
    final PassAccount a;
    try {
      a = await access.account(p, from, r.wallet);
    } on Object {
      return false;
    }
    if (!a.open || r.epoch != a.epoch || r.total > a.deposited) return false;
    if (!r.signedFor(p, from, postId)) return false;
    final key = '$from:${_account(p, r.wallet, r.epoch)}';
    final seen = _seen[key] ??= {}, post = _short(postId);
    if (!_ownStretch(seen, r.total, post, p.postPrice)) return false;
    if (!seen.containsKey(r.total)) {
      seen[r.total] = (post: post, price: p.postPrice);
      if (seen.length > seenKept) seen.remove(seen.keys.reduce((a, b) => a < b ? a : b));
      _keepSeen();
    }
    final mine = '$from:${r.wallet.toLowerCase()}';
    final newest = _newest[p.tag]?[mine];
    if (newest == null || newest.r.epoch < r.epoch || (newest.r.epoch == r.epoch && newest.r.total < r.total)) {
      (_newest[p.tag] ??= {})[mine] = (id: from, r: r);
      _keepReceipts();
    }
    if (from == me && r.total > (_spent[_account(p, r.wallet, r.epoch)] ?? BigInt.zero)) {
      _spent[_account(p, r.wallet, r.epoch)] = r.total;
      onSpent?.call({for (final e in _spent.entries) e.key: e.value.toString()});
    }
    return true;
  }

  /// The newest receipt of each poster in the circle, with who posted it: what its payee may collect.
  List<({String id, SpendReceipt r})> toCollect(CirclePay p) => [...?_newest[p.tag]?.values];

  /// Forgets a receipt collected (or found worth nothing).
  void collected(CirclePay p, String id, String wallet) {
    _newest[p.tag]?.remove('$id:${wallet.toLowerCase()}');
    _keepReceipts();
  }
}
