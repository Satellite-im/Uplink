// ignore_for_file: avoid_print
/// The network itself, live (test/live/live_kit.dart): Uplink's twenty official relays and how they stand together,
/// the app's own pick of the nearest, rooms kept at the box, calls' TURN and STUN, Direct's link helpers, the VPN's
/// nodes, the update feeds, the app-links files and pages on the websites, and the box's HTTP.
///
///     UPLINK_LIVE=1 flutter test test/live/network_live_test.dart
///
/// Only identities made here; at most a handful of connections at once (relays are walked five at a time, the app's
/// own asking of all twenty aside, which the app itself does every twenty seconds); every room made here is left.
/// Nothing is bought, no tunnel is made, nothing big is downloaded (HEAD only).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hash;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/update_keys.dart';
import 'package:ghost_messaging/desktop/updates.dart';
import 'package:ghost_messaging/net/auto_relay.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/home_record.dart';
import 'package:ghost_messaging/net/homes.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/site.dart';
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:uplink_voice/rtc.dart' show RtcMedia;

import 'live_kit.dart';

void main() {
  setUpAll(openNetwork);

  // --- the relays ---------------------------------------------------------------------------------------------------

  test('every relay signs a new identity in and says the same of itself (hello, sign-in, rooms at the box)', () async {
    final all = await _signIns();
    final problems = <String>[];
    final builds = <String, List<String>>{};
    for (final s in all) {
      final r = s.relay;
      if (s.problem != null) {
        problems.add('${r.code}: ${s.problem}');
        continue;
      }
      final hello = s.hello!, ok = s.ok!;
      print('${r.code} (${r.city}) in ${s.ms} ms: hello ${_shown(hello, drop: const {'hello', 'relaySig', 'salt'})}; ok ${_shown(ok)}');
      if (s.ms > 10000) problems.add('${r.code}: signed in in ${s.ms} ms');
      // What it says of itself, as the app reads it (HubRelay.from): its own name and key, its address the one the app
      // dials it at, and talking to the others.
      final card = HubRelay.from(hello['relay']);
      if (card == null) {
        problems.add('${r.code}: no relay card the app can read (${hello['relay']})');
      } else {
        if (card.url != r.hub) problems.add('${r.code}: names itself ${card.url}, the app dials ${r.hub}');
        if (!card.fed) problems.add('${r.code}: says it does not talk to other relays');
      }
      // Its place, where it says one, is where the app's map puts it.
      final place = hello['place'];
      if (place is Map && place['lat'] is num && place['lon'] is num) {
        final dLat = ((place['lat'] as num) - r.lat).abs(), dLon = ((place['lon'] as num) - r.lon).abs();
        if (dLat > 2 || dLon > 2) problems.add('${r.code}: says it is at ${place['city']} (${place['lat']}, ${place['lon']}); the app\'s map has ${r.city} (${r.lat}, ${r.lon})');
      }
      // A new identity: nothing held, and the relay's clock said.
      if (ok['held'] != 0) problems.add('${r.code}: holds ${ok['held']} for an identity made a moment ago');
      if (ok['now'] is! int || ok['since'] is! int) problems.add('${r.code}: no now/since in its sign-in answer');
      final now = ok['now'];
      if (now is int && (now - DateTime.now().millisecondsSinceEpoch).abs() > 60000) problems.add('${r.code}: its clock is ${(now - DateTime.now().millisecondsSinceEpoch) ~/ 1000} s off');
      // Rooms: every official relay keeps its rooms at the box (GHOST_ROOM_HOME), and the app keeps when each room was
      // last joined by where its rooms are (roomsKeptAt): the same place from every relay, or a move loses it.
      final kept = roomsKeptAt(r.hub, s.roomsAt);
      if (kept != box.hub) problems.add('${r.code}: its rooms are at ${s.roomsAt ?? '(not said)'}, the app keeps them as $kept, not the box (${box.hub})');
      if (sharedHubFor(r.hub) != box.hub) problems.add('${r.code}: sharedHubFor is ${sharedHubFor(r.hub)}');
      // The same build: what it says it takes.
      final build = [for (final k in const ['v2', 'react', 'adm', 'quiet', 'one', 'peek', 'hop']) '$k=${hello[k] == true}', 'fed=${card?.fed}', 'okKeys=${(ok.keys.toSet()..removeAll(const {'helpers', 'rooms'})).toList()..sort()}'].join(' ');
      (builds[build] ??= []).add(r.code);
    }
    for (final e in builds.entries) {
      print('build ${e.key}: ${e.value.join(' ')}');
    }
    if (builds.length > 1) problems.add('not one build: ${builds.entries.map((e) => '${e.value.join(',')} [${e.key}]').join(' | ')}');
    print('onions: ${[for (final s in all) if (s.hello?['onion'] is String) '${s.relay.code}=${s.hello!['onion']}'].join(' ')}');
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));

  test('the box\'s other names (satellite.im, gogho.st, sea.) still sign an install in: copies from before dial them', () async {
    final problems = <String>[];
    for (final url in const ['wss://satellite.im/hub', 'wss://gogho.st/hub', 'wss://sea.deepspaceshipping.co/hub']) {
      final s = await _signIn(box, url: url);
      if (s.problem != null) {
        problems.add('$url: ${s.problem}');
        continue;
      }
      final card = HubRelay.from(s.hello!['relay']);
      print('$url in ${s.ms} ms: names itself ${card?.url}, v2 ${s.hello!['v2']}, rooms ${s.roomsAt}');
      if (officialRelayAt(url)?.home != true) problems.add('$url: the app does not take it for the box (officialRelayAt)');
      if (card?.id != (await _signIns()).firstWhere((x) => x.relay.home).card?.id) problems.add('$url: another relay than the box answers there (${card?.id})');
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  test('every relay keeps every other linked (/mesh), under the name its hello gives', () async {
    final signIns = {for (final s in await _signIns()) s.relay.code: s};
    final problems = <String>[];
    final down = <String>{};
    for (final batch in _batches(liveRelays, 5)) {
      await Future.wait([
        for (final r in batch)
          () async {
            final ({int status, Object? body, String text}) m;
            try {
              m = await relayGet(r, '/mesh');
            } catch (e) {
              problems.add('${r.code}: /mesh $e');
              return;
            }
            if (m.status != 200 || m.body is! Map) {
              problems.add('${r.code}: /mesh ${m.status}');
              return;
            }
            final mesh = (m.body! as Map).cast<String, Object?>();
            if (mesh['url'] != r.hub) problems.add('${r.code}: /mesh names it ${mesh['url']}');
            final id = signIns[r.code]?.card?.id;
            if (id != null && mesh['id'] != id) problems.add('${r.code}: /mesh says it is ${mesh['id']}, its hello $id');
            final links = OfficialRelays.linksFrom(mesh);
            final missing = [for (final o in officialRelays) if (o != r && !links.containsKey(o.code)) o.code];
            if (missing.isNotEmpty) problems.add('${r.code}: keeps no link to ${missing.join(' ')}');
            for (final e in links.entries) {
              if (!e.value.up) down.add([r.code, e.key].join('→'));
              // Each link's far end is the relay the app thinks it is.
              final far = signIns[e.key]?.card?.id;
              final said = (mesh['links'] as List).cast<Map>().firstWhere((l) => officialRelayAt('${l['url']}')?.code == e.key)['id'];
              if (far != null && said != null && said != far) problems.add('${r.code}→${e.key}: linked to $said, which is not ${e.key} ($far)');
            }
            final ms = [for (final e in links.entries) if (e.value.ms != null) e.value.ms!]..sort();
            print('${r.code} /mesh: ${links.values.where((l) => l.up).length}/${links.length} up, pings ${ms.isEmpty ? '-' : '${ms.first}–${ms.last} ms'}');
          }(),
      ]);
    }
    if (down.isNotEmpty) problems.add('links down: ${down.join(' ')}');
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('a packet for someone away on another relay is passed there, held, and handed over as they sign in (syd → lhr)', () async {
    final from = relay('syd'), to = relay('lhr');
    // B lives on London: signs in there once, says where it lives as the app does (Homes), and goes away.
    final bKeys = NetKeys.generate();
    final b1 = _Conn(to, keys: bKeys);
    final bHomes = _homes(bKeys);
    bHomes.attach(b1.hub);
    final bSaid = _homeAnswer(b1.hub, bKeys.id);
    await b1.up();
    expect((await bSaid)['ok'], isTrue, reason: 'London did not take B\'s record');
    final bRec = bHomes.mine!;
    expect(bRec.h, [to.hub]);
    bHomes.detach();
    await b1.stop();

    // X on Sydney, with its own record, and B's given as a friend's.
    final xKeys = NetKeys.generate();
    final x = _Conn(from, keys: xKeys);
    final xHomes = _homes(xKeys);
    xHomes.attach(x.hub);
    final xSaid = _homeAnswer(x.hub, xKeys.id);
    await x.up();
    expect((await xSaid)['ok'], isTrue, reason: 'Sydney did not take X\'s own record');
    final gave = _homeAnswer(x.hub, bKeys.id);
    xHomes.give(bRec.toJson());
    expect((await gave)['ok'], isTrue, reason: 'Sydney did not take B\'s record');

    final packet = NetCrypto.randomBytes(40);
    final sent = DateTime.now();
    final handed = await x.hub.send(Peer(id: bKeys.id), packet);
    print('sent at Sydney: $handed, passed on ${x.hub.passedOn(bKeys.id)}, waiting ${x.hub.waitingFor.contains(bKeys.id)}, in ${DateTime.now().difference(sent).inMilliseconds} ms');
    expect(handed, Handed.held);
    expect(x.hub.passedOn(bKeys.id), isTrue, reason: 'Sydney kept it itself, not passed to London');

    // B comes back, on London.
    final b2 = _Conn(to, keys: bKeys);
    final got = <Arrived>[];
    b2.hub.arrived.listen(got.add);
    final back = DateTime.now();
    await b2.up();
    await until(() => got.any((a) => a.from == xKeys.id && listEquals(a.bytes, packet)), () => 'B got ${got.length} packets on London, none of them X\'s', within: const Duration(seconds: 30));
    print('handed over on London ${DateTime.now().difference(back).inMilliseconds} ms after B came back');
    xHomes.dispose();
    bHomes.dispose();
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  test('a packet for someone who has not yet signed in on the relay their record names (a move under way): it reaches them once they have, as the app sends again (syd → lhr)', () async {
    final from = relay('syd'), to = relay('lhr');
    // B has signed a record naming London and given it out, and has never connected to London: as Homes.moveTo did
    // until 2026-12-11, before the app had signed in there (it now signs in there first: the test after next).
    final bKeys = NetKeys.generate();
    final bRec = await HomeRecord.make(KeysSigner(bKeys), addresses: [to.hub], count: DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final xKeys = NetKeys.generate();
    final x = _Conn(from, keys: xKeys);
    final xHomes = _homes(xKeys);
    addTearDown(xHomes.dispose);
    xHomes.attach(x.hub);
    final xSaid = _homeAnswer(x.hub, xKeys.id);
    await x.up();
    expect((await xSaid)['ok'], isTrue);
    final gave = _homeAnswer(x.hub, bKeys.id);
    xHomes.give(bRec.toJson());
    expect((await gave)['ok'], isTrue);
    // London keeps nothing for a name that has never signed in there, record or not (relay/lib/federation.dart, the
    // `!_knows(to)` refusal): Sydney says B's record to it and tries once more (`to`), and is refused again. Either way
    // the app's own sending again (lib/friends/friends.dart) is what brings it.
    final packet = NetCrypto.randomBytes(40);
    String firstTry;
    try {
      firstTry = '${await x.hub.send(Peer(id: bKeys.id), packet)}';
    } on CarrierError catch (e) {
      firstTry = 'refused: $e';
    }
    print('before B has been to London: $firstTry');
    final b = _Conn(to, keys: bKeys);
    final got = <Arrived>[];
    b.hub.arrived.listen(got.add);
    await b.up();
    if (firstTry.startsWith('refused')) {
      // Sent again, as the app does until it is answered.
      expect(await x.hub.send(Peer(id: bKeys.id), packet), Handed.held);
    }
    await until(() => got.any((a) => a.from == xKeys.id && listEquals(a.bytes, packet)), () => 'B got ${got.length} packets on London, none of them X\'s', within: const Duration(seconds: 30));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 1)));

  test('an account that moves relays (as AutoRelay moves it) is still reached by a friend on a third relay holding its old record', () async {
    final old = relay('syd'), next = relay('lhr'), third = relay('fra');
    final bKeys = NetKeys.generate();
    final bHomes = _homes(bKeys);
    addTearDown(bHomes.dispose);
    final b1 = _Conn(old, keys: bKeys);
    bHomes.attach(b1.hub);
    final bSaid = _homeAnswer(b1.hub, bKeys.id);
    await b1.up();
    expect((await bSaid)['ok'], isTrue);
    final oldRec = bHomes.mine!;

    // X, on Frankfurt, was given B's record when it named Sydney.
    final xKeys = NetKeys.generate();
    final x = _Conn(third, keys: xKeys);
    final xHomes = _homes(xKeys);
    addTearDown(xHomes.dispose);
    xHomes.attach(x.hub);
    final xSaid = _homeAnswer(x.hub, xKeys.id);
    await x.up();
    expect((await xSaid)['ok'], isTrue);
    final gave = _homeAnswer(x.hub, bKeys.id);
    xHomes.give(oldRec.toJson());
    expect((await gave)['ok'], isTrue);

    // B moves to London as Net.setHub does: the new record to the relay being left, then signed in at the new one.
    await bHomes.moveTo(next.hub);
    expect(bHomes.mine!.h, [next.hub]);
    bHomes.detach();
    await b1.stop();
    final b2 = _Conn(next, keys: bKeys);
    final got = <Arrived>[];
    b2.hub.arrived.listen(got.add);
    final taken = _homeAnswer(b2.hub, bKeys.id);
    bHomes.attach(b2.hub);
    await b2.up();
    expect((await taken)['ok'], isTrue, reason: 'London did not take B\'s new record at sign-in');

    // Frankfurt still believes Sydney: Sydney answers `moved` with the newer record, and Frankfurt sends it on to London.
    final packet = NetCrypto.randomBytes(40);
    final t0 = DateTime.now();
    final handed = await x.hub.send(Peer(id: bKeys.id), packet);
    print('sent at Frankfurt: $handed, passed on ${x.hub.passedOn(bKeys.id)}, refused ${x.hub.refusedWhy[bKeys.id]}');
    await until(() => got.any((a) => a.from == xKeys.id && listEquals(a.bytes, packet)), () => 'B on London never got it (${x.hub.refusedWhy[bKeys.id] ?? 'not refused'})', within: const Duration(seconds: 30));
    print('reached B at its new relay in ${DateTime.now().difference(t0).inMilliseconds} ms');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 1)));

  // London keeps what another relay passes it only for someone who has signed in there or given it their own record
  // there (the test before last). Homes.moveTo gave the record naming London to the relay being left first, and friends
  // heard it from there: what they wrote before the app had signed in at London was refused twice, and the app said
  // "their relay would not take it" (found with this suite, 2026-12-11; Matt: "start on … anything else you found"). It
  // signs in at the new relay and gives it the record there first.
  test('an account that moves as the app moves it: a friend\'s packet before it has signed in at the new relay for good is kept there, not refused (syd → lhr, from fra)', () async {
    final old = relay('syd'), next = relay('lhr'), third = relay('fra');
    final bKeys = NetKeys.generate();
    final bHomes = _homes(bKeys);
    addTearDown(bHomes.dispose);
    final b1 = _Conn(old, keys: bKeys);
    bHomes.attach(b1.hub);
    final bSaid = _homeAnswer(b1.hub, bKeys.id);
    await b1.up();
    expect((await bSaid)['ok'], isTrue);

    final xKeys = NetKeys.generate();
    final x = _Conn(third, keys: xKeys);
    final xHomes = _homes(xKeys);
    addTearDown(xHomes.dispose);
    xHomes.attach(x.hub);
    final xSaid = _homeAnswer(x.hub, xKeys.id);
    await x.up();
    expect((await xSaid)['ok'], isTrue);

    // B moves to London as Net.setHub does, and leaves Sydney; it has not signed in at London for good yet.
    var t = DateTime.now();
    await bHomes.moveTo(next.hub);
    print('the move (signed in at London first, then Sydney told) took ${DateTime.now().difference(t).inMilliseconds} ms');
    final moved = bHomes.mine!;
    expect(moved.h, [next.hub]);
    bHomes.detach();
    await b1.stop();

    // X's app has heard B's new record (friends are told a friend at a time) and given it Frankfurt; X writes.
    final gave = _homeAnswer(x.hub, bKeys.id);
    xHomes.give(moved.toJson());
    expect((await gave)['ok'], isTrue);
    final packet = NetCrypto.randomBytes(40);
    final Handed handed;
    try {
      handed = await x.hub.send(Peer(id: bKeys.id), packet);
    } on CarrierError catch (e) {
      fail('London refused it before B signed in there: ${x.hub.refusedWhy[bKeys.id] ?? e}');
    }
    print('sent at Frankfurt: $handed, passed on ${x.hub.passedOn(bKeys.id)}');
    expect(handed, Handed.held);
    expect(x.hub.passedOn(bKeys.id), isTrue, reason: 'kept at Frankfurt, not passed to London');

    // B signs in at London for good, and is handed it.
    final b2 = _Conn(next, keys: bKeys);
    final got = <Arrived>[];
    b2.hub.arrived.listen(got.add);
    bHomes.attach(b2.hub);
    t = DateTime.now();
    await b2.up();
    await until(() => got.any((a) => a.from == xKeys.id && listEquals(a.bytes, packet)), () => 'B on London never got it', within: const Duration(seconds: 30));
    print('handed over on London ${DateTime.now().difference(t).inMilliseconds} ms after B signed in');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 1)));

  test('a room message crosses Sydney ↔ London through the box, both ways', () async {
    final a = _Conn(relay('syd')), b = _Conn(relay('lhr'));
    await Future.wait([a.up(), b.up()]);
    final room = _Room();
    addTearDown(() {
      a.hub.leave(room.name);
      b.hub.leave(room.name);
    });
    expect(await a.hub.join(room.name, room.token), isEmpty);
    expect(await b.hub.join(room.name, room.token), [a.id], reason: 'London does not see Sydney\'s member in the room');
    for (final (says, hears, what) in [(b, a, 'London → Sydney'), (a, b, 'Sydney → London')]) {
      final bytes = NetCrypto.randomBytes(24);
      final heard = hears.hub.roomPackets.firstWhere((p) => p.room == room.name && listEquals(p.bytes, bytes));
      final t0 = DateTime.now();
      says.hub.sendRoom(room.name, bytes);
      final p = await heard.timeout(const Duration(seconds: 15), onTimeout: () => fail('$what: nothing in 15 s'));
      expect(p.from, says.id);
      print('$what in ${DateTime.now().difference(t0).inMilliseconds} ms');
    }
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 1)));

  // --- the nearest relay ----------------------------------------------------------------------------------------------

  test('the app\'s own pick of the nearest relay (OfficialRelays, fasterRelay) picks the nearest, and keeps it', () async {
    final first = await _measured();
    final problems = <String>[];
    for (final r in officialRelays) {
      final s = first.statusOf(r);
      if (s == null || !s.up || s.ms == null) problems.add('${r.code}: did not answer the app\'s asking');
      if (r != box && s != null && s.up && !(s.links[box.code]?.up ?? false)) problems.add('${r.code}: its link to the box is down, so the app never moves there');
    }
    final tcp = await _tcpTimes();
    print([for (final r in officialRelays) '${r.code} ${first.statusOf(r)?.ms ?? '-'}/${tcp[r.code] ?? '-'}'].join('  '));
    print('(the app\'s ms / a TCP connect\'s ms)');
    // From the farthest, the app moves; to the one it measured nearest among those linked to the box.
    final ranked = [for (final r in officialRelays) if (first.statusOf(r)?.ms != null) r]..sort((a, b) => first.statusOf(a)!.ms!.compareTo(first.statusOf(b)!.ms!));
    expect(ranked, isNotEmpty);
    final far = ranked.last;
    final pick = fasterRelay(far.hub, first.statusOf);
    print('from ${far.code} (${first.statusOf(far)!.ms} ms) the app moves to ${pick?.code} (${pick == null ? '-' : first.statusOf(pick)!.ms} ms)');
    expect(pick, isNotNull, reason: 'the app stays on the farthest relay');
    // Sensible: as near as a TCP connect says the nearest is, give or take.
    final nearestTcp = tcp.entries.reduce((a, b) => a.value <= b.value ? a : b);
    final pickTcp = tcp[pick!.code];
    if (pickTcp == null || pickTcp > nearestTcp.value * 2 + 40) problems.add('picked ${pick.code} (TCP $pickTcp ms), where ${nearestTcp.key} answers a TCP connect in ${nearestTcp.value} ms');
    // Asked again, it stays where it went: no trading places on a few milliseconds.
    final again = OfficialRelays();
    await again.refresh();
    final next = fasterRelay(pick.hub, again.statusOf);
    if (next != null) problems.add('asked again, it would move on from ${pick.code} (${again.statusOf(pick)?.ms} ms) to ${next.code} (${again.statusOf(next)?.ms} ms)');
    _nearest = pick;
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  test('moving to the nearest relay keeps rooms: members, and what was kept while between', () async {
    final start = relay('syd');
    final dest = _nearest ?? fasterRelay(start.hub, (await _measured()).statusOf) ?? relay('sea');
    final there = relay(dest == relay('lhr') ? 'ewr' : 'lhr');
    print('moving from ${start.code} to ${dest.code}; the other member on ${there.code}');
    final aKeys = NetKeys.generate();
    final a1 = _Conn(start, keys: aKeys), b = _Conn(there);
    await Future.wait([a1.up(), b.up()]);
    final room = _Room();
    addTearDown(() => b.hub.leave(room.name));
    await a1.hub.join(room.name, room.token);
    expect(await b.hub.join(room.name, room.token), [a1.id]);
    final joinedAt = a1.joinedAt(room.name);
    expect(joinedAt, isNotNull, reason: 'the join was not answered with its time (`at`)');

    // Between relays: what is kept in the room meanwhile waits at the box.
    final placeBefore = roomsKeptAt(start.hub, a1.hub.roomsAt);
    final went = b.went(room.name, aKeys.id);
    await a1.stop();
    await until(() => went(), () => '${there.code} was never told A went', within: const Duration(seconds: 20));
    final kept = NetCrypto.randomBytes(12);
    b.hub.sendRoom(room.name, kept, keep: true);

    final a2 = _Conn(dest, keys: aKeys);
    final heard = <({String room, String from, Uint8List bytes})>[];
    a2.hub.roomPackets.listen(heard.add);
    final t0 = DateTime.now();
    await a2.up();
    final placeAfter = roomsKeptAt(dest.hub, a2.hub.roomsAt);
    expect(placeAfter, placeBefore, reason: 'the app keeps the room\'s join time by its place; the move changed it');
    final members = await a2.hub.join(room.name, room.token, after: () => joinedAt! - HubCarrier.joinGrace);
    addTearDown(() => a2.hub.leave(room.name));
    expect(members, [b.id], reason: 'after the move the room has not the member it had');
    await until(() => heard.any((p) => p.room == room.name && p.from == b.id && listEquals(p.bytes, kept)), () => 'what was kept while A moved never came (${heard.length} room packets)', within: const Duration(seconds: 20));
    print('moved and back in the room, kept message in hand, in ${DateTime.now().difference(t0).inMilliseconds} ms');
    final live = NetCrypto.randomBytes(12);
    final hearLive = b.hub.roomPackets.firstWhere((p) => p.room == room.name && listEquals(p.bytes, live));
    a2.hub.sendRoom(room.name, live);
    expect((await hearLive.timeout(const Duration(seconds: 15))).from, aKeys.id);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('the rooms check (every 30 s) leaves a connection in rooms at the box alone', () async {
    // Three relays away from the box, each in a room, watched across more than two of the relay's checks.
    final codes = ['ewr', 'fra', 'nrt'];
    final conns = [for (final c in codes) _Conn(relay(c))];
    await Future.wait(conns.map((c) => c.up()));
    final room = _Room();
    addTearDown(() {
      for (final c in conns) {
        c.hub.leave(room.name);
      }
    });
    for (final c in conns) {
      await c.hub.join(room.name, room.token);
    }
    final signedIn = [for (final c in conns) c.hub.signedInAt];
    final dropped = Completer<String>();
    for (final c in conns) {
      c.hub.state.addListener(() {
        if (c.hub.state.value != CarrierState.up && !dropped.isCompleted) dropped.complete('${c.relay.code}: ${c.hub.state.value.name}, closed ${c.closes.lastOrNull}');
      });
    }
    final watched = await Future.any([dropped.future, Future<String?>.delayed(const Duration(seconds: 70), () => null)]);
    expect(watched, isNull, reason: 'a connection was closed under the app');
    for (var i = 0; i < conns.length; i++) {
      expect(conns[i].hub.signedInAt, signedIn[i], reason: '${codes[i]} signed in again: it was dropped and came back');
      expect(conns[i].closes, isEmpty, reason: '${codes[i]} was closed (${conns[i].closes})');
      // The rooms' keeper still answers through it.
      expect(await conns[i].hub.alive(within: const Duration(seconds: 10), rooms: true), isTrue, reason: '${codes[i]}: the rooms\' keeper does not answer');
    }
    final bytes = NetCrypto.randomBytes(16);
    final heard = conns[2].hub.roomPackets.firstWhere((p) => p.room == room.name && listEquals(p.bytes, bytes));
    conns[0].hub.sendRoom(room.name, bytes);
    await heard.timeout(const Duration(seconds: 15));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  // --- calls ----------------------------------------------------------------------------------------------------------

  test('calls: the hub hands TURN as rtc.dart takes it; its STUN answers a binding, its TURN an allocate', () async {
    final problems = <String>[];
    Map<String, Object>? ice;
    for (final r in [box, relay('nrt')]) {
      final c = _Conn(r);
      await c.up();
      final room = _Room();
      await c.hub.join(room.name, room.token);
      c.hub.leave(room.name);
      final got = c.hub.callRelay;
      print('${r.code}: ice ${got == null ? null : {...got, 'credential': '…'}}');
      if (got == null) {
        problems.add('${r.code}: no TURN handed with a room joined: calls are direct only');
        continue;
      }
      final user = got['username'], cred = got['credential'], urls = got['urls'];
      if (user is! String || !RegExp(r'^\d+:[0-9a-f]{16}$').hasMatch(user) || !user.endsWith(c.id.substring(0, 16))) problems.add('${r.code}: username $user is not `<expiry>:<id>`');
      final expiry = user is String ? int.tryParse(user.split(':').first) : null;
      final left = expiry == null ? null : expiry - DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (left == null || left < 3600 || left > 3 * 86400) problems.add('${r.code}: the credential is good for ${left}s');
      if (cred is! String || base64Decode(cred).length != 20) problems.add('${r.code}: the credential is not an HMAC-SHA1 in base64');
      if (urls is! List || urls.isEmpty || !urls.every((u) => u is String && (u.startsWith('turn:') || u.startsWith('turns:')))) problems.add('${r.code}: urls $urls');
      ice ??= got;
      await c.stop();
    }
    expect(ice, isNotNull, reason: problems.join('; '));
    // What a call's connection is given (RtcMedia.iceServers): the STUN server beside TURN, and TURN.
    final stun = RtcMedia.stunBeside(ice);
    print('stunBeside: $stun');
    if (stun.isEmpty) problems.add('no STUN server beside the TURN server: a call finds no public address of its own');
    for (final s in stun) {
      for (final u in (s['urls']! as List).cast<String>()) {
        final (host, port) = _hostPort(u.substring(5));
        final mapped = await _stunBinding(host, port);
        print('$u: binding answered, this machine at $mapped');
        if (mapped == null) problems.add('$u: no answer to a STUN binding request');
      }
    }
    for (final u in (ice!['urls']! as List).cast<String>()) {
      final transport = Uri.splitQueryString(u.contains('?') ? u.split('?').last : '')['transport'] ?? 'udp';
      final (host, port) = _hostPort(u.substring(u.indexOf(':') + 1).split('?').first);
      if (u.startsWith('turn:') && transport == 'udp') {
        final r = await _turnAllocate(host, port, ice['username']! as String, ice['credential']! as String);
        print('$u: $r');
        if (!r.startsWith('allocated')) problems.add('$u: $r');
      } else {
        // TCP, or TLS for turns:, reached and (for TLS) a certificate for its name.
        try {
          final t0 = DateTime.now();
          final sock = u.startsWith('turns:') ? await SecureSocket.connect(host, port, timeout: const Duration(seconds: 10)) : await Socket.connect(host, port, timeout: const Duration(seconds: 10));
          print('$u: connected in ${DateTime.now().difference(t0).inMilliseconds} ms');
          sock.destroy();
        } catch (e) {
          problems.add('$u: $e');
        }
      }
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  // --- Direct -----------------------------------------------------------------------------------------------------------

  test('Direct: every relay names link helpers, and each answers', () async {
    final all = await _signIns();
    final problems = <String>[];
    final helpers = <String, List<String>>{};
    for (final s in all) {
      if (s.problem != null) continue;
      final named = s.helpers;
      print('${s.relay.code} names ${named.isEmpty ? 'no link helper' : named.join(' ')}');
      if (named.isEmpty) problems.add('${s.relay.code} names no link helper: Direct from an app on it finds only devices on its own network');
      for (final h in named) {
        (helpers[h] ??= []).add(s.relay.code);
      }
    }
    for (final h in helpers.keys) {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      try {
        final t0 = DateTime.now();
        final res = await (await client.getUrl(Uri.parse('$h/healthz'))).close().timeout(const Duration(seconds: 15));
        final body = await res.transform(utf8.decoder).join();
        print('$h/healthz: ${res.statusCode} in ${DateTime.now().difference(t0).inMilliseconds} ms: ${body.trim()}');
        if (res.statusCode != 200) problems.add('$h (named by ${helpers[h]!.join(',')}): /healthz ${res.statusCode}');
      } catch (e) {
        problems.add('$h (named by ${helpers[h]!.join(',')}): $e');
      } finally {
        client.close(force: true);
      }
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  // --- VPN --------------------------------------------------------------------------------------------------------------

  test('VPN: the authority lists a node on every relay as the app reads them, and each node answers', () async {
    final vpn = Vpn(signer: () => null, vault: _Vault(), offered: false, onStardust: (_) {}, askStardust: () {});
    await vpn.loadNodes();
    final problems = <String>[];
    expect(vpn.problem, isNull, reason: 'the app could not read the nodes: ${vpn.problem}');
    print('${vpn.nodes.length} nodes; free ${vpn.usage?.free}, ${vpn.usage?.mbit} Mbit/s; packs ${vpn.packs}');
    final codes = {for (final n in vpn.nodes) n.code};
    final missing = [for (final r in officialRelays) if (!codes.contains(r.code)) r.code];
    if (missing.isNotEmpty) problems.add('no node on ${missing.join(' ')}');
    final health = await relayGet(box, '/vpn/health');
    if (health.status != 200 || (health.body as Map?)?['nodes'] != vpn.nodes.length) problems.add('/vpn/health: ${health.status} ${health.text}');
    for (final batch in _batches(vpn.nodes, 5)) {
      await Future.wait([
        for (final n in batch)
          () async {
            final r = officialRelayByCode(n.code);
            if (r == null) problems.add('${n.code}: not an official relay');
            if (n.full) print('${n.code}: full');
            final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
            try {
              final res = await (await client.getUrl(Uri.parse('${n.api}/health'))).close().timeout(const Duration(seconds: 15));
              final text = await res.transform(utf8.decoder).join();
              final j = jsonDecode(text);
              if (res.statusCode != 200 || j is! Map || j['ok'] != true || j['node'] != n.code) problems.add('${n.code}: ${n.api}/health ${res.statusCode} $text');
              // Its WireGuard's address (an extra one on the relay's server, which a restart from Vultr's console must
              // bring up) is up: the server's web side answers on it too. WireGuard itself answers only a peer with a
              // lease, so UDP can't be asked.
              final ip = n.endpoint.split(':').first;
              final ips = r == null ? const <String>[] : [for (final a in await InternetAddress.lookup(r.host, type: InternetAddressType.IPv4)) a.address];
              var reached = false;
              try {
                (await Socket.connect(ip, 443, timeout: const Duration(seconds: 5))).destroy();
                reached = true;
              } catch (_) {}
              if (!reached) problems.add('${n.code}: nothing answers at WireGuard\'s address $ip (TCP 443): its extra address may be down');
              print('${n.code}: ${n.api} ok, ${j is Map ? j['peers'] : '?'} peers; WireGuard at ${n.endpoint}${ips.contains(ip) ? '' : ' (the relay\'s name is at ${ips.join(',')})'}${reached ? ', up' : ', not reached'}');
            } catch (e) {
              problems.add('${n.code}: ${n.api}/health: $e');
            } finally {
              client.close(force: true);
            }
          }(),
      ]);
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  // --- updates ----------------------------------------------------------------------------------------------------------

  test('update feeds: every platform\'s reads with the app\'s own parser, signed where it must be, one version, files there', () async {
    final problems = <String>[];
    final versions = <String, String>{};
    // Where each platform reads now, and where copies from before still read (satellite.im until 2026-12-05, gogho.st
    // until 2026-12-04: lib/site.dart).
    for (final host in [backendHost, siteHost, 'gogho.st']) {
      for (final (name, part, signedAs) in const [
        ('mac', null, null),
        ('windows', null, UpdateSignature.windows),
        ('linux', null, UpdateSignature.linuxDeb),
        ('linux', 'tar', UpdateSignature.linuxTar),
      ]) {
        final feed = Uri.https(host, '/$name.json');
        final got = await _get(feed);
        final rel = got.status == 200 ? MacRelease.parse(got.text, feed, part: part) : null;
        final what = '$feed${part == null ? '' : ' ($part)'}';
        if (rel == null) {
          problems.add('$what: ${got.status}, not a release the app reads');
          continue;
        }
        versions[what] = '${rel.version}+${rel.build}';
        if (signedAs != null && !UpdateSignature.holds(signedAs, rel, keys: updateKeys)) problems.add('$what: not signed with the release key as $signedAs: the app never brings it down');
        if (rel.minVersion != null && _older(rel.version, rel.minVersion!)) problems.add('$what: asks for at least ${rel.minVersion} and offers ${rel.version}');
        final head = await _head(rel.url);
        if (head.status != 200 || head.length != rel.bytes) problems.add('$what: ${rel.url} answers ${head.status}, ${head.length} bytes where the feed says ${rel.bytes}');
        print('$what: ${rel.version} (${rel.build}), ${rel.bytes} bytes, ${rel.url.pathSegments.last} ${head.status}${rel.minVersion == null ? '' : ', at least ${rel.minVersion}'}');
      }
      // The Android app (android/.../Updater.kt, readRelease): its own rules, the APK beside it.
      final apkFeed = Uri.https(host, '/apk.json');
      final apk = await _get(apkFeed);
      final j = apk.status == 200 ? jsonDecode(apk.text) : null;
      if (j is! Map || j['version'] is! String || j['versionCode'] is! int || j['bytes'] is! int || j['url'] is! String || j['sha256'] is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch((j['sha256'] as String).toLowerCase()) || apk.text.length > 64 * 1024) {
        problems.add('$apkFeed: ${apk.status}, not what Updater.kt reads');
      } else {
        final url = j['url'] as String;
        if (!url.startsWith('https://') && !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(url)) problems.add('$apkFeed: names a bad file $url');
        versions['$apkFeed'] = '${j['version']}';
        // Updater.kt fetches a plain name from deepspaceshipping.co (its BASE), whichever feed named it.
        final file = url.startsWith('https://') ? Uri.parse(url) : Uri.https(backendHost, '/$url');
        final head = await _head(file);
        if (head.status != 200 || head.length != j['bytes']) problems.add('$apkFeed: $file answers ${head.status}, ${head.length} bytes where it says ${j['bytes']}');
        print('$apkFeed: ${j['version']} (${j['versionCode']}), $file ${head.status}');
      }
    }
    // The app in a browser (tool/release-web.mjs): Flutter's version.json beside it.
    final web = await _get(Uri.https(siteHost, '/app/version.json'));
    final wj = web.status == 200 ? jsonDecode(web.text) : null;
    if (wj is! Map || wj['version'] is! String) {
      problems.add('$siteUrl/app/version.json: ${web.status}');
    } else {
      versions['$siteUrl/app/'] = '${wj['version']}';
      print('$siteUrl/app/: ${wj['version']} (${wj['build_number']})');
    }
    final latest = {for (final v in versions.values) v.split('+').first};
    print('versions: $latest');
    if (latest.length != 1) problems.add('not one version: ${versions.entries.map((e) => '${e.key}=${e.value}').join(', ')}');
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  // --- the websites -----------------------------------------------------------------------------------------------------

  test('websites: App Links and universal-link files are good for the app, on every name; the link pages answer', () async {
    final problems = <String>[];
    // Android: the hosts the manifest asks Android to verify, and the package and key the site's own file names.
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final verified = <String>{};
    for (final f in RegExp(r'<intent-filter android:autoVerify="true">([\s\S]*?)</intent-filter>').allMatches(manifest)) {
      for (final h in RegExp(r'android:host="([^"]+)"').allMatches(f.group(1)!)) {
        verified.add(h.group(1)!);
      }
    }
    final ours = jsonDecode(File('site/.well-known/assetlinks.json').readAsStringSync()) as List;
    final package = RegExp(r'applicationId = "([^"]+)"').firstMatch(File('android/app/build.gradle.kts').readAsStringSync())!.group(1)!;
    final prints = {for (final s in ours) if (s['target']['package_name'] == package) ...(s['target']['sha256_cert_fingerprints'] as List).cast<String>()};
    print('Android verifies $verified for $package, key ${prints.join(' ')}');
    expect(verified, isNotEmpty);
    expect(prints, isNotEmpty, reason: 'site/.well-known/assetlinks.json names no key for $package');
    for (final host in {...verified, 'uplinkmessenger.com', backendHost}) {
      final must = verified.contains(host);
      final u = Uri.https(host, '/.well-known/assetlinks.json');
      // Android follows no redirect here.
      final got = await _get(u, follow: false);
      final j = got.status == 200 ? (() {
        try {
          return jsonDecode(got.text);
        } catch (_) {
          return null;
        }
      })() : null;
      final names = j is List && j.any((s) => s is Map && s['target'] is Map && s['target']['package_name'] == package && (s['target']['sha256_cert_fingerprints'] as List? ?? const []).toSet().containsAll(prints) && (s['relation'] as List? ?? const []).contains('delegate_permission/common.handle_all_urls'));
      final json = (got.type ?? '').startsWith('application/json');
      print('$u: ${got.status} ${got.type}${names ? ', names the app' : ''}${must ? ' (verified by Android)' : ''}');
      if (must && (!names || !json)) problems.add('$u: ${got.status} ${got.type}, ${names ? '' : 'not '}naming $package with its key');
    }
    // iPhone and Mac: universal links only for the domains the entitlements ask for.
    final applinks = <String>{};
    for (final dir in const ['ios/Runner', 'macos/Runner']) {
      for (final f in Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.entitlements'))) {
        for (final m in RegExp(r'applinks:([a-z0-9.\-]+)').allMatches(f.readAsStringSync())) {
          applinks.add(m.group(1)!);
        }
      }
    }
    final team = RegExp(r'DEVELOPMENT_TEAM = (\w+);').firstMatch(File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync())?.group(1);
    for (final host in {siteHost, 'uplinkmessenger.com', 'gogho.st', backendHost}) {
      final u = Uri.https(host, '/.well-known/apple-app-site-association');
      final got = await _get(u, follow: false);
      print('$u: ${got.status}${applinks.contains(host) ? ' (asked for by the entitlements)' : ''}');
      if (applinks.contains(host)) {
        final ok = got.status == 200 && got.text.contains('$team.com.infamousvague.ghostmessaging');
        if (!ok) problems.add('$u: ${got.status}, not naming $team.com.infamousvague.ghostmessaging');
      }
    }
    if (applinks.isEmpty) print('no applinks: in the iPhone or Mac entitlements: no universal links to check');
    // The pages the app's links open: a circle's invite, an invite word, an add-me link.
    for (final path in const ['/join/', '/c/', '/add/']) {
      final got = await _get(Uri.https(siteHost, path));
      print('$siteUrl$path: ${got.status} ${got.type}');
      if (got.status != 200 || !(got.type ?? '').startsWith('text/html')) problems.add('$siteUrl$path: ${got.status} ${got.type}');
      if (path == '/join/' && !got.text.contains('ghostmsg://join/')) problems.add('$siteUrl/join/ does not hand an invite to the app (ghostmsg://join/)');
    }
    for (final host in const ['uplinkmessenger.com', 'gogho.st']) {
      final got = await _get(Uri.https(host, '/join/'));
      print('https://$host/join/ (followed): ${got.status} at ${got.at}');
      if (got.status != 200) problems.add('https://$host/join/: ${got.status}');
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  test('the box\'s HTTP the app and site read: /files, /usage, /mesh, /stardust, /word', () async {
    final problems = <String>[];
    final files = await relayGet(box, '/files');
    print('/files: ${files.status} ${files.text}');
    final f = files.body;
    if (files.status != 200 || f is! Map || f['maxFile'] is! int || f['quota'] is! int) problems.add('/files: ${files.status} ${files.text}');
    // Usage events are POSTed only (usage_pass.dart): a GET is the pass's own 405, where a relay without it says its name.
    final usage = await relayGet(box, '/usage');
    print('/usage (GET): ${usage.status}');
    if (usage.status != 405) problems.add('/usage: GET answered ${usage.status} ${usage.text.trim()}, not the usage pass\'s 405');
    final mesh = await relayGet(box, '/mesh');
    final links = OfficialRelays.linksFrom(mesh.body is Map ? (mesh.body! as Map).cast<String, Object?>() : null);
    print('/mesh: ${mesh.status}, ${links.length} links');
    if (mesh.status != 200 || links.length != officialRelays.length - 1) problems.add('/mesh: ${mesh.status}, ${links.length} links');
    final sd = await relayGet(box, '/stardust');
    final s = sd.body;
    final sm = s is Map ? s : const <String, Object?>{};
    print('/stardust: ${sd.status} on ${sm['on']} chain ${sm['chain']} v2 token ${(sm['v2'] as Map?)?['token']}');
    if (sd.status != 200 || s is! Map || s['on'] != true || s['chain'] != Testnet.chainId || s['v2'] is! Map) problems.add('/stardust: ${sd.status} ${sd.text.length > 200 ? sd.text.substring(0, 200) : sd.text}');
    // An invite word nobody has (the site's /c/ page asks this): a plain not-found, not an error.
    final word = await relayGet(box, '/word/${NetCrypto.hex(NetCrypto.randomBytes(32))}');
    print('/word/<nobody\'s>: ${word.status} ${word.text.trim()}');
    if (word.status >= 500) problems.add('/word: ${word.status}');
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 1)));
}

// --- signing in, and what the relay said ---------------------------------------------------------------------------------

/// One connection to a real relay whose every word from the hub is kept: its hello, its answer to the sign-in, and its
/// answers to joins (with the relay's time of each), and how it was closed.
class _Conn {
  _Conn(this.relay, {NetKeys? keys, String? url}) : keys = keys ?? NetKeys.generate() {
    hub = HubCarrier(url: url ?? relay.hub, signer: KeysSigner(this.keys), dial: (u) async => _Tap(await dialHub(u), this));
    addTearDown(stop);
  }

  final OfficialRelay relay;
  final NetKeys keys;
  late final HubCarrier hub;
  String get id => keys.id;

  Map<String, dynamic>? hello, ok;
  final words = <Map<String, dynamic>>[];
  final closes = <int?>[];

  Future<void> up({Duration within = const Duration(seconds: 25)}) async {
    unawaited(hub.start());
    await until(() => hub.state.value == CarrierState.up, () => '${relay.code}: ${hub.problem ?? hub.state.value.name}', within: within);
  }

  /// The relay's time of the last join of [room] it answered.
  int? joinedAt(String room) => words.lastWhere((m) => m['room'] == room && m['ok'] == true && m['at'] is int, orElse: () => const {})['at'] as int?;

  /// Whether the relay has said [who] went from [room], from now on.
  bool Function() went(String room, String who) {
    final from = words.length;
    return () => words.skip(from).any((m) => m['room'] == room && m['went'] == who);
  }

  bool _stopped = false;
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    await hub.stop();
  }
}

/// The platform's link to the hub, with what the hub says kept on the way ([_Conn]).
class _Tap implements HubLink, HubLinkEnd {
  _Tap(this._inner, this._conn);
  final HubLink _inner;
  final _Conn _conn;

  @override
  Stream<Object> get said => _inner.said.transform(StreamTransformer<Object, Object>.fromHandlers(handleData: (d, sink) {
        if (d is String) {
          try {
            final m = jsonDecode(d);
            if (m is Map) {
              final w = m.cast<String, dynamic>();
              _conn.words.add(w);
              if (w['hello'] is String) _conn.hello = w;
              if (w.containsKey('ok') && w.containsKey('held')) _conn.ok = w;
            }
          } catch (_) {}
        }
        sink.add(d);
      }, handleDone: (sink) {
        if (!_conn._stopped) _conn.closes.add(closeCode);
        sink.close();
      }));

  @override
  void say(Object message) => _inner.say(message);
  @override
  Future<void> close() => _inner.close();
  @override
  int? get closeCode => _inner is HubLinkEnd ? (_inner as HubLinkEnd).closeCode : null;
}

/// What one relay said as a new identity signed in there.
typedef _SignIn = ({OfficialRelay relay, int ms, Map<String, dynamic>? hello, Map<String, dynamic>? ok, String? roomsAt, List<String> helpers, HubRelay? card, String? problem});

Future<_SignIn> _signIn(OfficialRelay r, {String? url}) async {
  final c = _Conn(r, url: url);
  final t0 = DateTime.now();
  try {
    await c.up();
    return (relay: r, ms: DateTime.now().difference(t0).inMilliseconds, hello: c.hello, ok: c.ok, roomsAt: c.hub.roomsAt, helpers: c.hub.helpers.value, card: c.hub.relay, problem: c.hello == null || c.ok == null ? 'no hello or sign-in answer seen' : null);
  } catch (e) {
    return (relay: r, ms: DateTime.now().difference(t0).inMilliseconds, hello: c.hello, ok: c.ok, roomsAt: null, helpers: const <String>[], card: null, problem: '$e');
  } finally {
    await c.stop();
  }
}

/// A new identity signed in on every relay (five at a time), once for the whole run.
Future<List<_SignIn>> _signIns() => _signInsOnce ??= () async {
      final out = <_SignIn>[];
      for (final batch in _batches(liveRelays, 5)) {
        out.addAll(await Future.wait(batch.map((r) => _signIn(r))));
      }
      return out;
    }();
Future<List<_SignIn>>? _signInsOnce;

/// The app's own asking of every relay (OfficialRelays, io.askRelay: on isolates of their own, the least of four
/// times), once for the whole run.
Future<OfficialRelays> _measured() => _measuredOnce ??= () async {
      final r = OfficialRelays();
      await r.refresh();
      return r;
    }();
Future<OfficialRelays>? _measuredOnce;

/// The relay the app picked as nearest, where that test ran.
OfficialRelay? _nearest;

/// The time a TCP connect to each relay's 443 takes, the least of three: a second opinion on how far each is.
Future<Map<String, int>> _tcpTimes() async {
  final out = <String, int>{};
  for (final batch in _batches(officialRelays, 5)) {
    await Future.wait([
      for (final r in batch)
        () async {
          int? best;
          for (var i = 0; i < 3; i++) {
            try {
              final w = Stopwatch()..start();
              final s = await Socket.connect(r.host, 443, timeout: const Duration(seconds: 5));
              final ms = w.elapsedMilliseconds;
              s.destroy();
              if (best == null || ms < best) best = ms;
            } catch (_) {}
          }
          if (best != null) out[r.code] = best;
        }(),
    ]);
  }
  return out;
}

/// A room made up here, named and locked as the app's are, by a key nobody else holds.
class _Room {
  _Room() : _key = NetCrypto.randomBytes(32);
  final Uint8List _key;
  String get name => NetCrypto.hex(NetCrypto.derive(_key, 'room name').sublist(0, 16));
  String get token => NetCrypto.hex(NetCrypto.derive(_key, 'room token'));
}

/// An account's Homes (lib/net/homes.dart) with its choices kept in memory.
Homes _homes(NetKeys keys) {
  final kept = <String, String>{};
  return Homes(signer: KeysSigner(keys), read: (k) => kept[k] ?? '', write: (k, v) => kept[k] = v, busyAgain: const Duration(seconds: 2));
}

/// The relay's answer to the home record of [account] given on [hub]: the first `{dir: home, a: account}` from now on.
Future<Map<String, dynamic>> _homeAnswer(HubCarrier hub, String account) => hub.homes.firstWhere((m) => m['dir'] == 'home' && m['a'] == account && (m['ok'] == true || m['err'] != 'busy')).timeout(const Duration(seconds: 30), onTimeout: () => fail('no answer to $account\'s record'));

class _Vault implements VpnVault {
  String? _v;
  @override
  Future<String?> read() async => _v;
  @override
  Future<void> write(String value) async => _v = value;
}

// --- HTTP ------------------------------------------------------------------------------------------------------------------

Future<({int status, String text, String? type, Uri at})> _get(Uri u, {bool follow = true}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(u);
    req.followRedirects = follow;
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    final at = res.redirects.isEmpty ? u : u.resolveUri(res.redirects.last.location);
    return (status: res.statusCode, text: text, type: res.headers.contentType?.mimeType, at: at);
  } catch (e) {
    return (status: -1, text: '$e', type: null, at: u);
  } finally {
    client.close(force: true);
  }
}

Future<({int status, int length})> _head(Uri u) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final res = await (await client.headUrl(u)).close().timeout(const Duration(seconds: 20));
    await res.drain<void>();
    return (status: res.statusCode, length: res.contentLength);
  } catch (e) {
    return (status: -1, length: -1);
  } finally {
    client.close(force: true);
  }
}

// --- STUN and TURN, over UDP from here (RFC 5389, RFC 5766) ----------------------------------------------------------------

const _cookie = [0x21, 0x12, 0xA4, 0x42];

List<int> _attr(int type, List<int> value) => [type >> 8, type & 0xff, value.length >> 8, value.length & 0xff, ...value, ...List.filled((4 - value.length % 4) % 4, 0)];

/// A STUN message of [type] with [attrs], and MESSAGE-INTEGRITY under [key] where given.
Uint8List _stunMessage(int type, List<int> txn, List<List<int>> attrs, {List<int>? key}) {
  var body = [for (final a in attrs) ...a];
  List<int> head(int length) => [type >> 8, type & 0xff, length >> 8, length & 0xff, ..._cookie, ...txn];
  if (key != null) {
    final mac = hash.Hmac(hash.sha1, key).convert([...head(body.length + 24), ...body]).bytes;
    body = [...body, ..._attr(0x0008, mac)];
  }
  return Uint8List.fromList([...head(body.length), ...body]);
}

/// A STUN message read: its type, transaction and attributes; null where it is none.
({int type, List<int> txn, Map<int, Uint8List> attrs})? _stunRead(Uint8List d) {
  if (d.length < 20 || d[4] != 0x21 || d[5] != 0x12 || d[6] != 0xA4 || d[7] != 0x42) return null;
  final type = (d[0] << 8) | d[1], length = (d[2] << 8) | d[3];
  if (d.length < 20 + length) return null;
  final attrs = <int, Uint8List>{};
  var i = 20;
  while (i + 4 <= 20 + length) {
    final t = (d[i] << 8) | d[i + 1], l = (d[i + 2] << 8) | d[i + 3];
    if (i + 4 + l > d.length) break;
    attrs.putIfAbsent(t, () => Uint8List.sublistView(d, i + 4, i + 4 + l));
    i += 4 + l + (4 - l % 4) % 4;
  }
  return (type: type, txn: d.sublist(8, 20), attrs: attrs);
}

/// An XOR-MAPPED-ADDRESS or XOR-RELAYED-ADDRESS (IPv4) as `ip:port`.
String? _xorAddress(Uint8List? v) {
  if (v == null || v.length < 8 || v[1] != 1) return null;
  final port = ((v[2] << 8) | v[3]) ^ 0x2112;
  return '${[for (var i = 0; i < 4; i++) v[4 + i] ^ _cookie[i]].join('.')}:$port';
}

(String, int) _hostPort(String s) {
  final i = s.lastIndexOf(':');
  return i < 0 ? (s, 3478) : (s.substring(0, i), int.parse(s.substring(i + 1)));
}

/// One UDP socket to a STUN or TURN server, asking and waiting for the answer with the same transaction (sent again
/// at 0.5, 1 and 2 seconds, as STUN does).
class _Udp {
  _Udp._(this._s, this._to, this._port) {
    _s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final g = _s.receive();
      if (g != null) _in.add(g.data);
    });
  }
  final RawDatagramSocket _s;
  final InternetAddress _to;
  final int _port;
  final _in = StreamController<Uint8List>.broadcast();

  static Future<_Udp> to(String host, int port) async {
    final ip = (await InternetAddress.lookup(host, type: InternetAddressType.IPv4)).first;
    return _Udp._(await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0), ip, port);
  }

  Future<({int type, List<int> txn, Map<int, Uint8List> attrs})?> ask(Uint8List message) async {
    final txn = message.sublist(8, 20);
    final answer = _in.stream.map(_stunRead).firstWhere((m) => m != null && listEquals(m.txn, txn)).then<({int type, List<int> txn, Map<int, Uint8List> attrs})?>((m) => m).catchError((Object _) => null);
    for (final wait in const [500, 1000, 2000, 2500]) {
      _s.send(message, _to, _port);
      final got = await answer.timeout(Duration(milliseconds: wait), onTimeout: () => null);
      if (got != null) return got;
    }
    return null;
  }

  void close() {
    _s.close();
    _in.close();
  }
}

/// A STUN binding request to [host]:[port]: the address this machine is seen at, or null where nothing answered.
Future<String?> _stunBinding(String host, int port) async {
  final u = await _Udp.to(host, port);
  try {
    final r = await u.ask(_stunMessage(0x0001, NetCrypto.randomBytes(12), const []));
    if (r == null || r.type != 0x0101) return null;
    return _xorAddress(r.attrs[0x0020]) ?? 'an answer with no XOR-MAPPED-ADDRESS';
  } finally {
    u.close();
  }
}

/// A TURN allocation at [host]:[port] with the hub's REST credentials ([user], [credential] as the password), let go
/// again at once (a Refresh with no lifetime): what happened, in words, starting `allocated` where it was.
Future<String> _turnAllocate(String host, int port, String user, String credential) async {
  final u = await _Udp.to(host, port);
  try {
    final transport = _attr(0x0019, [17, 0, 0, 0]);
    final first = await u.ask(_stunMessage(0x0003, NetCrypto.randomBytes(12), [transport]));
    if (first == null) return 'no answer to an Allocate';
    final code = first.attrs[0x0009];
    if (first.type != 0x0113 || code == null || code[2] * 100 + code[3] != 401) return 'an Allocate with no credentials answered ${first.type.toRadixString(16)}';
    final realm = first.attrs[0x0014]!, nonce = first.attrs[0x0015]!;
    final key = hash.md5.convert(utf8.encode('$user:${utf8.decode(realm)}:$credential')).bytes;
    final signed = [_attr(0x0006, utf8.encode(user)), _attr(0x0014, realm), _attr(0x0015, nonce)];
    final second = await u.ask(_stunMessage(0x0003, NetCrypto.randomBytes(12), [transport, ...signed], key: key));
    if (second == null) return 'no answer to the signed Allocate';
    if (second.type != 0x0103) {
      final e = second.attrs[0x0009];
      return 'the signed Allocate was refused: ${e == null ? second.type.toRadixString(16) : '${e[2] * 100 + e[3]} ${utf8.decode(e.sublist(4), allowMalformed: true)}'}';
    }
    final relayed = _xorAddress(second.attrs[0x0016]);
    final life = second.attrs[0x000D];
    // Let go: a Refresh with a lifetime of nothing.
    await u.ask(_stunMessage(0x0004, NetCrypto.randomBytes(12), [_attr(0x000D, [0, 0, 0, 0]), ...signed], key: key));
    return 'allocated $relayed for ${life == null ? '?' : ByteData.sublistView(life).getUint32(0)} s, realm ${utf8.decode(realm)}';
  } finally {
    u.close();
  }
}

// --- small things ----------------------------------------------------------------------------------------------------

Iterable<List<T>> _batches<T>(List<T> all, int n) sync* {
  for (var i = 0; i < all.length; i += n) {
    yield all.sublist(i, i + n > all.length ? all.length : i + n);
  }
}

bool _older(String a, String b) {
  final x = a.split('.').map(int.parse).toList(), y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] < y[i];
  }
  return false;
}

/// A hub's words to print: long values cut short, and [drop]'s left out.
String _shown(Map<String, dynamic> m, {Set<String> drop = const {}}) => jsonEncode({
      for (final e in m.entries)
        if (!drop.contains(e.key)) e.key: e.value is String && (e.value as String).length > 70 ? '${(e.value as String).substring(0, 70)}…' : e.value,
    });
