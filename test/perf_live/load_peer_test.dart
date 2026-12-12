import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import '../live/live_kit.dart' show until;

/// The other people in the room while the Mac app is measured (integration_test/perf_app_test.dart): people as the
/// live suite makes them (test/live/circles_live_kit.dart: a new identity, the app's own Circles and HangoutRoom over
/// its connection) on the relay PERF_HUB names, a local one (`dart run relay/bin/relay.dart --port 8799`), so nothing
/// of it reaches Uplink's relays. They make a circle, fill its General space with a history, write its invite link to
/// PERF_PEER_DIR, and then do what files made in that folder ask, until `stop` or PERF_PEER_MINUTES (30).
///
///     PERF_HUB=ws://127.0.0.1:8799/hub PERF_PEER_DIR=/tmp/perf-peer flutter test test/perf_live/load_peer_test.dart
///
/// PERF_MEMBERS (8), PERF_HISTORY (600 messages), PERF_RATE (4 a second while `talk` is there). The folder's files:
/// `link` and `ready` (written here), `talk` (made by whoever measures: talk now; removed: quiet), `stop`.
const _lines = [
  'Morning all',
  'Did anyone see the new build? The sidebar feels a lot quicker to me now.',
  'lol 😂',
  'I think we should ship it on Friday, after one more pass on the settings pages and the wallet.',
  'https://uplinkmessenger.com/docs/ has the write-up',
  'ok',
  'Can you send the file again? The first one stopped halfway on my phone and never came back, and I\'d rather not re-download the whole folder over this connection.',
  '👍',
  'Long BTC at 64k, stop at 61.5k, first target 68k. Not advice.',
  'Who is around for a call at 3?',
  'That makes sense. Thanks!',
  '**Heads up**: the relay in Frankfurt restarts at midnight UTC.',
];

class _Person {
  _Person(this.keys, this.hub, this.name) : circles = Circles.forTest(signer: KeysSigner(keys), route: HubVoiceRoute(hub), name: name);
  final NetKeys keys;
  final HubCarrier hub;
  final String name;
  final Circles circles;
  final chats = <HangoutRoom>[];

  static Future<_Person> up(String url, String name) async {
    final keys = NetKeys.generate();
    final hub = HubCarrier(url: url, signer: KeysSigner(keys));
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up, () => '$name: ${hub.problem ?? hub.state.value.name}');
    return _Person(keys, hub, name);
  }

  Future<HangoutRoom> chat(Circle c) async {
    final held = circles.bySeed(c.seed) ?? c;
    final ch = held.channelOf(held.spaces.firstWhere((s) => s.name == 'General'));
    final room = HangoutRoom(channel: ch, route: HubVoiceRoute(hub), name: name, signer: KeysSigner(keys))..circleKeys = circles.keys;
    room.shut = (id) => circles.putOutOf(room.channel, id);
    room.mayPost = (id) => circles.mayPostIn(room.channel, id);
    chats.add(room);
    await room.open();
    await until(() => room.reached, () => '$name never got into General\'s room');
    return room;
  }

  Future<void> down() async {
    for (final r in chats) {
      await r.close();
    }
    await circles.clear();
    await hub.stop();
  }
}

void main() {
  final dir = Platform.environment['PERF_PEER_DIR'], url = Platform.environment['PERF_HUB'];
  int env(String name, int or) => int.tryParse(Platform.environment[name] ?? '') ?? or;

  test('people in a circle for the app to be measured against', skip: dir != null && url != null ? false : 'PERF_HUB and PERF_PEER_DIR', timeout: const Timeout(Duration(minutes: 45)), () async {
    final folder = Directory(dir!)..createSync(recursive: true);
    for (final f in ['link', 'ready', 'talk', 'stop']) {
      final file = File('${folder.path}/$f');
      if (file.existsSync()) file.deleteSync();
    }
    final members = env('PERF_MEMBERS', 8), history = env('PERF_HISTORY', 600), rate = env('PERF_RATE', 4);
    final random = Random(7);
    final owner = await _Person.up(url!, 'Perf Owner');
    final people = [owner];
    addTearDown(() async {
      for (final p in people.reversed) {
        await p.down();
      }
    });
    final c = (await owner.circles.make(name: 'Perf circle ${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'))!;
    await until(() => owner.circles.roomOf(c) != null, () => 'the owner has no room');
    await owner.circles.roomOf(c)!.joined;
    final chats = [await owner.chat(c)];
    final link = owner.circles.bySeed(c.seed)!.link;
    for (var i = 1; i < members; i++) {
      final p = await _Person.up(url, 'Perf ${String.fromCharCode(65 + i % 26)}$i');
      people.add(p);
      p.circles.joinLink(link);
      await until(() => p.circles.bySeed(c.seed)?.manifest.isSigned ?? false, () => '${p.name} has no signed manifest');
      await until(() => p.circles.roomOf(c) != null, () => '${p.name} has no room');
      await p.circles.roomOf(c)!.joined;
      chats.add(await p.chat(c));
    }
    stdout.writeln('PERF-PEER circle ${c.name} with ${people.length} people');
    final t0 = DateTime.now();
    for (var i = 0; i < history; i++) {
      chats[random.nextInt(chats.length)].send('${_lines[random.nextInt(_lines.length)]} #$i');
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    stdout.writeln('PERF-PEER history of $history in ${DateTime.now().difference(t0).inSeconds} s; the owner holds ${chats.first.timeline.length}');
    File('${folder.path}/link').writeAsStringSync(link);
    File('${folder.path}/ready').writeAsStringSync('$history');

    final end = DateTime.now().add(Duration(minutes: env('PERF_PEER_MINUTES', 30)));
    var said = 0;
    while (DateTime.now().isBefore(end) && !File('${folder.path}/stop').existsSync()) {
      if (File('${folder.path}/talk').existsSync()) {
        chats[random.nextInt(chats.length)].send('${_lines[random.nextInt(_lines.length)]} live $said');
        said++;
        await Future<void>.delayed(Duration(milliseconds: 1000 ~/ rate));
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    stdout.writeln('PERF-PEER said $said while asked to talk; clearing');
  });
}
