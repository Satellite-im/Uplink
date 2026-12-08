// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// Since 0.13.26 each device moves itself to the relay nearest to it (lib/net/auto_relay.dart), and a relay never
// passes what an account sends its own name to another relay (relay/lib/hub.dart: `to != from.id`). So a phone on one
// of Uplink's relays and a computer on another shared nothing: the copies of every message, the read marks and the
// catching up each sat in a mailbox on a relay the other device never signs in on. Seen on the live relays on
// 2026-12-07 (two connections of one identity: the packet crossed on one relay, and never between New Jersey, Toronto
// and Seattle), and here on the relays the tests run in memory.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

import 'support/hub_pair.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';

// The account's devices are test/support/relay_app.dart's OwnDevice: an install that reaches the account's own name
// with the key its devices share, and is in the account's own room (lib/net/own_room.dart) as lib/net/net.dart puts a
// device there. Each says it is here as it comes in (OwnRoom.helloKind), which is how the other knows the account has
// another device and that a copy is worth keeping in the room.

void main() {
  const boxUrl = 'wss://home.test/hub', ewrUrl = 'wss://ewr.test/hub', ytoUrl = 'wss://yto.test/hub';
  const all = [boxUrl, ewrUrl, ytoUrl];

  /// Uplink's network in small: the box, and two relays near people whose rooms are on the box.
  Future<({RelayNet net, MemoryHub box, MemoryHub ewr, MemoryHub yto})> network() async {
    final net = RelayNet();
    final box = net.relay('home.test', keep: all);
    final ewr = net.relay('ewr.test', keep: all, roomHome: boxUrl);
    final yto = net.relay('yto.test', keep: all, roomHome: boxUrl);
    for (var i = 0; i < 200 && !(net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway, isTrue, reason: 'both near relays linked to the box');
    return (net: net, box: box, ewr: ewr, yto: yto);
  }

  test('on one relay, what a device sends the account\'s own name reaches its other device', () async {
    final w = await network();
    final mine = NetCrypto.randomBytes(32);
    final phone = OwnDevice(w.net, 'matt', w.ewr, mine: mine, device: 'phone');
    await phone.open();
    final desk = OwnDevice(w.net, 'matt', w.ewr, keys: phone.keys, mine: mine, device: 'desk');
    await desk.open();
    final d = await phone.copy('hello from the phone');
    expect(d.sent, isTrue);
    await until(() => desk.heard.isNotEmpty, 'the desk never heard its phone on the relay they share');
    expect(desk.heard, ['hello from the phone']);
    await phone.stop();
    await desk.stop();
  });

  // What lib/friends/friends.dart goes by when it decides whether a copy is safe (its journal, `copies_out`), on the
  // relay itself and the app's own routes: test/support/fake_friends.dart stands in for exactly these three answers.
  // By the relay alone, as a copy went before the account's own room: what the room adds is the test after these.
  group('on one relay, the routes say of a copy to the account\'s own name', () {
    Envelope copyOf(String words) => Envelope(kind: 'mine', body: {'a': '@ben', 't': words, 'i': words, 'at': 1, 'o': true});
    // Sent again under one name, as the app sends a copy again ([Friends._sendCopy]).
    Future<Delivery> sendOwn(OwnDevice d, Envelope e) => d.board!.send(d.self, Envelope(id: e.id, kind: e.kind, body: e.body, at: e.at), only: const {'hub'});

    test('that the other device has it, where it is there and answers', () async {
      final w = await network();
      final mine = NetCrypto.randomBytes(32);
      final phone = OwnDevice(w.net, 'matt', w.ewr, mine: mine, device: 'phone');
      await phone.open();
      final desk = OwnDevice(w.net, 'matt', w.ewr, keys: phone.keys, mine: mine, device: 'desk');
      await desk.open();
      final d = await sendOwn(phone, copyOf('hello'));
      expect((d.sent, d.acked, d.handed), (true, true, Handed.passed));
      await phone.stop();
      await desk.stop();
    });

    test('that the relay keeps it, where no other device is there; handed over when one comes, whose answer comes late', () async {
      final w = await network();
      final mine = NetCrypto.randomBytes(32);
      final phone = OwnDevice(w.net, 'matt', w.ewr, mine: mine, device: 'phone');
      await phone.open();
      final e = copyOf('kept for the desk');
      final d = await sendOwn(phone, e);
      expect((d.sent, d.acked, d.handed), (true, false, Handed.held));
      final desk = OwnDevice(w.net, 'matt', w.ewr, keys: phone.keys, mine: mine, device: 'desk');
      await desk.open();
      await until(() => desk.heard.isNotEmpty, 'the desk was never handed what the relay kept');
      expect(desk.heard, ['kept for the desk']);
      await until(() => phone.acked.contains(e.id), 'the phone never heard that the desk has it');
      await phone.stop();
      await desk.stop();
    });

    test('only that it passed it on, where the other device\'s connection has died without closing: nothing arrives, and sent again under the same name it is kept once', () async {
      final w = await network();
      final mine = NetCrypto.randomBytes(32);
      final phone = OwnDevice(w.net, 'matt', w.ewr, mine: mine, device: 'phone');
      await phone.open();
      final desk = OwnDevice(w.net, 'matt', w.ewr, keys: phone.keys, mine: mine, device: 'desk');
      await desk.open();
      // The desk's lid shuts: the relay goes on writing into its connection.
      final dead = w.ewr.pairs.last..dropToApp = (_) => true;
      final e = copyOf('into the dead connection');
      final d = await sendOwn(phone, e);
      expect((d.sent, d.acked, d.handed), (true, false, Handed.passed), reason: 'every route says it went');
      expect(desk.heard, isEmpty);
      expect(w.ewr.hub.heldFor(phone.id), 0, reason: 'and the relay kept nothing');
      // The desk is back on a new connection; the copy goes again as it first went.
      dead.cut();
      await until(() => w.ewr.pairs.last != dead && desk.hub.state.value == CarrierState.up, 'the desk never came back');
      final again = await sendOwn(phone, e);
      expect((again.sent, again.acked), (true, true));
      expect(desk.heard, ['into the dead connection']);
      // And once more, as where its answer was the thing lost: answered, and handed to the app no second time.
      final third = await sendOwn(phone, e);
      expect(third.acked, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(desk.heard, ['into the dead connection']);
      await phone.stop();
      await desk.stop();
    });
  });

  test('each first on the relay nearest to it, what a device sends the account\'s own name still reaches its other device', () async {
    final w = await network();
    final mine = NetCrypto.randomBytes(32);
    // The phone, on mobile data, measured New Jersey nearest; the computer, on fibre, Toronto.
    final phone = OwnDevice(w.net, 'matt', w.ewr, mine: mine, device: 'phone');
    await phone.open();
    final desk = OwnDevice(w.net, 'matt', w.yto, keys: phone.keys, mine: mine, device: 'desk');
    await desk.open();
    // The computer said it is here as it came into the account's own room, and the phone, in it, heard.
    await until(() => phone.own.siblings, 'the phone never heard that the account has another device');
    final d = await phone.copy('hello from the phone');
    expect(d.sent, isTrue, reason: 'the phone\'s relay took it: ${d.tried}');
    for (var i = 0; i < 300 && desk.heard.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(desk.heard, ['hello from the phone'], reason: 'kept by ${[for (final r in [w.ewr, w.yto, w.box]) '${r.url}: ${r.hub.heldFor(phone.id)} for its name, ${r.hub.keptIn('ro:${OwnRoom.namesOf(mine, phone.keys.public).room}')} in its room'].join(', ')} (${d.handed})');
    expect(desk.came.last.device, 'phone', reason: 'and which of the account\'s devices sent it');
    // What the relay keeps for the account's name stayed on New Jersey, as ever: it came by the room.
    expect([desk.came.last.via, w.box.hub.keptIn('ro:${phone.own.room}')], [OwnRoom.liveId, greaterThanOrEqualTo(1)]);
    await phone.stop();
    await desk.stop();
  });
}
