import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:ghost_relay/hub.dart';

import 'support/hub_pair.dart';

/// Rooms of hundreds (Matt, 2026-12-09: "Can we set the max connections in one room to a much higher number safely? Some
/// servers can easily have 500+ users online at once"): who is here is told to a newcomer by each of them to the
/// newcomer alone (relay/lib/hub.dart toRoomOne), not to the whole room by each, which cost the room's size squared in
/// packets every time someone came in and kept rooms to 64.

class _Hub {
  final Map<String, Map<String, _Route>> rooms = {};
}

class _Route implements VoiceRoute, OneRoute {
  _Route(this.hub, this.me, {this.one = true});
  final _Hub hub;
  @override
  final String me;
  final bool one;
  int toRoom = 0, toOne = 0;
  final _events = StreamController<RoomEvent>.broadcast();
  final _packets = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  final _looks = StreamController<({String room, List<String> members})>.broadcast();

  @override
  bool get takesOne => one;

  @override
  Future<List<String>> join(String room, String token) async {
    final r = hub.rooms[room] ??= {};
    final others = r.keys.toList();
    r[me] = this;
    for (final o in r.values) {
      if (o != this) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
    }
    scheduleMicrotask(() => _events.add(RoomEvent(room, members: others)));
    return others;
  }

  @override
  void leave(String room) => hub.rooms[room]?.remove(me);

  @override
  void send(String room, Uint8List bytes) {
    toRoom++;
    for (final o in hub.rooms[room]?.values ?? const <_Route>[]) {
      if (o != this) scheduleMicrotask(() => o._packets.add((room: room, from: me, bytes: bytes)));
    }
  }

  @override
  void sendTo(String room, String to, Uint8List bytes) {
    toOne++;
    final o = hub.rooms[room]?[to];
    if (o != null) scheduleMicrotask(() => o._packets.add((room: room, from: me, bytes: bytes)));
  }

  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => _events.stream;
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => _packets.stream;
  @override
  Stream<({String room, List<String> members})> get looks => _looks.stream;
}

Future<void> _settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  final channel = VoiceChannel(seed: 'ab' * 32, name: 'General', kind: SpaceKind.text);

  Future<(HangoutRoom, _Route)> come(_Hub hub, String name, {bool one = true}) async {
    final keys = NetKeys.generate();
    final route = _Route(hub, keys.id, one: one);
    final room = HangoutRoom(channel: channel, route: route, name: name, signer: KeysSigner(keys), store: MemoryHangoutStore());
    await room.open();
    await _settle();
    return (room, route);
  }

  test('a newcomer is told who is here by each to them alone, and learns every name', () async {
    final hub = _Hub();
    final here = [for (final n in ['Ann', 'Bob', 'Cat', 'Dev']) await come(hub, n)];
    for (final (_, r) in here) {
      r.toRoom = 0;
      r.toOne = 0;
    }
    final (eve, _) = await come(hub, 'Eve');
    for (final (_, r) in here) {
      expect(r.toOne, 1, reason: 'each greets the newcomer once, to them alone');
      expect(r.toRoom, 0, reason: 'and says nothing to the whole room for it');
    }
    expect({for (final p in eve.present.values) p.name}, {'Ann', 'Bob', 'Cat', 'Dev'});
    // Those already here know the newcomer by the hi it said to everyone coming in.
    expect(here.first.$1.present.values.map((p) => p.name), contains('Eve'));
  });

  test('where the relay can\'t hand a packet to one alone, the room is greeted as before', () async {
    final hub = _Hub();
    final (_, a) = await come(hub, 'Ann', one: false);
    a.toRoom = 0;
    final (bob, _) = await come(hub, 'Bob', one: false);
    expect(a.toRoom, 1);
    expect(a.toOne, 0);
    expect(bob.present.values.map((p) => p.name), contains('Ann'));
  });

  // The relay as it is (relay/lib/hub.dart, in this process through memory): 70 in one room, past the 64 of before, and
  // the last to come in learns every name from greetings handed to it alone.
  test('through the relay\'s own hub: 70 in one room, and the 70th knows who is there', () async {
    final memory = MemoryHub(Hub(roomMost: 80));
    final rooms = <HangoutRoom>[];
    final carriers = <HubCarrier>[];
    addTearDown(() async {
      for (final r in rooms) {
        await r.close();
      }
      for (final c in carriers) {
        await c.stop();
      }
    });
    Future<void> until(bool Function() ok, String what) async {
      for (var i = 0; i < 1000 && !ok(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(ok(), isTrue, reason: what);
    }

    for (var i = 0; i < 70; i++) {
      final keys = NetKeys.generate();
      final c = HubCarrier(url: memory.url, signer: KeysSigner(keys), retry: const Duration(milliseconds: 20), dial: memory.dial);
      carriers.add(c);
      await c.start();
      await until(() => c.takesRoomOne, 'the hub says it hands a packet to one');
      final r = HangoutRoom(channel: channel, route: HubVoiceRoute(c), name: 'Person $i', signer: KeysSigner(keys), store: MemoryHangoutStore());
      await r.open();
      rooms.add(r);
    }
    final last = rooms.last;
    await until(() => last.present.values.where((p) => p.name.startsWith('Person ')).length == 69, 'the 70th has every name: ${last.present.length} here');
    await until(() => rooms.first.present.length == 69, 'the first sees all 69 others');
  });
}
