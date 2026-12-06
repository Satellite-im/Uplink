/// Stardust for running a relay (Matt, 2026-12-03, "community-run relays with rewards", paid in Stardust;
/// relay/lib/rewards.dart): the list of claimed relays and the day's rules from Uplink's relay, which keeps Stardust,
/// and a keeper's claim of their own relay, signed with this account's hub key.
library;

import 'dart:convert';
import 'dart:io' show HttpClient;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../platform_info.dart';
import '../web/http.dart' show pageHttp;
import 'crypto.dart';
import 'hub_carrier.dart' show NetSigner;
import '../site.dart';

typedef RewardsTransport = Future<({int status, Map<String, String> headers, Uint8List body})> Function(String method, Uri url, Map<String, String> headers, List<int> body, {required int most});

/// Where rewards are kept and paid: Uplink's own relay, whichever relay this app uses (Stardust lives there). At
/// [backendHost]; in a browser at [siteHost], the one name the page's policy lets it speak to (tool/deploy-site.mjs).
final Uri rewardsBase = Uri.parse('${kIsWeb ? siteUrl : backendUrl}/rewards');

/// The day's rules, as the relay says them.
@immutable
class RewardRules {
  const RewardRules({this.daily = 20, this.perStep = 1, this.step = 10 << 20, this.most = 200, this.up = 0.9, this.every = 10});
  final int daily, perStep, step, most, every;
  final double up;

  static RewardRules from(Object? j) => j is Map
      ? RewardRules(
          daily: (j['daily'] as num?)?.toInt() ?? 20,
          perStep: (j['perStep'] as num?)?.toInt() ?? 1,
          step: (j['step'] as num?)?.toInt() ?? (10 << 20),
          most: (j['most'] as num?)?.toInt() ?? 200,
          up: (j['up'] as num?)?.toDouble() ?? 0.9,
          every: (j['every'] as num?)?.toInt() ?? 10,
        )
      : const RewardRules();
}

/// One claimed relay's day so far.
@immutable
class RewardedRelay {
  const RewardedRelay({required this.relay, required this.host, this.linked = false, this.probes = 0, this.up = 0, this.bytes = 0, this.paid = 0, this.last = 0});
  final String relay, host;
  final bool linked;
  final int probes, up, bytes, paid, last;

  /// Up for what share of today's looks; null before the first.
  double? get uptime => probes == 0 ? null : up / probes;

  static RewardedRelay? from(Object? j) {
    if (j is! Map || j['relay'] is! String || j['host'] is! String) return null;
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return RewardedRelay(relay: j['relay'] as String, host: j['host'] as String, linked: j['linked'] == true, probes: n('probes'), up: n('up'), bytes: n('bytes'), paid: n('paid'), last: n('last'));
  }
}

/// Why the relay said no: its words.
class RewardsError implements Exception {
  const RewardsError(this.message);
  final String message;
  @override
  String toString() => message;
}

class RelayRewards {
  RelayRewards({Uri? base, RewardsTransport? transport, DateTime Function()? now})
      : base = base ?? rewardsBase,
        _transport = transport ?? (PlatformInfo.isWeb ? pageHttp : _http),
        _now = now ?? DateTime.now;

  final Uri base;
  final RewardsTransport _transport;
  final DateTime Function() _now;
  int _last = 0;

  /// The rules and every claimed relay, most carried today first.
  Future<({RewardRules rules, List<RewardedRelay> relays})> list() async {
    final j = await _call('GET', base, const {}, const []);
    return (rules: RewardRules.from(j['rules']), relays: [for (final r in (j['relays'] as List? ?? const [])) ?RewardedRelay.from(r)]);
  }

  /// Claims the relay whose hub is at [hub] for this account ([signer]'s id), which that relay must name as its keeper.
  Future<({String relay, String host})> claim({required String hub, required NetSigner signer}) async {
    final url = base.replace(path: '${base.path}/claim');
    final bytes = utf8.encode(jsonEncode({'hub': hub.trim()}));
    final time = _last = math.max(_now().millisecondsSinceEpoch, _last + 1);
    final sig = await signer.sign(utf8.encode('ghost-files v1\nPOST\n${url.path}\n$time\n${NetCrypto.hex(NetCrypto.sha256(bytes))}'));
    final j = await _call('POST', url, {'content-type': 'application/json', 'x-ghost-key': base64Encode(signer.publicKey), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(sig)}, bytes);
    return (relay: '${j['relay']}', host: '${j['host']}');
  }

  Future<Map> _call(String method, Uri url, Map<String, String> headers, List<int> body) async {
    final ({int status, Map<String, String> headers, Uint8List body}) r;
    try {
      r = await _transport(method, url, headers, body, most: 256 * 1024).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const RewardsError('Uplink\'s relay couldn\'t be reached. Check your connection and try again.');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.body));
    } catch (_) {}
    // No /rewards there (404), or a relay whose rewards are off, where the address falls through to its plain page (200).
    if (j is! Map) throw RewardsError(r.status == 404 || r.status < 300 ? 'Uplink\'s relay doesn\'t pay for relays yet.' : 'Uplink\'s relay said ${r.status}.');
    if (r.status >= 300) throw RewardsError(j['err'] is String ? j['err'] as String : 'Uplink\'s relay said ${r.status}.');
    return j;
  }

  static Future<({int status, Map<String, String> headers, Uint8List body})> _http(String method, Uri url, Map<String, String> headers, List<int> body, {required int most}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.openUrl(method, url);
      headers.forEach(req.headers.set);
      req.contentLength = body.length;
      if (body.isNotEmpty) req.add(body);
      final res = await req.close();
      final read = BytesBuilder(copy: false);
      await for (final piece in res) {
        read.add(piece);
        if (read.length > most) throw const FormatException('too long');
      }
      return (status: res.statusCode, headers: const <String, String>{}, body: read.takeBytes());
    } finally {
      client.close(force: true);
    }
  }
}
