import 'dart:io';

import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/referrals.dart';
import 'package:ghost_relay/stardust_buckets.dart';
import 'package:ghost_relay/stardust_locks.dart';
import 'package:test/test.dart';

/// Locked Stardust (stardust_locks.dart) and referring a friend (referrals.dart): the welcome gift is shown but locked
/// until the account and its number are a month old, then free; a referral's 50 and 200 are locked until the friend
/// verifies a number never seen here, then given bound with the 500.
void main() {
  late Directory dir;
  late DateTime clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stardust_locks_test');
    clock = DateTime.utc(2026, 12, 8, 12);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('the welcome gift, through handles.dart', () {
    final maya = 'a' * 32;
    late Handles handles;
    late StardustBuckets buckets;
    late StardustLocks locks;
    var grown = false;
    final heard = <Map>[];

    Future<void> open() async {
      handles = Handles(dataDir: dir, now: () => clock, welcome: 1000)..load();
      buckets = StardustBuckets(dataDir: dir, now: () => clock)..load();
      handles.buckets = buckets;
      buckets.seed(handles.balances);
      locks = StardustLocks(dataDir: dir, now: () => clock, creditFree: handles.creditFree, giveBound: handles.giveBound, grown: (_) => grown, told: handles.tellSouls)..load();
      handles.locks = locks;
    }

    test('is locked and shown, not spent or withdrawn, and free once the account is grown', () async {
      grown = false;
      await open();
      handles.came(maya, (m) => heard.add(m), key: List.filled(33, 7));
      await handles.said(maya, {'dir': 'claim', 'name': 'maya'});
      expect(handles.soulsOf(maya), 0, reason: 'not theirs to use yet');
      expect(locks.lockedOf(maya), 1000);
      final said = heard.lastWhere((m) => m['dir'] == 'souls');
      expect(said['n'], 0);
      final locked = said['locked'] as Map;
      expect(locked['n'], 1000);
      expect(locked['list'], [
        {'n': 1000, 'why': Handles.welcomeWhy, 'until': 'grown'},
      ]);
      expect(locked['age'], 30);
      expect(locked['since'], '2026-12-08', reason: 'for the days left');
      expect(locked.containsKey('phoneSince'), isFalse);
      expect(handles.takeFree(maya, 1, 'To the chain', 'chain'), isFalse);

      locks.tick();
      expect(handles.soulsOf(maya), 0, reason: 'still a month to go');

      grown = true;
      await handles.said(maya, {'dir': 'souls?'});
      expect(handles.soulsOf(maya), 1000);
      expect(buckets.freeOf(maya, 1000), 1000, reason: 'withdrawable (Matt: "Withdrawable")');
      expect(locks.lockedOf(maya), 0);
      expect(heard.last['locked'], isNull);

      // Kept: a restart neither loses a lock nor gives it twice.
      await open();
      expect(locks.lockedOf(maya), 0);
      expect(handles.soulsOf(maya), 1000);
    });

    test('a lock is kept across a restart', () async {
      grown = false;
      await open();
      handles.came(maya, (_) {}, key: List.filled(33, 7));
      await handles.said(maya, {'dir': 'claim', 'name': 'maya'});
      handles.save();
      await open();
      expect(locks.lockedOf(maya), 1000);
      await handles.said(maya, {'dir': 'claim', 'name': 'maya2'});
      expect(locks.lockedOf(maya), 1000, reason: 'one welcome, ever');
    });
  });

  group('referrals', () {
    const maya = 'maya', kevin = 'kevin', lu = 'lu';
    final given = <(String, int, String)>[];
    final freed = <(String, int)>[];
    final phones = <String, String>{};
    final since = <String, DateTime>{};
    late StardustLocks locks;
    late Referrals refs;

    Referrals open() {
      locks = StardustLocks(
        dataDir: dir,
        now: () => clock,
        creditFree: (to, n, why, by) {
          freed.add((to, n));
          return n;
        },
        giveBound: (to, n, why) {
          given.add((to, n, why));
          return n;
        },
        grown: (_) => false,
        told: (_) {},
      )..load();
      return Referrals(
        locks: locks,
        giveBound: (to, n, why) {
          given.add((to, n, why));
          return n;
        },
        whoOf: (id) => phones[id] == null ? null : 'phone|${phones[id]}',
        phoneKeyOf: (id) => phones[id],
        sinceOf: (id) => since[id],
        nameOf: (id) => id,
        dataDir: dir,
        now: () => clock,
      )..load();
    }

    setUp(() {
      given.clear();
      freed.clear();
      phones
        ..clear()
        ..addAll({maya: 'pm'});
      since
        ..clear()
        ..addAll({maya: DateTime.utc(2026, 1, 1), kevin: DateTime.utc(2026, 12, 8)});
      refs = open();
      refs.seen(['pm', 'old']);
    });

    void days(int n, {String who = kevin}) {
      for (var d = 0; d < n; d++) {
        refs.talked(who, maya);
        clock = clock.add(const Duration(days: 1));
      }
    }

    test('50 on joining and 200 at 15 active days stay locked until the friend verifies a new number; then 750, bound', () {
      expect(refs.codeOf(kevin), isNull, reason: 'a code needs a number');
      final code = refs.codeOf(maya)!;
      expect(code, hasLength(8));
      expect(refs.codeOf(maya), code);
      expect(refs.claim(kevin, 'https://satellite.im/r/${code.toLowerCase()}'), isNull);
      expect(locks.lockedOf(maya), 50);
      expect(given, isEmpty);

      days(14);
      expect(locks.lockedOf(maya), 50);
      refs.talked(kevin, kevin);
      expect(locks.lockedOf(maya), 50, reason: 'writing to oneself is no day');
      days(1);
      expect(locks.lockedOf(maya), 250);
      expect(refs.standing(maya)['locked'], 250);
      expect((refs.standing(maya)['friends'] as List).single, containsPair('days', 15));

      phones[kevin] = 'pk';
      refs.verified(kevin, 'pk');
      expect(locks.lockedOf(maya), 0);
      expect(given.map((g) => (g.$1, g.$2)), [(maya, 50), (maya, 200), (maya, 500)]);
      expect(freed, isEmpty, reason: 'never withdrawable');
      expect(refs.standing(maya), containsPair('earned', 750));
      expect(refs.standing(kevin), containsPair('by', maya));
    });

    test('the 200 is given at once when the number came first', () {
      refs.claim(kevin, refs.codeOf(maya)!);
      phones[kevin] = 'pk';
      refs.verified(kevin, 'pk');
      expect(given.map((g) => g.$2), [50, 500]);
      days(15);
      expect(given.map((g) => g.$2), [50, 500, 200]);
      expect(locks.lockedOf(maya), 0);
    });

    test('a number seen before drops the friend and what was locked for them', () {
      refs.claim(kevin, refs.codeOf(maya)!);
      phones[kevin] = 'old';
      refs.verified(kevin, 'old');
      expect(locks.lockedOf(maya), 0);
      expect(given, isEmpty);
      days(15);
      expect(locks.lockedOf(maya), 0);
      expect(((refs.standing(maya)['friends'] as List).single as Map)['state'], 'dropped');
    });

    test('no number within 90 days: dropped', () {
      refs.claim(kevin, refs.codeOf(maya)!);
      clock = clock.add(const Duration(days: 91));
      refs.tick();
      expect(locks.lockedOf(maya), 0);
      phones[kevin] = 'pk';
      refs.verified(kevin, 'pk');
      expect(given, isEmpty);
    });

    test('a number verified first by the friend before the code still counts; one entered too late, twice, or one\'s own does not', () {
      phones[kevin] = 'pk';
      refs.verified(kevin, 'pk');
      expect(refs.claim(kevin, 'NOPE2345'), 'code');
      final code = refs.codeOf(maya)!;
      expect(refs.claim(maya, code), 'self');
      expect(refs.claim(kevin, code), isNull);
      expect(given.map((g) => g.$2), [50, 500]);
      expect(refs.claim(kevin, code), 'already');
      since[lu] = DateTime.utc(2026, 11, 1);
      expect(refs.claim(lu, code), 'late');
      expect(refs.standing(lu)['canClaim'], isFalse);
    });

    test('at most 10 friends in 30 days', () {
      final code = refs.codeOf(maya)!;
      for (var i = 0; i < 11; i++) {
        final f = 'f$i';
        since[f] = DateTime.utc(clock.year, clock.month, clock.day);
        expect(refs.claim(f, code), isNull);
        phones[f] = 'p$i';
        refs.verified(f, 'p$i');
      }
      expect(given.where((g) => g.$2 == 500), hasLength(10));
      expect(locks.lockedOf(maya), 0);
    });

    test('kept across a restart, and moved to new keys', () {
      final code = refs.codeOf(maya)!;
      refs.claim(kevin, code);
      days(3);
      refs = open();
      expect(locks.lockedOf(maya), 50);
      expect(refs.codeOf(maya), code);
      refs.moved(maya, 'maya2');
      locks.moved(maya, 'maya2');
      phones['maya2'] = 'pm';
      expect(refs.codeOf('maya2'), code);
      phones[kevin] = 'pk';
      refs.verified(kevin, 'pk');
      expect(given.map((g) => (g.$1, g.$2)), [('maya2', 50), ('maya2', 500)]);
    });
  });
}
