import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:uplink_crypto/packet.dart';

import '../carrier.dart';
import 'meshtastic_wire.dart';

/// A byte stream to a Meshtastic board's client API: TCP to port 4403 over Wi-Fi (mesh_link_io.dart), and later USB
/// serial or Bluetooth. It carries frames and nothing else; [LoraCarrier] makes and reads them.
abstract class MeshLink {
  /// Opens it; throws where it can't be opened.
  Future<void> open();
  Future<void> close();
  void write(List<int> bytes);

  /// What the board writes; done when the link is lost.
  Stream<List<int>> get bytes;

  /// Where it goes, to show: `192.168.18.117:4403`.
  String get label;
}

/// The route over LoRa radio, through a Meshtastic board this device is linked to (docs/LORA.md): no internet, no
/// phone network, a few kilometres from board to board and further by the mesh's other boards.
///
/// It carries Uplink's packets as they are, sealed before they reach it, on Meshtastic's PRIVATE_APP port; the board
/// adds its channel's encryption on top. A mesh packet holds 233 bytes, and the air is slow and shared, so this is a
/// small route (Switchboard.smallRoute): packets go sealed the old way, without the prekey, and one too long for one
/// mesh packet crosses in up to [maxParts] pieces ([Packet.split]). It is not [CarrierTraits.metered]: it costs
/// nothing, and the switchboard tries it only after the routes before it (the default order puts it last), so it
/// carries what nothing else reaches.
///
/// Whom to send to: the board each Uplink name was last heard from ([nodeOf]), by the name a packet's header bears in
/// the clear. Until someone is heard from, what goes to them is sent to every board on the channel; only the one it
/// was sealed for can open it, and the rest drop it unopened. The board an Uplink name was heard from is only ever a
/// guess at where to send next: nothing is taken on trust from it, as everything is opened with the pair's key.
class LoraCarrier implements Carrier {
  LoraCarrier(this.link, {this.channel = 0, this.reachesAll = true, Duration retryAfter = const Duration(seconds: 15), Random? random})
      : _retryAfter = retryAfter,
        _random = random ?? Random.secure();

  final MeshLink link;

  /// The board's channel Uplink speaks on: 0, its primary, unless the person set a private one aside for it.
  final int channel;

  /// Whether anyone a key is held for counts as reached while the board is up (the mesh may hold them; it can't say),
  /// or only those heard from on it. The first lets a first message cross before anyone has been heard.
  final bool reachesAll;

  final Duration _retryAfter;
  final Random _random;

  /// What one piece holds: a mesh packet's 233 bytes, less room the firmware may want for itself.
  static const perPacket = 200;
  static const maxParts = 6;

  /// The Settings name, and its kept choice: where the board is (`host` or `host:port`). Empty, no LoRa route.
  static const routeId = 'lora';
  static const hostChoice = 'lora_host';

  /// The choice's word for the board plugged into this Android phone by USB.
  static const usb = 'usb';

  /// What is said to friends as the route comes up, to find who is on the mesh (Net's look on LoRa): nothing but itself.
  /// Their answer, which every build gives to anything sealed, tells this route which board each is on ([nodeOf]); a
  /// build that doesn't know it passes it over and answers all the same.
  static const hello = 'loraHi';

  /// Goes up whenever someone is first heard from on the mesh ([heardFrom]).
  final heard = ValueNotifier<int>(0);

  /// The Uplink names heard from on the mesh since the route started, newest last.
  Iterable<String> get heardFrom => _nodes.keys;

  @override
  String get id => routeId;
  @override
  String get name => 'LoRa';
  @override
  String get about => 'By radio, through a Meshtastic board on your network. Needs no internet or phone signal and reaches a few kilometres, further where other boards pass it on. Slow, so only small things go this way.';
  @override
  CarrierTraits get traits => const CarrierTraits(maxPacket: perPacket, maxParts: maxParts, live: false);
  @override
  final ValueNotifier<CarrierState> state = ValueNotifier(CarrierState.off);
  @override
  String? problem;

  /// This board's own node number, once it has said (FromRadio.my_info).
  int? myNode;

  /// The board each Uplink name was last heard from, by name; no more than [mostNodes].
  final Map<String, int> _nodes = {};
  static const mostNodes = 256;
  int? nodeOf(String uplinkId) => _nodes[uplinkId];

  /// What the board said of packets it was given and of what became of them: by packet id, the mesh's answer
  /// (Routing.error_reason, 0 for delivered). For Settings and the tests; the switchboard waits on Uplink's own answer.
  final Map<int, int> routed = {};

  final _arrived = StreamController<Arrived>.broadcast();
  @override
  Stream<Arrived> get arrived => _arrived.stream;

  StreamSubscription<List<int>>? _sub;
  final _framer = MeshFramer();
  Completer<void>? _configured;
  int _nonce = 0;
  Timer? _retry, _beat;
  bool _wanted = false;

  @override
  Future<void> start({Duration answerWithin = const Duration(seconds: 20)}) async {
    _wanted = true;
    if (_sub != null) return;
    state.value = CarrierState.connecting;
    try {
      await link.open();
    } catch (e) {
      _lost('The LoRa board at ${link.label} could not be reached: $e');
      return;
    }
    _sub = link.bytes.listen(_take, onDone: () => _lost('The link to the LoRa board at ${link.label} was lost'), onError: (Object e) => _lost('The link to the LoRa board failed: $e'));
    final done = _configured = Completer<void>();
    _nonce = 1 + _random.nextInt(0x7FFFFFFE);
    try {
      // The board's serial API sleeps until it hears its frame marker: 32 of them wake it, as Meshtastic's own clients do.
      link.write(MeshWire.wake);
      link.write(MeshWire.frame(MeshWire.wantConfig(_nonce)));
    } catch (e) {
      _lost('The LoRa board at ${link.label} could not be written to: $e');
      return;
    }
    try {
      await done.future.timeout(answerWithin);
    } on TimeoutException {
      _lost('The LoRa board at ${link.label} did not answer');
      return;
    }
    problem = null;
    state.value = CarrierState.up;
    _beat?.cancel();
    _beat = Timer.periodic(const Duration(minutes: 5), (_) {
      if (state.value == CarrierState.up) link.write(MeshWire.frame(MeshWire.heartbeat()));
    });
  }

  void _lost(String why) {
    _sub?.cancel();
    _sub = null;
    _beat?.cancel();
    unawaited(link.close().catchError((_) {}));
    if (!_wanted) return;
    problem = why;
    state.value = CarrierState.down;
    _retry?.cancel();
    _retry = Timer(_retryAfter, () {
      if (_wanted && _sub == null) unawaited(start());
    });
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    _retry?.cancel();
    _beat?.cancel();
    await _sub?.cancel();
    _sub = null;
    await link.close().catchError((_) {});
    state.value = CarrierState.off;
  }

  void _take(List<int> chunk) {
    for (final frame in _framer.add(chunk)) {
      final f = MeshWire.parseFromRadio(frame);
      if (f == null) continue;
      if (f.myNodeNum != null) myNode = f.myNodeNum;
      if (f.configCompleteId != null && f.configCompleteId == _nonce) {
        final c = _configured;
        if (c != null && !c.isCompleted) c.complete();
      }
      if (f.rebooted) _lost('The LoRa board restarted');
      final p = f.packet;
      if (p == null || p.encrypted) continue;
      if (p.port == MeshWire.portRouting && p.requestId != null) {
        // The mesh's answer to a packet sent: Routing.error_reason, none for delivered.
        final error = routed[p.requestId!] = MeshWire.routingError(p.payload);
        if (routed.length > 256) routed.remove(routed.keys.first);
        final sent = _direct.remove(p.requestId!);
        // A packet sent to one board that the mesh refused or lost (the board this one sends from holds no public key
        // for it yet, PKI_SEND_FAIL_PUBLIC_KEY, or no route): sent again to every board, and that board is forgotten
        // until it is heard from again. Found with two boards, 2026-12-01.
        if (sent != null && error != 0) {
          if (_nodes[sent.peer] == sent.node) _nodes.remove(sent.peer);
          _write(MeshWire.broadcast, sent.payload);
        }
        continue;
      }
      if (p.port != MeshWire.portPrivate || p.channel != channel) continue;
      if (p.from == myNode) continue;
      final parsed = Packet.parse(p.payload);
      if (parsed == null) continue;
      final known = _nodes.remove(parsed.from);
      _nodes[parsed.from] = p.from;
      if (known == null) heard.value++;
      if (_nodes.length > mostNodes) _nodes.remove(_nodes.keys.first);
      _arrived.add(Arrived(id, p.payload, address: '!${p.from.toRadixString(16).padLeft(8, '0')}'));
    }
  }

  @override
  bool reaches(Peer peer) => state.value == CarrierState.up && peer.key != null && (reachesAll || _nodes.containsKey(peer.id));

  @override
  Future<Handed> send(Peer peer, Uint8List packet) async {
    if (state.value != CarrierState.up) throw CarrierError('the LoRa board is not linked');
    if (packet.length > MeshWire.maxPayload) throw CarrierError('too long for one LoRa packet');
    final to = _nodes[peer.id];
    try {
      final id = _write(to ?? MeshWire.broadcast, packet);
      if (to != null) {
        _direct[id] = (peer: peer.id, node: to, payload: packet);
        if (_direct.length > 64) _direct.remove(_direct.keys.first);
      }
    } catch (e) {
      throw CarrierError('the LoRa board did not take it: $e');
    }
    return Handed.passed;
  }

  /// What went to one board, by mesh packet id, until the mesh answers for it: sent to everyone again if it fails.
  final Map<int, ({String peer, int node, Uint8List payload})> _direct = {};

  /// Gives [payload] to the board for [to]; the mesh packet's id. To everyone, no mesh ack is asked: Meshtastic
  /// answers a broadcast with its own first rebroadcast only.
  int _write(int to, Uint8List payload) {
    final id = 1 + _random.nextInt(0x7FFFFFFE);
    link.write(MeshWire.frame(MeshWire.sendPacket(to: to, id: id, payload: payload, channel: channel, wantAck: to != MeshWire.broadcast)));
    return id;
  }

  /// The board's node name in Meshtastic's way of writing it: `!43396bc4`.
  static String nodeName(int node) => '!${node.toRadixString(16).padLeft(8, '0')}';
}
