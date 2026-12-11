// ignore_for_file: avoid_print
/// What every live test shares (test/live/): the switch that lets them run, waiting on a condition, connecting a new
/// identity to one of Uplink's real relays, the relays' HTTP side, and Monad's testnet read straight from its RPC.
///
/// The live tests reach the real relays and the real testnet, so they run only when asked:
///
///     UPLINK_LIVE=1 flutter test test/live/
///
/// UPLINK_LIVE_RELAYS=sea,ewr,fra narrows the relays a test that walks them all uses (all twenty by default).
///
/// Rules every live test keeps (Matt's network, real people on it):
/// - only new identities made by the test; never a real account's key, never anything under ~/.config;
/// - nothing put where real people see it: no Alpha Testers, no Break Uplink, no Notion tickets, no texts sent;
/// - every circle, room and Files space it makes is cleared before it ends;
/// - on the chain, reads only, except where a test says what it writes and checks the payer can afford it;
/// - never tool/stardust_check.dart, never a deploy.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';

/// Whether this run may reach the real relays and the testnet.
final bool live = Platform.environment['UPLINK_LIVE'] == '1';

/// For `skip:` on every live test: false when live, else the reason it is skipped.
Object get unlessLive => live ? false : 'live: set UPLINK_LIVE=1';

/// The relays a test that walks them all uses: UPLINK_LIVE_RELAYS's codes where set, else all of them.
List<OfficialRelay> get liveRelays {
  final only = (Platform.environment['UPLINK_LIVE_RELAYS'] ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
  return only.isEmpty ? officialRelays : officialRelays.where((r) => only.contains(r.code)).toList();
}

/// The main relay (uplink-main, deepspaceshipping.co), where rooms, usernames and Stardust live.
OfficialRelay get box => officialRelayByCode(homeCode)!;

/// A relay by its code ('ewr').
OfficialRelay relay(String code) => officialRelayByCode(code)!;

/// Lets the test reach the network: flutter_test answers every HttpClient with 400 unless this is undone. Call first.
void openNetwork() => HttpOverrides.global = null;

/// Waits for [done], failing with [why] where it has not come in [within].
Future<void> until(bool Function() done, String Function() why, {Duration within = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(within);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('not in ${within.inSeconds} s: ${why()}');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// How long [body] took, printed under [what], and its answer.
Future<T> timed<T>(String what, Future<T> Function() body) async {
  final t0 = DateTime.now();
  final r = await body();
  print('$what: ${DateTime.now().difference(t0).inMilliseconds} ms');
  return r;
}

/// One new identity connected to a real relay: its keys and its hub connection, stopped when the test ends.
class LiveInstall {
  LiveInstall._(this.relay, this.keys, this.hub);
  final OfficialRelay relay;
  final NetKeys keys;
  final HubCarrier hub;
  String get id => keys.id;
  KeysSigner get signer => KeysSigner(keys);

  /// A new install on [on] (another connection of [keys]'s identity where given), up before it returns. Which device
  /// of an account a connection is comes from HubCarrier.device, one name for the whole process.
  static Future<LiveInstall> up(OfficialRelay on, {NetKeys? keys, Duration within = const Duration(seconds: 20)}) async {
    final k = keys ?? NetKeys.generate();
    final hub = HubCarrier(url: on.hub, signer: KeysSigner(k));
    final me = LiveInstall._(on, k, hub);
    addTearDown(me.stop);
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up, () => '${on.code}: ${hub.problem ?? hub.state.value.name}', within: within);
    return me;
  }

  bool _stopped = false;
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    await hub.stop();
  }
}

/// GET `https://<relay>/<path>`, its status and body (JSON decoded where it is JSON).
Future<({int status, Object? body, String text})> relayGet(OfficialRelay r, String path, {Map<String, String>? query}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final uri = Uri.https(r.host, path, query);
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    Object? body;
    try {
      body = jsonDecode(text);
    } catch (_) {}
    return (status: res.statusCode, body: body, text: text);
  } finally {
    client.close(force: true);
  }
}

/// Monad's testnet, read straight from its public RPC (not through a relay), for checking what the app and relays say.
class Testnet {
  static const chainId = 10143;
  static const rpcUrl = 'https://testnet-rpc.monad.xyz';

  /// The deployment record: contracts/stardust/deployments/monad-testnet.json.
  static Map<String, Object?> get deployments => jsonDecode(File('contracts/stardust/deployments/monad-testnet.json').readAsStringSync()) as Map<String, Object?>;

  static int _id = 1;

  /// One JSON-RPC call; its result, or a failure with the RPC's error.
  static Future<Object?> call(String method, List<Object?> params) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(Uri.parse(rpcUrl));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'jsonrpc': '2.0', 'id': _id++, 'method': method, 'params': params}));
      final res = await req.close().timeout(const Duration(seconds: 20));
      final m = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, Object?>;
      if (m['error'] != null) fail('$method: ${m['error']}');
      return m['result'];
    } finally {
      client.close(force: true);
    }
  }

  /// eth_call to [to] with [data] (0x…) at the latest block.
  static Future<String> ethCall(String to, String data) async => (await call('eth_call', [
        {'to': to, 'data': data},
        'latest',
      ]))! as String;

  static Future<BigInt> balance(String address) async => BigInt.parse((await call('eth_getBalance', [address, 'latest']))! as String);
  static Future<int> blockNumber() async => int.parse(((await call('eth_blockNumber', []))! as String).substring(2), radix: 16);
}

/// A word of hex as a number.
BigInt hexNumber(String hex) => hex == '0x' ? BigInt.zero : BigInt.parse(hex.startsWith('0x') ? hex.substring(2) : hex, radix: 16);
