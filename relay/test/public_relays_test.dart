import 'dart:convert';
import 'dart:typed_data';

import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/public_relays.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Public relays (lib/public_relays.dart; docs/CIRCLE_RELAYS.md in the app, section 8): standing given by what the
/// official relay watched, caps by network range, standing taken back when something given is lost, where copies go,
/// placing again after a loss, and a public relay that never sees a person's address.

const _watch = Duration(minutes: 60);
const _official = PublicConfig(on: true, watch: _watch);
const _sharing = PublicConfig(share: true, disk: 1 << 20);

/// An official relay that takes public relays, and [n] relays with no address sharing through it, each dialling from
/// its own network unless [places] says where.
({TestRelay official, List<TestRelay> shared}) _net(FakeNet net, {int n = 1, List<String>? places, PublicConfig official = _official}) {
  final o = TestRelay(net, 'official.example', share: official);
  final shared = [
    for (var i = 0; i < n; i++)
      TestRelay(net, 'home$i.example', public: false, via: o.url, share: _sharing, seed: 10 + i, place: places?[i] ?? '203.0.${113 + i}.7')..fed.publicStore = PublicStore(capacity: 1 << 20, now: net.now),
  ];
  return (official: o, shared: shared);
}

/// Moves the clock on by [d] a minute at a time, so pings are sent and answered as they would be.
Future<void> _passMinutes(FakeNet net, int minutes) async {
  for (var i = 0; i < minutes; i++) {
    await net.pass(const Duration(minutes: 1));
  }
}

List<int> _chunk(int n, int seed) => [for (var i = 0; i < n; i++) (i * 31 + seed) & 255];
String _hashOf(List<int> b) => hexOf(sha256(b));
final _room = 'ab' * 32;

/// The official relay's own store, as a [ChunkMover] under its own name, for the Placer.
class _OwnStore implements ChunkMover {
  _OwnStore(this.name, this.inner);
  final String name;
  final ChunkMover inner;
  final Map<String, Uint8List> kept = {};

  @override
  Future<String> put(String relay, String room, String hash, List<int> bytes) async {
    if (relay != name) return inner.put(relay, room, hash, bytes);
    kept['$room/$hash'] = Uint8List.fromList(bytes);
    return Answer.ok;
  }

  @override
  Future<(String, Uint8List?)> get(String relay, String room, String hash) async {
    if (relay != name) return inner.get(relay, room, hash);
    final b = kept['$room/$hash'];
    return b == null ? (Answer.gone, null) : (Answer.ok, b);
  }

  @override
  Future<String> del(String relay, String room, String hash) async {
    if (relay != name) return inner.del(relay, room, hash);
    kept.remove('$room/$hash');
    return Answer.ok;
  }
}

void main() {
  group('standing', () {
    test('off unless set: an official relay with none of it says nothing of public, and a relay keeps no public link', () async {
      expect(FedConfig.fromEnvironment(const {}).public.on, isFalse);
      expect(FedConfig.fromEnvironment(const {}).public.share, isFalse);
      final env = FedConfig.fromEnvironment(const {'GHOST_FED_PUBLIC': 'on', 'GHOST_FED_PUBLIC_WATCH_MINUTES': '90', 'GHOST_FED_PUBLIC_EACH': '3', 'GHOST_FED_SHARE_PUBLIC': 'maybe'});
      expect(env.public.on, isTrue);
      expect(env.public.watch, const Duration(minutes: 90));
      expect(env.public.eachRange, 3);
      expect(env.public.share, isFalse);
      expect(env.problems, contains('GHOST_FED_SHARE_PUBLIC is on or off: read as off'));

      final net = FakeNet();
      final n = _net(net, official: const PublicConfig());
      await net.settle();
      await net.settle();
      expect(n.official.fed.linkedTo(n.shared.single.id), isTrue);
      expect(n.shared.single.fed.publicShare.state, 'off');
      expect(n.official.fed.publicHolders, isEmpty);
    });

    test('admitted only after the official relay has watched the link stay up for the watch', () async {
      final net = FakeNet();
      final n = _net(net);
      await net.settle();
      await net.settle();
      final share = n.shared.single.fed.publicShare;
      expect(share.state, 'waiting');
      expect(share.wait, _watch);
      expect(n.official.fed.publicBook.isPublic(n.shared.single.id), isFalse);

      await _passMinutes(net, 59);
      expect(n.shared.single.fed.publicShare.state, 'waiting');
      expect(n.shared.single.fed.publicShare.wait, const Duration(minutes: 1));
      await _passMinutes(net, 1);
      expect(n.official.fed.publicBook.isPublic(n.shared.single.id), isTrue);
      expect(n.shared.single.fed.publicShare.state, 'public');
      expect(n.official.fed.publicHolders.map((h) => h.relay), [n.shared.single.id]);
    });

    test('what the relay claims counts for nothing: a link that goes away past the grace is watched from the start', () async {
      final net = FakeNet();
      final n = _net(net);
      await net.settle();
      await net.settle();
      await _passMinutes(net, 40);
      // Down for less than the grace: the watch carries on.
      net.down.add(n.official.url);
      net.cut(n.official.url);
      await _passMinutes(net, 5);
      net.down.remove(n.official.url);
      await _passMinutes(net, 15);
      expect(n.official.fed.publicBook.isPublic(n.shared.single.id), isTrue);

      // Down past the grace: standing goes, and the watch starts again once it is back.
      net.down.add(n.official.url);
      net.cut(n.official.url);
      await _passMinutes(net, 11);
      expect(n.official.fed.publicBook.isPublic(n.shared.single.id), isFalse);
      net.down.remove(n.official.url);
      await _passMinutes(net, 10);
      expect(n.shared.single.fed.publicShare.state, 'waiting');
      expect(n.shared.single.fed.publicShare.wait! > const Duration(minutes: 45), isTrue);
    });

    test('a link that stops answering pings is closed: watched means answering, not only open', () async {
      final net = FakeNet();
      final official = TestRelay(net, 'official.example', share: _official);
      final hand = HandRelay();
      final answer = await hand.link(official, public: true, from: '203.0.113.50');
      expect(answer['ok'], isTrue);
      expect(answer['public'], 'waiting');
      expect(answer['wait'], _watch.inMilliseconds);
      expect(answer.containsKey('standing'), isFalse);
      expect(official.fed.linkedTo(hand.id), isTrue);
      // It hears pings and answers none.
      await _passMinutes(net, 4);
      expect(hand.said.where((m) => m.containsKey('ping')), isNotEmpty);
      expect(official.fed.linkedTo(hand.id), isFalse);
      expect(official.fed.publicBook.isPublic(hand.id), isFalse);
    });

    test('one that says public from nowhere (no address seen) is not watched', () async {
      final net = FakeNet();
      final official = TestRelay(net, 'official.example', share: _official);
      final nowhere = await HandRelay().link(official, public: true);
      expect(nowhere['public'], 'full');
      expect(nowhere['why'], 'no address');
    });
  });

  group('the public share', () {
    test('placement goes by what the public share says it has left, asked with chunk-room "*"', () async {
      final net = FakeNet();
      final o = TestRelay(net, 'official.example', share: _official);
      final home = TestRelay(net, 'home.example', public: false, via: o.url, share: _sharing, seed: 9, place: '198.51.100.20')..fed.publicStore = PublicStore(capacity: 1000);
      await net.settle();
      await net.settle();
      expect(o.fed.publicHolders, isEmpty);
      await _passMinutes(net, 61);
      expect(o.fed.publicHolders.single.left, 1000, reason: 'asked as it was admitted');
      final placer = Placer(mover: _OwnStore(o.fed.id, o.fed.publicMover), candidates: (room) => [Holder(o.fed.id, HolderKind.official), ...o.fed.publicHolders]);
      final big = _chunk(2000, 5), small = _chunk(600, 6);
      expect((await placer.store(_room, _hashOf(big), big)).map((h) => h.kind), [HolderKind.official], reason: 'past the public share');
      expect((await placer.store(_room, _hashOf(small), small)).map((h) => h.kind), [HolderKind.official, HolderKind.public]);
      expect(o.fed.publicHolders.single.left, 400);
      // The share made smaller (the keeper gave more to a circle): said at the next ask, nothing more placed.
      home.fed.publicStore!.capacity = 500;
      await _passMinutes(net, 10);
      expect(o.fed.publicHolders.single.left, 0);
      // "*" names the share in chunk-room alone; a chunk names its space.
      final store = PublicStore(capacity: 10);
      expect(store.answer({'t': 'chunk-room', 'id': 1, 'room': '*'}), {'t': 'chunk-ans', 'id': 1, 'a': 'ok', 'left': 10});
      expect(store.answer({'t': 'chunk-put', 'id': 2, 'room': '*', 'hash': _hashOf([1]), 'bytes': base64Encode([1])})!['a'], 'gone');
    });

    test('behind a carrier\'s NAT: no inbound address, a new address mid-watch, a link the NAT stopped carrying', () async {
      final net = FakeNet();
      final o = TestRelay(net, 'official.example', share: _official);
      final home = TestRelay(net, 'home.example', public: false, via: o.url, share: _sharing, seed: 9, place: '198.51.100.20')..fed.publicStore = PublicStore(capacity: 1 << 20);
      await net.settle();
      await net.settle();
      await _passMinutes(net, 30);
      // The carrier hands the home connection another address: the link drops and is dialled again from there.
      home.place = '203.0.113.99';
      net.cut(o.url);
      await _passMinutes(net, 3);
      expect(o.fed.linkedTo(home.id), isTrue);
      await _passMinutes(net, 30);
      expect(o.fed.publicBook.isPublic(home.id), isTrue, reason: 'the watch carried over the new address');
      // The NAT stops carrying the link, both ends still open: the home relay hears no pings, gives it up and dials again.
      final before = net.made[o.url]!.length;
      net.made[o.url]!.last.deaf = true;
      await _passMinutes(net, 4);
      expect(net.made[o.url]!.length, greaterThan(before));
      expect(home.fed.publicShare.state, 'public');
      // Nothing ever dialled the home relay: it has no address, and none was needed.
      expect(net.dialled.where((u) => u.contains('home.example')), isEmpty);
    });
  });

  group('range caps', () {
    test('so many from one /24 and in all; another range is still taken', () async {
      final net = FakeNet();
      final n = _net(net, n: 4, places: ['198.51.100.1', '198.51.100.2', '198.51.100.3', '192.0.2.9'], official: const PublicConfig(on: true, watch: _watch, eachRange: 2, all: 3));
      await net.settle();
      await net.settle();
      final states = [for (final r in n.shared) r.fed.publicShare.state];
      expect(states, ['waiting', 'waiting', 'full', 'waiting']);

      // In all: a fifth, from a range of its own, finds no room.
      final fifth = TestRelay(net, 'home9.example', public: false, via: n.official.url, share: _sharing, seed: 40, place: '233.252.0.1');
      await net.settle();
      await net.settle();
      expect(fifth.fed.publicShare.state, 'full');
    });

    test('ranges: an IPv4 /24, an IPv6 /48, the same range written either way', () {
      expect(rangeOf('198.51.100.77'), '198.51.100.0/24');
      expect(rangeOf('::ffff:198.51.100.77'), '198.51.100.0/24');
      expect(rangeOf('2001:db8:aa:1::1'), '2001:db8:aa::/48');
      expect(rangeOf('2001:db8:aa::/48'), '2001:db8:aa::/48');
      expect(rangeOf(''), '');
      final book = PublicBook(const PublicConfig(on: true, eachRange: 1));
      expect(book.hello('a' * 32, '2001:db8:aa:1::1').state, 'waiting');
      expect(book.hello('b' * 32, '2001:db8:aa:ffff::9').state, 'full');
      expect(book.hello('c' * 32, '2001:db8:ab:1::1').state, 'waiting');
      expect(book.hello('d' * 32, '').state, 'full');
    });
  });

  group('placement', () {
    final off = Holder('o' * 32, HolderKind.official);
    final c1 = Holder('1' * 32, HolderKind.circle, left: 50);
    final c2 = Holder('2' * 32, HolderKind.circle, left: 40);
    final p1 = Holder('a' * 32, HolderKind.public, left: 10);
    final p2 = Holder('b' * 32, HolderKind.public, left: 90);

    test('never both copies on public relays, and never a public relay alone', () {
      expect(placeCopies([p1, p2]), isEmpty);
      expect(placeCopies([off, p1, p2]), [off, p2]);
      expect(placeCopies([c1, off, p1]), [c1, p1]);
      expect(placeCopies([p1, c2, c1, off, p2]), [c1, c2]);
      // Placing again beside what is kept.
      expect(placeCopies([p2, off], kept: [p1]), [off]);
      expect(placeCopies([p2], kept: [p1]), isEmpty);
      expect(placeCopies([p2], kept: [off]), [p2]);
      // A relay with no room for it is passed over.
      expect(placeCopies([off, p1, p2], size: 60), [off, p2]);
      expect(placeCopies([off, p1], size: 60), [off]);
    });

    test('copies of history go to one admitted relay, sealed, under names it cannot read back', () {
      final seal = CopySeal(List.filled(32, 7));
      final sealed = seal.seal(utf8.encode('a sealed frame'));
      expect(utf8.decode(seal.open(sealed)!), 'a sealed frame');
      expect(seal.open([...sealed]..[20] ^= 1), isNull);
      expect(CopySeal(List.filled(32, 8)).open(sealed), isNull);
      expect(seal.tag('room x'), seal.tag('room x'));
      expect(seal.tag('room x'), isNot(seal.tag('room y')));
    });
  });

  group('loss', () {
    test('a relay that loses a chunk loses its standing, and the chunk is placed again on another', () async {
      final net = FakeNet();
      final n = _net(net, n: 2);
      await net.settle();
      await net.settle();
      await _passMinutes(net, 61);
      final fed = n.official.fed;
      expect(fed.publicHolders.length, 2);
      final own = _OwnStore(fed.id, fed.publicMover);
      late final Placer placer;
      placer = Placer(
        mover: own,
        candidates: (room) => [Holder(fed.id, HolderKind.official), ...fed.publicHolders],
        onLoss: (relay) => fed.dropPublic(relay),
      );
      fed.onPublicGone = (relay) => placer.lost(relay);

      final bytes = _chunk(2000, 1);
      final hash = _hashOf(bytes);
      final put = await placer.store(_room, hash, bytes);
      expect(put.map((h) => h.kind), [HolderKind.official, HolderKind.public]);
      final first = put[1].relay;
      final firstRelay = n.shared.firstWhere((r) => r.id == first);
      final other = n.shared.firstWhere((r) => r.id != first);
      expect(firstRelay.fed.publicStore!.counts.chunks, 1);

      // It loses it.
      firstRelay.fed.publicStore!.answer({'t': 'chunk-del', 'id': 1, 'room': _room, 'hash': hash});
      final (a, _) = await fed.publicMover.get(first, _room, hash);
      expect(a, Answer.gone);
      await placer.lost(first);
      await net.settle();

      expect(fed.publicBook.isPublic(first), isFalse);
      expect(firstRelay.fed.publicShare.state, 'waiting');
      // Watched again, for twice as long.
      expect(firstRelay.fed.publicShare.wait, _watch * 2);
      expect(placer.index.holders(_room, hash).map((h) => h.relay), [fed.id, other.id]);
      expect(other.fed.publicStore!.counts.chunks, 1);
      expect(placer.index.onlyPublic(_room, hash), isFalse);
      expect(await placer.fetch(_room, hash), bytes);
    });

    test('a relay whose link stays down past the grace has what it held placed again', () async {
      final net = FakeNet();
      final n = _net(net, n: 2);
      await net.settle();
      await net.settle();
      await _passMinutes(net, 61);
      final fed = n.official.fed;
      final own = _OwnStore(fed.id, fed.publicMover);
      final placer = Placer(mover: own, candidates: (room) => [Holder(fed.id, HolderKind.official), ...fed.publicHolders], onLoss: (r) => fed.dropPublic(r));
      final moved = <String>[];
      fed.onPublicGone = (relay) {
        moved.add(relay);
        placer.lost(relay);
      };
      final bytes = _chunk(500, 2);
      final put = await placer.store(_room, _hashOf(bytes), bytes);
      final held = put[1].relay;
      final heldRelay = n.shared.firstWhere((r) => r.id == held);
      heldRelay.fed.stop();
      await _passMinutes(net, 12);
      expect(moved, [held]);
      expect(placer.index.holders(_room, _hashOf(bytes)).map((h) => h.relay), isNot(contains(held)));
      expect(placer.index.holders(_room, _hashOf(bytes)).length, 2);
    });

    test('re-placement never leaves only public copies: with the official copy gone too, nothing goes public alone', () async {
      final index = ChunkIndex();
      final mem = <String, Uint8List>{};
      final mover = _MapMover(mem);
      final placer = Placer(mover: mover, index: index, candidates: (_) => [Holder('o' * 32, HolderKind.official), Holder('a' * 32, HolderKind.public), Holder('b' * 32, HolderKind.public)]);
      final bytes = _chunk(100, 3);
      final hash = _hashOf(bytes);
      expect((await placer.store(_room, hash, bytes)).map((h) => h.relay), ['o' * 32, 'a' * 32]);
      // The public copy lost: placed on the other public relay beside the official copy.
      mem.remove('${'a' * 32}/$hash');
      expect(await placer.lost('a' * 32), 1);
      expect(index.holders(_room, hash).map((h) => h.relay), ['o' * 32, 'b' * 32]);
      // The official copy lost, and no other official or circle relay: nothing more goes on a public relay.
      final p2 = Placer(mover: mover, index: index, candidates: (_) => [Holder('b' * 32, HolderKind.public), Holder('c' * 32, HolderKind.public)]);
      expect(await p2.lost('o' * 32), 0);
      expect(index.holders(_room, hash).map((h) => h.relay), ['b' * 32]);
    });
  });

  group('addresses', () {
    test('a public relay never sees a person\'s address, number or room: only sealed bytes under tags', () async {
      final net = FakeNet();
      final n = _net(net);
      await net.settle();
      await net.settle();
      await _passMinutes(net, 61);
      final fed = n.official.fed;
      const address = '198.51.100.77';
      final ana = Install(), ben = Install();
      await ana.signIn(n.official, from: address);
      await ben.signIn(n.official, from: '192.0.2.200');
      const roomName = 'circle-room-0123456789abcdef';
      final frame = utf8.encode('from ${ana.id} to ${ben.id} in $roomName');
      expect(await fed.keepCopy(roomName, net.clock, frame), isTrue);
      expect(await fed.holdCopy(ben.id, net.clock, frame), isTrue);
      final bytes = _chunk(300, 4);
      expect(await fed.publicMover.put(n.shared.single.id, _room, _hashOf(bytes), bytes), Answer.ok);
      // A packet between the two passes on the official relay as ever: none of it goes to the public relay.
      ana.send(ben.id, [1, 2, 3]);
      await net.settle();
      // A second hop the official relay opens carries only the name of the next official relay.
      unawaited(fed.askPublic(n.shared.single.id, {'t': 'hop-open', 'h': 1, 'to': 'f' * 32}));
      await net.settle();

      final heard = net.made[n.official.url]!.expand((s) => s.heard).toList();
      expect(heard.whereType<List<int>>(), isEmpty, reason: 'no packet is passed to a public relay');
      final text = heard.map(jsonEncode).join('\n');
      for (final secret in [address, '192.0.2.200', ana.id, ben.id, roomName]) {
        expect(text, isNot(contains(secret)));
      }
      // The copies come back to the official relay, opened.
      final back = await fed.copiesOf(roomName, net.clock.subtract(const Duration(minutes: 1)));
      expect(back.map(utf8.decode), [utf8.decode(frame)]);
      // The relay it shares through never names it as anyone's relay.
      expect(fed.homes.of(ana.id), isNull);
    });

    test('second hops: only from an official relay that admitted it, only on to another that did', () async {
      final net = FakeNet();
      final a = TestRelay(net, 'a.example', share: _official);
      final b = TestRelay(net, 'b.example', share: _official, seed: 2);
      final p = TestRelay(net, 'p.example', public: false, via: a.url, keep: [b.url], share: _sharing, seed: 3, place: '203.0.113.9')..fed.publicStore = PublicStore(capacity: 1 << 20);
      final carried = <String>[];
      p.fed.secondHop = (from, open, to) => carried.add('$from>$to');
      await net.settle();
      await net.settle();
      expect(p.fed.carriesSecondHop(a.id, b.id), isFalse, reason: 'not admitted yet');
      await _passMinutes(net, 61);
      expect(p.fed.publicShare.admittedBy, 2);
      expect(p.fed.carriesSecondHop(a.id, b.id), isTrue);
      expect(p.fed.carriesSecondHop(a.id, a.id), isFalse);
      expect(p.fed.carriesSecondHop(a.id, 'c' * 32), isFalse);
      expect(a.fed.secondHopVia(b.id), p.id);
      expect(a.fed.secondHopVia(b.id, tried: {p.id}), isNull);
      unawaited(a.fed.askPublic(p.id, {'t': 'hop-open', 'h': 7, 'to': b.id}));
      unawaited(a.fed.askPublic(p.id, {'t': 'hop-open', 'h': 8, 'to': 'c' * 32}));
      await net.settle();
      expect(carried, ['${a.id}>${b.id}']);
      final toA = net.made[a.url]!.expand((s) => s.other.heard).whereType<Map>();
      expect(toA.where((m) => m['t'] == 'hop-close').map((m) => m['h']), [8]);
    });
  });
}

class _MapMover implements ChunkMover {
  _MapMover(this.mem);
  final Map<String, Uint8List> mem;

  @override
  Future<String> put(String relay, String room, String hash, List<int> bytes) async {
    mem['$relay/$hash'] = Uint8List.fromList(bytes);
    return Answer.ok;
  }

  @override
  Future<(String, Uint8List?)> get(String relay, String room, String hash) async {
    final b = mem['$relay/$hash'];
    return b == null ? (Answer.gone, null) : (Answer.ok, b);
  }

  @override
  Future<String> del(String relay, String room, String hash) async => mem.remove('$relay/$hash') == null ? Answer.gone : Answer.ok;
}

void unawaited(Future<void> f) {}
