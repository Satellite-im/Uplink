import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/move.dart';
import 'package:ghost_relay/moves.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Found by the contracts' second audit, 2026-12-12: a move inside a home record (`m`) was under none of the limits of
/// the audit of 2026-12-11 (M5), was kept for good and said on to every relay, and moves.json was written whole at each
/// one. Each test fails without its fix.

final _rnd = Random(7);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];

Map<String, Object> _move(DateTime at, {List<int>? old, List<int>? next}) => MoveStatement.make(old ?? _bytes(32), next ?? _bytes(32), t: at.millisecondsSinceEpoch, nonce: () => _bytes(32));

void main() {
  group('in a home record', () {
    /// A made-up person's record with the move of them in it.
    Map<String, Object?> made(FakeNet net) {
      final who = Install();
      return {...who.record(['wss://x.test/hub'], at: net.clock), 'm': _move(net.clock, old: who.scalar)};
    }

    test('from installs: one place may say as many as it may by themselves, however many installs it makes', () async {
      final net = FakeNet();
      final a = TestRelay(net, 'a.test');
      var n = 0;
      for (var i = 0; i < Moves.freshADayAPlace + 10; i++) {
        // Ten from each install, all at one address.
        if (i % 10 == 0) n++;
        a.fed.said('$n'.padLeft(32, '0'), {'dir': 'home', 'rec': made(net)}, (_) {}, place: '203.0.113.9');
      }
      expect(a.moves.count, Moves.freshADayAPlace);
      // Another place's person is taken.
      a.fed.said('f' * 32, {'dir': 'home', 'rec': made(net)}, (_) {}, place: '198.51.100.4');
      expect(a.moves.count, Moves.freshADayAPlace + 1);
    });

    test('from a relay that isn\'t kept: a few a day, checked in their turn, and said to nobody', () async {
      final net = FakeNet();
      final urls = ['wss://a.test/hub', 'wss://b.test/hub'];
      final a = TestRelay(net, 'a.test', seed: 1, keep: urls);
      final b = TestRelay(net, 'b.test', seed: 2, keep: urls);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      final h = HandRelay();
      expect((await h.link(a))['ok'], isTrue);
      for (var i = 0; i < Federation.movesALinkADay + 15; i++) {
        h.say({'fed': 'home', 'rec': made(net)});
      }
      await pumpEventQueue();
      await net.settle();
      expect(a.moves.count, Federation.movesALinkADay);
      expect(a.moves.farCount, Federation.movesALinkADay);
      expect(b.moves.count, 0);
      // The same count as moves said by themselves: none is left for those.
      h.say({'fed': 'move', 'entry': {'move': _move(net.clock)}});
      await pumpEventQueue();
      await net.settle();
      expect(a.moves.count, Federation.movesALinkADay);
      // Nor as a relay links afresh.
      net.cut(a.url);
      net.cut(b.url);
      await net.pass(const Duration(minutes: 2));
      await net.settle();
      expect(a.fed.linkedWith(b.id), isTrue);
      expect(b.moves.count, 0);
    });

    for (final thief in [false, true]) {
      test('a person\'s own move is told to the other relays though a relay that isn\'t kept said ${thief ? 'a thief\'s' : 'it'} first', () async {
        final net = FakeNet();
        final urls = ['wss://a.test/hub', 'wss://b.test/hub'];
        final a = TestRelay(net, 'a.test', seed: 1, keep: urls);
        final b = TestRelay(net, 'b.test', seed: 2, keep: urls);
        await net.pass(const Duration(seconds: 1));
        await net.settle();
        final h = HandRelay();
        expect((await h.link(a))['ok'], isTrue);
        final old = Install(), next = Install(), other = Install();
        final mine = _move(net.clock, old: old.scalar, next: next.scalar);
        h.say({'fed': 'move', 'entry': {'move': thief ? _move(net.clock, old: old.scalar, next: other.scalar) : mine}});
        await pumpEventQueue();
        await net.settle();
        expect(a.moves.of(old.id)!.far, isTrue);
        expect(b.moves.retired(old.id), isFalse);
        await next.signIn(a);
        next.say({'dir': 'move', 'move': mine});
        await pumpEventQueue();
        await net.settle();
        expect(a.moves.of(old.id)!.far, isFalse);
        expect(a.moves.of(old.id)!.contested, thief);
        expect(b.moves.retired(old.id), isTrue, reason: 'at once');
        expect(b.moves.of(old.id)!.contested, thief);
      });
    }

    test('moves a relay that isn\'t kept said, said again here by one place: no more of them than it may say', () {
      final now = DateTime.utc(2026, 12, 12);
      final told = <String>[];
      final m = Moves(now: () => now, freshADay: 3)..near = told.add;
      final all = [for (var i = 0; i < 6; i++) _move(now)];
      for (final x in all) {
        m.merge({'move': x}, from: 'r');
      }
      expect(m.farCount, 6);
      for (final x in all) {
        expect(m.take(x, place: '203.0.113.9').take, MoveTake.repeat);
      }
      expect((m.farCount, told.length), (3, 3));
    });

    test('a move had only from a relay that isn\'t kept isn\'t said to a kept one that sends them something; a person\'s own is', () async {
      final net = FakeNet();
      final urls = ['wss://a.test/hub', 'wss://b.test/hub'];
      final a = TestRelay(net, 'a.test', seed: 1, keep: urls);
      final b = TestRelay(net, 'b.test', seed: 2, keep: urls);
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      final h = HandRelay();
      expect((await h.link(a))['ok'], isTrue);
      // Two people who live on a, by their records; someone on b writes to each.
      final made = Install(), real = Install(), friend = Install();
      h.say({'fed': 'home', 'rec': {...made.record([a.url], at: net.clock), 'm': _move(net.clock, old: made.scalar)}});
      await pumpEventQueue();
      await net.settle();
      expect(a.moves.of(made.id)!.far, isTrue);
      await friend.signIn(b);
      await friend.giveHome(b);
      for (final who in [made, real]) {
        friend.say({'dir': 'home', 'rec': who.record([a.url])});
      }
      await pumpEventQueue();
      final n = friend.send(made.id, [1]);
      await pumpEventQueue();
      await net.pass(const Duration(seconds: 1));
      await net.settle();
      expect(friend.answerTo(n), isNotNull);
      expect(friend.answerTo(n)!['nak'], n);
      expect(b.moves.count, 0);
      a.fed.said('f' * 32, {'dir': 'home', 'rec': {...real.record([a.url], at: net.clock), 'm': _move(net.clock, old: real.scalar)}}, (_) {}, place: '198.51.100.4');
      await net.settle();
      expect(b.moves.retired(real.id), isTrue);
    });
  });

  group('kept in all', () {
    var clock = DateTime.utc(2026, 12, 12, 10);
    Moves full(int most, {Set<String> people = const {}}) => Moves(now: () => clock, keptMost: most)..knows = people.contains;
    setUp(() => clock = DateTime.utc(2026, 12, 12, 10));
    void later() => clock = clock.add(const Duration(minutes: 1));

    test('full of made-up ones, a person\'s is taken, and no number of made-up ones puts it out', () {
      final person = _move(clock), second = _move(clock), old = [for (var i = 0; i < 6; i++) _move(clock)];
      final moves = full(4, people: {person['o'] as String, second['o'] as String});
      for (final m in old.take(4)) {
        later();
        expect(moves.take(m).take, MoveTake.fresh);
      }
      later();
      expect(moves.take(person).take, MoveTake.fresh);
      expect(moves.count, 4);
      expect(moves.retired(old[0]['o'] as String), isFalse, reason: 'the oldest of nobody\'s went for it');
      for (var i = 0; i < 12; i++) {
        later();
        expect(moves.take(_move(clock)).take, MoveTake.fresh);
      }
      expect(moves.count, 4);
      expect(moves.retired(person['o'] as String), isTrue);
      expect(moves.of(person['o'] as String)!.stranger, isFalse);
      later();
      expect(moves.take(second).take, MoveTake.fresh);
      expect([for (final m in [person, second]) moves.retired(m['o'] as String)], [true, true]);
    });

    test('full of people\'s: another person\'s is still taken, a made-up one is not', () {
      final people = [for (var i = 0; i < 4; i++) _move(clock)];
      final moves = full(3, people: {for (final m in people) m['o'] as String});
      for (final m in people) {
        later();
        expect(moves.take(m).take, MoveTake.fresh);
      }
      later();
      expect(moves.take(_move(clock)).take, MoveTake.busy);
      expect(moves.count, 4);
    });

    test('what another relay says of who is a person\'s stands; two full ones don\'t hand each other the same ones', () {
      final moves = full(3);
      Map<String, Object?> said(Map<String, Object> m, {bool stranger = true}) => {'move': m, 'listed': false, 'at': clock.millisecondsSinceEpoch, if (stranger) 'stranger': true};
      final first = said(_move(clock)), person = _move(clock);
      expect(moves.merge(first, trusted: true), isTrue);
      later();
      expect(moves.merge(said(person, stranger: false), trusted: true), isTrue);
      for (var i = 0; i < 5; i++) {
        later();
        expect(moves.merge(said(_move(clock)), trusted: true), isTrue);
      }
      expect(moves.count, 3);
      expect(moves.retired(person['o'] as String), isTrue);
      expect(moves.merge(first, trusted: true), isFalse, reason: 'older than any it could take the place of');
      // Known here as nobody's, then said by a relay that knows them.
      later();
      final m = _move(clock);
      expect(moves.merge(said(m), trusted: true), isTrue);
      expect(moves.of(m['o'] as String)!.stranger, isTrue);
      expect(moves.merge(said(m, stranger: false), trusted: true), isTrue);
      expect(moves.of(m['o'] as String)!.stranger, isFalse);
      expect(moves.merge(said(m), trusted: true), isFalse, reason: 'and stays so');
      expect(moves.of(m['o'] as String)!.stranger, isFalse);
    });
  });

  group('on disk', () {
    late Directory dir;
    final clock = DateTime.utc(2026, 12, 12, 10);
    setUp(() => dir = Directory.systemTemp.createTempSync('moves'));
    tearDown(() => dir.deleteSync(recursive: true));
    Moves open({int most = Moves.maxKept}) {
      final m = Moves(dataDir: dir, now: () => clock, keptMost: most);
      m.listen((_, _) => m.save());
      return m..load();
    }

    File file(String n) => File('${dir.path}/$n');

    test('a move answered as taken is on disk at once, without the whole file written for it', () {
      final moves = open();
      final said = [for (var i = 0; i < 20; i++) _move(clock)];
      for (final m in said) {
        expect(moves.take(m).take, MoveTake.fresh);
      }
      expect(file('moves.json').existsSync(), isFalse);
      expect(file('moves-new.log').readAsLinesSync().where((l) => l.isNotEmpty), hasLength(20));
      if (!Platform.isWindows) expect(file('moves-new.log').statSync().mode & 0x1ff, 0x180);
      // Stopped dead here, its last line half written: read back by the next start, which makes the file whole.
      file('moves-new.log').writeAsStringSync('{"e":{"move":{"o', mode: FileMode.append);
      final again = open();
      expect(again.count, 20);
      expect(again.of(said[3]['o'] as String)!.move.sameAs(said[3]), isTrue);
      expect((jsonDecode(file('moves.json').readAsStringSync()) as Map)['moves'], hasLength(20));
      expect(file('moves-new.log').existsSync(), isFalse);
      moves.flush();
    });

    test('a contest, a "wasn\'t me" and one let go are kept the same way', () {
      final moves = open(most: 2);
      final old = _bytes(32);
      final a = _move(clock), b = _move(clock, old: old), c = _move(clock, old: old), d = _move(clock);
      for (final m in [a, b, c, d]) {
        moves.take(m);
      }
      moves.wasnt(d['o'] as String, 'a' * 32);
      expect(moves.count, 2);
      final again = open(most: 2);
      expect(again.count, 2);
      expect(again.retired(a['o'] as String), isFalse);
      expect(again.of(b['o'] as String)!.contest!.n, c['n']);
      expect(again.of(d['o'] as String)!.wasnt, 'a' * 32);
      moves.flush();
    });

    test('a line cut short by a full disk takes no other with it', () {
      final dir = Directory.systemTemp.createTempSync('torn');
      addTearDown(() => dir.deleteSync(recursive: true));
      final now = DateTime.utc(2026, 12, 12);
      Moves open() {
        final m = Moves(dataDir: dir, now: () => now);
        m.listen((_, _) => m.save());
        return m..load();
      }

      final m = open();
      m.take(_move(now));
      File('${dir.path}/moves-new.log').writeAsStringSync('{"e":{"move":{"o', mode: FileMode.append);
      m.take(_move(now));
      // Nor where they are set aside after it.
      File('${dir.path}/moves-new.log').copySync('${dir.path}/moves-new.old.log');
      File('${dir.path}/moves-new.old.log').writeAsStringSync('{"e":{"mo', mode: FileMode.append);
      expect(open().count, 2);
      m.flush();
    });

    test('lines set aside by a write that never finished are read before those after them', () {
      final moves = open();
      final m = _move(clock), n = _move(clock);
      moves.take(m);
      file('moves-new.log').renameSync('${dir.path}/moves-new.old.log');
      moves.take(n);
      moves.wasnt(m['o'] as String, 'b' * 32);
      final again = open();
      expect(again.count, 2);
      expect(again.of(m['o'] as String)!.wasnt, 'b' * 32);
      expect(file('moves-new.old.log').existsSync(), isFalse);
      moves.flush();
    });

    test('the whole file is written a little later, once, and the lines go', () async {
      final moves = open();
      for (var i = 0; i < 5; i++) {
        moves.take(_move(clock));
      }
      final until = DateTime.now().add(Moves.wholeAfter + const Duration(seconds: 15));
      while (!(file('moves.json').existsSync() && !file('moves-new.old.log').existsSync()) && DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect((jsonDecode(file('moves.json').readAsStringSync()) as Map)['moves'], hasLength(5));
      expect(file('moves-new.log').existsSync(), isFalse);
      expect(file('moves-new.old.log').existsSync(), isFalse);
      moves.take(_move(clock));
      moves.flush();
      expect((jsonDecode(file('moves.json').readAsStringSync()) as Map)['moves'], hasLength(6));
      expect(file('moves-new.log').existsSync(), isFalse);
    }, timeout: const Timeout(Duration(minutes: 1)));
  });
}
