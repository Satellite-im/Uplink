import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/friends/buddies.dart';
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
      expect(inv.link, startsWith('https://satellite.im/join/#b.'));
      for (final text in [inv.link, inv.link.substring(inv.link.indexOf('#') + 1), '  ${inv.link}\n']) {
        final back = BlendInvite.parse(text)!;
        expect([back.seed, back.secret, back.hostOwner, back.hostName, back.hostHue, back.name, back.kind], [seed, secret, NetCrypto.hex(owner.public), 'Night Owls', 'purple', 'Lounge', SpaceKind.text]);
        expect(back.id, blendIdOf(secret));
      }
      expect(BlendInvite.parse('https://gogho.st/join/#c.${'a' * 64}'), isNull, reason: 'a circle\'s link');
      expect(BlendInvite.parse('b.${base64Url.encode(utf8.encode('{"s":"nope"}'))}'), isNull);
    });

    test('the invite\'s link is short, says when it was made, and one from 0.12.63 is still read', () {
      final ownerKey = NetCrypto.hex(NetKeys.generate().public);
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32)), secret = NetCrypto.hex(NetCrypto.randomBytes(32));
      const made = 1764400000000;
      final inv = BlendInvite(seed: seed, secret: secret, hostOwner: ownerKey, hostName: 'Night Owls', hostHue: 'purple', name: 'Owls × Rockets', kind: SpaceKind.voice, made: made);
      expect(inv.link.length, lessThan(230), reason: 'it was some 380 letters as JSON: short enough now for a QR code a phone reads across a table');
      final back = BlendInvite.parse(inv.link)!;
      expect([back.seed, back.secret, back.hostOwner, back.made, back.name, back.hostName, back.hostHue, back.kind], [seed, secret, ownerKey, made, 'Owls × Rockets', 'Night Owls', 'purple', SpaceKind.voice]);

      // As 0.12.63 wrote it: a JSON object, which says nothing of when.
      final old = 'https://gogho.st/join/#b.${base64Url.encode(utf8.encode(jsonEncode({'s': seed, 'x': secret, 'o': ownerKey, 'hn': 'Night Owls', 'hh': 'purple', 'n': 'Lounge', 'k': 'text'}))).replaceAll('=', '')}';
      final was = BlendInvite.parse(old)!;
      expect([was.seed, was.secret, was.name, was.kind, was.made], [seed, secret, 'Lounge', SpaceKind.text, 0]);

      // Among other words, as its text has it, without what ends the sentence after it.
      expect(inv.words, contains('Night Owls invites your circle into Owls × Rockets'));
      expect(BlendInvite.linkIn('${inv.words}.'), inv.link);
      expect(BlendInvite.parse('${inv.words}.')!.secret, secret);
      expect(BlendInvite.linkIn('see https://gogho.st/join/#c.${'a' * 64}'), isNull, reason: 'a circle\'s link');
      expect(BlendInvite.linkIn('nothing here'), isNull);

      // Good for a week.
      expect(back.lapsed(made + blendInviteLasts.inMilliseconds - 1), isFalse);
      expect(back.lapsed(made + blendInviteLasts.inMilliseconds + 1), isTrue);
      expect(was.lapsed(made * 2), isFalse, reason: 'one that doesn\'t say when it was made is the host\'s to take back');
    });

    test('the host\'s record of an invite says who it went to, and it lapses a week after it was made', () {
      const day = Duration.millisecondsPerDay;
      final g = BlendCircle.invite(at: 1000, to: '  Maya Chen ');
      expect([g.to, g.pending, g.lapsed(1000 + 7 * day + 1), g.lapsed(1000 + 6 * day)], ['Maya Chen', true, true, false]);
      expect(BlendCircle.fromJson(jsonDecode(jsonEncode(g.toJson()))), g);
      expect(g.copyWith(joined: 5).lapsed(1000 + 99 * day), isFalse, reason: 'one taken up is no invite any more');
      expect([g.daysLeft(1000), g.daysLeft(1000 + 3 * day), g.daysLeft(1000 + 6 * day + (day * 0.7).round()), g.daysLeft(1000 + 30 * day)], [7, 4, 0, 0]);
      final in1 = BlendCircle.invite().copyWith(name: 'Rockets', joined: 9);
      final host = BlendHost.fresh().withCircles([g, in1]);
      expect([host.waiting, host.joined, host.room], [[g], [in1], blendCirclesMax - 3]);

      // Only a space another circle is in is drawn as a blend: one just opened to blend is still its kind.
      final s = CircleSpace.make('Lounge');
      expect([s.withBlendHost(BlendHost.fresh().withCircles([g])).isBlended, s.withBlendHost(host).isBlended], [false, true]);
      expect(s.withBlendGuest(BlendGuest(secret: g.secret, hostOwner: NetCrypto.hex(NetKeys.generate().public))).isBlended, isTrue);
    });

    test('the list says when each circle came in', () async {
      final owner = NetKeys.generate();
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final a = BlendCircle.invite().copyWith(name: 'Rockets', joined: 1764400000123);
      final r = await BlendRoster.make(seed: seed, host: BlendHost.fresh().withCircles([a]), hostTag: const BlendTag(id: blendHostId, name: 'Owls'), hostMods: [owner.id], signerId: owner.id, publicKey: owner.public, sign: (m) async => KeysSigner(owner).sign(m));
      final back = BlendRoster.fromJson(jsonDecode(jsonEncode(r.toJson())))!;
      expect(back.trustedFor(NetCrypto.hex(owner.public)), isTrue);
      expect([back.members.first.joined, back.members.last.joined], [0, 1764400000123]);
    });

    test('the join page reads an invite as the app does (site/join/voice.js)', () async {
      if ((await Process.run('which', ['node'])).exitCode != 0) return markTestSkipped('no node on this machine');
      final ownerKey = NetCrypto.hex(NetKeys.generate().public);
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32)), secret = NetCrypto.hex(NetCrypto.randomBytes(32));
      final inv = BlendInvite(seed: seed, secret: secret, hostOwner: ownerKey, hostName: 'Night Öwls', hostHue: 'purple', name: 'Owls × Rockets ✨', kind: SpaceKind.text, made: 1764400000000);
      final old = 'https://gogho.st/join/#b.${base64Url.encode(utf8.encode(jsonEncode({'s': seed, 'x': secret, 'o': ownerKey, 'hn': 'Night Owls', 'hh': 'purple', 'n': 'Lounge'}))).replaceAll('=', '')}';
      const code = "const m = await import(process.argv[1]); console.log(JSON.stringify(process.argv.slice(2).map((l) => m.readBlendLink(l.slice(l.indexOf('#'))))));";
      final ran = await Process.run('node', ['--input-type=module', '-e', code, '${Directory.current.path}/site/join/voice.js', inv.link, old, 'https://gogho.st/join/#c.${'a' * 64}', '#$seed.TG91bmdl']);
      expect(ran.exitCode, 0, reason: '${ran.stderr}');
      final read = jsonDecode('${ran.stdout}'.trim()) as List;
      expect(read[0], {'name': 'Owls × Rockets ✨', 'host': 'Night Öwls', 'made': 1764400000000, 'relay': ''});
      expect(read[1], {'name': 'Lounge', 'host': 'Night Owls', 'made': 0, 'relay': ''});
      expect([read[2], read[3]], [null, null], reason: 'a circle\'s link and a space\'s are not a blend\'s invite');
      // And the page hands it on rather than calling it no space.
      final page = File('site/join/index.html').readAsStringSync();
      expect(page, contains('readBlendLink(location.hash)'));
      expect(page, contains("'ghostmsg://join/' + location.hash"));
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

    test('a friend is sent an invite of their own in the app: it waits on their device until one of their circles takes it up', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final maya = Buddy(username: 'maya', id: guestKeys.id, key: NetCrypto.hex(guestKeys.public), name: 'Maya Chen');
      final sent = <Map<String, Object?>>[];
      host.blends.sendOverride = (f, body) async {
        sent.add(body);
        return true;
      };
      expect(await host.blends.sendInvites(host.bySeed(owls.seed)!, seed, [maya]), isEmpty);
      final waiting = host.bySeed(owls.seed)!.space(seed)!.blendHost!.waiting.single;
      expect([waiting.to, sent.single['t']], ['Maya Chen', 'blend-invite'], reason: 'the host\'s admins see who it went to');

      // On Maya's device: offered, put off, then taken up by her circle.
      final link = sent.single['l'] as String;
      final o = guest.blends.offer(link, from: 'Ava')!;
      expect([o.from, o.invite.name, o.invite.hostName, o.fresh, guest.blends.offerNow?.id], ['Ava', 'Lounge', 'Night Owls', true, o.id]);
      guest.blends.laterOffer(o.id);
      expect([guest.blends.offerNow, guest.blends.offers.single.later], [null, true]);
      expect(guest.blends.offer(link)!.from, 'Ava', reason: 'opened again as a link, it is still Ava\'s');
      expect(await guest.blends.accept(rockets, o.invite), isTrue);
      expect(guest.blends.offers, isEmpty, reason: 'answered');
      expect(guest.blends.offer(link), isNull, reason: 'a circle here took this very invite up');

      // Someone who can't be reached: no invite is left waiting for them, and no new key is made over it.
      host.blends.sendOverride = (f, body) async => false;
      final epoch = host.bySeed(owls.seed)!.space(seed)!.blendHost!.epoch;
      expect(await host.blends.sendInvites(host.bySeed(owls.seed)!, seed, [maya]), [maya]);
      final after = host.bySeed(owls.seed)!.space(seed)!.blendHost!;
      expect([after.circles.length, after.epoch], [1, epoch]);
      host.blends.sendOverride = null;
    });

    test('another circle of one\'s own is brought in at a press, with no code; in both, it is written as the one last opened from', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      expect(host.blends.blended(seed), isFalse, reason: 'opened to blend, with nobody else in it yet');
      final comets = (await host.make(name: 'Comets', hue: 'mint'))!;
      expect(await host.blends.bringIn(host.bySeed(owls.seed)!, seed, comets), isTrue);
      await _settle();
      final listed = host.bySeed(comets.seed)!.space(seed)!;
      expect(listed.blendGuest!.hostName, 'Night Owls');
      final g = host.bySeed(owls.seed)!.space(seed)!.blendHost!.circles.single;
      expect([g.pending, g.name, g.hue, g.to, g.owner], [false, 'Comets', 'mint', 'Comets', comets.owner], reason: 'filled in here: a device does not hear its own greeting');
      expect(host.blends.blended(seed), isTrue);
      expect(host.blends.circlesHere(seed).map((c) => c.name), ['Night Owls', 'Comets']);

      final asOwls = host.bySeed(owls.seed)!.channelOf(host.bySeed(owls.seed)!.space(seed)!), asComets = host.bySeed(comets.seed)!.channelOf(listed);
      expect(host.blends.speaksFrom(seed)!.name, 'Night Owls', reason: 'the host\'s until another is chosen');
      host.blends.cameBy(asComets);
      expect([host.blends.channelAs(asOwls).circle, host.blends.tagFor(host.blends.channelAs(asOwls))!.name], [comets.seed, 'Comets'], reason: 'whichever circle\'s list asks for the room');
      host.blends.speakFrom(host.bySeed(owls.seed)!, seed);
      expect(host.blends.channelAs(asComets).circle, owls.seed);

      expect(await host.blends.bringIn(host.bySeed(owls.seed)!, seed, host.bySeed(comets.seed)!), isFalse, reason: 'in it already');
      expect(await host.blends.bringIn(host.bySeed(owls.seed)!, seed, host.bySeed(owls.seed)!), isFalse, reason: 'it hosts it');
    });

    test('an invite nobody took up in a week is taken back with a new key; a circle that came in stays', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final unused = (await host.blends.invite(host.bySeed(owls.seed)!, seed, to: 'Maya'))!;
      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      await guest.blends.accept(rockets, inv);
      final gr = guest.bySeed(rockets.seed)!, hr = host.bySeed(owls.seed)!;
      host.blends.heard(HangoutRoom(channel: hr.channelOf(hr.space(seed)!), route: _Route(_Hub(), ownerKeys.id), name: 'Ava'), guestKeys.id, jsonDecode(jsonEncode((await guest.blends.hiFor(gr, seed))!)) as Map<String, dynamic>);
      await _settle();
      final later = DateTime.now().millisecondsSinceEpoch + blendInviteLasts.inMilliseconds + 60000;
      expect(unused.lapsed(later), isTrue);
      await host.blends.sweepLapsed(now: later);
      var h = host.bySeed(owls.seed)!.space(seed)!.blendHost!;
      expect([h.circles.map((c) => c.id).toList(), h.epoch], [[inv.id], 2], reason: 'whoever holds the lapsed invite could have read the blend with it');
      await host.blends.sweepLapsed(now: later);
      h = host.bySeed(owls.seed)!.space(seed)!.blendHost!;
      expect(h.epoch, 2, reason: 'nothing more lapsed: no key made for nothing');

      // And on the other side, a lapsed invite is said to be, and not taken up.
      final stale = BlendInvite(seed: seed, secret: NetCrypto.hex(NetCrypto.randomBytes(32)), hostOwner: owls.owner, hostName: 'Night Owls', hostHue: 'purple', name: 'Den', kind: SpaceKind.voice, made: DateTime.now().millisecondsSinceEpoch - 8 * Duration.millisecondsPerDay);
      final comets = (await guest.make(name: 'Comets'))!;
      expect(guest.blends.whyNot(comets, stale), contains('lapsed'));
      expect(await guest.blends.accept(comets, stale), isFalse);
    });

    test('a circle taken out is told, and its room says nothing more; the chat is told who came and went', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      await guest.blends.accept(rockets, inv);
      final gr = guest.bySeed(rockets.seed)!, hr = host.bySeed(owls.seed)!;
      final came = <String>[];
      host.blends.onCame = (seed, circle, space) => came.add('$circle joined $space');
      final hostRoom = HangoutRoom(channel: hr.channelOf(hr.space(seed)!), route: _Route(_Hub(), ownerKeys.id), name: 'Ava');
      host.blends.heard(hostRoom, guestKeys.id, jsonDecode(jsonEncode((await guest.blends.hiFor(gr, seed))!)) as Map<String, dynamic>);
      await _settle();
      final r1 = (await host.blends.rosterFor(host.bySeed(owls.seed)!, seed))!;
      // Another of the host circle's devices hears the list: its chat is told, and whoever manages the blend there too.
      host.blends.heard(hostRoom, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r1.toJson()))});
      expect(came, ['Rockets joined Lounge']);
      expect(host.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend']);

      final hub = _Hub();
      final room = HangoutRoom(channel: gr.channelOf(gr.space(seed)!), route: _Route(hub, guestKeys.id), name: 'Ben', signer: KeysSigner(guestKeys));
      guest.blends.wire(room);
      await room.open();
      guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r1.toJson()))});
      expect([room.outOfBlend, room.mayWrite, room.send('hello')], [false, true, true]);
      expect(guest.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend']);

      // Taken out: the next list has no box for them.
      await host.blends.removeCircle(host.bySeed(owls.seed)!, seed, inv.id);
      final r2 = (await host.blends.rosterFor(host.bySeed(owls.seed)!, seed))!;
      guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r2.toJson()))});
      expect(guest.blends.outOf(seed), isTrue);
      expect([room.outOfBlend, room.mayWrite, room.waitingForKey], [true, false, false]);
      expect(room.send('am I still here?'), isFalse, reason: 'it looked sent, sealed under a key nobody takes any more, and reached no one');
      expect(room.messages.map((m) => m.text), ['hello']);
      expect(guest.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend', 'Rockets left the blend']);
      host.blends.heard(hostRoom, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r2.toJson()))});
      expect(host.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend', 'Rockets left the blend']);
      expect(came, ['Rockets joined Lounge'], reason: 'said once');
      await room.close();
      host.blends.onCame = null;
    });

    // GMFB-84; Matt, 2026-12-01: "When I start a blend, within a minute or two my other circle joins and leaves the blend
    // over and over (up to 6 times)".
    test('a list said late by a host device that hadn\'t heard a circle come in neither takes its place nor has it leave', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      await guest.blends.accept(rockets, inv);
      final gr = guest.bySeed(rockets.seed)!;
      // What a second device of the host holds before the guest's hi reaches it: the circle invited, not yet in.
      final behind = host.bySeed(owls.seed)!;
      final staleHost = host.blends.hostOf(seed)!.host;
      final hostRoom = HangoutRoom(channel: behind.channelOf(behind.space(seed)!), route: _Route(_Hub(), ownerKeys.id), name: 'Ava');
      host.blends.heard(hostRoom, guestKeys.id, jsonDecode(jsonEncode((await guest.blends.hiFor(gr, seed))!)) as Map<String, dynamic>);
      await _settle();
      final current = host.bySeed(owls.seed)!;
      final r1 = (await host.blends.rosterFor(current, seed))!;
      expect(r1.member(inv.id), isNotNull);
      expect(r1.version, current.manifest.version, reason: 'says which manifest it was made from');
      // The lagging device's list: the same key, said a moment later, from the older manifest, without the circle.
      final stale = await BlendRoster.make(
        seed: seed,
        host: staleHost,
        hostTag: const BlendTag(id: blendHostId, name: 'Owls'),
        hostMods: [ownerKeys.id],
        signerId: ownerKeys.id,
        publicKey: ownerKeys.public,
        sign: (m) async => KeysSigner(ownerKeys).sign(m),
        at: r1.at + 5000,
        version: behind.manifest.version,
      );
      expect(stale.epoch, r1.epoch);
      expect(stale.member(inv.id), isNull);
      expect(r1.olderThan(stale), isFalse, reason: 'from an older manifest: older, whatever its time');
      final hub = _Hub();
      final room = HangoutRoom(channel: gr.channelOf(gr.space(seed)!), route: _Route(hub, guestKeys.id), name: 'Ben', signer: KeysSigner(guestKeys));
      guest.blends.wire(room);
      await room.open();
      for (final r in [r1, stale, r1, stale]) {
        guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(r.toJson()))});
      }
      expect(guest.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend'], reason: 'joined once, never left');
      expect(guest.blends.outOf(seed), isFalse);
      // A list from a build before the version was said, later in time: taken, but a circle missing from a list of the
      // same key is still not noted gone.
      final oldBuild = await BlendRoster.make(seed: seed, host: staleHost, hostTag: const BlendTag(id: blendHostId, name: 'Owls'), hostMods: [ownerKeys.id], signerId: ownerKeys.id, publicKey: ownerKeys.public, sign: (m) async => KeysSigner(ownerKeys).sign(m), at: r1.at + 9000);
      guest.blends.heard(room, ownerKeys.id, {'t': 'blend', 'r': jsonDecode(jsonEncode(oldBuild.toJson()))});
      expect(guest.blends.notesIn(seed).map((n) => n.line), ['Rockets joined the blend']);
      await room.close();
    });

    test('a circle\'s system space is told of a blend added to it, and of leaving one', () async {
      final seed = owls.spaces.first.seed;
      await host.blends.enable(owls, seed);
      final inv = (await host.blends.invite(host.bySeed(owls.seed)!, seed))!;
      final was = guest.bySeed(rockets.seed)!.manifest;
      await guest.blends.accept(rockets, inv);
      final now = guest.bySeed(rockets.seed)!.manifest;
      final added = systemNotesBetween(was, now, nameOf: (_) => '', at: 5).single;
      expect([added.kind, added.line], [SystemNoteKind.blendAdded, 'Lounge was added: a blend with Night Owls']);
      expect(CircleSystemNote.fromJson(jsonDecode(jsonEncode(added.toJson())))!.line, added.line);
      expect(guest.systemNotesIn(guest.bySeed(rockets.seed)!).map((n) => n.kind), contains(SystemNoteKind.blendAdded));
      expect(systemNotesBetween(now, was, nameOf: (_) => '', at: 6).single.line, 'The circle left Lounge, the blend with Night Owls');
      // The host's own space opened to blend is no blend added to it.
      expect(systemNotesBetween(owls.manifest, host.bySeed(owls.seed)!.manifest, nameOf: (_) => '', at: 7), isEmpty);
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

    test('two keys under one epoch: the host\'s record settles it, and what was said under the other goes again', () async {
      // Matt, 2026-12-06: his Fold's lines in Alpha Testers' General reached nobody. Two of the host's devices made
      // epoch 3 at once; the circle's record kept the Mac's, and the Fold sealed under its own for good.
      final hub = _Hub();
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final fold = NetKeys.generate(), mac = NetKeys.generate();
      final foldKeys = BlendKeys(), macKeys = BlendKeys();
      final right = NetCrypto.randomBytes(32), wrong = NetCrypto.randomBytes(32);
      foldKeys.take(seed, 3, wrong);
      macKeys.take(seed, 3, right);
      HangoutRoom room(NetKeys who, BlendKeys keys) =>
          HangoutRoom(channel: VoiceChannel(seed: seed, name: 'General', kind: SpaceKind.text, circle: 'c', blend: true), route: _Route(hub, who.id), name: 'x', signer: KeysSigner(who))..blendKeys = keys;
      final f = room(fold, foldKeys), m = room(mac, macKeys);
      await f.open();
      await m.open();
      await _settle();
      f.send('from the Fold');
      m.send('from the Mac');
      await _settle();
      expect(m.messages.any((x) => x.text == 'from the Fold'), isFalse, reason: 'the split, as it was');
      expect(f.messages.any((x) => x.text == 'from the Mac'), isFalse);

      // Not from anything but the record: a key held for an epoch stays.
      expect(foldKeys.take(seed, 3, right), isFalse);
      expect(foldKeys.settled(seed), isFalse);
      // From the record: replaced, and the chat says its own again and asks for what it missed.
      expect(foldKeys.take(seed, 3, right, settle: true), isTrue);
      expect(foldKeys.take(seed, 3, right, settle: true), isFalse, reason: 'the same key is nothing new');
      await _settle();
      expect(m.messages.where((x) => x.text == 'from the Fold').length, 1);
      expect(f.messages.where((x) => x.text == 'from the Mac').length, 1);
      f.send('after');
      await _settle();
      expect(m.messages.any((x) => x.text == 'after'), isTrue);
      await f.close();
      await m.close();
    });

    test('a key replaced before the chat opens is settled once it does, through a restart', () async {
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final keys = BlendKeys()..take(seed, 3, NetCrypto.randomBytes(32));
      expect(keys.take(seed, 3, NetCrypto.randomBytes(32), settle: true), isTrue);
      final again = BlendKeys()..load(jsonDecode(jsonEncode(keys.toJson())));
      expect(again.newest(seed), 3);
      expect(again.settled(seed), isTrue);
      expect(again.settled(seed), isFalse, reason: 'once');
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
