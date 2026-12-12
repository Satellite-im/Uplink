import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'handles.dart';
import 'kept_whole.dart';
import 'move.dart';
import 'moves.dart';
import 'p256.dart';
import 'secp256k1.dart';
import 'sha256.dart';

/// Uplink accounts (Matt, 2026-11-17: "We need to have a way to login to existing accounts. We might need to add password
/// based authentication as well as SMS verification for verified numbers"; "i also want accounts to be generated based on
/// ethereum type addresses with a recovery seed we can back up"). The app makes an account from twelve recovery words: an
/// Ethereum-style address is its id, and a backup of the Uplink identity is sealed twice on the phone, once with the
/// password and once with the words (lib/account/account_crypto.dart in the app). This keeps the two sealed blobs, and
/// can open neither.
///
/// - **An account** is kept by its address: the Uplink identity it belongs to (the hub's name for it and its P-256 key,
///   with that key's signature over the address as proof it agreed), the two blobs, and the devices signed in to it.
///   One account to an identity.
/// - **Writes** (`acct-put`, `acct-devices`, `acct-delete`, and reading the words' blob, `acct-seed`) carry `body`, a
///   JSON string, and `sig`, the account key's EIP-191 signature over it (65 bytes as hex). Whoever's signature
///   recovers to the address is the account. The body names its op, the address, the hub name it is said from (so it
///   cannot be replayed from another connection) and the time (ten minutes either way).
/// - **Signing in by username** (`acct-find`, then `acct-get`): the username's holder is looked up (handles.dart) and its
///   account found. Where that identity verified a phone number, the password's blob is handed over only after a fresh
///   code texted to that number is checked (handles.dart's texting and its limits; `acct-text` asks for it, with the
///   number typed, which has to be the one verified). Either way the blob goes only to an install that shows it knows
///   the password: `acct-find` gives the blob's Argon2id settings and salt, the install makes the key and from it a
///   proof (HKDF), and `acct-get` carries the proof, whose SHA-256 the account keeps (`pwv`). So nobody can take the
///   blob away and try passwords against it; guesses come here, a few an hour for each account.
/// - **Approved by a device** (`approval`, GHOST_ACCT_APPROVAL=1; the app's docs/DEVICE_APPROVAL.md): a password alone
///   no longer joins an account. Without a texted code, the blob is handed over only once a device already signed in
///   has approved the asking identity (`acct-ask` told to the account's connections, `acct-answer` signed with the
///   identity's key, `acct-go` told to the asker). The recovery words need no approval.
/// - **Limited**: lookups and downloads per connection and per account each hour; [maxBlob] for each blob, [maxAccounts]
///   in all; [maxDevices] each.
///
/// An app from before this (0.9.4 and earlier) never says any `acct-` message, and nothing it does say is answered
/// differently: the hub sends these here and everything else where it went before.
class Accounts {
  Accounts({this.dataDir, this.handles, this.moves, DateTime Function()? now, this.verbose = false, this.approval = false, int? newADay, int? most, int? megabytes, Random? random})
      : _now = now ?? DateTime.now,
        newADay = _over0(newADay, newAccountsADay),
        most = _over0(most, maxAccounts),
        megabytes = _over0(megabytes, defaultMegabytes),
        _random = random ?? Random.secure();

  /// A limit as set, or [otherwise] where it isn't a number over 0: a slip in the env file never shuts everyone out.
  static int _over0(int? set, int otherwise) => set != null && set > 0 ? set : otherwise;

  /// Whether a sign-in by password with no texted code waits for a device already signed in to approve it
  /// (GHOST_ACCT_APPROVAL=1). Off, everything is answered as it was before approvals.
  final bool approval;
  final Random _random;

  /// Retired identities (moves.dart): an account moves with its identity (`acct-move`), and "This wasn't me" is said
  /// here (`acct-wasnt`), being signed by the account. None where null: neither is answered.
  final Moves? moves;

  final Directory? dataDir;

  /// Usernames and verified numbers, and texting a code (handles.dart). Without it, signing in by username is off.
  final Handles? handles;
  final bool verbose;
  final DateTime Function() _now;

  /// What this answers.
  static const dirs = {'acct-put', 'acct-find', 'acct-text', 'acct-get', 'acct-answer', 'acct-seed', 'acct-devices', 'acct-hello', 'acct-leave', 'acct-delete', 'acct-move', 'acct-wasnt'};

  // --- accounts that moved to new keys (the app's docs/COMPROMISE_RECOVERY.md, section 4) ------------------------------

  /// Tombstones, by the old address: an account that moved (`acct-move`) keeps only {a: its address, to: the new one,
  /// id: its old identity, day, move: the statement}, and, for the window alone ([Moves.window], `until`), its devices'
  /// numbers and hub names, so "This wasn't me" can still be checked; and its password's proof and settings (`pwv`,
  /// `kdf`), never its blobs, so a sign-in with the old password is told it moved rather than that it is wrong. Both
  /// blobs and the device list go.
  final Map<String, Map<String, Object?>> _tombs = {};

  /// The old identity of each tombstone, and the new address of each, to its old address.
  final Map<String, String> _tombById = {};
  final Map<String, String> _tombTo = {};

  /// A tombstone as it is said: {a, to, day, move}.
  static Map<String, Object?> _tombSaid(Map<String, Object?> t) => {'a': t['a'], 'to': t['to'], 'day': t['day'], 'move': t['move']};

  /// What a sign-in to an account that moved is told.
  static String movedWords(Object? day) => 'This account moved to new keys on $day. Sign in with your new recovery words or your new password.';

  /// The tombstone of the account at [address], as it is said; null where it didn't move.
  Map<String, Object?>? tombOf(String address) {
    final t = _tombs[address.toLowerCase()];
    return t == null ? null : _tombSaid(t);
  }

  /// What says the account of the identity [id] moved, where it did: its tombstone, else (the identity moved and its
  /// account was never moved with `acct-move`) the account's address and the day of the identity's move.
  Map<String, Object?>? _movedFor(String id) {
    final tomb = _tombById[id];
    if (tomb != null) return _tombSaid(_tombs[tomb]!);
    final e = moves?.of(id);
    final address = _byId[id];
    if (e == null || address == null) return null;
    return {'a': address, 'to': null, 'day': DateTime.fromMillisecondsSinceEpoch(e.move.t, isUtc: true).toIso8601String().substring(0, 10), 'move': e.move.json};
  }

  /// Whether a move of [o]'s made on account device [d] and said from the hub device name [device] is listed: [d] is on
  /// the device list of [o]'s account (or its tombstone's, within the window), and where that entry names its hub name
  /// (`h`, GMFB-53), the move was said from it. A device listed before builds said their hub names is taken by its
  /// number alone.
  bool listedMove(String o, String d, String device) {
    if (d.isEmpty) return false;
    final address = _byId[o] ?? _tombById[o];
    if (address == null) return false;
    final list = _accounts[address]?['devices'] ?? _tombDevices(address);
    if (list is! List) return false;
    for (final x in list) {
      if (x is Map && x['d'] == d) return x['h'] is! String || x['h'] == device;
    }
    return false;
  }

  /// A tombstone's devices while its window lasts; null after (they are let go then).
  List? _tombDevices(String address) {
    final t = _tombs[address];
    if (t == null) return null;
    final until = t['until'];
    if (until is! int || _now().millisecondsSinceEpoch >= until) {
      if (t.remove('devices') != null) {
        t.remove('until');
        _changed();
      }
      return null;
    }
    return t['devices'] as List?;
  }

  /// A sealed blob as the app makes it: the backup is a few hundred bytes, friends and circles gzipped beside it.
  static const maxBlob = 64 * 1024;

  /// [maxAccounts]: the most accounts kept. [maxDevices]: the most devices signed in to one account. [skew]: how far
  /// from this server's clock the time in a signed body may be.
  static const maxAccounts = 2000;
  static const maxDevices = 20;

  /// The most an `acct-devices` body may be: the app's are a couple of hundred bytes (a device's number, a name of 60
  /// letters at most, a platform). Each removal's body is kept ([acct-devices], `gone`), so this bounds what one account
  /// can make the server keep: [maxDevices] of them.
  static const maxDevicesBody = 2048;
  static const skew = Duration(minutes: 10);

  /// Lookups by username, and blobs handed over, per connection and per account, in an hour. The account's ten are
  /// what a guess is held to where nothing says where it came from ([_mayGuess]).
  static const findsAnHour = 30;
  static const getsAnHour = 6;
  static const getsForAccountAnHour = 10;

  /// Guesses at an account's password by where they come from (audit of 2026-12-11, M17; Matt: "Count by address").
  /// Counted by the account alone, ten wrong guesses an hour from anyone locked the owner out, hour after hour. Now
  /// each place (the address the hub counts a connection by) has its own [guessesAnHourAPlace] at an account, and
  /// after [guessWaitAfter] wrong ones in a day waits before the next, twice as long each time ([guessWaitFirst] to
  /// [guessWaitMost]); a stranger's wrong guesses cost the owner, somewhere else, nothing. Over them all an account
  /// takes [guessesADay] tries in a day from everywhere together, right or wrong: a right one past that is refused
  /// too, or guessing would have no end. The same for a number typed for an account's verified one
  /// ([numbersAnHourAPlace], [numbersADay]).
  static const guessesAnHourAPlace = 10;
  static const guessesADay = 200;
  static const guessWaitAfter = 3;
  static const guessWaitFirst = Duration(seconds: 15);
  static const guessWaitMost = Duration(hours: 1);
  static const numbersAnHourAPlace = 5;
  static const numbersADay = 100;

  /// What one place may add to the accounts kept in a day: bytes of blobs, and accounts made (M19: identities and
  /// addresses cost nothing, and 2,049 made-up accounts were all of [maxBytes], after which nobody could make one).
  /// Most accounts are a few kilobytes, the largest 128.
  static const putBytesADayAPlace = 2 << 20;
  static const newAccountsADayAPlace = 100;

  /// What everyone together may add in a day (UTC): accounts made and their blobs; and, counted apart so that a flood
  /// of made-up ones leaves it alone, how much those already here may grow (the relay's second audit, 2026-12-12: one
  /// address is a place of its own through each relay, so a share for each place alone held nobody). On 2026-12-12 the
  /// main relay kept 160 accounts in 1.8 MB, and the most made in a day were 51.
  ///
  /// [newADay] is a setting (GHOST_ACCT_NEW_A_DAY), and the bytes those made in a day may be go with it, [eachNew] for
  /// each; how much those here may grow goes with [megabytes].
  final int newADay;
  static const newAccountsADay = 500;
  static const eachNew = 8 << 10;
  int get newBytesADay => max(newADay * eachNew, 2 * maxBlob);
  int get growthADay => maxBytesForNew ~/ 4;

  /// `acct-hello` from one place in an hour (L21: it was not counted at all, and says whether an address has an
  /// account). A device asks once as it starts.
  static const hellosAnHourAPlace = 3000;

  /// The most a signed body may be, by what it is for: a backup's two blobs and what goes with them, or a few lines
  /// (L25: every kind was hashed whole up to three blobs' length before anything was known of who sent it).
  static const maxPutBody = 2 * maxBlob + 4096;
  static const maxSmallBody = 4096;
  // Signed changes (acct-put, acct-devices, acct-delete) from one connection in an hour.
  static const writesAnHour = 60;

  /// A number typed for an account's verified one that is not it, per connection and per account in an hour: without
  /// these, trying numbers one after another would find out whose number an account has.
  static const numbersAnHour = 5;
  static const numbersForAccountAnHour = 5;

  /// After a right code, how long that connection may go on trying the password without another.
  static const passedFor = Duration(minutes: 10);

  /// All the blobs kept, in bytes: identities and addresses cost nothing to make, so [maxAccounts] alone would let one
  /// person fill the server's memory and disk. They are all in memory, on a relay that may have 300 MB for everything,
  /// so it is what fits there (it was 256 MB). New accounts stop at [maxBytesForNew]: what is past it is for those
  /// already here. They can always sign in, and save what takes no more room; and, up to [maxBytesAtAll], past every
  /// other limit, a backup that is small whole ([alwaysKept]) or has grown by a little today ([alwaysGrows]): the same
  /// things sealed again are seldom the same length.
  ///
  /// [megabytes] (GHOST_ACCT_MB) is where new accounts stop, and the rest goes with it; [most] (GHOST_ACCT_MOST) is how
  /// many there may be. How far each can go is in README.md, "Accounts' limits".
  final int megabytes, most;
  static const defaultMegabytes = 16;
  int get maxBytesForNew => megabytes << 20;
  int get maxBytes => maxBytesForNew * 3 ~/ 2;
  int get maxBytesAtAll => maxBytesForNew * 5 ~/ 2;
  static const alwaysKept = 4 << 10;
  static const alwaysGrows = 1 << 10;

  /// address (lower case) -> {id, key, bind, pw, pwv, seed, at, devices: [{d, n, p, at, seen}]}; `over` on one waiting
  /// for the account at that address to move to it ([_mayStartOver]).
  final Map<String, Map<String, Object?>> _accounts = {};
  // The hub's name for an identity -> its account's address.
  final Map<String, String> _byId = {};

  // When each thing limited by the hour was last done, by connection (the hub's name) or, for the `For` ones, by the
  // account's address: what [_room] counts.
  final Map<String, List<DateTime>> _finds = {};
  final Map<String, List<DateTime>> _gets = {};
  final Map<String, List<DateTime>> _writes = {};
  final Map<String, List<DateTime>> _numbers = {};
  final Map<String, List<DateTime>> _hellos = {};

  /// When each place added to the accounts in the last day, and how many bytes (0 and up) and whether an account was
  /// made: what [putBytesADayAPlace] and [newAccountsADayAPlace] count. In memory.
  final Map<String, List<({int at, int bytes, bool made})>> _putBy = {};

  // --- guesses, kept across restarts (L20: in memory, every restart gave ten more at once) -----------------------------

  /// When each guess was made (ms), at most a day back, by `kind|address` (every try at the account, from anywhere)
  /// and by `kind|address|where` (the wrong ones from one place; `?` for all those whose place is not known). `kind`
  /// is `p` for a password, `n` for a number. A place is kept as a hash's first half, never the address.
  final Map<String, List<int>> _tries = {};
  bool _triesDirty = false;
  Timer? _triesSoon;

  static bool _placed(String place) => place.isNotEmpty && !place.endsWith('|');
  static String _where(String place) => _placed(place) ? hexOf(sha256(utf8.encode('ghost-place v1|$place'))).substring(0, 16) : '?';

  List<int> _freshTries(String key, int now) {
    final l = _tries[key];
    if (l == null) return const [];
    l.removeWhere((t) => now - t > Duration.millisecondsPerDay);
    if (l.isEmpty) _tries.remove(key);
    return l;
  }

  /// Why a guess ([kind]: `p` a password, `n` a number) at the account [address] from [place] is not looked at, or
  /// null where it may be. With [count] it is counted, as a wrong one from that place: `acct-get` counts before it
  /// looks, so guesses side by side can't outrun the count, and takes a right one back off the place ([_wasRight]).
  /// Where the place isn't known (a build of the hub or a linked relay from before it was said) all such guesses at
  /// the account share what there was before: ten an hour, five for a number.
  String? _mayGuess(String kind, String address, String place, DateTime now, {required bool count}) {
    final ms = now.millisecondsSinceEpoch;
    final allKey = '$kind|$address', mineKey = '$kind|$address|${_where(place)}';
    final all = _freshTries(allKey, ms), mine = _freshTries(mineKey, ms);
    if (all.length >= (kind == 'p' ? guessesADay : numbersADay)) return 'Too many tries for this account. Try again tomorrow.';
    final placed = _placed(place);
    final anHour = kind == 'p' ? (placed ? guessesAnHourAPlace : getsForAccountAnHour) : (placed ? numbersAnHourAPlace : numbersForAccountAnHour);
    if (mine.where((t) => ms - t <= Duration.millisecondsPerHour).length >= anHour) return 'Too many tries for this account. Try again in an hour.';
    if (placed && mine.length >= guessWaitAfter) {
      final doubled = guessWaitFirst.inMilliseconds << (mine.length - guessWaitAfter).clamp(0, 12);
      final wait = doubled > guessWaitMost.inMilliseconds ? guessWaitMost.inMilliseconds : doubled;
      final left = mine.last + wait - ms;
      if (left > 0) return left <= 60000 ? 'Too many tries for this account. Try again in a minute.' : 'Too many tries for this account. Try again in ${(left / 60000).ceil()} minutes.';
    }
    if (count) {
      (_tries[allKey] ??= []).add(ms);
      (_tries[mineKey] ??= []).add(ms);
      _triesChanged();
    }
    return null;
  }

  /// The guess just counted ([_mayGuess]) was right: it stays one of the account's day, and is no wrong one of its
  /// place's. Where the place isn't known it stays counted, as every try was before.
  void _wasRight(String kind, String address, String place) {
    if (!_placed(place)) return;
    final key = '$kind|$address|${_where(place)}';
    final mine = _tries[key];
    if (mine == null || mine.isEmpty) return;
    mine.removeLast();
    if (mine.isEmpty) _tries.remove(key);
    _triesChanged();
  }

  File? get _triesFile => dataDir == null ? null : File('${dataDir!.path}/account-tries.json');
  late final KeptWhole? _triesKept = _triesFile == null ? null : KeptWhole(_triesFile as File);

  void _triesChanged() {
    _triesDirty = true;
    if (_triesKept == null) return;
    _triesSoon ??= Timer(const Duration(seconds: 2), () {
      _triesSoon = null;
      if (!_triesDirty) return;
      _triesDirty = false;
      _triesKept.soon(() => {'v': 1, 'tries': _tries});
    });
  }

  void _loadTries() {
    final f = _triesFile;
    if (f == null || !f.existsSync()) return;
    try {
      final all = (jsonDecode(f.readAsStringSync()) as Map)['tries'] as Map;
      final now = _now().millisecondsSinceEpoch;
      for (final e in all.entries) {
        final times = [for (final t in e.value as List) if (t is int && now - t <= Duration.millisecondsPerDay) t];
        if (times.isNotEmpty) _tries[e.key as String] = times;
      }
    } catch (e) {
      // Counts that can't be read are counts started again: said, and nothing else stops for it.
      stderr.writeln('account-tries.json could not be read ($e): the counts of guesses start again.');
    }
  }

  /// What everyone together has added today ([newAccountsADay], [newBytesADay], [growthADay]), by the day (UTC). Counted
  /// again from the accounts' own days as the relay starts ([load]), but for what was grown.
  String _today = '';
  int _madeToday = 0, _madeBytesToday = 0, _grownToday = 0;

  /// How much each account here has grown today, by address.
  final Map<String, int> _grewToday = {};

  /// The setting that keeps an account more, of [size], from being taken; null where there is room.
  String? _fullForNew(int size, DateTime now) {
    _newDay(now);
    return _accounts.length >= most
        ? 'GHOST_ACCT_MOST ($most)'
        : _bytes + size > maxBytesForNew
            ? 'GHOST_ACCT_MB ($megabytes)'
            : _madeToday >= newADay || _madeBytesToday + size > newBytesADay
                ? 'GHOST_ACCT_NEW_A_DAY ($newADay)'
                : null;
  }

  /// Whether the install [id], whose account is here, may make the account it is about to move to ([size]) when no more
  /// are taken: someone starting over with new keys puts the new account first, over the old identity's connection, and
  /// says the move after (the app's lib/account/recovery.dart), and whoever has the old keys must not be able to keep
  /// them there by using up the day's accounts. One at a time, no bigger than the old one but for a little, and held
  /// with it (`over`: the old one's address) until its `acct-move` ends the old one; one made so makes none itself
  /// until then.
  ///
  /// Only an account [startsOverAfter] old may, and all those waiting are [growthADay] at most: else made-up accounts,
  /// each making one more, doubled what is kept in a moment, and left nobody here room to save.
  bool _mayStartOver(String id, int size, DateTime now) {
    final old = _byId[id], a = _accounts[old];
    if (old == null || a == null || a['over'] != null || size > _sizeOf(a) + alwaysGrows || _bytes + size > maxBytesAtAll) return false;
    if ('${a['at'] ?? ''}'.compareTo(now.toUtc().subtract(startsOverAfter).toIso8601String().substring(0, 10)) > 0) return false;
    var waiting = size;
    for (final x in _accounts.values) {
      if (x['over'] == null) continue;
      if (x['over'] == old) return false;
      waiting += _sizeOf(x);
    }
    return waiting <= growthADay;
  }

  static const startsOverAfter = Duration(days: 7);

  static bool _sameKilobyte(int was, int size) => (was + 1023) >> 10 == (size + 1023) >> 10;

  /// Whether the account at [address] may grow by [bytes], to [size].
  bool _roomToGrow(String address, int bytes, int size, DateTime now) {
    _newDay(now);
    if (bytes <= 0) return true;
    // The same kilobyte, rounded up: always, however full. It can add up to no more than that one kilobyte for good.
    if (_sameKilobyte(size - bytes, size)) return true;
    if (_bytes + bytes <= maxBytes && _grownToday + bytes <= growthADay) return true;
    if (_bytes + bytes <= maxBytesAtAll && (size <= alwaysKept || (_grewToday[address] ?? 0) + bytes <= alwaysGrows)) return true;
    _full('accounts may only grow a little', 'GHOST_ACCT_MB ($megabytes)');
    return false;
  }

  void _made(int size) {
    _madeToday++;
    _madeBytesToday += size;
  }

  void _grew(String address, int bytes) {
    if (bytes <= 0) return;
    _grownToday += bytes;
    _grewToday[address] = (_grewToday[address] ?? 0) + bytes;
  }

  final Set<String> _saidFull = {};

  /// Said once a day for each limit, for whoever keeps the relay: a person was turned away, and the [setting] that
  /// raises it.
  void _full(String what, String setting) {
    if (!_saidFull.add(setting)) return;
    stderr.writeln('accounts: WARNING: $what today: the limit is $setting in the env file (README.md, "Accounts\' limits"). ${_accounts.length} kept in ${_bytes >> 10} KB; today $_madeToday made in ${_madeBytesToday >> 10} KB, and those here grew by ${_grownToday >> 10} KB.');
  }

  void _newDay(DateTime now) {
    final day = now.toUtc().toIso8601String().substring(0, 10);
    if (day == _today) return;
    _today = day;
    _madeToday = _madeBytesToday = _grownToday = 0;
    _grewToday.clear();
    _saidFull.clear();
  }

  /// Whether [place] may add [bytes] to the accounts today, an account made with them where [made]; counted where so.
  bool _mayPut(String place, int bytes, bool made, DateTime now) {
    if (!_placed(place) || (bytes <= 0 && !made)) return true;
    final ms = now.millisecondsSinceEpoch;
    final list = _putBy[_where(place)] ??= [];
    list.removeWhere((p) => ms - p.at > Duration.millisecondsPerDay);
    final had = list.fold<int>(0, (n, p) => n + p.bytes);
    if (had + (bytes > 0 ? bytes : 0) > putBytesADayAPlace || (made && list.where((p) => p.made).length >= newAccountsADayAPlace)) return false;
    list.add((at: ms, bytes: bytes > 0 ? bytes : 0, made: made));
    return true;
  }

  /// `connection|address` -> when a right code was checked for it ([passedFor]).
  final Map<String, DateTime> _passed = {};

  // --- a sign-in waiting for a device to approve it (the app's docs/DEVICE_APPROVAL.md) ---------------------------------

  /// How long a sign-in waits for an answer, and how many may wait on one account at once.
  static const askFor = Duration(minutes: 10);
  static const asksAtOnce = 3;

  /// After a device refused an asking identity, how long that identity is not shown to the account's devices again.
  static const refusedFor = Duration(hours: 1);

  /// What an app that cannot wait (one from before approvals) is told once its password was right: it shows these
  /// words as they are, and its next try after the approval is handed the blob.
  static const approveWords = 'Approve this sign-in on a device already signed in to your account, then tap Sign in here again. Or sign in with your recovery words.';

  /// No device left on the account to approve a new one (and no code checked): the password alone signs in only
  /// after [laterFor], in which any connection under the account's identity is told and can refuse; from then it is
  /// let in for [laterOpen], and after that the wait starts again (Matt, 2026-12-11: "Allow after a wait"). Kept with
  /// the account (`late`), so a restart loses none; the same few at once as [asksAtOnce].
  static const laterFor = Duration(days: 3);
  static const laterOpen = Duration(days: 7);

  /// What an app that cannot wait is told where nobody is left to approve: the words now, or the password after [due].
  static String laterWords(DateTime due) =>
      'No device is signed in to this account to approve a new one. Sign in with your recovery words, or try again here after ${due.toUtc().toIso8601String().substring(0, 16).replaceFirst('T', ' ')} UTC: your password signs in then, unless one of your devices refuses first.';
  static const refusedWords = 'That sign-in was refused on one of your devices. Sign in with your recovery words, or try again in an hour.';

  /// The sign-ins waiting, by their request's name (`req`, 16 random bytes as hex).
  final Map<String, _Ask> _asks = {};

  /// `connection|address` -> when a device of the account approved that connection ([passedFor]: one blob), or
  /// refused it ([refusedFor]).
  final Map<String, DateTime> _approved = {};
  final Map<String, DateTime> _refused = {};

  /// The connections here now, by the hub's name for them: an account's devices connect under its identity, and are
  /// told of a sign-in waiting ([came], [went]; the hub says both, as it does to the handles).
  final Map<String, List<void Function(Map<String, Object?>)>> _tells = {};

  /// A connection of [id]'s came: where [id] is an account's identity, told of each sign-in waiting on it.
  void came(String id, void Function(Map<String, Object?>) tell) {
    (_tells[id] ??= []).add(tell);
    final address = _byId[id];
    if (!approval || address == null) return;
    final now = _now();
    for (final ask in _asks.values) {
      if (ask.a == address && now.difference(ask.at) <= askFor) tell(ask.said);
    }
    // And of each waiting out its days with nobody left to approve it, not yet let in.
    for (final x in (_accounts[address]?['late'] as List? ?? const [])) {
      if (x is Map && x['ok'] != true && now.isBefore(DateTime.fromMillisecondsSinceEpoch(x['at'] as int).add(laterFor))) tell(_lateSaid(address, x.cast<String, Object?>()));
    }
  }

  /// That connection went.
  void went(String id, void Function(Map<String, Object?>) tell) {
    final list = _tells[id];
    if (list == null) return;
    list.remove(tell);
    if (list.isEmpty) _tells.remove(id);
  }

  /// Says [what] to every connection under the identity [id]; how many there were.
  int _tellAll(String id, Map<String, Object?> what) {
    final list = [...?_tells[id]];
    for (final tell in list) {
      try {
        tell(what);
      } catch (_) {}
    }
    return list.length;
  }

  /// What a device signs to answer a sign-in: the account, the request, the asking identity, yes or no, and the time.
  /// The asking identity is in it, so an approval seen on the way cannot be said again for another.
  static String approveText(String address, String req, String by, bool ok, int at) => 'ghost-account approve v1|${address.toLowerCase()}|$req|$by|${ok ? 'yes' : 'no'}|$at';

  /// The six digits both screens show for a request, so the person can tell which sign-in they are approving.
  static String checkCode(String req, String by) {
    final h = sha256(utf8.encode('ghost-account ask v1|$req|$by'));
    final n = (h[0] * 16777216 + h[1] * 65536 + h[2] * 256 + h[3]) % 1000000;
    return n.toString().padLeft(6, '0');
  }

  String _newReq() => hexOf([for (var i = 0; i < 16; i++) _random.nextInt(256)]);

  /// The password was right and nothing yet lets [id] have the blob of the account at [address]: its devices are told
  /// (once for a request) and the asker hears to wait, or, where it cannot wait, [approveWords]. [quiet]: an account
  /// with a number asked without a code, where nothing the asker hears may tell a right password from a wrong one.
  ///
  /// True where the blob is to be handed over now after all: a wait with nobody left to approve that is over.
  bool _wait(String id, String address, Map<String, Object?> account, Map said, void Function(Map<String, Object?>) tell, void Function(String) err, DateTime now, {required bool quiet}) {
    bool no(String why) {
      err(why);
      return false;
    }

    final key = '$id|$address';
    final refused = _refused[key];
    if (refused != null && now.difference(refused) <= refusedFor) {
      if (!quiet) return no(refusedWords);
      // Only a right password can have been refused: answered as a wrong one is, and no device told.
      tell({'dir': 'acct-get', 'name': said['name'], 'wait': true, 'req': _quietReq(key, now).req});
      return false;
    }
    final devices = account['devices'];
    final owner = account['id'] as String;
    // Asked before with nobody left to approve ([laterFor]): let in once its wait is over, whatever is listed now.
    final late = [for (final x in (account['late'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
    final mine = late.where((x) => x['by'] == id).firstOrNull;
    if (mine != null && !quiet) {
      final due = mine['ok'] == true ? now : DateTime.fromMillisecondsSinceEpoch(mine['at'] as int).add(laterFor);
      if (!now.isBefore(due) && now.isBefore(due.add(laterOpen))) {
        late.remove(mine);
        _setLate(account, late);
        _say('${address.substring(0, 8)} let in by its password after the wait');
        return true;
      }
      if (now.isBefore(due)) {
        if (said['wait'] != true) return no(laterWords(due));
        tell({'dir': 'acct-get', 'name': said['name'], 'wait': true, 'req': mine['req'], 'until': due.millisecondsSinceEpoch});
        return false;
      }
      // Never taken up while it was open: it starts again below.
      late.remove(mine);
      _setLate(account, late);
    }
    if (devices is! List || devices.isEmpty) {
      late.removeWhere((x) => !now.isBefore(DateTime.fromMillisecondsSinceEpoch(x['at'] as int).add(laterFor + laterOpen)));
      if (late.length >= asksAtOnce) return no('Too many sign-ins are waiting on this account. Try again in a few days, or sign in with your recovery words.');
      final about = said['ask'];
      final entry = <String, Object?>{'req': _newReq(), 'by': id, 'n': about is Map ? _short(about['n'], 60) : '', 'p': about is Map ? _short(about['p'], 20) : '', 'at': now.millisecondsSinceEpoch};
      late.add(entry);
      _setLate(account, late);
      _say('${address.substring(0, 8)} a sign-in waits ${laterFor.inDays} days, nobody being left to approve it');
      // Whoever is connected under the account's identity all the same (a device not on its list) is told.
      _tellAll(owner, _lateSaid(address, entry));
      final due = now.add(laterFor);
      if (said['wait'] != true) return no(laterWords(due));
      tell({'dir': 'acct-get', 'name': said['name'], 'wait': true, 'req': entry['req'], 'until': due.millisecondsSinceEpoch});
      return false;
    }
    _asks.removeWhere((_, x) => now.difference(x.at) > askFor);
    var ask = _asks.values.where((x) => x.a == address && x.by == id).firstOrNull;
    if (ask == null) {
      final (req: req, at: at) = quiet ? _quietReq(key, now) : (req: _newReq(), at: now);
      if (_asks.values.where((x) => x.a == address).length >= asksAtOnce) {
        if (!quiet) return no('Too many sign-ins are waiting on this account. Try again in a few minutes.');
        // Only a right password could be one too many: answered as a wrong one is.
        tell({'dir': 'acct-get', 'name': said['name'], 'wait': true, 'req': req});
        return false;
      }
      final about = said['ask'];
      ask = _asks[req] = _Ask(req, address, id, about is Map ? _short(about['n'], 60) : '', about is Map ? _short(about['p'], 20) : '', at, tell, quiet: quiet);
      _say('${address.substring(0, 8)} a sign-in waits for a device');
      _tellAll(owner, ask.said);
    } else {
      ask.tell = tell;
    }
    if (said['wait'] != true) return no(approveWords);
    tell({'dir': 'acct-get', 'name': said['name'], 'wait': true, 'req': ask.req, if (!quiet) 'online': _tells[owner]?.length ?? 0});
    return false;
  }

  /// The request's name an asker at an account with a number is given ([_wait]'s `quiet`), and since when: one for
  /// each asker and account for [askFor] from its first try, whatever password it tries, so asking again tells a right
  /// one from a wrong one by neither the name nor when it changes.
  ({String req, DateTime at}) _quietReq(String key, DateTime now) {
    final had = _quiet[key];
    if (had != null && now.difference(had.at) <= askFor) return had;
    return _quiet[key] = (req: _newReq(), at: now);
  }

  final Map<String, ({String req, DateTime at})> _quiet = {};

  /// The sign-ins waiting out [laterFor] on [account], put in place of what it kept.
  void _setLate(Map<String, Object?> account, List<Map<String, Object?>> late) {
    if (late.isEmpty) {
      account.remove('late');
    } else {
      account['late'] = late;
    }
    _changed();
  }

  /// One of them as the account's connections are told of it: as any sign-in waiting, with when it is let in (`until`).
  static Map<String, Object?> _lateSaid(String address, Map<String, Object?> x) =>
      {'dir': 'acct-ask', 'a': address, 'req': x['req'], 'by': x['by'], 'n': x['n'], 'p': x['p'], 'at': x['at'], 'until': (x['at'] as int) + laterFor.inMilliseconds};

  /// The SHA-256 of each signed body taken in the last [skew] twice over, and when: each is taken once, so one seen
  /// on the way (or said twice) cannot be said again inside its ten minutes.
  final Map<String, DateTime> _used = {};

  // The length of every blob kept, held under [maxBytes]; [_sizeOf] is one account's share.
  int _bytes = 0;

  /// What an account costs of [maxBytes]: its two blobs, and the removals kept for its devices (`gone`).
  static int _sizeOf(Map<String, Object?> a) => ((a['pw'] as String?)?.length ?? 0) + ((a['seed'] as String?)?.length ?? 0) + _goneSize(a['gone']);

  /// The length of the removals kept for an account's devices: each one's body and signature.
  static int _goneSize(Object? gone) {
    if (gone is! Map) return 0;
    var n = 0;
    for (final g in gone.values) {
      if (g is Map) n += ((g['body'] as String?)?.length ?? 0) + ((g['sig'] as String?)?.length ?? 0);
    }
    return n;
  }

  int get count => _accounts.length;

  /// What the accounts kept cost of [maxBytes] now: their blobs and their removals.
  int get bytesKept => _bytes;

  /// The address of [id]'s account, or null.
  String? accountOf(String id) => _byId[id];

  /// The day [id]'s account was made (`2026-12-08`, UTC), or null where it has none: for the VPN's rule that an
  /// account be a week old before it is given any (vpn_authority.dart).
  String? madeDayOf(String id) {
    final address = _byId[id];
    final at = address == null ? null : _accounts[address]?['at'];
    return at is String ? at : null;
  }

  /// How many times what is kept has changed: a cache of [listsDevice] is good while this stays the same.
  int get generation => _generation;
  int _generation = 0;

  /// Whether [device] (a hub hello's `device`) is one of the devices [id]'s account lists by their hub names (`h`,
  /// said as each device signs in, [acct-devices]): null where [id] has no account here, or its account names none of
  /// its devices' hub names (all signed in from builds from before them, so nothing can be told). For the hub's watch
  /// on devices that aren't on their account's list (Hub.unlistedDevices, A3 stage 1).
  bool? listsDevice(String id, String device) {
    final address = _byId[id];
    final list = address == null ? null : _accounts[address]?['devices'];
    if (list is! List) return null;
    final named = {for (final d in list) if (d is Map && d['h'] is String) d['h'] as String};
    if (named.isEmpty) return null;
    return named.contains(device);
  }

  void _say(String what) {
    if (verbose) stdout.writeln('${_now().toIso8601String()} accounts $what');
  }

  // --- what is kept ----------------------------------------------------------------------------------------------------

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/accounts.json');
  bool _dirty = false;

  /// accounts.json is there and could not be read ([load]): nothing about any account is answered, and nothing is
  /// written over the file, until it is put right and the relay started again. Answered, every device would hear it
  /// was on no account (`acct-hello`'s `known: false`), and a write would replace every account with the few made since.
  bool get unreadable => _unreadable;
  bool _unreadable = false;

  void load() {
    _loadTries();
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final whole = KeptWhole.read(f) as Map;
      final all = whole['accounts'] as Map;
      final read = <String, Map<String, Object?>>{};
      for (final e in all.entries) {
        final a = (e.value as Map).cast<String, Object?>();
        if (a['id'] is! String) throw const FormatException('an account with no identity');
        read[e.key as String] = a;
      }
      for (final e in read.entries) {
        _accounts[e.key] = e.value;
        _byId[e.value['id'] as String] = e.key;
        _bytes += _sizeOf(e.value);
      }
      _newDay(_now());
      for (final a in _accounts.values) {
        if (a['at'] == _today && a['over'] == null) _made(_sizeOf(a));
      }
      final tombs = whole['tombs'];
      if (tombs is Map) {
        for (final e in tombs.entries) {
          final t = (e.value as Map).cast<String, Object?>();
          if (t['id'] is! String || t['to'] is! String) continue;
          _tombs[e.key as String] = t;
          _tombById[t['id'] as String] = e.key as String;
          _tombTo[t['to'] as String] = e.key as String;
        }
      }
      _generation++;
    } catch (e) {
      _unreadable = true;
      stderr.writeln('accounts.json could not be read ($e): accounts are not answered, and the file is not written, until it is put right and the relay started again.');
    }
  }

  /// Written when something changed, before this returns (the hub calls this every ten minutes and as it stops):
  /// on this thread, and owner-only (L23).
  void save() {
    if (_triesDirty && _triesKept != null) {
      _triesDirty = false;
      _triesKept.now({'v': 1, 'tries': _tries});
    }
    final f = _file;
    if (f == null || !_dirty || _unreadable) return;
    if ((_whole?.now(_all()) ?? false)) _dirty = false;
  }

  Map<String, Object?> _all() => {'v': 1, 'accounts': _accounts, if (_tombs.isNotEmpty) 'tombs': _tombs};

  late final KeptWhole? _whole = _file == null ? null : KeptWhole(_file as File);
  DateTime? _savedAt;
  Timer? _saveSoon;

  /// Written at once where nothing was written in the last five seconds, else in five. The whole file is written each
  /// time: while all the accounts are under [writtenHerePast] that is done here, before the answer, as it always was
  /// (a few milliseconds); past it the file is written off this thread ([KeptWhole.soon]): it was put into words on the
  /// relay's one thread at every change (audit of 2026-12-11, M19).
  static const writtenHerePast = 1 << 20;

  void _changed() {
    _dirty = true;
    _generation++;
    if (_file == null || _unreadable) return;
    void write() {
      _savedAt = DateTime.now();
      if (_bytes <= writtenHerePast) return save();
      final at = _generation;
      _whole?.soon(_all, done: () {
        if (at == _generation) _dirty = false;
      });
    }

    final last = _savedAt;
    if (last == null || DateTime.now().difference(last) >= const Duration(seconds: 5)) {
      write();
    } else {
      _saveSoon ??= Timer(const Duration(seconds: 5), () {
        _saveSoon = null;
        write();
      });
    }
  }

  /// Whether [key] has room for one more of something limited to [anHour] in an hour; counts this one where it has.
  static bool _room(Map<String, List<DateTime>> lists, String key, DateTime now, int anHour) {
    final list = lists[key] ??= [];
    list.removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (list.length >= anHour) return false;
    list.add(now);
    return true;
  }

  /// Forgets counts older than an hour.
  void sweep() {
    final now = _now();
    for (final lists in [_finds, _gets, _writes, _numbers, _hellos]) {
      lists.removeWhere((_, l) => !l.any((t) => now.difference(t) <= const Duration(hours: 1)));
    }
    final ms = now.millisecondsSinceEpoch;
    for (final key in _tries.keys.toList()) {
      _freshTries(key, ms);
    }
    _putBy.removeWhere((_, l) => !l.any((p) => ms - p.at <= Duration.millisecondsPerDay));
    _passed.removeWhere((_, t) => now.difference(t) > passedFor);
    _approved.removeWhere((_, t) => now.difference(t) > passedFor);
    _refused.removeWhere((_, t) => now.difference(t) > refusedFor);
    _quiet.removeWhere((_, q) => now.difference(q.at) > askFor);
    // A sign-in nobody answered: gone, and the account's devices told so (they take the prompt down).
    for (final req in [for (final e in _asks.entries) if (now.difference(e.value.at) > askFor) e.key]) {
      final ask = _asks.remove(req)!;
      final owner = _accounts[ask.a]?['id'];
      if (owner is String) _tellAll(owner, {'dir': 'acct-ask', 'a': ask.a, 'req': req, 'done': 'gone'});
    }
    _used.removeWhere((_, t) => now.difference(t) > skew * 2);
  }

  /// Whether [a] and [b] are the same, in a time that does not depend on where they differ.
  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  /// The settings and salt of a password blob, without its sealed part: what an install needs to work out the proof
  /// that it knows the password; null where [blob] is not one.
  static Map<String, Object?>? _kdfOf(Object? blob) {
    try {
      final m = jsonDecode(blob as String) as Map;
      if (m['v'] != 1 || m['k'] != 'argon2id' || m['m'] is! int || m['t'] is! int || m['p'] is! int || m['s'] is! String) return null;
      return {'v': 1, 'k': 'argon2id', 'm': m['m'], 't': m['t'], 'p': m['p'], 's': m['s']};
    } catch (_) {
      return null;
    }
  }

  static final _hex = RegExp(r'^[0-9a-f]+$');
  static final _address = RegExp(r'^0x[0-9a-f]{40}$');
  // The bytes of lowercase hex, with or without `0x` before it; null where [s] is not that.
  static List<int>? _unhex(Object? s) {
    if (s is! String) return null;
    final t = s.startsWith('0x') ? s.substring(2) : s;
    if (t.length.isOdd || !_hex.hasMatch(t)) return null;
    return [for (var i = 0; i < t.length; i += 2) int.parse(t.substring(i, i + 2), radix: 16)];
  }

  /// The body of a signed message, where its signature is the account's, it is for [op] and from [id], and it is
  /// fresh; else why not.
  (Map<String, Object?>?, String?) _signed(Map said, String op, String id) {
    final text = said['body'];
    final sig = _unhex(said['sig']);
    // Its length first, by what it is for: the signature is checked by hashing all of it.
    if (text is! String || text.length > (op == 'put' ? maxPutBody : maxSmallBody) || sig == null) return (null, 'That is not signed.');
    Map<String, Object?> body;
    try {
      body = (jsonDecode(text) as Map).cast<String, Object?>();
    } catch (_) {
      return (null, 'That is not signed.');
    }
    final address = body['a'];
    if (address is! String || !_address.hasMatch(address.toLowerCase())) return (null, 'That is not an account.');
    if (body['op'] != op || body['by'] != id) return (null, 'That is not signed for this.');
    final at = body['at'];
    if (at is! num || _now().difference(DateTime.fromMillisecondsSinceEpoch(at.toInt())).abs() > skew) return (null, 'Your clock is off. Set it to the right time and try again.');
    if (Secp256k1.signer(utf8.encode(text), sig) != address.toLowerCase()) return (null, 'That is not signed by the account.');
    // Taken once: by the body, not the signature, since v written 0/1 or 27/28 makes two signatures of one.
    final seen = hexOf(sha256(utf8.encode(text)));
    if (_used.containsKey(seen)) return (null, 'That was said already.');
    _used[seen] = _now();
    return (body, null);
  }

  // --- what an install says --------------------------------------------------------------------------------------------

  /// Something [id] (the hub's name for the connection) said that starts `{"dir": "acct-…"}`; answered with [tell].
  /// [device]: the device name the connection's hello gave (`acct-move` and `acct-wasnt` are held to it).
  ///
  /// [place]: where the connection is from, as the hub counts it (an address, or a linked relay's name and a hash of
  /// one); empty, or ending in `|`, where that isn't known. Guesses, new accounts and `acct-hello` are counted by it.
  Future<void> said(String id, Map said, void Function(Map<String, Object?>) tell, {String device = '', String place = ''}) async {
    final dir = said['dir'];
    void err(String why) => tell({'dir': 'err', 'about': dir, 'err': why});
    // An account that moved: said so, with its tombstone, where its words or its old password are tried.
    void moved(Map<String, Object?> tomb) => tell({'dir': 'err', 'about': dir, 'err': movedWords(tomb['day']), 'moved': tomb});
    final now = _now();
    // What this server kept of its accounts can't be read: it says so, and not that an account or a device isn't here.
    if (_unreadable) return err('This server can\'t read the accounts it keeps just now. Nothing has been changed: try again later.');
    try {
      switch (dir) {
        case 'acct-put':
          // Made, or its blobs replaced (a new password): signed by the account, with the identity's proof.
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final (body, why) = _signed(said, 'put', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final pw = body['pw'], seed = body['seed'], identity = body['id'];
          List<int>? key, bind;
          try {
            key = base64Decode(body['key'] as String);
            bind = base64Decode(body['bind'] as String);
          } catch (_) {}
          if (pw is! String || seed is! String || pw.length > maxBlob || seed.length > maxBlob || pw.isEmpty || seed.isEmpty) return err('That backup is too big to keep.');
          // The password's blob is handed over only to someone who shows they know the password: the SHA-256 of the
          // proof the password makes ([pwv]), kept here, and the blob's settings and salt, which an install signing
          // in needs to make the proof. Without these anyone with the username could try passwords against the blob
          // on their own computer, as fast as they could buy them.
          final pwv = _unhex(body['pwv']);
          if (pwv == null || pwv.length != 32 || _kdfOf(pw) == null) return err('That backup is not one this server can keep. Update the app and try again.');
          if (identity is! String || key == null || bind == null || !P256.isKey(key) || hexOf(sha256(key).sublist(0, 16)) != identity) return err('That is not an Uplink identity.');
          if (!P256.verify(key, utf8.encode('ghost-account bind v1|$address'), bind)) return err('That identity did not agree to this account.');
          final tombed = _tombs[address];
          if (tombed != null) return moved(_tombSaid(tombed));
          if (moves?.retired(identity) ?? false) return err('That Uplink identity moved to new keys. Sign in with your new recovery words.');
          final had = _accounts[address];
          if (had != null && had['id'] != identity) return err('That account belongs to another Uplink identity.');
          final other = _byId[identity];
          if (other != null && other != address) return err('This Uplink identity already has an account.');
          final record = <String, Object?>{
            'id': identity,
            'key': base64Encode(key),
            'bind': base64Encode(bind),
            'pw': pw,
            'pwv': hexOf(pwv),
            'seed': seed,
            'at': (had?['at'] as String?) ?? now.toUtc().toIso8601String().substring(0, 10),
            'devices': had?['devices'] ?? <Object?>[],
            // The account's signed removals, kept through every backup brought up to date: every signed-in device does
            // that once a day, and a removed device asking after it was handed nothing to check, so it stayed the account
            // (third review, M1).
            if (had?['gone'] != null) 'gone': had!['gone'],
            // And the sign-ins waiting out their days ([laterFor]): a backup brought up to date ends none of them.
            if (had?['late'] != null) 'late': had!['late'],
            if (had?['over'] != null) 'over': had!['over'],
          };
          final grows = _sizeOf(record) - (had == null ? 0 : _sizeOf(had));
          if (had != null && !_roomToGrow(address, grows, _sizeOf(record), now)) return err('This server has no room for a bigger backup just now. Try again tomorrow.');
          // Room for one more, and (M19) within its place's share of what all the accounts may be, a day; else only for
          // someone here already who is starting over.
          final full = had == null ? _fullForNew(grows, now) : null;
          final share = full == null && (_mayPut(place, grows, had == null, now) || (had != null && _sameKilobyte(_sizeOf(had), _sizeOf(record))));
          final over = had == null && !share && _mayStartOver(id, grows, now);
          if (over) {
            record['over'] = _byId[id];
          } else if (full != null) {
            _full('no more accounts are taken', full);
            return err('No more accounts can be made on this server just now.');
          } else if (!share) {
            return err('Too many accounts were made or grown from where you are today. Try again tomorrow.');
          }
          if (!over) had == null ? _made(grows) : _grew(address, grows);
          _bytes += grows;
          _accounts[address] = record;
          _byId[identity] = address;
          _changed();
          _say('${address.substring(0, 8)} ${had == null ? 'made' : 'resealed'}');
          tell({'dir': 'acct-put', 'ok': true, 'a': address});
        case 'acct-find':
          // Whether a username has an account, whether a code texted to its number is needed, and the password blob's
          // settings and salt (`kdf`), to make the proof of the password from. No address, no number, no sealed part:
          // those come with the blob.
          final name = said['name'];
          if (!_room(_finds, id, now, findsAnHour)) return err('Too many lookups. Try again in a while.');
          final account = name is String ? _ofName(name) : null;
          if (account == null) {
            // The username's account moved: said so, with its tombstone (no `kdf`, nothing to sign in to there).
            final gone = name is String ? _movedOfName(name) : null;
            if (gone != null) return tell({'dir': 'acct-find', 'name': name, 'moved': gone});
            return tell({'dir': 'acct-find', 'name': name, 'none': true});
          }
          // The account this one moved from, where it did: its password's settings (`was`), so an app whose password is
          // not this account's can see whether it is the old one's, and say the account moved (acct-get, below).
          final from = _tombTo[account.$1];
          final was = from == null ? null : _tombs[from];
          tell({'dir': 'acct-find', 'name': name, 'phone': _phoneOf(account.$2) != null, if (approval) 'approve': true, 'kdf': ?_kdfOf(account.$2['pw']), if (was != null && was['kdf'] != null) 'was': {'day': was['day'], 'kdf': was['kdf']}});
        case 'acct-text':
          // Texts a code to the account's verified number, for acct-get to check.
          final name = said['name'];
          final account = name is String ? _ofName(name) : null;
          final h = handles;
          if (account == null || h == null) {
            final gone = name is String ? _movedOfName(name) : null;
            if (gone != null) return moved(gone);
            return err('There is no account with that username.');
          }
          final phone = _phoneOf(account.$2);
          if (phone == null) return err('That account has no verified number.');
          final number = said['number'] is String ? Handles.tidyNumber(said['number'] as String) : '';
          // The number has to be the one verified: this server texts no other on an account's behalf.
          final wrong = _wrongNumber(id, account.$1, phone, number, now, place);
          if (wrong != null) return err(wrong);
          // The account's own verified number, for signing in: an allowance of its own (handles.dart, M18).
          final problem = await h.sendCode(id, number, place: place, signIn: true);
          if (problem != null) return err(problem);
          tell({'dir': 'acct-text', 'name': name, 'sent': true});
        case 'acct-get':
          // The password's blob, for the username, to an install that shows it knows the password (`auth`, whose
          // SHA-256 is the account's `pwv`); first a texted code where the account has a verified number.
          final name = said['name'];
          final account = name is String ? _ofName(name) : null;
          if (account == null) {
            final gone = name is String ? _movedOfName(name) : null;
            if (gone != null) return moved(gone);
            return err('There is no account with that username.');
          }
          final phone = _phoneOf(account.$2);
          final passedKey = '$id|${account.$1}';
          final passed = _passed[passedKey];
          // A device of the account approved this connection a moment ago ([approval]): no code, no other approval.
          final okd = _approved[passedKey];
          final approved = approval && okd != null && now.difference(okd) <= passedFor;
          // Whether the blob waits for a device to approve: no number and nothing approved; or a number, no code, and
          // an asker that says it can wait (`wait`), which is then told nothing of whether its password was right
          // ([quiet]: without the phone, nobody can try passwords against an account with a number, as before).
          var waits = approval && phone == null && !approved, quiet = false;
          if (phone != null && !approved && (passed == null || now.difference(passed) > passedFor)) {
            final number = said['number'] is String ? Handles.tidyNumber(said['number'] as String) : '';
            if (said['code'] == null) {
              // Nobody to ask on an account with a number: the code, as ever. The wait that lets a password in where
              // nobody is left to approve ([laterFor]) is never a way round a verified number.
              final listed = account.$2['devices'];
              if (!approval || said['wait'] != true || listed is! List || listed.isEmpty) return tell({'dir': 'acct-get', 'name': name, 'phone': true});
              waits = quiet = true;
            } else {
              final wrong = _wrongNumber(id, account.$1, phone, number, now, place);
              if (wrong != null) return err(wrong);
              final problem = await handles!.checkCode(id, number, said['code']);
              if (problem != null) return err(problem);
              // The code is used up: tries at the password for the next few minutes need no other.
              _passed[passedKey] = now;
            }
          }
          if (!_room(_gets, id, now, getsAnHour)) return err('Too many tries for this account. Try again in an hour.');
          // Counted before it is looked at, by the account and by where it comes from ([_mayGuess]; M17, L20).
          final refused = _mayGuess('p', account.$1, place, now, count: true);
          if (refused != null) return err(refused);
          final auth = _unhex(said['auth']);
          final pwv = _unhex(account.$2['pwv']);
          if (pwv == null) return err('Sign in to this account with its recovery words.');
          if (auth == null || auth.length != 32 || !_same(sha256(auth), pwv)) {
            // Answered as a right one is: a request's name that names nothing, and no device told.
            if (quiet) return tell({'dir': 'acct-get', 'name': name, 'wait': true, 'req': _quietReq(passedKey, now).req});
            // The password of the account this one moved from (made with its settings, `was` in acct-find): said so.
            final from = _tombTo[account.$1];
            final oldPwv = from == null ? null : _unhex(_tombs[from]!['pwv']);
            if (auth != null && auth.length == 32 && oldPwv != null && _same(sha256(auth), oldPwv)) return moved(_tombSaid(_tombs[from]!));
            return err('That password isn\'t right.');
          }
          // Not said back where the asker is told nothing of its password ([quiet]): a right guess taken off the count
          // would show which ones were wrong, by the wait that grows.
          if (!quiet) _wasRight('p', account.$1, place);
          // The password is right, and that is not enough: the account's devices are asked.
          if (waits && !_wait(id, account.$1, account.$2, said, tell, err, now, quiet: quiet)) return;
          _passed.remove(passedKey);
          _approved.remove(passedKey);
          _quiet.remove(passedKey);
          _say('${account.$1.substring(0, 8)} handed out by username');
          tell({'dir': 'acct-get', 'name': name, 'a': account.$1, 'blob': account.$2['pw']});
        case 'acct-answer':
          // A device of the account approving or refusing a sign-in that waits ([_wait]): said from a connection under
          // the account's identity, and signed with that identity's key over the account, the request, the asking
          // identity, the answer and the time ([approveText]). The approval is for that asking identity alone, once.
          if (!approval) return err('This server doesn\'t ask devices to approve sign-ins.');
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final address = said['a'] is String ? (said['a'] as String).toLowerCase() : '';
          final a = _accounts[address];
          if (a == null || a['id'] != id) return err('That is not this device\'s account.');
          final req = said['req'], by = said['by'], ok = said['ok'], at = said['at'];
          if (req is! String || by is! String || ok is! bool || at is! num) return err('That is not an answer.');
          if (now.difference(DateTime.fromMillisecondsSinceEpoch(at.toInt())).abs() > skew) return err('Your clock is off. Set it to the right time and try again.');
          List<int>? sig, key;
          try {
            sig = base64Decode(said['sig'] as String);
            key = base64Decode(a['key'] as String);
          } catch (_) {}
          if (sig == null || key == null || !P256.verify(key, utf8.encode(approveText(address, req, by, ok, at.toInt())), sig)) return err('That is not signed by the account\'s identity.');
          // One waiting out its days with nobody left to approve it ([laterFor]): refused, it is gone; approved, it
          // is let in at its next asking.
          final late = [for (final x in (a['late'] as List? ?? const [])) (x as Map).cast<String, Object?>()];
          final later = late.where((x) => x['req'] == req && x['by'] == by).firstOrNull;
          if (later != null) {
            if (ok) {
              later['ok'] = true;
            } else {
              late.remove(later);
              _refused['$by|$address'] = now;
            }
            _setLate(a, late);
            _say('${address.substring(0, 8)} a waiting sign-in ${ok ? 'approved' : 'refused'} by a device');
            _tellAll(by, {'dir': 'acct-go', 'req': req, 'ok': ok});
            _tellAll(id, {'dir': 'acct-ask', 'a': address, 'req': req, 'done': ok ? 'approved' : 'refused'});
            return tell({'dir': 'acct-answer', 'a': address, 'req': req, 'ok': ok});
          }
          final ask = _asks[req];
          if (ask == null || ask.a != address || ask.by != by || now.difference(ask.at) > askFor) return err('That sign-in is no longer waiting.');
          _asks.remove(req);
          (ok ? _approved : _refused)['$by|$address'] = now;
          _say('${address.substring(0, 8)} a sign-in ${ok ? 'approved' : 'refused'} by a device');
          // On an account with a number a refusal is not said to the asker: only a right password reaches a device, so
          // it would say the password was right. To the asker it is as if nobody had answered.
          if (ok || !ask.quiet) {
            try {
              ask.tell({'dir': 'acct-go', 'req': req, 'ok': ok});
            } catch (_) {}
          }
          _tellAll(id, {'dir': 'acct-ask', 'a': address, 'req': req, 'done': ok ? 'approved' : 'refused'});
          tell({'dir': 'acct-answer', 'a': address, 'req': req, 'ok': ok});
        case 'acct-seed':
          // Both blobs, to whoever proves they hold the words (a signature by the account key).
          if (!_room(_gets, id, now, getsAnHour)) return err('Too many tries. Try again in an hour.');
          final (body, why) = _signed(said, 'seed', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final a = _accounts[address];
          final tombed = _tombs[address];
          if (a == null && tombed != null) return moved(_tombSaid(tombed));
          if (a == null) return tell({'dir': 'acct-seed', 'a': address, 'none': true});
          final gone = _movedFor(a['id'] as String);
          if (gone != null) return moved(gone);
          tell({'dir': 'acct-seed', 'a': address, 'blob': a['seed'], 'pw': a['pw']});
        case 'acct-devices':
          // The devices signed in to the account: listed, one added (the device signing in), or one removed.
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          if (said['body'] is String && (said['body'] as String).length > maxDevicesBody) return err('That is too long.');
          final (body, why) = _signed(said, 'devices', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final a = _accounts[address];
          if (a == null && _tombs[address] != null) return moved(_tombSaid(_tombs[address]!));
          if (a == null) return err('There is no such account.');
          final list = [for (final d in (a['devices'] as List? ?? const [])) (d as Map).cast<String, Object?>()];
          final add = body['add'], remove = body['remove'];
          if (add is Map) {
            final d = add['d'];
            if (d is! String || d.length != 32 || !_hex.hasMatch(d)) return err('That is not a device.');
            list.removeWhere((x) => x['d'] == d);
            if (list.length >= maxDevices) return err('That account is signed in on $maxDevices devices. Remove one first.');
            final day = now.toUtc().toIso8601String().substring(0, 10);
            final h = add['h'];
            // The device's name on the hub as well (its hello's `device`), where it says it: what the hub vouches for in
            // what an account sends its own name (hub.dart toPeerFromDevice), so its other devices can tell which listed
            // device a packet came from (GMFB-53: a history goes only to the device that asked).
            list.add({'d': d, 'n': _short(add['n'], 60), 'p': _short(add['p'], 20), 'at': day, 'seen': day, if (h is String && h.length == 32 && _hex.hasMatch(h)) 'h': h});
          }
          // A device taken off the list: the account's own signed words for it are kept, and handed to that device when it
          // next asks (`acct-hello`), so it can see for itself that the account removed it before it deletes anything.
          // A relay that has no such account, or lost what it kept, or another relay altogether, has no such words, and
          // a device of its own deletes nothing on its say (the app's lib/account/account.dart). The newest [maxDevices]
          // are kept; a device added again has its own taken away.
          final gone = {...((a['gone'] as Map?) ?? const {}).cast<String, Object?>()};
          if (add is Map) gone.remove(add['d']);
          if (remove is String && list.any((x) => x['d'] == remove)) {
            gone.remove(remove);
            final proof = {'body': said['body'], 'sig': said['sig']};
            // Counted in [maxBytes] with the account's blobs. Where the server is full the device is still taken off the
            // list, and its removal not kept: it then does what a removed device did before removals were kept.
            // And in the day's growth, the place's too, as a bigger backup is: twenty of them are forty kilobytes.
            final kept = {...gone, remove: proof};
            while (kept.length > maxDevices) {
              kept.remove(kept.keys.first);
            }
            final grows = _goneSize(kept) - _goneSize(a['gone']);
            if (_bytes + grows <= maxBytes && _roomToGrow(address, grows, _sizeOf(a) + grows, now) && _mayPut(place, grows, false, now)) {
              gone
                ..clear()
                ..addAll(kept);
              _grew(address, grows);
            }
          }
          if (remove is String) list.removeWhere((x) => x['d'] == remove);
          if (add is Map || remove is String) {
            final before = _sizeOf(a);
            a['devices'] = list;
            if (gone.isEmpty) {
              a.remove('gone');
            } else {
              a['gone'] = gone;
            }
            _bytes += _sizeOf(a) - before;
            _changed();
          }
          tell({'dir': 'acct-devices', 'a': address, 'list': list});
        case 'acct-hello':
          // A device asking whether it is still signed in (it is not once removed): no signature, the device's own
          // number being 128 random bits only it and the account know.
          if (_placed(place) && !_room(_hellos, _where(place), now, hellosAnHourAPlace)) return err('Too many lookups. Try again in a while.');
          final address = said['a'] is String ? (said['a'] as String).toLowerCase() : '';
          final d = said['d'];
          final list = _accounts[address]?['devices'] as List?;
          final mine = list?.cast<Map>().where((x) => x['d'] == d).firstOrNull;
          if (mine != null) {
            final day = now.toUtc().toIso8601String().substring(0, 10);
            if (mine['seen'] != day) {
              mine['seen'] = day;
              _dirty = true;
            }
          }
          // Removed by the account: its signed words for this device go with the answer ([acct-devices] keeps them).
          final gone = _accounts[address]?['gone'];
          final proof = mine == null && gone is Map ? gone[d] : null;
          // Asked with a hub name too (`h`): whether the device listed is that one on the hub (`hm`), and then its name on
          // the list (`n`), for the account's other devices; only to whoever holds both its numbers. Asked without, the
          // answer is as it always was.
          final h = said['h'];
          final hm = h is String && mine != null && mine['h'] == h;
          // The account moved to new keys: its tombstone (`moved`), whichever device asks.
          tell({'dir': 'acct-hello', 'a': address, 'known': mine != null, 'account': _accounts.containsKey(address), if (proof != null) 'removed': proof, if (h is String) 'hm': hm, if (hm) 'n': mine['n'], 'moved': ?(tombOf(address) ?? (_accounts[address] == null ? null : _movedFor(_accounts[address]!['id'] as String)))});
        case 'acct-leave':
          // A device taking itself off the account's list as it signs out: a page in a browser, which keeps no account
          // key to sign with (the app's lib/account/account.dart). No signature, as for `acct-hello`: the device's own
          // number is 128 random bits only it, the account's devices and this server know, and each of those can take
          // it off the list with the account's key anyway. It takes off that one device and nothing else.
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final address = said['a'] is String ? (said['a'] as String).toLowerCase() : '';
          final d = said['d'];
          final list = _accounts[address]?['devices'] as List?;
          final before = list?.length ?? 0;
          if (list != null && d is String && d.length == 32) list.removeWhere((x) => x is Map && x['d'] == d);
          final gone = list != null && list.length < before;
          if (gone) {
            _changed();
            _say('${address.substring(0, 8)} a device left');
          }
          tell({'dir': 'acct-leave', 'a': address, 'gone': gone, 'moved': ?tombOf(address)});
        case 'acct-move':
          // The account moving with its identity (docs/COMPROMISE_RECOVERY.md in the app, sections 2 and 4): a body naming
          // both addresses (`a` the old, `to` the new) and carrying the move statement (`move`), signed by the old account
          // key (`sig`) and the new one (`sig2`), both EIP-191 over the same body. The old account keeps only a
          // tombstone; both its blobs and its device list go. Answered {a, ok, moved: tombstone}.
          final m = moves;
          if (m == null) return err('This server doesn\'t take moves.');
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final (body, why) = _signed(said, 'move', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final to = body['to'] is String ? (body['to'] as String).toLowerCase() : '';
          if (!_address.hasMatch(to) || to == address) return err('That is not an account to move to.');
          final sig2 = _unhex(said['sig2']);
          if (sig2 == null || Secp256k1.signer(utf8.encode(said['body'] as String), sig2) != to) return err('That is not signed by the new account.');
          final already = _tombs[address];
          if (already != null) {
            if (already['to'] == to) return tell({'dir': 'acct-move', 'a': address, 'ok': true, 'moved': _tombSaid(already)});
            return moved(_tombSaid(already));
          }
          final a = _accounts[address];
          if (a == null) return err('There is no such account.');
          final stmt = MoveStatement.check(body['move'], now: now);
          if (stmt == null || stmt.o != a['id']) return err('That move is not this account\'s identity\'s.');
          final next = _accounts[to];
          if (next != null && next['id'] != stmt.n) return err('The new account belongs to another Uplink identity.');
          // The identity's move, where this relay hadn't taken it: taken now, listed by the list as it stands.
          final took = m.take(stmt.json, listed: listedMove(stmt.o, stmt.d, device), place: place);
          if (took.take == MoveTake.bad || took.entry == null || (took.entry!.move.n != stmt.n && took.entry!.contest?.n != stmt.n)) return err('That move was not taken: ${took.take.name}.');
          final day = now.toUtc().toIso8601String().substring(0, 10);
          final tomb = <String, Object?>{
            'a': address,
            'to': to,
            'id': a['id'],
            'day': day,
            'move': stmt.json,
            'pwv': ?a['pwv'],
            'kdf': ?_kdfOf(a['pw']),
            'devices': [
              for (final d in (a['devices'] as List? ?? const []))
                if (d is Map) {'d': d['d'], 'h': ?d['h']},
            ],
            'until': took.entry!.at + Moves.window.inMilliseconds,
          };
          _bytes -= _sizeOf(a);
          _accounts.remove(address);
          _byId.remove(a['id']);
          if (next?['over'] == address) next!.remove('over');
          _tombs[address] = tomb;
          _tombById[a['id'] as String] = address;
          _tombTo[to] = address;
          _changed();
          _say('${address.substring(0, 8)} moved to ${to.substring(0, 8)}');
          tell({'dir': 'acct-move', 'a': address, 'ok': true, 'moved': _tombSaid(tomb)});
        case 'acct-wasnt':
          // "This wasn't me" (docs/COMPROMISE_RECOVERY.md in the app, section 3): within the window after the account's
          // identity moved, another device on its list says so, signed by the account key, naming its own device number
          // (`d`), from a connection whose hello's device is that device's listed hub name where the list has one. The
          // move is contested from then on. Answered {a, ok, o}.
          final m = moves;
          if (m == null) return err('This server doesn\'t take moves.');
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final (body, why) = _signed(said, 'wasnt', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final d = body['d'];
          final o = _accounts[address]?['id'] ?? _tombs[address]?['id'];
          if (o is! String) return err('There is no such account.');
          if (d is! String || !listedMove(o, d, device)) return err('That device isn\'t on this account\'s list.');
          final said2 = m.wasnt(o, d);
          if (said2 == 'none') return err('This account\'s identity hasn\'t moved.');
          if (said2 == 'late') return err('It is more than a day since this account moved: it can\'t be undone here now. Compare safety numbers with your friends.');
          tell({'dir': 'acct-wasnt', 'a': address, 'ok': true, 'o': o, if (said2 == 'again') 'again': true});
        case 'acct-delete':
          // The account and both its blobs gone, signed by the account; one that was never here is ok too.
          if (!_room(_writes, id, now, writesAnHour)) return err('Too many changes this hour. Try again later.');
          final (body, why) = _signed(said, 'delete', id);
          if (body == null) return err(why!);
          final address = (body['a'] as String).toLowerCase();
          final gone = _accounts.remove(address);
          if (gone != null) {
            _bytes -= _sizeOf(gone);
            _byId.remove(gone['id']);
            _changed();
          }
          tell({'dir': 'acct-delete', 'a': address, 'ok': true});
      }
    } catch (e) {
      err('That did not work. Try again in a while.');
      _say('error in $dir: ${e.runtimeType}');
    }
  }

  /// [s] trimmed and cut to [n] characters (a device's name and platform); empty where it is no text.
  static String _short(Object? s, int n) {
    final t = s is String ? s.trim() : '';
    return t.length > n ? t.substring(0, n) : t;
  }

  /// The account of the install holding [name], as (address, record).
  (String, Map<String, Object?>)? _ofName(String name) {
    final holder = handles?.holderOf(name);
    // Signed back in by the username: its holder named on the admin page from now on.
    if (holder != null) handles?.learnName(name);
    final address = holder == null ? null : _byId[holder];
    final a = address == null ? null : _accounts[address];
    return a == null ? null : (address!, a);
  }

  /// What says the account of the username [name]'s holder moved, where it did: the holder's own (an old identity still
  /// holding it, its move contested), or that of the identity the holder moved from (the username came with a move and
  /// the new identity has no account here yet).
  Map<String, Object?>? _movedOfName(String name) {
    final holder = handles?.holderOf(name);
    if (holder == null) return null;
    final own = _movedFor(holder);
    if (own != null) return own;
    final came = moves?.cameBy(holder);
    return came == null ? null : _movedFor(came.o);
  }

  /// Why [number] will not do for the account at [address] whose verified number hashes to [phone], or null where it
  /// is that number. A wrong one counts against the connection, and against the account by where it came from
  /// ([_mayGuess]: a few an hour from one place with a wait that grows, and a day's worth for the account from
  /// everywhere); once any is spent even the right one is refused, or the answer would tell whose number an account
  /// has. Counted by the account alone, as it was, five wrong numbers from anyone shut its owner out (M17).
  String? _wrongNumber(String id, String address, String phone, String number, DateTime now, String place) {
    if ((_numbers[id] ?? const []).where((t) => now.difference(t) <= const Duration(hours: 1)).length >= numbersAnHour) return 'Too many tries for this account. Try again in an hour.';
    final refused = _mayGuess('n', address, place, now, count: false);
    if (refused != null) return refused;
    if (Handles.keyOf('phone', number) == phone) return null;
    _room(_numbers, id, now, numbersAnHour);
    _mayGuess('n', address, place, now, count: true);
    return 'That isn\'t the number verified on this account.';
  }

  /// The hash of the number the account's identity verified, or null.
  String? _phoneOf(Map<String, Object?> account) => handles?.phoneKeyOf(account['id'] as String);
}

/// A sign-in by password waiting for one of the account's devices to answer ([Accounts._wait]).
class _Ask {
  _Ask(this.req, this.a, this.by, this.n, this.p, this.at, this.tell, {required this.quiet});

  /// Its name (`req`), the account's address, and the hub's name for the asking connection.
  final String req;
  final String a;
  final String by;

  /// The asking device as it described itself (its name and platform): shown as said, nothing vouches for it.
  final String n;
  final String p;
  final DateTime at;

  /// Whether the asker was told nothing of its password ([Accounts._wait]'s `quiet`): then not of a refusal either.
  final bool quiet;

  /// Says something to the asking connection (its latest).
  void Function(Map<String, Object?>) tell;

  /// As the account's devices are told of it.
  Map<String, Object?> get said => {'dir': 'acct-ask', 'a': a, 'req': req, 'by': by, 'n': n, 'p': p, 'at': at.millisecondsSinceEpoch};
}
