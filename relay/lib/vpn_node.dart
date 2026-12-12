import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'files.dart';
import 'sha256.dart';
import 'vpn_lease.dart';

/// Runs a program and gives back its output; throws where it fails (the tests give their own).
typedef VpnRun = Future<String> Function(String program, List<String> args);

/// POSTs [body] to [url] with [headers]; the JSON answer, or null where none came (the tests give their own).
typedef VpnPost = Future<Map<String, Object?>?> Function(Uri url, Map<String, String> headers, List<int> body);

/// A VPN node: lets a lease's device through WireGuard, at its speed, until its lease or its wallet's month ends, and
/// tells the authority what each lease carried (vpn_lease.dart says how the halves fit).
///
/// A program of its own (bin/vpn_node.dart, `ghost-vpn.service`), beside `wg0`, that trusts nothing but the
/// authority's key: it reads nothing of the relay's and the relay nothing of its, so it moves to a server of its own as
/// it is. Its HTTP, behind the server's web server at `/vpn-node` (apart from the authority's `/vpn`, so one server can
/// run both):
///
/// - `POST /vpn-node/join`, body a signed lease (`{lease, sig}`, as the authority gave it to the app): the device is let in
///   at the lease's address, and told `{ok, address, dns, server, endpoint, allowed}` for its WireGuard config. The same
///   lease may join again (a device whose peer was lost), never one ended here. No other check is needed: the lease
///   names the device's key, and only that device can use it.
/// - `GET /vpn-node/health`: `{ok, node, peers}`.
///
/// Every [every] ([tick]) it reads `wg show <iface> transfer`, drops a lease past its end or its bytes, and reports
/// the totals (POST `<authority>/report`, signed with its own key). The authority's answer names the leases to drop
/// and what the rest have left. Nothing is logged: no address a device visits is ever seen here, only byte counts.
///
/// The interface, its address, NAT to the server's second address, the blocked mail ports and the `tc` roots are the
/// server's (deploy/vpn-setup.sh): this adds and removes peers and their speed alone.
class VpnNodeService {
  VpnNodeService({
    required this.code,
    required this.key,
    required this.authorityKey,
    required this.authority,
    required this.subnet,
    required this.server,
    required this.endpoint,
    this.iface = 'wg0',
    this.dns = '9.9.9.9, 149.112.112.112',
    this.dataDir,
    VpnRun? run,
    VpnPost? post,
    DateTime Function()? now,
  })  : _run = run ?? _runProgram,
        _post = post ?? _postJson,
        _now = now ?? DateTime.now {
    _read();
  }

  /// This node's code, as the authority lists it.
  final String code;

  /// Its own P-256 private key (32 bytes), which signs its reports.
  final List<int> key;

  /// The authority's public key (33 bytes): the only one whose leases are taken.
  final List<int> authorityKey;

  /// The authority's `/vpn` address (`https://satellite.im/vpn`).
  final Uri authority;

  /// 10.64.[subnet].0/24.
  final int subnet;

  /// This node's WireGuard public key and where it listens (`host:port`), for the device's config.
  final String server, endpoint;
  final String iface, dns;
  final Directory? dataDir;
  final VpnRun _run;
  final VpnPost _post;
  final DateTime Function() _now;

  static const every = Duration(minutes: 1);
  static const most = 4096;
  static const joinsAnHour = 120;

  /// Leases let in, by id: the lease, and what the authority last said it has left.
  final Map<String, VpnLease> _leases = {};
  final Map<String, int> _left = {};

  /// Leases ended here, never let in again (until a day past their end).
  final Map<String, int> _ended = {};
  final Map<String, List<int>> _byAddress = {};

  /// The number (`at`) of the authority's last answer whose `cut` was ended here; 0 before any.
  int _after = 0;

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/vpn_node.json');

  void _read() {
    final f = _file;
    if (f == null || !f.existsSync()) return;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map;
      for (final l in (j['leases'] as List? ?? const [])) {
        final lease = VpnLease.from(l);
        if (lease != null) _leases[lease.id] = lease;
      }
      for (final e in ((j['ended'] as Map?) ?? const {}).entries) {
        if (e.value is int) _ended[e.key as String] = e.value as int;
      }
      if (j['after'] is int) _after = j['after'] as int;
    } catch (e) {
      stderr.writeln('vpn-node: vpn_node.json could not be read ($e)');
    }
  }

  void _write() {
    final f = _file;
    if (f == null) return;
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(jsonEncode({'leases': [for (final l in _leases.values) l.json], 'ended': _ended, 'after': _after}));
    tmp.renameSync(f.path);
  }

  /// The number `tc` knows a lease's address by: its last part and 100 (class ids in hex, priorities as they are).
  static int _slot(String ip) => int.parse(ip.split('.').last) + 100;

  Future<void> _admit(VpnLease l) async {
    final slot = _slot(l.ip), hex = _slot(l.ip).toRadixString(16);
    await _run('wg', ['set', iface, 'peer', l.device, 'allowed-ips', '${l.ip}/32']);
    // Down (to the device: out of wg0) by a class of its own; up (from it: into wg0) policed at the same rate.
    await _run('tc', ['class', 'replace', 'dev', iface, 'parent', '1:', 'classid', '1:$hex', 'htb', 'rate', '${l.mbit}mbit', 'ceil', '${l.mbit}mbit']);
    await _run('tc', ['filter', 'replace', 'dev', iface, 'parent', '1:', 'protocol', 'ip', 'prio', '$slot', 'u32', 'match', 'ip', 'dst', '${l.ip}/32', 'flowid', '1:$hex']);
    await _run('tc', ['filter', 'replace', 'dev', iface, 'parent', 'ffff:', 'protocol', 'ip', 'prio', '$slot', 'u32', 'match', 'ip', 'src', '${l.ip}/32', 'police', 'rate', '${l.mbit}mbit', 'burst', '256k', 'drop', 'flowid', ':1']);
  }

  Future<void> _drop(VpnLease l) async {
    final slot = _slot(l.ip), hex = _slot(l.ip).toRadixString(16);
    // Each step on its own, so one already gone doesn't keep the rest.
    for (final args in [
      ['wg', 'set', iface, 'peer', l.device, 'remove'],
      ['tc', 'filter', 'del', 'dev', iface, 'parent', '1:', 'prio', '$slot'],
      ['tc', 'filter', 'del', 'dev', iface, 'parent', 'ffff:', 'prio', '$slot'],
      ['tc', 'class', 'del', 'dev', iface, 'classid', '1:$hex'],
    ]) {
      try {
        await _run(args.first, args.sublist(1));
      } catch (_) {}
    }
  }

  Future<void> _end(String id) async {
    final l = _leases.remove(id);
    _left.remove(id);
    _ended[id] = l?.until ?? _now().millisecondsSinceEpoch;
    if (l != null) await _drop(l);
  }

  /// Takes a request under `/vpn-node`.
  Future<void> handle(HttpRequest r) async {
    Future<void> answer(int status, Map<String, Object?> body) async {
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..write(jsonEncode(body));
      await r.response.close();
    }

    Future<void> refuse(int status, String code) => answer(status, {'ok': false, 'error': code});
    final what = r.uri.pathSegments.isEmpty ? '' : r.uri.pathSegments.last;
    if (r.method == 'GET' && what == 'health') return answer(HttpStatus.ok, {'ok': true, 'node': code, 'peers': _leases.length});
    if (r.method != 'POST' || what != 'join') {
      try {
        r.listen(null).cancel();
      } catch (_) {}
      return refuse(HttpStatus.notFound, 'not_found');
    }
    final now = _now().millisecondsSinceEpoch;
    final mine = _byAddress.remove(Files.addressOf(r)) ?? [];
    mine.removeWhere((t) => now - t > Duration.millisecondsPerHour);
    _byAddress[Files.addressOf(r)] = mine..add(now);
    while (_byAddress.length > 20000) {
      _byAddress.remove(_byAddress.keys.first);
    }
    if (mine.length > joinsAnHour) return refuse(HttpStatus.tooManyRequests, 'rate_limited');
    final bytes = <int>[];
    try {
      await for (final piece in r.timeout(const Duration(seconds: 15))) {
        bytes.addAll(piece);
        if (bytes.length > most) return refuse(HttpStatus.requestEntityTooLarge, 'too_large');
      }
    } catch (_) {
      return refuse(HttpStatus.badRequest, 'bad_request');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return refuse(HttpStatus.badRequest, 'bad_request');
    }
    final lease = VpnLease.check(j, authorityKey);
    if (lease == null) return refuse(HttpStatus.unauthorized, 'bad_lease');
    if (lease.node != code || !lease.ip.startsWith('10.64.$subnet.')) return refuse(HttpStatus.forbidden, 'other_node');
    if (lease.until <= now || _ended.containsKey(lease.id)) return refuse(HttpStatus.forbidden, 'no_lease');
    if ((_left[lease.id] ?? lease.bytes) <= 0) return refuse(HttpStatus.forbidden, 'out_of_data');
    // Another lease on the same address or device (the authority gave a new one) goes first.
    for (final other in _leases.values.where((o) => o.id != lease.id && (o.ip == lease.ip || o.device == lease.device)).toList()) {
      await _end(other.id);
    }
    try {
      await _admit(lease);
    } catch (e) {
      stderr.writeln('vpn-node: a peer could not be added (${'$e'.split('\n').first})');
      return refuse(HttpStatus.internalServerError, 'node_error');
    }
    _leases[lease.id] = lease;
    _write();
    return answer(HttpStatus.ok, {'ok': true, 'address': '${lease.ip}/32', 'dns': dns, 'server': server, 'endpoint': endpoint, 'allowed': '0.0.0.0/0, ::/0', 'until': lease.until});
  }

  /// What each device has carried, both ways together, from `wg show <iface> transfer`: key -> bytes.
  Future<Map<String, int>> _counts() async {
    final out = await _run('wg', ['show', iface, 'transfer']);
    final counts = <String, int>{};
    for (final line in const LineSplitter().convert(out)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length != 3) continue;
      final rx = int.tryParse(parts[1]), tx = int.tryParse(parts[2]);
      if (rx != null && tx != null) counts[parts[0]] = rx + tx;
    }
    return counts;
  }

  /// Once a minute: counts, drops what has run out here, reports, and drops what the authority says.
  Future<void> tick() async {
    final now = _now().millisecondsSinceEpoch;
    _ended.removeWhere((_, until) => until + Duration.millisecondsPerDay < now);
    final counts = await _counts();
    final totals = <String, int>{};
    for (final l in _leases.values.toList()) {
      final total = counts[l.device] ?? 0;
      totals[l.id] = total;
      if (l.until <= now || total >= (_left[l.id] ?? l.bytes) + _reported(l.id)) await _end(l.id);
    }
    // Peers on the interface that no lease here names (left from before a restart) are taken off.
    for (final device in counts.keys) {
      if (!_leases.values.any((l) => l.device == device)) {
        try {
          await _run('wg', ['set', iface, 'peer', device, 'remove']);
        } catch (_) {}
      }
    }
    // `after`: the number of the authority's last answer taken in here, so it knows which ended leases this node will
    // never let in again and may give their addresses to others (audit of 2026-12-11, M20). Kept across a restart
    // with what was ended.
    final body = utf8.encode(jsonEncode({'node': code, 'leases': totals, if (_after > 0) 'after': _after}));
    final path = '${authority.path}/report';
    final headers = vpnSignedHeaders(key, vpnNodeWords(path, now, hexOf(sha256(body))), now);
    final said = await _post(authority.replace(path: path), headers, body);
    if (said == null || said['ok'] != true) {
      _write();
      return;
    }
    for (final id in (said['cut'] as List? ?? const [])) {
      if (id is String) await _end(id);
    }
    final at = said['at'];
    if (at is int && at > _after) _after = at;
    final left = said['left'];
    if (left is Map) {
      for (final e in left.entries) {
        if (e.value is int && _leases.containsKey(e.key)) {
          _left[e.key as String] = e.value as int;
          _sent[e.key as String] = totals[e.key] ?? 0;
        }
      }
    }
    _write();
  }

  /// What each lease had carried when the authority last said what it has left: the two together are its ceiling here.
  final Map<String, int> _sent = {};
  int _reported(String id) => _left.containsKey(id) ? _sent[id] ?? 0 : 0;

  /// Leases let in now (for the tests).
  Iterable<VpnLease> get leases => _leases.values;

  static Future<String> _runProgram(String program, List<String> args) async {
    final r = await Process.run(program, args);
    if (r.exitCode != 0) throw ProcessException(program, args, '${r.stderr}'.trim(), r.exitCode);
    return '${r.stdout}';
  }

  static Future<Map<String, Object?>?> _postJson(Uri url, Map<String, String> headers, List<int> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(url);
      headers.forEach(req.headers.set);
      req.headers.contentType = ContentType.json;
      req.add(body);
      final res = await req.close().timeout(const Duration(seconds: 30));
      final text = await res.transform(utf8.decoder).join();
      final j = jsonDecode(text);
      return j is Map ? j.cast<String, Object?>() : null;
    } catch (e) {
      stderr.writeln('vpn-node: the report didn\'t reach the authority (${'$e'.split('\n').first})');
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
