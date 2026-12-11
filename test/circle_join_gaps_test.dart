import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/hub_pair.dart';
import 'support/relay_net.dart';

/// What the live circle tests found (test/live/circles_*_live_test.dart, 2026-12-11), each caught here on a real hub in
/// memory (test/support/relay_net.dart), which keeps what a room is said to keep and hands it over oldest first, as
/// the relays do: someone invited after the circle's key changed is handed it as they come; a link opened while nobody
/// of the circle is online still brings its manifest; a space that denies someone writing drops what they write on
/// every device; someone let back after a ban is not put out again by the room's history; and the circle's maker hears
/// of whoever joins.
class _Person {
  _Person(this.name, this.keys, this.hub, this.circles);
  final String name;
  final NetKeys keys;
  final HubCarrier hub;
  final Circles circles;
  String get id => keys.id;
  Circle held(Circle c) => circles.bySeed(c.seed)!;
  int epoch(Circle c) => circles.keys?.current(c.seed)?.epoch ?? 0;
}

Future<void> _until(bool Function() ok, String Function() why, {Duration within = const Duration(seconds: 8)}) async {
  final end = DateTime.now().add(within);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) fail(why());
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Circle _copy(Circle c) => Circle.fromJson(jsonDecode(jsonEncode(c.toJson())))!;

void main() {
  late RelayNet net;
  late MemoryHub box;
  final people = <_Person>[];
  final rooms = <HangoutRoom>[];

  setUp(() {
    HubCarrier.joinSettles = const Duration(milliseconds: 50);
    Circles.outSettles = const Duration(milliseconds: 400);
    net = RelayNet();
    box = net.relay('box.test');
  });
  tearDown(() async {
    for (final r in rooms) {
      await r.close();
    }
    rooms.clear();
    for (final p in people) {
      await p.circles.clear();
      await p.hub.stop();
    }
    people.clear();
    HubCarrier.joinSettles = const Duration(seconds: 30);
    Circles.outSettles = const Duration(seconds: 3);
  });

  Future<_Person> person(String name) async {
    final keys = NetKeys.generate();
    final hub = HubCarrier(url: box.url, signer: KeysSigner(keys), dial: box.dial);
    await hub.start();
    await _until(() => hub.state.value == CarrierState.up, () => '$name never connected');
    final p = _Person(name, keys, hub, Circles.forTest(signer: KeysSigner(keys), route: HubVoiceRoute(hub), name: name));
    people.add(p);
    return p;
  }

  Future<void> inRoom(_Person p, Circle c) async {
    await _until(() => p.circles.roomOf(c) != null, () => '${p.name} has no room');
    expect(await p.circles.roomOf(c)!.joined, isTrue, reason: '${p.name} into the circle\'s room');
  }

  Future<void> back(_Person p) async {
    unawaited(p.hub.start());
    await _until(() => p.hub.state.value == CarrierState.up, () => '${p.name} is not back');
  }

  /// General's chat as the app wires a circle's space (lib/voice/channels.dart hangoutFor), or as a changed app that
  /// holds to nothing ([wired] false).
  Future<HangoutRoom> chat(_Person p, Circle c, {bool wired = true}) async {
    final held = p.held(c);
    final room = HangoutRoom(channel: held.channelOf(held.spaces.firstWhere((s) => s.name == 'General')), route: HubVoiceRoute(p.hub), name: p.name, signer: KeysSigner(p.keys))..circleKeys = p.circles.keys;
    if (wired) {
      room.shut = (id) => p.circles.putOutOf(room.channel, id);
      room.mayPost = (id) => p.circles.mayPostIn(room.channel, id);
    }
    rooms.add(room);
    await room.open();
    await _until(() => room.reached, () => '${p.name} never got into General');
    return room;
  }

  test('someone invited after the circle\'s key changed is handed it as they come in, not half a minute on', () async {
    final ana = await person('Ana'), maya = await person('Maya'), sam = await person('Sam');
    final c = (await ana.circles.make(name: 'Book club'))!;
    await inRoom(ana, c);
    maya.circles.join(_copy(ana.held(c)));
    await inRoom(maya, c);
    await _until(() => ana.circles.roomOf(c)!.inboxes.keys.any((k) => k.startsWith(maya.id)), () => 'Ana never heard Maya\'s inbox');
    expect(await ana.circles.renewKeyNow(ana.held(c)), isTrue);
    await _until(() => maya.epoch(c) == 1, () => 'Maya holds ${maya.epoch(c)}');

    // His invite names the new key: his app asks for it as it gets in, before it has said it joined.
    sam.circles.join(_copy(ana.held(c)));
    expect(sam.circles.keys!.lacking(c.seed), isTrue);
    await _until(() => sam.epoch(c) == 1, () => 'Sam holds ${sam.epoch(c)}', within: const Duration(seconds: 5));
  });

  test('a link opened while nobody of the circle is online brings its manifest, from the room\'s history', () async {
    final ana = await person('Ana'), lee = await person('Lee');
    final c = (await ana.circles.make(name: 'Quiet club'))!;
    await inRoom(ana, c);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await ana.hub.stop();

    lee.circles.joinLink(ana.held(c).link);
    await _until(() => lee.circles.bySeed(c.seed)?.manifest.isSigned ?? false, () => 'Lee holds only the name');
    expect(lee.held(c).spaces.map((s) => s.name), ['General', 'Lounge']);
  });

  test('a link opened while nobody is online and nothing is kept: the manifest comes once the owner is back', () async {
    final ana = await person('Ana'), lee = await person('Lee');
    // Held as one made by a build that kept no first manifest: joined, not made here.
    final m = await CircleManifest(owner: NetCrypto.hex(ana.keys.public), version: 1, name: 'Old club', spaces: [CircleSpace.make('General', kind: SpaceKind.text)])
        .signedBy(ana.id, ana.keys.public, (b) async => NetCrypto.sign(ana.keys, b));
    final c = ana.circles.join(Circle(seed: NetCrypto.hex(NetCrypto.randomBytes(32)), owner: NetCrypto.hex(ana.keys.public), manifest: m, mine: true));
    await inRoom(ana, c);
    await ana.hub.stop();

    lee.circles.joinLink(ana.held(c).link);
    await inRoom(lee, c);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(lee.held(c).manifest.isSigned, isFalse, reason: 'nobody to hand it over, nothing kept');

    await back(ana);
    await _until(() => lee.held(c).manifest.isSigned, () => 'Lee still holds only the name');
    expect(lee.held(c).spaces.map((s) => s.name), ['General']);
  });

  test('a member a space denies writing: what their app sends anyway is dropped by everyone else\'s', () async {
    final ana = await person('Ana'), maya = await person('Maya'), sam = await person('Sam');
    final c = (await ana.circles.make(name: 'Desk'))!;
    await inRoom(ana, c);
    final speakers = CircleRole.make('Speakers', perms: {CirclePerm.write});
    final general = ana.held(c).spaces.firstWhere((s) => s.name == 'General').seed;
    expect(await ana.circles.saveRole(ana.held(c), speakers), isTrue);
    expect(await ana.circles.setRolesOf(ana.held(c), maya.id, [speakers.id]), isTrue);
    expect(await ana.circles.setOverride(ana.held(c), general, CircleManifest.everyoneId, CirclePerm.write, PermOverride.deny), isTrue);
    expect(await ana.circles.setOverride(ana.held(c), general, speakers.id, CirclePerm.write, PermOverride.allow), isTrue);
    for (final p in [maya, sam]) {
      p.circles.join(_copy(ana.held(c)));
      await inRoom(p, c);
    }
    final space = ana.held(c).channelOf(ana.held(c).space(general)!);
    expect(ana.circles.mayPostIn(space, ana.id), isTrue, reason: 'the owner');
    expect(ana.circles.mayPostIn(space, maya.id), isTrue, reason: 'a Speaker');
    expect(ana.circles.mayPostIn(space, sam.id), isFalse, reason: 'everyone else is denied');

    final a = await chat(ana, c), m = await chat(maya, c), s = await chat(sam, c, wired: false);
    final mine = await chat(sam, c);
    expect(mine.mayWrite, isFalse, reason: 'his own app, as wired, offers no box');
    expect(s.send('denied, sent anyway'), isTrue);
    expect(m.send('a Speaker, after'), isTrue);
    await _until(() => a.messages.any((x) => x.text == 'a Speaker, after'), () => 'the owner never heard Maya');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(a.messages.map((x) => x.text), isNot(contains('denied, sent anyway')));
    expect(m.messages.map((x) => x.text), isNot(contains('denied, sent anyway')));
  });

  test('let back after a ban, his link brings the room\'s history banning him first: he stays; still banned, he goes', () async {
    final ana = await person('Ana'), maya = await person('Maya'), sam = await person('Sam');
    final c = (await ana.circles.make(name: 'Book club'))!;
    await inRoom(ana, c);
    for (final p in [maya, sam]) {
      p.circles.join(_copy(ana.held(c)));
      await inRoom(p, c);
    }
    expect(await ana.circles.removeMember(ana.held(c), sam.id), isTrue);
    await _until(() => sam.circles.bySeed(c.seed) == null, () => 'Sam still holds it');

    // Still banned, nobody online: the history alone puts him out again.
    await ana.hub.stop();
    await maya.hub.stop();
    sam.circles.removedFrom.value = null;
    sam.circles.joinLink(ana.held(c).link);
    await _until(() => sam.circles.bySeed(c.seed) == null && sam.circles.removedFrom.value != null, () => 'banned, Sam still holds it');

    // Let back: the history hands the ban first, then the manifest letting him back. He stays.
    await back(ana);
    expect(await ana.circles.removeMember(ana.held(c), sam.id, back: true), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final newest = ana.held(c).manifest.version;
    await ana.hub.stop();
    sam.circles.removedFrom.value = null;
    sam.circles.joinLink(ana.held(c).link);
    await _until(() => (sam.circles.bySeed(c.seed)?.manifest.version ?? 0) >= newest || sam.circles.removedFrom.value != null, () => 'Sam holds ${sam.circles.bySeed(c.seed)?.manifest.version}');
    await Future<void>.delayed(Circles.outSettles * 2);
    expect(sam.circles.removedFrom.value, isNull, reason: 'put out by a manifest older than the one letting him back');
    expect(sam.circles.bySeed(c.seed), isNotNull);
  });

  test('the circle\'s maker is told of whoever joins it, as its members are', () async {
    final ana = await person('Ana'), maya = await person('Maya'), sam = await person('Sam');
    final c = (await ana.circles.make(name: 'Book club'))!;
    await inRoom(ana, c);
    final atAna = <String>[], atMaya = <String>[];
    final subs = [ana.circles.joined.listen((j) => atAna.add(j.line)), maya.circles.joined.listen((j) => atMaya.add(j.line))];
    addTearDown(() async {
      for (final s in subs) {
        await s.cancel();
      }
    });
    maya.circles.join(_copy(ana.held(c)));
    await inRoom(maya, c);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    sam.circles.join(_copy(ana.held(c)));
    await _until(() => atMaya.isNotEmpty, () => 'Maya was never told');
    await _until(() => atAna.length == 2, () => 'the maker was told $atAna');
    expect(atAna.toSet(), {'Maya joined Book club', 'Sam joined Book club'});
    expect(atMaya, ['Sam joined Book club']);
  });
}
