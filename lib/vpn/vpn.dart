/// Uplink's VPN (Matt, 2026-12-08: a VPN in the app over WireGuard, its exits the official relays for now and servers
/// of their own later; "Every connection" signed by the person's wallet; 5 GB a month free for each wallet at 20 Mbit/s;
/// an account a week old, one wallet to an account; the person picks the relay; a meter of what is used).
///
/// Three parts, joined only by signed words (relay/lib/vpn_lease.dart says how the server's halves fit):
///
/// - **The authority** (`$backendUrl/vpn`, relay/lib/vpn_authority.dart): lists the nodes, and for a connection checks
///   the wallet's signature and the account and gives a lease signed with its own key. Asked with this account's hub
///   key ([NetSigner]), as stardust is (lib/souls/souls_send.dart), under `ghost-vpn v1`.
/// - **A node** (`<node.api>/join`, relay/lib/vpn_node.dart): takes the lease and lets this device's WireGuard key in.
/// - **The tunnel** (lib/vpn/tunnel.dart): the platform's WireGuard, brought up with the node's answer.
///
/// Turning it on: the nodes (`GET /vpn/nodes`), a challenge (`POST /vpn/challenge`), the wallet's signature over the
/// words the authority will check ([vpnWalletWords]), the lease (`POST /vpn/lease`), the node (`POST /join`), the
/// tunnel. A lease is good for a day: while it is, a dropped tunnel (a network changed, the app started again) is
/// brought back with it. Turning it off ends the lease (`POST /vpn/end`). The wallet signs only the first time: once
/// the authority has it bound to the account, a new lease is asked with the account's key alone. While on, what is used is asked each minute (`POST /vpn/usage`).
///
/// **More data for Stardust** (Matt, 2026-12-08: "allow for more usage to be purchased with stardust"): `POST
/// /vpn/buy` `{gb, id}`, one of the authority's packs at its price a GB, under a name made here for each buying so one
/// asked again (its answer lost) is bought once. Bought data is spent after the free month and carries over.
///
/// **What is kept** (in the device's vault, [VpnVault]): the relay chosen, whether it was left on, and the lease held
/// with the WireGuard key made for it. A new lease has a new key. Never anything about where the tunnel went.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../l10n/words.dart';
import '../me/me.dart' show Me;
import '../net/crypto.dart';
import '../net/hub_carrier.dart' show NetSigner;
import '../net/net.dart' show Net;
import '../net/tunnel/tunnel.dart' show Tunnel;
import '../platform_info.dart';
import '../site.dart';
import '../sms.dart';
import '../stardust/stardust_v2.dart';
import '../wallet/wallet.dart';
import '../wallet/wc/curve25519.dart';
import '../web/http.dart' show pageHttp;
import 'tunnel.dart';

/// The name the tunnel goes by in the system's settings.
const vpnTunnelName = 'Uplink';

/// What a wallet signs for one connection: the authority's [nonce] and everything the lease will be for. The same
/// words as the authority's (relay/lib/vpn_lease.dart `vpnWalletWords`), letter for letter, or the signature fails.
String vpnWalletWords({required String wallet, required String node, required String device, required String hubId, required String nonce}) =>
    'Uplink VPN\n\nConnect this device to the $node relay.\n\nWallet: $wallet\nDevice: $device\nUplink id: $hubId\nNonce: $nonce';

/// What a request to the authority is signed over with the hub key (relay/lib/vpn_lease.dart `vpnAppWords`).
String vpnAppWords(String path, int time, String bodySha) => 'ghost-vpn v1\nPOST\n$path\n$time\n$bodySha';

/// One node as the authority lists it (`GET /vpn/nodes`): a relay's code and city, where its WireGuard listens and
/// with what key, where a lease is handed to it, and whether it is full.
@immutable
class VpnNodeInfo {
  const VpnNodeInfo({required this.code, required this.city, required this.endpoint, required this.server, required this.api, this.full = false, this.lat, this.lon});
  final String code, city, endpoint, server, api;
  final bool full;
  final double? lat, lon;

  static final _code = RegExp(r'^[a-z0-9-]{1,24}$');

  static VpnNodeInfo? of(Object? j) {
    if (j is! Map) return null;
    final code = j['code'], city = j['city'], endpoint = j['endpoint'], server = j['server'], api = j['api'], lat = j['lat'], lon = j['lon'];
    if (code is! String || !_code.hasMatch(code) || city is! String || endpoint is! String || !endpoint.contains(':') || server is! String || !isWireGuardKey(server)) return null;
    if (api is! String || !api.startsWith('https://') && !api.startsWith('http://')) return null;
    return VpnNodeInfo(code: code, city: city, endpoint: endpoint, server: server, api: api, full: j['full'] == true, lat: lat is num ? lat.toDouble() : null, lon: lon is num ? lon.toDouble() : null);
  }
}

/// A wallet's month as the authority counts it: bytes [used] both ways, of [limit] ([free] each month and [extra]
/// bought, which carries over), until [resetsAt]; the live lease, where there is one.
@immutable
class VpnUsage {
  const VpnUsage({required this.used, required this.free, this.extra = 0, required this.limit, required this.resetsAt, this.mbit = 20, this.wallet, this.lease});
  final int used, free, extra, limit, mbit;
  final DateTime resetsAt;
  final String? wallet, lease;

  /// Of what is used, the free month's part and the bought part (spent after the free).
  int get usedFree => math.min(used, free);
  int get usedBought => math.max(0, math.min(used - free, extra));
  int get left => math.max(0, limit - used);
  bool get spent => used >= limit;

  static VpnUsage? of(Object? j) {
    if (j is! Map) return null;
    final used = j['used'], free = j['free'], extra = j['extra'], limit = j['limit'], resets = j['resetsAt'], mbit = j['mbit'], wallet = j['wallet'], lease = j['lease'];
    if (used is! int || free is! int || limit is! int || resets is! int) return null;
    return VpnUsage(
      used: used,
      free: free,
      extra: extra is int ? extra : 0,
      limit: limit,
      resetsAt: DateTime.fromMillisecondsSinceEpoch(resets, isUtc: true),
      mbit: mbit is int ? mbit : 20,
      wallet: wallet is String ? wallet : null,
      lease: lease is String ? lease : null,
    );
  }
}

/// A lease held: as the authority signed it (`{lease, sig}`, handed to the node as it is), what it says, and the
/// WireGuard private key it was made for (base64).
@immutable
class VpnHeld {
  const VpnHeld({required this.signed, required this.id, required this.node, required this.wallet, required this.until, required this.key});
  final Map<String, Object?> signed;
  final String id, node, wallet, key;
  final int until;

  /// Good for another minute at [now]: a lease at its very end isn't worth a node's time.
  bool goodAt(DateTime now) => until - now.millisecondsSinceEpoch > 60 * 1000;

  Map<String, Object?> toJson() => {'signed': signed, 'key': key};

  static VpnHeld? of(Object? signed, String key) {
    if (signed is! Map || signed['sig'] is! String) return null;
    final l = signed['lease'];
    if (l is! Map) return null;
    final id = l['id'], node = l['node'], wallet = l['wallet'], until = l['until'];
    if (id is! String || node is! String || wallet is! String || until is! int) return null;
    return VpnHeld(signed: signed.cast<String, Object?>(), id: id, node: node, wallet: wallet, until: until, key: key);
  }

  static VpnHeld? fromJson(Object? j) => j is Map && j['key'] is String ? of(j['signed'], j['key'] as String) : null;
}

/// Why the VPN isn't on: the authority's or node's code ([words] for the person), or one of the app's own.
class VpnError implements Exception {
  const VpnError(this.code, {this.message, this.reconnect = false});
  final String code;

  /// What was said with it where the app has no words of its own for [code] (a wallet's, a server's).
  final String? message;

  /// The wallet has to be connected again before it can sign.
  final bool reconnect;

  @override
  String toString() => '$code${message == null ? '' : ': $message'}';
}

/// [e] in words for the person, in the language drawn.
String vpnProblemWords(VpnError e) => switch (e.code) {
      'too_new' => 'The VPN opens to accounts a week old. Try again in a few days.'.t,
      'wallet_taken' => 'That wallet is already used for the VPN by another Uplink account.'.t,
      'wallet_other' => 'This account uses a different wallet for the VPN. Connect that one.'.t,
      'out_of_data' => 'You\'ve used this month\'s VPN data.'.t,
      'node_full' => 'That relay\'s VPN is full just now. Pick another.'.t,
      'no_node' => 'That relay has no VPN.'.t,
      'no_account' => 'Make an Uplink account with recovery words first, then turn on the VPN.'.t,
      'bad_wallet_signature' => 'The wallet\'s signature didn\'t check out. Try again.'.t,
      'challenge' => 'That took too long. Try again.'.t,
      'rate_limited' => 'Too many tries at once. Try again in a while.'.t,
      'bad_signature' => 'Uplink\'s signature didn\'t check out. Make sure your clock is right, then try again.'.t,
      'no_lease' => 'The VPN connection ended. Turn it on again to connect.'.t,
      'ended_elsewhere' => 'The VPN connected on another device with this wallet, so it was turned off here.'.t,
      'permission' => 'Allow Uplink to add a VPN to turn it on.'.t,
      'no_wallet' => 'Connect a wallet to turn on the VPN.'.t,
      'no_evm' => 'Connect a wallet with an Ethereum account to turn on the VPN.'.t,
      'no_identity' => 'Sign in first, then turn on the VPN.'.t,
      'not_here' => 'The VPN isn\'t available yet. Try again later.'.t,
      'not_offered' => 'The VPN is coming soon on this device.'.t,
      'buy_no_wallet' => 'Connect the VPN once with your wallet, then buy more data.'.t,
      'pack' => 'Pick one of the sizes on offer.'.t,
      'not_enough' => 'You don\'t have enough stardust.'.t,
      'buy_cap' => 'That\'s more VPN data than a wallet can buy in 30 days.'.t,
      'billing_off' => 'More data can\'t be bought yet.'.t,
      'tunnel' => 'The tunnel couldn\'t be started on this device.'.t,
      'unreachable' => 'Couldn\'t reach the VPN. Check your connection and try again.'.t,
      _ => e.message ?? 'The VPN couldn\'t be turned on. Try again.'.t,
    };

/// Whether [text] is a WireGuard key as `wg` writes one: base64 of 32 bytes.
bool isWireGuardKey(String text) {
  if (text.length != 44 || !text.endsWith('=')) return false;
  try {
    return base64Decode(text).length == 32;
  } catch (_) {
    return false;
  }
}

/// Where the VPN's own few things are kept on this device.
abstract interface class VpnVault {
  Future<String?> read();
  Future<void> write(String value);
}

class _DeviceVault implements VpnVault {
  static const name = 'vpn';
  @override
  Future<String?> read() => Sms.instance.secretRead(name);
  @override
  Future<void> write(String value) => Sms.instance.secretKeep(name, value);
}

/// A vault in memory: a test's.
class MemoryVpnVault implements VpnVault {
  String? kept;
  @override
  Future<String?> read() async => kept;
  @override
  Future<void> write(String value) async => kept = value;
}

/// One request: dart:io's HttpClient, the page's own fetch in a browser, or a test's.
typedef VpnTransport = Future<({int status, Map<String, String> headers, Uint8List body})> Function(String method, Uri url, Map<String, String> headers, List<int> body, {required int most});

/// Where the VPN stands for the person.
enum VpnPhase {
  off,

  /// Asking the system's leave, the authority, or the node.
  connecting,

  /// Waiting for the person to sign in their wallet.
  signing,
  on,
}

class Vpn extends ChangeNotifier {
  Vpn({Uri? authority, VpnTunnel? tunnel, Wallet? wallet, NetSigner? Function()? signer, VpnVault? vault, VpnTransport? transport, DateTime Function()? now, bool? offered, this.usageEvery = const Duration(minutes: 1), void Function(int stardust)? onStardust, void Function()? askStardust, StardustV2? stardust})
      : _stardust = stardust,
        _onStardust = onStardust ?? Me.instance.soulsNow,
        _askStardust = askStardust ?? Me.instance.askSouls,
        authority = authority ?? Uri.parse('$backendUrl/vpn'),
        _tunnel = tunnel,
        _wallet = wallet,
        _signer = signer ?? (() => Net.instance.hub?.signer),
        _vault = vault ?? _DeviceVault(),
        _transport = transport ?? (PlatformInfo.isWeb ? pageHttp : _http),
        _now = now ?? DateTime.now,
        offered = offered ?? VpnTunnel.offeredHere;

  static Vpn instance = Vpn();

  /// The authority's `/vpn`.
  final Uri authority;
  final VpnTunnel? _tunnel;
  final Wallet? _wallet;
  final NetSigner? Function() _signer;
  final VpnVault _vault;
  final VpnTransport _transport;
  final DateTime Function() _now;
  final Duration usageEvery;

  /// Told the account's Stardust after a buying (Me's count).
  final void Function(int stardust) _onStardust;

  /// Stardust on chain, where it is the only ledger: data is bought by a Spend the built-in wallet signs.
  final StardustV2? _stardust;
  StardustV2 get stardust => _stardust ?? StardustV2.instance;

  /// Asks for the account's Stardust afresh, where a buying asked again didn't say it.
  final void Function() _askStardust;

  /// Whether this device has a tunnel in Uplink yet ([VpnTunnel.offeredHere]).
  final bool offered;

  VpnTunnel get tunnel => _tunnel ?? (_channel ??= VpnTunnel.forHere());
  VpnTunnel? _channel;
  Wallet get wallet => _wallet ?? Wallet.instance;

  List<VpnNodeInfo> _nodes = const [];
  String? _chosen;
  VpnUsage? _usage;
  VpnPhase _phase = VpnPhase.off;
  VpnError? _problem;
  VpnHeld? _held;
  bool _want = false, _loaded = false, _nodesAsked = false, _buying = false;
  int _perGb = 0;
  List<int> _packs = const [];
  VpnError? _buyProblem;
  Future<void>? _loading;
  Timer? _poll;
  StreamSubscription<VpnTunnelState>? _heard;
  int _last = 0;

  /// The nodes, in the authority's order; empty before they are asked.
  List<VpnNodeInfo> get nodes => _nodes;
  bool get nodesAsked => _nodesAsked;

  /// The relay the person chose, by code; null for "the first one not full".
  String? get chosen => _chosen;

  /// The node a connection goes to: the one chosen, else the first not full.
  VpnNodeInfo? get node => _nodes.where((n) => n.code == _chosen).firstOrNull ?? _nodes.where((n) => !n.full).firstOrNull;

  VpnUsage? get usage => _usage;
  VpnPhase get phase => _phase;
  VpnError? get problem => _problem;
  bool get on => _phase == VpnPhase.on;

  /// On, or on its way there.
  bool get wanted => _want;

  /// The lease held, while one is.
  VpnHeld? get held => _held;

  /// What a GB costs in Stardust, and the sizes sold in GB, as the authority says; 0 and none where it sells none.
  int get stardustPerGb => _perGb;
  List<int> get packs => _perGb > 0 ? _packs : const [];

  /// A buying under way, and why the last one didn't go through.
  bool get buying => _buying;
  VpnError? get buyProblem => _buyProblem;

  // --- what is kept ---------------------------------------------------------------------------------------------------

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final kept = await _vault.read();
      final j = kept == null || kept.isEmpty ? null : jsonDecode(kept);
      if (j is Map) {
        final c = j['node'];
        _chosen = c is String ? c : null;
        _held = VpnHeld.fromJson(j['lease']);
        _want = j['on'] == true && _held != null;
      }
    } catch (_) {}
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    if (!_loaded) return;
    try {
      await _vault.write(jsonEncode({'node': ?_chosen, 'lease': ?_held?.toJson(), if (_want) 'on': true}));
    } catch (_) {}
  }

  /// Picks the relay the next connection goes to. While on, the connection moves there (a new lease: a lease is
  /// for one node).
  Future<void> choose(String code) async {
    await load();
    if (_chosen == code) return;
    _chosen = code;
    notifyListeners();
    await _save();
    if (_want) {
      await turnOff();
      await turnOn();
    }
  }

  // --- the authority --------------------------------------------------------------------------------------------------

  /// Asks the authority for its nodes.
  Future<void> loadNodes() async {
    try {
      final j = await _ask('GET', authority.replace(pathSegments: [...authority.pathSegments, 'nodes']), null);
      final list = j['nodes'];
      _nodes = [if (list is List) for (final n in list) ?VpnNodeInfo.of(n)];
      final per = j['stardustPerGb'], packs = j['packs'];
      _perGb = per is int && per > 0 ? per : 0;
      _packs = [if (packs is List) for (final p in packs) if (p is int && p > 0) p];
      final free = j['free'];
      if (_usage == null && free is int) _usage = VpnUsage(used: 0, free: free, limit: free, resetsAt: _monthEnd(_now()), mbit: j['mbit'] is int ? j['mbit'] as int : 20);
    } on VpnError catch (e) {
      if (_nodes.isEmpty) _problem = e;
    } finally {
      _nodesAsked = true;
      notifyListeners();
    }
  }

  /// Asks the authority what this account's wallet has used this month.
  Future<void> refreshUsage() async {
    try {
      final j = await _signed('usage', {});
      final u = VpnUsage.of(j['usage']);
      if (u != null) _usage = u;
      notifyListeners();
    } on VpnError catch (_) {}
  }

  /// Buys [gb] more with Stardust: the month's usage after, and the account's Stardust told. Where it can't,
  /// [buyProblem] says why. Where the answer is lost on the way it is asked once more under the same name, which
  /// can't buy twice.
  Future<bool> buy(int gb) async {
    if (_buying) return false;
    _buying = true;
    _buyProblem = null;
    notifyListeners();
    final id = NetCrypto.hex(NetCrypto.randomBytes(16));
    try {
      // Where the chain is the only ledger (Stardust v2): a Spend the built-in wallet signs, at the price shown.
      if (stardust.on) return await _buyOnChain(gb, id);
      Map<String, dynamic> j;
      try {
        j = await _signed('buy', {'gb': gb, 'id': id});
      } on VpnError catch (e) {
        if (e.code == 'chain') return await _buyOnChain(gb, id);
        if (e.code != 'unreachable') rethrow;
        j = await _signed('buy', {'gb': gb, 'id': id});
      }
      final u = VpnUsage.of(j['usage']);
      if (u != null) _usage = u;
      final left = j['stardust'];
      left is int ? _onStardust(left) : _askStardust();
      return true;
    } on VpnError catch (e) {
      _buyProblem = e.code == 'no_wallet' ? VpnError('buy_no_wallet', message: e.message) : e;
      return false;
    } finally {
      _buying = false;
      notifyListeners();
    }
  }

  Future<bool> _buyOnChain(int gb, String id) async {
    try {
      await stardust.buyVpn(gb, gb * _perGb, id);
    } on StardustSpendError catch (e) {
      // Said in Stardust's own words, which the VPN's codes don't cover.
      throw VpnError(switch (e.code) {
        'pack' || 'buy_cap' || 'not_enough' => e.code,
        _ => 'stardust',
      }, message: e.message);
    }
    await refreshUsage();
    return true;
  }

  static DateTime _monthEnd(DateTime t) {
    final u = t.toUtc();
    return DateTime.utc(u.year, u.month + 1);
  }

  Uri _at(String what) => authority.replace(pathSegments: [...authority.pathSegments, what]);

  Future<Map<String, dynamic>> _signed(String what, Map<String, Object?> body) async {
    final by = _signer();
    if (by == null) throw const VpnError('no_identity');
    final url = _at(what);
    final bytes = utf8.encode(jsonEncode(body));
    final time = _last = math.max(_now().millisecondsSinceEpoch, _last + 1);
    final sig = await by.sign(utf8.encode(vpnAppWords(url.path, time, NetCrypto.hex(NetCrypto.sha256(bytes)))));
    return _ask('POST', url, bytes, headers: {'x-ghost-key': base64Encode(by.publicKey), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(sig)});
  }

  Future<Map<String, dynamic>> _ask(String method, Uri url, List<int>? body, {Map<String, String> headers = const {}}) async {
    final ({int status, Map<String, String> headers, Uint8List body}) r;
    try {
      r = await _transport(method, url, {if (body != null) 'content-type': 'application/json; charset=utf-8', ...headers}, body ?? const [], most: 64 * 1024).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const VpnError('unreachable');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.body));
    } catch (_) {
      j = null;
    }
    if (j is! Map || j['ok'] is! bool) throw VpnError(r.status >= 500 ? 'unreachable' : 'not_here');
    if (j['ok'] == true && r.status == 200) return j.cast<String, dynamic>();
    final code = j['error'], message = j['message'];
    throw VpnError(code is String && code.isNotEmpty ? code : 'refused', message: message is String && message.trim().isNotEmpty ? message.trim() : null);
  }

  // --- on and off -----------------------------------------------------------------------------------------------------

  void _set(VpnPhase p, {VpnError? problem}) {
    _phase = p;
    _problem = problem;
    notifyListeners();
  }

  /// Turns the VPN on: with the lease held where it is still good for the relay chosen, else a new one the wallet
  /// signs for. Where it can't, [problem] says why and it stays off.
  Future<void> turnOn() async {
    await load();
    if (_phase == VpnPhase.connecting || _phase == VpnPhase.signing) return;
    if (!offered) return _set(VpnPhase.off, problem: const VpnError('not_offered'));
    _want = true;
    _set(VpnPhase.connecting);
    try {
      bool allowed;
      try {
        allowed = await tunnel.prepare();
      } on PlatformException catch (e) {
        // A Mac or phone build made without the VPN's signing carries no tunnel (VpnChannel.swift).
        throw VpnError(e.code == 'not_offered' ? 'not_offered' : 'tunnel');
      } catch (_) {
        throw const VpnError('tunnel');
      }
      if (!allowed) throw const VpnError('permission');
      if (_nodes.isEmpty) await loadNodes();
      final node = this.node;
      if (node == null) throw _problem ?? const VpnError('no_node');
      var held = _held;
      if (held == null || held.node != node.code || !held.goodAt(_now())) {
        held = await _newLease(node);
      }
      await _join(held, node);
    } on VpnError catch (e) {
      _want = false;
      if (e.code == 'no_lease') _held = null;
      _set(VpnPhase.off, problem: e.code == 'cancelled' ? null : e);
      await _save();
    }
  }

  /// The authority's lease for [node], signed for by the wallet.
  Future<VpnHeld> _newLease(VpnNodeInfo node) async {
    final w = wallet;
    await w.load();
    // A connected wallet, or the built-in one made from the account (lib/wallet: Matt, 2026-12-08, "generate a wallet
    // from our account").
    if (!w.ready) throw const VpnError('no_wallet');
    final chain = w.chains.where((c) => !c.isSolana).firstOrNull;
    final address = chain == null ? null : w.addressOn(chain)?.toLowerCase();
    if (address == null) throw const VpnError('no_evm');
    final challenge = await _signed('challenge', {});
    final nonce = challenge['nonce'], said = challenge['id'];
    if (nonce is! String) throw const VpnError('not_here');
    final hubId = said is String && said.isNotEmpty ? said : _signer()!.id;
    // A key of its own for each lease: nothing ties one connection's key to the next.
    final private = NetCrypto.randomBytes(32);
    final device = base64Encode(X25519.publicKey(private));
    // The wallet signs once (Matt, 2026-12-08: "update the VPN to not need to be signed for every connection"): once
    // the authority has it bound to this account, a lease is asked for with the account's key alone. Where it says
    // the wallet must sign after all (bound to another, or forgotten), it is asked then, with a new challenge.
    Map<String, dynamic>? j;
    final bound = _usage == null || _usage!.wallet?.toLowerCase() == address;
    if (bound) {
      try {
        j = await _signed('lease', {'nonce': nonce, 'node': node.code, 'device': device, 'wallet': address});
      } on VpnError catch (e) {
        // A relay from before signing once answers bad_request: signed, as it was.
        if (e.code != 'wallet_sign' && e.code != 'bad_request') rethrow;
      }
    }
    if (j == null) {
      var n = nonce;
      if (bound) {
        final again = (await _signed('challenge', {}))['nonce'];
        if (again is! String) throw const VpnError('not_here');
        n = again;
      }
      _set(VpnPhase.signing);
      WalletSignature sig;
      try {
        sig = await w.signMessage(vpnWalletWords(wallet: address, node: node.code, device: device, hubId: hubId, nonce: n));
      } on WalletError catch (e) {
        throw VpnError('wallet', message: e.message, reconnect: e.reconnect);
      }
      if (!_want) throw const VpnError('cancelled');
      _set(VpnPhase.connecting);
      j = await _signed('lease', {'nonce': n, 'node': node.code, 'device': device, 'wallet': address, 'walletSig': sig.signature});
    }
    final u = VpnUsage.of(j['usage']);
    if (u != null) _usage = u;
    final held = VpnHeld.of(j['lease'], base64Encode(private));
    if (held == null) throw const VpnError('not_here');
    _held = held;
    await _save();
    return held;
  }

  /// Hands [held] to [node] and brings the tunnel up with its answer.
  Future<void> _join(VpnHeld held, VpnNodeInfo node) async {
    final api = Uri.parse(node.api);
    final j = await _ask('POST', api.replace(pathSegments: [...api.pathSegments.where((s) => s.isNotEmpty), 'join']), utf8.encode(jsonEncode(held.signed)));
    final address = j['address'], dns = j['dns'], server = j['server'], endpoint = j['endpoint'], allowed = j['allowed'];
    if (address is! String) throw const VpnError('not_here');
    final config = wgQuickConfig(
      privateKey: held.key,
      address: address,
      dns: dns is String ? dns : '',
      server: server is String && isWireGuardKey(server) ? server : node.server,
      endpoint: endpoint is String && endpoint.contains(':') ? endpoint : node.endpoint,
      allowed: allowed is String && allowed.isNotEmpty ? allowed : '0.0.0.0/0, ::/0',
    );
    _listen();
    try {
      await tunnel.up(config, name: vpnTunnelName);
    } catch (_) {
      throw const VpnError('tunnel');
    }
    if (!_want) return;
    _set(VpnPhase.on);
    await _save();
    _poll?.cancel();
    _poll = Timer.periodic(usageEvery, (_) => unawaited(pollUsage()));
  }

  /// Turns the VPN off and ends its lease, so the next connection asks for a new one.
  Future<void> turnOff({VpnError? problem}) async {
    await load();
    // Turned off while the wallet is asked: it is waited for no longer.
    if (_phase == VpnPhase.signing) wallet.stopWaiting();
    _want = false;
    _poll?.cancel();
    _poll = null;
    final held = _held;
    _held = null;
    _set(VpnPhase.off, problem: problem);
    await _save();
    try {
      await tunnel.down();
    } catch (_) {}
    if (held != null && problem?.code != 'ended_elsewhere') {
      try {
        final j = await _signed('end', {'lease': held.id});
        final u = VpnUsage.of(j['usage']);
        if (u != null) {
          _usage = u;
          notifyListeners();
        }
      } on VpnError catch (_) {}
    }
  }

  /// As the app starts: where the VPN was left on and its lease is still good, the tunnel is brought back with it
  /// (or found still up); the wallet isn't asked.
  Future<void> resume() async {
    await load();
    if (!_want || !offered) return;
    VpnTunnelState now;
    try {
      now = await tunnel.state();
    } catch (_) {
      now = VpnTunnelState.off;
    }
    if (now == VpnTunnelState.on && (_held?.goodAt(_now()) ?? false)) {
      _listen();
      _set(VpnPhase.on);
      _poll?.cancel();
      _poll = Timer.periodic(usageEvery, (_) => unawaited(pollUsage()));
      return;
    }
    await _again();
  }

  /// The tunnel dropped while wanted: back up with the lease held, where it is still good.
  Future<void> _again() async {
    final held = _held;
    if (held == null || !held.goodAt(_now())) {
      _want = false;
      _held = null;
      _set(VpnPhase.off, problem: const VpnError('no_lease'));
      await _save();
      return;
    }
    _set(VpnPhase.connecting);
    try {
      if (_nodes.isEmpty) await loadNodes();
      final node = _nodes.where((n) => n.code == held.node).firstOrNull;
      if (node == null) throw const VpnError('no_node');
      await _join(held, node);
    } on VpnError catch (e) {
      _want = false;
      if (e.code == 'no_lease') _held = null;
      _set(VpnPhase.off, problem: e);
      await _save();
    }
  }

  void _listen() {
    _heard ??= tunnel.states.listen((s) {
      if (_phase != VpnPhase.on || !_want) return;
      if (s == VpnTunnelState.off || s == VpnTunnelState.error) unawaited(_again());
    });
  }

  /// Asks what is used, while on: spent, the tunnel comes down; the wallet's connection moved to another device
  /// (the authority ends one when another is made), this one ends.
  Future<void> pollUsage() async {
    if (_phase != VpnPhase.on) return;
    try {
      final j = await _signed('usage', {});
      final u = VpnUsage.of(j['usage']);
      if (u == null) return;
      _usage = u;
      notifyListeners();
      final held = _held;
      if (u.spent) {
        await turnOff(problem: const VpnError('out_of_data'));
      } else if (held != null && u.lease != held.id) {
        await turnOff(problem: const VpnError('ended_elsewhere'));
      }
    } on VpnError catch (_) {}
  }

  /// A test's: back to nothing.
  @visibleForTesting
  Future<void> resetForTest() async {
    _poll?.cancel();
    await _heard?.cancel();
    _heard = null;
    _nodes = const [];
    _usage = null;
    _held = null;
    _chosen = null;
    _want = false;
    _phase = VpnPhase.off;
    _problem = null;
  }

  @override
  void dispose() {
    _poll?.cancel();
    unawaited(_heard?.cancel());
    super.dispose();
  }

  /// The app's own way to the authority and nodes: 15 s to connect, the answer read no further than [most].
  static Future<({int status, Map<String, String> headers, Uint8List body})> _http(String method, Uri url, Map<String, String> headers, List<int> body, {required int most}) async {
    // Never through the VPN itself: what asks for a lease, or moves to another node, must reach them while the one in
    // use has stopped answering.
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..connectionFactory = (uri, _, _) => Tunnel.instance.connect(uri, vpn: false);
    try {
      final req = await client.openUrl(method, url);
      headers.forEach(req.headers.set);
      if (method != 'GET') {
        req.contentLength = body.length;
        req.add(body);
      }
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
