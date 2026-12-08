import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'p256.dart';
import 'sha256.dart';

/// What the VPN's two halves say to each other and to the app (Matt, 2026-12-08: "let's set that up with small
/// reasonable limits on each relay and allow users to pick which relay they use, in the future we'll separate the VPNs
/// from the relays so make sure it's safe, in app show a meter with the usage and plan for us to be able to bill users
/// at some point for additional usage").
///
/// - **The authority** (vpn_authority.dart, on uplink-main) decides who may use the VPN, keeps each wallet's month and
///   hands out [VpnLease]s, each signed with its own key: never the hub's, so it can move without the hub.
/// - **A node** (vpn_node.dart, beside WireGuard on a server) trusts that key alone. It lets a lease's device in for as
///   long as the lease says, and tells the authority what each lease carried, signed with its own key.
///
/// Neither reads anything of the other's or of the relay's: they meet only in signed messages over HTTPS, so a node
/// moves to its own server by being started there and named in the authority's list ([VpnNode]).
class VpnLease {
  const VpnLease({required this.id, required this.wallet, required this.device, required this.node, required this.ip, required this.bytes, required this.mbit, required this.until});

  /// 32 hex digits, made by the authority.
  final String id;

  /// The wallet that signed for it (0x and 40 lower-case hex digits).
  final String wallet;

  /// The device's WireGuard public key (base64 of 32 bytes).
  final String device;

  /// The node's code (`ewr`, ...).
  final String node;

  /// The device's address inside the tunnel (`10.64.3.17`).
  final String ip;

  /// The most it may carry, both ways together: what was left of its wallet's month as it was given.
  final int bytes;

  /// Its speed each way, in megabits a second.
  final int mbit;

  /// When it ends (ms since 1970, UTC).
  final int until;

  Map<String, Object?> get json => {'v': 1, 'id': id, 'wallet': wallet, 'device': device, 'node': node, 'ip': ip, 'bytes': bytes, 'mbit': mbit, 'until': until};

  /// The bytes signed: the JSON as written, keys in this order.
  List<int> get signedBytes => utf8.encode('ghost-vpn lease v1\n${jsonEncode(json)}');

  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');
  static final _wallet = RegExp(r'^0x[0-9a-f]{40}$');
  static final _code = RegExp(r'^[a-z0-9-]{1,24}$');

  /// A lease read from [j]; null where any part is missing or out of shape.
  static VpnLease? from(Object? j) {
    if (j is! Map || j['v'] != 1) return null;
    final id = j['id'], wallet = j['wallet'], device = j['device'], node = j['node'], ip = j['ip'], bytes = j['bytes'], mbit = j['mbit'], until = j['until'];
    if (id is! String || !_hex32.hasMatch(id)) return null;
    if (wallet is! String || !_wallet.hasMatch(wallet)) return null;
    if (device is! String || !isWireGuardKey(device)) return null;
    if (node is! String || !_code.hasMatch(node)) return null;
    if (ip is! String || InternetAddress.tryParse(ip)?.type != InternetAddressType.IPv4) return null;
    if (bytes is! int || bytes < 0 || mbit is! int || mbit < 1 || mbit > 10000 || until is! int || until < 0) return null;
    return VpnLease(id: id, wallet: wallet, device: device, node: node, ip: ip, bytes: bytes, mbit: mbit, until: until);
  }

  /// Whether [text] is a WireGuard key as `wg` writes one: base64 of 32 bytes.
  static bool isWireGuardKey(String text) {
    if (text.length != 44 || !text.endsWith('=')) return false;
    try {
      return base64Decode(text).length == 32;
    } catch (_) {
      return false;
    }
  }

  /// A lease as handed over: `{lease, sig}`, the signature base64 of r then s.
  Map<String, Object?> signedBy(List<int> scalar) => {'lease': json, 'sig': base64Encode(vpnSign(scalar, signedBytes))};

  /// The lease in [j] (`{lease, sig}`) where [authority]'s key signed it; null otherwise.
  static VpnLease? check(Object? j, List<int> authority) {
    if (j is! Map) return null;
    final lease = from(j['lease']);
    final sig = j['sig'];
    if (lease == null || sig is! String) return null;
    try {
      return P256.verify(authority, lease.signedBytes, base64Decode(sig)) ? lease : null;
    } catch (_) {
      return null;
    }
  }
}

/// A node as the authority lists it, and as the app is told of it (`GET /vpn/nodes`).
class VpnNode {
  const VpnNode({required this.code, required this.city, required this.endpoint, required this.server, required this.key, required this.api, required this.subnet, this.lat, this.lon});

  final String code, city;

  /// Where WireGuard listens: `host:port`.
  final String endpoint;

  /// The node's WireGuard public key (base64).
  final String server;

  /// The node's own P-256 key (33 bytes), which signs its reports.
  final List<int> key;

  /// The node's HTTPS address, where a lease is handed over (`https://ewr.deepspaceshipping.co/vpn-node`).
  final String api;

  /// Its block of tunnel addresses: 10.64.[subnet].0/24, 1 to 250.
  final int subnet;

  final double? lat, lon;

  /// The app's view of it: no key it doesn't need.
  Map<String, Object?> get said => {'code': code, 'city': city, 'endpoint': endpoint, 'server': server, 'api': api, 'lat': ?lat, 'lon': ?lon};

  static final _code = RegExp(r'^[a-z0-9-]{1,24}$');

  static VpnNode? from(Object? j) {
    if (j is! Map) return null;
    final code = j['code'], city = j['city'], endpoint = j['endpoint'], server = j['server'], key = j['key'], api = j['api'], subnet = j['subnet'];
    if (code is! String || !_code.hasMatch(code) || city is! String || endpoint is! String || !endpoint.contains(':')) return null;
    if (server is! String || !VpnLease.isWireGuardKey(server) || key is! String || api is! String || !api.startsWith('https://')) return null;
    if (subnet is! int || subnet < 1 || subnet > 250) return null;
    List<int> k;
    try {
      k = base64Decode(key);
    } catch (_) {
      return null;
    }
    if (!P256.isKey(k)) return null;
    final lat = j['lat'], lon = j['lon'];
    return VpnNode(code: code, city: city, endpoint: endpoint, server: server, key: k, api: api, subnet: subnet, lat: lat is num ? lat.toDouble() : null, lon: lon is num ? lon.toDouble() : null);
  }
}

/// The words a node's report is signed over (the hub key's pattern, souls_send.dart, under its own name).
String vpnNodeWords(String path, int time, String bodySha) => 'ghost-vpn-node v1\nPOST\n$path\n$time\n$bodySha';

/// The words an app's request to the authority is signed over with its hub key.
String vpnAppWords(String path, int time, String bodySha) => 'ghost-vpn v1\nPOST\n$path\n$time\n$bodySha';

/// What a wallet signs (personal_sign) for one connection: the authority's [nonce] (made for this asking alone) and
/// everything the lease will be for, in words a wallet shows.
String vpnWalletWords({required String wallet, required String node, required String device, required String hubId, required String nonce}) =>
    'Uplink VPN\n\nConnect this device to the $node relay.\n\nWallet: $wallet\nDevice: $device\nUplink id: $hubId\nNonce: $nonce';

final _random = Random.secure();

/// A P-256 signature with a secret number from the system's randomness, mixed with the key and message.
List<int> vpnSign(List<int> scalar, List<int> message) {
  final nonce = sha256([...scalar, ...List.generate(32, (_) => _random.nextInt(256)), ...sha256(message)]);
  return P256.sign(scalar, message, nonce);
}

/// 32 random hex digits.
String vpnRandomId() => hexOf(List.generate(16, (_) => _random.nextInt(256)));

/// A request's signature headers for [words], for a node (and the tests).
Map<String, String> vpnSignedHeaders(List<int> scalar, String words, int time) =>
    {'x-ghost-key': base64Encode(P256.publicOf(scalar)), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(vpnSign(scalar, utf8.encode(words)))};

/// The month a time is counted in (UTC): `2026-12`.
String vpnMonthOf(DateTime t) {
  final u = t.toUtc();
  return '${u.year}-${u.month.toString().padLeft(2, '0')}';
}

/// When the month [t] is in ends (UTC).
DateTime vpnMonthEnd(DateTime t) {
  final u = t.toUtc();
  return DateTime.utc(u.year, u.month + 1);
}
