import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/lora/lora_carrier.dart';
import 'package:ghost_messaging/net/lora/mesh_link_io.dart';
import 'package:ghost_messaging/net/lora/meshtastic_wire.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

/// The LoRa route (lib/net/lora, docs/LORA.md): Meshtastic's frames and messages, and Uplink texts crossing a mesh of
/// stand-in boards, sealed, in pieces where they are long, answered.

/// A mesh of stand-in Meshtastic boards: what one board's app writes is read as a board reads it, and handed to the
/// other boards on the air as a board's app would be handed it.
class FakeMesh {
  final boards = <FakeBoard>[];
  final aired = <MeshPacket>[];
  FakeBoard board(int node) {
    final b = FakeBoard(this, node);
    boards.add(b);
    return b;
  }

  void air(FakeBoard from, MeshPacket p) {
    aired.add(p);
    for (final b in boards) {
      if (b == from || !b.isOpen) continue;
      if (p.to != MeshWire.broadcast && p.to != b.node) continue;
      b.hear(MeshWire.fromRadioPacket(from: from.node, to: p.to, payload: p.payload, port: p.port, channel: p.channel, id: p.id));
    }
    // The mesh's ack for a packet sent to one board that asked for one.
    if (p.wantAck && p.to != MeshWire.broadcast && boards.any((b) => b.node == p.to && b.isOpen)) {
      from.hear(MeshWire.fromRadioPacket(from: p.to, to: from.node, payload: const [], port: MeshWire.portRouting, requestId: p.id));
    }
  }

  /// What a board does with a packet for one board whose public key it doesn't hold: refuses it, and says so
  /// (Routing{error_reason: PKI_SEND_FAIL_PUBLIC_KEY}), as a real board did on 2026-12-01.
  void refuse(FakeBoard from, MeshPacket p) {
    from.hear(MeshWire.fromRadioPacket(from: from.node, to: from.node, payload: const [3 << 3, 39], port: MeshWire.portRouting, requestId: p.id));
  }
}

/// One board, as its client API: answers want_config with its node number, airs what it is given.
class FakeBoard implements MeshLink {
  FakeBoard(this.mesh, this.node);
  final FakeMesh mesh;
  final int node;
  bool isOpen = false;
  bool refuse = false;
  bool silent = false;

  /// It holds no other board's public key: a packet for one board alone is refused.
  bool noKeys = false;
  final _framer = MeshFramer();
  StreamController<List<int>> _out = StreamController.broadcast();

  @override
  String get label => 'fake:${LoraCarrier.nodeName(node)}';
  @override
  Future<void> open() async {
    if (refuse) throw StateError('connection refused');
    _out = StreamController.broadcast();
    isOpen = true;
  }

  @override
  Future<void> close() async {
    isOpen = false;
    await _out.close();
  }

  @override
  Stream<List<int>> get bytes => _out.stream;

  /// The board writes [message] to its app, with a line of its log before it as a real board does.
  void hear(List<int> message) {
    if (!isOpen) return;
    _out.add([...utf8.encode('INFO | 12:00:00 radio busy\r\n'), ...MeshWire.frame(message)]);
  }

  @override
  void write(List<int> bytes) {
    for (final frame in _framer.add(bytes)) {
      final want = _wantConfig(frame);
      if (want != null) {
        if (silent) continue;
        scheduleMicrotask(() {
          hear(MeshWire.fromRadioMyInfo(node));
          hear(MeshWire.fromRadioConfigComplete(want));
        });
        continue;
      }
      final p = MeshWire.parseToRadioPacket(frame);
      if (p != null) scheduleMicrotask(() => noKeys && p.to != MeshWire.broadcast ? mesh.refuse(this, p) : mesh.air(this, p));
    }
  }

  /// ToRadio{want_config_id = 3}: the nonce, or null for anything else.
  static int? _wantConfig(Uint8List frame) {
    if (frame.isEmpty || frame[0] != 3 << 3) return null;
    var v = 0, shift = 0;
    for (var i = 1; i < frame.length; i++) {
      v |= (frame[i] & 0x7F) << shift;
      if (frame[i] & 0x80 == 0) return v;
      shift += 7;
    }
    return null;
  }
}

class Book implements PeerBook {
  final Map<String, Peer> all = {};
  @override
  Peer? byId(String id) => all[id];
}

/// Starts [c], waiting a twentieth of a second, not twenty, for the board to answer.
Future<void> startSoon(LoraCarrier c) => c.start(answerWithin: const Duration(milliseconds: 50));

Future<void> _tick([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('Meshtastic wire', () {
    test('frames are found among log text and across chunks', () {
      final framer = MeshFramer();
      final a = MeshWire.frame([1, 2, 3]), b = MeshWire.frame(List.filled(300, 7));
      final stream = [...utf8.encode('boot log \x94 not a frame\n'), ...a, ...utf8.encode('more log'), ...b];
      final got = <Uint8List>[];
      for (var i = 0; i < stream.length; i += 5) {
        got.addAll(framer.add(stream.sublist(i, i + 5 > stream.length ? stream.length : i + 5)));
      }
      expect(got.map((f) => f.length), [3, 300]);
      expect(got[0], [1, 2, 3]);
    });

    test('a frame longer than the API allows is refused', () {
      expect(() => MeshWire.frame(List.filled(513, 0)), throwsArgumentError);
    });

    test('a packet sent reads back as the mesh sees it', () {
      final bytes = MeshWire.sendPacket(to: 0x43396bc4, id: 0x01020304, payload: [9, 8, 7], channel: 1);
      final p = MeshWire.parseToRadioPacket(bytes)!;
      expect(p.to, 0x43396bc4);
      expect(p.id, 0x01020304);
      expect(p.channel, 1);
      expect(p.port, MeshWire.portPrivate);
      expect(p.payload, [9, 8, 7]);
      expect(p.wantAck, isTrue);
    });

    test('what a board says of itself and of the air is read', () {
      expect(MeshWire.parseFromRadio(MeshWire.fromRadioMyInfo(0xFFFFFFF0))!.myNodeNum, 0xFFFFFFF0);
      expect(MeshWire.parseFromRadio(MeshWire.fromRadioConfigComplete(77))!.configCompleteId, 77);
      final p = MeshWire.parseFromRadio(MeshWire.fromRadioPacket(from: 5, to: MeshWire.broadcast, payload: [1, 2], requestId: 9))!.packet!;
      expect((p.from, p.to, p.requestId), (5, MeshWire.broadcast, 9));
      expect(p.payload, [1, 2]);
      expect(MeshWire.parseFromRadio([0x12, 0x40, 1]), isNull, reason: 'cut short');
    });

    test('where the board is names the link: network, serial port, or a phone\'s USB', () {
      expect(meshLinkFor('192.168.18.117'), isA<TcpMeshLink>());
      expect((meshLinkFor('serial:/dev/cu.usbserial-5') as SerialMeshLink).port, '/dev/cu.usbserial-5');
      expect((meshLinkFor('/dev/ttyUSB0') as SerialMeshLink).port, '/dev/ttyUSB0');
      expect(meshLinkFor(LoraCarrier.usb), isNull, reason: 'a computer has no phone USB host');
      expect(meshLinkFor(''), isNull);
    });

    test('a serial port that is not there is said so', () async {
      final link = SerialMeshLink('/dev/cu.no-such-board');
      await expectLater(link.open(), throwsA(isA<StateError>()));
    });

    test('a board address is read as host and port', () {
      final a = tcpMeshLink('192.168.18.117') as TcpMeshLink, b = tcpMeshLink('meshtastic.local:4500') as TcpMeshLink;
      expect((a.host, a.port), ('192.168.18.117', 4403));
      expect((b.host, b.port), ('meshtastic.local', 4500));
      expect(tcpMeshLink('  '), isNull);
    });
  });

  group('LoRa route', () {
    test('it comes up once the board says who it is', () async {
      final mesh = FakeMesh();
      final c = LoraCarrier(mesh.board(0x43396bc4));
      expect(c.state.value, CarrierState.off);
      await c.start();
      expect(c.state.value, CarrierState.up);
      expect(c.myNode, 0x43396bc4);
      expect(c.traits.maxPacket <= Switchboard.smallRoute, isTrue, reason: 'a small route: sealed the old way, no prekey');
      expect(c.traits.metered, isFalse);
      await c.stop();
      expect(c.state.value, CarrierState.off);
    });

    test('a board that cannot be reached, or does not answer, is down and says why', () async {
      final mesh = FakeMesh();
      final refused = LoraCarrier(mesh.board(1)..refuse = true, retryAfter: const Duration(hours: 1));
      await refused.start();
      expect(refused.state.value, CarrierState.down);
      expect(refused.problem, contains('could not be reached'));
      expect(refused.reaches(Peer(id: 'x' * 32, key: Uint8List(32))), isFalse);
      await refused.stop();
      final silent = LoraCarrier(mesh.board(2)..silent = true, retryAfter: const Duration(hours: 1));
      await startSoon(silent);
      expect(silent.state.value, CarrierState.down);
      expect(silent.problem, contains('did not answer'));
      await silent.stop();
    });

    test('a text crosses the mesh to the one it was sealed for, and is answered', () async {
      final mesh = FakeMesh();
      final a = NetKeys.generate(), b = NetKeys.generate(), c = NetKeys.generate();
      String id(NetKeys k) => NetCrypto.idOf(k.public);
      final ab = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
      final ac = NetCrypto.netKey(NetCrypto.conversationKey(a, c.public)!);
      final la = LoraCarrier(mesh.board(0xA)), lb = LoraCarrier(mesh.board(0xB)), lc = LoraCarrier(mesh.board(0xC));
      final left = Switchboard(me: id(a), peers: Book()..all[id(b)] = Peer(id: id(b), key: ab), carriers: [la]);
      final right = Switchboard(me: id(b), peers: Book()..all[id(a)] = Peer(id: id(a), key: ab), carriers: [lb]);
      // A third install on the same mesh, a friend of A's but not the one written to.
      final other = Switchboard(me: id(c), peers: Book()..all[id(a)] = Peer(id: id(a), key: ac), carriers: [lc]);
      for (final l in [la, lb, lc]) {
        await l.start();
      }
      final got = <Received>[], overheard = <Received>[], acks = <String>[];
      right.received.listen(got.add);
      other.received.listen(overheard.add);
      left.acked.listen(acks.add);

      final toB = Peer(id: id(b), key: ab);
      final d = await left.send(toB, Envelope(kind: 'text', body: {'t': 'Hello over LoRa'}));
      expect(d.via, 'lora');
      await _tick();
      expect(got.single.envelope.body['t'], 'Hello over LoRa');
      expect(got.single.via, 'lora');
      expect(overheard, isEmpty, reason: 'sealed for B: C hears it on the air and cannot open it');
      expect(acks, [d.id], reason: "B's answer came back over the mesh");
      // What crossed the air is sealed: the words are nowhere in it.
      for (final p in mesh.aired) {
        expect(utf8.decode(p.payload, allowMalformed: true), isNot(contains('Hello')));
      }
      // The first went to every board; B's answer told A's route which board B is on, so the next goes to B's alone.
      expect(mesh.aired.first.to, MeshWire.broadcast);
      expect(la.nodeOf(id(b)), 0xB);
      mesh.aired.clear();
      await left.send(toB, Envelope(kind: 'text', body: {'t': 'again'}));
      await _tick();
      expect(mesh.aired.first.to, 0xB);
      expect(mesh.aired.first.wantAck, isTrue);
      expect(la.routed[mesh.aired.first.id], 0, reason: 'the mesh said it was delivered');
      expect(got.last.envelope.body['t'], 'again');
      for (final l in [la, lb, lc]) {
        await l.stop();
      }
    });

    test('a packet the board refuses to send to one board goes to every board instead', () async {
      final mesh = FakeMesh();
      final a = NetKeys.generate(), b = NetKeys.generate();
      String id(NetKeys k) => NetCrypto.idOf(k.public);
      final key = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
      final boardA = mesh.board(1);
      final la = LoraCarrier(boardA), lb = LoraCarrier(mesh.board(2));
      final left = Switchboard(me: id(a), peers: Book()..all[id(b)] = Peer(id: id(b), key: key), carriers: [la]);
      final right = Switchboard(me: id(b), peers: Book()..all[id(a)] = Peer(id: id(a), key: key), carriers: [lb]);
      await la.start();
      await lb.start();
      final got = <Received>[];
      right.received.listen(got.add);
      final toB = Peer(id: id(b), key: key);
      await left.send(toB, Envelope(kind: 'text', body: {'t': 'first'}));
      await _tick();
      expect(la.nodeOf(id(b)), 2, reason: "B's answer was heard");
      boardA.noKeys = true;
      mesh.aired.clear();
      await left.send(toB, Envelope(kind: 'text', body: {'t': 'second'}));
      await _tick();
      expect(got.map((r) => r.envelope.body['t']), ['first', 'second']);
      expect(mesh.aired.first.to, MeshWire.broadcast, reason: 'refused for B alone, it went to everyone');
      expect(la.routed.values, contains(39));
      await la.stop();
      await lb.stop();
    });

    test('a hello on the mesh finds a friend: their answer says which board they are on, and Settings is told', () async {
      final mesh = FakeMesh();
      final a = NetKeys.generate(), b = NetKeys.generate();
      String id(NetKeys k) => NetCrypto.idOf(k.public);
      final key = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
      final la = LoraCarrier(mesh.board(0xA1)), lb = LoraCarrier(mesh.board(0xB2));
      final left = Switchboard(me: id(a), peers: Book()..all[id(b)] = Peer(id: id(b), key: key), carriers: [la]);
      Switchboard(me: id(b), peers: Book()..all[id(a)] = Peer(id: id(a), key: key), carriers: [lb]);
      await la.start();
      await lb.start();
      var told = 0;
      la.heard.addListener(() => told++);
      expect(la.heardFrom, isEmpty);
      final d = await left.send(Peer(id: id(b), key: key), Envelope(kind: LoraCarrier.hello), only: {LoraCarrier.routeId});
      expect(d.via, LoraCarrier.routeId);
      await _tick();
      expect(la.heardFrom, [id(b)]);
      expect(la.nodeOf(id(b)), 0xB2);
      expect(lb.nodeOf(id(a)), 0xA1, reason: 'B learned of A from the hello itself');
      expect(told, 1);
      await la.stop();
      await lb.stop();
    });

    test('a long text crosses in pieces and is put back together', () async {
      final mesh = FakeMesh();
      final a = NetKeys.generate(), b = NetKeys.generate();
      String id(NetKeys k) => NetCrypto.idOf(k.public);
      final key = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
      final la = LoraCarrier(mesh.board(1)), lb = LoraCarrier(mesh.board(2));
      final left = Switchboard(me: id(a), peers: Book()..all[id(b)] = Peer(id: id(b), key: key), carriers: [la]);
      final right = Switchboard(me: id(b), peers: Book()..all[id(a)] = Peer(id: id(a), key: key), carriers: [lb]);
      await la.start();
      await lb.start();
      final got = <Received>[];
      right.received.listen(got.add);
      final words = List.generate(40, (i) => 'word$i').join(' ');
      final d = await left.send(Peer(id: id(b), key: key), Envelope(kind: 'text', body: {'t': words}));
      expect(d.via, 'lora');
      await _tick();
      final pieces = mesh.aired.where((p) => p.port == MeshWire.portPrivate && Packet.parse(p.payload)!.isPart).toList();
      expect(pieces.length, greaterThan(1));
      expect(pieces.every((p) => p.payload.length <= LoraCarrier.perPacket), isTrue);
      expect(got.single.envelope.body['t'], words);
      await la.stop();
      await lb.stop();
    });

    test('too long even in pieces, it is not sent by LoRa', () async {
      final mesh = FakeMesh();
      final a = NetKeys.generate(), b = NetKeys.generate();
      final key = NetCrypto.netKey(NetCrypto.conversationKey(a, b.public)!);
      final la = LoraCarrier(mesh.board(1));
      final bId = NetCrypto.idOf(b.public);
      final left = Switchboard(me: NetCrypto.idOf(a.public), peers: Book()..all[bId] = Peer(id: bId, key: key), carriers: [la]);
      await la.start();
      final d = await left.send(Peer(id: bId, key: key), Envelope(kind: 'text', body: {'t': 'x' * 2000}));
      expect(d.sent, isFalse);
      expect(mesh.aired, isEmpty);
      await la.stop();
    });

    test('it comes after the other routes: used only where nothing before it reaches', () {
      final board = Switchboard(me: 'a' * 32, peers: Book());
      expect(board.order.contains(LoraCarrier.routeId), isFalse, reason: 'a route not named comes after those that are');
    });
  });
}
