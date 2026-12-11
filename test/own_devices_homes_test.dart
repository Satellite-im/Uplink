// One account on two devices on two relays, and a friend on a third (found on Uplink's own relays, 2026-12-11,
// test/live/friends_own_devices_live_test.dart). Each device signs the account's home record as it signs in, and the
// newest is the account's; a relay takes what another relay passes it from someone only where their record names that
// relay (relay/lib/federation.dart, `_speaksFor`). A record that named the newest device's relay alone, once the
// friend's relay held it, had everything the other device wrote to the friend refused.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/home_record.dart';
import 'package:ghost_messaging/net/homes.dart';
import 'package:ghost_messaging/net/own_room.dart' show sendToOwn;
import 'package:ghost_messaging/net/packet.dart';

import 'support/relay_app.dart';
import 'support/relay_net.dart';

/// A device of the account as the app has it: its friends by username tell the account's other devices what they
/// need to (Buddies.toOwnDevices), by the relay and by the account's own room.
class _Device extends OwnDevice implements BuddiesMine {
  _Device(super.net, super.name, super.relay, {super.keys, super.kept, required super.mine, required super.device});

  @override
  Future<bool> sendMine(Envelope envelope, {bool keep = true}) async => (await sendToOwn(board!, self, envelope, room: keep ? 'kept' : 'live', own: own)).sent;

  @override
  bool get handingOver => own.handingOver;
}

void main() {
  const boxUrl = 'wss://home.test/hub', ewrUrl = 'wss://ewr.test/hub', ytoUrl = 'wss://yto.test/hub', lhrUrl = 'wss://lhr.test/hub';
  const all = [boxUrl, ewrUrl, ytoUrl, lhrUrl];
  final apps = <RelayApp>[];

  tearDown(() async {
    for (final x in apps.reversed) {
      await x.stop();
    }
    apps.clear();
  });

  test('the computer signs the account\'s record last, on another relay: what the phone writes to a friend on a third is still taken', () async {
    final net = RelayNet();
    net.relay('home.test', keep: all);
    final ewr = net.relay('ewr.test', keep: all, roomHome: boxUrl);
    final yto = net.relay('yto.test', keep: all, roomHome: boxUrl);
    final lhr = net.relay('lhr.test', keep: all, roomHome: boxUrl);
    await until(() => net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway && net.feds[lhrUrl]!.roomsAway, 'the relays never linked to the box');
    final mine = NetCrypto.randomBytes(32);
    // The phone and Ben, friends already: each opened again with the other in its list, and the other's record.
    final phoneWas = _Device(net, 'matt', ewr, mine: mine, device: 'phone'), benWas = RelayApp(net, 'ben', lhr);
    await phoneWas.open();
    await benWas.start();
    String friendOf(RelayApp who, String name) => jsonEncode([Buddy(username: name, id: who.id, key: base64Encode(who.keys.public), state: 'yes', at: 1, home: who.homes.mine!.toJson()).toJson()]);
    final phoneList = friendOf(benWas, 'ben@lhr.test'), benList = friendOf(phoneWas, 'matt@ewr.test');
    await phoneWas.stop();
    await benWas.stop();
    final phone = _Device(net, 'matt', ewr, keys: phoneWas.keys, kept: phoneWas.choices, mine: mine, device: 'phone')..list = phoneList;
    final ben = RelayApp(net, 'ben', lhr, keys: benWas.keys, kept: benWas.choices)..list = benList;
    apps.addAll([phone, ben]);
    await phone.open();
    await ben.start();
    final phoneSigned = phone.homes.mine!.n;
    // The computer opens on another relay, with the account's friends, and signs the account's newest record: a count
    // is never below the seconds since 1970, so it opens once the clock is past the phone's.
    await until(() => DateTime.now().millisecondsSinceEpoch ~/ 1000 > phoneSigned, 'the clock never passed the phone\'s count');
    final computer = _Device(net, 'matt', yto, keys: phone.keys, mine: mine, device: 'computer')..list = phoneList;
    apps.add(computer);
    await computer.open();
    await until(() => (computer.homes.mine?.n ?? 0) > phoneSigned, 'the computer never signed a record of its own');
    // Each device's record names its own relay first, and after it the other device's, as each hears of the other in
    // the account's own room. Not waited on past a moment: what is asserted is what follows.
    bool both() => computer.homes.mine!.names(ewrUrl) && phone.homes.mine!.names(ytoUrl);
    for (var i = 0; i < 100 && !both(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final newest = computer.homes.mine!.n > phone.homes.mine!.n ? computer.homes.mine! : phone.homes.mine!;

    // The computer writes to Ben: his relay is given the account's newest record with it.
    final first = await computer.write(ben, 'from the computer');
    expect(first.sent, isTrue, reason: '${first.tried}');
    await until(() => ben.texts.length == 1, 'Ben never had what the computer wrote');
    await until(() => (net.feds[lhrUrl]!.homes.of(phone.id)?.n ?? 0) >= newest.n, 'Ben\'s relay never held the account\'s newest record');
    // The phone writes to Ben: his relay takes it from the phone's, which the account's record names too. (Ben's
    // answer goes where the record names first, the computer's relay, as it always did.)
    final second = await phone.write(ben, 'from the phone');
    expect(second.sent, isTrue, reason: '${second.tried}');
    for (var i = 0; i < 250 && ben.texts.length < 2 && phone.hub.refusedWhy[ben.id] == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(phone.hub.refusedWhy[ben.id], isNull, reason: 'Ben\'s relay holds ${net.feds[lhrUrl]!.homes.of(phone.id)?.h}');
    expect(ben.texts.map((t) => t.text), ['from the computer', 'from the phone']);
    expect([phone.homes.mine!.h, computer.homes.mine!.h], [
      [ewrUrl, ytoUrl],
      [ytoUrl, ewrUrl],
    ]);
  });

  test('a device of the account that is gone is let go of: its relay is no longer named once its last record would have run out', () async {
    var clock = DateTime.now();
    final net = RelayNet(now: () => clock);
    final ewr = net.relay('ewr.test');
    final alex = RelayApp(net, 'alex', ewr, now: () => clock);
    apps.add(alex);
    await alex.start();
    expect(alex.homes.mine!.h, [ewrUrl]);
    // Another device of the account, on another relay, says its record.
    final theirs = await HomeRecord.make(alex.signer, addresses: [ytoUrl, ewrUrl], count: alex.homes.count + 1, now: clock);
    alex.homes.fromOwnDevice(theirs.toJson());
    await until(() => alex.homes.mine!.n > theirs.n, 'no record was made naming the other device\'s relay');
    expect(alex.homes.mine!.h, [ewrUrl, ytoUrl], reason: 'its own relay first, then the other device\'s');
    // Told it again: nothing new.
    final made = alex.homes.mine!.n;
    alex.homes.fromOwnDevice(theirs.toJson());
    await alex.homes.ensure();
    expect(alex.homes.mine!.n, made);
    // Kept with the app's choices: opened again, it still names it.
    final again = Homes(signer: alex.signer, read: (k) => alex.choices[k] ?? '', write: (_, _) {}, now: () => clock);
    expect(again.others.keys, [ytoUrl]);
    again.dispose();
    // Nothing more from that device, and a month on, this one's next record no longer names its relay.
    clock = clock.add(HomeRecord.goodFor + const Duration(days: 1));
    await alex.homes.ensure();
    expect(alex.homes.mine!.h, [ewrUrl]);
  });

  test('a newer record of the account\'s that its relay holds, naming another relay first, is not taken as this device\'s: the next made here names both', () async {
    final net = RelayNet();
    final ewr = net.relay('ewr.test');
    final alex = RelayApp(net, 'alex', ewr);
    apps.add(alex);
    await alex.start();
    final n = alex.homes.mine!.n;
    // A newer record naming another relay first, given to this relay by another device of the account: the relay says
    // it holds a newer one, it is asked back, and this device's own still names this relay first.
    final theirs = await HomeRecord.make(alex.signer, addresses: [ytoUrl, ewrUrl], count: n + 5);
    alex.hub.sayHandles({'dir': 'home', 'rec': theirs.toJson()});
    await until(() => alex.homes.count > n + 5, 'the newer record was never asked back, nor one made after it');
    await until(() => alex.homes.mine!.n > n + 5, 'no newer record was made');
    expect(alex.homes.mine!.h, [ewrUrl, ytoUrl]);
    // Made once: the next sign-in makes none.
    final made = alex.homes.mine!.n;
    await alex.homes.ensure();
    expect(alex.homes.mine!.n, made);
  });
}

