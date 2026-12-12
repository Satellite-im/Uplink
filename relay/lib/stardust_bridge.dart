import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'eip712.dart';
import 'eth_tx.dart';
import 'files.dart';
import 'files_roster.dart';
import 'keccak.dart';
import 'p256.dart';
import 'secp256k1.dart';
import 'sha256.dart';

/// Stardust to the chain and back (Matt, 2026-12-08: "I want to find the cheapest network we should run on … it should
/// be tightly integrated into our system"). The design is the app's docs/stardust_token.md. Its contracts are the
/// app's contracts/stardust/: an ERC-20 (`Stardust`) and the bridge that mints it (`StardustBridge`), on Monad.
///
/// The app's Stardust stays here, in handles.dart, as it always has: earned and spent without a chain. This is only the
/// edge, and only free Stardust crosses it (stardust_buckets.dart):
///
/// - **A wallet is linked** to an account (`POST /stardust/wallet`): the wallet personal-signs
///   `Uplink Stardust: link <address> to <id> at <ms>`. One a person; a new one waits [StardustConfig.walletWait] before
///   it can be withdrawn to, so a stolen phone can't send someone's Stardust to the thief's wallet at once.
/// - **Withdrawn** (`POST /stardust/withdraw` `{n, ask}`): every rule in [StardustBridge.refusal] is checked, `n` is taken
///   from free Stardust there and then, and the answer is a voucher, signed for the bridge contract (EIP-712: [Voucher]).
///   Anyone may submit it (the wallet, or a relay paying the gas), and only its `to` receives. `ask` is the app's own
///   name for the asking: asked again, the same voucher is answered.
/// - **Given back** only once it can never be claimed: its deadline passed by the time of a block the chain has made
///   final ([StardustConfig.deep] blocks deep), and the bridge says, at that block, it was not used.
/// - **Deposited** (`POST /stardust/code`): the app is given a one-time code, and its wallet calls the token's
///   `sendToApp(code, amount)`, which burns whole tokens and says so in a `SentToApp` event. That event, read from the
///   token's own address once it is final and the same at every RPC asked, credits the code's account, once.
/// - **Cancelled** on the chain by the bridge's owner or signer (`Cancelled`): given back as soon as that is final.
/// - **Watched**: every `Claimed` event the bridge makes is checked against the vouchers signed here, its id, wallet
///   and amount. One this relay never signed (or signed for another wallet or amount) means its key was taken: the
///   bridge here stops ([stopped]: no withdrawing, no reading, until whoever looks after the relay puts a file named
///   `stardust-resume` in its data folder), [StardustBridge.alarm] says so, and where the relay holds the bridge's
///   guardian key ([guardian], eth_tx.dart) it pauses the contract itself.
///
/// What the chain sees: a voucher's id is a random number, and a deposit's code is the app's to use once (a second
/// deposit with it is still credited, but ties the two together on the chain), so no Uplink id is ever on it. Which
/// wallet belongs to which account is kept only here.
///
/// Each route is a POST with a small JSON body, signed by the asker's own hub key as souls_send.dart's are, under the
/// words [StardustBridge.signedWords]. `GET /stardust` says, to anyone, whether it is on, where, and its rules.
class StardustBridge {
  StardustBridge({
    required this.config,
    required this.chain,
    required this.soulsOf,
    required this.freeOf,
    required this.takeFree,
    required this.creditFree,
    required this.phoneKeyOf,
    required this.whoOf,
    required this.sinceOf,
    this.phoneSinceOf,
    this.dataDir,
    this.alarm,
    this.guardian,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final StardustConfig config;
  final StardustChain chain;
  final Directory? dataDir;

  /// handles.dart: a person's total, the part of it that may leave (stardust_buckets.dart), taking and giving free
  /// Stardust, the number they verified, who they are beyond their key, and the day they first held a username.
  final int Function(String id) soulsOf;
  final int Function(String id) freeOf;
  final bool Function(String id, int n, String why, String by) takeFree;
  final int Function(String to, int n, String why, String by) creditFree;
  final String? Function(String id) phoneKeyOf;
  final String? Function(String id) whoOf;
  final DateTime? Function(String id) sinceOf;

  /// handles.dart: the day [id] verified the number it holds. Where set, a number verified less than
  /// [StardustConfig.phoneAge] ago doesn't let it withdraw (2026-12-08 audit: a number moved to an account the day
  /// before counted as a new person, and its limits as new ones).
  final DateTime? Function(String id)? phoneSinceOf;

  /// Told what must reach a person at once: a voucher claimed that was never signed here.
  final void Function(String words)? alarm;

  /// Pauses the bridge contract with its guardian key (eth_tx.dart), where this relay holds it: the alarm's own hand.
  final StardustPause? guardian;

  /// Stardust v2 (stardust_v2.dart), where it is on: told as a wallet links, so what is kept here moves to it at once
  /// (how much did, said in the answer); what `GET /stardust` says of it. Withdrawing and deposit codes are refused
  /// while it is on: the Stardust is in the wallet already. Set by bin/relay.dart.
  int Function(String id, String wallet)? onLinked;
  Map<String, Object?> Function()? v2Info;

  /// `POST /stardust/spend`, `/stardust/sign` and `/stardust/spent` (stardust_v2.dart), answered for the asker once
  /// its request is checked here as every other: the HTTP status and the body.
  Future<(int, Map<String, Object?>)> Function(String asker, String what, Map<String, dynamic> j)? v2Route;

  /// What the souls message would tell [id] here (handles.dart): its Stardust, locks, badges and what it owns, for
  /// `POST /stardust/souls`. Each relay counts Stardust apart, and an app on another of Uplink's relays (the nearest,
  /// since 0.13.26) asks Uplink's own for it here (Matt, 2026-12-10: "my desktop account says 50 stardust, while the
  /// phone app is reporting 0"). Null: the route is off.
  Future<Map<String, Object?>> Function(String id)? soulsSaid;
  final DateTime Function() _now;
  final Random _random;

  /// The longest body read, how far a signed time may be from this clock, and what one person or address may ask an
  /// hour.
  static const most = 2048;
  static const skew = Duration(minutes: 5);
  static const perAddressAnHour = 600, perPersonAnHour = 60;

  /// How long a deposit code may be handed to a wallet, how long it is kept after (a deposit read late still finds its
  /// account), and how many one person may have open.
  static const codeLife = Duration(days: 7), codeKept = Duration(days: 30), codesOpen = 5;

  /// A wallet's link is signed within this of the relay's clock.
  static const linkSkew = Duration(minutes: 10);

  /// One whole Stardust in the token's smallest units (18 places), and the most there can ever be (the token's cap).
  static final BigInt unit = BigInt.from(10).pow(18);
  static final BigInt maxSupply = BigInt.from(1000000000);

  /// The words a request's key signs ([path] as the relay is asked for it).
  static String signedWords(String path, int time, String bodySha) => 'ghost-stardust v1\nPOST\n$path\n$time\n$bodySha';

  /// The words a wallet personal-signs to be linked to [id].
  static String linkWords(String address, String id, int at) => 'Uplink Stardust: link ${address.toLowerCase()} to $id at $at';

  /// The events read, by their topic: the token's deposits and the bridge's claims.
  static final String sentToAppTopic = Eip712.hex0x(keccak256(utf8.encode('SentToApp(address,bytes32,uint256)')));
  static final String claimedTopic = Eip712.hex0x(keccak256(utf8.encode('Claimed(bytes32,address,uint256)')));
  static final String cancelledTopic = Eip712.hex0x(keccak256(utf8.encode('Cancelled(bytes32)')));

  /// What each refusal says, by its code. Plain words, as souls_send.dart's.
  static const words = {
    'off': 'Stardust can\'t be moved to a wallet here.',
    'amount': 'Withdraw a whole number of stardust, within the limits.',
    'no_wallet': 'Link a wallet first.',
    'wallet_new': 'That wallet was linked recently. It can be withdrawn to a week after it was linked.',
    'young': 'Your account is too new to withdraw stardust yet.',
    'no_phone': 'Verify your phone number to withdraw stardust.',
    'moved': 'Your account moved to new keys recently. Withdrawing opens again three days after.',
    'blocked': 'Stardust can\'t be sent to that wallet.',
    'day_limit': 'That\'s all you can withdraw today.',
    'month_limit': 'That\'s all you can withdraw this month.',
    'all_today': 'Withdrawals are full for today. Try again tomorrow.',
    'not_free': 'Not enough of your stardust can be withdrawn. Gifts stay in the app, and earnings wait 30 days.',
    'ask_used': 'That was asked already. Start again.',
    'paused': 'Withdrawals are paused while something is checked. Your stardust is safe here; try again later.',
    'chain_only': 'Your Stardust is in your wallet already.',
    'phone_new': 'Your phone number was verified recently. Withdrawing opens a month after.',
    'no_name': 'Claim a username first.',
    'too_many_codes': 'You have several deposit codes open already. Use one of those.',
    'bad_wallet': 'That wallet\'s signature didn\'t check out.',
    'rate_limited': 'Too many at once. Try again in a while.',
    'bad_signature': 'The app\'s signature didn\'t check out. Make sure your clock is right, then try again.',
    'bad_request': 'That couldn\'t be read.',
    'too_large': 'That\'s too long.',
    'method': 'Ask with POST.',
  };

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  // Kept in stardust_bridge.json.
  final Map<String, _Wallet> _wallets = {};
  final Map<String, int> _frozen = {};

  /// The accounts that linked a wallet while [StardustConfig.walletWaitFree] had room: their wallets need not wait
  /// [StardustConfig.walletWait] (Matt, 2026-12-08: "is it possible to lift the limit for the next 1,000 accounts
  /// created … so they can start testing today … the account age can stay but the wallet age i mean"). Kept, so one
  /// stays let off when it links another wallet, and the count never grows past the setting.
  final Set<String> _waitFree = {};
  final Map<String, _Voucher> _vouchers = {};
  final Map<String, String> _asks = {};
  final Map<String, _Code> _codes = {};
  final Set<String> _credited = {};
  final List<Map<String, Object?>> _unknown = [];
  int _scanned = -1;

  /// Why the bridge stopped here (an alarm), or null; the logs whose alarm was said, so reading them again after a
  /// resume doesn't stop it again.
  String? _stopped;
  final Set<String> _alarmed = {};

  /// stardust_bridge.json was there and couldn't be read: nothing is done, and nothing written over it.
  bool _broken = false;

  // Not kept: requests already taken, and who asked when in the last hour.
  final Map<String, int> _replays = {};
  final Map<String, List<int>> _byAddress = {}, _byPerson = {};
  Timer? _timer;
  bool _ticking = false, _loaded = false;

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/stardust_bridge.json');

  /// Reads what was kept, and looks at the chain every [every].
  void start({Duration every = const Duration(seconds: 30)}) {
    load();
    _timer = Timer.periodic(every, (_) => unawaited(tick()));
  }

  void stop() {
    _timer?.cancel();
    _save();
  }

  /// Whether it stopped on an alarm, and why.
  String? get stopped => _stopped;

  /// Whether stardust_bridge.json couldn't be read, and the bridge is off for it.
  bool get broken => _broken;

  /// What the chain is read for: a file kept for another chain, token or bridge is read again from the start.
  String get _scanOf => '${config.chainId}|${config.token}|${config.bridge}';

  /// Reads stardust_bridge.json, once: all of it or nothing. A file that can't be read whole leaves the bridge off
  /// ([broken]) and the file as it is, for a person to look at: read partway, deposits already credited would be credited
  /// again and vouchers forgotten (2026-12-08 audit). So does a file whose open vouchers are for another chain.
  void load() {
    if (_loaded) return;
    _loaded = true;
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      final wallets = <String, _Wallet>{}, codes = <String, _Code>{}, vouchers = <String, _Voucher>{};
      final frozen = <String, int>{};
      final waitFree = (j['waitFree'] as List? ?? const []).cast<String>().toSet();
      (j['wallets'] as Map? ?? const {}).forEach((id, w) => wallets[id as String] = _Wallet.fromJson(w as Map));
      (j['frozen'] as Map? ?? const {}).forEach((id, until) => frozen[id as String] = (until as num).toInt());
      for (final v in (j['vouchers'] as List? ?? const [])) {
        final voucher = _Voucher.fromJson(v as Map, chain: config.chainId, bridge: config.bridge);
        vouchers[voucher.id] = voucher;
      }
      (j['codes'] as Map? ?? const {}).forEach((code, c) => codes[code as String] = _Code.fromJson(c as Map));
      final credited = (j['credited'] as List? ?? const []).cast<String>().toList();
      final unknown = [for (final u in (j['unknown'] as List? ?? const [])) (u as Map).cast<String, Object?>()];
      final alarmed = (j['alarmed'] as List? ?? const []).cast<String>().toList();
      final stopped = j['stopped'] as String?;
      var scanned = (j['scanned'] as num?)?.toInt() ?? -1;
      final elsewhere = vouchers.values.where((v) => v.state == 'open' && v.chain != config.chainId).length;
      if (elsewhere > 0) throw StateError('$elsewhere vouchers still open on another chain');
      if (j['scanOf'] is String && j['scanOf'] != _scanOf) scanned = -1;
      _wallets.addAll(wallets);
      _frozen.addAll(frozen);
      _waitFree.addAll(waitFree);
      _vouchers.addAll(vouchers);
      for (final v in vouchers.values) {
        if (v.ask != null) _asks['${v.who}|${v.ask}'] = v.id;
      }
      _codes.addAll(codes);
      _credited.addAll(credited);
      _unknown.addAll(unknown);
      _alarmed.addAll(alarmed);
      _stopped = stopped;
      _scanned = scanned;
    } catch (e) {
      _broken = true;
      stderr.writeln('stardust: stardust_bridge.json could not be read ($e): the bridge is off until it is put right');
    }
  }

  /// Writes everything down: false where it couldn't be (a full disk). A relay with no data folder (a test) keeps
  /// nothing and says true.
  bool _save() {
    final file = _file;
    if (file == null || _broken) return true;
    try {
      file.parent.createSync(recursive: true);
      final tmp = File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode({
          'v': 1,
          'wallets': {for (final e in _wallets.entries) e.key: e.value.toJson()},
          'frozen': _frozen,
          'waitFree': _waitFree.toList(),
          'vouchers': [for (final v in _vouchers.values) v.toJson()],
          'codes': {for (final e in _codes.entries) e.key: e.value.toJson()},
          'credited': _credited.toList(),
          'unknown': _unknown,
          'scanned': _scanned,
          'scanOf': _scanOf,
          'alarmed': _alarmed.toList(),
          'stopped': ?_stopped,
        }));
      tmp.renameSync(file.path);
      _unwritten = false;
      return true;
    } catch (e) {
      // Said once each time writing stops working, not at every try.
      if (!_unwritten) stderr.writeln('stardust bridge: stardust_bridge.json could not be written ($e); no voucher is given until it can be');
      _unwritten = true;
      return false;
    }
  }

  bool _unwritten = false;

  /// The bridge's signer: the address its contract checks vouchers against.
  String get signer => config.signer;

  /// The wallet linked to [id], or null.
  String? walletOf(String id) => _wallets[id]?.address;

  /// Every account's linked wallet, by id.
  Map<String, String> get linkedWallets => {for (final e in _wallets.entries) e.key: e.value.address};

  /// [old] moved to new keys as [next] (moves.dart, once settled): what was [old]'s here is [next]'s, and nothing is
  /// withdrawn for [StardustConfig.moveFreeze], in case the move was not theirs. A wallet [next] linked itself, where
  /// [old] had none, waits [StardustConfig.walletWait] again from now: else a thief links a wallet to a new key, waits
  /// the week, then moves a stolen account to it (2026-12-08 audit).
  void moved(String old, String next) {
    final w = _wallets.remove(old);
    if (w != null) {
      _wallets[next] = w;
    } else {
      final mine = _wallets[next];
      if (mine != null) _wallets[next] = _Wallet(address: mine.address, at: _now().millisecondsSinceEpoch);
    }
    if (_waitFree.remove(old)) _waitFree.add(next);
    for (final v in _vouchers.values) {
      if (v.who == old) v.who = next;
    }
    for (final c in _codes.values) {
      if (c.id == old) c.id = next;
    }
    _frozen[next] = _now().add(config.moveFreeze).millisecondsSinceEpoch;
    _save();
  }

  // --- linking a wallet ------------------------------------------------------------------------------------------

  /// Links [address] to [id], where [signature] is the wallet's personal_sign over [linkWords] at [at]: the code of a
  /// refusal, or null. A wallet already linked to someone else is refused, so one wallet is one person's.
  String? link(String id, String address, int at, List<int> signature) {
    final a = address.toLowerCase();
    if (!Eip712.isAddress(a)) return 'bad_request';
    if ((_now().millisecondsSinceEpoch - at).abs() > linkSkew.inMilliseconds) return 'bad_wallet';
    if (Secp256k1.signer(utf8.encode(linkWords(a, id, at)), signature) != a) return 'bad_wallet';
    if (_wallets.entries.any((e) => e.key != id && e.value.address == a)) return 'bad_wallet';
    final had = _wallets[id];
    if (had?.address == a) return null;
    _wallets[id] = _Wallet(address: a, at: _now().millisecondsSinceEpoch);
    if (_waitFree.length < config.walletWaitFree) _waitFree.add(id);
    _save();
    return null;
  }

  /// Whether [id]'s wallet need not wait [StardustConfig.walletWait] ([_waitFree]).
  bool waitFree(String id) => _waitFree.contains(id);

  /// When [id]'s linked wallet may be withdrawn to (ms).
  int readyAt(String id) => _wallets[id]!.at + (waitFree(id) ? 0 : config.walletWait.inMilliseconds);

  // --- withdrawing ---------------------------------------------------------------------------------------------

  /// Why [id] can't withdraw [n] now, as a code of [words]; null where it can. Everything but the Stardust itself.
  String? refusal(String id, int n) {
    if (_stopped != null || _broken) return 'paused';
    if (n < config.minWithdraw || n > config.maxPerClaim) return 'amount';
    final w = _wallets[id];
    if (w == null) return 'no_wallet';
    final now = _now();
    if (now.millisecondsSinceEpoch < readyAt(id)) return 'wallet_new';
    if (config.blocked.contains(w.address)) return 'blocked';
    final since = sinceOf(id);
    if (since == null || now.difference(since) < config.minAge) return 'young';
    if (phoneKeyOf(id) == null) return 'no_phone';
    final verified = phoneSinceOf?.call(id);
    if (phoneSinceOf != null && (verified == null || now.difference(verified) < config.phoneAge)) return 'phone_new';
    final frozen = _frozen[id];
    if (frozen != null) {
      if (now.millisecondsSinceEpoch < frozen) return 'moved';
      _frozen.remove(id);
    }
    // One person's limits count what this account, this person (its number now) and this wallet withdrew, so a new
    // number on the same account, or the same number on a new account, or a wallet passed on, starts nothing over
    // (2026-12-08 audit: three numbers verified in a day withdrew three days' worth).
    final someone = whoOf(id) ?? id;
    final day = now.subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    final month = now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    var today = 0, thisMonth = 0, everyone = 0;
    for (final v in _vouchers.values) {
      if (v.state == 'returned') continue;
      if (v.at > day) everyone += v.n;
      if (v.who != id && v.someone != someone && v.to != w.address) continue;
      if (v.at > day) today += v.n;
      if (v.at > month) thisMonth += v.n;
    }
    if (today + n > config.dayLimit) return 'day_limit';
    if (thisMonth + n > config.monthLimit) return 'month_limit';
    if (everyone + n > config.dailyCap) return 'all_today';
    return null;
  }

  /// Withdraws [n] of [id]'s free Stardust as a voucher, under the app's name for the asking, [ask]: the voucher as the
  /// app is told it, or a refusal's code.
  ({String? error, Map<String, Object?>? voucher, bool again}) withdraw(String id, int n, String ask) {
    final before = _asks['$id|$ask'];
    if (before != null) {
      final v = _vouchers[before]!;
      if (v.n != n) return (error: 'ask_used', voucher: null, again: false);
      return (error: null, voucher: _said(v), again: true);
    }
    final no = refusal(id, n);
    if (no != null) return (error: no, voucher: null, again: false);
    if (freeOf(id) < n) return (error: 'not_free', voucher: null, again: false);
    final voucher = Voucher(
      to: _wallets[id]!.address,
      amount: BigInt.from(n) * unit,
      id: [for (var i = 0; i < 32; i++) _random.nextInt(256)],
      deadline: _now().add(config.voucherLife).millisecondsSinceEpoch ~/ 1000,
    );
    final key = Eip712.hex0x(voucher.id);
    if (!takeFree(id, n, 'To your wallet ${voucher.to}', 'chain')) return (error: 'not_free', voucher: null, again: false);
    final sig = Secp256k1.signDigest(config.signerKey, voucher.digest(config.chainId, config.bridge));
    final v = _Voucher(id: key, who: id, someone: whoOf(id) ?? id, n: n, to: voucher.to, deadline: voucher.deadline, at: _now().millisecondsSinceEpoch, sig: Eip712.hex0x(sig), ask: ask, chain: config.chainId, bridge: config.bridge);
    _vouchers[key] = v;
    _asks['$id|$ask'] = key;
    if (!_save()) {
      // Not written down, not handed out (audit of 2026-12-11, L29): a voucher this relay has no record of after a
      // restart is claimed all the same, and its claim reads as one made with a stolen key (alarm, stop, pause). The
      // Stardust goes back where it came from, and they are asked to try later.
      _vouchers.remove(key);
      _asks.remove('$id|$ask');
      creditFree(id, n, 'A withdrawal that could not be made', 'chain');
      return (error: 'paused', voucher: null, again: false);
    }
    return (error: null, voucher: _said(v), again: false);
  }

  Map<String, Object?> _said(_Voucher v) => {
    'to': v.to,
    'amount': (BigInt.from(v.n) * unit).toString(),
    'id': v.id,
    'deadline': v.deadline,
    'sig': v.sig,
    'chain': v.chain,
    'bridge': v.bridge,
    'n': v.n,
    'state': v.state,
  };

  /// [id]'s vouchers, newest first, as the app lists them.
  List<Map<String, Object?>> vouchersOf(String id) => [
    for (final v in _vouchers.values.where((v) => v.who == id).toList()..sort((a, b) => b.at.compareTo(a.at))) _said(v),
  ];

  // --- depositing ----------------------------------------------------------------------------------------------

  /// A new one-time code for [id] to deposit with, or null where it has [codesOpen] open already.
  Map<String, Object?>? code(String id) {
    final now = _now().millisecondsSinceEpoch;
    _codes.removeWhere((_, c) => now - c.at > codeKept.inMilliseconds);
    if (_codes.values.where((c) => c.id == id && now - c.at < codeLife.inMilliseconds).length >= codesOpen) return null;
    final code = Eip712.hex0x([for (var i = 0; i < 32; i++) _random.nextInt(256)]);
    _codes[code] = _Code(id: id, at: now);
    _save();
    return {'code': code, 'until': now + codeLife.inMilliseconds, 'token': config.token, 'chain': config.chainId};
  }

  /// Deposits that came with a code nobody here was given: kept for whoever looks after the relay.
  List<Map<String, Object?>> get unknown => List.unmodifiable(_unknown);

  // --- the chain ----------------------------------------------------------------------------------------------

  /// Reads what the chain made final since the last look: deposits credited, claims noted, and vouchers past their
  /// deadline given back where they were not claimed.
  Future<void> tick() async {
    if (_ticking || _broken) return;
    _ticking = true;
    try {
      _resumeIfAsked();
      // Stopped on an alarm: nothing is read (deposits wait, credited once it resumes) and nothing given back.
      if (_stopped != null) return;
      final head = await chain.head();
      if (head == null) return;
      final last = head - config.deep;
      if (last < 0) return;
      var from = max(_scanned + 1, config.fromBlock);
      while (from <= last && _stopped == null) {
        final to = min(last, from + config.window - 1);
        final logs = await chain.logs(from, to, [config.token, config.bridge], [sentToAppTopic, claimedTopic, cancelledTopic]);
        if (logs == null) break;
        logs.sort((a, b) => a.block != b.block ? a.block.compareTo(b.block) : a.index.compareTo(b.index));
        var done = to;
        for (final log in logs) {
          if (!_take(log)) {
            // An alarm: read no further. Its block is read again once resumed: what was credited in it is not credited
            // twice ([_credited]), and its alarm is not said twice ([_alarmed]).
            done = log.block - 1;
            break;
          }
        }
        _scanned = done;
        _save();
        from = done + 1;
      }
      if (_stopped == null) await _settle(min(last, _scanned));
    } finally {
      _ticking = false;
    }
  }

  /// A file named `stardust-resume` in the data folder, put there by whoever looks after the relay once the alarm is
  /// looked into: the bridge goes on, and the file is taken away.
  void _resumeIfAsked() {
    final dir = dataDir;
    if (_stopped == null || dir == null) return;
    final asked = File('${dir.path}/stardust-resume');
    if (!asked.existsSync()) return;
    try {
      asked.deleteSync();
    } catch (_) {
      return;
    }
    stderr.writeln('stardust: resumed by stardust-resume (it had stopped: $_stopped)');
    _stopped = null;
    _save();
  }

  /// Stops the bridge here on an alarm (see [stopped]): said once for each log ([key]), and the contract paused where
  /// this relay holds the guardian's key.
  void _stop(String key, String words) {
    if (!_alarmed.add(key)) return;
    _stopped = words;
    _save();
    alarm?.call(words);
    final g = guardian;
    if (g != null) {
      unawaited(
        g.pause().then((tx) {
          alarm?.call(
            tx == null ? 'The bridge could not be paused with the guardian key: pause it by hand.' : 'The bridge was paused with the guardian key (tx $tx).',
          );
        }),
      );
    }
  }

  /// Takes one log in: false where it sounded an alarm and nothing after it is to be read.
  bool _take(ChainLog log) {
    if (log.removed || log.topics.isEmpty) return true;
    final address = log.address.toLowerCase(), topic = log.topics.first.toLowerCase();
    if (address == config.token && topic == sentToAppTopic && log.topics.length == 3) {
      final key = log.key;
      if (_credited.contains(key)) return true;
      final amount = _word(log.data);
      if (amount == null || amount <= BigInt.zero) return true;
      _credited.add(key);
      final code = log.topics[2].toLowerCase();
      final c = _codes[code];
      final n = amount ~/ unit;
      // More than the token's whole supply can't be one deposit: an RPC saying so is wrong, and it is set aside.
      if (c == null || n <= BigInt.zero || n > maxSupply || amount % unit != BigInt.zero) {
        _unknown.add({'key': key, 'code': code, 'from': _addressOfTopic(log.topics[1]), 'amount': amount.toString(), 'block': log.block});
        _save();
        return true;
      }
      // Kept as credited before it is credited: a crash between the two loses a credit (support finds it by its
      // transaction), never gives it twice.
      _save();
      creditFree(c.id, n.toInt(), 'From your wallet', 'chain');
    } else if (address == config.bridge && topic == claimedTopic && log.topics.length == 3) {
      final id = log.topics[1].toLowerCase();
      final v = _vouchers[id];
      if (_alarmed.contains(log.key)) {
        if (v != null) v.state = 'claimed';
        return true;
      }
      if (v == null) {
        _stop(log.key, 'A Stardust voucher this relay never signed was claimed: $id (tx ${log.tx}). The bridge stopped here; pause the contract.');
        return false;
      }
      final to = _addressOfTopic(log.topics[2]), amount = _word(log.data);
      if (to != v.to.toLowerCase() || amount != BigInt.from(v.n) * unit) {
        _stop(
          log.key,
          'A Stardust voucher was claimed for another wallet or amount than this relay signed: $id (tx ${log.tx}). The bridge stopped here; pause the contract.',
        );
        return false;
      }
      if (v.state == 'returned') {
        v.state = 'claimed';
        _stop(log.key, 'A Stardust voucher given back was claimed after all: $id (tx ${log.tx}). The bridge stopped here; pause the contract.');
        return false;
      }
      v.state = 'claimed';
    } else if (address == config.bridge && topic == cancelledTopic && log.topics.length == 2) {
      // Cancelled on the chain (the bridge's owner or signer): it can never be claimed now, so it is given back at once.
      final v = _vouchers[log.topics[1].toLowerCase()];
      if (v == null || v.state != 'open') return true;
      v.state = 'returned';
      _save();
      creditFree(v.who, v.n, 'A withdrawal cancelled', 'chain');
    }
    return true;
  }

  /// A log's data as one 32-byte number, or null where it is anything else.
  static BigInt? _word(String data) {
    final hex = data.startsWith('0x') ? data.substring(2) : data;
    if (hex.length != 64) return null;
    return BigInt.tryParse(hex, radix: 16);
  }

  static String _addressOfTopic(String topic) => '0x${topic.toLowerCase().substring(topic.length - 40)}';

  /// Vouchers still open whose deadline is before the time of the final block [last]: claimed, or given back. Each is
  /// asked of the bridge it was signed for (a relay moved to a new bridge still settles the old one's).
  Future<void> _settle(int last) async {
    final open = _vouchers.values.where((v) => v.state == 'open' && v.chain == config.chainId && v.deadline * 1000 < _now().millisecondsSinceEpoch).toList();
    if (open.isEmpty || last < 0) return;
    final time = await chain.blockTime(last);
    if (time == null) return;
    for (final v in open) {
      // A claim is refused by the contract once a block's time is past the deadline; at the final block [last], whose
      // time is past it, the bridge's answer is final too.
      if (time <= v.deadline) continue;
      final status = await chain.statusOf(v.bridge, Eip712.unhex(v.id), last);
      if (status == null) continue;
      if (status == claimedStatus) {
        v.state = 'claimed';
        _save();
      } else if (status == openStatus || status == cancelledStatus) {
        v.state = 'returned';
        _save();
        creditFree(v.who, v.n, status == cancelledStatus ? 'A withdrawal cancelled' : 'A withdrawal not claimed in time', 'chain');
      }
    }
  }

  /// What the bridge's `statusOf(id)` says (StardustBridge.sol): never claimed nor cancelled, claimed, cancelled.
  static const openStatus = 0, claimedStatus = 1, cancelledStatus = 2;

  // --- the routes ---------------------------------------------------------------------------------------------

  /// What `GET /stardust` says.
  Map<String, Object?> info() => {
    'on': !_broken,
    'v2': ?v2Info?.call(),
    if (_stopped != null || _broken) 'paused': true,
    'chain': config.chainId,
    'token': config.token,
    'bridge': config.bridge,
    'signer': signer,
    'rules': {
      'min': config.minWithdraw,
      'most': config.maxPerClaim,
      'day': config.dayLimit,
      'month': config.monthLimit,
      'ageDays': config.minAge.inDays,
      'walletWaitDays': config.walletWait.inDays,
      if (config.walletWaitFree > 0) 'walletWaitFreeLeft': (config.walletWaitFree - _waitFree.length).clamp(0, config.walletWaitFree),
      'voucherHours': config.voucherLife.inHours,
      'deep': config.deep,
    },
  };

  static bool _room(Map<String, List<int>> list, String who, int most, int now) {
    final mine = list.remove(who) ?? [];
    mine.removeWhere((t) => now - t > Duration.millisecondsPerHour);
    if (mine.length >= most) {
      list[who] = mine;
      return false;
    }
    mine.add(now);
    list[who] = mine;
    if (list.length > 20000) list.remove(list.keys.first);
    return true;
  }

  /// `GET /stardust`, and `POST /stardust/wallet`, `/stardust/withdraw`, `/stardust/code`, `/stardust/list` and
  /// `/stardust/souls`.
  Future<void> handle(HttpRequest r, List<String> segments) async {
    Future<void> answer(int status, Map<String, Object?> body) async {
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..headers.set('cache-control', 'no-store')
        ..write(jsonEncode(body));
      await r.response.close();
    }

    Future<void> refuse(int status, String code) => answer(status, {'ok': false, 'error': code, 'message': words[code] ?? code});
    Future<void> unread(int status, String code) {
      try {
        r.listen(null).cancel();
        r.response.persistentConnection = false;
      } catch (_) {}
      return refuse(status, code);
    }

    if (segments.length == 1 && r.method == 'GET') return answer(HttpStatus.ok, info());
    if (_broken) return unread(HttpStatus.serviceUnavailable, 'off');
    final v2Asked = segments.length == 2 && const {'spend', 'sign', 'spent'}.contains(segments[1]);
    if (v2Asked && v2Route == null) return unread(HttpStatus.notFound, 'off');
    if (segments.length != 2 || !(v2Asked || const {'wallet', 'withdraw', 'code', 'list', 'souls'}.contains(segments[1]))) return unread(HttpStatus.notFound, 'bad_request');
    if (r.method != 'POST') return unread(HttpStatus.methodNotAllowed, 'method');
    if (r.contentLength > most) return unread(HttpStatus.requestEntityTooLarge, 'too_large');
    final now = _now().millisecondsSinceEpoch;
    final List<int> key, sig;
    final int time;
    try {
      String one(String name) {
        final v = r.headers[name];
        if (v == null || v.length != 1) throw const FormatException();
        return v.single.trim();
      }

      key = base64Decode(one('x-ghost-key'));
      sig = base64Decode(one('x-ghost-sig'));
      time = int.parse(one('x-ghost-time'));
      if (key.length != 33 || (key[0] != 2 && key[0] != 3) || sig.length != 64 || (now - time).abs() > skew.inMilliseconds) throw const FormatException();
    } catch (_) {
      return unread(HttpStatus.unauthorized, 'bad_signature');
    }
    if (!_room(_byAddress, Files.addressOf(r), perAddressAnHour, now)) return unread(HttpStatus.tooManyRequests, 'rate_limited');
    final bytes = <int>[];
    try {
      await for (final piece in r.timeout(const Duration(seconds: 15))) {
        bytes.addAll(piece);
        if (bytes.length > most) {
          r.response.persistentConnection = false;
          return refuse(HttpStatus.requestEntityTooLarge, 'too_large');
        }
      }
    } catch (_) {
      return refuse(HttpStatus.badRequest, 'bad_request');
    }
    final signed = utf8.encode(signedWords(r.uri.path, time, hexOf(sha256(bytes))));
    final said = hexOf(sha256([...key, ...signed]));
    _replays.removeWhere((_, at) => (now - at).abs() > skew.inMilliseconds * 2);
    if (_replays.containsKey(said)) return refuse(HttpStatus.unauthorized, 'bad_signature');
    bool good;
    try {
      good = P256.verify(key, signed, sig);
    } catch (_) {
      good = false;
    }
    if (!good) return refuse(HttpStatus.unauthorized, 'bad_signature');
    final asker = FilesRoster.idOf(key);
    // One person's limit before the asking is kept as taken, and the oldest taken let go past 20,000 rather than
    // everyone refused (2026-12-08 audit: fresh keys could fill the list and shut the bridge for all).
    if (!_room(_byPerson, asker, perPersonAnHour, now)) return refuse(HttpStatus.tooManyRequests, 'rate_limited');
    while (_replays.length >= 20000) {
      _replays.remove(_replays.keys.first);
    }
    _replays[said] = time;
    final Map<String, dynamic> j;
    try {
      j = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
    } catch (_) {
      return refuse(HttpStatus.badRequest, 'bad_request');
    }
    // Linking a wallet and asking for a deposit code are for someone with a username (2026-12-08 audit: any fresh key
    // could grow the kept file without end).
    if ((segments[1] == 'wallet' || segments[1] == 'code') && sinceOf(asker) == null) return refuse(HttpStatus.forbidden, 'no_name');
    if ((segments[1] == 'withdraw' || segments[1] == 'code') && v2Info != null) return refuse(HttpStatus.gone, 'chain_only');
    if (segments[1] == 'souls') {
      final said = await soulsSaid?.call(asker);
      if (said == null) return refuse(HttpStatus.notFound, 'off');
      return answer(HttpStatus.ok, {...said, 'ok': true});
    }
    final route = v2Route;
    if (v2Asked && route != null) {
      final (status, body) = await route(asker, segments[1], j);
      return answer(status, body);
    }
    switch (segments[1]) {
      case 'wallet':
        final address = j['address'], at = j['at'], wsig = j['sig'];
        if (address is! String || at is! int || wsig is! String) return refuse(HttpStatus.badRequest, 'bad_request');
        List<int> sigBytes;
        try {
          sigBytes = Eip712.unhex(wsig);
        } catch (_) {
          return refuse(HttpStatus.badRequest, 'bad_request');
        }
        final no = link(asker, address, at, sigBytes);
        if (no != null) return refuse(no == 'bad_request' ? HttpStatus.badRequest : HttpStatus.forbidden, no);
        final w = _wallets[asker]!;
        final moved = onLinked?.call(asker, w.address);
        return answer(HttpStatus.ok, {'ok': true, 'wallet': w.address, 'ready': readyAt(asker), 'moved': ?moved});
      case 'withdraw':
        final n = j['n'], ask = j['ask'];
        if (n is! int) return refuse(HttpStatus.badRequest, 'amount');
        if (ask is! String || !_hex32.hasMatch(ask)) return refuse(HttpStatus.badRequest, 'bad_request');
        final done = withdraw(asker, n, ask);
        final error = done.error;
        if (error != null) {
          return refuse(switch (error) {
            'amount' => HttpStatus.badRequest,
            'day_limit' || 'month_limit' || 'all_today' => HttpStatus.tooManyRequests,
            'paused' => HttpStatus.serviceUnavailable,
            _ => HttpStatus.conflict,
          }, error);
        }
        return answer(HttpStatus.ok, {'ok': true, 'voucher': done.voucher, 'n': soulsOf(asker), if (done.again) 'again': true});
      case 'code':
        final c = code(asker);
        if (c == null) return refuse(HttpStatus.tooManyRequests, 'too_many_codes');
        return answer(HttpStatus.ok, {'ok': true, ...c});
      default:
        return answer(HttpStatus.ok, {'ok': true, 'wallet': walletOf(asker), 'free': freeOf(asker), 'vouchers': vouchersOf(asker)});
    }
  }
}

/// A withdrawal as the bridge contract checks it (contracts/stardust/src/StardustBridge.sol in the app):
/// `Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)`, signed under the domain
/// ("Stardust Bridge", "1", the chain, the bridge's address). [amount] is in the token's smallest units.
class Voucher {
  Voucher({required this.to, required this.amount, required this.id, required this.deadline});
  final String to;
  final BigInt amount;
  final List<int> id;
  final int deadline;

  static const type = 'Voucher(address to,uint256 amount,bytes32 id,uint64 deadline)';
  static const domainName = 'Stardust Bridge', domainVersion = '1';

  List<int> structHash() => keccak256([
    ...Eip712.typeHash(type),
    ...Eip712.addressWord(to),
    ...Eip712.uintWord(amount),
    ...Eip712.bytes32Word(id),
    ...Eip712.uintWord(BigInt.from(deadline)),
  ]);

  static List<int> domain(int chainId, String bridge) => Eip712.domainSeparator(name: domainName, version: domainVersion, chainId: chainId, verifyingContract: bridge);

  /// What the bridge's signer signs, and the contract recovers it from.
  List<int> digest(int chainId, String bridge) => Eip712.digest(domain(chainId, bridge), structHash());
}

/// Where the token is, and the rules of moving Stardust to and from it. From the environment ([from]).
class StardustConfig {
  StardustConfig({
    required this.chainId,
    required this.rpc,
    required String token,
    required String bridge,
    required this.signerKey,
    this.minWithdraw = 1000,
    this.maxPerClaim = 50000,
    this.dayLimit = 10000,
    this.monthLimit = 50000,
    this.dailyCap = 500000,
    this.minAge = const Duration(days: 30),
    this.phoneAge = const Duration(days: 30),
    this.walletWait = const Duration(days: 7),
    this.walletWaitFree = 0,
    this.moveFreeze = const Duration(hours: 72),
    this.voucherLife = const Duration(hours: 24),
    this.deep = 3,
    this.fromBlock = 0,
    this.window = 100,
    this.blocked = const {},
  }) : token = token.toLowerCase(),
       bridge = bridge.toLowerCase();

  /// The chain (Monad's testnet is 10143, its main network 143), its JSON-RPC addresses (each asked; what they don't all
  /// say is not taken), and the token's and bridge's addresses.
  final int chainId;
  final List<String> rpc;
  final String token, bridge;

  /// The bridge signer's private key (32 bytes), read from a file named by `GHOST_STARDUST_SIGNER_KEY_FILE`. Never
  /// logged or said. See secp256k1.dart on where a key signed with here should live.
  final List<int> signerKey;

  /// In whole Stardust: the least and most one withdrawal moves (the most is the contract's maxPerClaim), the most one
  /// person (as handles.dart's whoOf counts them) withdraws in a day and in 30 days, and the most everyone does in a day
  /// (the contract's dailyMintCap).
  final int minWithdraw, maxPerClaim, dayLimit, monthLimit, dailyCap;

  /// How old an account must be, how long ago its number was verified, how long a new wallet waits, how long
  /// withdrawing stops after a move to new keys, and how long a voucher may be claimed.
  final Duration minAge, phoneAge, walletWait, moveFreeze, voucherLife;

  /// How many accounts, the next to link a wallet, are let off [walletWait] (`GHOST_STARDUST_WALLET_WAIT_FREE`; 0, none,
  /// unless it is set). Account age, the phone's age and every limit still hold for them.
  final int walletWaitFree;

  /// How many blocks must stand on one before it is read, where reading starts (the block the contracts were deployed
  /// in), and how many blocks one asking reads. Monad's RPCs refuse a log query of more than 100 blocks ("block range
  /// too large") and make two or three a second, so a relay reads about one window every 30 seconds.
  final int deep, fromBlock, window;

  /// Addresses never withdrawn to (a sanctions list), lower case.
  final Set<String> blocked;

  late final String signer = Secp256k1.addressOfScalar(signerKey);

  /// From the environment where `GHOST_STARDUST_BRIDGE`, `GHOST_STARDUST_TOKEN`, `GHOST_STARDUST_RPC` (comma-separated),
  /// `GHOST_STARDUST_SIGNER_KEY_FILE` and `GHOST_STARDUST_FROM_BLOCK` are all set and good; null otherwise, and nothing
  /// goes to or from the chain. The block is needed: read from block 0, a chain of Monad's length takes days to reach.
  static StardustConfig? from(Map<String, String> env) {
    final token = (env['GHOST_STARDUST_TOKEN'] ?? '').trim(), bridge = (env['GHOST_STARDUST_BRIDGE'] ?? '').trim();
    final rpc = (env['GHOST_STARDUST_RPC'] ?? '').split(',').map((s) => s.trim()).where((s) => s.startsWith('https://') || s.startsWith('http://127.0.0.1')).toList();
    final keyFile = (env['GHOST_STARDUST_SIGNER_KEY_FILE'] ?? '').trim();
    final fromBlock = int.tryParse((env['GHOST_STARDUST_FROM_BLOCK'] ?? '').trim()) ?? 0;
    if (!Eip712.isAddress(token) || !Eip712.isAddress(bridge) || rpc.isEmpty || keyFile.isEmpty || fromBlock <= 0) return null;
    List<int> key;
    try {
      key = Eip712.unhex(File(keyFile).readAsStringSync().trim());
      if (key.length != 32) return null;
    } catch (_) {
      return null;
    }
    int number(String name, int or) => int.tryParse((env[name] ?? '').trim()) ?? or;
    Set<String> blocked = {};
    final blockedFile = (env['GHOST_STARDUST_BLOCKED_FILE'] ?? '').trim();
    if (blockedFile.isNotEmpty) {
      try {
        blocked = File(blockedFile).readAsLinesSync().map((l) => l.trim().toLowerCase()).where(Eip712.isAddress).toSet();
      } catch (_) {}
    }
    return StardustConfig(
      chainId: number('GHOST_STARDUST_CHAIN', 10143),
      rpc: rpc,
      token: token,
      bridge: bridge,
      signerKey: key,
      minWithdraw: number('GHOST_STARDUST_MIN_WITHDRAW', 1000),
      maxPerClaim: number('GHOST_STARDUST_MAX_PER_CLAIM', 50000),
      dayLimit: number('GHOST_STARDUST_DAY_LIMIT', 10000),
      monthLimit: number('GHOST_STARDUST_MONTH_LIMIT', 50000),
      dailyCap: number('GHOST_STARDUST_DAILY_CAP', 500000),
      minAge: Duration(days: number('GHOST_STARDUST_MIN_AGE_DAYS', 30)),
      phoneAge: Duration(days: number('GHOST_STARDUST_PHONE_AGE_DAYS', 30)),
      walletWait: Duration(days: number('GHOST_STARDUST_WALLET_WAIT_DAYS', 7)),
      walletWaitFree: number('GHOST_STARDUST_WALLET_WAIT_FREE', 0).clamp(0, 1000000),
      moveFreeze: Duration(hours: number('GHOST_STARDUST_MOVE_FREEZE_HOURS', 72)),
      voucherLife: Duration(hours: number('GHOST_STARDUST_VOUCHER_HOURS', 24)),
      deep: number('GHOST_STARDUST_DEEP', 3),
      fromBlock: fromBlock,
      window: number('GHOST_STARDUST_WINDOW', 100).clamp(1, 10000),
      blocked: blocked,
    );
  }
}

/// What the bridge reads of the chain. [RpcChain] reads it over JSON-RPC; the tests make their own.
abstract class StardustChain {
  /// The newest block's number, or null where it couldn't be read.
  Future<int?> head();

  /// The logs from [addresses] with a first topic in [topics], in blocks [from] to [to]; null where they couldn't be
  /// read (nothing is skipped: the same blocks are read again later).
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics);

  /// A block's time (seconds), or null.
  Future<int?> blockTime(int block);

  /// What the bridge at [bridge] says of `statusOf(id)` at [block] ([StardustBridge.openStatus], claimed or
  /// cancelled), or null where it couldn't be read.
  Future<int?> statusOf(String bridge, List<int> id, int block);
}

/// A log as eth_getLogs gives it.
class ChainLog {
  const ChainLog({required this.tx, required this.index, required this.block, required this.address, required this.topics, required this.data, this.removed = false});
  final String tx, address, data;
  final int index, block;
  final List<String> topics;
  final bool removed;

  /// What it is known by: its transaction and its place in it.
  String get key => '${tx.toLowerCase()}:$index';

  /// The same log, as two RPCs must both say it.
  String get whole => '$key|$block|${address.toLowerCase()}|${topics.map((t) => t.toLowerCase()).join(',')}|${data.toLowerCase()}';

  static int _int(Object? v) => v is String ? int.parse(v.startsWith('0x') ? v.substring(2) : v, radix: 16) : (v as num).toInt();

  factory ChainLog.fromJson(Map j) => ChainLog(
    tx: j['transactionHash'] as String,
    index: _int(j['logIndex']),
    block: _int(j['blockNumber']),
    address: j['address'] as String,
    topics: (j['topics'] as List).cast<String>(),
    data: j['data'] as String,
    removed: j['removed'] == true,
  );
}

/// The chain over JSON-RPC, asking every address in [urls]: logs only where all of them say the same ones (where they
/// differ, the blocks are read again later: an RPC behind the others must not make a deposit, a cancel or an alarm be
/// read past, 2026-12-08 audit), the head the lowest any says, and `statusOf` only where all agree. One lying or broken
/// RPC can delay, never credit.
class RpcChain implements StardustChain {
  RpcChain(this.urls, {Future<Object?> Function(String url, Map<String, Object?> body)? post}) : _post = post ?? _defaultPost;
  final List<String> urls;
  final Future<Object?> Function(String url, Map<String, Object?> body) _post;
  int _n = 0;

  static final String statusOfSelector = Eip712.hex0x(keccak256(utf8.encode('statusOf(bytes32)')).sublist(0, 4));

  static Future<Object?> _defaultPost(String url, Map<String, Object?> body) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await http.postUrl(Uri.parse(url)).timeout(const Duration(seconds: 10));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (text.length > 8 << 20) return null;
      final j = jsonDecode(text);
      return j is Map && j['error'] == null ? j['result'] : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  Future<List<Object?>?> _all(String method, List<Object?> params) async {
    final out = <Object?>[];
    for (final url in urls) {
      final got = await _post(url, {'jsonrpc': '2.0', 'id': ++_n, 'method': method, 'params': params});
      if (got == null) return null;
      out.add(got);
    }
    return out;
  }

  /// [method] asked of every RPC: each one's answer, or null where any gave none (stardust_v2.dart reads with it).
  Future<List<Object?>?> ask(String method, List<Object?> params) => _all(method, params);

  /// [method] asked of one RPC.
  Future<Object?> askOne(String url, String method, List<Object?> params) => _post(url, {'jsonrpc': '2.0', 'id': ++_n, 'method': method, 'params': params});

  /// A JSON-RPC call over HTTP: its result, or null.
  static Future<Object?> postTo(String url, Map<String, Object?> body) => _defaultPost(url, body);

  static String _hex(int n) => '0x${n.toRadixString(16)}';

  @override
  Future<int?> head() async {
    final all = await _all('eth_blockNumber', const []);
    if (all == null) return null;
    try {
      return all.map(ChainLog._int).reduce(min);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ChainLog>?> logs(int from, int to, List<String> addresses, List<String> topics) async {
    final all = await _all('eth_getLogs', [
      {'fromBlock': _hex(from), 'toBlock': _hex(to), 'address': addresses, 'topics': [topics]},
    ]);
    if (all == null) return null;
    try {
      final each = [for (final list in all) [for (final l in list as List) ChainLog.fromJson(l as Map)]];
      final first = {for (final l in each.first) l.whole};
      for (final list in each.skip(1)) {
        final these = {for (final l in list) l.whole};
        if (these.length != first.length || !these.containsAll(first)) return null;
      }
      return each.first;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<int?> blockTime(int block) async {
    final all = await _all('eth_getBlockByNumber', [_hex(block), false]);
    if (all == null) return null;
    try {
      final times = {for (final b in all) ChainLog._int((b as Map)['timestamp'])};
      return times.length == 1 ? times.single : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<int?> statusOf(String bridge, List<int> id, int block) async {
    final all = await _all('eth_call', [
      {'to': bridge, 'data': '$statusOfSelector${Eip712.hex0x(id).substring(2)}'},
      _hex(block),
    ]);
    if (all == null) return null;
    try {
      final said = {for (final r in all) BigInt.parse((r as String).substring(2), radix: 16)};
      if (said.length != 1 || said.single > BigInt.two) return null;
      return said.single.toInt();
    } catch (_) {
      return null;
    }
  }
}

class _Wallet {
  _Wallet({required this.address, required this.at});
  final String address;
  final int at;
  Map<String, Object?> toJson() => {'a': address, 'at': at};
  factory _Wallet.fromJson(Map j) => _Wallet(address: j['a'] as String, at: (j['at'] as num).toInt());
}

class _Code {
  _Code({required this.id, required this.at});
  String id;
  final int at;
  Map<String, Object?> toJson() => {'id': id, 'at': at};
  factory _Code.fromJson(Map j) => _Code(id: j['id'] as String, at: (j['at'] as num).toInt());
}

/// A voucher signed here: [id] its id (0x, 64 hex), [who] the account it was taken from, [someone] who they are beyond
/// their key (for the limits), [n] whole Stardust, [state] open, claimed or returned, and the [chain] and [bridge] it
/// was signed for.
class _Voucher {
  _Voucher({required this.id, required this.who, required this.someone, required this.n, required this.to, required this.deadline, required this.at, required this.sig, required this.chain, required this.bridge, this.ask, this.state = 'open'});
  final String id, someone, to, sig, bridge;
  String who, state;
  final String? ask;
  final int n, deadline, at, chain;

  Map<String, Object?> toJson() => {'id': id, 'who': who, 'someone': someone, 'n': n, 'to': to, 'deadline': deadline, 'at': at, 'sig': sig, 'ask': ?ask, 'state': state, 'chain': chain, 'bridge': bridge};

  /// One kept before vouchers said their chain and bridge was signed for those the relay had then ([chain], [bridge]).
  factory _Voucher.fromJson(Map j, {required int chain, required String bridge}) => _Voucher(
    chain: (j['chain'] as num?)?.toInt() ?? chain,
    bridge: (j['bridge'] as String?) ?? bridge,
    id: j['id'] as String,
    who: j['who'] as String,
    someone: j['someone'] as String,
    n: (j['n'] as num).toInt(),
    to: j['to'] as String,
    deadline: (j['deadline'] as num).toInt(),
    at: (j['at'] as num).toInt(),
    sig: j['sig'] as String,
    ask: j['ask'] as String?,
    state: j['state'] as String? ?? 'open',
  );
}
