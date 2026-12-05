/// The app's usage events, passed on to PostHog (Matt, 2026-12-04: "Close the three leaks"), so PostHog sees the
/// relay's address and not the device's. Before this each device sent its events to PostHog itself, under its
/// username, and PostHog saw the device's network address with every batch.
///
/// `POST /usage`: a batch as PostHog's `/batch/` takes it (`{"api_key": "phc_…", "batch": [...]}`), at most a
/// megabyte, sent on to [host]'s `/batch/` as it came; PostHog's status and answer come back. Nothing else of the
/// request goes on (pass_on.dart). The app's page in a browser may send it from its own address (relay.dart,
/// GHOST_APP_ORIGIN).
///
/// `GHOST_USAGE=off` passes none on (an app then keeps its events and sends none); `GHOST_USAGE_HOST` is PostHog's
/// address (its US cloud unless set); `GHOST_USAGE_KEYS`, project keys with commas between, passes on only those
/// projects' events (any `phc_` key unless set).
library;

import 'dart:convert';
import 'dart:io';

import 'hub.dart';
import 'pass_on.dart';

class UsagePass {
  UsagePass({this.host = defaultHost, this.keys = const {}, PassSend? send, DateTime Function()? now})
      : _on = PassOn(what: 'usage', mostIn: 1 << 20, mostOut: 64 * 1024, mostAMinute: 120, mostAtOnce: 32, send: send, now: now);

  /// PostHog's US cloud, where Uplink's project is.
  static const defaultHost = 'https://us.i.posthog.com';

  /// Where PostHog is: a batch goes to its `/batch/`.
  final String host;

  /// The project keys passed on; any where empty.
  final Set<String> keys;

  final PassOn _on;

  /// From the relay's environment: null where `GHOST_USAGE=off`, or `GHOST_USAGE_HOST` isn't an https address.
  static UsagePass? fromEnvironment(Map<String, String> env) {
    if ((env['GHOST_USAGE'] ?? '').trim().toLowerCase() == 'off') return null;
    final host = (env['GHOST_USAGE_HOST'] ?? '').trim();
    final at = host.isEmpty ? defaultHost : host.replaceFirst(RegExp(r'/+$'), '');
    final u = Uri.tryParse(at);
    if (u == null || u.scheme != 'https' || u.host.isEmpty) return null;
    return UsagePass(host: at, keys: {for (final k in (env['GHOST_USAGE_KEYS'] ?? '').split(',')) if (k.trim().isNotEmpty) k.trim()});
  }

  /// Serves [request], whose path is `/usage`.
  Future<void> handle(HttpRequest request) async {
    if (request.method != 'POST') return _on.refuse(request, HttpStatus.methodNotAllowed);
    if (!_on.mayAsk(Hub.clientOf(request.connectionInfo?.remoteAddress, request.headers.value('x-forwarded-for')))) return _on.refuse(request, HttpStatus.tooManyRequests);
    final body = await _on.bodyOf(request);
    if (body == null) return _on.refuse(request, HttpStatus.requestEntityTooLarge);
    if (!batchOk(body)) return _on.refuse(request, HttpStatus.badRequest);
    return _on.pass(request, Uri.parse('$host/batch/'), body);
  }

  /// Whether [body] is a batch of events for a project passed on: JSON, an object with a `phc_` key ([keys]'s, where
  /// they are named) and a list of events.
  bool batchOk(List<int> body) {
    Object? j;
    try {
      j = jsonDecode(utf8.decode(body));
    } catch (_) {
      return false;
    }
    if (j is! Map || j['batch'] is! List) return false;
    final key = j['api_key'];
    if (key is! String || !RegExp(r'^phc_[A-Za-z0-9]{20,100}$').hasMatch(key)) return false;
    return keys.isEmpty || keys.contains(key);
  }
}
