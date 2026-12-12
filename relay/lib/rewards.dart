import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'files.dart';
import 'p256.dart';
import 'sha256.dart';

/// Stardust for running a relay (Matt, 2026-12-03: features to bring investors in, "community-run relays with
/// rewards", paid in Stardust). Two halves, both in this file:
///
/// **On any relay: who its keeper is ([RewardCard]).** A keeper who wants Stardust for their relay sets
/// `GHOST_REWARD_TO` to their Uplink id (32 hex digits, Settings › About this device in the app) and turns on talking to
/// other relays (`GHOST_FED`). The relay then answers `GET /reward` with `{relay, to}`: its name among relays (made from
/// its key, federation.dart) and that id. Saying so is how a keeper shows the relay is theirs: only whoever runs it
/// can make it say it.
///
/// **On the relay that keeps Stardust (satellite.im): the rewards ([Rewards]).**
///
/// - **Claimed** by its keeper, from the app: `POST /rewards/claim` `{hub}`, signed by their own hub key as feedback
///   is ([Files.signedWords]'s words, under `ghost-files v1`). The relay at that hub's address is asked `GET /reward`,
///   and taken only where it names the one who signed.
/// - **Looked at** every [probeEvery]: asked `/reward` again; it is up where it answers, as the same relay, for the
///   same keeper.
/// - **What it carried** is counted here, not taken from what it says: every byte this relay passed to it or took from
///   it over their link (federation.dart, [carried]), which only real people's packets make.
/// - **Paid** once a day (UTC), for the day before, to the keeper's account: [daily] where it was up for at least
///   [upEnough] of the looks, and [perStep] for each [step] of bytes carried, all of it at most [mostADay]. The day's
///   rules are in `GET /rewards`, with every claimed relay's day so far and what it has been paid in all, for the app's
///   list (names of relays and their hosts only, never their keepers).
///
/// **Made harder to farm** (Matt, 2026-12-08: "We want to avoid this being able to be gamified"; the app's
/// docs/stardust_token.md):
///
/// - **Proved, not said.** Each look asks `/reward?c=<a fresh number>`, and a relay from this one on answers with its
///   federation key's signature over that number, its name and its keeper ([RewardCard.words]); the name must be that
///   key's. A file that says `{relay, to}` can't sign a number it has never seen. With [signedOnly] (`GHOST_REWARDS_SIGNED=1`)
///   an answer that isn't signed is not up.
/// - **A pool, not a price** ([pool], `GHOST_STARDUST_RELAY_POOL`): every relay's day closes at once, each weighed as
///   [due] says, and the pool is shared by weight, no relay getting more than its own. Twice as many relays make
///   smaller shares, not more Stardust. Relays on one network (IPv4 /24, IPv6 /48) count once, the best of them; a
///   keeper's relays count in full, then a half, a quarter and so on ([keeperShare]); the relays in [unpaid] (the
///   project's own) never.
/// - **Held** ([earn], set where the Stardust buckets are on): a day's pay is held 30 days under `relay:<name>:<day>`,
///   so a relay found faking is taken back (handles.dart's clawback).
///
/// **And harder still** (the 2026-12-08 audit: a script signing for a thousand keys took most of the pool, one fresh key
/// for each relay dodged the keeper's halves, and an unknown network was no network):
///
/// - **A keeper is a person** ([personOf]: a username held a month and a number verified a month ago). Only such a
///   keeper may claim, a relay whose keeper is no longer one earns nothing, and a person's relays are counted together:
///   [mostPerKeeper] in all and [keeperShare] across them, whatever keys they claim with.
/// - **Carried for people, not bytes.** A relay's day pays only where it carried packets for at least [minPeople]
///   established people on its side of the link, each person counted for one relay a day, and only [perPersonMost] of
///   each one's bytes. A keeper's own bots, writing to each other, make nothing unless each is a person a month old.
/// - **The network is where the answer came from**: the address the look at `/reward` connected to, not a name the
///   keeper's own DNS gives. A relay whose network can't be found counts on one network with every other such relay.
class Rewards {
  Rewards({
    required this.dataDir,
    required this.give,
    required this.here,
    this.earn,
    this.pool,
    this.signedOnly = false,
    this.unpaid = const {},
    this.personOf,
    this.localForTests = false,
    Future<Map<String, dynamic>?> Function(Uri url)? fetch,
    Future<String?> Function(String host)? netOf,
    DateTime Function()? now,
    Random? random,
  }) : _fetchWith = fetch,
       _netOfWith = netOf,
       _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final Directory dataDir;

  /// Gives Stardust as a bounty is given (handles.dart giveBounty): their total after.
  final int Function(String to, int n, String why) give;

  /// Whether a relay of this name is linked to this one now (federation.dart), for the list.
  final bool Function(String relay) here;

  /// Gives Stardust held under a ref (handles.dart's earn), in place of [give], where set.
  final int Function(String to, int n, String why, String ref)? earn;

  /// The most Stardust all relays share in a day; null, each relay is paid [due] in full, as before.
  final int? pool;

  /// Whether only a signed answer at `/reward` counts a relay up ([RewardCard.words]).
  final bool signedOnly;

  /// Relays never paid: the project's own.
  final Set<String> unpaid;

  /// Who [id] is where it is an established person (handles.dart's establishedPerson), else null. Unset (a test), each
  /// id is a person of its own.
  final String? Function(String id)? personOf;

  /// A test's own relay on this machine may be asked, over plain http (`127.0.0.1:port`, `localhost:port`). Never set
  /// by the relay itself: there every look at `/reward` is https to a public address ([publicAddress]).
  final bool localForTests;

  final Future<Map<String, dynamic>?> Function(Uri url)? _fetchWith;
  final Future<String?> Function(String host)? _netOfWith;
  Future<Map<String, dynamic>?> _fetch(Uri url) => (_fetchWith ?? _get)(url);
  Future<String?> _netOf(String host) => (_netOfWith ?? _peerNet)(host);

  /// The address each host's last answer at `/reward` came from, by host.
  final Map<String, InternetAddress> _peers = {};
  final DateTime Function() _now;
  final Random _random;

  /// Of a keeper's relays, best first, what share of its weight each counts for.
  static const keeperShare = [1.0, 0.5, 0.25, 0.125, 0.0625];

  static const probeEvery = Duration(minutes: 10);
  static const upEnough = 0.9;
  static const daily = 20, perStep = 1, step = 10 << 20, mostADay = 200;

  /// The fewest established people a relay must carry for in a day to be paid, and the most of one person's bytes
  /// counted toward its pay (100 MB: 10 Stardust).
  static const minPeople = 3, perPersonMost = 10 * step;

  /// Each person carried for today, by a short hash: the day, and the relay they count for.
  final Map<String, (String, String)> _servedBy = {};

  /// How many relays one keeper may claim, and claims tried a minute in all.
  static const mostPerKeeper = 5, claimsAMinute = 20;

  /// Claims a minute from one place before any is read, and from one person once signed (audit of 2026-12-11, L17). A
  /// keeper claims a handful of relays, once each; five a minute is all of them at once, and thirty from an address
  /// is six such keepers behind it in the same minute.
  static const claimsAMinuteAPlace = 30, claimsAMinuteEach = 5;
  final Map<String, int> _claimsBy = {};

  final Map<String, _Claimed> _relays = {};
  Timer? _timer;
  int _claimsMinute = 0, _claimsN = 0, _claimsByMinute = 0;
  final Map<String, int> _replays = {};

  File get _file => File('${dataDir.path}/rewards.json');
  String _day(DateTime at) => at.toUtc().toIso8601String().substring(0, 10);

  Future<void> start() async {
    try {
      final j = jsonDecode(_file.readAsStringSync()) as Map;
      for (final r in (j['relays'] as List? ?? const [])) {
        final c = _Claimed.fromJson(r as Map);
        _relays[c.relay] = c;
        for (final p in c.people.keys) {
          _servedBy[p] = (c.day, c.relay);
        }
      }
    } catch (_) {}
    _timer = Timer.periodic(probeEvery, (_) => unawaited(tick()));
  }

  void stop() {
    _timer?.cancel();
    _save();
  }

  void _save() {
    try {
      dataDir.createSync(recursive: true);
      final tmp = File('${_file.path}.tmp')..writeAsStringSync(jsonEncode({'relays': [for (final r in _relays.values) r.toJson()]}));
      tmp.renameSync(_file.path);
    } catch (_) {}
  }

  /// A keeper moved to new keys (moves.dart, once the move's window closed with no contest): the relays they claimed are
  /// theirs under the new id, paid to it from now on. Their relay may go on saying the old id at `/reward` until they set
  /// GHOST_REWARD_TO again, and is still counted up meanwhile. How many moved.
  int moveKeeper(String old, String next) {
    var n = 0;
    for (final r in _relays.values) {
      if (r.to != old) continue;
      r.was = old;
      r.to = next;
      n++;
    }
    if (n > 0) _save();
    return n;
  }

  /// Bytes passed to or taken from the relay named [relay] over a link (federation.dart), for [who] on that relay's
  /// side of it: counted where it is claimed. All of it is shown; what pays is only what was carried for established
  /// people ([personOf]), each counted for one relay a day and up to [perPersonMost].
  void carried(String relay, int bytes, [String? who]) {
    final r = _relays[relay];
    if (r == null) return;
    _roll(r);
    r.bytes += bytes;
    if (who == null) return;
    final person = personOf == null ? who : personOf!(who);
    if (person == null) return;
    final key = hexOf(sha256(utf8.encode('ghost-reward-person v1|$person'))).substring(0, 16);
    final had = _servedBy[key];
    if (had != null && had.$1 == r.day && had.$2 != relay) return;
    _servedBy[key] = (r.day, relay);
    r.people[key] = min(perPersonMost, (r.people[key] ?? 0) + bytes);
  }

  /// What [r] carried that pays: each person's bytes, up to [perPersonMost] each.
  static int _counted(_Claimed r) => r.people.values.fold(0, (a, b) => a + b);

  /// [r]'s day moved on: the day it counted is paid, and a new one begins. With a [pool], every relay's day is closed
  /// together ([_closeAll]).
  void _roll(_Claimed r) {
    final today = _day(_now());
    if (r.day == today) return;
    if (pool != null) return _closeAll(today);
    if (r.day.isNotEmpty) {
      final n = due(probes: r.probes, up: r.up, bytes: _counted(r), people: r.people.length);
      if (n > 0 && !unpaid.contains(r.relay) && _keeperOf(r) != null) {
        _pay(r, n);
        r.paid += n;
        r.lastPaid = n;
      } else {
        r.lastPaid = 0;
      }
    }
    r
      ..day = today
      ..probes = 0
      ..up = 0
      ..bytes = 0
      ..people.clear();
    _save();
  }

  /// Who [r]'s keeper is as a person, or null where they are not one (and [r] earns nothing).
  String? _keeperOf(_Claimed r) => personOf == null ? r.to : personOf!(r.to);

  void _pay(_Claimed r, int n) {
    final why = 'Running the relay ${r.host} on ${r.day}';
    if (earn != null) {
      earn!(r.to, n, why, 'relay:${r.relay}:${r.day}');
    } else {
      give(r.to, n, why);
    }
  }

  /// Closes the day of every relay whose day is not [today]: each weighed ([weights]), the [pool] shared by weight
  /// (none getting more than its weight), paid, and a new day begun.
  void _closeAll(String today) {
    final closing = [for (final r in _relays.values) if (r.day != today) r];
    final byDay = <String, List<_Claimed>>{};
    for (final r in closing) {
      if (r.day.isNotEmpty) (byDay[r.day] ??= []).add(r);
    }
    for (final day in byDay.values) {
      final w = weights(day);
      final total = w.values.fold<double>(0, (a, b) => a + b);
      final scale = total <= pool! || total == 0 ? 1.0 : pool! / total;
      for (final r in day) {
        final n = ((w[r.relay] ?? 0) * scale).floor();
        if (n > 0) {
          _pay(r, n);
          r.paid += n;
          r.lastPaid = n;
        } else {
          r.lastPaid = 0;
        }
      }
    }
    for (final r in closing) {
      r
        ..day = today
        ..probes = 0
        ..up = 0
        ..bytes = 0
        ..net = null
        ..people.clear();
    }
    _save();
  }

  /// Each of [relays]' weight for one day: what it earned ([due]), none for the [unpaid] or a keeper who is not a
  /// person, only the best of those on one network (all those on a network not found being on one), and a person's
  /// relays in full, then by [keeperShare].
  Map<String, double> weights(List<_Claimed> relays) {
    final keepers = {for (final r in relays) r.relay: _keeperOf(r)};
    final base = {
      for (final r in relays)
        r.relay: unpaid.contains(r.relay) || keepers[r.relay] == null ? 0 : due(probes: r.probes, up: r.up, bytes: _counted(r), people: r.people.length),
    };
    final best = <String, _Claimed>{};
    for (final r in relays) {
      final net = r.net ?? '?';
      if (base[r.relay] == 0) continue;
      final had = best[net];
      if (had == null || base[r.relay]! > base[had.relay]!) best[net] = r;
    }
    for (final r in relays) {
      if (best[r.net ?? '?'] != r) base[r.relay] = 0;
    }
    final out = <String, double>{};
    final byKeeper = <String, List<_Claimed>>{};
    for (final r in relays) {
      (byKeeper[keepers[r.relay] ?? 'none:${r.relay}'] ??= []).add(r);
    }
    for (final mine in byKeeper.values) {
      mine.sort((a, b) => base[b.relay]!.compareTo(base[a.relay]!));
      for (var i = 0; i < mine.length; i++) {
        out[mine[i].relay] = base[mine[i].relay]! * (i < keeperShare.length ? keeperShare[i] : 0);
      }
    }
    return out;
  }

  /// The network [host]'s last answer came from, as a prefix: an IPv4 /24 or an IPv6 /48; null where it is not known.
  Future<String?> _peerNet(String host) async {
    final name = host.contains(':') ? host.substring(0, host.lastIndexOf(':')) : host;
    final a = _peers[name];
    return a == null ? null : netPrefix(a);
  }

  /// [a]'s network: its first three bytes (IPv4) or six (IPv6), in hex.
  static String netPrefix(InternetAddress a) => '${a.type == InternetAddressType.IPv4 ? 4 : 6}:${hexOf(a.rawAddress.sublist(0, a.type == InternetAddressType.IPv4 ? 3 : 6))}';

  /// What a day of [probes] looks, [up] of them answered, and [bytes] carried for [people] established people earns.
  static int due({required int probes, required int up, required int bytes, required int people}) {
    if (probes == 0 || up / probes < upEnough || people < minPeople) return 0;
    return min(mostADay, daily + perStep * (bytes ~/ step));
  }

  /// Looks at every claimed relay once, and pays the days that ended.
  Future<void> tick() async {
    final today = _day(_now());
    _servedBy.removeWhere((_, s) => s.$1 != today);
    for (final r in _relays.values.toList()) {
      _roll(r);
      r.probes++;
      final said = await _ask(r.host);
      if (said != null && said.relay == r.relay && (said.to == r.to || (r.was != null && said.to == r.was))) {
        r.up++;
        // Where the answer came from: the last one the day is closed with.
        r.net = await _netOf(r.host) ?? r.net;
      }
    }
    _save();
  }

  /// Whether [a] is an address out on the internet: not this machine, not a private or shared network, not a
  /// link-local one (a cloud's metadata service lives there), not multicast or reserved. An IPv4 address written as
  /// IPv6 (::ffff:a.b.c.d, 64:ff9b::a.b.c.d) is read as the IPv4 one it is.
  static bool publicAddress(InternetAddress a) {
    final b = a.rawAddress;
    bool v4(int b0, int b1, int b2) =>
        !(b0 == 0 || b0 == 10 || b0 == 127 || b0 >= 224 || (b0 == 100 && b1 >= 64 && b1 < 128) || (b0 == 169 && b1 == 254) || (b0 == 172 && b1 >= 16 && b1 < 32) || (b0 == 192 && b1 == 168) || (b0 == 192 && b1 == 0 && b2 == 0) || (b0 == 198 && (b1 == 18 || b1 == 19)));
    if (b.length == 4) return v4(b[0], b[1], b[2]);
    if (b.length != 16) return false;
    if (b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff) return v4(b[12], b[13], b[14]);
    if (b[0] == 0 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b && b.sublist(4, 12).every((x) => x == 0)) return v4(b[12], b[13], b[14]);
    if (b.sublist(0, 15).every((x) => x == 0)) return false; // :: and ::1
    if ((b[0] & 0xfe) == 0xfc || (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) || b[0] == 0xff) return false;
    return true;
  }

  /// A connection for [uri] to an address checked first: every address the name gives must be public
  /// ([publicAddress]), and the one connected to is one of those looked at, so a name can't answer with a public
  /// address for the look and a private one for the connection. [localForTests] lets this machine through.
  Future<ConnectionTask<Socket>> _connect(Uri uri, String? proxyHost, int? proxyPort) async {
    final literal = InternetAddress.tryParse(uri.host);
    final all = literal != null ? [literal] : await InternetAddress.lookup(uri.host).timeout(const Duration(seconds: 10));
    if (all.isEmpty || !all.every((a) => publicAddress(a) || (localForTests && a.isLoopback))) throw const SocketException('not a public address');
    final task = await Socket.startConnect(all.first, uri.port);
    if (uri.scheme != 'https') return task;
    return ConnectionTask.fromSocket(task.socket.then((plain) => SecureSocket.secure(plain, host: uri.host)), task.cancel);
  }

  Future<Map<String, dynamic>?> _get(Uri url) async {
    // Only ever https to a public address, and never wherever an answer points next (audit of 2026-12-11, L17: any
    // key could have this relay GET a host and port of its choosing, this machine's and its private network's
    // included, over plain http for a name that began "localhost", following redirects).
    if (url.scheme != 'https' && !localForTests) return null;
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = _connect;
    try {
      final req = await http.getUrl(url).timeout(const Duration(seconds: 10));
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 10));
      final peer = res.connectionInfo?.remoteAddress;
      if (peer != null) {
        _peers.remove(url.host);
        _peers[url.host] = peer;
        while (_peers.length > 4096) {
          _peers.remove(_peers.keys.first);
        }
      }
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).take(64).join().timeout(const Duration(seconds: 10));
      if (text.length > 4096) return null;
      return (jsonDecode(text) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static final _hostRe = RegExp(r'^[a-z0-9.-]+(:[0-9]{1,5})?$');
  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');

  /// Asks the relay at [host] whose it is, with a fresh number for it to sign: its name and keeper where it answers
  /// (signed, where [signedOnly]), or null.
  Future<({String relay, String to, bool signed})?> _ask(String host) async {
    final name = host.split(':').first;
    final local = localForTests && (name == '127.0.0.1' || name == 'localhost');
    final c = hexOf([for (var i = 0; i < 16; i++) _random.nextInt(256)]);
    final j = await _fetch(Uri.parse('${local ? 'http' : 'https'}://$host/reward?c=$c'));
    final relay = j?['relay'], to = j?['to'];
    if (relay is! String || to is! String || relay.isEmpty || relay.length > 64 || !_hex32.hasMatch(to)) return null;
    final signed = RewardCard.check(j!, c);
    if (signedOnly && !signed) return null;
    return (relay: relay, to: to, signed: signed);
  }

  /// The id of whoever signed [r] over [body], or null.
  String? _signer(HttpRequest r, List<int> body) {
    try {
      final key = base64Decode(r.headers.value('x-ghost-key') ?? '');
      final sig = base64Decode(r.headers.value('x-ghost-sig') ?? '');
      final time = int.parse(r.headers.value('x-ghost-time') ?? '');
      final now = _now().millisecondsSinceEpoch;
      if ((now - time).abs() > Files.skew.inMilliseconds) return null;
      final words = Files.signedWords(r.method, r.uri.toString(), time, hexOf(sha256(body)));
      final said = hexOf(sha256([...key, ...utf8.encode(words)]));
      _replays.removeWhere((_, at) => (now - at).abs() > Files.skew.inMilliseconds);
      if (_replays.containsKey(said)) return null;
      if (!P256.verify(key, utf8.encode(words), sig)) return null;
      _replays[said] = time;
      return hexOf(sha256(key).sublist(0, 16));
    } catch (_) {
      return null;
    }
  }

  Future<void> _answer(HttpRequest r, int status, Map<String, Object?> body) async {
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set('cache-control', 'no-store')
      ..headers.set('access-control-allow-origin', '*')
      ..write(jsonEncode(body));
    await r.response.close();
  }

  /// `GET /rewards` and `POST /rewards/claim`.
  Future<void> handle(HttpRequest r, List<String> segments) async {
    try {
      if (r.method == 'OPTIONS') {
        r.response
          ..statusCode = HttpStatus.noContent
          ..headers.set('access-control-allow-origin', '*')
          ..headers.set('access-control-allow-methods', 'GET, POST')
          ..headers.set('access-control-allow-headers', 'content-type, x-ghost-key, x-ghost-time, x-ghost-sig')
          ..headers.set('access-control-max-age', '600');
        return await r.response.close();
      }
      if (segments.length == 1 && r.method == 'GET') return await _answer(r, HttpStatus.ok, list());
      if (segments.length == 2 && segments[1] == 'claim' && r.method == 'POST') return await _claim(r);
      return await _answer(r, HttpStatus.notFound, {'err': 'No.'});
    } catch (_) {
      try {
        await _answer(r, HttpStatus.internalServerError, {'err': 'Something went wrong.'});
      } catch (_) {}
    }
  }

  /// What `GET /rewards` says: the rules, and each claimed relay's day so far, most carried first.
  Map<String, Object?> list() {
    final relays = _relays.values.toList()..forEach(_roll);
    relays.sort((a, b) => b.bytes != a.bytes ? b.bytes.compareTo(a.bytes) : b.paid.compareTo(a.paid));
    return {
      'rules': {'daily': daily, 'perStep': perStep, 'step': step, 'most': mostADay, 'up': upEnough, 'every': probeEvery.inMinutes, 'pool': ?pool, 'signed': signedOnly, 'people': minPeople, 'perPerson': perPersonMost},
      'relays': [
        for (final r in relays)
          {'relay': r.relay, 'host': r.host, 'linked': here(r.relay), 'probes': r.probes, 'up': r.up, 'bytes': r.bytes, 'people': r.people.length, 'paid': r.paid, 'last': r.lastPaid, 'since': r.since},
      ],
    };
  }

  Future<void> _claim(HttpRequest r) async {
    final minute = _now().millisecondsSinceEpoch ~/ 60000;
    if (minute != _claimsMinute) {
      _claimsMinute = minute;
      _claimsN = 0;
    }
    // Counted in three places (audit of 2026-12-11, L17: the one count, for the whole relay and taken before the
    // signature was looked at, let anyone sending twenty a minute keep every keeper out): by place before anything is
    // read; by person once signed; and in all, as before, but only of claims that get as far as asking another relay,
    // which now takes an established person.
    bool room(String who, int most) {
      if (_claimsBy.length > 20000) _claimsBy.clear();
      final n = (_claimsBy[who] ?? 0) + 1;
      _claimsBy[who] = n;
      return n <= most;
    }

    Future<void> tooMany() => _answer(r, HttpStatus.tooManyRequests, {'err': 'Too many at once. Try again in a minute.'});
    if (minute != _claimsByMinute) {
      _claimsByMinute = minute;
      _claimsBy.clear();
    }
    if (!room('at ${Files.addressOf(r)}', claimsAMinuteAPlace)) {
      try {
        r.response.persistentConnection = false;
      } catch (_) {}
      return tooMany();
    }
    final body = BytesBuilder(copy: false);
    await for (final piece in r.timeout(const Duration(seconds: 30))) {
      body.add(piece);
      if (body.length > 2048) return _answer(r, HttpStatus.requestEntityTooLarge, {'err': 'Too long.'});
    }
    final bytes = body.takeBytes();
    final who = _signer(r, bytes);
    if (who == null) return _answer(r, HttpStatus.unauthorized, {'err': 'Bad signature.'});
    final hub = (jsonDecode(utf8.decode(bytes)) as Map)['hub'];
    final url = hub is String ? Uri.tryParse(hub.trim()) : null;
    final host = url == null ? '' : '${url.host.toLowerCase()}${url.hasPort && url.port != 443 && url.port != 80 ? ':${url.port}' : ''}';
    if (url == null || !{'wss', 'ws', 'https', 'http'}.contains(url.scheme) || !_hostRe.hasMatch(host) || host.isEmpty) {
      return _answer(r, HttpStatus.badRequest, {'err': 'That isn\'t a relay\'s address, like wss://relay.example.com/hub.'});
    }
    // Who asks is looked at before any relay is asked on their word (L17): before, a key made a moment ago had this
    // relay fetch from wherever it named.
    final person = personOf == null ? who : personOf!(who);
    if (person == null) {
      return _answer(r, HttpStatus.forbidden, {'err': 'Relays are claimed by an account with a username a month old and a phone number verified a month ago.'});
    }
    if (!room('by $person', claimsAMinuteEach) || ++_claimsN > claimsAMinute) return tooMany();
    final said = await _ask(host);
    if (said == null) {
      return _answer(r, HttpStatus.badRequest, {'err': 'That relay doesn\'t say whose it is. Set GHOST_REWARD_TO to your Uplink id and GHOST_FED to open on it, restart it, and try again.'});
    }
    if (said.to != who) return _answer(r, HttpStatus.forbidden, {'err': 'That relay names another Uplink id as its keeper. Set GHOST_REWARD_TO to yours.'});
    final had = _relays[said.relay];
    if (had != null && had.to != who) return _answer(r, HttpStatus.conflict, {'err': 'That relay is claimed by someone else.'});
    if (had == null && _relays.values.where((c) => c.to == who || (personOf != null && personOf!(c.to) == person)).length >= mostPerKeeper) return _answer(r, HttpStatus.tooManyRequests, {'err': 'You have claimed $mostPerKeeper relays already.'});
    final c = had ?? _Claimed(relay: said.relay, host: host, to: who, since: _now().millisecondsSinceEpoch, day: _day(_now()));
    c.host = host;
    _relays[c.relay] = c;
    _save();
    return _answer(r, had == null ? HttpStatus.created : HttpStatus.ok, {'ok': true, 'relay': c.relay, 'host': c.host});
  }
}

/// A claimed relay and its day so far.
class _Claimed {
  _Claimed({required this.relay, required this.host, required this.to, required this.since, this.day = ''});
  final String relay;
  String to;

  /// The keeper's id before they moved to new keys ([Rewards.moveKeeper]): their relay may say it until they set it again.
  String? was;
  String host, day;

  /// The network it was found on today (an IPv4 /24 or IPv6 /48: [Rewards.netPrefix]), for counting one relay a network.
  String? net;
  final int since;
  int probes = 0, up = 0, bytes = 0, paid = 0, lastPaid = 0;

  /// The established people it carried for today, by a short hash, and how many of their bytes count.
  final Map<String, int> people = {};

  Map<String, Object?> toJson() => {'relay': relay, 'host': host, 'to': to, 'since': since, 'day': day, 'probes': probes, 'up': up, 'bytes': bytes, 'paid': paid, 'last': lastPaid, 'was': ?was, 'net': ?net, 'people': people};
  factory _Claimed.fromJson(Map j) => _Claimed(relay: j['relay'] as String, host: j['host'] as String, to: j['to'] as String, since: (j['since'] as num).toInt(), day: (j['day'] as String?) ?? '')
    ..was = j['was'] is String ? j['was'] as String : null
    ..net = j['net'] is String ? j['net'] as String : null
    ..probes = (j['probes'] as num?)?.toInt() ?? 0
    ..up = (j['up'] as num?)?.toInt() ?? 0
    ..bytes = (j['bytes'] as num?)?.toInt() ?? 0
    ..paid = (j['paid'] as num?)?.toInt() ?? 0
    ..lastPaid = (j['last'] as num?)?.toInt() ?? 0
    ..people.addAll({for (final e in (j['people'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()});
}

/// What any relay says of its keeper at `GET /reward`: see [Rewards]. None where `GHOST_REWARD_TO` isn't an Uplink id
/// or the relay doesn't talk to others.
class RewardCard {
  const RewardCard({required this.relayOf, required this.to, this.sign, this.key});

  /// This relay's name among relays (federation.dart), asked when it is answered (it is known once federation starts).
  final String Function() relayOf;

  /// Its keeper's Uplink id.
  final String to;

  /// Signs [words] for the asker's number with this relay's federation key (federation.dart's signReward), and that
  /// key: where set, `/reward?c=…` is answered signed.
  final List<int>? Function(String c, String to)? sign;
  final List<int> Function()? key;

  /// What a relay signs to show it holds the key its name is made from: the asker's number [c], its name, its keeper.
  static String words(String c, String relay, String to) => 'ghost-reward v2\n$c\n$relay\n$to';

  static final _c = RegExp(r'^[0-9a-f]{32}$');

  /// Whether [j], answered to the number [c], is signed by the key its relay's name is made from (federation.dart:
  /// the first 16 bytes of the key's SHA-256, as hub.dart's nameOf).
  static bool check(Map<String, dynamic> j, String c) {
    try {
      final relay = j['relay'] as String, to = j['to'] as String;
      if (j['c'] != c) return false;
      final key = base64Decode(j['key'] as String), sig = base64Decode(j['sig'] as String);
      if (hexOf(sha256(key).sublist(0, 16)) != relay) return false;
      return P256.verify(key, utf8.encode(words(c, relay, to)), sig);
    } catch (_) {
      return false;
    }
  }

  static RewardCard? from(Map<String, String> env, String Function()? relayOf, {List<int>? Function(String c, String to)? sign, List<int> Function()? key}) {
    final to = (env['GHOST_REWARD_TO'] ?? '').trim().toLowerCase();
    if (relayOf == null || !RegExp(r'^[0-9a-f]{32}$').hasMatch(to)) return null;
    return RewardCard(relayOf: relayOf, to: to, sign: sign, key: key);
  }

  Future<void> handle(HttpRequest r) async {
    String relay;
    try {
      relay = relayOf();
    } catch (_) {
      relay = '';
    }
    r.response
      ..statusCode = relay.isEmpty ? HttpStatus.serviceUnavailable : HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..headers.set('cache-control', 'no-store')
      ..write(jsonEncode({'relay': relay, 'to': to, ...?_signed(r.uri.queryParameters['c'], relay)}));
    await r.response.close();
  }

  /// The signature over the asker's number [c], where it is one and this relay can sign.
  Map<String, Object?>? _signed(String? c, String relay) {
    if (c == null || !_c.hasMatch(c) || relay.isEmpty || sign == null || key == null) return null;
    final sig = sign!(c, to);
    if (sig == null) return null;
    return {'c': c, 'key': base64Encode(key!()), 'sig': base64Encode(sig)};
  }
}
