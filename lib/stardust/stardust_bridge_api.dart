/// The relay's side of moving Stardust to the chain and back (relay/lib/stardust_bridge.dart; Matt, 2026-12-08: "merge
/// the deposit withdraw flow work as well"): linking the built-in wallet, asking for a voucher to withdraw with, and a
/// code to deposit with. The chain's side, claiming the voucher and sending tokens with the code, is the built-in
/// wallet's (lib/wallet/own_wallet.dart, [OwnWallet.quoteCall]); lib/ui/wallet/stardust_move.dart joins the two.
///
/// Each route is a POST of a small JSON body, signed by the account's hub key under `ghost-stardust v1`, as the souls
/// routes are (lib/souls/souls_send.dart), at the relay where the account's Stardust is kept ([sharedHubFor]).
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../l10n/words.dart';
import '../net/crypto.dart';
import '../net/hub_carrier.dart' show NetSigner;
import '../net/net.dart';
import '../platform_info.dart';
import '../net/official_relays.dart' show sharedHubFor;
import '../souls/souls_send.dart' show SoulsTransport, SoulsApi;
import '../web/http.dart' show pageHttp;
import 'stardust_chain.dart';
import 'stardust_voucher.dart';

/// Why the relay didn't do what was asked, in words for the person; [code] is the relay's own name for it.
class StardustMoveError implements Exception {
  const StardustMoveError(this.code, this.message);
  final String code;
  final String message;

  static StardustMoveError of(String code) => StardustMoveError(code, wordsFor(code));

  /// The words for each refusal, as the relay names them (relay/lib/stardust_bridge.dart, `words`).
  static String wordsFor(String code) => switch (code) {
    'off' => 'Stardust can\'t be moved to a wallet on this relay yet.'.t,
    'amount' => 'Withdraw a whole number of Stardust, within the limits.'.t,
    'no_wallet' => 'Link your Uplink wallet first.'.t,
    'wallet_new' => 'Your wallet was linked recently. Stardust can be withdrawn to it a week after it was linked.'.t,
    'young' => 'Your account is too new to withdraw Stardust yet.'.t,
    'no_phone' => 'Verify your phone number to withdraw Stardust.'.t,
    'phone_new' => 'Your phone number was verified recently. Withdrawing opens a month after.'.t,
    'moved' => 'Your account moved to new keys recently. Withdrawing opens again three days after.'.t,
    'blocked' => 'Stardust can\'t be sent to that wallet.'.t,
    'day_limit' => 'That\'s all you can withdraw today.'.t,
    'month_limit' => 'That\'s all you can withdraw this month.'.t,
    'all_today' => 'Withdrawals are full for today. Try again tomorrow.'.t,
    'not_free' => 'Not enough of your Stardust can be withdrawn. Gifts stay in the app, and earnings wait 30 days.'.t,
    'paused' => 'Withdrawals are paused while something is checked. Your Stardust is safe; try again later.'.t,
    'no_name' => 'Claim a username first.'.t,
    'too_many_codes' => 'You have several deposits waiting already. Try again in an hour.'.t,
    'bad_wallet' => 'Your wallet\'s signature didn\'t check out.'.t,
    'rate_limited' => 'Too many at once. Try again in a while.'.t,
    'bad_signature' => 'The app\'s signature didn\'t check out. Make sure your clock is right, then try again.'.t,
    'no_identity' => 'Sign in to move Stardust.'.t,
    'unreachable' => 'The relay can\'t be reached right now.'.t,
    'bad_voucher' => 'The relay\'s answer wasn\'t a voucher for your wallet. Nothing was withdrawn.'.t,
    _ => 'The relay didn\'t do it.'.t,
  };

  @override
  String toString() => message;
}

/// What the relay says of this account: the wallet linked, the Stardust that may leave, and the vouchers made.
class StardustStanding {
  const StardustStanding({required this.wallet, required this.free, required this.vouchers});

  /// The linked wallet's address, lower case; null where none is.
  final String? wallet;

  /// Whole Stardust that may be withdrawn now: not gifts, not earnings younger than 30 days.
  final int free;

  /// Newest first.
  final List<({StardustVoucher voucher, int n, String state})> vouchers;

  /// The vouchers still to be claimed, before their deadline at [now].
  List<({StardustVoucher voucher, int n, String state})> open(DateTime now) => [
    for (final v in vouchers)
      if (v.state == 'open' && !v.voucher.expiredAt(now)) v,
  ];
}

/// Where the relay at [hubUrl] takes `/stardust/<what>`: its hub's address over http(s), without the `/hub`.
Uri stardustUrlFor(String hubUrl, [String? what]) {
  final u = Uri.parse(hubUrl.trim());
  final segments = [...u.pathSegments.where((s) => s.isNotEmpty)];
  if (segments.isNotEmpty && segments.last == 'hub') segments.removeLast();
  return u.replace(scheme: u.scheme == 'ws' ? 'http' : (u.scheme == 'wss' ? 'https' : u.scheme), pathSegments: [...segments, 'stardust', ?what], query: null, fragment: null);
}

/// The words a wallet signs to be linked to the Uplink id [id] at [at] (ms): the relay's `linkWords`.
String stardustLinkWords(String address, String id, int at) => 'Uplink Stardust: link ${address.toLowerCase()} to $id at $at';

class StardustBridgeApi {
  StardustBridgeApi({required this.hubUrl, required this.signer, SoulsTransport? transport, DateTime Function()? now, math.Random? random})
    : _transport = transport ?? (PlatformInfo.isWeb ? pageHttp : SoulsApi.http),
      _now = now ?? DateTime.now,
      _random = random ?? math.Random.secure();

  /// The relay where this account's Stardust is kept, signed with its hub key.
  factory StardustBridgeApi.live() {
    final hub = Net.instance.hub;
    return StardustBridgeApi(hubUrl: sharedHubFor(hub?.url ?? Net.instance.hubUrl), signer: hub?.signer);
  }

  final String hubUrl;
  final NetSigner? signer;
  final SoulsTransport _transport;
  final DateTime Function() _now;
  final math.Random _random;
  int _last = 0;

  /// This account's Uplink id; '' signed out.
  String get me => signer?.id ?? '';

  /// The wallet linked, the Stardust free to leave, and the vouchers.
  Future<StardustStanding> standing() async {
    final j = await _ask('list', {});
    final wallet = j['wallet'], free = j['free'], list = j['vouchers'];
    return StardustStanding(
      wallet: wallet is String ? wallet.toLowerCase() : null,
      free: free is int ? free : 0,
      vouchers: [
        if (list is List)
          for (final v in list)
            if (v is Map && StardustVoucher.fromJson(v) != null && v['n'] is int)
              (voucher: StardustVoucher.fromJson(v)!, n: v['n'] as int, state: v['state'] is String ? v['state'] as String : 'open'),
      ],
    );
  }

  /// Links [address] to this account with [signText], the wallet's personal_sign: when it may be withdrawn to (ms).
  Future<int> link(String address, String Function(String text) signText) async {
    final at = _now().millisecondsSinceEpoch;
    final sig = signText(stardustLinkWords(address, me, at));
    final j = await _ask('wallet', {'address': address, 'at': at, 'sig': sig});
    final ready = j['ready'];
    return ready is int ? ready : at;
  }

  /// A voucher for [n] whole Stardust to the linked wallet [to], checked to be that: taken from this account's free
  /// Stardust there and then, and given back by the relay if it is never claimed.
  Future<StardustVoucher> withdraw(int n, {required String to}) async {
    final ask = NetCrypto.hex(Uint8List.fromList([for (var i = 0; i < 16; i++) _random.nextInt(256)]));
    final j = await _ask('withdraw', {'n': n, 'ask': ask});
    final v = StardustVoucher.fromJson(j['voucher']);
    if (v == null || v.whole != BigInt.from(n)) throw StardustMoveError.of('bad_voucher');
    await checked(v, to: to);
    return v;
  }

  /// [v], once it holds for claiming from [to]: for the bridge the app knows, signed by the bridge's signer (as the
  /// relay's `GET /stardust` says it is; the bridge itself refuses any other), paying [to], whole, and not past its
  /// time. Throws `bad_voucher` where it doesn't.
  Future<StardustVoucher> checked(StardustVoucher v, {required String to}) async {
    final signer = await bridgeSigner();
    final problem = v.problemFor(chain: StardustChain.monadTestnet, signer: signer, wallet: to, now: _now());
    if (problem != null) throw StardustMoveError.of('bad_voucher');
    return v;
  }

  String? _signer;

  /// The bridge's signer, from the relay's `GET /stardust`; asked once.
  Future<String> bridgeSigner() async {
    final had = _signer;
    if (had != null) return had;
    final ({int status, Map<String, String> headers, Uint8List body}) r;
    try {
      r = await _transport('GET', stardustUrlFor(hubUrl), const {}, const [], most: 16 * 1024).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw StardustMoveError.of('unreachable');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.body));
    } catch (_) {
      j = null;
    }
    if (j is! Map || j['on'] != true) throw StardustMoveError.of(j is Map && j['paused'] == true ? 'paused' : 'off');
    final s = j['signer'];
    if (s is! String || !RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(s)) throw StardustMoveError.of('off');
    return _signer = s;
  }

  /// A one-time code to deposit with: what `sendToApp` is called with, so the relay knows whose it is.
  Future<({List<int> code, int until})> code() async {
    final j = await _ask('code', {});
    final code = j['code'], until = j['until'];
    if (code is! String || !RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(code)) throw StardustMoveError.of('unreachable');
    return (code: NetCrypto.unhex(code.substring(2)), until: until is int ? until : 0);
  }

  Future<Map> _ask(String what, Map<String, Object?> body) async {
    final by = signer;
    if (by == null) throw StardustMoveError.of('no_identity');
    final url = stardustUrlFor(hubUrl, what);
    final bytes = utf8.encode(jsonEncode(body));
    final time = _last = math.max(_now().millisecondsSinceEpoch, _last + 1);
    final ({int status, Map<String, String> headers, Uint8List body}) r;
    try {
      final sig = await by.sign(utf8.encode('ghost-stardust v1\nPOST\n${url.path}\n$time\n${NetCrypto.hex(NetCrypto.sha256(bytes))}'));
      r = await _transport(
        'POST',
        url,
        {'content-type': 'application/json; charset=utf-8', 'x-ghost-key': base64Encode(by.publicKey), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(sig)},
        bytes,
        most: 64 * 1024,
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw StardustMoveError.of('unreachable');
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.body));
    } catch (_) {
      j = null;
    }
    // A relay without the bridge, or one in front of it that doesn't pass it on.
    if (j is! Map || j['ok'] is! bool) throw StardustMoveError.of(r.status >= 500 ? 'unreachable' : 'off');
    if (j['ok'] == true && r.status == 200) return j;
    final code = j['error'];
    throw StardustMoveError.of(code is String ? code : 'refused');
  }
}
