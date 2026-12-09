import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circle_keys.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/paid_circle.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/moves.dart';
import 'package:ghost_messaging/stardust/stardust_chain.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:ghost_messaging/wallet/chains.dart';

/// Paid circles' gate (docs/paid_circles.md): who is handed a paid circle's key (Circles.mayHaveKey through
/// Circles.paidMay), whose posts are billed where (Circles.billsIn), and when a new key is due for time that ran out
/// (Circles.paidLapsed).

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
    final others = {
      for (final o in r)
        if (o.me != me) o.me,
    }.toList();
    if (!r.contains(this)) {
      r.add(this);
      for (final o in r) {
        if (o.me != me) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
      }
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

Future<void> _until(bool Function() ok, {int seconds = 5}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

final _pass = OwnChain.circlePass;

Circle _copy(Circle c) => Circle.fromJson(jsonDecode(jsonEncode(c.toJson())))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CircleKeys.enabled = true;
  CircleKeys.makes = true;
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  final one = StardustUnits.one;
  late _Hub hub;
  late KeysSigner owner, maya, sam;
  late Circles mine, hers;
  late Circle c;
  late int now;
  final devices = <Circles>[];

  CirclePay terms({BigInt? price, int days = 30, BigInt? post}) => CirclePay(
    owner: '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf',
    tag: CirclePay.newTag(),
    chain: 10143,
    contract: '0x5FbDB2315678afecb367f032d93F642f64180aa3',
    price: price ?? one * BigInt.from(10),
    periodDays: days,
    postPrice: post ?? BigInt.zero,
  );

  setUp(() async {
    Moves.instance = Moves();
    now = DateTime.now().millisecondsSinceEpoch;
    // Nothing asked of a chain here: every answer is held by hand.
    PaidAccess.instance = PaidAccess(call: (_, _, _) async => List.filled(32, 0), clock: () => now);
    OwnChain.circlePass = '0x5FbDB2315678afecb367f032d93F642f64180aa3';
    hub = _Hub();
    owner = KeysSigner(NetKeys.generate());
    maya = KeysSigner(NetKeys.generate());
    sam = KeysSigner(NetKeys.generate());
    mine = Circles.forTest(signer: owner, route: _Route(hub, owner.id));
    devices.add(mine);
    c = (await mine.make(name: 'Trades'))!;
    hers = Circles.forTest(signer: maya, route: _Route(hub, maya.id));
    devices.add(hers);
    hers.join(_copy(mine.bySeed(c.seed)!));
    await _until(() => mine.roomOf(c)!.inboxes.isNotEmpty);
    mine.noteSeen(mine.bySeed(c.seed)!, {maya.id: 'Maya', sam.id: 'Sam'});
  });

  tearDown(() async {
    for (final d in devices) {
      await d.clear();
    }
    devices.clear();
    PaidAccess.instance = PaidAccess();
    OwnChain.circlePass = _pass;
  });

  test('a free circle hands its key as before', () {
    expect(mine.mayHaveKey(c.seed, maya.id), isTrue);
  });

  test('a paid circle hands its key only to who paid, the owner and admins, and who is let in free', () async {
    final pay = terms();
    expect(await mine.setPay(mine.bySeed(c.seed)!, pay), isTrue);
    expect(mine.bySeed(c.seed)!.manifest.pay?.tag, pay.tag, reason: 'the owner\'s own terms, signed');
    expect(mine.keys!.current(c.seed)!.epoch, 1, reason: 'made paid: a new key');
    expect(mine.mayHaveKey(c.seed, maya.id), isFalse, reason: 'nothing held of her yet: no until it is');
    PaidAccess.instance.hold(pay, maya.id, until: now ~/ 1000 + 3600);
    expect(mine.mayHaveKey(c.seed, maya.id), isTrue, reason: 'paid for an hour more');
    now += 2 * 3600 * 1000;
    expect(mine.mayHaveKey(c.seed, maya.id), isFalse, reason: 'ran out');
    PaidAccess.instance.hold(pay, sam.id, until: -1);
    expect(mine.mayHaveKey(c.seed, sam.id), isTrue, reason: 'forever');
    expect(mine.mayHaveKey(c.seed, owner.id), isTrue, reason: 'the owner');
    expect(await mine.setComped(mine.bySeed(c.seed)!, maya.id), isTrue);
    expect(mine.mayHaveKey(c.seed, maya.id), isTrue, reason: 'let in free');
    expect(await mine.setComped(mine.bySeed(c.seed)!, maya.id, off: true), isTrue);
    expect(mine.mayHaveKey(c.seed, maya.id), isFalse);
    expect(mine.keys!.current(c.seed)!.epoch, 2, reason: 'no longer free: a new key');
    expect(await mine.setPay(mine.bySeed(c.seed)!, null), isTrue);
    expect(mine.mayHaveKey(c.seed, maya.id), isTrue, reason: 'free again');
  });

  // Review M-3: an admin may sign the manifest, but not name where payments go.
  test('only the owner makes a circle paid, not an admin', () async {
    await _until(() => hers.bySeed(c.seed)?.manifest.isSigned ?? false);
    expect(await hers.setPay(hers.bySeed(c.seed)!, terms()), isFalse);
    expect(await mine.grantAdmin(mine.bySeed(c.seed)!, maya.id), isTrue);
    await _until(() => hers.bySeed(c.seed)!.manifest.canSign(maya.id));
    expect(await hers.setPay(hers.bySeed(c.seed)!, terms()), isFalse, reason: 'an admin');
  });

  test('terms the owner didn\'t sign leave the circle with no way to pay, not free', () async {
    final have = mine.bySeed(c.seed)!;
    final forged = have.manifest.next(extra: have.manifest.withPay(terms()));
    expect(forged.payBroken, isTrue);
    expect(forged.pay, isNull);
    expect(mine.paidMay(forged, maya.id), isFalse, reason: 'nobody can pay, so nobody reads but who reads free');
    expect(mine.paidMay(forged, owner.id), isTrue);
  });

  test('a circle that bills posts only, reads free', () async {
    expect(await mine.setPay(mine.bySeed(c.seed)!, terms(price: BigInt.zero, post: one ~/ BigInt.from(10))), isTrue);
    expect(mine.mayHaveKey(c.seed, maya.id), isTrue);
    expect(mine.keys!.current(c.seed), isNull, reason: 'nothing sold to read: no new key');
  });

  test('posts are billed in a chat space, not in an announcement space, and never the owner\'s', () async {
    final pay = terms(price: BigInt.zero, post: one ~/ BigInt.from(10));
    await mine.setPay(mine.bySeed(c.seed)!, pay);
    final chat = (await mine.addSpace(mine.bySeed(c.seed)!, 'chat', kind: SpaceKind.text))!;
    final news = (await mine.addSpace(mine.bySeed(c.seed)!, 'calls', kind: SpaceKind.text))!;
    expect(await mine.setReadOnly(mine.bySeed(c.seed)!, news.seed, true), isTrue);
    final have = mine.bySeed(c.seed)!;
    expect(mine.billsIn(have.channelOf(have.space(chat.seed)!), maya.id)?.tag, pay.tag);
    expect(mine.billsIn(have.channelOf(have.space(news.seed)!), maya.id), isNull, reason: 'replies in announcements are free');
    expect(mine.billsIn(have.channelOf(have.space(chat.seed)!), owner.id), isNull);
  });

  test('a new key is due where someone\'s time ran out under the newest, at most once an hour', () async {
    final pay = terms();
    await mine.setPay(mine.bySeed(c.seed)!, pay);
    final made = mine.keys!.newest(c.seed)!.at;
    PaidAccess.instance.hold(pay, maya.id, until: (made + 30 * 60 * 1000) ~/ 1000);
    now = made + 40 * 60 * 1000;
    expect(mine.paidLapsed(mine.bySeed(c.seed)!), isFalse, reason: 'the key is less than an hour old');
    now = made + 2 * 3600 * 1000;
    expect(mine.paidLapsed(mine.bySeed(c.seed)!), isTrue, reason: 'her time ran out under it');
    PaidAccess.instance.hold(pay, maya.id, until: (made - 1000) ~/ 1000);
    expect(mine.paidLapsed(mine.bySeed(c.seed)!), isFalse, reason: 'ran out before it was made: she was never given it');
    PaidAccess.instance.hold(pay, maya.id, until: -1);
    expect(mine.paidLapsed(mine.bySeed(c.seed)!), isFalse, reason: 'forever');
  });
}
