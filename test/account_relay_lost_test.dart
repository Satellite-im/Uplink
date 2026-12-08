import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';

import 'support/hub_pair.dart';

/// An account asking on a connection that is lost without a word (Matt, 2026-12-08: a password on a new account was
/// "Sealing…" a long time and then "The relay server did not answer", while every relay answered): lib/account/
/// account.dart's HubAccountRelay asks first whether the connection answers and makes it again where it doesn't, and an
/// asking whose answer never comes leaves the next one a connection made again.

/// A link whose [said] to the hub can be lost: all of it ([dead], a connection the phone let die), or what [lose]
/// picks, once each.
class _Lossy implements HubLink {
  _Lossy(this._link);
  final HubLink _link;
  bool dead = false;
  bool Function(Object message)? lose;
  final List<Object> lost = [];

  @override
  Stream<Object> get said => _link.said;

  @override
  void say(Object message) {
    if (dead || (lose?.call(message) ?? false)) {
      lost.add(message);
      return;
    }
    _link.say(message);
  }

  @override
  Future<void> close() => _link.close();
}

void main() {
  late MemoryHub memory;
  late HubCarrier hub;
  late List<_Lossy> links;

  setUp(() async {
    HubAccountRelay.aliveWait = const Duration(milliseconds: 300);
    final handles = Handles();
    memory = MemoryHub(Hub(handles: handles, accounts: Accounts(handles: handles)));
    links = [];
    hub = HubCarrier(
      url: memory.url,
      signer: KeysSigner(NetKeys.generate()),
      dial: (url) async {
        final link = _Lossy(await memory.dial(url));
        links.add(link);
        return link;
      },
    );
    await hub.start();
    for (var i = 0; i < 200 && hub.state.value != CarrierState.up; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(hub.state.value, CarrierState.up);
  });

  tearDown(() async {
    HubAccountRelay.aliveWait = const Duration(seconds: 5);
    await hub.stop();
  });

  test('a connection that is up as the app sees it but says nothing is made again before the asking goes', () async {
    final relay = HubAccountRelay(hub: () => hub);
    links.single.dead = true;
    final answer = await relay.ask({'dir': 'acct-find', 'name': 'nobody'}, wait: const Duration(seconds: 3));
    expect(answer['none'], isTrue);
    expect(links, hasLength(2), reason: 'made again');
    expect(links.first.lost.any((m) => '$m'.contains('acct-find')), isFalse, reason: 'not said on the dead one');
  });

  test('an asking whose answer never comes says so, and the next goes on a connection made again', () async {
    final relay = HubAccountRelay(hub: () => hub);
    links.single.lose = (m) => '$m'.contains('acct-find');
    await expectLater(relay.ask({'dir': 'acct-find', 'name': 'nobody'}, wait: const Duration(milliseconds: 500)), throwsA(isA<AccountUnanswered>()));
    final answer = await relay.ask({'dir': 'acct-find', 'name': 'nobody'}, wait: const Duration(seconds: 3));
    expect(answer['none'], isTrue);
    expect(links, hasLength(2));
  });

  test('a connection that answers is kept', () async {
    final relay = HubAccountRelay(hub: () => hub);
    expect((await relay.ask({'dir': 'acct-find', 'name': 'nobody'}))['none'], isTrue);
    expect((await relay.ask({'dir': 'acct-find', 'name': 'nobody'}))['none'], isTrue);
    expect(links, hasLength(1));
  });
}
