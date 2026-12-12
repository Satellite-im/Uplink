// The fixes of the audit of 2026-12-11 in the hub, its doors and the held store (reader A's findings: M9 to M15, L9 to
// L15, the preview's header and L23's file modes). Each test fails on the relay as it was audited (7e79d33, and main
// at 0fc90ea). Everything here talks to a hub or relay started in this process on 127.0.0.1, and to nothing else.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/held_store.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/peek.dart';
import 'package:ghost_relay/pushes.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/ws_door.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

final _rnd = Random(1211);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];
List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];
String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
String _name() => _hex(_bytes(16));
String _token() => _hex(_bytes(32));

/// One install of the app, as the hub sees it: a key, and a connection signed in with it.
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
  final all = <Map>[];
  final frames = <List<int>>[];
  late Map hello;
  int? closeCode;
  final closed = Completer<void>();

  /// Signs in at [url]. [from]: the address the proxy in front says it came from (each its own place).
  Future<Map> connect(String url, {bool one = true, String? device, String? mode, String? from}) async {
    final socket = await WebSocket.connect(url, headers: {'x-forwarded-for': ?from});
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
        all.add(m);
        said.add(m);
      }
    }, onDone: () {
      closeCode = socket.closeCode;
      if (!closed.isCompleted) closed.complete();
    });
    hello = await first.future;
    final nonce = _unhex(hello['hello'] as String);
    final sig = P256.sign(scalar, [...utf8.encode(Hub.greeting), ...nonce], _bytes(32));
    socket.add(jsonEncode({'id': id, 'key': base64Encode(key), 'sig': base64Encode(sig), if (one) 'one': true, 'device': ?device, 'mode': ?mode}));
    return answered.future.timeout(const Duration(seconds: 60));
  }

  Future<Map> join(String room, String token, {Map? ro, int? after}) {
    final answer = said.stream.firstWhere((m) => m['room'] == room && m.containsKey('ok'));
    ws.add(jsonEncode({'join': room, 'token': token, 'ro': ?ro, 'after': ?after}));
    return answer.timeout(const Duration(seconds: 60));
  }

  /// A packet to [to], and what the hub answered it (`ack` or `nak`).
  Future<Map> send(String to, List<int> packet, {int seq = 1}) {
    final answer = said.stream.firstWhere((m) => m['ack'] == seq || m['nak'] == seq);
    ws.add(Uint8List.fromList([Hub.toPeer, ...(ByteData(4)..setUint32(0, seq)).buffer.asUint8List(), ..._unhex(to), ...packet]));
    return answer.timeout(const Duration(seconds: 60));
  }

  void kept(String room, List<int> packet) => ws.add(Uint8List.fromList([Hub.toRoomKept, ..._unhex(room), ...packet]));
  void react(String room, List<int> packet) => ws.add(Uint8List.fromList([Hub.toRoomReaction, ..._unhex(room), ...packet]));

  /// Waits until the hub has read everything sent before this.
  Future<void> ping() async {
    final n = _rnd.nextInt(1 << 30);
    final answer = said.stream.firstWhere((m) => m['pong'] == n);
    ws.add(jsonEncode({'ping': n}));
    await answer.timeout(const Duration(minutes: 5));
  }

  /// Waits until [n] packets have come.
  Future<void> got(int n) async {
    for (var i = 0; i < 3000 && frames.length < n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(frames.length, greaterThanOrEqualTo(n));
  }
}

/// A packet held for someone as another relay's copy of it is ([Hub.holdCopy]): `[1][from][the packet]`.
Uint8List _mailFrame(List<int> from, List<int> packet) => Uint8List.fromList([Hub.toPeer, ...from, ...packet]);

/// A room's packet as another relay's copy of it is ([Hub.keepCopy]): `[2][the room][from][the packet]`.
Uint8List _roomFrame(String room, List<int> from, List<int> packet) => Uint8List.fromList([Hub.toRoom, ..._unhex(room), ...from, ...packet]);

/// Accounts that note the place each thing said to them came with.
class _SeesPlace extends Accounts {
  _SeesPlace({required super.handles, required super.moves, required super.now});
  final places = <String>[];

  @override
  Future<void> said(String id, Map said, void Function(Map<String, Object?>) tell, {String device = '', String place = ''}) {
    places.add(place);
    return super.said(id, said, tell, device: device, place: place);
  }
}

void main() {
  Relay? relay;
  late String url;
  late int port;
  late Directory tmp;

  Future<Hub> start(Hub hub) async {
    relay = Relay(hub: hub);
    port = await relay!.start(port: 0);
    url = 'ws://127.0.0.1:$port/hub';
    return hub;
  }

  setUp(() => tmp = Directory.systemTemp.createTempSync('audit-fix-a'));

  tearDown(() async {
    await relay?.stop();
    relay = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  // ------------------------------------------------------------------------------------------------------------------
  // M13. What is kept is on disk; memory keeps a few words about each (Matt: "Keep packets on disk").
  group('M13', () {
    test('with the store on, nothing held or kept stays in memory; each is handed over from the disk exactly as it came, in order', () async {
      final hub = await start(Hub(dataDir: tmp, keepHeld: true));
      final ana = _Install(), ben = _Install(), cy = _Install();
      await ana.connect(url);
      final room = _name(), token = _token();
      await ana.join(room, token);
      // Seventeen megabytes between them: past one segment of the store (8 MB), so reading crosses files.
      // (140 held: one sender's share of a mailbox of 8 MB is 6.)
      final mail = [for (var i = 0; i < 140; i++) _bytes(40000 + i)], posts = [for (var i = 0; i < 300; i++) _bytes(40000 + i)];
      for (var i = 0; i < 300; i++) {
        if (i < 140) expect((await ana.send(ben.id, mail[i], seq: i + 1))['here'], false);
        ana.kept(room, posts[i]);
      }
      await ana.ping();
      expect([hub.heldCount, hub.keptIn(room)], [140, 300]);
      expect(hub.inMemoryAlone, 0, reason: 'the store has them: the hub keeps none of their bytes');
      hub.heldStore!.flushNow();

      expect((await ben.connect(url))['held'], 140);
      await ben.got(140);
      for (var i = 0; i < 140; i++) {
        expect(ben.frames[i].sublist(17), mail[i], reason: 'held packet $i, as it was sent');
      }
      expect(hub.heldCount, 0);
      await cy.connect(url);
      await cy.join(room, token, after: 0);
      await cy.got(300);
      for (var i = 0; i < 300; i++) {
        expect(cy.frames[i].sublist(33), posts[i], reason: 'kept packet $i, as it was sent');
      }
      expect(hub.keptIn(room), 300, reason: 'a room keeps what it hands over');
    });

    test('a start reads what is known of each packet and none of the packets; they are handed over from the disk after it', () async {
      var hub = Hub(dataDir: tmp, keepHeld: true)..start();
      final to = _name(), room = _name(), hash = _token();
      final from = _bytes(16);
      final mail = [for (var i = 0; i < 200; i++) _bytes(30000)], posts = [for (var i = 0; i < 200; i++) _bytes(30000)];
      final at = DateTime.now().subtract(const Duration(hours: 1));
      for (var i = 0; i < 200; i++) {
        // From many senders: no one of them past their share of the mailbox.
        expect(hub.holdCopy(to, _mailFrame(i.isEven ? from : _bytes(16), mail[i])), isTrue);
        expect(hub.keepCopy(room, hash, _roomFrame(room, from, posts[i]), at.add(Duration(seconds: i))), isTrue);
      }
      hub.stop();

      hub = await start(Hub(dataDir: tmp, keepHeld: true));
      expect([hub.heldCount, hub.heldFor(to), hub.keptIn(room)], [200, 200, 200]);
      expect(hub.inMemoryAlone, 0, reason: 'six megabytes of each on disk, none of it read into memory by the start');
      expect(hub.holding, 200 * (30017 + Hub.heldOverhead), reason: 'counted as before');
      expect(hub.keptByRoom()[room], 200 * 30033);
    });

    test('the most packets there may be, held and kept, are all on disk: memory keeps a note of each and none of their bytes', () async {
      // (Measured apart, compiled as the relay is: with 250,000 held and 250,000 kept the whole process stood at 106 MB,
      // and with 240 MB of rooms' history at 65 MB; as audited the second alone was 240 MB and the process besides.)
      final hub = Hub(dataDir: tmp, keepHeld: true)..start();
      final hash = _token(), at = DateTime.now().subtract(const Duration(hours: 1));
      final people = [for (var i = 0; i < 125; i++) _name()], rooms = [for (var i = 0; i < 50; i++) _name()];
      final from = [for (var i = 0; i < 16; i++) _bytes(16)];
      final packet = _bytes(48);
      for (var i = 0; i < 250000; i++) {
        if (!hub.holdCopy(people[i % 125], _mailFrame(from[(i ~/ 125) % 16], packet))) fail('held packet $i refused');
        if (!hub.keepCopy(rooms[i % 50], hash, _roomFrame(rooms[i % 50], from[0], packet), at)) fail('kept packet $i refused');
        if (i % 5000 == 0) await Future<void>.delayed(Duration.zero);
      }
      expect([hub.heldCount, hub.keptCount], [250000, 250000]);
      expect(hub.inMemoryAlone, 0);
      expect(hub.holdCopy(_name(), _mailFrame(from[0], packet)), isFalse, reason: 'past the most held: full, as ever');
      hub.stop();
    }, timeout: const Timeout(Duration(minutes: 20)));

    test('past the most packets there may be, a held packet is refused as ever and the largest room loses its oldest', () {
      final hub = Hub(mailMost: 40, keptMost: 60, keptRoomsMost: 5)..start();
      final from = _bytes(16), hash = _token(), at = DateTime.now().subtract(const Duration(hours: 1));
      for (var i = 0; i < 40; i++) {
        expect(hub.holdCopy(_name(), _mailFrame(from, _bytes(10))), isTrue);
      }
      expect(hub.holdCopy(_name(), _mailFrame(from, _bytes(10))), isFalse, reason: 'full');
      final big = _name(), small = _name();
      for (var i = 0; i < 5; i++) {
        hub.keepCopy(small, hash, _roomFrame(small, from, _bytes(10)), at);
      }
      for (var i = 0; i < 80; i++) {
        hub.keepCopy(big, hash, _roomFrame(big, from, _bytes(10)), at);
      }
      expect(hub.keptCount, lessThanOrEqualTo(60));
      expect(hub.keptIn(small), 5, reason: 'the small room keeps all of its own');
      // Five rooms keep something at the most: a sixth is not kept, and nothing of the others goes for it.
      for (var i = 0; i < 6; i++) {
        final r = _name();
        hub.keepCopy(r, hash, _roomFrame(r, from, _bytes(10)), at);
      }
      expect(hub.keptByRoom().length, 5);
      expect(hub.keptIn(small), 5);
      hub.stop();
    });

    test('with no store, what is in memory alone has a limit of its own: a held packet past it is refused, a room\'s oldest go', () async {
      final hub = await start(Hub(memoryMost: 1 << 20));
      final ana = _Install();
      await ana.connect(url);
      final room = _name(), token = _token();
      await ana.join(room, token);
      var acked = 0, full = 0;
      for (var i = 0; i < 30; i++) {
        final a = await ana.send(_name(), _bytes(40000), seq: i + 1);
        a.containsKey('ack') ? acked++ : full++;
        if (a.containsKey('nak')) expect(a['err'], 'full');
        ana.kept(room, _bytes(40000));
      }
      await ana.ping();
      expect([acked, full], [13, 17], reason: 'thirteen of 40 KB fit in half a megabyte');
      expect(hub.keptIn(room), 13);
      expect(hub.inMemoryAlone, lessThanOrEqualTo(1 << 20));
    });

    test('the store reads back what was written through a rewrite of its old segments, and a build from before reads its files', () async {
      final dir = Directory('${tmp.path}/held');
      final store = HeldStore(dir, segmentBytes: 16 << 10, slack: 32 << 10, flushEvery: const Duration(milliseconds: 1))..load();
      final at = DateTime.now();
      final frames = <int, Uint8List>{};
      for (var i = 0; i < 400; i++) {
        final f = Uint8List.fromList(_bytes(200 + i));
        frames[i.isEven ? store.addMail('ab' * 16, at, null, f) : store.addKept('cd' * 16, 'ef' * 32, at, f)] = f;
      }
      // Read before anything is written, then after; most dropped, so old segments are written again.
      expect(store.read(frames.keys), frames);
      store.flushNow();
      expect(store.read(frames.keys), frames);
      for (final seq in frames.keys.toList()) {
        if (seq % 7 != 0) {
          store.drop(seq);
          frames.remove(seq);
        }
      }
      for (var i = 0; i < 200 && !store.idle; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(store.live, frames.length);
      expect(store.read(frames.keys), frames, reason: 'each read from where it lies now');
      expect(store.read([999999]), isEmpty);
      store.close();

      // The files are what they were: read whole, with the packets, as the build before this one reads them.
      final old = HeldStore(dir).load();
      expect({for (final s in old) s.seq: s.frame}, frames);
      // And without the packets, one at a time, as the hub reads them now.
      final again = HeldStore(dir)..load(frames: false, items: false);
      final seen = <int, int>{};
      again.each((s) => seen[s.seq] = s.length);
      expect(seen, {for (final e in frames.entries) e.key: e.value.length});
      expect(again.read(frames.keys), frames);
    });
  });

  // ------------------------------------------------------------------------------------------------------------------
  test('M9 made-up admin lists are checked as far as a connection\'s allowance goes and no further; a good list is checked once and remembered', () async {
    var clock = DateTime(2026, 12, 11, 12);
    final hub = await start(Hub(now: () => clock));
    final owner = _Install(), admin = _Install();
    await owner.connect(url, from: '10.9.0.1');
    final base = _bytes(16), room = Hub.anchoredName(base, owner.key), ownerHex = _hex(owner.key);
    expect((await owner.join(room, _token(), ro: {'base': _hex(base), 'owner': ownerHex}))['ok'], isTrue);
    // Three lists of 200 names nobody has, each with 64 random bytes for a signature: 600 checks asked for, 400 allowed.
    for (var i = 0; i < 3; i++) {
      owner.ws.add(jsonEncode({'anchor': room, 'g': {for (var i = 0; i < 200; i++) _name(): _hex(_bytes(64))}}));
    }
    final grant = _hex(P256.sign(owner.scalar, Hub.grantMessage(ownerHex, admin.id), _bytes(32)));
    owner.ws.add(jsonEncode({'anchor': room, 'g': {admin.id: grant}}));
    await owner.ping();
    expect(hub.writersIn(room), isNot(contains(admin.id)), reason: 'the allowance is spent: nothing more is checked for this connection now');
    // A while on it has some again, and the good grant is taken; said again by anyone, it costs no check at all.
    clock = clock.add(const Duration(minutes: 2));
    owner.ws.add(jsonEncode({'anchor': room, 'g': {admin.id: grant}}));
    await owner.ping();
    expect(hub.writersIn(room), contains(admin.id));
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M10 a full store: the place that is filling it keeps no more, and with places unknown the room with the most bytes pays, never a small one', () async {
    final hub = await start(Hub(roomKeepBytes: 100000));
    final ana = _Install(), stranger = _Install();
    await ana.connect(url, from: '10.1.0.1');
    await stranger.connect(url, from: '10.1.0.2');
    final room = _name(), token = _token();
    await ana.join(room, token);
    for (var i = 0; i < 50; i++) {
      ana.kept(room, _bytes(100));
    }
    await ana.ping();
    expect(hub.keptIn(room), 50);
    // The stranger: three packets of 10 KB in each of forty rooms of their own, 1.2 MB where 100 KB is kept.
    for (var r = 0; r < 40; r++) {
      final own = _name();
      await stranger.join(own, _token());
      for (var i = 0; i < 3; i++) {
        stranger.kept(own, _bytes(10000));
      }
    }
    await stranger.ping();
    expect(hub.keptIn(room), 50, reason: 'the busiest room there is loses nothing to it');
    expect(hub.keptBytes, lessThanOrEqualTo(100000));

    // Places unknown (another relay's copies): the room with the most bytes loses its oldest, not the one with the most packets.
    final two = Hub(roomKeepBytes: 100000)..start();
    final from = _bytes(16), hash = _token(), at = DateTime.now().subtract(const Duration(minutes: 1));
    final small = _name(), big = _name();
    for (var i = 0; i < 50; i++) {
      two.keepCopy(small, hash, _roomFrame(small, from, _bytes(100)), at);
    }
    for (var i = 0; i < 12; i++) {
      two.keepCopy(big, hash, _roomFrame(big, from, _bytes(10000)), at);
    }
    expect(two.keptIn(small), 50);
    expect(two.keptIn(big), lessThan(12));
    two.stop();
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M11 one sender fills three quarters of a mailbox and one place a quarter of what is held; a friend\'s word is still kept', () async {
    final hub = await start(Hub(heldBytes: 400000));
    final stranger = _Install(), friend = _Install(), ben = _Install();
    await stranger.connect(url, from: '10.2.0.1');
    await friend.connect(url, from: '10.2.0.2');
    for (var i = 1; i <= 1600; i++) {
      stranger.ws.add(Uint8List.fromList([Hub.toPeer, ...(ByteData(4)..setUint32(0, i)).buffer.asUint8List(), ..._unhex(ben.id), 7]));
    }
    await stranger.ping();
    expect(stranger.all.where((m) => m.containsKey('ack')).length, lessThanOrEqualTo(1500));
    expect(stranger.all.where((m) => m['err'] == 'full'), isNotEmpty, reason: 'told what it always was');
    expect((await friend.send(ben.id, [1, 2, 3], seq: 5000))['ack'], 5000, reason: 'there is room for someone else');
    // And of everything held: the stranger's place is at its quarter (100,000 counted, each packet with its 256).
    expect((await stranger.send(_name(), _bytes(40000), seq: 6000)).containsKey('nak'), isTrue, reason: 'its place holds its share already');
    expect((await friend.send(_name(), _bytes(40000), seq: 6001))['ack'], 6001);
    expect(hub.holding, lessThanOrEqualTo(400000));
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M12 one connection is in 2,000 rooms at the most; the next is refused it, and someone else opens one', () async {
    await start(Hub());
    final greedy = _Install(), other = _Install();
    await greedy.connect(url);
    await other.connect(url);
    final token = _token();
    for (var i = 0; i < Hub.maxRoomsEach; i++) {
      greedy.ws.add(jsonEncode({'join': _name(), 'token': token}));
    }
    await greedy.ping();
    expect(greedy.all.where((m) => m['ok'] == true).length, Hub.maxRoomsEach);
    final last = await greedy.join(_name(), token);
    expect([last['ok'], last['err']], [false, 'full']);
    expect((await other.join(_name(), token))['ok'], isTrue);
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M14 connections dripping long messages are ended once the budget is full, and what is held is handed over', () async {
    var clock = DateTime(2026, 12, 11);
    final wire = WireBudget(most: 2 << 20, now: () => clock);
    final hub = await start(Hub(wire: wire));
    final away = _Install(), friend = _Install();
    await friend.connect(url);
    for (var i = 1; i <= 20; i++) {
      await friend.send(away.id, _bytes(1000), seq: i);
    }
    expect(hub.heldFor(away.id), 20);
    final drips = <Socket>[];
    addTearDown(() {
      for (final s in drips) {
        s.destroy();
      }
    });
    Uint8List frame(int op, List<int> payload, {int? declared}) {
      final n = declared ?? payload.length;
      final head = n < 126 ? [0x80 | op, 0x80 | n] : n < 65536 ? [0x80 | op, 0x80 | 126, n >> 8, n & 255] : [0x80 | op, 0x80 | 127, 0, 0, 0, 0, (n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255];
      return Uint8List.fromList([...head, 0, 0, 0, 0, ...payload]);
    }

    Future<void> until(bool Function() so) async {
      for (var i = 0; i < 1200 && !so(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(so(), isTrue);
    }

    // Six connections each begin a message that says it is a megabyte: 500 KB at once, then 17 KB a second, so none
    // is ever stalled and none holds a large share.
    const each = 500000, step = 17000, conns = 6;
    for (var i = 0; i < conns; i++) {
      final s = await Socket.connect(InternetAddress.loopbackIPv4, port);
      drips.add(s);
      s.listen((_) {}, onError: (_) {});
      unawaited(s.done.catchError((_) => s));
      s.write('GET /relay/${_name()} HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n');
      s.add(frame(1, utf8.encode(jsonEncode({'auth': _token(), 'role': 'phone'}))));
      s.add(frame(2, Uint8List(each), declared: 1 << 20));
    }
    await until(() => wire.used >= conns * each);
    expect((await away.connect(url))['held'], 20);
    for (var r = 1; r <= 8 && wire.ended == 0; r++) {
      for (final s in drips) {
        s.add(Uint8List(step));
      }
      await until(() => wire.used >= conns * (each + r * step) || wire.ended > 0);
      clock = clock.add(const Duration(seconds: 1));
      wire.sweep();
    }
    expect(wire.ended, greaterThan(0), reason: 'the messages that had been coming longest went, to make room');
    await away.got(20);
    expect(wire.used, lessThanOrEqualTo(wire.most));

    // And one place's unfinished messages together: past its share, the connection that takes it there is ended.
    final shared = WireBudget();
    final a = shared.open(() {}, place: '10.4.0.1'), b = shared.open(() {}, place: '10.4.0.1'), c = shared.open(() {}, place: '10.4.0.2');
    expect(a.incoming(shared.inShare - 1000), isTrue);
    expect(c.incoming(900000), isTrue, reason: 'another place');
    expect(b.incoming(2000), isFalse, reason: 'past the place\'s share');
    expect([a.gone, b.gone, c.gone], [false, true, false]);
    expect(shared.inFrom('10.4.0.1'), shared.inShare - 1000);
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M15 a refused connection\'s further hellos are not read; a place has a quarter of the connections; its bad hellos are counted', () async {
    final hub = await start(Hub(maxConnections: 8));
    // Twenty hellos that don't check out, sent in one go on one connection: one is looked at.
    final bad = _Install();
    final ws = await WebSocket.connect(url, headers: {'x-forwarded-for': '10.5.0.1'});
    final done = Completer<void>();
    var first = true;
    ws.listen((d) {
      if (!first) return;
      first = false;
      for (var i = 0; i < 20; i++) {
        ws.add(jsonEncode({'id': bad.id, 'key': base64Encode(bad.key), 'sig': base64Encode(_bytes(64))}));
      }
    }, onDone: done.complete);
    await done.future.timeout(const Duration(minutes: 2));
    expect(ws.closeCode, 4400);
    expect(hub.helloFails('10.5.0.1'), 1, reason: 'twenty were checked, one after another, as audited');

    // Two connections from one place where eight may be open; a third is refused, and another place comes in.
    final one = _Install(), two = _Install(), three = _Install(), elsewhere = _Install();
    await one.connect(url, from: '10.5.0.2');
    await two.connect(url, from: '10.5.0.2');
    final refused = await WebSocket.connect(url, headers: {'x-forwarded-for': '10.5.0.2'});
    final closed = Completer<void>();
    refused.listen((_) {}, onDone: closed.complete);
    await closed.future.timeout(const Duration(minutes: 2));
    expect(refused.closeCode, 4503);
    expect((await elsewhere.connect(url, from: '10.5.0.3'))['ok'], isTrue);
    await one.ws.close();
    for (var i = 0; i < 100 && hub.connected > 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect((await three.connect(url, from: '10.5.0.2'))['ok'], isTrue, reason: 'once one of its own has gone');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('M15 a place that sent many bad hellos has its next ones checked a little apart; they are still let in, and elsewhere nobody waits', () async {
    var clock = DateTime(2026, 12, 11, 12);
    final hub = await start(Hub(now: () => clock));
    for (var i = 0; i < 35; i++) {
      final bad = _Install();
      final ws = await WebSocket.connect(url, headers: {'x-forwarded-for': '10.6.0.1'});
      final done = Completer<void>();
      var first = true;
      ws.listen((d) {
        if (!first) return;
        first = false;
        ws.add(jsonEncode({'id': bad.id, 'key': base64Encode(bad.key), 'sig': base64Encode(_bytes(64))}));
      }, onDone: done.complete);
      await done.future.timeout(const Duration(minutes: 2));
    }
    expect(hub.helloFails('10.6.0.1'), 35);
    expect((await _Install().connect(url, from: '10.6.0.1'))['ok'], isTrue, reason: 'someone honest at that place signs in, after their turn');
    expect((await _Install().connect(url, from: '10.6.0.2'))['ok'], isTrue);
    clock = clock.add(const Duration(minutes: 5));
    expect((await _Install().connect(url, from: '10.6.0.1'))['ok'], isTrue);
    expect(hub.helloFails('10.6.0.1'), 0, reason: 'forgotten with time');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('L9 an empty room is still its token\'s: one who knows only its name is refused, its members come back, and what it kept is there', () async {
    final hub = await start(Hub());
    final member = _Install(), squatter = _Install(), back = _Install();
    final room = _name(), token = _token();
    await member.connect(url);
    await member.join(room, token);
    for (var i = 0; i < 5; i++) {
      member.kept(room, [i, i, i]);
    }
    await member.ping();
    await member.ws.close();
    await member.closed.future;
    await squatter.connect(url);
    final taken = await squatter.join(room, _token());
    expect([taken['ok'], taken['err']], [false, 'refused']);
    await back.connect(url);
    expect((await back.join(room, token, after: 0))['ok'], isTrue);
    await back.got(5);
    expect(hub.keptIn(room), 5);
    // A room that keeps nothing (a call's) is remembered a day after it empties.
    final call = _name();
    await back.join(call, token);
    back.ws.add(jsonEncode({'leave': call}));
    await back.ping();
    expect((await squatter.join(call, _token()))['ok'], isFalse);
    expect((await back.join(call, token))['ok'], isTrue);
  });

  test('L10 reactions put out reactions, never posts: 5,000 of them leave a room\'s posts where they were', () async {
    final hub = await start(Hub());
    final owner = _Install(), reader = _Install(), later = _Install();
    final room = _name(), token = _token();
    await owner.connect(url);
    await reader.connect(url);
    await owner.join(room, token);
    await reader.join(room, token);
    for (var i = 0; i < 10; i++) {
      owner.kept(room, [1, 2, 3, i]);
    }
    await owner.ping();
    for (var i = 0; i < 5000; i++) {
      reader.react(room, [9, i & 255]);
    }
    await reader.ping();
    expect(hub.keptIn(room), 10 + Hub.roomKeepFrames ~/ 2);
    await later.connect(url);
    await later.join(room, token, after: 0);
    await later.got(10);
    expect([for (final f in later.frames.take(10)) f[0]], List.filled(10, Hub.toRoom), reason: 'the owner\'s ten posts, first as they came');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('L11 a packet to someone invisible is answered as kept for them, and handed to them all the same', () async {
    await start(Hub());
    final hidden = _Install(), other = _Install();
    await hidden.connect(url, mode: 'invisible');
    await other.connect(url);
    expect(await other.send(hidden.id, [4, 5, 6]), {'ack': 1, 'here': false});
    await hidden.got(1);
    expect(hidden.frames.single.sublist(17), [4, 5, 6]);
  });

  test('L13 an install keeps eight devices\' tokens at the most, and the file is its owner\'s alone to read', () {
    final pushes = Pushes(dataDir: tmp);
    final id = _name();
    for (var i = 0; i < 60; i++) {
      pushes.said(id, {'apns': _hex(_bytes(32))}, device: 'made-up-$i');
    }
    expect(pushes.registered, Pushes.devicesMost);
    pushes.flush();
    expect(Pushes(dataDir: tmp).registered, Pushes.devicesMost);
    if (!Platform.isWindows) expect(FileStat.statSync('${tmp.path}/pushes.json').mode & 0x1ff, 0x180);
  });

  test('L14 a channel only one end was ever in is not written down or kept; a pairing\'s own is', () async {
    var r = Relay(dataDir: tmp);
    var p = await r.start(port: 0);
    Future<WebSocket> end(String channel, String token, String role) async {
      final ws = await WebSocket.connect('ws://127.0.0.1:$p/relay/$channel');
      final ok = Completer<Map>();
      ws.listen((d) {
        if (d is String && !ok.isCompleted) ok.complete(jsonDecode(d) as Map);
      }, onDone: () {
        if (!ok.isCompleted) ok.complete({'ok': false, 'code': ws.closeCode});
      });
      ws.add(jsonEncode({'auth': token, 'role': role}));
      expect((await ok.future.timeout(const Duration(minutes: 1)))['ok'], isTrue);
      return ws;
    }

    final lonely = [for (var i = 0; i < 30; i++) _name()], paired = _name(), token = _token();
    for (final c in lonely) {
      await (await end(c, _token(), 'phone')).close();
    }
    final phone = await end(paired, token, 'phone'), desk = await end(paired, token, 'desk');
    await phone.close();
    await desk.close();
    await r.stop();
    final file = File('${tmp.path}/channels.json').readAsStringSync();
    expect(file, contains(paired));
    for (final c in lonely) {
      expect(file, isNot(contains(c)));
    }
    if (!Platform.isWindows) expect(FileStat.statSync('${tmp.path}/channels.json').mode & 0x1ff, 0x180, reason: 'L23');
    r = Relay(dataDir: tmp);
    p = await r.start(port: 0);
    expect(r.channelCount, 1);
    await r.stop();
  });

  test('the preview door answers a request with two X-Forwarded-For lines, and L23: the held store\'s files are their owner\'s alone', () async {
    final r = Relay(peek: Peek(lookup: (_) async => const []));
    final p = await r.start(port: 0);
    addTearDown(r.stop);
    final s = await Socket.connect(InternetAddress.loopbackIPv4, p);
    final got = s.cast<List<int>>().transform(latin1.decoder).join();
    s.write('GET /peek?u=https%3A%2F%2Fnowhere.invalid%2F HTTP/1.1\r\nHost: 127.0.0.1\r\nX-Forwarded-For: 1.2.3.4\r\nX-Forwarded-For: 5.6.7.8\r\nConnection: close\r\n\r\n');
    await s.flush();
    expect((await got.timeout(const Duration(minutes: 1))).split('\r\n').first, contains('502'), reason: 'answered (nothing is at that name), where it threw and was never answered');

    final hub = Hub(dataDir: tmp, keepHeld: true)..start();
    hub.holdCopy(_name(), _mailFrame(_bytes(16), [1]));
    hub.stop();
    if (!Platform.isWindows) {
      final files = Directory('${tmp.path}/held').listSync().whereType<File>().toList();
      expect(files, isNotEmpty);
      for (final f in files) {
        expect(f.statSync().mode & 0x1ff, 0x180, reason: f.path);
      }
    }
  });

  // The place a connection is counted by, end to end: someone on an edge relay, whose rooms and account are on the
  // rooms' relay, is counted there by the edge relay's name and its mark of their address, never the address itself.
  test('a guest on an edge relay reaches the rooms\' relay\'s accounts with a place of the relay it is on and sixteen hex digits', () async {
    final net = FakeNet();
    final urls = ['wss://main.test/hub', 'wss://edge.test/hub'];
    final main = TestRelay(net, 'main.test', seed: 1, keep: urls);
    final edge = TestRelay(net, 'edge.test', seed: 2, keep: urls, roomHome: main.url);
    // The rooms' relay's hub, with accounts that say what they were told (it takes the federation's guests as it is made).
    final seen = _SeesPlace(handles: main.handles, moves: main.moves, now: net.now);
    Hub(now: net.now, handles: main.handles, accounts: seen, federation: main.fed, moves: main.moves);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    final someone = Install();
    expect((await someone.signIn(edge, from: '203.0.113.5'))['ok'], isTrue);
    await net.settle();
    someone.say({'dir': 'acct-find', 'h': 'ab' * 32});
    await net.settle();
    expect(seen.places, hasLength(1));
    expect(seen.places.single, matches(RegExp('^${RegExp.escape(edge.id)}\\|[0-9a-f]{16}\$')));
    expect(seen.places.single, '${edge.id}|${edge.fed.placeMark('203.0.113.5')}');
    expect(seen.places.single, isNot(contains('203.0.113')));
  });
}
