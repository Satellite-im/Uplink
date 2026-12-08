// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// Two of the ways a packet was lost on the connection to the relay (lib/net/hub_carrier.dart). The relay hands a packet
// to a connection, says it was passed on, and holds it no longer; and the app, back on the screen after a while, let
// its connection go and made another (HubCarrier.nudge) without asking whether the one it held was alive. Whatever the
// relay had written on the old one and the app had not read yet was dropped with it. Here the app asks first ([alive]),
// keeps a connection that answers, and goes on reading the packets of one it has let go until that one ends.
//
// And a third, of a room that keeps what was written in it (the account's own room, lib/net/own_room.dart): the time a
// join asks the room from. Kept on the strength of the relay's answer, or of having stayed connected a while, it could
// move past packets the room had yet to hand over, and those were never asked for again. Here whoever joins keeps the
// time itself and is told a join's time only once a packet asked for after the join has come ([HubCarrier.join]'s
// `after` and `settled`): the relay hands a connection its packets in the order it took them up.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';

import 'support/hub_pair.dart';
import 'support/relay_net.dart';

/// Waits for [ok], however long the machine takes (four seconds at most), not for a length of time.
Future<void> _until(bool Function() ok, String what) async {
  for (var i = 0; i < 800 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ok(), isTrue, reason: what);
}

Future<void> _tick([int ms = 60]) => Future<void>.delayed(Duration(milliseconds: ms));

/// A packet as the hub hands it to the account it is for: `[1][from, 16 bytes][the packet]`.
Uint8List _handed(int n) => Uint8List.fromList([1, ...List.filled(16, 0xab), n, n, n]);

/// A hub that says what a test has it say: its hello, then `ok` to whatever signs in where [takes], else a refusal.
class _Scripted implements HubLink {
  _Scripted({this.takes = true}) {
    _said.add(jsonEncode({'hello': '00' * 32}));
  }
  final bool takes;
  final _said = StreamController<Object>();
  bool closed = false;

  /// What the app said to it, in order.
  final List<Object> fromApp = [];

  /// Says [what] to the app, as the hub would.
  void tell(Object what) => _said.add(what);

  /// Ends it, as a connection closed at last does.
  void end() => _said.close();

  @override
  Stream<Object> get said => _said.stream;
  @override
  void say(Object message) {
    fromApp.add(message);
    if (message is String && message.contains('"sig"')) _said.add(jsonEncode(takes ? {'ok': true, 'held': 0} : {'ok': false, 'err': 'no'}));
  }

  /// Closed by the app: a real connection goes on handing over what was already on its way until the far end answers.
  @override
  Future<void> close() async => closed = true;
}

void main() {
  late MemoryHub memory;
  late HubCarrier c;
  late List<List<int>> heard;

  HubCarrier route(MemoryHub to, {Duration retry = const Duration(milliseconds: 20)}) => HubCarrier(url: to.url, signer: KeysSigner(NetKeys.generate()), retry: retry, dial: to.dial);

  Future<void> up(HubCarrier r) async {
    await r.start();
    await _until(() => r.state.value == CarrierState.up, r.problem ?? 'it never signed in');
  }

  setUp(() {
    memory = MemoryHub();
    c = route(memory);
    heard = [];
    c.arrived.listen((a) => heard.add(a.bytes));
    HubCarrier.nudgeWait = const Duration(milliseconds: 150);
  });
  tearDown(() async {
    HubCarrier.nudgeWait = const Duration(seconds: 3);
    await c.stop();
  });

  group('asking whether the relay is there', () {
    test('a connection the relay answers on is alive', () async {
      await up(c);
      expect(await c.alive(), isTrue);
      expect(await c.alive(within: const Duration(milliseconds: 500)), isTrue, reason: 'asked again, answered again');
      expect(memory.pairs.length, 1, reason: 'asked on the connection held, which is left as it is');
    });

    test('one the relay\'s answers never come back on is not', () async {
      await up(c);
      // The phone let the connection die without saying so: what the app says goes nowhere it is answered from.
      memory.pairs.single.dropToApp = (said) => said is String && said.contains('"pong"');
      final began = DateTime.now();
      expect(await c.alive(within: const Duration(milliseconds: 200)), isFalse);
      expect(DateTime.now().difference(began), lessThan(const Duration(seconds: 2)), reason: 'it waits as long as it was told, no longer');
      expect(memory.pairs.single.dropped, 1, reason: 'the relay did answer; the answer was lost on the way');
      expect(c.state.value, CarrierState.up, reason: 'asking changes nothing: whoever asked decides what to do');
    });

    test('with no connection, or one that ends while it is asked, the answer is no at once', () async {
      expect(await c.alive(), isFalse, reason: 'not started');
      await up(c);
      memory.pairs.single.dropToApp = (said) => said is String && said.contains('"pong"');
      final began = DateTime.now();
      final asked = c.alive(within: const Duration(seconds: 30));
      memory.pairs.single.cut();
      expect(await asked, isFalse);
      expect(DateTime.now().difference(began), lessThan(const Duration(seconds: 5)), reason: 'told as the connection went, not half a minute later');
      await c.stop();
      expect(await c.alive(), isFalse, reason: 'stopped');
    });

    test('an asking is over when its connection is let go: an answer on the next one is no answer to it', () async {
      final first = _Scripted(), second = _Scripted();
      final links = [first, second];
      final r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(milliseconds: 20), dial: (_) async => links.removeAt(0));
      addTearDown(r.stop);
      await up(r);
      var answer = 'none yet';
      unawaited(r.alive(within: const Duration(seconds: 30)).then((ok) => answer = '$ok'));
      r.redial('the way out changed');
      await _until(() => r.state.value == CarrierState.up && links.isEmpty, 'signed in again on the second connection');
      expect(answer, 'false', reason: 'said as the connection asked on was let go');
      // The number the first asking went with, said on the connection made since: nothing waits for it.
      second.tell(jsonEncode({'pong': 1}));
      await _tick();
      expect(answer, 'false');
      expect(r.state.value, CarrierState.up);
    });

    test('whoever keeps the rooms is asked too, and answers by the way the rooms\' packets come', () async {
      await up(c);
      expect(await c.alive(rooms: true), isTrue);
      expect(c.looking, isEmpty, reason: 'the asking is no room looked at');
      memory.pairs.single.dropToApp = (said) => said is String && said.contains('"look"');
      expect(await c.alive(rooms: true, within: const Duration(milliseconds: 200)), isFalse);
      expect(await c.alive(within: const Duration(milliseconds: 500)), isTrue, reason: 'the relay itself still answers');
    });

    // What a relay with a rooms' relay passes on to it, and answers nothing of itself: `look` (relay/lib/hub.dart,
    // _aboutRooms), as it does a room's packets. A ping it answers itself.
    test('the rooms\' keeper is asked who is in a room made up for the asking, and the asking is taken back', () async {
      final link = _Scripted();
      final r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(hours: 1), dial: (_) async => link);
      addTearDown(r.stop);
      await up(r);
      link.fromApp.clear();
      var answer = 'none yet';
      unawaited(r.alive(rooms: true).then((ok) => answer = '$ok'));
      final asked = jsonDecode(link.fromApp.single as String) as Map;
      expect(asked.keys, ['look', 'token']);
      expect([RegExp(r'^[0-9a-f]{32}$').hasMatch(asked['look'] as String), RegExp(r'^[0-9a-f]{64}$').hasMatch(asked['token'] as String)], [true, true]);
      await _tick(20);
      expect(answer, 'none yet');
      // Someone else's room said to be empty is no answer to it.
      link.tell(jsonEncode({'room': 'ef' * 16, 'look': <String>[]}));
      await _tick(20);
      expect(answer, 'none yet');
      // Nor is the relay's own answer, whatever number it says it answers.
      link.tell(jsonEncode({'pong': asked['look']}));
      await _tick(20);
      expect(answer, 'none yet');
      link.tell(jsonEncode({'room': asked['look'], 'look': <String>[]}));
      await _tick(20);
      expect(answer, 'true');
      expect(jsonDecode(link.fromApp.last as String), {'unlook': asked['look']});
      expect(r.looking.keys, ['ef' * 16], reason: 'only the room the relay spoke of unasked is taken for one looked at, as ever');
    });

    // A relay answers nothing about the rooms a connection looks at past its two hundredth (relay/lib/hub.dart
    // maxLooks): an asking sent there would read as a rooms' keeper that is gone.
    test('an app that looks at about as many rooms as a relay lets a connection look at asks the relay itself', () async {
      final link = _Scripted();
      final r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(hours: 1), dial: (_) async => link);
      addTearDown(r.stop);
      await up(r);
      for (var i = 0; i < HubCarrier.mostLooks - 1; i++) {
        r.look(i.toRadixString(16).padLeft(32, '0'), 'cd' * 32);
      }
      link.fromApp.clear();
      var first = 'none yet', second = 'none yet';
      unawaited(r.alive(rooms: true, within: const Duration(seconds: 30)).then((ok) => first = '$ok'));
      expect((jsonDecode(link.fromApp.single as String) as Map).keys, ['look', 'token'], reason: 'one more is within what the relay answers');
      // That asking, not answered yet, is one more room looked at: the next goes to the relay itself.
      unawaited(r.alive(rooms: true, within: const Duration(seconds: 30)).then((ok) => second = '$ok'));
      final ping = jsonDecode(link.fromApp.last as String) as Map;
      expect(ping.keys, ['ping']);
      link.tell(jsonEncode({'pong': ping['ping']}));
      await _tick(20);
      expect([first, second], ['none yet', 'true']);
    });

    test('on a relay whose rooms are on another, both askings are answered', () async {
      final net = RelayNet();
      const boxUrl = 'wss://home.test/hub', nearUrl = 'wss://near.test/hub';
      net.relay('home.test', keep: const [boxUrl, nearUrl]);
      final near = net.relay('near.test', keep: const [boxUrl, nearUrl], roomHome: boxUrl);
      await _until(() => net.feds[nearUrl]!.roomsAway, 'the near relay never linked to the rooms\' relay');
      final r = route(near);
      addTearDown(r.stop);
      await up(r);
      expect(r.roomsAt, boxUrl);
      expect(await r.alive(rooms: true), isTrue);
      expect(await r.alive(), isTrue);
    });
  });

  group('back on the screen after a long time away', () {
    test('a connection that answers is kept, and what the relay wrote on it meanwhile is not lost', () async {
      await up(c);
      final states = <CarrierState>[];
      c.state.addListener(() => states.add(c.state.value));
      // The relay hands the account a packet as the app comes back: it has said "passed on" and holds it no longer.
      memory.pairs.single.socket.add(_handed(7));
      c.nudge(away: const Duration(minutes: 3));
      await _tick(400);
      expect(heard, [[7, 7, 7]], reason: 'the packet written as the app came back');
      expect(memory.pairs.length, 1, reason: 'no other connection was made');
      expect(memory.pairs.single.isOpen, isTrue);
      expect(states, isEmpty, reason: 'up throughout: nobody was told the route went');
      expect(memory.hub.connected, 1);
    });

    test('one that does not answer is made again', () async {
      await up(c);
      // Dead without saying so: nothing the relay says reaches the app.
      memory.pairs.single.dropToApp = (_) => true;
      c.nudge(away: const Duration(minutes: 3));
      await _until(() => memory.pairs.length == 2 && c.state.value == CarrierState.up, 'never made again');
      expect(memory.pairs.first.isOpen, isFalse, reason: 'the dead one was let go');
      expect(await c.alive(), isTrue);
    });

    test('a short time away asks nothing; a connection that is down is tried now', () async {
      final slow = route(memory, retry: const Duration(hours: 1));
      addTearDown(slow.stop);
      await up(slow);
      var said = 0;
      memory.pairs.last.dropToApp = (s) {
        if (s is String && s.contains('"pong"')) said++;
        return false;
      };
      slow.nudge(away: const Duration(seconds: 5));
      await _tick(100);
      expect(said, 0, reason: 'away a moment: the connection is trusted');
      // It ends while the relay is asked: dialled at once, though the next try by itself is an hour off.
      memory.pairs.last.dropToApp = (_) => true;
      slow.nudge(away: const Duration(minutes: 3));
      memory.pairs.last.cut();
      await _until(() => slow.state.value == CarrierState.up && memory.pairs.last.isOpen, 'not dialled again until its hour was up');
    });
  });

  group('a connection the app let go of', () {
    test('still hands over the packets the relay had written on it; the relay\'s own words on it are passed over', () async {
      await up(c);
      final old = memory.pairs.single;
      old.socket.add(_handed(1));
      old.socket.add(jsonEncode({'here': ['ab' * 16]}));
      old.socket.add(_handed(2));
      // The way out changed: the connection is made again at once.
      c.redial('the way out changed');
      await _until(() => memory.pairs.length == 2 && c.state.value == CarrierState.up, 'never made again');
      await _tick();
      expect(heard, [[1, 1, 1], [2, 2, 2]], reason: 'written before the connection was made again');
      expect(c.here.value, isEmpty, reason: 'what the relay said of who is here was the old connection\'s');
    });

    test('hands over a room\'s packets too', () async {
      await up(c);
      const room = 'abababababababababababababababab';
      await c.join(room, 'cd' * 32);
      final rooms = <List<int>>[];
      c.roomPackets.listen((p) => rooms.add(p.bytes));
      memory.pairs.single.socket.add(Uint8List.fromList([2, ...NetCrypto.unhex(room), ...List.filled(16, 0xab), 5]));
      c.redial('the way out changed');
      await _until(() => memory.pairs.length == 2 && c.state.value == CarrierState.up, 'never made again');
      await _tick();
      expect(rooms, [[5]]);
    });

    test('takes nothing once the route is stopped, nor when it is started again', () async {
      await up(c);
      memory.pairs.single.socket.add(_handed(3));
      await c.stop();
      await _tick();
      expect(heard, isEmpty, reason: 'stopped: nothing is taken');
      await up(c);
      await _tick();
      expect(heard, isEmpty, reason: 'nor from the connection of before the stop');
    });

    test('goes on handing them over for as long as it takes to end', () async {
      final links = <_Scripted>[];
      final r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(milliseconds: 20), dial: (_) async {
        final l = _Scripted();
        links.add(l);
        return l;
      });
      addTearDown(r.stop);
      final got = <List<int>>[];
      r.arrived.listen((a) => got.add(a.bytes));
      await up(r);
      r.redial('the way out changed');
      await _until(() => links.length == 2 && r.state.value == CarrierState.up, 'never made again');
      // Closed by the app, and the far end has yet to answer: what was on its way still comes.
      expect(links.first.closed, isTrue);
      links.first.tell(_handed(4));
      await _tick();
      expect(got, [[4, 4, 4]]);
      links.first.end();
      await _tick();
      expect(r.state.value, CarrierState.up, reason: 'the old connection ending is nothing to the one held');
    });

    test('that never signed in is given no ear at all', () async {
      final refused = _Scripted(takes: false);
      final r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(hours: 1), dial: (_) async => refused);
      addTearDown(r.stop);
      final got = <List<int>>[];
      r.arrived.listen((a) => got.add(a.bytes));
      await r.start();
      await _until(() => r.state.value == CarrierState.down, 'the refusal never came');
      refused.tell(_handed(6));
      await _tick();
      expect(got, isEmpty, reason: 'a hub this app never signed in to hands it nothing');
    });
  });

  group('a room whose time to ask from is its joiner\'s to keep', () {
    const room = 'abababababababababababababababab';
    final token = 'cd' * 32;
    // The room the join's mark is kept in (HubCarrier.join, `settled`).
    final mark = HubCarrier.markOf(room, token);

    /// A packet in the room [of] as the hub hands it to a member: `[2][room, 16 bytes][who sent it, 16 bytes][it]`.
    Uint8List inRoom(String of, int n) => Uint8List.fromList([2, ...NetCrypto.unhex(of), ...List.filled(16, 0xab), n]);

    /// The relay's answer to a join of the room [of], timed [at].
    String joinedAt(String of, int at) => jsonEncode({'room': of, 'ok': true, 'members': <String>[], 'at': at});

    /// What the app said to [link] in words, in order.
    List<Map<String, dynamic>> words(_Scripted link) => [
          for (final s in link.fromApp)
            if (s is String) (jsonDecode(s) as Map).cast<String, dynamic>(),
        ];

    late List<_Scripted> links;
    late _Scripted link;
    late HubCarrier r;
    late List<int> settled;
    late int from;

    /// Joins the room as the account's own room does: the time to ask from its own, told of each join that is settled.
    void join() => unawaited(r.join(room, token, after: () => from, settled: settled.add).then<void>((_) {}, onError: (Object _) {}));

    setUp(() async {
      link = _Scripted();
      links = [link];
      r = HubCarrier(url: 'wss://scripted.test/hub', signer: KeysSigner(NetKeys.generate()), retry: const Duration(hours: 1), dial: (_) async => links.removeAt(0));
      settled = [];
      from = 0;
      await up(r);
      link.fromApp.clear();
    });
    tearDown(() async {
      HubCarrier.markWait = const Duration(seconds: 2);
      HubCarrier.joinSettles = const Duration(seconds: 30);
      await r.stop();
    });

    test('what it answers is said to the relay as it is, and a join\'s time is told once a packet from its mark\'s room has come', () async {
      from = 1234567;
      final joined = r.join(room, token, after: () => from, settled: settled.add);
      expect(words(link).single, {'join': room, 'token': token, 'after': 1234567}, reason: 'as it is: whoever keeps the time takes off what grace it wants');
      link.fromApp.clear();
      link.tell(joinedAt(room, 5000000));
      expect(await joined, isEmpty);
      // Answered: a second room, made from the first's name and token, is asked for all it keeps.
      expect(words(link).single, {'join': mark.room, 'token': mark.token, 'after': 0});
      link.fromApp.clear();
      final news = <String>[], packets = <String>[];
      r.roomEvents.listen((e) => news.add(e.room));
      r.roomPackets.listen((p) => packets.add('${p.room} ${p.bytes}'));
      // Neither the relay's answer about that room nor a packet of the room joined says the handing over is done.
      link.tell(joinedAt(mark.room, 5000009));
      link.tell(inRoom(room, 7));
      await _tick(20);
      expect(settled, isEmpty);
      expect([news, packets], [isEmpty, ['$room [7]']], reason: 'the mark\'s room is no room of anyone\'s');
      // A packet from it does: the relay took it up after everything the join was owed, and hands it over after.
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, [5000000]);
      expect(words(link).single, {'leave': mark.room}, reason: 'and its room is left');
      expect(packets, ['$room [7]'], reason: 'nor is the mark a packet of anyone\'s');
      // Once: another from it tells nothing more.
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect([settled, link.fromApp.length], [[5000000], 1]);
    });

    test('a time before any is asked as none, and the route\'s own keeping of join times is neither asked nor told of such a room', () async {
      HubCarrier.joinSettles = const Duration(milliseconds: 30);
      final asked = <String>[], told = <String>[];
      r
        ..recallJoinedAt = (room) {
          asked.add(room);
          return null;
        }
        ..rememberJoinedAt = (room, at) => told.add('$room $at');
      const plain = 'efefefefefefefefefefefefefefefef';
      from = -5;
      join();
      unawaited(r.join(plain, token).then<void>((_) {}, onError: (Object _) {}));
      expect(words(link), [{'join': room, 'token': token, 'after': 0}, {'join': plain, 'token': token, 'after': 0}]);
      link.tell(joinedAt(room, 5000000));
      link.tell(joinedAt(plain, 5000001));
      await _tick(150);
      // A room joined as ever is the route's to time, by having stayed connected a while.
      expect([asked, told], [[plain], ['$plain 5000001']]);
      expect(settled, isEmpty, reason: 'no length of time connected settles the other: only its mark');
    });

    test('where no mark comes in time one is kept there and asked for, once', () async {
      HubCarrier.markWait = const Duration(milliseconds: 120);
      join();
      link.tell(joinedAt(room, 5000000));
      await _tick(20);
      expect(words(link).last, {'join': mark.room, 'token': mark.token, 'after': 0});
      link.fromApp.clear();
      await _until(() => link.fromApp.length >= 2, 'no mark was kept');
      await _tick(400);
      expect(link.fromApp.length, 2, reason: 'one mark, asked for once');
      expect(link.fromApp.first, [3, ...NetCrypto.unhex(mark.room), 1], reason: 'kept in its room: a packet of one byte');
      expect(jsonDecode(link.fromApp.last as String), {'join': mark.room, 'token': mark.token, 'after': 0});
      expect(settled, isEmpty, reason: 'keeping one settles nothing: it has to come');
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, [5000000]);
    });

    test('a join whose connection goes before its mark comes is never told of; the next connection\'s join asks again and waits for its own', () async {
      join();
      link.tell(joinedAt(room, 5000000));
      await _tick(20);
      expect(words(link).last, {'join': mark.room, 'token': mark.token, 'after': 0});
      // The way out changed before anything came. Whoever keeps the time has another by now.
      final second = _Scripted();
      links.add(second);
      from = 4000000;
      r.redial('the way out changed');
      await _until(() => r.state.value == CarrierState.up && links.isEmpty, 'never signed in again');
      expect(words(second).where((m) => m.containsKey('join')).single, {'join': room, 'token': token, 'after': 4000000}, reason: 'joined again by itself, from the time its joiner keeps now');
      // The mark asked for on the connection let go comes on it at last (its packets are taken until it ends): it says
      // nothing of the join made since, answered or not.
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, isEmpty);
      second.tell(joinedAt(room, 7000000));
      await _tick(20);
      expect(words(second).last, {'join': mark.room, 'token': mark.token, 'after': 0});
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, isEmpty, reason: 'the new join waits for a mark on its own connection');
      second.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, [7000000], reason: 'the time of the join that was handed everything, and of no other');
    });

    test('a second join of the room on one connection has no mark of its own: the first\'s would come ahead of what it is owed', () async {
      join();
      link.tell(joinedAt(room, 5000000));
      await _tick(20);
      link.fromApp.clear();
      join();
      link.tell(joinedAt(room, 6000000));
      await _tick(20);
      expect(words(link), [{'join': room, 'token': token, 'after': 0}], reason: 'joined again, and no mark asked for again');
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect(settled, [5000000], reason: 'the earlier time: what came since is asked for again, and nothing is passed over');
    });

    test('a room left before its mark came is told of nothing, and the mark\'s room is left with it', () async {
      join();
      link.tell(joinedAt(room, 5000000));
      await _tick(20);
      link.fromApp.clear();
      r.leave(room);
      expect(words(link), [{'leave': mark.room}, {'leave': room}]);
      link.tell(inRoom(mark.room, 1));
      await _tick(20);
      expect([settled, link.fromApp.length], [isEmpty, 2]);
    });

    test('where the mark\'s room is refused nothing is kept there or asked for again, and the room joined is none the worse', () async {
      HubCarrier.markWait = const Duration(milliseconds: 80);
      join();
      link.tell(joinedAt(room, 5000000));
      await _tick(20);
      link.fromApp.clear();
      link.tell(jsonEncode({'room': mark.room, 'ok': false, 'err': 'full'}));
      await _tick(300);
      expect(link.fromApp, isEmpty);
      expect([settled, r.joins(room), r.joins(mark.room)], [isEmpty, isTrue, isFalse]);
    });

    test('against a relay: a first join is settled by a mark this device keeps, the next by the one kept then', () async {
      HubCarrier.markWait = const Duration(milliseconds: 300);
      await up(c);
      await c.join(room, token, after: () => from, settled: settled.add);
      await _tick(100);
      expect(settled, isEmpty, reason: 'the room keeps no mark yet');
      await _until(() => settled.length == 1, 'the first join was never settled');
      expect(memory.hub.keptIn(mark.room), 1);
      // Signed in again: joined again by itself, and the mark kept before comes right behind what the room hands over.
      c.redial('the way out changed');
      await _until(() => settled.length == 2, 'the join made again was never settled');
      expect(settled.last, greaterThanOrEqualTo(settled.first));
      await _tick(400);
      expect(memory.hub.keptIn(mark.room), 1, reason: 'the mark kept before served: no other was kept');
    });
  });
}
