import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'files.dart';
import 'files_roster.dart';
import 'p256.dart';
import 'secp256k1.dart';
import 'stardust_v2.dart';
import 'sha256.dart';
import 'vpn_lease.dart';

/// The VPN's limits and its nodes, from the server's environment (Matt, 2026-12-08: 5 GB a month for each wallet at
/// 20 Mbit/s; each node at most 100 people at once and 1 TB a month; an account a week old; one wallet to an account).
///
/// - `GHOST_VPN_KEY`: the authority's own P-256 private key, 64 hex digits. Without it there is no VPN here.
/// - `GHOST_VPN_NODES`: the file listing the nodes, a JSON list of [VpnNode]s (`vpn_nodes.json` in the data folder
///   unless set).
/// - `GHOST_VPN_FREE_GB` (5), `GHOST_VPN_MBIT` (20), `GHOST_VPN_NODE_LEASES` (100), `GHOST_VPN_NODE_MONTH_GB` (1000),
///   `GHOST_VPN_MIN_DAYS` (7), `GHOST_VPN_LEASE_HOURS` (24), `GHOST_VPN_BILLING` (off), `GHOST_VPN_STARDUST_PER_GB` (200),
///   `GHOST_VPN_STARDUST_GB_MONTH` (100: the most GB a wallet may buy for Stardust in 30 days).
class VpnConfig {
  const VpnConfig({required this.key, required this.nodes, this.freeBytes = 5 * gb, this.mbit = 20, this.nodeLeases = 100, this.nodeMonthBytes = 1000 * gb, this.minDays = 7, this.leaseFor = const Duration(hours: 24), this.billing = false, this.stardustPerGb = 200, this.packs = const [1, 5, 20], this.stardustGbMonth = 100});

  static const gb = 1000 * 1000 * 1000;

  /// The authority's private key (32 bytes).
  final List<int> key;
  final List<VpnNode> nodes;
  final int freeBytes, mbit, nodeLeases, nodeMonthBytes, minDays;
  final Duration leaseFor;

  /// Whether more may be bought with money (`POST /vpn/topup`). Off: it answers `billing_off`.
  final bool billing;

  /// What a GB costs in Stardust (`POST /vpn/buy`; Matt, 2026-12-08: "allow for more usage to be purchased with
  /// stardust"), and the sizes sold, in GB. 0: none sold for Stardust.
  final int stardustPerGb;
  final List<int> packs;

  /// The most a wallet may buy for Stardust in any 30 days, in GB (`GHOST_VPN_STARDUST_GB_MONTH`, 100): so Stardust
  /// earned or bought in bulk can't make one wallet a node's whole month. 0: no limit.
  final int stardustGbMonth;

  /// Null where `GHOST_VPN_KEY` is unset; anything set wrong is said in [problems] and read as its default.
  static VpnConfig? fromEnvironment(Map<String, String> env, Directory dataDir, List<String> problems) {
    final hex = (env['GHOST_VPN_KEY'] ?? '').trim().toLowerCase();
    if (hex.isEmpty) return null;
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
      problems.add('GHOST_VPN_KEY is not 64 hex digits: no VPN');
      return null;
    }
    int number(String name, int fallback, int least, int most) {
      final said = (env[name] ?? '').trim();
      if (said.isEmpty) return fallback;
      final n = int.tryParse(said);
      if (n == null || n < least || n > most) {
        problems.add('$name is not a whole number from $least to $most: $fallback');
        return fallback;
      }
      return n;
    }

    final path = (env['GHOST_VPN_NODES'] ?? '').trim();
    final file = File(path.isEmpty ? '${dataDir.path}/vpn_nodes.json' : path);
    final nodes = <VpnNode>[];
    if (file.existsSync()) {
      try {
        final list = jsonDecode(file.readAsStringSync());
        for (final j in list as List) {
          final node = VpnNode.from(j);
          if (node == null) {
            problems.add('${file.path}: a node that can\'t be read was left out');
          } else if (nodes.any((n) => n.code == node.code || n.subnet == node.subnet)) {
            problems.add('${file.path}: ${node.code} repeats a code or subnet and was left out');
          } else {
            nodes.add(node);
          }
        }
      } catch (_) {
        problems.add('${file.path} is not a JSON list of nodes: none');
      }
    }
    return VpnConfig(
      key: FilesRoster.unhex(hex),
      nodes: nodes,
      freeBytes: number('GHOST_VPN_FREE_GB', 5, 0, 10000) * gb,
      mbit: number('GHOST_VPN_MBIT', 20, 1, 10000),
      nodeLeases: number('GHOST_VPN_NODE_LEASES', 100, 1, 250),
      nodeMonthBytes: number('GHOST_VPN_NODE_MONTH_GB', 1000, 1, 1000000) * gb,
      minDays: number('GHOST_VPN_MIN_DAYS', 7, 0, 365),
      leaseFor: Duration(hours: number('GHOST_VPN_LEASE_HOURS', 24, 1, 168)),
      billing: (env['GHOST_VPN_BILLING'] ?? '').trim().toLowerCase() == 'on',
      stardustPerGb: number('GHOST_VPN_STARDUST_PER_GB', 200, 0, 1000000),
      packs: _packs(env['GHOST_VPN_PACKS'], problems),
      stardustGbMonth: number('GHOST_VPN_STARDUST_GB_MONTH', 100, 0, 100000),
    );
  }
}

List<int> _packs(String? said, List<String> problems) {
  final text = (said ?? '').trim();
  if (text.isEmpty) return const [1, 5, 20];
  final list = [for (final p in text.split(',')) int.tryParse(p.trim())];
  if (list.any((n) => n == null || n < 1 || n > 1000)) {
    problems.add('GHOST_VPN_PACKS is not GB sizes with commas between: 1,5,20');
    return const [1, 5, 20];
  }
  return [for (final n in list) n!];
}

/// Who may use the VPN, and how much (vpn_lease.dart says how the halves fit). Under `/vpn` on the relay it runs on:
///
/// - `GET /vpn/nodes`: `{ok, nodes: [{code, city, endpoint, server, api, lat?, lon?, full}], free, mbit}`.
/// - `POST /vpn/challenge` (signed with the app's hub key, [vpnAppWords]), body `{}`: `{ok, nonce}`, good for
///   [challengeFor] and once.
/// - `POST /vpn/lease` (hub-key signed), body `{nonce, node, device, wallet, walletSig}`: the wallet's personal_sign
///   (hex, 65 bytes) over [vpnWalletWords]. Asked for every connection (Matt: "Every connection"): the wallet signs each
///   time, and a lease is good for one connection's day, the device going back to it as its network changes. Answers
///   `{ok, lease: {lease, sig}, node, usage}`.
/// - `POST /vpn/usage` (hub-key signed), body `{}`: `{ok, usage}` for the meter: `{wallet?, used, free, extra, limit,
///   resetsAt, lease?}`.
/// - `POST /vpn/end` (hub-key signed), body `{lease}`: ends one of the asker's own leases (the app turning it off).
/// - `POST /vpn/report` (signed by a node's own key, [vpnNodeWords]), body `{node, leases: {id: bytes}}`, each the total
///   a lease's device has carried there: `{ok, cut: [id], left: {id: bytes}}`, the leases to drop and what the others
///   have left.
/// - `POST /vpn/buy` (hub-key signed), body `{gb, id}`: more data for Stardust, [VpnConfig.stardustPerGb] a GB, in
///   one of [VpnConfig.packs]; `id` is the app's own name for this buying (32 hex), so one asked twice is bought once.
///   Added to the wallet's `extra`, spent after the free GB and kept from month to month. The account needs its
///   wallet linked first (its first connection). `{ok, usage, stardust}`: what they have left after.
/// - `POST /vpn/topup`: buying more with money. Not on yet ([VpnConfig.billing]); `extra` bytes are already counted after the free
///   ones and carried from month to month, so turning it on is taking a payment and adding to `extra`.
/// - `GET /vpn/health`: `{ok, nodes}`.
///
/// Who: one wallet to one Uplink account, both ways, and the account [VpnConfig.minDays] old ([madeDayOf]), so a
/// signature alone (wallets are free to make) isn't a month's allowance. Kept in `vpn.json`: each wallet's month, each
/// node's month, and the leases not yet a day past their end. Byte counts only: never an address visited.
class VpnAuthority {
  VpnAuthority({required this.config, required this.madeDayOf, this.spendStardust, this.dataDir, DateTime Function()? now}) : _now = now ?? DateTime.now {
    _read();
  }

  final VpnConfig config;

  /// Accounts.madeDayOf: the day the hub id's account was made, or null where it has none.
  final String? Function(String hubId) madeDayOf;

  /// Handles.spendSouls: takes Stardust from a hub id, their total after, or null where they have too little. None:
  /// nothing is sold for Stardust.
  final int? Function(String hubId, int n, String why)? spendStardust;
  final Directory? dataDir;
  final DateTime Function() _now;

  static const most = 4096;
  static const skew = Duration(minutes: 5);
  static const challengeFor = Duration(minutes: 5);
  static const perAddressAnHour = 600;
  static const leasesAnHour = 30;
  static const challengesAnHour = 60;

  static const words = {
    'no_account': 'Make an Uplink account with recovery words first, then turn on the VPN.',
    'too_new': 'The VPN opens to accounts a week old. Try again in a few days.',
    'wallet_taken': 'That wallet is already used for the VPN by another Uplink account.',
    'wallet_other': 'This account uses a different wallet for the VPN. Connect that one.',
    'bad_wallet_signature': 'The wallet\'s signature didn\'t check out. Try again.',
    'challenge': 'That took too long. Try again.',
    'out_of_data': 'You\'ve used this month\'s VPN data.',
    'node_full': 'That relay\'s VPN is full just now. Pick another.',
    'no_node': 'That relay has no VPN.',
    'no_lease': 'That connection has ended.',
    'billing_off': 'More data can\'t be bought yet.',
    'no_wallet': 'Connect the VPN once with your wallet, then buy more data.',
    'pack': 'Pick one of the sizes on offer.',
    'not_enough': 'You don\'t have enough stardust.',
    'chain': 'Update Uplink to buy data with the Stardust in your wallet.',
    'buy_cap': 'That\'s more VPN data than a wallet can buy in 30 days.',
    'rate_limited': 'Too many at once. Try again in a while.',
    'bad_signature': 'The app\'s signature didn\'t check out. Make sure your clock is right, then try again.',
    'bad_request': 'That couldn\'t be read.',
    'too_large': 'That\'s too long.',
    'method': 'Not with that method.',
    'not_found': 'Nothing here.',
  };

  // --- what is kept -------------------------------------------------------------------------------------------------

  /// By wallet: {id (hub id), month, used, extra}.
  final Map<String, Map<String, Object?>> _wallets = {};

  /// Hub id -> wallet.
  final Map<String, String> _ids = {};

  /// By node code: {month, used}.
  final Map<String, Map<String, Object?>> _nodes = {};

  /// By lease id: {wallet, node, ip, until, seen, ended}.
  final Map<String, Map<String, Object?>> _leases = {};

  /// What was bought with Stardust, by the app's name for each buying: {by (hub id), wallet, gb, stardust, at}.
  final Map<String, Map<String, Object?>> _bought = {};

  // Not kept: challenges (nonce -> hub id, until), signed requests taken, and askings by address and person.
  final Map<String, (String, int)> _challenges = {};
  final Map<String, int> _replays = {};
  final Map<String, List<int>> _byAddress = {}, _leasesBy = {}, _challengesBy = {};
  static const _kept = 20000;

  /// How many signed requests are remembered at once, so none is taken twice; past it the oldest is let go (L27). Not
  /// a constant only so a test can fill it without twenty thousand signatures.
  static int replaysKept = 20000;

  /// The number of the last answer given to a node's report ([_report]).
  int _answered = 0;

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/vpn.json');

  void _read() {
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map;
      Map<String, Map<String, Object?>> maps(Object? m) => {if (m is Map) for (final e in m.entries) if (e.value is Map) e.key as String: (e.value as Map).cast<String, Object?>()};
      _wallets.addAll(maps(j['wallets']));
      _nodes.addAll(maps(j['nodes']));
      _leases.addAll(maps(j['leases']));
      _bought.addAll(maps(j['bought']));
      for (final e in _wallets.entries) {
        final id = e.value['id'];
        if (id is String) _ids[id] = e.key;
      }
    } catch (e) {
      stderr.writeln('vpn: vpn.json could not be read ($e); starting empty');
    }
  }

  void _write() {
    final f = _file;
    if (f == null) return;
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(jsonEncode({'v': 1, 'wallets': _wallets, 'nodes': _nodes, 'leases': _leases, 'bought': _bought}));
    tmp.renameSync(f.path);
  }

  // --- counting -----------------------------------------------------------------------------------------------------

  String get _month => vpnMonthOf(_now());

  /// [w]'s record, rolled into this month: extra bytes bought are spent after the free ones, and what is left of them
  /// carries over.
  Map<String, Object?> _wallet(String w) {
    final r = _wallets.putIfAbsent(w, () => {'month': _month, 'used': 0, 'extra': 0});
    if (r['month'] != _month) {
      final used = r['used'] as int? ?? 0, extra = r['extra'] as int? ?? 0;
      final spentExtra = used > config.freeBytes ? used - config.freeBytes : 0;
      r['extra'] = extra > spentExtra ? extra - spentExtra : 0;
      r['used'] = 0;
      r['month'] = _month;
    }
    return r;
  }

  Map<String, Object?> _node(String code) {
    final r = _nodes.putIfAbsent(code, () => {'month': _month, 'used': 0});
    if (r['month'] != _month) {
      r['month'] = _month;
      r['used'] = 0;
    }
    return r;
  }

  int _limitOf(Map<String, Object?> w) => config.freeBytes + (w['extra'] as int? ?? 0);
  int _leftOf(Map<String, Object?> w) {
    final left = _limitOf(w) - (w['used'] as int? ?? 0);
    return left > 0 ? left : 0;
  }

  bool _live(Map<String, Object?> l) => l['ended'] != true && (l['until'] as int) > _now().millisecondsSinceEpoch;

  Iterable<MapEntry<String, Map<String, Object?>>> _liveOn(String node) => _leases.entries.where((e) => e.value['node'] == node && _live(e.value));

  bool _full(VpnNode n) => _liveOn(n.code).length >= config.nodeLeases || (_node(n.code)['used'] as int) >= config.nodeMonthBytes;

  Map<String, Object?> _usage(String? wallet, String hubId) {
    final w = wallet == null ? null : _wallet(wallet);
    final live = wallet == null ? null : _leases.entries.where((e) => e.value['wallet'] == wallet && _live(e.value)).map((e) => e.key).firstOrNull;
    return {
      'wallet': ?wallet,
      'used': w?['used'] ?? 0,
      'free': config.freeBytes,
      'extra': w?['extra'] ?? 0,
      'limit': w == null ? config.freeBytes : _limitOf(w),
      'resetsAt': vpnMonthEnd(_now()).millisecondsSinceEpoch,
      'mbit': config.mbit,
      'lease': ?live,
    };
  }

  /// Forgets leases a day past their end, and challenges past theirs.
  void _tidy() {
    final now = _now().millisecondsSinceEpoch;
    _leases.removeWhere((_, l) => (l['until'] as int) + Duration.millisecondsPerDay < now);
    _challenges.removeWhere((_, c) => c.$2 < now);
  }

  static bool _room(Map<String, List<int>> list, String who, int most, int now) {
    final mine = list.remove(who) ?? [];
    mine.removeWhere((t) => now - t > Duration.millisecondsPerHour);
    final ok = mine.length < most;
    if (ok) mine.add(now);
    list[who] = mine;
    while (list.length > _kept) {
      list.remove(list.keys.first);
    }
    return ok;
  }

  // --- HTTP ---------------------------------------------------------------------------------------------------------

  /// Takes a request under `/vpn`: [segments] the whole path's.
  Future<void> handle(HttpRequest r, List<String> segments) async {
    Future<void> answer(int status, Map<String, Object?> body) async {
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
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

    final what = segments.length == 2 ? segments[1] : '';
    _tidy();
    if (r.method == 'GET') {
      if (what == 'nodes') {
        return answer(HttpStatus.ok, {
          'ok': true,
          'nodes': [for (final n in config.nodes) {...n.said, 'full': _full(n)}],
          'free': config.freeBytes,
          'mbit': config.mbit,
          'stardustPerGb': spendStardust == null ? 0 : config.stardustPerGb,
          'packs': config.packs,
        });
      }
      if (what == 'health') return answer(HttpStatus.ok, {'ok': true, 'nodes': config.nodes.length});
      return unread(HttpStatus.notFound, 'not_found');
    }
    if (r.method != 'POST') return unread(HttpStatus.methodNotAllowed, 'method');
    if (!const {'challenge', 'lease', 'usage', 'end', 'report', 'topup', 'buy'}.contains(what)) return unread(HttpStatus.notFound, 'not_found');
    if (what == 'topup' && !config.billing) return unread(HttpStatus.notImplemented, 'billing_off');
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
    final node = what == 'report';
    final signed = utf8.encode((node ? vpnNodeWords : vpnAppWords)(r.uri.path, time, hexOf(sha256(bytes))));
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
    _replays[said] = time;
    // Full, the oldest goes (as the Stardust bridge's list does), where once everyone was refused until some aged out:
    // any key at all signs a challenge, so one machine could fill it and keep every person and every node's report out
    // (audit of 2026-12-11, L27). What is let go is the request heard longest ago, the likeliest to be past its time.
    while (_replays.length > replaysKept) {
      _replays.remove(_replays.keys.first);
    }
    final Map<String, dynamic> j;
    try {
      j = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
    } catch (_) {
      return refuse(HttpStatus.badRequest, 'bad_request');
    }

    if (node) return _report(key, j, answer, refuse);

    final hubId = FilesRoster.idOf(key);
    switch (what) {
      case 'challenge':
        if (!_room(_challengesBy, hubId, challengesAnHour, now)) return refuse(HttpStatus.tooManyRequests, 'rate_limited');
        final nonce = vpnRandomId();
        _challenges[nonce] = (hubId, now + challengeFor.inMilliseconds);
        return answer(HttpStatus.ok, {'ok': true, 'nonce': nonce, 'id': hubId});
      case 'usage':
        return answer(HttpStatus.ok, {'ok': true, 'usage': _usage(_ids[hubId], hubId)});
      case 'end':
        final id = j['lease'];
        final l = id is String ? _leases[id] : null;
        if (l == null || l['wallet'] != _ids[hubId]) return refuse(HttpStatus.notFound, 'no_lease');
        _endLease(l);
        _write();
        return answer(HttpStatus.ok, {'ok': true, 'usage': _usage(_ids[hubId], hubId)});
      case 'lease':
        if (!_room(_leasesBy, hubId, leasesAnHour, now)) return refuse(HttpStatus.tooManyRequests, 'rate_limited');
        return _lease(hubId, j, answer, refuse);
      case 'buy':
        return _buy(hubId, j, answer, refuse);
      case 'topup':
        // Billing is built when it is turned on: what is paid, and how it is checked, are still to be chosen.
        return refuse(HttpStatus.notImplemented, 'billing_off');
    }
  }

  Future<void> _lease(String hubId, Map<String, dynamic> j, Future<void> Function(int, Map<String, Object?>) answer, Future<void> Function(int, String) refuse) async {
    final nonce = j['nonce'], code = j['node'], device = j['device'], walletSaid = j['wallet'], walletSig = j['walletSig'];
    // walletSig may be left out once this account's wallet is bound (Matt, 2026-12-08: "update the VPN to not need to
    // be signed for every connection"): the wallet signed when it was bound, and every request is signed with the
    // account's hub key all the same, so a later lease for the same wallet needs only the challenge.
    if (nonce is! String || code is! String || device is! String || walletSaid is! String || (walletSig != null && walletSig is! String)) return refuse(HttpStatus.badRequest, 'bad_request');
    final wallet = walletSaid.toLowerCase();
    if (!RegExp(r'^0x[0-9a-f]{40}$').hasMatch(wallet) || !VpnLease.isWireGuardKey(device)) return refuse(HttpStatus.badRequest, 'bad_request');
    final c = _challenges.remove(nonce);
    final now = _now();
    if (c == null || c.$1 != hubId || c.$2 < now.millisecondsSinceEpoch) return refuse(HttpStatus.unauthorized, 'challenge');
    final n = config.nodes.where((x) => x.code == code).firstOrNull;
    if (n == null) return refuse(HttpStatus.notFound, 'no_node');

    if (walletSig is String) {
      List<int> sigBytes;
      try {
        sigBytes = FilesRoster.unhex(walletSig.startsWith('0x') ? walletSig.substring(2) : walletSig);
      } catch (_) {
        return refuse(HttpStatus.badRequest, 'bad_request');
      }
      final message = utf8.encode(vpnWalletWords(wallet: wallet, node: code, device: device, hubId: hubId, nonce: nonce));
      if (Secp256k1.signer(message, sigBytes) != wallet) return refuse(HttpStatus.unauthorized, 'bad_wallet_signature');
    } else if (_ids[hubId] != wallet || _wallets[wallet]?['id'] != hubId) {
      // Not bound yet, or bound to another: the wallet signs.
      return refuse(HttpStatus.unauthorized, 'wallet_sign');
    }

    final day = madeDayOf(hubId);
    final made = day == null ? null : DateTime.tryParse('${day}T00:00:00Z');
    if (made == null) return refuse(HttpStatus.forbidden, 'no_account');
    if (now.toUtc().difference(made) < Duration(days: config.minDays)) return refuse(HttpStatus.forbidden, 'too_new');
    final mine = _ids[hubId];
    if (mine != null && mine != wallet) return refuse(HttpStatus.forbidden, 'wallet_other');
    final holder = _wallets[wallet]?['id'];
    if (holder is String && holder != hubId) return refuse(HttpStatus.forbidden, 'wallet_taken');

    final w = _wallet(wallet);
    final left = _leftOf(w);
    if (left <= 0) return refuse(HttpStatus.forbidden, 'out_of_data');
    // One connection to a wallet: a new one ends the one before (its node drops it at its next report).
    for (final l in _leases.values) {
      if (l['wallet'] == wallet && _live(l)) _endLease(l);
    }
    if (_full(n)) return refuse(HttpStatus.serviceUnavailable, 'node_full');
    // The address: the one this wallet last had on this node, where it still stands in its name; else the first that is
    // nobody's. An address is somebody's while a lease on it is live, and, once the lease is ended, until its node is
    // known to have dropped it ([_report]) or its time is up. Before (audit of 2026-12-11, M20) an ended lease kept its
    // address its whole 24 hours and each new lease took another, so one account asking again and again held all 253
    // of a node's addresses within ten hours and everyone else was told the node was full.
    //
    // Why a wallet may have its own back at once, and nobody else may: the node takes any lease the authority signed
    // that it has not been told is ended, and puts whoever held the address before off it (vpn_node.dart: "another
    // lease on the same address or device goes first", and WireGuard itself moves an allowed address to the peer it is
    // set on, so no two peers ever hold one). So an ended lease the node has not heard of could put a stranger given
    // its address off the node; against the wallet's own newer lease it only ever puts off itself.
    final at = now.millisecondsSinceEpoch;
    final here = _leases.values.where((l) => l['node'] == code && (l['until'] as int) > at).toList();
    final taken = {for (final l in here) if (l['wallet'] != wallet && (l['ended'] != true || l['dropped'] != true)) l['ip']};
    String? ip;
    for (final l in here.reversed) {
      if (l['wallet'] == wallet && !taken.contains(l['ip'])) {
        ip = l['ip'] as String?;
        break;
      }
    }
    for (var host = 2; host <= 254 && ip == null; host++) {
      final a = '10.64.${n.subnet}.$host';
      if (!taken.contains(a)) ip = a;
    }
    if (ip == null) return refuse(HttpStatus.serviceUnavailable, 'node_full');

    w['id'] = hubId;
    _ids[hubId] = wallet;
    final lease = VpnLease(id: vpnRandomId(), wallet: wallet, device: device, node: code, ip: ip, bytes: left, mbit: config.mbit, until: now.add(config.leaseFor).millisecondsSinceEpoch);
    _leases[lease.id] = {'wallet': wallet, 'node': code, 'ip': ip, 'until': lease.until, 'seen': 0};
    _write();
    return answer(HttpStatus.ok, {'ok': true, 'lease': lease.signedBy(config.key), 'node': n.said, 'usage': _usage(wallet, hubId)});
  }

  /// Stardust v2 (stardust_v2.dart) is on: data is bought by a signed spend ([stardustQuote]), and `/vpn/buy` says
  /// `chain`. Set by bin/relay.dart.
  bool chainOnly = false;

  /// v2: what [j]'s pack (`{gb, id}`, as `/vpn/buy` has it) costs [hubId], or why it can't be had.
  SpendQuote stardustQuote(String hubId, Map<String, dynamic> j) {
    final gb = j['gb'], id = j['id'];
    if (gb is! int || id is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) return const SpendQuote.refused('bad_request');
    if (config.stardustPerGb <= 0) return const SpendQuote.refused('off');
    if (_bought.containsKey(id)) return const SpendQuote.refused('id_used');
    final wallet = _ids[hubId];
    if (wallet == null) return const SpendQuote.refused('no_vpn');
    if (!config.packs.contains(gb)) return const SpendQuote.refused('pack');
    if (config.stardustGbMonth > 0 && _boughtLately(wallet) + gb > config.stardustGbMonth) return const SpendQuote.refused('buy_cap');
    return SpendQuote(kind: 'vpn', n: gb * config.stardustPerGb, what: 'vpn:$id', says: 'VPN data: $gb GB', same: 'vpn:$id', keep: {'gb': gb, 'id': id});
  }

  /// v2: [hubId]'s spend on [gb] GB (bought under [id]) is final: the data is theirs.
  void stardustBought(String hubId, int n, int gb, String id) {
    if (_bought.containsKey(id)) return;
    final wallet = _ids[hubId];
    if (wallet == null) return;
    final w = _wallet(wallet);
    w['extra'] = (w['extra'] as int? ?? 0) + gb * VpnConfig.gb;
    _bought[id] = {'by': hubId, 'wallet': wallet, 'gb': gb, 'stardust': n, 'at': _now().millisecondsSinceEpoch, 'chain': true};
    _write();
  }

  Future<void> _buy(String hubId, Map<String, dynamic> j, Future<void> Function(int, Map<String, Object?>) answer, Future<void> Function(int, String) refuse) async {
    final gb = j['gb'], id = j['id'];
    if (gb is! int || id is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) return refuse(HttpStatus.badRequest, 'bad_request');
    if (chainOnly && !_bought.containsKey(id)) return refuse(HttpStatus.conflict, 'chain');
    final spend = spendStardust;
    if (spend == null || config.stardustPerGb <= 0) return refuse(HttpStatus.notImplemented, 'billing_off');
    final wallet = _ids[hubId];
    final before = _bought[id];
    if (before != null) {
      // Asked again (an answer lost on the way): the first buying's answer, nothing taken twice.
      if (before['by'] != hubId) return refuse(HttpStatus.conflict, 'bad_request');
      return answer(HttpStatus.ok, {'ok': true, 'again': true, 'usage': _usage(wallet, hubId)});
    }
    if (wallet == null) return refuse(HttpStatus.forbidden, 'no_wallet');
    if (!config.packs.contains(gb)) return refuse(HttpStatus.badRequest, 'pack');
    if (config.stardustGbMonth > 0 && _boughtLately(wallet) + gb > config.stardustGbMonth) return refuse(HttpStatus.tooManyRequests, 'buy_cap');
    final price = gb * config.stardustPerGb;
    final left = spend(hubId, price, 'VPN data: $gb GB');
    if (left == null) return refuse(HttpStatus.paymentRequired, 'not_enough');
    final w = _wallet(wallet);
    w['extra'] = (w['extra'] as int? ?? 0) + gb * VpnConfig.gb;
    _bought[id] = {'by': hubId, 'wallet': wallet, 'gb': gb, 'stardust': price, 'at': _now().millisecondsSinceEpoch};
    _write();
    return answer(HttpStatus.ok, {'ok': true, 'usage': _usage(wallet, hubId), 'stardust': left});
  }

  /// The GB [wallet] bought for Stardust in the last 30 days ([VpnConfig.stardustGbMonth]).
  int _boughtLately(String wallet) {
    final since = _now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    var gb = 0;
    for (final b in _bought.values) {
      final at = b['at'];
      if (b['wallet'] == wallet && at is int && at > since) gb += b['gb'] as int? ?? 0;
    }
    return gb;
  }

  /// Ends [l]: its node drops it when it is next told ([_report]), and its address is kept from everyone but its own
  /// wallet until then.
  void _endLease(Map<String, Object?> l) {
    if (l['ended'] == true) return;
    l['ended'] = true;
    l.remove('told');
    l.remove('dropped');
  }

  Future<void> _report(List<int> key, Map<String, dynamic> j, Future<void> Function(int, Map<String, Object?>) answer, Future<void> Function(int, String) refuse) async {
    final code = j['node'], counts = j['leases'];
    final n = config.nodes.where((x) => x.code == code).firstOrNull;
    if (n == null || !_same(n.key, key)) return refuse(HttpStatus.unauthorized, 'bad_signature');
    if (counts is! Map) return refuse(HttpStatus.badRequest, 'bad_request');
    // Which ended leases the node is known to have dropped (M20: their addresses are then anybody's). A node says the
    // `at` of the last answer it took in (`after`); every lease named in that answer's `cut`, or an earlier one's, it
    // has ended and will never let in again. A node from before this says no `after`: there, a lease it was told of
    // in two answers is taken as dropped at the third report (one answer lost on the way is covered, two are not
    // expected of a node that goes on reporting each minute).
    final after = j['after'];
    for (final l in _leases.values) {
      final told = l['told'];
      if (l['node'] != n.code || l['ended'] != true || l['dropped'] == true || told is! int) continue;
      if (after is int ? after >= told : (l['tolds'] as int? ?? 0) >= 2) l['dropped'] = true;
    }
    final node = _node(n.code);
    final cut = <String>[];
    final left = <String, int>{};
    for (final e in counts.entries) {
      final id = e.key, total = e.value;
      final l = id is String ? _leases[id] : null;
      if (l == null || l['node'] != n.code || total is! int || total < 0) {
        if (id is String) cut.add(id);
        continue;
      }
      final seen = l['seen'] as int? ?? 0;
      // A count lower than the last means the node's counter started again (its interface was made anew).
      final grew = total >= seen ? total - seen : total;
      l['seen'] = total;
      final w = _wallet(l['wallet'] as String);
      w['used'] = (w['used'] as int) + grew;
      node['used'] = (node['used'] as int) + grew;
      final rest = _leftOf(w);
      if (!_live(l) || rest <= 0) {
        l['ended'] = true;
        cut.add(id);
      } else {
        left[id] = rest;
      }
    }
    // Leases the node didn't name that have ended are cut too, in case it still holds them.
    for (final e in _leases.entries) {
      if (e.value['node'] == n.code && !_live(e.value) && !counts.containsKey(e.key) && !cut.contains(e.key)) cut.add(e.key);
    }
    // Each answer has a number of its own, rising (the clock's, or one more than the last where the clock stood still
    // or went back), which the node says back.
    final now = _now().millisecondsSinceEpoch;
    final at = _answered = now > _answered ? now : _answered + 1;
    for (final id in cut) {
      final l = _leases[id];
      if (l == null || l['ended'] != true) continue;
      l['told'] ??= at;
      l['tolds'] = (l['tolds'] as int? ?? 0) + 1;
    }
    _write();
    return answer(HttpStatus.ok, {'ok': true, 'cut': cut, 'left': left, 'at': at});
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
