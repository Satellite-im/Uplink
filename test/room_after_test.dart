import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_relay/hub.dart';

import 'support/hub_pair.dart';

// Matt, 2026-12-05: "cache messages for up to 30 days on the relay so circles and spaces don't loose messages". A space
// keeps a month on the relay; a device joining says when it last joined (`after`), kept across a restart, so it is handed
// what came while it was away and not the month again on every join (relay/lib/hub.dart keptFor).
void main() {
  test('a device back in a space is handed what was kept while it was away, after a restart too, and not the rest', () async {
    HubCarrier.joinSettles = const Duration(milliseconds: 50);
    addTearDown(() => HubCarrier.joinSettles = const Duration(seconds: 30));
    var clock = DateTime.utc(2026, 12, 5, 12);
    final memory = MemoryHub(Hub(now: () => clock));
    const room = 'abababababababababababababababab';
    final token = 'cd' * 32;
    final kept = <String, String>{};
    final readerKeys = NetKeys.generate();

    HubCarrier reader() => HubCarrier(url: memory.url, signer: KeysSigner(readerKeys), dial: memory.dial)
      ..recallJoinedAt = ((r) => int.tryParse(kept[r] ?? ''))
      ..rememberJoinedAt = ((r, at) => kept[r] = '$at');

    Future<List<int>> joinAndHear(HubCarrier c) async {
      final heard = <int>[];
      final sub = c.roomPackets.listen((p) => heard.add(p.bytes.last));
      await c.start();
      await c.join(room, token);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await sub.cancel();
      return heard;
    }

    final writer = HubCarrier(url: memory.url, signer: KeysSigner(NetKeys.generate()), dial: memory.dial);
    await writer.start();
    await writer.join(room, token);
    // Each taken by the relay at its own time, two hours apart.
    Future<void> write(int n) async {
      clock = clock.add(const Duration(hours: 2));
      writer.sendRoom(room, Uint8List.fromList([n]), keep: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    for (var i = 1; i <= 3; i++) {
      await write(i);
    }
    clock = clock.add(const Duration(hours: 1));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final first = reader();
    expect(await joinAndHear(first), [1, 2, 3], reason: 'a device new to the space: all the relay keeps');
    expect(kept[room], isNotNull, reason: 'its join counted once it had stayed a moment');
    await first.stop();
    // Away a while, then the app started again: a new connection, the time kept.
    for (var i = 4; i <= 5; i++) {
      await write(i);
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final again = reader();
    expect(await joinAndHear(again), [4, 5], reason: 'only what came while it was away');
    await again.stop();
    // Its messages gone from this device (a new install, the file cleared): all the relay keeps again.
    final cleared = reader()..forgetJoinedAt(room);
    expect(await joinAndHear(cleared), [1, 2, 3, 4, 5], reason: 'holding nothing, handed everything kept');
    await cleared.stop();
    await writer.stop();
  });
}
