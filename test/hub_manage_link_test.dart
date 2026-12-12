import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/relay_host/hub_manage_link.dart';
import 'package:ghost_messaging/relay_host/manage.dart';
import 'package:ghost_messaging/relay_host/remote_relay.dart';

/// Settings › Host Relay managing a relay on another device (lib/relay_host/hub_manage_link.dart): each request signed
/// by this install's key, handed to the official relay the relay dialled, and its answer taken only where the relay's
/// own key signed it for this request. The relay at the other end is the real [ManageServer] the headless relay runs
/// (its own tests are apps/relay/headless/test); the official relay between them is [_Official], which passes frames
/// as relay/lib/manage_link.dart does. Nothing leaves this machine: the app's own connection is to the official relay
/// pairing links name, so no other is dialled.
void main() {
  late Directory dir;
  late NetKeys relayKeys;
  late _Relay relay;
  late ManageServer server;
  late _Official official;
  late HubManageLink link;
  final device = KeysSigner(NetKeys.generate());

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('hub-manage-');
    relayKeys = NetKeys.generate();
    relay = _Relay();
    server = ManageServer(dir: dir, keys: relayKeys, relay: relay);
    official = _Official(server, device);
    link = HubManageLink(own: () => official, signer: () => device, wait: const Duration(seconds: 5));
  });

  tearDown(() async {
    await official.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> code() => server.pairing.open();

  test('pairs by the link the relay printed, then reads and changes its limits, its stats, and pauses it', () async {
    final typed = RelayPairing.link(relayKeys.id, await code(), via: relayDefaultVia);
    final paired = await link.pair(typed);
    expect(paired.relay, relayKeys.id);
    expect(paired.label, 'Relay ${relayKeys.id.substring(0, 6)}');
    expect((await server.managers.all()).single.id, device.id, reason: 'the relay keeps this install\'s key as one that may manage it');

    expect(await link.manage(relayKeys.id, ManageOp.getLimits), {'limits': {'bytes': 100}, 'paused': false});
    expect(await link.manage(relayKeys.id, ManageOp.setLimits, {'limits': {'bytes': 8000}}), {'limits': {'bytes': 8000}, 'paused': false});
    final stats = await link.manage(relayKeys.id, ManageOp.stats);
    expect([stats['on'], stats['state'], (stats['stats'] as Map)['rooms']], [true, 'up', 3]);
    expect(await link.manage(relayKeys.id, ManageOp.pause), {'paused': true});
    expect((await link.manage(relayKeys.id, ManageOp.stats))['state'], 'off');
    expect(await link.manage(relayKeys.id, ManageOp.resume), {'paused': false});
  });

  test('the name and code typed by hand pair too, through the official relay relays dial unless told another', () async {
    final c = await code();
    final paired = await link.pair('${relayKeys.id.toUpperCase()}  ${c.toLowerCase()}');
    expect(paired.relay, relayKeys.id);
    expect(official.said.single['relay'], relayKeys.id);
  });

  test('limits the relay won\'t take come back as the problem to show, not as the relay out of reach', () async {
    await link.pair(RelayPairing.link(relayKeys.id, await code()));
    expect(await link.manage(relayKeys.id, ManageOp.setLimits, {'limits': {'bytes': -1}}), {'problem': 'Too small'});
  });

  test('what isn\'t a pairing code is said so, and a wrong one is the relay\'s own refusal', () async {
    await expectLater(link.pair('not a code'), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', HubManageLink.badCode)));
    await code();
    await expectLater(link.pair(RelayPairing.link(relayKeys.id, 'AAAA-BBBB-CCCC')), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', 'wrong code')));
    expect(await server.managers.all(), isEmpty);
  });

  test('a device that never paired is refused by the relay', () async {
    await expectLater(link.manage(relayKeys.id, ManageOp.getLimits), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', 'not paired')));
  });

  test('an answer not signed by the relay\'s own key, or for another request, is taken as no answer', () async {
    await link.pair(RelayPairing.link(relayKeys.id, await code()));
    // Someone between, answering in the relay's name with a key of their own.
    official.forge = (request) => ManageAnswer.make(NetKeys.generate(), request, body: {'limits': {'bytes': 1}});
    await expectLater(link.manage(relayKeys.id, ManageOp.getLimits), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', RemoteRelay.unreached)));
    // The relay's own answer, but to another request.
    official.forge = (request) => ManageAnswer.make(relayKeys, {...request, 'n': 'another'}, body: const {});
    link = HubManageLink(own: () => official, signer: () => device, wait: const Duration(milliseconds: 200));
    await expectLater(link.manage(relayKeys.id, ManageOp.getLimits), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', RemoteRelay.unreached)));
  });

  test('an official relay that can\'t pass it on, or isn\'t up, or no signer, is the relay out of reach', () async {
    official.cannotPass = true;
    await expectLater(link.manage(relayKeys.id, ManageOp.stats), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', RemoteRelay.unreached)));
    official
      ..cannotPass = false
      ..up = false;
    await expectLater(link.manage(relayKeys.id, ManageOp.stats), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', RemoteRelay.unreached)));
    final unsigned = HubManageLink(own: () => official, signer: () => null);
    await expectLater(unsigned.manage(relayKeys.id, ManageOp.stats), throwsA(isA<RelayManageError>().having((e) => e.message, 'message', RemoteRelay.unreached)));
  });

  test('where a link names an official relay it is asked through; a name and code alone go to the usual one', () {
    final c = RelayPairing.newCode();
    expect(pairingVia(RelayPairing.link(relayKeys.id, c, via: 'wss://relay.example/hub')), 'wss://relay.example/hub');
    expect(pairingVia('${relayKeys.id} $c'), relayDefaultVia);
    expect(pairingVia('hello'), isNull);
  });
}

/// The relay's half for the dashboard: limits as `limits.json` holds them, paused or not.
class _Relay extends ManagedRelay {
  Map<String, Object?> _limits = {'bytes': 100};
  bool _paused = false;

  @override
  Future<Map<String, Object?>?> limits() async => _limits;
  @override
  bool get paused => _paused;
  @override
  Future<String?> setLimits(Map<String, Object?> limits) async {
    if ((limits['bytes'] as num? ?? 0) < 0) return 'Too small';
    _limits = limits;
    return null;
  }

  @override
  Future<Map<String, Object?>> stats() async => {'rooms': 3};
  @override
  Future<void> pause() async => _paused = true;
  @override
  Future<void> resume() async => _paused = false;
}

/// The app's connection to the official relay the pairing link names: what is said to its keeper of handles is passed
/// to [server] as relay/lib/manage_link.dart passes it, and its answer comes back on [handles].
class _Official extends HubCarrier {
  _Official(this.server, NetSigner signer) : super(url: relayDefaultVia, signer: signer);
  final ManageServer server;
  final _heard = StreamController<Map<String, dynamic>>.broadcast();
  final said = <Map<String, Object?>>[];
  bool up = true, cannotPass = false;
  Map<String, Object?> Function(Map<String, Object?> request)? forge;

  @override
  Stream<Map<String, dynamic>> get handles => _heard.stream;

  @override
  bool sayHandles(Map<String, Object?> what) {
    if (!up) return false;
    said.add(what);
    final request = (what['m'] as Map).cast<String, Object?>();
    scheduleMicrotask(() async {
      if (cannotPass) return _heard.add({'dir': 'relay-manage', 'relay': what['relay'], 'ok': false});
      final answer = forge?.call(request) ?? await server.handle(request);
      _heard.add({'dir': 'relay-manage', 'relay': what['relay'], 'a': answer});
    });
    return true;
  }

  Future<void> close() => _heard.close();
}
