import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'eip712.dart';
import 'eth_tx.dart';
import 'keccak.dart';
import 'secp256k1.dart';
import 'stardust_bridge.dart';

/// Stardust v2: the chain is the only ledger (Matt, 2026-12-09: "yes make it the only ledger"; "Yes but migrate the
/// gifted stardust to on chain"; "move when they link a wallet, show the stardust as 'locked' until they do"; gas:
/// "Relay pays"). The design is the app's docs/stardust_token.md, "v2"; the contracts are the app's
/// contracts/stardust/src/StardustV2.sol and StardustBridgeV2.sol.
///
/// - **Balances** are the token's `balanceOf(wallet)` for the wallet an account linked (stardust_bridge.dart keeps the
///   links), read here and kept a little while ([balanceLife]), read again whenever a log touches that wallet.
/// - **Earning** (a welcome, a bounty, a relay's day, a referral, the admin page's gift): where the account has a
///   wallet, handles.dart hands the amount to [credit] instead of adding it to its own count. It is minted: a voucher
///   signed with the bridge's signer key, claimed at once from the **payer** key, which pays the gas. Earnings that
///   wait (a relay's day, 30 days) wait here as a [_Mint] with a `notBefore`, so taking them back ([cancelHeld]) never
///   needs anything taken back on the chain. Without a wallet, handles.dart keeps the amount as it always did, and the
///   app shows it **locked**.
/// - **Moving** an account's kept Stardust happens the moment it links a wallet ([linked]), and at start for any
///   account that has a wallet and Stardust still kept here: planned ([MovePlan]), written down here, taken from
///   handles.dart only where its count is still the planned one, then minted. Exactly once: what is written down is
///   never planned again, and a count that changed in between is left for a person to look at.
/// - **Spending** (the shop, the VPN's data) and **sending** to a friend: the app asks ([ask]), and is answered the
///   EIP-712 `Spend` or `Transfer` to sign with its wallet; it signs, and the signature comes back ([signed]); the payer
///   submits `spendWithSig` or `transferWithSig`. What was bought is theirs once its `Spent` (or `TransferredWithSig`)
///   is [StardustV2Config.deep] blocks deep. A send to someone with no wallet is a `Spend` whose `what` names the send,
///   and the Stardust is kept for them here, locked until they link one.
/// - **Watched**: every `Claimed` on the bridge must be a voucher signed here for that wallet and amount, and every
///   `Spent` and `TransferredWithSig` one submitted here; anything else stops v2 here ([stopped]) and, with the
///   guardian's key, pauses the token and the bridge. Only the payer can submit spends (the token's `spender`), so one
///   seen that wasn't sent here means its key or the relay's files were taken.
///
/// Kept in stardust_v2.json, written before anything is sent, so a stop between the two never signs or sends twice.
class StardustV2 {
  StardustV2({
    required this.config,
    required this.chain,
    required this.payer,
    required this.walletOf,
    required this.kinds,
    this.dataDir,
    this.alarm,
    this.guardians = const [],
    this.tell,
    this.say,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure() {
    // The payer offers no more for gas than these settings say (M21); the usernames' writes go out by the same key.
    final p = payer;
    if (p is PayerKey) p.ceiling = BigInt.from(config.maxGwei) * ChainFees.gwei;
  }

  final StardustV2Config config;
  final StardustV2Chain chain;
  final StardustSend payer;
  final Directory? dataDir;

  /// stardust_bridge.dart: the wallet [id] linked, or null.
  final String? Function(String id) walletOf;

  /// What a spend or a send is for, and what happens once it is final (handles.dart, vpn_authority.dart).
  final StardustKinds kinds;

  /// Told what must reach a person at once: something on the chain this relay didn't do.
  final void Function(String words)? alarm;

  /// What pauses the token and the bridge (eth_tx.dart), where this relay holds the guardian's key.
  final List<StardustPause> guardians;

  /// handles.dart: say [id]'s Stardust to it again; say [what] to every device of [id] that is here.
  final void Function(String id)? tell;
  final void Function(String id, Map<String, Object?> what)? say;

  final DateTime Function() _now;
  final Random _random;

  /// One whole Stardust in the token's units.
  static final BigInt unit = BigInt.from(10).pow(18);

  /// How long a balance read is taken as it stands, with no log about it read since.
  static const balanceLife = Duration(seconds: 30);

  /// How many open asks one person may have, and how long a finished spend is kept (for `spent`, and the watcher).
  static const asksOpen = 5;
  static const doneKept = Duration(days: 30);

  /// The events watched, by their topic.
  static final String claimedTopic = StardustBridge.claimedTopic;
  static final String spentTopic = _topic('Spent(address,uint256,bytes32,uint256)');
  static final String transferredTopic = _topic('TransferredWithSig(address,address,uint256,uint256)');
  static final String transferTopic = _topic('Transfer(address,address,uint256)');
  static String _topic(String event) => Eip712.hex0x(keccak256(utf8.encode(event)));

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  // Kept in stardust_v2.json.
  final Map<String, _Mint> _mints = {};
  final Map<String, _Spend> _spends = {};
  final Map<String, List<Map<String, Object?>>> _moved = {};
  final Map<String, MovePlan> _planned = {};
  final Set<String> _alarmed = {};
  int _scanned = -1;
  String? _stopped;
  bool _broken = false, _loaded = false;

  // Not kept: what the chain said lately.
  final Map<String, _Read> _balances = {}, _nonces = {};
  Timer? _timer;
  Future<void>? _ticking;
  bool _again = false;

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/stardust_v2.json');
  String get _scanOf => '${config.chainId}|${config.token}|${config.bridge}';

  /// Why v2 stopped here (an alarm), or null.
  String? get stopped => _stopped;

  /// Whether stardust_v2.json couldn't be read, and v2 is off for it.
  bool get broken => _broken;

  /// Whether earnings go to wallets and spends are signed: v2 read its file and is not stopped.
  bool get on => !_broken;

  void start({Duration every = const Duration(seconds: 5)}) {
    load();
    _timer = Timer.periodic(every, (_) => unawaited(tick()));
  }

  void stop() {
    _timer?.cancel();
    _save();
  }

  // --- the file -------------------------------------------------------------------------------------------------

  /// Reads stardust_v2.json once, all of it or nothing: a file that can't be read leaves v2 off ([broken]) and the
  /// file as it is, for a person to look at (minted twice or not at all are both worse than waiting).
  void load() {
    if (_loaded) return;
    _loaded = true;
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      final mints = {for (final m in (j['mints'] as List? ?? const [])) (m as Map)['key'] as String: _Mint.fromJson(m)};
      final spends = {for (final s in (j['spends'] as List? ?? const [])) (s as Map)['ask'] as String: _Spend.fromJson(s)};
      final moved = <String, List<Map<String, Object?>>>{};
      (j['moved'] as Map? ?? const {}).forEach((id, list) => moved[id as String] = [for (final m in list as List) (m as Map).cast<String, Object?>()]);
      final planned = <String, MovePlan>{};
      (j['planned'] as Map? ?? const {}).forEach((id, p) => planned[id as String] = MovePlan.fromJson(p as Map));
      var scanned = (j['scanned'] as num?)?.toInt() ?? -1;
      if (j['scanOf'] is String && j['scanOf'] != _scanOf) {
        if (mints.values.any((m) => m.state != 'claimed') || spends.values.any((s) => s.state == 'sent' || s.state == 'sending' || s.state == 'mined')) {
          throw StateError('mints or spends still open on another token');
        }
        scanned = -1;
      }
      _mints.addAll(mints);
      _spends.addAll(spends);
      _moved.addAll(moved);
      _planned.addAll(planned);
      _alarmed.addAll((j['alarmed'] as List? ?? const []).cast<String>());
      _stopped = j['stopped'] as String?;
      _scanned = scanned;
    } catch (e) {
      _broken = true;
      stderr.writeln('stardust v2: stardust_v2.json could not be read ($e): v2 is off until it is put right');
    }
  }

  void _save() {
    final file = _file;
    if (file == null || _broken) return;
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode({
        'v': 2,
        'mints': [for (final m in _mints.values) m.toJson()],
        'spends': [for (final s in _spends.values) s.toJson()],
        'moved': _moved,
        'planned': {for (final e in _planned.entries) e.key: e.value.toJson()},
        'scanned': _scanned,
        'scanOf': _scanOf,
        'alarmed': _alarmed.toList(),
        'stopped': ?_stopped,
      }));
    tmp.renameSync(file.path);
  }

  // --- balances -------------------------------------------------------------------------------------------------

  /// [id]'s Stardust on the chain as its app is told it (the souls message's `chain`); null with v2 off. [kept] is what
  /// handles.dart still keeps for it: all of it locked until a wallet links (with one, it is moved at once).
  Map<String, Object?>? said(String id, int kept) {
    if (_broken) return null;
    final wallet = walletOf(id);
    final now = _now().millisecondsSinceEpoch;
    var coming = 0;
    final held = <Map<String, Object?>>[];
    for (final m in _mints.values) {
      if (m.who != id || m.state == 'claimed') continue;
      if (m.notBefore > now) {
        held.add({'n': m.n, 'until': m.notBefore});
      } else {
        coming += m.n;
      }
    }
    final balance = wallet == null ? 0 : _wholeOf(wallet);
    if (wallet != null) _freshen(id, wallet);
    return {
      'chain': config.chainId,
      'token': config.token,
      'wallet': wallet,
      'balance': balance,
      'coming': coming,
      'spending': wallet == null ? 0 : _spendingOf(wallet),
      'locked': kept,
      'held': held,
      if (_stopped != null) 'paused': true,
    };
  }

  /// What [id] may spend now, in whole Stardust: its wallet's balance less what it signed that isn't on the chain yet.
  int usable(String id) {
    final wallet = walletOf(id);
    if (wallet == null || _broken) return 0;
    return max(0, _wholeOf(wallet) - _spendingOf(wallet));
  }

  int _wholeOf(String wallet) {
    final b = _balances[wallet]?.value;
    return b == null ? 0 : (b ~/ unit).toInt();
  }

  /// What [wallet] signed whose transaction isn't in a block yet: the balance read may not show it taken.
  int _spendingOf(String wallet) => _spends.values.where((s) => s.from == wallet && (s.state == 'sending' || s.state == 'sent')).fold(0, (a, s) => a + s.n);

  /// The next nonce [wallet] signs with: the token's, and one more for each spend sent and not in a block yet.
  int _nextNonce(String wallet) => (_nonces[wallet]?.value.toInt() ?? 0) + _spends.values.where((s) => s.from == wallet && (s.state == 'sending' || s.state == 'sent')).length;

  /// Reads [wallet]'s balance and nonce again where they are old or a log touched them; tells [id] where they changed.
  void _freshen(String id, String wallet) {
    final b = _balances[wallet];
    if (b != null && !b.stale(_now())) return;
    unawaited(refresh(wallet).then((changed) {
      if (changed) tell?.call(id);
    }));
  }

  /// Reads the balance of [id]'s wallet first where none is known here or it is old, so an answer given at once over
  /// HTTP (`POST /stardust/souls`, which has no websocket to tell later) says it rather than 0.
  Future<void> fresh(String id) async {
    final wallet = walletOf(id);
    if (wallet == null || _broken) return;
    final b = _balances[wallet];
    if (b != null && !b.stale(_now())) return;
    try {
      await refresh(wallet).timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// Reads [wallet]'s balance and nonce from the chain: whether the balance changed.
  Future<bool> refresh(String wallet) async {
    final before = _balances[wallet]?.value;
    final balance = await chain.read(config.token, [...Abi.selector('balanceOf(address)'), ...Eip712.addressWord(wallet)]);
    final nonce = await chain.read(config.token, [...Abi.selector('nonces(address)'), ...Eip712.addressWord(wallet)], most: true);
    final at = _now();
    if (balance != null) _balances[wallet] = _Read(balance, at);
    if (nonce != null) _nonces[wallet] = _Read(nonce, at);
    return balance != null && balance != before;
  }

  void _touch(String wallet) {
    _balances[wallet]?.at = DateTime.fromMillisecondsSinceEpoch(0);
    _nonces[wallet]?.at = DateTime.fromMillisecondsSinceEpoch(0);
  }

  // --- earning --------------------------------------------------------------------------------------------------

  /// [n] whole Stardust earned by [id], minted to its wallet: false, and nothing done, where it has none (handles.dart
  /// then keeps it, locked). Where [hold] is given it is minted once that is over, under [ref] so [cancelHeld] can take
  /// it back first. Split into vouchers of at most the bridge's maxPerClaim.
  bool credit(String id, int n, String why, String by, {Duration? hold, String? ref}) {
    if (_broken) return false;
    final wallet = walletOf(id);
    if (wallet == null) return false;
    if (n <= 0) return true;
    final notBefore = hold == null ? 0 : _now().add(hold).millisecondsSinceEpoch;
    _queue(id, wallet, n, why, by, notBefore: notBefore, ref: ref);
    _save();
    unawaited(tick());
    return true;
  }

  void _queue(String id, String wallet, int n, String why, String by, {int notBefore = 0, String? ref, String? move}) {
    var left = n;
    while (left > 0) {
      final piece = min(left, config.maxPerClaim);
      final m = _Mint(key: _newKey(), who: id, to: wallet, n: piece, why: why, by: by, notBefore: notBefore, ref: ref, move: move, at: _now().millisecondsSinceEpoch);
      _mints[m.key] = m;
      left -= piece;
    }
  }

  String _newKey() => Eip712.hex0x([for (var i = 0; i < 32; i++) _random.nextInt(256)]);

  /// Takes back what [id] earned under refs starting with [ref] and is still waiting to be minted: how much.
  int cancelHeld(String id, String ref) {
    var n = 0;
    _mints.removeWhere((_, m) {
      if (m.who != id || m.ref == null || !m.ref!.startsWith(ref) || m.state != 'waiting') return false;
      n += m.n;
      return true;
    });
    if (n > 0) _save();
    return n;
  }

  /// [old] moved to new keys as [next] (moves.dart): what was [old]'s here is [next]'s.
  void moved(String old, String next) {
    for (final m in _mints.values) {
      if (m.who == old) m.who = next;
    }
    for (final s in _spends.values) {
      if (s.who == old) s.who = next;
    }
    final mv = _moved.remove(old);
    if (mv != null) (_moved[next] ??= []).addAll(mv);
    _save();
  }

  // --- moving what was kept here, the moment a wallet links -------------------------------------------------------

  /// [id] linked [wallet] (stardust_bridge.dart): what handles.dart keeps for it is moved to the wallet, and earnings
  /// still waiting go to it rather than to a wallet linked before. How much was moved now.
  int linked(String id, String wallet, {required MovePlan Function(String id) plan, required bool Function(String id, int total) clear}) {
    if (_broken) return 0;
    var changed = false;
    for (final m in _mints.values) {
      if (m.who == id && m.state == 'waiting' && m.to != wallet) {
        m.to = wallet;
        changed = true;
      }
    }
    if (changed) _save();
    return _move(id, wallet, plan(id), clear);
  }

  /// Every account with a wallet and Stardust still kept here is moved (at start: what was earned before v2 was on).
  /// A plan written down and not finished (a stop between) is finished first. How many accounts were moved.
  int sweep(Map<String, String> wallets, {required MovePlan Function(String id) plan, required bool Function(String id, int total) clear}) {
    if (_broken) return 0;
    var moved = 0;
    for (final id in _planned.keys.toList()) {
      final p = _planned[id]!;
      final w = walletOf(id);
      if (w != null && _finish(id, w, p, clear)) moved++;
    }
    for (final e in wallets.entries) {
      final p = plan(e.key);
      if (p.total > 0 && _move(e.key, e.value, p, clear) > 0) moved++;
    }
    return moved;
  }

  int _move(String id, String wallet, MovePlan p, bool Function(String id, int total) clear) {
    if (p.total <= 0 || _planned.containsKey(id)) return 0;
    _planned[id] = p;
    _save();
    return _finish(id, wallet, p, clear) ? p.moving : 0;
  }

  /// Takes the planned Stardust from handles.dart (only where its count is still [MovePlan.total]) and mints it.
  bool _finish(String id, String wallet, MovePlan p, bool Function(String id, int total) clear) {
    if (!clear(id, p.total)) {
      stderr.writeln('stardust v2: ${id.substring(0, min(6, id.length))}… kept ${p.total} when its move was planned and not now: left for a person to look at');
      return false;
    }
    final key = _newKey();
    for (final piece in p.pieces) {
      _queue(id, wallet, piece.n, 'Moved to your wallet', 'moved', notBefore: piece.notBefore, ref: piece.ref, move: key);
    }
    (_moved[id] ??= []).add({'key': key, 'wallet': wallet, 'kept': p.total, 'n': p.moving, 'at': _now().millisecondsSinceEpoch});
    _planned.remove(id);
    _save();
    tell?.call(id);
    unawaited(tick());
    return true;
  }

  /// v1's tokens moved to v2 (tool/stardust_v1_to_v2.dart, the relay stopped): [n] whole Stardust minted to [wallet]
  /// for [who] (an account, or `wallet:<address>` for one no account linked) under [key], once a key. Whether it was
  /// queued now; the relay sends it as it sends every mint, and its watcher knows its claim as one of its own.
  bool addV1(String who, String wallet, int n, String key) {
    if (_broken || n <= 0 || hasMove(key)) return false;
    _queue(who, wallet.toLowerCase(), n, 'Moved from Stardust v1', 'v1', move: key);
    (_moved[who] ??= []).add({'key': key, 'wallet': wallet.toLowerCase(), 'v1': true, 'n': n, 'at': _now().millisecondsSinceEpoch});
    _save();
    return true;
  }

  /// Whether a move under [key] was queued here.
  bool hasMove(String key) => _mints.values.any((m) => m.move == key);

  /// What was moved for [id], oldest first.
  List<Map<String, Object?>> movesOf(String id) => List.unmodifiable(_moved[id] ?? const []);

  // --- spending and sending -------------------------------------------------------------------------------------

  /// Asks for a spend or a send ([j] as `POST /stardust/spend` has it): the typed data for [id]'s wallet to sign, or a
  /// refusal's code. Asked again for the same thing while one is open, the same one is answered.
  Future<({String? error, Map<String, Object?>? answer})> ask(String id, Map<String, dynamic> j) async {
    if (_broken) return (error: 'off', answer: null);
    if (_stopped != null) return (error: 'paused', answer: null);
    final wallet = walletOf(id);
    if (wallet == null) return (error: 'no_wallet', answer: null);
    final q = kinds.quote(id, j);
    if (q.error != null) return (error: q.error, answer: null);
    final now = _now().millisecondsSinceEpoch;
    _spends.removeWhere((_, s) => s.state == 'asked' && s.deadline * 1000 < now);
    final open = _spends.values.where((s) => s.who == id && s.same == q.same && (s.state == 'asked' || s.state == 'sending' || s.state == 'sent' || s.state == 'mined')).firstOrNull;
    if (open != null) return (error: null, answer: _answer(open));
    if (_spends.values.where((s) => s.who == id && s.state == 'asked').length >= asksOpen) return (error: 'rate_limited', answer: null);
    await refresh(wallet);
    if (_balances[wallet] == null || _nonces[wallet] == null) return (error: 'try_again', answer: null);
    if (usable(id) < q.n) return (error: 'not_enough', answer: null);
    final toWallet = q.toId == null ? null : walletOf(q.toId!);
    final s = _Spend(
      ask: _newKey().substring(2, 34),
      who: id,
      from: wallet,
      kind: q.kind,
      n: q.n,
      what: q.toId != null && toWallet != null ? null : Eip712.hex0x(keccak256(utf8.encode(q.what))),
      to: toWallet,
      toId: q.toId,
      same: q.same,
      keep: q.keep,
      says: q.says,
      nonce: _nextNonce(wallet),
      deadline: _now().add(config.spendLife).millisecondsSinceEpoch ~/ 1000,
      at: now,
    );
    _spends[s.ask] = s;
    _save();
    return (error: null, answer: _answer(s));
  }

  Map<String, Object?> _answer(_Spend s) => {
    'ask': s.ask,
    'n': s.n,
    'says': s.says,
    'kind': s.kind,
    'state': _stateSaid(s.state),
    if (s.tx != null) 'tx': s.tx,
    'typed': {
      'domain': {'name': StardustV2Typed.domainName, 'version': StardustV2Typed.domainVersion, 'chainId': config.chainId, 'verifyingContract': config.token},
      'primaryType': s.to == null ? 'Spend' : 'Transfer',
      'message': s.to == null
          ? {'from': s.from, 'amount': s.amount.toString(), 'what': s.what, 'nonce': '${s.nonce}', 'deadline': s.deadline}
          : {'from': s.from, 'to': s.to, 'amount': s.amount.toString(), 'nonce': '${s.nonce}', 'deadline': s.deadline},
    },
  };

  static String _stateSaid(String state) => switch (state) {
    'sending' || 'sent' || 'mined' => 'sent',
    _ => state,
  };

  /// The wallet's signature over an asked spend: submitted from the payer key. Its state, or a refusal's code.
  Future<({String? error, Map<String, Object?>? answer})> signed(String id, String ask, List<int> sig) async {
    final s = _spends[ask];
    if (s == null || s.who != id) return (error: 'bad_request', answer: null);
    if (s.state != 'asked') return (error: null, answer: _answer(s));
    if (_stopped != null) return (error: 'paused', answer: null);
    if (s.deadline * 1000 <= _now().millisecondsSinceEpoch) return (error: 'expired', answer: null);
    if (Secp256k1.signerOfDigest(s.digest(config.chainId, config.token), sig) != s.from) return (error: 'bad_wallet', answer: null);
    await refresh(s.from);
    if (_nonces[s.from] == null) return (error: 'try_again', answer: null);
    if (s.nonce != _nextNonce(s.from)) {
      s.state = 'failed';
      _save();
      return (error: 'stale', answer: null);
    }
    if (_wholeOf(s.from) - _spendingOf(s.from) < s.n) return (error: 'not_enough', answer: null);
    s
      ..sig = Eip712.hex0x(sig)
      ..state = 'sending';
    _save();
    final tx = await payer.send(config.token, s.call(), config.spendGas);
    if (tx == null) {
      s.state = 'asked';
      s.sig = null;
      _save();
      return (error: 'try_again', answer: null);
    }
    s
      ..tx = tx
      ..sentAt = _now().millisecondsSinceEpoch
      ..state = 'sent';
    _save();
    tell?.call(id);
    return (error: null, answer: _answer(s));
  }

  /// Where an asked spend stands, for [id]: null for one that isn't theirs.
  Map<String, Object?>? spentOf(String id, String ask) {
    final s = _spends[ask];
    if (s == null || s.who != id) return null;
    return {..._answer(s), ...s.keep};
  }

  // --- the chain ------------------------------------------------------------------------------------------------

  /// Sends what is due (mints whose time came, again where one went missing), reads receipts, and reads what the
  /// chain made final since the last look.
  /// Asked while one is under way, that one runs once more after, and is the one answered: what was queued meanwhile
  /// is sent, and nothing runs twice at once.
  Future<void> tick() {
    if (_broken) return Future.value();
    if (_ticking != null) {
      _again = true;
      return _ticking!;
    }
    return _ticking = () async {
      do {
        _again = false;
        await _tick();
      } while (_again);
    }().whenComplete(() => _ticking = null);
  }

  Future<void> _tick() async {
    _resumeIfAsked();
    if (_stopped != null) return;
    await _sendMints();
    await _receipts();
    await _watch();
  }

  /// A file named `stardust-v2-resume` in the data folder, put there once an alarm is looked into: v2 goes on.
  void _resumeIfAsked() {
    final dir = dataDir;
    if (_stopped == null || dir == null) return;
    final asked = File('${dir.path}/stardust-v2-resume');
    if (!asked.existsSync()) return;
    try {
      asked.deleteSync();
    } catch (_) {
      return;
    }
    stderr.writeln('stardust v2: resumed by stardust-v2-resume (it had stopped: $_stopped)');
    _stopped = null;
    _save();
  }

  /// Whether [m]'s voucher is signed by the signer key under v2's bridge domain, as the bridge checks it.
  bool _signedForV2(_Mint m) {
    final id = m.id, sig = m.sig;
    if (id == null || sig == null) return false;
    final v = Voucher(to: m.to, amount: BigInt.from(m.n) * unit, id: Eip712.unhex(id), deadline: m.deadline);
    return Secp256k1.signerOfDigest(voucherDigest(v, config.chainId, config.bridge), Eip712.unhex(sig)) == Secp256k1.addressOfScalar(config.signerKey);
  }

  /// A mint voucher's digest under v2's bridge domain ("Stardust Bridge", "2", the chain, the bridge). Not
  /// [Voucher.digest], which is v1's ("1"): a voucher signed under it is refused by v2's bridge as WrongSigner.
  static List<int> voucherDigest(Voucher v, int chainId, String bridge) =>
      Eip712.digest(Eip712.domainSeparator(name: Voucher.domainName, version: '2', chainId: chainId, verifyingContract: bridge), v.structHash());

  Future<void> _sendMints() async {
    final now = _now();
    final ms = now.millisecondsSinceEpoch;
    for (final m in _mints.values.where((m) => m.state != 'claimed' && m.notBefore <= ms).toList()) {
      if (_stopped != null) return;
      if (m.state == 'sent' && ms - m.sentAt < config.resendAfter.inMilliseconds) continue;
      if (m.retryAt > ms) continue;
      // A voucher whose deadline is near or past is signed again under a new id; the old one can't be claimed after it.
      // One signed under another domain than v2's bridge (v1's "1", before 2026-12-09's fix) can never be claimed.
      if (m.sig == null || m.deadline * 1000 < ms + config.resendAfter.inMilliseconds * 2 || !_signedForV2(m)) {
        if (m.sig != null) m.ids.add(m.id!);
        final v = Voucher(to: m.to, amount: BigInt.from(m.n) * unit, id: Eip712.unhex(_newKey()), deadline: now.add(config.voucherLife).millisecondsSinceEpoch ~/ 1000);
        m
          ..id = Eip712.hex0x(v.id)
          ..deadline = v.deadline
          ..sig = Eip712.hex0x(Secp256k1.signDigest(config.signerKey, voucherDigest(v, config.chainId, config.bridge)))
          ..state = 'signed';
        _save();
      }
      final tx = await payer.send(config.bridge, m.call(), config.claimGas);
      if (tx == null) {
        m.retryAt = ms + const Duration(minutes: 1).inMilliseconds;
        continue;
      }
      m
        ..tx = tx
        ..sentAt = ms
        ..state = 'sent';
      _save();
    }
  }

  Future<void> _receipts() async {
    for (final m in _mints.values.where((m) => m.state == 'sent' && m.tx != null).toList()) {
      final r = await chain.receipt(m.tx!);
      // Reverted (the day's budget spent, a nonce taken): sent again in a minute. Claimed is read from its log.
      if (r == 0) {
        m
          ..state = 'signed'
          ..retryAt = _now().millisecondsSinceEpoch + const Duration(minutes: 1).inMilliseconds;
        _save();
      }
    }
    for (final s in _spends.values.where((s) => s.state == 'sending' && _now().millisecondsSinceEpoch > s.deadline * 1000 + config.resendAfter.inMilliseconds * 4).toList()) {
      // Stopped between writing it down and sending it: never sent, or sent and lost. Its deadline is long past, so
      // no block can take it now; a Spent read for it all the same is still matched ([_take]).
      _fail(s);
    }
    for (final s in _spends.values.where((s) => s.state == 'sent' && s.tx != null).toList()) {
      final r = await chain.receipt(s.tx!);
      if (r == 1) {
        s.state = 'mined';
        _touch(s.from);
        _save();
      } else if (r == 0) {
        _fail(s);
      } else if (_now().millisecondsSinceEpoch > s.deadline * 1000 + config.resendAfter.inMilliseconds * 4) {
        // Never in a block, and past its deadline long enough that no block can take it now.
        _fail(s);
      }
    }
  }

  void _fail(_Spend s) {
    s.state = 'failed';
    _touch(s.from);
    _save();
    say?.call(s.who, {'dir': 'stardust-spent', 'ask': s.ask, 'state': 'failed', 'kind': s.kind, ...s.keep});
    tell?.call(s.who);
  }

  Future<void> _watch() async {
    final head = await chain.head();
    if (head == null) return;
    final last = head - config.deep;
    if (last < 0) return;
    var from = max(_scanned + 1, config.fromBlock);
    while (from <= last && _stopped == null) {
      final to = min(last, from + config.window - 1);
      final logs = await chain.logs(from, to, [config.token, config.bridge], [claimedTopic, spentTopic, transferredTopic, transferTopic]);
      if (logs == null) break;
      logs.sort((a, b) => a.block != b.block ? a.block.compareTo(b.block) : a.index.compareTo(b.index));
      var done = to;
      for (final log in logs) {
        if (!_take(log)) {
          done = log.block - 1;
          break;
        }
      }
      _scanned = done;
      _save();
      from = done + 1;
    }
    _spends.removeWhere((_, s) => (s.state == 'done' || s.state == 'failed') && _now().millisecondsSinceEpoch - s.at > doneKept.inMilliseconds);
  }

  void _stop(String key, String words) {
    if (!_alarmed.add(key)) return;
    _stopped = words;
    _save();
    alarm?.call(words);
    for (final g in guardians) {
      unawaited(g.pause().then((tx) => alarm?.call(tx == null ? 'Stardust v2 could not be paused with the guardian key: pause it by hand.' : 'Stardust v2 was paused with the guardian key (tx $tx).')));
    }
  }

  static String _addressOf(String topic) => '0x${topic.toLowerCase().substring(topic.length - 40)}';

  static List<BigInt>? _words(String data, int n) {
    final hex = data.startsWith('0x') ? data.substring(2) : data;
    if (hex.length != 64 * n) return null;
    return [for (var i = 0; i < n; i++) BigInt.parse(hex.substring(64 * i, 64 * i + 64), radix: 16)];
  }

  /// Takes one log in: false where it sounded an alarm and nothing after it is to be read.
  bool _take(ChainLog log) {
    if (log.removed || log.topics.isEmpty) return true;
    final address = log.address.toLowerCase(), topic = log.topics.first.toLowerCase();
    if (_alarmed.contains(log.key)) return true;
    if (address == config.token && topic == transferTopic && log.topics.length == 3) {
      _touch(_addressOf(log.topics[1]));
      _touch(_addressOf(log.topics[2]));
      return true;
    }
    if (address == config.bridge && topic == claimedTopic && log.topics.length == 3) {
      final id = log.topics[1].toLowerCase();
      final m = _mints.values.where((m) => m.id == id || m.ids.contains(id)).firstOrNull;
      final amount = _words(log.data, 1)?.single;
      if (m == null) {
        _stop(log.key, 'A Stardust v2 voucher this relay never signed was claimed: $id (tx ${log.tx}). v2 stopped here; pause the contracts.');
        return false;
      }
      if (_addressOf(log.topics[2]) != m.to || amount != BigInt.from(m.n) * unit || m.state == 'claimed') {
        _stop(log.key, 'A Stardust v2 voucher was claimed for another wallet or amount than signed, or twice: $id (tx ${log.tx}). v2 stopped here; pause the contracts.');
        return false;
      }
      m.state = 'claimed';
      _touch(m.to);
      _save();
      tell?.call(m.who);
      return true;
    }
    final spent = address == config.token && topic == spentTopic && log.topics.length == 3;
    final sent = address == config.token && topic == transferredTopic && log.topics.length == 3;
    if (!spent && !sent) return true;
    final from = _addressOf(log.topics[1]);
    final words = _words(log.data, 2);
    final s = words == null
        ? null
        : (_spends.values.where((s) => s.from == from && BigInt.from(s.nonce) == words[1] && (s.state == 'sending' || s.state == 'sent' || s.state == 'mined')).firstOrNull ??
              // One taken as failed (its receipt lost, its deadline long past) whose transaction made it after all.
              _spends.values.where((s) => s.from == from && BigInt.from(s.nonce) == words[1] && s.state == 'failed' && s.sig != null).firstOrNull);
    final right = s != null &&
        words![0] == s.amount &&
        (spent ? s.to == null && log.topics[2].toLowerCase() == s.what : s.to != null && _addressOf(log.topics[2]) == s.to);
    if (!right) {
      _stop(log.key, 'A Stardust v2 ${spent ? 'spend' : 'send'} this relay never submitted was made from $from (tx ${log.tx}). v2 stopped here; pause the contracts.');
      return false;
    }
    s.state = 'done';
    _touch(s.from);
    if (s.to != null) _touch(s.to!);
    _save();
    kinds.done(s.who, s.kind, s.n, s.keep, toWallet: s.to);
    say?.call(s.who, {'dir': 'stardust-spent', 'ask': s.ask, 'state': 'done', 'kind': s.kind, ...s.keep});
    tell?.call(s.who);
    if (s.toId != null) tell?.call(s.toId!);
    return true;
  }

  /// What each refusal says, by its code.
  static const words = {
    'off': 'Stardust can\'t be spent here.',
    'paused': 'Stardust is paused while something is checked. Try again later.',
    'no_wallet': 'Link a wallet first.',
    'not_enough': 'Not enough Stardust in your wallet.',
    'item': 'That isn\'t sold here.',
    'needs': 'Get the level before this one first.',
    'owned': 'That\'s yours already.',
    'pack': 'That pack isn\'t sold here.',
    'no_vpn': 'Turn the VPN on once first.',
    'buy_cap': 'That\'s all the data Stardust buys this month.',
    'amount': 'Send a whole number of stardust, within the limits.',
    'yourself': 'You can\'t send stardust to yourself.',
    'no_account': 'Claim a username first.',
    'no_receiver': 'They aren\'t on Uplink here.',
    'daily_limit': 'That\'s all you can send today.',
    'id_used': 'That was asked already. Start again.',
    'stale': 'Another spend went first. Try again.',
    'bad_wallet': 'That signature isn\'t your wallet\'s.',
    'expired': 'That took too long. Try again.',
    'rate_limited': 'Too many at once. Try again in a while.',
    'try_again': 'The network didn\'t answer. Try again.',
    'bad_request': 'That couldn\'t be read.',
  };

  /// `POST /stardust/spend`, `/stardust/sign` and `/stardust/spent`, for [asker] (stardust_bridge.dart checked who
  /// it is): the HTTP status and the body.
  Future<(int, Map<String, Object?>)> route(String asker, String what, Map<String, dynamic> j) async {
    (int, Map<String, Object?>) no(String code) => (
      switch (code) {
        'off' || 'paused' || 'try_again' => HttpStatus.serviceUnavailable,
        'not_enough' => HttpStatus.paymentRequired,
        'rate_limited' || 'daily_limit' || 'buy_cap' => HttpStatus.tooManyRequests,
        'bad_request' || 'item' || 'pack' || 'amount' || 'yourself' => HttpStatus.badRequest,
        'bad_wallet' => HttpStatus.forbidden,
        _ => HttpStatus.conflict,
      },
      {'ok': false, 'error': code, 'message': words[code] ?? code},
    );
    switch (what) {
      case 'spend':
        final done = await ask(asker, j);
        return done.error != null ? no(done.error!) : (HttpStatus.ok, {'ok': true, ...done.answer!});
      case 'sign':
        final ask = j['ask'], sig = j['sig'];
        if (!goodId(ask) || sig is! String) return no('bad_request');
        List<int> bytes;
        try {
          bytes = Eip712.unhex(sig);
        } catch (_) {
          return no('bad_request');
        }
        final done = await signed(asker, ask as String, bytes);
        return done.error != null ? no(done.error!) : (HttpStatus.ok, {'ok': true, ...done.answer!});
      default:
        final ask = j['ask'];
        final said = goodId(ask) ? spentOf(asker, ask as String) : null;
        return said == null ? no('bad_request') : (HttpStatus.ok, {'ok': true, ...said});
    }
  }

  /// What `GET /stardust` adds for v2.
  Map<String, Object?> info() => {
    'chain': config.chainId,
    'token': config.token,
    'bridge': config.bridge,
    'spender': payer.address,
    'deep': config.deep,
    if (_stopped != null || _broken) 'paused': true,
  };

  /// For the admin page and the tests: everything waiting.
  Map<String, Object?> get state => {
    'mints': {for (final s in const ['waiting', 'signed', 'sent', 'claimed']) s: _mints.values.where((m) => m.state == s).length},
    'spends': {for (final s in const ['asked', 'sending', 'sent', 'mined', 'done', 'failed']) s: _spends.values.where((x) => x.state == s).length},
    'moved': _moved.length,
    'planned': _planned.length,
    'scanned': _scanned,
    'stopped': ?_stopped,
  };

  /// The ids of [_hex32]'s shape: the app's names for a buying or a send.
  static bool goodId(Object? id) => id is String && _hex32.hasMatch(id);
}

/// What one kind of spend is, as handles.dart and vpn_authority.dart answer it.
class SpendQuote {
  const SpendQuote({required this.kind, required this.n, required this.what, required this.says, required this.same, this.toId, this.keep = const {}}) : error = null;
  const SpendQuote.refused(String this.error) : kind = '', n = 0, what = '', says = '', same = '', toId = null, keep = const {};
  final String? error;
  final String kind, what, says, same;
  final int n;

  /// A send's receiver (a hub id); null for a spend on something.
  final String? toId;

  /// What [StardustKinds.done] needs back once it is final (the item, the GB and its id, the send's id), and the app
  /// is told.
  final Map<String, Object?> keep;
}

/// The kinds of spend: what each costs and is ([quote]), and what is done once its spend is final ([done]).
abstract class StardustKinds {
  SpendQuote quote(String id, Map<String, dynamic> j);
  void done(String id, String kind, int n, Map<String, Object?> keep, {String? toWallet});
}

/// The kinds there are, each answered by its own: `shop` and `send` by handles.dart, `vpn` by vpn_authority.dart.
class StardustKindsOf implements StardustKinds {
  StardustKindsOf({required this.shop, required this.shopDone, required this.send, required this.sendDone, this.vpn, this.vpnDone});
  final SpendQuote Function(String id, Map<String, dynamic> j) shop, send;
  final SpendQuote Function(String id, Map<String, dynamic> j)? vpn;
  final void Function(String id, int n, String item) shopDone;
  final void Function(String from, String to, int n, String sendId, {String? toWallet}) sendDone;
  final void Function(String id, int n, int gb, String vpnId)? vpnDone;

  @override
  SpendQuote quote(String id, Map<String, dynamic> j) => switch (j['kind']) {
    'shop' => shop(id, j),
    'send' => send(id, j),
    'vpn' => vpn?.call(id, j) ?? const SpendQuote.refused('off'),
    _ => const SpendQuote.refused('bad_request'),
  };

  @override
  void done(String id, String kind, int n, Map<String, Object?> keep, {String? toWallet}) {
    switch (kind) {
      case 'shop':
        shopDone(id, n, keep['item'] as String);
      case 'send':
        sendDone(id, keep['to'] as String, n, keep['id'] as String, toWallet: toWallet);
      case 'vpn':
        vpnDone?.call(id, n, keep['gb'] as int, keep['id'] as String);
    }
  }
}

/// Stardust handles.dart keeps for an account, as moved to its wallet: [total] its count, [pieces] what is minted and
/// when ([moving], their sum, is [total] less what it owed).
class MovePlan {
  const MovePlan(this.total, this.pieces);
  final int total;
  final List<MovePiece> pieces;
  int get moving => pieces.fold(0, (a, p) => a + p.n);
  Map<String, Object?> toJson() => {'total': total, 'pieces': [for (final p in pieces) p.toJson()]};
  factory MovePlan.fromJson(Map j) => MovePlan((j['total'] as num).toInt(), [for (final p in j['pieces'] as List) MovePiece.fromJson(p as Map)]);
}

class MovePiece {
  const MovePiece(this.n, {this.notBefore = 0, this.ref});
  final int n, notBefore;
  final String? ref;
  Map<String, Object?> toJson() => {'n': n, 'notBefore': notBefore, 'ref': ?ref};
  factory MovePiece.fromJson(Map j) => MovePiece((j['n'] as num).toInt(), notBefore: (j['notBefore'] as num?)?.toInt() ?? 0, ref: j['ref'] as String?);
}

/// The EIP-712 types Stardust v2's token checks (StardustV2.sol): what the app signs and the relay recovers.
class StardustV2Typed {
  static const domainName = 'Stardust', domainVersion = '2';
  static const spendType = 'Spend(address from,uint256 amount,bytes32 what,uint256 nonce,uint64 deadline)';
  static const transferType = 'Transfer(address from,address to,uint256 amount,uint256 nonce,uint64 deadline)';

  static List<int> domain(int chainId, String token) => Eip712.domainSeparator(name: domainName, version: domainVersion, chainId: chainId, verifyingContract: token);

  static List<int> spendDigest(int chainId, String token, {required String from, required BigInt amount, required List<int> what, required int nonce, required int deadline}) => Eip712.digest(
    domain(chainId, token),
    keccak256([
      ...Eip712.typeHash(spendType),
      ...Eip712.addressWord(from),
      ...Eip712.uintWord(amount),
      ...Eip712.bytes32Word(what),
      ...Eip712.uintWord(BigInt.from(nonce)),
      ...Eip712.uintWord(BigInt.from(deadline)),
    ]),
  );

  static List<int> transferDigest(int chainId, String token, {required String from, required String to, required BigInt amount, required int nonce, required int deadline}) => Eip712.digest(
    domain(chainId, token),
    keccak256([
      ...Eip712.typeHash(transferType),
      ...Eip712.addressWord(from),
      ...Eip712.addressWord(to),
      ...Eip712.uintWord(amount),
      ...Eip712.uintWord(BigInt.from(nonce)),
      ...Eip712.uintWord(BigInt.from(deadline)),
    ]),
  );
}

/// The few pieces of Solidity's ABI the calls here need: a selector, and a static tuple followed by one `bytes`.
class Abi {
  static List<int> selector(String signature) => keccak256(utf8.encode(signature)).sublist(0, 4);

  /// `f((…static words…), bytes)`: the tuple's words in place, then the offset of the bytes, their length and them.
  static List<int> tupleAndBytes(String signature, List<List<int>> words, List<int> bytes) => [
    ...selector(signature),
    for (final w in words) ...w,
    ...Eip712.uintWord(BigInt.from(32 * (words.length + 1))),
    ...Eip712.uintWord(BigInt.from(bytes.length)),
    ...bytes,
    ...List.filled((32 - bytes.length % 32) % 32, 0),
  ];

  static const claim = 'claim((address,uint256,bytes32,uint64),bytes)';
  static const spendWithSig = 'spendWithSig((address,uint256,bytes32,uint256,uint64),bytes)';
  static const transferWithSig = 'transferWithSig((address,address,uint256,uint256,uint64),bytes)';
}

/// Where v2 is, and its keys. From the environment ([from]), beside v1's (stardust_bridge.dart's StardustConfig), whose
/// chain, RPCs and signer key it shares.
class StardustV2Config {
  StardustV2Config({
    required this.chainId,
    required this.rpc,
    required String token,
    required String bridge,
    required this.signerKey,
    required this.payerKey,
    required this.fromBlock,
    this.maxPerClaim = 50000,
    this.deep = 3,
    this.window = 100,
    this.spendLife = const Duration(minutes: 15),
    this.voucherLife = const Duration(days: 30),
    this.resendAfter = const Duration(minutes: 3),
    this.claimGas = 200000,
    this.spendGas = 150000,
    this.maxGwei = ChainFees.defaultMaxGwei,
  }) : token = token.toLowerCase(),
       bridge = bridge.toLowerCase();

  final int chainId;
  final List<String> rpc;
  final String token, bridge;

  /// The bridge's voucher key (v1's: the v2 bridge is deployed with the same signer), and the payer's: the token's
  /// `spender`, which claims vouchers and submits spends and sends, paying their gas. Never logged or said.
  final List<int> signerKey, payerKey;

  /// The block the v2 contracts were deployed in, the most one voucher mints (the bridge's maxPerClaim, whole), how
  /// deep a block is read, and how many blocks one asking reads.
  final int fromBlock, maxPerClaim, deep, window;

  /// How long an asked spend may be signed, how long a voucher may be claimed, and how long a transaction sent is
  /// waited for before it is sent again.
  final Duration spendLife, voucherLife, resendAfter;

  /// The gas given a claim and a spend or send. Monad bills the whole limit, so they are kept near what is used: a v1
  /// claim to a new holder took 145,811 on Monad's testnet; a spend or send takes 54–89k on Ethereum's schedule
  /// (contracts/stardust/README.md), more on Monad's for its cold storage. At 102 gwei, 0.020 and 0.015 MON.
  final int claimGas, spendGas;

  /// The most the payer offers for a unit of gas, in gwei (`GHOST_STARDUST_MAX_GWEI`, 500 unless set; [ChainFees]).
  /// At 500 gwei a claim costs at most 0.1 of the chain's coin and a spend 0.075; Monad's own price is about 100.
  final int maxGwei;

  late final String payer = Secp256k1.addressOfScalar(payerKey);

  /// From the environment where `GHOST_STARDUST_V2_TOKEN`, `GHOST_STARDUST_V2_BRIDGE`, `GHOST_STARDUST_V2_FROM_BLOCK`
  /// and `GHOST_STARDUST_PAYER_KEY_FILE` are all set and good, and v1's [v1] is; null otherwise, and v2 is off. A
  /// payer key that is also the signer is refused: one key, one job.
  static StardustV2Config? from(Map<String, String> env, StardustConfig? v1) {
    if (v1 == null) return null;
    final token = (env['GHOST_STARDUST_V2_TOKEN'] ?? '').trim(), bridge = (env['GHOST_STARDUST_V2_BRIDGE'] ?? '').trim();
    final keyFile = (env['GHOST_STARDUST_PAYER_KEY_FILE'] ?? '').trim();
    final fromBlock = int.tryParse((env['GHOST_STARDUST_V2_FROM_BLOCK'] ?? '').trim()) ?? 0;
    if (!Eip712.isAddress(token) || !Eip712.isAddress(bridge) || keyFile.isEmpty || fromBlock <= 0) return null;
    List<int> key;
    try {
      key = Eip712.unhex(File(keyFile).readAsStringSync().trim());
      if (key.length != 32) return null;
    } catch (_) {
      return null;
    }
    if (Secp256k1.addressOfScalar(key) == v1.signer) return null;
    int number(String name, int or) => int.tryParse((env[name] ?? '').trim()) ?? or;
    return StardustV2Config(
      chainId: v1.chainId,
      rpc: v1.rpc,
      token: token,
      bridge: bridge,
      signerKey: v1.signerKey,
      payerKey: key,
      fromBlock: fromBlock,
      maxPerClaim: v1.maxPerClaim,
      deep: v1.deep,
      window: v1.window,
      spendLife: Duration(minutes: number('GHOST_STARDUST_V2_SPEND_MINUTES', 15)),
      voucherLife: Duration(days: number('GHOST_STARDUST_V2_VOUCHER_DAYS', 30)),
      maxGwei: ChainFees.maxGweiFrom(env),
    );
  }
}

/// What v2 reads of the chain beyond v1's: a call's one-word answer, and a transaction's receipt.
abstract class StardustV2Chain implements StardustChain {
  /// `eth_call` to [to] with [data] at the newest block: the least the RPCs say (the most with [most]), or null.
  Future<BigInt?> read(String to, List<int> data, {bool most = false, int? block});

  /// A transaction's receipt: 1 where it went through, 0 where it reverted, null where there is none yet.
  Future<int?> receipt(String tx);
}

/// What sends transactions: the payer key.
abstract class StardustSend {
  String get address;

  /// Sends a call to [to] with [gas]: its hash where an RPC took it, or null.
  Future<String?> send(String to, List<int> data, int gas);
}

/// v1's RPC reading, and v2's two more.
class RpcChainV2 extends RpcChain implements StardustV2Chain {
  RpcChainV2(super.urls, {super.post});

  @override
  Future<BigInt?> read(String to, List<int> data, {bool most = false, int? block}) async {
    final all = await ask('eth_call', [
      {'to': to, 'data': Eip712.hex0x(data)},
      block == null ? 'latest' : '0x${block.toRadixString(16)}',
    ]);
    if (all == null) return null;
    try {
      final said = [for (final r in all) BigInt.parse((r as String).substring(2), radix: 16)];
      return said.reduce((a, b) => (most ? a > b : a < b) ? a : b);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<int?> receipt(String tx) async {
    for (final url in urls) {
      final r = await askOne(url, 'eth_getTransactionReceipt', [tx]);
      if (r is Map && r['status'] is String) return int.tryParse((r['status'] as String).substring(2), radix: 16);
    }
    return null;
  }
}

/// The payer key, sending from this relay: claims of earnings' vouchers, and spends and sends people signed. It keeps
/// its own count of nonces, so several sent in one tick don't take the same one, and asks the RPCs again when they say
/// more (a restart, or one sent by hand).
///
/// **One send at a time** (audit of 2026-12-11, L19). A mint's tick, someone's signed spend and a username's write
/// all send from this key, and each reads the nonce, waits for the fees, signs and sends: two at once signed the same
/// nonce, the chain took one, and the other (a person's purchase, say) failed for no reason they could see. Each now
/// waits for the one before.
///
/// **A gap is filled.** The count kept here only ever rose, so a transaction an RPC took and the pool then dropped
/// left its nonce unused, and everything sent after it waited behind the gap until the relay was started again. Now:
/// where the chain's own count (the highest any RPC says, pending ones included) is still below the count kept here
/// [gapAfter] after the transaction with that nonce was sent, that transaction is no longer in any pool, and the next
/// send takes its nonce. This can never pay twice. What is sent again is never the dropped transaction itself but
/// whatever the caller sends next, and each thing sent is good once only on the chain's side whatever nonce carries
/// it: a voucher by its id, a spend or send by the wallet's own nonce in the token, a username's write by the
/// identity's nonce in the names contract. Were the "dropped" transaction still alive after all, it and the new one
/// would hold one nonce and the chain would take exactly one; the other is then sent again by its caller as any
/// failed send is (a spend is only called failed once its deadline is long past, when no block can take it).
///
/// **What it offers for gas** is [ChainFees]'s: the middle of what the RPCs say, never over [ceiling].
class PayerKey implements StardustSend {
  PayerKey({required this.chainId, required this.rpc, required this.key, int maxGwei = ChainFees.defaultMaxGwei, Future<Object?> Function(String url, Map<String, Object?> body)? post, DateTime Function()? now})
    : ceiling = BigInt.from(maxGwei) * ChainFees.gwei,
      _post = post,
      _now = now ?? DateTime.now;

  final int chainId;
  final List<String> rpc;
  final List<int> key;
  final Future<Object?> Function(String url, Map<String, Object?> body)? _post;
  final DateTime Function() _now;
  int _next = 0, _n = 0;

  /// The most offered for a unit of gas ([ChainFees]; `GHOST_STARDUST_MAX_GWEI`, 500 gwei unless set). [StardustV2]
  /// sets it from its settings, so whoever makes the key need not.
  BigInt ceiling;

  /// How long after a transaction was sent the chain's count may stay below its nonce before it is taken as dropped.
  /// A pool counts a transaction it holds at once, and Monad makes a block in under a second; two minutes is far past
  /// an RPC that is merely behind.
  static const gapAfter = Duration(minutes: 2);

  /// When the transaction with each nonce was sent (those the chain doesn't yet count), and the line sends wait in.
  final Map<int, int> _sentAt = {};
  Future<void> _line = Future.value();

  @override
  late final String address = Secp256k1.addressOfScalar(key);

  Future<Object?> _ask(String url, String method, List<Object?> params) {
    final body = {'jsonrpc': '2.0', 'id': ++_n, 'method': method, 'params': params};
    final post = _post;
    return post != null ? post(url, body) : RpcChain.postTo(url, body);
  }

  /// What each RPC that answers says of [method].
  Future<List<BigInt>> _all(String method, List<Object?> params) async {
    final said = <BigInt>[];
    for (final url in rpc) {
      final n = ChainFees.number(await _ask(url, method, params));
      if (n != null) said.add(n);
    }
    return said;
  }

  @override
  Future<String?> send(String to, List<int> data, int gas) {
    final mine = _line.then((_) => _send(to, data, gas));
    _line = mine.then((_) {}, onError: (_) {});
    return mine;
  }

  Future<String?> _send(String to, List<int> data, int gas) async {
    try {
      // The nonce is the highest any RPC says (one that is behind says less, never more than was sent), or the count
      // kept here where that is more: unless what was sent with the chain's count is long gone (the class's words).
      final counts = await _all('eth_getTransactionCount', [address, 'pending']);
      final price = ChainFees.middle(await _all('eth_gasPrice', const []));
      if (counts.isEmpty || price == null) return null;
      final fees = ChainFees.bid(price, ChainFees.middle(await _all('eth_maxPriorityFeePerGas', const [])) ?? StardustGuardian.leastTip, ceiling);
      // Dearer than the ceiling: not sent, and tried again by whoever asked, as a send that failed is.
      if (fees == null) return null;
      final pending = counts.reduce((a, b) => a > b ? a : b).toInt();
      final now = _now().millisecondsSinceEpoch;
      _sentAt.removeWhere((n, _) => n < pending);
      var nonce = max(_next, pending);
      if (pending < _next) {
        final at = _sentAt[pending];
        if (at == null || now - at >= gapAfter.inMilliseconds) nonce = pending;
      }
      final raw = Eip1559Tx(chainId: chainId, nonce: nonce, maxPriorityFee: fees.tip, maxFee: fees.maxFee, gas: gas, to: to, data: data).signed(key);
      final hash = Eip712.hex0x(keccak256(raw));
      var took = false;
      for (final url in rpc) {
        final got = await _ask(url, 'eth_sendRawTransaction', [Eip712.hex0x(raw)]);
        if (got is String && got.toLowerCase() == hash) took = true;
      }
      if (took) {
        _sentAt[nonce] = now;
        if (nonce + 1 > _next) _next = nonce + 1;
      }
      return took ? hash : null;
    } catch (_) {
      return null;
    }
  }
}

class _Read {
  _Read(this.value, this.at);
  final BigInt value;
  DateTime at;
  bool stale(DateTime now) => now.difference(at) > StardustV2.balanceLife;
}

/// Stardust minted to a wallet: [key] its name here, [id] the voucher's id while one is signed ([ids] those signed
/// before it, past their deadline), [state] waiting (its time not come, or not signed yet), signed, sent or claimed.
class _Mint {
  _Mint({required this.key, required this.who, required this.to, required this.n, required this.why, required this.by, required this.at, this.notBefore = 0, this.ref, this.move});
  final String key, why, by;
  final String? ref, move;
  String who, to, state = 'waiting';
  final int n, at, notBefore;
  String? id, sig, tx;
  int deadline = 0, sentAt = 0, retryAt = 0;
  final List<String> ids = [];

  List<int> call() => Abi.tupleAndBytes(
    Abi.claim,
    [Eip712.addressWord(to), Eip712.uintWord(BigInt.from(n) * StardustV2.unit), Eip712.unhex(id!), Eip712.uintWord(BigInt.from(deadline))],
    Eip712.unhex(sig!),
  );

  Map<String, Object?> toJson() => {
    'key': key, 'who': who, 'to': to, 'n': n, 'why': why, 'by': by, 'at': at, 'notBefore': notBefore, 'ref': ?ref, 'move': ?move,
    'state': state, 'id': ?id, 'sig': ?sig, 'tx': ?tx, 'deadline': deadline, 'sentAt': sentAt, 'retryAt': retryAt, 'ids': ids,
  };

  factory _Mint.fromJson(Map j) => _Mint(
    key: j['key'] as String,
    who: j['who'] as String,
    to: j['to'] as String,
    n: (j['n'] as num).toInt(),
    why: j['why'] as String,
    by: j['by'] as String,
    at: (j['at'] as num).toInt(),
    notBefore: (j['notBefore'] as num?)?.toInt() ?? 0,
    ref: j['ref'] as String?,
    move: j['move'] as String?,
  )
    ..state = j['state'] as String
    ..id = j['id'] as String?
    ..sig = j['sig'] as String?
    ..tx = j['tx'] as String?
    ..deadline = (j['deadline'] as num?)?.toInt() ?? 0
    ..sentAt = (j['sentAt'] as num?)?.toInt() ?? 0
    ..retryAt = (j['retryAt'] as num?)?.toInt() ?? 0
    ..ids.addAll((j['ids'] as List? ?? const []).cast<String>());
}

/// A spend or send asked for: [ask] the app's handle on it, [from] the wallet, [to] a send's receiving wallet (null for
/// a spend, a send to someone with no wallet included, whose [what] names it), [same] what makes two askings the same
/// thing, [state] asked, sending, sent, mined (in a block), done (final) or failed.
class _Spend {
  _Spend({required this.ask, required this.who, required this.from, required this.kind, required this.n, required this.what, required this.to, required this.toId, required this.same, required this.keep, required this.says, required this.nonce, required this.deadline, required this.at});
  final String ask, from, kind, same, says;
  final String? what, to, toId;
  String who, state = 'asked';
  final int n, nonce, deadline, at;
  final Map<String, Object?> keep;
  String? sig, tx;
  int sentAt = 0;

  BigInt get amount => BigInt.from(n) * StardustV2.unit;

  List<int> digest(int chainId, String token) => to == null
      ? StardustV2Typed.spendDigest(chainId, token, from: from, amount: amount, what: Eip712.unhex(what!), nonce: nonce, deadline: deadline)
      : StardustV2Typed.transferDigest(chainId, token, from: from, to: to!, amount: amount, nonce: nonce, deadline: deadline);

  List<int> call() => to == null
      ? Abi.tupleAndBytes(Abi.spendWithSig, [
          Eip712.addressWord(from), Eip712.uintWord(amount), Eip712.unhex(what!), Eip712.uintWord(BigInt.from(nonce)), Eip712.uintWord(BigInt.from(deadline)),
        ], Eip712.unhex(sig!))
      : Abi.tupleAndBytes(Abi.transferWithSig, [
          Eip712.addressWord(from), Eip712.addressWord(to!), Eip712.uintWord(amount), Eip712.uintWord(BigInt.from(nonce)), Eip712.uintWord(BigInt.from(deadline)),
        ], Eip712.unhex(sig!));

  Map<String, Object?> toJson() => {
    'ask': ask, 'who': who, 'from': from, 'kind': kind, 'n': n, 'what': ?what, 'to': ?to, 'toId': ?toId, 'same': same,
    'keep': keep, 'says': says, 'nonce': nonce, 'deadline': deadline, 'at': at, 'state': state, 'sig': ?sig, 'tx': ?tx, 'sentAt': sentAt,
  };

  factory _Spend.fromJson(Map j) => _Spend(
    ask: j['ask'] as String,
    who: j['who'] as String,
    from: j['from'] as String,
    kind: j['kind'] as String,
    n: (j['n'] as num).toInt(),
    what: j['what'] as String?,
    to: j['to'] as String?,
    toId: j['toId'] as String?,
    same: j['same'] as String,
    keep: (j['keep'] as Map? ?? const {}).cast<String, Object?>(),
    says: j['says'] as String? ?? '',
    nonce: (j['nonce'] as num).toInt(),
    deadline: (j['deadline'] as num).toInt(),
    at: (j['at'] as num).toInt(),
  )
    ..state = j['state'] as String
    ..sig = j['sig'] as String?
    ..tx = j['tx'] as String?
    ..sentAt = (j['sentAt'] as num?)?.toInt() ?? 0;
}
