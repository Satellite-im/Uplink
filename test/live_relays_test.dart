// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// One circle across every one of Uplink's relays, live (Matt, 2026-12-06: "run multiple instances of uplink across all
/// relays and create a test circle to make sure all messages make it across all of the relays within a reasonable amount
/// of time"). An app's connection on each relay, the box's the owner's, each a new identity; a circle made and joined by
/// all, its keys handed round; then each says one thing in its chat, and every other must hear every one, in time.
///
/// It reaches the real relays, so it runs only when asked:
///   UPLINK_LIVE=1 flutter test test/live_relays_test.dart
void main() {
  final live = Platform.environment['UPLINK_LIVE'] == '1';
  // How long a message may take from any relay to any other, through the box where the circle's rooms are.
  const inTime = Duration(seconds: 10);

  test('a circle on all seventeen relays: every message heard on every relay', () async {
    HttpOverrides.global = null;
    final people = <({OfficialRelay relay, NetKeys keys, HubCarrier hub, Circles circles})>[];
    final rooms = <HangoutRoom>[];
    try {
      // Everyone connected, each to its own relay.
      for (final r in officialRelays) {
        final keys = NetKeys.generate();
        final hub = HubCarrier(url: r.hub, signer: KeysSigner(keys));
        unawaited(hub.start());
        people.add((relay: r, keys: keys, hub: hub, circles: Circles.forTest(signer: KeysSigner(keys), route: HubVoiceRoute(hub))));
      }
      final t0 = DateTime.now();
      await _until(() => people.every((p) => p.hub.state.value == CarrierState.up), const Duration(seconds: 30), () => 'not up: ${[for (final p in people) if (p.hub.state.value != CarrierState.up) '${p.relay.code} ${p.hub.problem ?? p.hub.state.value.name}'].join(', ')}');
      print('all ${people.length} connected in ${DateTime.now().difference(t0).inMilliseconds} ms');

      // The circle, made on the box and joined everywhere; the owner hears each one's inbox and hands them the key.
      final owner = people.first;
      final c = (await owner.circles.make(name: 'Relay check ${DateTime.now().millisecondsSinceEpoch}'))!;
      for (final p in people.skip(1)) {
        p.circles.join(Circle.fromJson(jsonDecode(jsonEncode(owner.circles.bySeed(c.seed)!.toJson())))!);
      }
      final t1 = DateTime.now();
      await _until(() => (owner.circles.roomOf(c)?.inboxes.length ?? 0) >= people.length - 1, const Duration(seconds: 60), () {
        final heard = owner.circles.roomOf(c)?.inboxes.keys.map((k) => k.split(':').first).toSet() ?? {};
        return 'inboxes unheard from: ${[for (final p in people.skip(1)) if (!heard.contains(p.keys.id)) p.relay.code].join(', ')}';
      });
      print('every inbox heard by the owner in ${DateTime.now().difference(t1).inMilliseconds} ms');

      // Each opens the circle's chat.
      final text = owner.circles.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
      for (final p in people) {
        final room = HangoutRoom(channel: owner.circles.bySeed(c.seed)!.channelOf(text), route: HubVoiceRoute(p.hub), name: p.relay.code, signer: KeysSigner(p.keys))..circleKeys = p.circles.keys;
        await room.open();
        rooms.add(room);
      }
      // A moment for the joins to settle at the box, as an app opening a space has.
      await Future<void>.delayed(const Duration(seconds: 2));

      // Each says one thing; when each other hears it is noted.
      final sent = <String, DateTime>{};
      final heard = <String, Map<String, DateTime>>{for (final r in rooms) r.name: {}};
      void listen(HangoutRoom room) => room.addListener(() {
            for (final m in room.messages) {
              if (m.text.startsWith('from ') && sent.containsKey(m.text)) heard[room.name]!.putIfAbsent(m.text, DateTime.now);
            }
          });
      rooms.forEach(listen);
      for (final room in rooms) {
        final words = 'from ${room.name}';
        sent[words] = DateTime.now();
        expect(room.send(words), isTrue, reason: room.name);
      }
      bool allHeard() => rooms.every((r) => sent.keys.every((w) => w == 'from ${r.name}' || heard[r.name]!.containsKey(w)));
      String missing() => [
            for (final r in rooms)
              for (final w in sent.keys)
                if (w != 'from ${r.name}' && !heard[r.name]!.containsKey(w)) '${w.substring(5)}→${r.name}',
          ].join(' ');
      await _until(allHeard, const Duration(seconds: 60), missing);

      // How long each took, by sender: the slowest receiver, and the slowest of all.
      var worst = Duration.zero;
      for (final w in sent.keys) {
        final took = [for (final r in rooms) if (w != 'from ${r.name}') heard[r.name]![w]!.difference(sent[w]!)];
        took.sort();
        if (took.last > worst) worst = took.last;
        print('${w.substring(5).padRight(4)} median ${took[took.length ~/ 2].inMilliseconds} ms, slowest ${took.last.inMilliseconds} ms');
      }
      print('${sent.length} messages × ${rooms.length - 1} listeners, all heard; slowest ${worst.inMilliseconds} ms');
      expect(worst, lessThan(inTime));
    } finally {
      for (final r in rooms) {
        await r.close();
      }
      for (final p in people) {
        await p.circles.clear();
        await p.hub.stop();
      }
    }
  }, skip: live ? false : 'live: set UPLINK_LIVE=1', timeout: const Timeout(Duration(minutes: 4)));
}

Future<void> _until(bool Function() done, Duration within, String Function() why) async {
  final end = DateTime.now().add(within);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('not in ${within.inSeconds} s: ${why()}');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
