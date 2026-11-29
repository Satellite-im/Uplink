import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// Blends (lib/circles/blend.dart, lib/circles/blends.dart): one space shared by several circles, with a key of its
/// own, a signed list of its circles, a circle tag on each message and moderation by circle.

class _Hub {
  final Map<String, List<_Route>> rooms = {};
}

class _Route implements VoiceRoute {
  _Route(this.hub, this.me);
  final _Hub hub;
  @override
  final String me;
  final _events = StreamController<RoomEvent>.broadcast();
  final _packets = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  final _looks = StreamController<({String room, List<String> members})>.broadcast();

  @override
  Future<List<String>> join(String room, String token) async {
    final r = hub.rooms[room] ??= [];
    final others = {for (final o in r) if (o.me != me) o.me}.toList();
    if (!r.contains(this)) r.add(this);
    for (final o in r) {
      if (o.me != me) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
    }
    return others;
  }

  @override
  void leave(String room) => hub.rooms[room]?.remove(this);

  @override
  void send(String room, Uint8List bytes) {
    for (final o in [...?hub.rooms[room]]) {
      if (!identical(o, this)) scheduleMicrotask(() => o._packets.add((room: room, from: me, bytes: bytes)));
    }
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

Future<void> _settle([int ms = 60]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('the parts', () {
    test('an invite goes round as a link and comes back the same; anything else is no invite', () {
      final owner = NetKeys.generate();
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32)), secret = NetCrypto.hex(NetCrypto.randomBytes(32));
      final inv = BlendInvite(seed: seed, secret: secret, hostOwner: NetCrypto.hex(owner.public), hostName: 'Night Owls', hostHue: 'purple', name: 'Lounge', kind: SpaceKind.text);
      expect(inv.link, startsWith('https://gogho.st/join/#b.'));
      for (final text in [inv.link, inv.link.substring(inv.link.indexOf('#') + 1), '  ${inv.link}\n']) {
        final back = BlendInvite.parse(text)!;
        expect([back.seed, back.secret, back.hostOwner, back.hostName, back.hostHue, back.name, back.kind], [seed, secret, NetCrypto.hex(owner.public), 'Night Owls', 'purple', 'Lounge', SpaceKind.text]);
        expect(back.id, blendIdOf(secret));
      }
      expect(BlendInvite.parse('https://gogho.st/join/#c.${'a' * 64}'), isNull, reason: 'a circle\'s link');
      expect(BlendInvite.parse('b.${base64Url.encode(utf8.encode('{"s":"nope"}'))}'), isNull);
    });

    test('a space\'s blend records live in its extra fields, kept by a build that doesn\'t know them', () {
      final s = CircleSpace.make('Lounge');
      final host = BlendHost.fresh().withCircles([BlendCircle.invite()]);
      final hosted = s.withBlendHost(host);
      final back = CircleSpace.fromJson(jsonDecode(jsonEncode(hosted.toJson())))!;
      expect(back.blendHost, host);
      expect(back.isBlend, isTrue);
      expect(back.withBlendHost(null).isBlend, isFalse);
      final guest = BlendGuest(secret: host.circles.first.secret, hostOwner: NetCrypto.hex(NetKeys.generate().public), hostName: 'Owls', hostHue: 'mint');
      expect(CircleSpace.fromJson(jsonDecode(jsonEncode(s.withBlendGuest(guest).toJson())))!.blendGuest, guest);
      expect(host.rotated().epoch, 2);
      expect(host.rotated().key, isNot(host.key));
    });

    test('the list: believed signed by the host\'s owner or an admin with the owner\'s grant; each circle opens its own box only', () async {
      final owner = NetKeys.generate(), admin = NetKeys.generate(), stranger = NetKeys.generate();
      final ownerKey = NetCrypto.hex(owner.public);
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final a = BlendCircle.invite().copyWith(name: 'Rockets', hue: 'coral', joined: 1, mods: ['x']), b = BlendCircle.invite();
      final host = BlendHost.fresh().withCircles([a, b]);
      Future<BlendRoster> by(NetKeys k, {String? grant}) => BlendRoster.make(seed: seed, host: host, hostTag: const BlendTag(id: blendHostId, name: 'Owls', hue: 'mint'), hostMods: [owner.id], signerId: k.id, publicKey: k.public, sign: (m) async => KeysSigner(k).sign(m), grant: grant);

      final r = BlendRoster.fromJson(jsonDecode(jsonEncode((await by(owner)).toJson())))!;
      expect(r.trustedFor(ownerKey), isTrue);
      expect(r.members.map((m) => m.name), ['Owls', 'Rockets'], reason: 'the host first, then those that accepted');
      expect(r.keyFor(a.secret), NetCrypto.unhex(host.key));
      expect(r.keyFor(b.secret), NetCrypto.unhex(host.key), reason: 'an invite not yet taken up has its box already');
      expect(r.keyFor(NetCrypto.hex(NetCrypto.randomBytes(32))), isNull);
      expect(BlendRoster.unbox(seed, host.epoch, b.secret, r.boxes[a.id]!), isNull, reason: 'one circle can\'t open another\'s box');

      expect((await by(stranger)).trustedFor(ownerKey), isFalse);
      final grant = NetCrypto.hex(await KeysSigner(owner).sign(CircleManifest.grantMessage(ownerKey, admin.id)));
      expect((await by(admin, grant: grant)).trustedFor(ownerKey), isTrue);
      expect((await by(admin)).trustedFor(ownerKey), isFalse, reason: 'an admin without the owner\'s grant');
      final tampered = (await by(owner)).toJson()..['b'] = ((await by(owner)).toJson()['b'] as String).replaceAll('Rockets', 'Rocketz');
      expect(BlendRoster.fromJson(tampered)!.trustedFor(ownerKey), isFalse);
    });

    test('the keys: sealed under the newest, opened by epoch, older ones stale after the grace, the seed\'s key marked plain', () {
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final base = NetCrypto.randomBytes(32);
      final keys = BlendKeys();
      var now = 1000000;
      keys.clock = () => now;
      expect(keys.seal(seed, base, 'space', [1, 2, 3]), isNull, reason: 'nothing before the key');
      final k1 = NetCrypto.randomBytes(32), k2 = NetCrypto.randomBytes(32);
      expect(keys.take(seed, 1, k1), isTrue);
      final one = keys.seal(seed, base, 'space', utf8.encode('one'))!;
      expect(utf8.decode(keys.open(seed, base, 'space', one).clear!), 'one');
      expect(keys.open(seed, base, 'call', one).clear, isNull, reason: 'apart for each purpose');

      final other = BlendKeys();
      final o = other.open(seed, base, 'space', one);
      expect([o.clear, o.unknown], [null, true], reason: 'a key not held is asked for');

      keys.take(seed, 2, k2);
      expect(keys.open(seed, base, 'space', one).stale, isFalse, reason: 'within the grace');
      now += BlendKeys.grace.inMilliseconds + 1;
      expect(keys.open(seed, base, 'space', one).stale, isTrue);
      expect(keys.open(seed, base, 'space', keys.seal(seed, base, 'space', [9])!).stale, isFalse);

      final plain = keys.open(seed, base, 'space', NetCrypto.seal(base, utf8.encode('{}')));
      expect(plain.plain, isTrue);
      final copy = BlendKeys()..load(jsonDecode(jsonEncode(keys.toJson())));
      expect(copy.newest(seed), 2);
      expect(copy.keyOf(seed, 1), k1);
    });
  });

  group('circles', () {
    late Circles host, guest;
    late Circle owls, rockets;
    final ownerKeys = NetKeys.generate(), guestKeys = NetKeys.generate();

    setUp(() async {
      final hub = _Hub();
      BlendKeys.app.clear();
      host = Circles.forTest(signer: KeysSigner(ownerKeys), route: _Route(hub, ownerKeys.id));
      guest = Circles.forTest(signer: KeysSigner(guestKeys), route: _Route(hub, guestKeys.id));
      owls = (await host.make(name: 'Night Owls', hue: 'purple', spaces: [CircleSpace.make('Lounge')]))!;
      rockets = (await guest.make(name: 'Rockets', hue: 'coral'))!;
    });

    tearDown(() async {
      await host.clear();
      await guest.clear();
    });

    test('a space made a blend, a circle invited, the invite taken up: listed in both, owned by the host, its key held', () async {
      final seed = owls.spaces.first.seed;
      expect(await host.blends.enable(owls, seed), isTrue);
      var space = host.bySeed(owls.seed)!.space(seed)!;
      expect(space.blendHost!.epoch, 1);
      expect(host.bySeed(owls.seed)!.channelOf(space).blend, isTrue);
      await _settle();
      expect(BlendKeys.app.newest(seed), 1, reason: 'the host\'s key is taken from its record');

      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      expect(host.bySeed(owls.seed)!.space(seed)!.blendHost!.circles.single.id, inv.id);
      final again = BlendInvite.parse(inv.link)!;
      expect(guest.blends.whyNot(rockets, again), isNull);
      expect(await guest.blends.accept(rockets, again), isTrue);
      final listed = guest.bySeed(rockets.seed)!.space(seed)!;
      expect(listed.blendGuest!.hostName, 'Night Owls');
      final ch = guest.bySeed(rockets.seed)!.channelOf(listed);
      expect([ch.blend, ch.owner, ch.circle], [true, owls.owner, rockets.seed], reason: 'everyone believes the host owner\'s roster');
      expect(guest.blends.tagFor(ch), BlendTag(id: inv.id, name: 'Rockets', hue: 'coral'));
      expect(guest.blends.whyNot(guest.bySeed(rockets.seed)!, again), contains('already'));
    });

    test('at most eight circles; a circle taken out makes a new key; ending the blend leaves the space the host\'s alone', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final ids = <String>[];
      for (var i = 0; i < blendCirclesMax - 1; i++) {
        ids.add((await host.blends.invite(host.bySeed(owls.seed)!, seed))!.id);
      }
      expect(await host.blends.invite(host.bySeed(owls.seed)!, seed), isNull, reason: 'the host and seven more');
      expect(await host.blends.removeCircle(host.bySeed(owls.seed)!, seed, ids.first), isTrue);
      final h = host.bySeed(owls.seed)!.space(seed)!.blendHost!;
      expect([h.epoch, h.circles.length], [2, blendCirclesMax - 2]);
      await _settle();
      expect(BlendKeys.app.newest(seed), 2);
      expect(await host.blends.disable(host.bySeed(owls.seed)!, seed), isTrue);
      expect(host.bySeed(owls.seed)!.space(seed)!.isBlend, isFalse);
      expect(BlendKeys.app.has(seed), isFalse);
    });

    test('the list and the greeting: the guest takes the key from its box, the host fills in the guest\'s name and moderators', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      await guest.blends.accept(rockets, inv);
      BlendKeys.app.clear();
      final r = (await host.blends.rosterFor(host.bySeed(owls.seed)!, seed))!;
      final gr = guest.bySeed(rockets.seed)!;
      final room = HangoutRoom(channel: gr.channelOf(gr.space(seed)!), route: _Route(_Hub(), guestKeys.id), name: 'Ben');
      guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r.toJson()))});
      expect(BlendKeys.app.keyOf(seed, 1), NetCrypto.unhex(host.bySeed(owls.seed)!.space(seed)!.blendHost!.key));
      expect(guest.blends.outOf(seed), isFalse);

      final hi = (await guest.blends.hiFor(gr, seed))!;
      final hr = host.bySeed(owls.seed)!;
      host.blends.heard(HangoutRoom(channel: hr.channelOf(hr.space(seed)!), route: _Route(_Hub(), ownerKeys.id), name: 'Ava'), guestKeys.id, jsonDecode(jsonEncode(hi)) as Map<String, dynamic>);
      await _settle();
      final g = host.bySeed(owls.seed)!.space(seed)!.blendHost!.circles.single;
      expect([g.name, g.hue, g.owner, g.mods, g.pending], ['Rockets', 'coral', rockets.owner, [guestKeys.id], false]);
      expect(host.blends.membersOf(seed).map((m) => m.name), ['Night Owls', 'Rockets']);
      final ch = hr.channelOf(hr.space(seed)!);
      final theirs = NetKeys.generate().id;
      expect(host.blends.mayModerate(ch, guestKeys.id, theirs, BlendTag(id: g.id, name: 'Rockets')), isTrue, reason: 'their own people');
      expect(host.blends.mayModerate(ch, guestKeys.id, theirs, const BlendTag(id: blendHostId, name: 'Night Owls')), isFalse, reason: 'not the host\'s');

      // Taken out: the next list has no box for them, and they know it.
      await host.blends.removeCircle(host.bySeed(owls.seed)!, seed, g.id);
      final r2 = (await host.blends.rosterFor(host.bySeed(owls.seed)!, seed))!;
      guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r2.toJson()))});
      expect(guest.blends.outOf(seed), isTrue);
    });

    test('moderation: the host\'s owner and admins anyone, a guest\'s owner its own people only', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final ch = host.bySeed(owls.seed)!.channelOf(host.bySeed(owls.seed)!.space(seed)!);
      final someone = NetKeys.generate().id;
      expect(host.blends.mayModerate(ch, ownerKeys.id, someone, null), isTrue);
      expect(host.blends.mayModerate(ch, someone, ownerKeys.id, null), isFalse, reason: 'nobody moderates the host\'s owner');
      expect(host.blends.mayModerate(ch, guestKeys.id, someone, const BlendTag(id: 'abc', name: 'Rockets')), isFalse, reason: 'not in the list yet');
    });
  });

  group('one chat across circles', () {
    test('both circles read each other under the blend\'s key, each message tagged; a circle without its box reads nothing after', () async {
      final hub = _Hub();
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final owner = NetKeys.generate(), ava = NetKeys.generate(), ben = NetKeys.generate();
      final hostOwner = NetCrypto.hex(owner.public);
      final hostKeys = BlendKeys(), guestKeys = BlendKeys(), gone = BlendKeys();
      final k1 = NetCrypto.randomBytes(32);
      for (final k in [hostKeys, guestKeys, gone]) {
        k.take(seed, 1, k1);
      }
      HangoutRoom room(NetKeys who, String name, BlendKeys keys, BlendTag tag) =>
          HangoutRoom(channel: VoiceChannel(seed: seed, name: 'Lounge', kind: SpaceKind.text, owner: hostOwner, circle: 'c', blend: true), route: _Route(hub, who.id), name: name, signer: KeysSigner(who))
            ..blendKeys = keys
            ..blendTag = (() => tag);
      final a = room(ava, 'Ava', hostKeys, const BlendTag(id: blendHostId, name: 'Night Owls', hue: 'purple'));
      final b = room(ben, 'Ben', guestKeys, const BlendTag(id: 'g1', name: 'Rockets', hue: 'coral'));
      final c = room(NetKeys.generate(), 'Cy', gone, const BlendTag(id: 'g2', name: 'Comets'));
      for (final r in [a, b, c]) {
        await r.open();
      }
      await _settle();
      expect(a.send('anyone up for a game?'), isTrue);
      await _settle();
      final heard = b.messages.single;
      expect([heard.text, heard.circle?.name, heard.circle?.id], ['anyone up for a game?', 'Night Owls', blendHostId]);
      expect(a.present[ben.id]?.circle?.name, 'Rockets', reason: 'the greeting says the circle too');

      // A plain message (sealed with the seed's key alone, which every circle that was ever in holds) is no message.
      c.sayPlain({'t': 'msg', 'id': 'p1', 'x': 'sneaky', 'at': 1, 'n': 'Cy'});
      await _settle();
      expect(a.messages.any((m) => m.text == 'sneaky'), isFalse);

      // Comets taken out: a new key for the rest.
      final k2 = NetCrypto.randomBytes(32);
      hostKeys.take(seed, 2, k2);
      guestKeys.take(seed, 2, k2);
      b.send('after');
      await _settle();
      expect(a.messages.any((m) => m.text == 'after'), isTrue);
      expect(c.messages.any((m) => m.text == 'after'), isFalse);
      for (final r in [a, b, c]) {
        await r.close();
      }
    });

    test('the blend\'s own words come to the circles only sealed with the seed\'s key', () async {
      final hub = _Hub();
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final k = BlendKeys()..take(seed, 1, NetCrypto.randomBytes(32));
      final heard = <String>[];
      HangoutRoom room(NetKeys who) => HangoutRoom(channel: VoiceChannel(seed: seed, name: 'L', kind: SpaceKind.text, circle: 'c', blend: true), route: _Route(hub, who.id), name: 'x', signer: KeysSigner(who))..blendKeys = k;
      final a = room(NetKeys.generate())..onBlend = (from, m) => heard.add('${m['t']}');
      final b = room(NetKeys.generate());
      await a.open();
      await b.open();
      await _settle();
      b.sayPlain({'t': 'blend?'});
      b.signal({'t': 'blend-hi'});
      await _settle();
      expect(heard, ['blend?'], reason: 'under the blend\'s key, a guest\'s member could pass one off');
      await a.close();
      await b.close();
    });
  });
}
