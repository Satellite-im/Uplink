import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:test/test.dart';

/// Rooms of hundreds (Matt, 2026-12-09: "Can we set the max connections in one room to a much higher number safely? Some
/// servers can easily have 500+ users online at once"): an app that greets a newcomer alone ([Hub.toRoomOne]) says so
/// signing in (`one`) and comes into a room of up to [Hub.roomMost]; one from before comes in only below [Hub.maxRoom].

final _rnd = Random(9);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];
List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];
String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

class _Install {
  _Install() : scalar = _bytes(32) {
    key = P256.publicOf(scalar);
    id = Hub.nameOf(key);
  }
  final List<int> scalar;
  late final List<int> key;
  late final String id;
  late WebSocket ws;
  final said = StreamController<Map>.broadcast();
  final frames = <List<int>>[];
  late Map hello;

  Future<Map> connect(String url, {bool one = false}) async {
    final socket = await WebSocket.connect(url);
    ws = socket;
    final first = Completer<Map>(), answered = Completer<Map>();
    socket.listen((d) {
      if (d is List<int>) {
        frames.add(d);
        return;
      }
      final m = jsonDecode(d as String) as Map;
      if (!first.isCompleted) {
        first.complete(m);
      } else if (!answered.isCompleted) {
        answered.complete(m);
      } else {
        said.add(m);
      }
    });
    hello = await first.future;
    final nonce = _unhex(hello['hello'] as String);
    final sig = P256.sign(scalar, [...utf8.encode(Hub.greeting), ...nonce], _bytes(32));
    socket.add(jsonEncode({'id': id, 'key': base64Encode(key), 'sig': base64Encode(sig), if (one) 'one': true}));
    return answered.future.timeout(const Duration(seconds: 5));
  }

  Future<Map> join(String room) {
    final answer = said.stream.firstWhere((m) => m['room'] == room && m.containsKey('ok'));
    ws.add(jsonEncode({'join': room, 'token': _token}));
    return answer.timeout(const Duration(seconds: 5));
  }
}

final _token = 'cd' * 32;
final _room = 'ab' * 16;
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 200));

void main() {
  late Relay relay;
  late String url;

  Future<void> start({int roomMost = 500}) async {
    relay = Relay(hub: Hub(roomMost: roomMost));
    url = 'ws://127.0.0.1:${await relay.start(port: 0)}/hub';
  }

  tearDown(() => relay.stop());

  test('the hub says it greets one; an app that says so comes into a room past 64, one from before does not', () async {
    await start(roomMost: 70);
    final first = _Install();
    await first.connect(url, one: true);
    expect(first.hello['one'], isTrue);
    expect((await first.join(_room))['ok'], isTrue);
    // Up to 64 together, the old way and the new.
    for (var i = 1; i < Hub.maxRoom; i++) {
      final x = _Install();
      await x.connect(url, one: i.isEven);
      expect((await x.join(_room))['ok'], isTrue, reason: 'number ${i + 1}');
    }
    final old = _Install();
    await old.connect(url);
    final refused = await old.join(_room);
    expect(refused['ok'], isFalse);
    expect(refused['err'], 'full');
    // Those that greet one come in up to roomMost.
    for (var i = Hub.maxRoom; i < 70; i++) {
      final x = _Install();
      await x.connect(url, one: true);
      expect((await x.join(_room))['ok'], isTrue, reason: 'number ${i + 1}');
    }
    final past = _Install();
    await past.connect(url, one: true);
    expect((await past.join(_room))['err'], 'full');
  });

  test('a packet to one in the room reaches only that one, as anything said in the room does', () async {
    await start();
    final a = _Install(), b = _Install(), c = _Install();
    for (final x in [a, b, c]) {
      await x.connect(url, one: true);
      await x.join(_room);
    }
    await _settle();
    for (final x in [a, b, c]) {
      x.frames.clear();
    }
    a.ws.add(Uint8List.fromList([Hub.toRoomOne, ..._unhex(_room), ..._unhex(b.id), 1, 2, 3]));
    await _settle();
    expect(b.frames, hasLength(1));
    expect(b.frames.single, [Hub.toRoom, ..._unhex(_room), ..._unhex(a.id), 1, 2, 3]);
    expect(c.frames, isEmpty);
    expect(a.frames, isEmpty);
    // To one not in the room: nobody.
    a.ws.add(Uint8List.fromList([Hub.toRoomOne, ..._unhex(_room), ..._unhex(_hex(_bytes(16))), 4]));
    await _settle();
    expect(b.frames, hasLength(1));
    expect(c.frames, isEmpty);
  });
}
