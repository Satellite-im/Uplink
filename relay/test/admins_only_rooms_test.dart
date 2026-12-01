import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:test/test.dart';

/// Admins-only rooms (Matt, 2026-12-01: an admins-only voice space in a circle, then "make the relay enforce it too"):
/// the call's room is bound to the circle owner's key, and the hub lets in only the owner and the admins the owner
/// signed. A changed app with the space's seed still can't come into the call, or hear who is talking in it.

final _rnd = Random(7);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];
List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];

/// An install: a key, and connections to the hub signed with it.
class _Install {
  _Install() : scalar = _bytes(32) {
    key = P256.publicOf(scalar);
    id = Hub.nameOf(key);
  }
  final List<int> scalar;
  late final List<int> key;
  late final String id;
  bool closed = false;
  late WebSocket ws;
  final said = StreamController<Map>.broadcast();
  final frames = <List<int>>[];

  /// Signs in (or only looks, with [peek]); what the hub answers the hello with.
  /// The same identity on another device ([device] names it in the hello).
  _Install.copyOf(_Install other)
      : scalar = other.scalar,
        key = other.key,
        id = other.id;

  Future<Map> connect(String url, {bool peek = false, String? device}) async {
    final socket = await WebSocket.connect(url);
    if (!peek) ws = socket;
    socket.done.then((_) => closed = true);
    final first = Completer<Map>(), hello = Completer<Map>();
    socket.listen((d) {
      if (d is List<int>) {
        frames.add(d);
        return;
      }
      final m = jsonDecode(d as String) as Map;
      if (!first.isCompleted) {
        first.complete(m);
      } else if (!hello.isCompleted) {
        hello.complete(m);
      } else {
        said.add(m);
      }
    });
    final nonce = _unhex((await first.future)['hello'] as String);
    final sig = P256.sign(scalar, [...utf8.encode(Hub.greeting), ...nonce], _bytes(32));
    socket.add(jsonEncode({'id': id, 'key': base64Encode(key), 'sig': base64Encode(sig), if (peek) 'peek': true, 'device': ?device}));
    return hello.future.timeout(const Duration(seconds: 5));
  }

  /// A packet to [to], as the app's hub route sends one: [1][seq][to][the packet].
  void sendTo(_Install to, List<int> packet) {
    final seq = ByteData(4)..setUint32(0, _rnd.nextInt(1 << 30));
    ws.add(Uint8List.fromList([Hub.toPeer, ...seq.buffer.asUint8List(), ..._unhex(to.id), ...packet]));
  }
}


Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 200));

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
final _token = 'cd' * 32;
final _base = 'a1' * 16;

void main() {
  late Relay relay;
  late Hub hub;
  late String url;

  setUp(() async {
    hub = Hub();
    relay = Relay(hub: hub);
    url = 'ws://127.0.0.1:${await relay.start(port: 0)}/hub';
  });
  tearDown(() => relay.stop());

  Map<String, Object?> grants(_Install owner, int gv, List<_Install> admins) {
    final o = _hex(owner.key);
    final g = {for (final a in admins) a.id: _hex(P256.sign(owner.scalar, Hub.grantMessage(o, a.id), _bytes(32)))};
    return {'gv': gv, 'g': g, 'gs': _hex(P256.sign(owner.scalar, Hub.grantsMessage(o, gv, g), _bytes(32)))};
  }

  String roomOf(_Install owner) => Hub.adminsOnlyName(_unhex(_base), owner.key);
  Map<String, Object?> anchor(_Install owner, Map<String, Object?> g) => {'base': _base, 'owner': _hex(owner.key), 'only': true, ...g};

  Future<Map> join(_Install who, String room, Map<String, Object?>? ro) async {
    final answer = who.said.stream.firstWhere((m) => m['room'] == room && m.containsKey('ok'));
    who.ws.add(jsonEncode({'join': room, 'token': _token, 'ro': ?ro}));
    return answer.timeout(const Duration(seconds: 3));
  }

  test('the hub says it keeps admins-only rooms', () async {
    expect((await _helloOf(url))['adm'], isTrue);
  });

  test('only the owner and the admins they signed come in; a member is refused, by any way of asking', () async {
    final owner = _Install(), admin = _Install(), member = _Install();
    final room = roomOf(owner);
    final g = grants(owner, 1, [admin]);
    for (final i in [owner, admin, member]) {
      await i.connect(url);
    }
    expect((await join(admin, room, anchor(owner, g)))['ok'], isTrue, reason: 'an admin first, the room made');
    expect((await join(owner, room, anchor(owner, g)))['ok'], isTrue);
    // A member with the list as it is, with a list of their own making, with none, and asking for it as read-only.
    final refused = await join(member, room, anchor(owner, g));
    expect(refused['ok'], isFalse);
    expect(refused['err'], 'admins only');
    final forged = {'gv': 2, 'g': {member.id: 'ab' * 64}, 'gs': 'cd' * 64};
    expect((await join(member, room, anchor(owner, forged)))['err'], 'admins only', reason: 'a list not the owner\'s');
    expect((await join(member, room, {'base': _base, 'owner': _hex(owner.key), ...g}))['err'], 'bad anchor', reason: 'not a read-only room');
    expect(hub.membersOfAdminsOnly(room), {owner.id, admin.id});
    // Without any anchor it is an ordinary room of that name, apart: nobody there, and nothing from the call.
    expect((await join(member, room, null))['members'], isEmpty);
    owner.ws.add(Uint8List.fromList([Hub.toRoom, ..._unhex(room), 5, 5, 5]));
    await _settle();
    expect(member.frames, isEmpty);
    expect(admin.frames, isNotEmpty);
  });

  test('a member refused at an empty room leaves no room behind for them to have made', () async {
    final owner = _Install(), member = _Install();
    final room = roomOf(owner);
    await member.connect(url);
    expect((await join(member, room, anchor(owner, grants(owner, 1, const []))))['err'], 'admins only');
    expect(hub.membersOfAdminsOnly(room), isNull);
  });

  test('who is in it is seen by a look, as any call\'s is', () async {
    final owner = _Install(), member = _Install();
    final room = roomOf(owner);
    await owner.connect(url);
    await member.connect(url);
    expect((await join(owner, room, anchor(owner, grants(owner, 1, const []))))['ok'], isTrue);
    final looked = member.said.stream.firstWhere((m) => m['room'] == room && m['look'] is List);
    member.ws.add(jsonEncode({'look': room, 'token': _token}));
    expect((await looked.timeout(const Duration(seconds: 3)))['look'], [owner.id]);
  });

  test('an admin taken away by a newer list is put out of the call, and not let back', () async {
    final owner = _Install(), admin = _Install();
    final room = roomOf(owner);
    await owner.connect(url);
    await admin.connect(url);
    expect((await join(admin, room, anchor(owner, grants(owner, 1, [admin]))))['ok'], isTrue);
    expect((await join(owner, room, anchor(owner, grants(owner, 1, [admin]))))['ok'], isTrue);
    final out = admin.said.stream.firstWhere((m) => m['room'] == room && m['out'] != null);
    final went = owner.said.stream.firstWhere((m) => m['room'] == room && m['went'] == admin.id);
    owner.ws.add(jsonEncode({'anchor': room, ...grants(owner, 2, const [])}));
    await out.timeout(const Duration(seconds: 3));
    await went.timeout(const Duration(seconds: 3));
    expect(hub.membersOfAdminsOnly(room), {owner.id});
    expect((await join(admin, room, anchor(owner, grants(owner, 1, [admin]))))['err'], 'admins only', reason: 'the older list is passed over');
  });
}

/// The hub's first word, before signing in.
Future<Map> _helloOf(String url) async {
  final socket = await WebSocket.connect(url);
  final first = await socket.first;
  await socket.close();
  return jsonDecode(first as String) as Map;
}
