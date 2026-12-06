import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';

import 'support/hub_pair.dart';
import 'support/relay_net.dart';

// Matt, 2026-12-06: "messages are still getting lost on circles, I sent a hello to two users the joined in alpha testers
// from my phone and I don't see the messages on my desktop". The phone was on New Jersey and the desktop on Seattle.
// When each room was last joined was kept by the relay's address, so a time from New Jersey's own copy of the circle's
// chat, from before its rooms moved to Seattle, made Seattle hand over only what came after it: what the others had said
// meanwhile never reached the phone. It is kept by where the rooms are, as the relay says as it signs in.
void main() {
  const room = 'abababababababababababababababab';
  final token = 'cd' * 32;

  test('a device on a relay whose rooms are on the box is handed what the box kept, whatever its old copy of the room said', () async {
    HubCarrier.joinSettles = const Duration(milliseconds: 50);
    addTearDown(() => HubCarrier.joinSettles = const Duration(seconds: 30));
    final net = RelayNet();
    const homeUrl = 'wss://home.test/hub', nearUrl = 'wss://near.test/hub';
    final home = net.relay('home.test', keep: const [homeUrl, nearUrl]);
    final near = net.relay('near.test', keep: const [homeUrl, nearUrl], roomHome: homeUrl);
    for (var i = 0; i < 100 && !net.feds[nearUrl]!.roomsAway; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(net.feds[nearUrl]!.roomsAway, isTrue, reason: 'the near relay linked to the rooms\' relay');

    // Someone on the box says two things in the room while the reader is away.
    final writer = HubCarrier(url: homeUrl, signer: KeysSigner(NetKeys.generate()), dial: home.dial);
    await writer.start();
    await writer.join(room, token);
    expect(writer.roomsAt, isNull, reason: 'the box has no rooms\' relay, so says nothing');
    for (final n in [1, 2]) {
      writer.sendRoom(room, Uint8List.fromList([n]), keep: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    // The reader's phone kept, by the near relay's address, a time from that relay's own copy of the room: later than
    // both, as one kept while it sat in a room nobody else was in.
    final kept = <String, String>{'hub_room_at|$nearUrl|$room': '${DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch}'};
    late HubCarrier reader;
    String keyOf(String r) => 'hub_room_at|${roomsKeptAt(nearUrl, reader.roomsAt)}|$r';
    reader = HubCarrier(url: nearUrl, signer: KeysSigner(NetKeys.generate()), dial: near.dial)
      ..recallJoinedAt = ((r) => int.tryParse(kept[keyOf(r)] ?? ''))
      ..rememberJoinedAt = ((r, at) => kept[keyOf(r)] = '$at');
    final heard = <int>[];
    final sub = reader.roomPackets.listen((p) => heard.add(p.bytes.last));
    await reader.start();
    await reader.join(room, token);
    expect(reader.roomsAt, homeUrl, reason: 'the near relay says its rooms are on the box');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(heard, [1, 2], reason: 'handed all the box kept: the near relay\'s old time is not the box\'s');
    expect(kept['hub_room_at|$homeUrl|$room'], isNotNull, reason: 'its join counted, kept by where the room is');
    await sub.cancel();
    await reader.stop();
    await writer.stop();
  });

  test('where a relay says nothing of its rooms: the box for Uplink\'s relays, the relay itself for one of someone\'s own', () {
    final ewr = officialRelays.firstWhere((r) => r.code == 'ewr').hub;
    expect(roomsKeptAt(ewr, null), officialRelays.first.hub);
    expect(roomsKeptAt(ewr, ewr), ewr, reason: 'its rooms here while its link to the box is down');
    expect(roomsKeptAt('wss://relay.example.com/hub', null), 'wss://relay.example.com/hub');
  });
}
