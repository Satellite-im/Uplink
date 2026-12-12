import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/seen.dart';
import 'package:ghost_messaging/net/switchboard.dart';

import 'forward_secrecy_test.dart' show Account, Book, Bus, BusCarrier, Clock, Dev;

/// One device on the bus with the list of envelopes seen before kept across its restarts.
class Device {
  Device(this.account, this.bus, this.clock, {this.fs = true}) : dev = Dev(clock) {
    hub = BusCarrier(bus, account.id);
  }
  final Account account;
  final Bus bus;
  final Clock clock;
  final bool fs;
  final Dev dev;
  late final BusCarrier hub;
  final book = Book();
  final seenStore = MemoryFsStore();
  late SeenEnvelopes seen;
  late Switchboard board;
  final got = <Received>[];

  Future<Device> up() async {
    if (fs) await dev.fs.tryLoad();
    seen = SeenEnvelopes(store: seenStore, now: clock.now);
    await seen.load();
    board = Switchboard(me: account.id, peers: book, carriers: [hub], now: clock.now, fs: fs ? dev.fs : null, seen: seen);
    board.received.listen(got.add);
    await board.start();
    return this;
  }

  Future<void> restart() async {
    await seen.flush();
    await board.dispose();
    await hub.stop();
    got.clear();
    if (fs) await dev.restart();
    await up();
  }

  void befriend(Account other) => book.all[other.id] = Peer(id: other.id, key: NetCrypto.netKey(NetCrypto.conversationKey(account.keys, other.keys.public)!), name: other.name);

  Future<Delivery> say(Account to, String words) => board.send(book.all[to.id]!, Envelope(kind: 'text', body: {'t': words}));

  List<String> get words => [for (final r in got) if (r.envelope.kind == 'text') r.envelope.body['t'] as String];
}

Future<void> _until(bool Function() ok) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _tick([int ms = 80]) => Future<void>.delayed(Duration(milliseconds: ms));

/// The audit of uplink-crypto of 2026-12-11, as the app meets it: what a relay could do with packets it carried.
void main() {
  ForwardSecrecy.offThread = false;
  late Clock clock;
  late Bus bus;
  late Account alice, bob;
  setUp(() {
    clock = Clock();
    bus = Bus();
    alice = Account('Alice');
    bob = Account('Bob');
  });

  /// [packet], a whole one, with its sender's name written over by [as]'s: what a relay does to hand it back.
  Uint8List renamed(Uint8List packet, Account as) => Uint8List.fromList([packet[0], ...NetCrypto.unhex(as.id), ...packet.sublist(Packet.head)]);

  group('M1: a packet handed back to its sender as the other\'s', () {
    test('sealed the old way to a build from before it still opens there: what was found', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.say(bob, 'lend me your keys');
      await _until(() => b.words.isNotEmpty);
      final sent = bus.carried.firstWhere((p) => !Packet.parse(p)!.fs && Packet.parse(p)!.from == alice.id);
      expect(Packet.parse(sent)!.directed, isFalse);
      a.hub.take(renamed(sent, bob), from: bob.id);
      await _until(() => a.words.isNotEmpty);
      expect(a.words, ['lend me your keys'], reason: 'until both ends read the key of a direction, the old seal is all there is');
    });

    test('between two that read it, what goes the old way goes under the key of its direction, and does not open handed back', () async {
      final a = await Device(alice, bus, clock).up(), b = await Device(bob, bus, clock).up();
      a.befriend(bob);
      b.befriend(alice);
      // Each hears the other's prekey, and with it that the other reads the new seal.
      await a.say(bob, 'one');
      await _until(() => b.words.length == 1);
      await b.say(alice, 'two');
      await _until(() => a.words.length == 1);
      expect(a.dev.fs.readsNew(bob.id), isTrue);
      expect(b.dev.fs.readsNew(alice.id), isTrue);
      await _tick();
      final before = bus.carried.length;
      await a.say(bob, 'three');
      await _until(() => b.words.length == 2);
      await _tick();
      // The answer (an ack) goes the old way: now directed, and Alice takes it.
      final acks = [for (final p in bus.carried.skip(before)) if (Packet.parse(p)!.from == bob.id && !Packet.parse(p)!.fs) p];
      expect(acks, isNotEmpty);
      expect(acks.every((p) => Packet.parse(p)!.directed), isTrue);
      // Handed back to Bob as Alice's, it opens nothing.
      final key = b.book.all[alice.id]!.key!;
      final payload = Packet.parse(acks.first)!.payload;
      expect(NetCrypto.openFrom(key, payload, from: bob.id, to: alice.id), isNotNull);
      expect(NetCrypto.openFrom(key, payload, from: alice.id, to: bob.id), isNull);
      expect(NetCrypto.open(key, payload), isNull);
      final had = b.got.length;
      b.hub.take(renamed(acks.first, alice), from: alice.id);
      await _tick();
      expect(b.got.length, had);
    });
  });

  group('M2: a packet sent again by whoever carried it', () {
    test('forward secret: taken once, also when forward secrecy has forgotten it and the app started again', () async {
      final a = await Device(alice, bus, clock).up(), b = await Device(bob, bus, clock).up();
      a.befriend(bob);
      b.befriend(alice);
      await b.say(alice, 'hello');
      await _until(() => a.words.length == 1);
      await a.say(bob, 'pay Sam 50');
      await _until(() => b.words.length == 1);
      final sent = bus.carried.lastWhere((p) => Packet.parse(p)!.fs && Packet.parse(p)!.from == alice.id);
      // What forward secrecy itself remembers is gone, as when its last 5,000 one-off keys have rolled over
      // (packages/uplink_crypto's own test rolls them), and the app starts again.
      await b.dev.fs.flush();
      b.dev.plain.kept[ForwardSecrecy.seenName] = '[]';
      b.dev.fs = ForwardSecrecy(device: b.dev.device, secrets: b.dev.secrets, plain: b.dev.plain, now: clock.now);
      await b.restart();
      b.befriend(alice);
      expect(b.dev.fs.open(from: alice.id, to: bob.id, pairKey: b.book.all[alice.id]!.key!, payload: Packet.parse(sent)!.payload).result, FsResult.opened, reason: 'forward secrecy alone has forgotten it');
      b.hub.take(sent, from: alice.id);
      await _tick(200);
      expect(b.words, isEmpty, reason: 'the envelope is remembered');
    });

    test('sealed the old way: taken once across a restart, and not at all once it is more than a month old', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.say(bob, 'pay Sam 50');
      await _until(() => b.words.length == 1);
      final sent = bus.carried.firstWhere((p) => Packet.parse(p)!.from == alice.id);
      await b.restart();
      b.befriend(alice);
      b.hub.take(sent, from: alice.id);
      await _tick(200);
      expect(b.words, isEmpty);
      // Forty-one days on the list has let it go, and its date keeps it out.
      clock.t = clock.t.add(const Duration(days: 41));
      await b.restart();
      b.befriend(alice);
      expect(b.seen.had('${alice.id}:${Envelope.decode(NetCrypto.open(b.book.all[alice.id]!.key!, Packet.parse(sent)!.payload)!)!.id}'), isFalse);
      b.hub.take(sent, from: alice.id);
      await _tick(200);
      expect(b.words, isEmpty);
    });
  });
}
