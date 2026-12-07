part of 'account.dart';

/// Starting over with new keys (docs/COMPROMISE_RECOVERY.md; stage 3, the write side): for someone who thinks a device
/// of theirs was copied. New recovery words, a new identity made from them, a new password, and a move statement
/// (lib/net/move_statement.dart) carried to the relay, to friends, to circles, with paired computers forgotten and My
/// files copied to the new words' drive. Shipped off ([on]) until stage 4.
///
/// What happens, in order (each step is kept as it is done, in the install's secure storage, so a device that stops
/// half way goes on from there as it starts again):
///
/// 1. **Made** ([begin]): the new words, identity and password, the move statement, and the old words, identity and
///    account device kept beside them. Nothing is said anywhere yet.
/// 2. **Switched**: the new account put on the relay and this device listed under it (both through the connection the
///    app has now, the old identity's), this install's forward-secrecy keys and circle inbox made anew, the new words
///    and identity made this install's, and the app started again. Like [Account.finish], the new identity is written
///    before anything hangs off it; unlike it, every conversation, circle and file here stays.
/// 3. **The relay** ([run], after the start): the move handed to it from the new identity (`{"dir": "move"}`) before any
///    device or friend is told (section 3), then the account's part (`acct-move`, signed by both account keys).
/// 4. **Told**: each friend (a `moved` envelope, in the clear: a friend can open nothing sealed by the new keys until
///    they know them, and the statement carries them), each circle's room (`was` with the statement, and for a circle
///    this person owns a manifest handing it to the new keys, `om`), every paired computer forgotten, and My files
///    copied to the new drive and emptied from the old. Each is tried again as the app runs until it is done.
/// 5. **Done**: the old words and identity deleted from this device.
class Recovery extends ChangeNotifier {
  Recovery(this.account, {RecoveryWorld? world, Duration? again}) : _world = world, _again = again ?? const Duration(minutes: 2);

  /// The switch: the flow is offered only while it is on (stage 4: on for everyone, Matt, 2026-12-07). What [run] does
  /// for a start already made goes on either way.
  static bool on = true;

  static Recovery? _instance;
  static Recovery get instance => _instance ??= Recovery(Account.instance);
  static set instance(Recovery? r) => _instance = r;

  final Account account;
  RecoveryWorld? _world;
  RecoveryWorld get world => _world ??= AppRecoveryWorld();
  final Duration _again;

  /// Where what it keeps is written: the install's secure storage, since it holds the old and new words.
  static const secretName = 'recovery';

  Map<String, Object?>? _s;
  Timer? _timer;
  bool _running = false;

  /// Where the start over stands, for Settings › Security and the progress page; null where none was made here.
  RecoveryProgress? get progress => _s == null ? null : RecoveryProgress._(_s!);

  /// A start over made here and not finished.
  bool get underway => _s != null && _s!['step'] != 'done';

  /// Why this device can't start over, in words a person can be shown; null where it can.
  String? get whyNot {
    if (!account.signedIn) return 'Sign in to your account first.';
    if (!Account.keepsWords) return 'Start over on your phone or computer: a browser keeps no recovery words.';
    if (Sms.paired) return 'This computer is the same you as your phone: start over on your phone, and pair this computer again after.';
    if (underway) return 'You\'re starting over already.';
    return null;
  }

  /// Reads what was kept, and goes on with a start over made here.
  Future<void> start() async {
    _s = await _read();
    notifyListeners();
    if (underway) {
      // A moment for the routes, friends and circles to start: what is told goes through them.
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 15), () => unawaited(_turn()));
    }
  }

  Future<Map<String, Object?>?> _read() async {
    try {
      final text = await account.port.secretRead(secretName);
      if (text == null || text.isEmpty) return null;
      final j = jsonDecode(text);
      return j is Map ? j.cast<String, Object?>() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _keep() async {
    final s = _s;
    await account.port.secretKeep(secretName, s == null ? '' : jsonEncode(s));
    notifyListeners();
  }

  /// Starts over: [draft]'s words (shown and confirmed) and [password] (new, required) become this account's, and the
  /// app starts again as the new identity ([run] goes on from there). True where the app started again by itself.
  /// Throws [AccountError] where it can't, with nothing changed.
  Future<bool> begin(AccountDraft draft, String password) async {
    final why = whyNot;
    if (why != null) throw AccountError(why);
    if (password.length < 10) throw AccountError('A password is at least 10 characters.');
    final oldWords = await account._keptWords();
    final oldAddress = account.address!;
    if (oldWords == null || Account._keysOf(oldWords).address != oldAddress) throw AccountError('This device\'s copy of the account can\'t be read. Sign in again.');
    if (draft.words.join(' ') == oldWords.join(' ')) throw AccountError('Those are your words now: new ones are needed.');
    final oldIdentity = NetKeys.fromScalar(await account.port.identityExport());
    final newKeys = Account._keysOf(draft.words);
    final newIdentity = AccountCrypto.identityOf(newKeys.seed);
    final pk = await PasswordKey.make(password);
    final mv = await MoveStatement.make(KeysSigner(oldIdentity), KeysSigner(newIdentity), device: account.device);
    _s = {
      'v': 1,
      'step': 'made',
      'at': DateTime.now().millisecondsSinceEpoch,
      'ow': oldWords.join(' '),
      'oa': oldAddress,
      'oi': NetCrypto.hex(oldIdentity.scalar),
      'od': account.device,
      'nw': draft.words.join(' '),
      'na': newKeys.address,
      'ni': NetCrypto.hex(newIdentity.scalar),
      'pk': pk.toJson(),
      'mv': mv.toJson(),
      'friends': <String>[],
      'circles': <String>[],
      'drive': <String, Object?>{},
    };
    await _keep();
    return _switch();
  }

  /// Step 2: the new account on the relay, this device listed under it, and the new identity made this install's.
  Future<bool> _switch() async {
    final s = _s!;
    final words = (s['nw'] as String).split(' ');
    final keys = Account._keysOf(words);
    final identity = NetKeys.fromScalar(NetCrypto.unhex(s['ni'] as String));
    final pk = PasswordKey.fromJson(s['pk'] as String)!;
    // The backup as this install is now: its profile, friends and circles, under the new identity.
    final backup = account.profiles.fill(AccountBackup(words: words, identity: NetCrypto.hex(identity.scalar), mode: 'seed'));
    final sealed = await account._put(keys, identity, backup, pk);
    // A device number of the new account's: the old account's list, which the copier may have read, is no part of it.
    account._newDevice();
    await account._addDevice(keys.key, keys.address);
    // What this install held for the old identity and the copier holds too: made anew (forward secrecy's prekeys, the
    // circles' inbox), so nothing sealed to the new identity opens with a copied key.
    await world.wipeIdentityKeys();
    await account._keepKeys(words, pk);
    account.store.set('acct_pw_auto', '');
    account._keepHere(address: keys.address, mode: 'seed', sealed: sealed);
    await account.port.identityImport(identity.scalar, identity.public);
    s['step'] = 'switched';
    await _keep();
    return account.restart();
  }

  /// One turn of everything still to do, and the next turn set where anything is left.
  Future<void> _turn() async {
    try {
      await run();
    } finally {
      _timer?.cancel();
      if (underway) _timer = Timer(_again, () => unawaited(_turn()));
    }
  }

  /// Does what is left of a start over made here (steps 3 to 5): each part kept as it is done, so a turn that can't
  /// reach the relay, a friend or a circle leaves it for the next.
  Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      final s = _s;
      if (s == null || s['step'] == 'done') return;
      // Cut short before the new identity was this install's: finished now.
      if (s['step'] == 'made') {
        await _switch();
        return;
      }
      final mv = MoveStatement.check(s['mv'], now: DateTime.utc(9999));
      if (mv == null) return;
      // Signed in to something else since (another account, by its words): what was started is let go.
      if (NetKeys.fromScalar(await account.port.identityExport()).id != mv.n) {
        s['problem'] = 'other';
        return _finish();
      }
      if (!await _relay(s, mv)) return;
      // This device's own move, as every reader keeps it: the old id is no one here now either, and its circles fold it.
      Moves.instance.take(mv);
      if (!await world.ready()) return;
      final old = KeysSigner(NetKeys.fromScalar(NetCrypto.unhex(s['oi'] as String)));
      final friends = {...(s['friends'] as List).cast<String>()};
      final told = await world.tellFriends(mv, friends);
      s['friends'] = [...friends];
      s['friendsOf'] = told.of;
      final circles = {...(s['circles'] as List).cast<String>()};
      final said = await world.tellCircles(old, mv, circles);
      s['circles'] = [...circles];
      s['circlesOf'] = said.of;
      if (s['computers'] != true && await world.forgetComputers()) s['computers'] = true;
      final drive = (s['drive'] as Map).cast<String, Object?>();
      final copied = await world.copyDrive(Me.mineKeyOf((s['ow'] as String).split(' ')), Me.mineKeyOf((s['nw'] as String).split(' ')), drive);
      s['drive'] = drive;
      await _keep();
      if (told.told >= told.of && said.told >= said.of && s['computers'] == true && copied) await _finish();
    } catch (_) {
      // Tried again on the next turn.
    } finally {
      _running = false;
    }
  }

  /// Step 3: the move handed to the relay, then the account's part. True once the relay has heard both (or said the old
  /// keys were moved before, by someone else: what is left goes on, and is contested where it is heard).
  Future<bool> _relay(Map<String, Object?> s, MoveStatement mv) async {
    if (s['relay'] == null) {
      final m = await account.relay.ask({'dir': 'move', 'move': mv.toJson()});
      if (m['ok'] == true) {
        s['relay'] = m['contested'] == true ? 'contested' : 'ok';
        s['listed'] = m['listed'] == true;
      } else if (m['err'] == 'late' || m['err'] == 'taken') {
        // The old keys were moved to other new keys first, and the day for saying so is over (late), or twice already.
        s['relay'] = 'beaten';
      } else {
        s['problem'] = '${m['err']}';
        await _keep();
        return false;
      }
      await _keep();
    }
    if (s['acct'] == null) {
      if (s['relay'] == 'beaten') {
        s['acct'] = 'skipped';
      } else {
        final oldKeys = Account._keysOf((s['ow'] as String).split(' '));
        final newKeys = Account._keysOf((s['nw'] as String).split(' '));
        final body = jsonEncode({'op': 'move', 'a': oldKeys.address, 'to': newKeys.address, 'by': account.relay.hubId, 'at': DateTime.now().millisecondsSinceEpoch, 'move': mv.toJson()});
        final bytes = utf8.encode(body);
        await account.relay.ask({
          'dir': 'acct-move',
          'body': body,
          'sig': NetCrypto.hex(AccountCrypto.sign(oldKeys.key, bytes)),
          'sig2': NetCrypto.hex(AccountCrypto.sign(newKeys.key, bytes)),
        });
        s['acct'] = 'ok';
      }
      await _keep();
    }
    return true;
  }

  /// Step 5: the old words and identity deleted from this device; what is said of how it went is kept.
  Future<void> _finish() async {
    final s = _s!;
    for (final k in const ['ow', 'oi', 'nw', 'ni', 'pk']) {
      s.remove(k);
    }
    s['step'] = 'done';
    s['done'] = DateTime.now().millisecondsSinceEpoch;
    _timer?.cancel();
    await _keep();
  }

  /// Forgets what was kept of a start over that is finished, so the done page isn't shown again.
  Future<void> dismiss() async {
    if (underway) return;
    _s = null;
    await _keep();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Where a start over stands ([Recovery.progress]).
class RecoveryProgress {
  RecoveryProgress._(Map<String, Object?> s)
      : done = s['step'] == 'done',
        switched = s['step'] != 'made',
        relay = s['relay'] as String?,
        friendsTold = (s['friends'] as List? ?? const []).length,
        friendsOf = s['friendsOf'] as int?,
        circlesTold = (s['circles'] as List? ?? const []).length,
        circlesOf = s['circlesOf'] as int?,
        computers = s['computers'] == true,
        filesCopied = ((s['drive'] as Map?)?['copied'] as int?) ?? 0,
        filesOf = (s['drive'] as Map?)?['of'] as int?,
        driveDone = (s['drive'] as Map?)?['done'] == true,
        problem = s['problem'] as String?,
        at = DateTime.fromMillisecondsSinceEpoch((s['at'] as int?) ?? 0);

  final bool done, switched, computers, driveDone;

  /// What the relay said: 'ok', 'contested' (another new key was claimed too, within the day), 'beaten' (the old keys
  /// were moved to other new keys first); null while it hasn't been reached.
  final String? relay;
  final int friendsTold, circlesTold, filesCopied;

  /// How many there are to tell or copy; null until it was counted.
  final int? friendsOf, circlesOf, filesOf;
  final String? problem;
  final DateTime at;

  /// Whether someone else's new keys were claimed for the old ones too: friends see "two new keys".
  bool get contested => relay == 'contested' || relay == 'beaten';
}

/// What a start over tells and copies, apart from the account and the relay: the app's own ([AppRecoveryWorld]), or a
/// test's.
abstract class RecoveryWorld {
  /// Whether friends and circles are read in (they start a moment after the app): nothing is counted before.
  Future<bool> ready();

  /// This install's forward-secrecy keys and circle inbox, made for the old identity, forgotten.
  Future<void> wipeIdentityKeys();

  /// [mv] told to each friend not in [done], who are added as they are told; how many of how many are told.
  Future<({int told, int of})> tellFriends(MoveStatement mv, Set<String> done);

  /// [mv] said in each circle's room not in [done] (by seed), signed by [old] as each 'was' is, and an owned circle
  /// handed to the new keys; how many of how many.
  Future<({int told, int of})> tellCircles(NetSigner old, MoveStatement mv, Set<String> done);

  /// Every computer paired with this phone forgotten; true once done (or there are none to forget here).
  Future<bool> forgetComputers();

  /// One turn of copying My files from the drive [oldMine] makes to [newMine]'s, what is done kept in [kept]; true once
  /// the old drive is empty.
  Future<bool> copyDrive(List<int> oldMine, List<int> newMine, Map<String, Object?> kept);
}
