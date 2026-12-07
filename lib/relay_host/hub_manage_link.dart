import 'dart:async';

import '../net/carrier.dart';
import '../net/hub_carrier.dart';
import '../net/net.dart';
import '../net/home_record.dart' show canonicalHub;
import 'manage.dart';
import 'remote_relay.dart';

/// The link that carries Settings › Host Relay's requests to a relay on another device (docs/CIRCLE_RELAYS.md, section
/// 9; Matt, 2026-12-06: "setup my home server as a relay with it's 8tb drive"). Each request is the device's
/// ([ManageRequest], signed by the app's own key, which the relay's managers.json names once paired), given to the
/// official relay the relay dialled as `{"dir":"relay-manage","relay","m"}`, which passes it over the relay's link
/// (relay/lib/manage_link.dart) and gives back its answer ([ManageAnswer], signed by the relay's key, checked here).
/// That official relay is the one its pairing link names ([RelayPairing.viaOf]); the app's own where it is that one or
/// none was named, else a connection of its own to it, made with the app's key as it is first needed.
RelayManageLink? makeManageLink() => HubManageLink();

/// The official relay a relay on another device dials unless told another: the headless relay's own default
/// (apps/relay/headless/lib/headless_relay.dart, `HeadlessRelay.defaultVia`).
const relayDefaultVia = 'wss://deepspaceshipping.co/hub';

/// The official relay to ask a relay through, by what was typed to pair with it: the one its link names; where only
/// its name and code were typed, the one relays dial unless told another (Matt, 2026-12-06: the name and code alone
/// said "It can't be reached just now", asked of the app's own official relay, which hadn't the relay's link).
String? pairingVia(String typed) => RelayPairing.viaOf(typed) ?? (RelayPairing.parse(typed) != null ? relayDefaultVia : null);

class HubManageLink implements RelayManageLink {
  HubManageLink({HubCarrier? Function()? own, NetSigner? Function()? signer, this.wait = const Duration(seconds: 20)})
      : _own = own ?? (() => Net.instance.hub),
        _signer = signer ?? (() => Net.instance.hub?.signer);

  final HubCarrier? Function() _own;
  final NetSigner? Function() _signer;
  final Duration wait;

  /// Connections of its own to official relays other than the app's, by address, closed after [idle] unused.
  final Map<String, HubCarrier> _others = {};
  final Map<String, Timer> _idle = {};
  static const idle = Duration(minutes: 2);

  /// Said for a code that isn't a relay's pairing code: the words the screen already has for an empty one.
  static const badCode = RemoteRelays.noCode;

  @override
  Future<({String relay, String label})> pair(String code) async {
    final p = RelayPairing.parse(code);
    if (p == null) throw const RelayManageError(badCode);
    final a = await _ask(p.$1, ManageOp.pair, {'code': p.$2, 'name': 'Uplink'}, pairingVia(code) ?? '');
    if (a.ok) return (relay: p.$1, label: 'Relay ${p.$1.substring(0, 6)}');
    throw RelayManageError(a.err);
  }

  @override
  Future<Map<String, Object?>> manage(String relay, String op, [Map<String, Object?> body = const {}, String via = '']) async {
    final a = await _ask(relay, op, body, via);
    if (a.ok) return a.body;
    // What the screens read as a problem with the limits given, not as the relay out of reach.
    if (op == ManageOp.setLimits) return {'problem': a.err};
    throw RelayManageError(a.err);
  }

  Future<({bool ok, Map<String, Object?> body, String err})> _ask(String relay, String op, Map<String, Object?> body, String via) async {
    final signer = _signer();
    final hub = await _hubFor(via);
    if (signer == null || hub == null) throw const RelayManageError(RemoteRelay.unreached);
    final req = await ManageRequest.makeSigned(signer.sign, id: signer.id, publicKey: signer.publicKey, relay: relay, op: op, body: body);
    final n = req['n'] as String;
    final done = Completer<Map<String, dynamic>>();
    final sub = hub.handles.listen((m) {
      if (done.isCompleted || m['dir'] != 'relay-manage' || m['relay'] != relay) return;
      final a = m['a'];
      // Its answer to this request, or the official relay saying it can't pass it (not linked there, or no answer).
      if ((a is Map && a['n'] == n) || (a == null && m['ok'] == false)) done.complete(m);
    });
    try {
      if (!hub.sayHandles({'dir': 'relay-manage', 'relay': relay, 'm': req})) throw const RelayManageError(RemoteRelay.unreached);
      final m = await done.future.timeout(wait, onTimeout: () => throw const RelayManageError(RemoteRelay.unreached));
      final a = m['a'];
      if (a is! Map) throw const RelayManageError(RemoteRelay.unreached);
      final answer = a.cast<String, Object?>();
      if (ManageAnswer.check(answer, relay: relay, nonce: n) != null) throw const RelayManageError(RemoteRelay.unreached);
      final b = answer['body'];
      return (ok: answer['ok'] == true, body: b is Map ? b.cast<String, Object?>() : <String, Object?>{}, err: answer['err'] is String ? answer['err'] as String : RemoteRelay.unreached);
    } finally {
      await sub.cancel();
      if (via.isNotEmpty) _rest(via);
    }
  }

  /// The connection to ask through: the app's own where [via] is its relay or none was named; else one of its own.
  Future<HubCarrier?> _hubFor(String via) async {
    final own = _own();
    if (via.isEmpty || (own != null && (canonicalHub(own.url) ?? own.url) == (canonicalHub(via) ?? via))) return own;
    final signer = _signer();
    if (signer == null) return null;
    _idle.remove(via)?.cancel();
    final hub = _others[via] ??= HubCarrier(url: via, signer: signer);
    if (hub.state.value != CarrierState.up) {
      unawaited(hub.start());
      final until = DateTime.now().add(const Duration(seconds: 10));
      while (hub.state.value != CarrierState.up && DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    return hub.state.value == CarrierState.up ? hub : null;
  }

  void _rest(String via) {
    _idle.remove(via)?.cancel();
    _idle[via] = Timer(idle, () {
      _idle.remove(via);
      final hub = _others.remove(via);
      if (hub != null) unawaited(hub.stop());
    });
  }
}
