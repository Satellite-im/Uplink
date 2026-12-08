// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// The whole of it, end to end: the app's own Friends (lib/friends/friends.dart) on each of two devices of one account,
// each keeping its conversations in the app's own store (lib/standalone/chats.dart), each on the app's own routes to
// a relay of its own (the switchboard, the hub's route, the account's own room: lib/net/own_room.dart) on relays of
// Uplink's network run in memory (relay/lib/hub.dart, federation). The phone measured New Jersey's relay nearest and
// the computer Toronto's, as each device now moves itself to the relay nearest to it (lib/net/auto_relay.dart).
//
// First as the app sent to its own devices before the room, by the relay alone: nothing either device sends the other
// ever arrives, the copies, the read marks, the catching up. Then as it sends now.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/own_room.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

import 'support/fake_friends.dart';
import 'support/relay_app.dart';
import 'support/relay_net.dart';
import 'support/store_port.dart';

/// A device of the account as the app runs it: its friends and its store as [StorePort] has them, and what it sends
/// its own other devices, and what comes from them, by its real routes ([OwnDevice], on a relay of its own).
class RelayPort extends StorePort {
  RelayPort(this.d, List<Buddy> friends, {this.room = true}) : super('@matt', friends) {
    device = d.device!;
    relay = d.relay.url;
  }

  final OwnDevice d;

  /// Whether the account's own room is used; false sends as the app did before it, by the relay alone.
  final bool room;

  Stream<Received> _friends() => super.received;
  Stream<Received>? _all;

  /// What friends send it (the double's), and what its account's other devices send it (the routes').
  @override
  Stream<Received> get received => _all ??= () {
        final all = StreamController<Received>.broadcast();
        _friends().listen(all.add);
        d.board!.received.listen(all.add);
        return all.stream;
      }();

  @override
  Stream<String> get acked => d.board!.acked;

  @override
  bool isMine(Peer peer) => peer.id == d.id;

  /// Each device of the account is vouched for by its name on the hub, which is its number here.
  @override
  Future<String?> vouch(String device, String hub) async => device == hub ? 'Device $device' : null;

  @override
  Future<Delivery> sendMine(Envelope envelope, {bool hubOnly = false, String? room, bool relay = true}) {
    mineSent.add(envelope);
    rooms[envelope.id] = room;
    if (!relay) roomOnly.add(envelope.id);
    if (!this.room) return d.board!.send(d.self, envelope, only: hubOnly ? const {'hub'} : const {'hub', 'p2p', 'lan'});
    return sendToOwn(d.board!, d.self, envelope, hubOnly: hubOnly, room: room, own: d.own, relay: relay);
  }
}

/// Waits for [ok], failing with [what] where it never comes.
Future<void> soon(bool Function() ok, String what, {int ms = 20000}) async {
  for (var i = 0; i < ms ~/ 20 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(ok(), isTrue, reason: 'never came: $what');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const boxUrl = 'wss://home.test/hub', ewrUrl = 'wss://ewr.test/hub', ytoUrl = 'wss://yto.test/hub';
  const all = [boxUrl, ewrUrl, ytoUrl];
  final nets = <RelayNet>[];
  final devices = <OwnDevice>[];
  final friendsRunning = <Friends>[];

  setUp(() {
    Friends.historyPace = Duration.zero;
    Friends.sinceSettle = Duration.zero;
    Friends.sinceEvery = Duration.zero;
    Friends.sinceAnswerEvery = Duration.zero;
    HubCarrier.markWait = const Duration(milliseconds: 120);
    OwnRoom.keptWait = const Duration(milliseconds: 600);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() async {
    for (final f in friendsRunning) {
      await f.shutdown();
    }
    friendsRunning.clear();
    for (final d in devices) {
      await d.stop();
    }
    devices.clear();
    for (final net in nets) {
      for (final f in net.feds.values) {
        f.stop();
      }
    }
    nets.clear();
    Friends.sinceEvery = const Duration(minutes: 10);
    Friends.sinceAnswerEvery = const Duration(minutes: 2);
    HubCarrier.markWait = const Duration(seconds: 2);
    OwnRoom.keptWait = const Duration(seconds: 5);
  });

  Buddy friend(String username) => Buddy.fromJson({'u': username, 'i': FakePort.idAt('@$username'), 'k': base64Encode(List.filled(65, 4)), 's': 'yes'})!;

  /// The account's phone on New Jersey's relay and its computer on Toronto's, each with its Friends started, friends
  /// with Ben; [room] false sends to the account's own devices as the app did before the room. [hello] false: neither
  /// device has said it is here yet, as on the first run with the room, so neither has heard of the other.
  Future<({RelayPort phone, RelayPort mac, Friends onPhone, Friends onMac, AppState phoneApp, AppState macApp, OwnDevice phoneDev, OwnDevice macDev})> world({bool room = true, bool hello = true}) async {
    final net = RelayNet();
    nets.add(net);
    net.relay('home.test', keep: all);
    final ewr = net.relay('ewr.test', keep: all, roomHome: boxUrl);
    final yto = net.relay('yto.test', keep: all, roomHome: boxUrl);
    await soon(() => net.feds[ewrUrl]!.roomsAway && net.feds[ytoUrl]!.roomsAway, 'both near relays linked to the box');
    final mine = NetCrypto.randomBytes(32);
    final phoneDev = OwnDevice(net, 'matt', ewr, mine: mine, device: 'phone');
    devices.add(phoneDev);
    await phoneDev.open(hello: room && hello);
    final macDev = OwnDevice(net, 'matt', yto, keys: phoneDev.keys, mine: mine, device: 'desk');
    devices.add(macDev);
    await macDev.open(hello: room && hello);
    if (room && hello) await soon(() => phoneDev.own.siblings && macDev.own.siblings, 'each heard that the account has the other');
    final friends = [friend('ben')];
    final phone = RelayPort(phoneDev, friends, room: room), mac = RelayPort(macDev, friends, room: room), ben = FakePort('@ben');
    for (final p in [phone, mac]) {
      p.other = ben;
      p.stand('@ben', friend: 'yes');
    }
    ben.other = phone;
    final phoneApp = AppState()..setFlag('history_done', true), macApp = AppState()..setFlag('history_done', true);
    final onPhone = Friends(phone), onMac = Friends(mac);
    friendsRunning.addAll([onPhone, onMac]);
    await onPhone.start(phoneApp);
    await onMac.start(macApp);
    return (phone: phone, mac: mac, onPhone: onPhone, onMac: onMac, phoneApp: phoneApp, macApp: macApp, phoneDev: phoneDev, macDev: macDev);
  }

  /// Each conversation's messages as a device holds them, in the order it shows them.
  Map<String, List<(String, bool)>> said(RelayPort p) => {
        for (final t in p.chats.threads.values)
          if (t.rows.isNotEmpty) t.address: [for (final r in t.rows) (r.body, r.out)],
      };

  /// The list of conversations as a device shows it: each with its last line, the newest first.
  List<(String, String)> sidebar(RelayPort p) => [for (final t in p.chats.sorted()) (t.address, '${p.chats.conversation(t)['snippet']}')];

  test('as the app sent before the account\'s own room: on two relays, nothing either device sends the other arrives', () async {
    final w = await world(room: false);
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'are you coming?'}));
    expect(await w.onPhone.sendText('@ben', 'yes, leaving now'), isTrue);
    await soon(() => (said(w.phone)['@ben']?.length ?? 0) == 2, 'the phone kept both');
    // A while for anything to cross, and for the computer's catching up to be answered.
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(said(w.mac), isEmpty, reason: 'every copy waits in New Jersey\'s mailbox, which the computer never opens');
    expect(w.macApp.choice('since_by', ''), isEmpty, reason: 'and its catching up waits in Toronto\'s, which the phone never opens: nobody answered');
  });

  test('in the account\'s own room: every message reaches the computer, live, while it was closed, and by catching up, once, and the lists match', () async {
    final w = await world();
    // Both open: what Ben writes to the phone, and what is answered from the computer.
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'are you coming?'}));
    await soon(() => said(w.mac)['@ben']?.length == 1, 'the copy of what Ben wrote, on the computer');
    expect(await w.onMac.sendText('@ben', 'on my way'), isTrue);
    await soon(() => said(w.phone)['@ben']?.length == 2, 'the copy of what the computer sent, on the phone');
    // The computer is closed; on the phone the talk goes on.
    await w.macDev.away();
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'bring the keys'}));
    expect(await w.onPhone.sendText('@ben', 'will do'), isTrue);
    await soon(() => said(w.phone)['@ben']?.length == 4, 'the phone kept all four');
    expect(said(w.mac)['@ben'], hasLength(2));
    // Opened again: the room hands over what it kept, and the computer asks for what it missed.
    await w.macDev.back();
    w.mac.bump();
    await soon(() => said(w.mac)['@ben']?.length == 4, 'the computer has all four');
    await soon(() => w.macApp.choice('since_by', '').contains('phone'), 'the computer in step with the phone');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(said(w.mac), said(w.phone), reason: 'each message once, in the same order');
    expect(sidebar(w.mac), sidebar(w.phone));
    // The phone answered the computer's catching up the way it came, by the room alone: kept in New Jersey's mailbox
    // besides, it would wait for a device that never signs in there. Its first round kept in the room, for a computer
    // that asked and was closed before the answer came; the rounds after it live, asked for by a computer that is there.
    final asked = w.mac.mineSent.lastWhere((e) => e.kind == Friends.sinceAsk);
    final answer = w.phone.mineSent.where((e) => e.body['n'] == asked.body['n']).toList();
    expect(answer, isNotEmpty);
    expect(answer.map((e) => (w.phone.roomOnly.contains(e.id), w.phone.rooms[e.id])),
        [for (final e in answer) (true, (e.body['k'] ?? 0) == 0 ? 'kept' : 'live')]);
  });

  // The first run with the room. Neither device has heard of the other yet, so what each sends the account goes by
  // its relay alone, its asking to catch up among it, and waits in a mailbox the other never opens. The phone says it
  // is here, as a device does as it comes into the room (lib/net/net.dart): the computer's asking goes again, by the
  // room now, and the phone answers it.
  test('the first run: what went before either device had heard of the other is caught up on once one says it is here', () async {
    final w = await world(hello: false);
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'are you coming?'}));
    expect(await w.onPhone.sendText('@ben', 'yes, leaving now'), isTrue);
    await soon(() => (said(w.phone)['@ben']?.length ?? 0) == 2, 'the phone kept both');
    await soon(() => w.macApp.choice('since_asks', '').contains('"st":"kept"'), 'the computer\'s asking, kept by Toronto\'s relay');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect([w.phoneDev.own.siblings, w.macDev.own.siblings, said(w.mac)], [false, false, isEmpty]);
    // The phone says it is here: kept in the room, and handed to the computer, which is in it.
    final d = await w.phoneDev.sayHere();
    expect((d.sent, d.handed, d.via), (true, Handed.held, OwnRoom.keptId), reason: '${d.tried}');
    await soon(() => said(w.mac)['@ben']?.length == 2, 'the computer caught up');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(said(w.mac), said(w.phone), reason: 'each message once, in the same order');
    expect(sidebar(w.mac), sidebar(w.phone));
    // And from then on each copy goes by the room: the phone heard of the computer as its asking came.
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'bring the keys'}));
    await soon(() => said(w.mac)['@ben']?.length == 3, 'the copy of what Ben wrote next, on the computer');
  });

  // Found in review, 2026-12-07: an asking the room kept was answered to whoever was in the room that moment, and done
  // with; the device that asked had gone away by then, and a phone and a computer are seldom open at the same time.
  test('an asking the room kept for the phone is answered there, kept: the computer has the answer when it is back, though the two were never open at once', () async {
    final w = await world();
    await soon(() => w.macApp.choice('since_by', '').contains('phone'), 'the computer in step with the phone');
    // Something the phone holds that never went to the computer as it was said: from before the room, say.
    await w.phoneDev.away();
    w.phone.chats.textIn('@ben', 'from before the room', DateTime.now().millisecondsSinceEpoch - 60000, fresh: false, mid: 'old-1');
    // The computer asks while the phone is away, the room keeps the asking, and the computer is closed.
    final asked = w.mac.mineSent.where((e) => e.kind == Friends.sinceAsk).length;
    w.mac.bump();
    await soon(() => w.mac.mineSent.where((e) => e.kind == Friends.sinceAsk).length > asked, 'the computer never asked');
    final n = w.mac.mineSent.lastWhere((e) => e.kind == Friends.sinceAsk).body['n'];
    await soon(() => w.macApp.choice('since_asks', '').contains('"st":"kept"'), 'the room never kept the asking');
    await w.macDev.away();
    // The phone opens, is handed the asking, answers it, and is closed before the computer opens again.
    await w.phoneDev.back();
    await soon(() => w.phone.mineSent.any((e) => e.kind == Friends.sinceEnd && e.body['n'] == n), 'the phone never answered');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await w.phoneDev.away();
    // The computer opens: the room hands it the answer it kept.
    await w.macDev.back();
    await soon(() => said(w.mac)['@ben']?.contains(('from before the room', false)) ?? false, 'the computer never had the answer');
  });

  test('a copy the room could not keep is not let go: sent again, it reaches the computer once the room takes it', () async {
    final w = await world();
    await w.macDev.away();
    // What the phone puts in the room to be kept is lost on the way, and the rooms' relay is not heard from after it:
    // New Jersey's relay keeps the copy for the account's name, which the computer never opens.
    final pair = w.phoneDev.pair!;
    pair.dropToHub = (said) => said is List<int> && said.isNotEmpty && said.first == 3;
    pair.dropToApp = (said) => said is String && said.contains('"look"');
    w.phone.arriveAgain('@ben', Envelope(kind: 'text', body: {'t': 'while the room was out'}));
    await soon(() => pair.droppedToHub > 0 && pair.dropped > 0, 'the room never asked to keep it');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(w.phoneApp.choice('copies_out', ''), contains('while the room was out'), reason: 'kept by New Jersey\'s relay alone is not kept for the computer');
    pair
      ..dropToHub = null
      ..dropToApp = null;
    await w.macDev.back();
    w.phone.bump();
    await soon(() => said(w.mac)['@ben']?.length == 1, 'the computer never had the copy');
    await soon(() => w.phoneApp.choice('copies_out', '').isEmpty, 'the copy let go of once it was kept');
    expect(said(w.mac), said(w.phone));
  });
}
