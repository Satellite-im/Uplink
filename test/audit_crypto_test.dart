import 'dart:async';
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

  /// Where set, the list of envelopes seen is not read until this completes: the app starts reading it as it starts
  /// and doesn't wait (lib/net/net.dart).
  Completer<void>? listHeld;

  Future<Device> up() async {
    if (fs) await dev.fs.tryLoad();
    final held = listHeld;
    seen = SeenEnvelopes(store: held == null ? seenStore : _HeldStore(seenStore, held.future), now: clock.now);
    if (held == null) {
      await seen.load();
    } else {
      unawaited(seen.load());
    }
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

/// A store that reads nothing until [after] completes.
class _HeldStore implements FsStore {
  _HeldStore(this.inner, this.after);
  final FsStore inner;
  final Future<void> after;
  @override
  Future<String?> read(String name) async {
    await after;
    return inner.read(name);
  }

  @override
  Future<void> write(String name, String value) => inner.write(name, value);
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
    test('sealed the old way for a build from before, it is known for this device\'s own when handed back', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.say(bob, 'lend me your keys');
      await _until(() => b.words.isNotEmpty);
      final sent = bus.carried.firstWhere((p) => !Packet.parse(p)!.fs && Packet.parse(p)!.from == alice.id);
      expect(Packet.parse(sent)!.directed, isFalse, reason: 'the old seal is all a build from before reads');
      // It does open under the pair's key, whoever it is said to be from: that is what was found.
      expect(NetCrypto.open(a.book.all[bob.id]!.key!, Packet.parse(sent)!.payload), isNotNull);
      final before = bus.carried.length;
      a.hub.take(renamed(sent, bob), from: bob.id);
      await _tick(250);
      expect(a.words, isEmpty, reason: 'her own words are not Bob\'s (second audit, 2026-12-12)');
      expect(bus.carried.length, before, reason: 'and nothing is answered');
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

  group('second audit, 2026-12-12: M1\'s rest, a packet under the pair\'s key handed back', () {
    test('the first words to a new friend, sealed before either heard the other\'s prekey, are not taken back as theirs', () async {
      final a = await Device(alice, bus, clock).up(), b = await Device(bob, bus, clock).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.say(bob, 'the first words');
      await _until(() => b.words.length == 1);
      await b.say(alice, 'two');
      await _until(() => a.words.length == 1);
      await a.say(bob, 'three');
      await _until(() => b.words.length == 2);
      await _tick(250);
      expect(a.dev.fs.readsNew(bob.id), isTrue);
      expect(b.dev.fs.readsNew(alice.id), isTrue);
      final first = bus.carried.firstWhere((p) => Packet.parse(p)!.from == alice.id && !Packet.parse(p)!.fs);
      expect(Packet.parse(first)!.directed, isFalse, reason: 'the first words go the old way: nothing was known of Bob\'s devices');
      // Twenty days on, the relay hands Alice her first packet with Bob's name on it.
      clock.t = clock.t.add(const Duration(days: 20));
      final carried = bus.carried.length;
      a.hub.take(renamed(first, bob), from: bob.id);
      await _tick(250);
      expect(a.words, ['two'], reason: 'only what Bob said');
      expect(bus.carried.length, carried, reason: 'nothing is answered');
      // Nor after she starts again: what she sealed so is kept with the envelopes seen.
      await a.restart();
      a.hub.take(renamed(first, bob), from: bob.id);
      await _tick(250);
      expect(a.words, isEmpty);
      // And Bob, who did get it, doesn't take it twice (M2, as before).
      final had = b.words.length;
      b.hub.take(first, from: alice.id);
      await _tick(250);
      expect(b.words.length, had);
    });

    test('nor in the moment after a start, before the list of envelopes seen is read: what comes then waits for it', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.say(bob, 'the first words');
      await _until(() => b.words.length == 1);
      await b.say(alice, 'hello');
      await _until(() => a.words.length == 1);
      final hers = bus.carried.firstWhere((p) => Packet.parse(p)!.from == alice.id);
      final his = bus.carried.firstWhere((p) => Packet.parse(p)!.from == bob.id && NetCrypto.open(a.book.all[bob.id]!.key!, Packet.parse(p)!.payload) != null && Envelope.decode(NetCrypto.open(a.book.all[bob.id]!.key!, Packet.parse(p)!.payload)!)!.kind == 'text');
      // She starts again, and the list is not read yet when the relay hands her own packet back, and Bob's again.
      a.listHeld = Completer<void>();
      await a.restart();
      expect(a.seen.loaded, isFalse);
      a.hub.take(renamed(hers, bob), from: bob.id);
      a.hub.take(his, from: bob.id);
      await _tick(250);
      expect(a.got, isEmpty, reason: 'held until the list is read');
      a.listHeld!.complete();
      await _tick(250);
      expect(a.seen.loaded, isTrue);
      expect(a.words, isEmpty, reason: 'her own is not Bob\'s, and his came before');
    });

    test('an old build and a new one still talk, both ways, and neither takes its own back', () async {
      final a = await Device(alice, bus, clock).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await b.say(alice, 'from the old one');
      await _until(() => a.words.length == 1);
      await a.say(bob, 'from the new one');
      await _until(() => b.words.length == 1);
      await a.say(bob, 'and again');
      await _until(() => b.words.length == 2);
      await b.say(alice, 'still here');
      await _until(() => a.words.length == 2);
      await _tick(250);
      expect(a.words, ['from the old one', 'still here']);
      expect(b.words, ['from the new one', 'and again']);
      // Every old-sealed packet of Alice's handed back to her as Bob's, and of Bob's to him as hers.
      final hers = [for (final p in bus.carried) if (Packet.parse(p)!.from == alice.id && !Packet.parse(p)!.fs && !Packet.parse(p)!.directed) p];
      final his = [for (final p in bus.carried) if (Packet.parse(p)!.from == bob.id && !Packet.parse(p)!.fs) p];
      expect(hers, isNotEmpty);
      expect(his, isNotEmpty);
      final carried = bus.carried.length;
      for (final p in hers) {
        a.hub.take(renamed(p, bob), from: bob.id);
      }
      for (final p in his) {
        b.hub.take(renamed(p, alice), from: alice.id);
      }
      await _tick(400);
      expect(a.words, ['from the old one', 'still here']);
      expect(b.words, ['from the new one', 'and again']);
      expect(bus.carried.length, carried, reason: 'nothing handed back is answered');
    });

    test('what nobody wrote is not taken back either: her own "typing" is not Bob\'s', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock, fs: false).up();
      a.befriend(bob);
      b.befriend(alice);
      await a.board.send(a.book.all[bob.id]!, Envelope(kind: 'typing', body: const {}, ack: false));
      await _until(() => b.got.any((r) => r.envelope.kind == 'typing'));
      final sent = bus.carried.firstWhere((p) => Packet.parse(p)!.from == alice.id);
      a.hub.take(renamed(sent, bob), from: bob.id);
      await _tick(250);
      expect(a.got, isEmpty);
      // Nor from longer ago than she remembers sealing it: under the pair's key it is held to its date.
      await a.seen.wipe();
      await a.restart();
      clock.t = clock.t.add(const Duration(days: 45));
      a.hub.take(renamed(sent, bob), from: bob.id);
      await _tick(250);
      expect(a.got, isEmpty);
    });
  });

  group('second audit, 2026-12-12: N1, a date out of range', () {
    test('sealed the old way and dated too long ago or too far ahead, it is dropped and not answered', () async {
      final a = await Device(alice, bus, clock, fs: false).up(), b = await Device(bob, bus, clock).up();
      a.befriend(bob);
      b.befriend(alice);
      for (final off in const [Duration(days: -32), Duration(days: 2)]) {
        final before = bus.carried.length;
        final e = Envelope(kind: 'text', body: {'t': 'dated ${off.inDays}'}, at: clock.t.add(off).millisecondsSinceEpoch);
        unawaited(a.board.send(a.book.all[bob.id]!, e).catchError((_) => Delivery(e.id)));
        await _tick(400);
        expect(b.words, isEmpty, reason: 'dated ${off.inDays} days: dropped');
        final answers = [for (final p in bus.carried.skip(before)) if (Packet.parse(p)!.from == bob.id) p];
        expect(answers, isEmpty, reason: 'dated ${off.inDays} days: and its sender is not told it arrived');
      }
      // One of now is taken and answered, as ever.
      final d = await a.say(bob, 'of now');
      await _until(() => b.words.length == 1);
      expect(b.words, ['of now']);
      expect(d.acked, isTrue);
    });
  });

  group('second audit, 2026-12-12: L7\'s rest, a forged piece that fills the last place', () {
    test('a packet in parts still arrives, sealed either way, and once', () async {
      final b = await Device(bob, bus, clock).up();
      b.befriend(alice);
      final key = b.book.all[alice.id]!.key!;
      var n = 0;
      for (final directed in const [false, true]) {
        final words = 'in parts, ${directed ? 'directed' : 'the old seal'}: ${'x' * 300}';
        final clear = Envelope(kind: 'text', body: {'t': words}, ack: false).encode();
        final whole = directed
            ? Packet.wrap(from: alice.id, sealed: true, directed: true, payload: NetCrypto.sealFrom(key, clear, from: alice.id, to: bob.id))
            : Packet.wrap(from: alice.id, sealed: true, payload: NetCrypto.seal(key, clear));
        final pieces = Packet.split(whole, 133, maxParts: 8)!;
        expect(pieces.length, greaterThan(2));
        // A forged last piece comes first, and one that says the packet is forward secret; then the real ones.
        final forged = Uint8List.fromList(pieces.last)..[pieces.last.length - 1] ^= 1;
        final lying = Uint8List.fromList(pieces.last)..[0] ^= 4;
        for (final p in [forged, lying, ...pieces, ...pieces]) {
          b.hub.take(p, from: alice.id);
        }
        n++;
        await _until(() => b.words.length == n);
        await _tick(250);
        expect(b.words.last, words);
        expect(b.words.length, n, reason: 'once');
      }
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
