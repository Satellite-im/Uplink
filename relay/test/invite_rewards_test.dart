import 'dart:io';

import 'package:ghost_relay/invite_rewards.dart';
import 'package:test/test.dart';

/// Stardust for inviting (invite_rewards.dart): paid for people who go on using Uplink, never for a sign-up, and never
/// twice for one number.
void main() {
  late Directory dir;
  late DateTime clock;
  late InviteRewards rewards;
  final given = <(String, int)>[];
  final takenBack = <(String, int)>[];
  final phones = <String, String>{};
  final since = <String, DateTime>{};
  final old = DateTime.utc(2026, 1, 1);
  // Maya invites; Kevin is invited; Ana, Bo and Cy are established people Kevin may write to.
  const maya = 'maya', kevin = 'kevin', ana = 'ana', bo = 'bo', cy = 'cy';

  InviteRewards open() => InviteRewards(
    dataDir: dir,
    now: () => clock,
    giveBound: (to, n, why) {
      given.add((to, n));
      return n;
    },
    takeBack: (id, n, why) {
      takenBack.add((id, n));
      return n;
    },
    phoneKeyOf: (id) => phones[id],
    whoOf: (id) => phones[id] == null ? null : 'phone|${phones[id]}',
    sinceOf: (id) => since[id],
    established: (id) => phones[id] != null && since[id] != null && clock.difference(since[id]!) >= InviteRewards.inviterAge,
  )..load();

  setUp(() {
    dir = Directory.systemTemp.createTempSync('invite_rewards_test');
    clock = DateTime.utc(2026, 12, 8, 12);
    given.clear();
    takenBack.clear();
    phones
      ..clear()
      ..addAll({maya: 'pm', ana: 'pa', bo: 'pb', cy: 'pc'});
    since
      ..clear()
      ..addAll({maya: old, ana: old, bo: old, cy: old});
    rewards = open();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Kevin, invited by Maya, verifies his number.
  bool join({String phone = 'pk', String who = kevin}) {
    rewards.left(maya, phone);
    clock = clock.add(const Duration(hours: 2));
    since[who] = DateTime.utc(clock.year, clock.month, clock.day);
    phones[who] = phone;
    return rewards.verified(who, phone);
  }

  /// [days] days of writing to [to].
  void use(int days, List<String> to) {
    for (var d = 0; d < days; d++) {
      for (final t in to) {
        rewards.talked(kevin, t);
      }
      clock = clock.add(const Duration(days: 1));
      rewards.tick();
    }
  }

  test('nothing for joining; A after seven active days; B at 30 days with three established people', () {
    expect(join(), isTrue);
    rewards.tick();
    expect(given, isEmpty);
    use(6, [maya]);
    expect(given, isEmpty);
    use(1, [ana, bo, cy]);
    expect(given, [(maya, 250), (kevin, 250)]);
    clock = clock.add(const Duration(days: 24));
    rewards.tick();
    expect(given, [(maya, 250), (kevin, 250), (maya, 250)]);
    expect(rewards.standing(kevin), isNull, reason: 'decided, and what was kept of it dropped');
  });

  test('B is not paid for writing only to the inviter, or to people who are not established', () {
    join();
    since[ana] = clock.subtract(const Duration(days: 3));
    use(8, [maya, ana]);
    expect(given.length, 2);
    clock = clock.add(const Duration(days: 30));
    rewards.tick();
    expect(given.length, 2);
  });

  test('not active enough in the window: nothing', () {
    join();
    use(3, [ana]);
    clock = clock.add(const Duration(days: 28));
    use(5, [ana]);
    expect(given, isEmpty);
  });

  test('a number is worth one invite ever; the first to leave one is the inviter', () {
    rewards.left(ana, 'pk');
    expect(join(), isTrue);
    use(7, [bo]);
    expect(given.first, (ana, 250), reason: 'Ana left hers first');
    // Kevin gives the number up and another key verifies it: never counted again.
    rewards.left(maya, 'pk');
    expect(rewards.verified('kevin2', 'pk'), isFalse);
  });

  test('refused: inviting yourself, an inviter who is nobody, an old account, an invite left too long ago', () {
    // Maya's other key, with her own number.
    rewards.left(maya, 'pm2');
    phones['maya2'] = 'pm';
    expect(rewards.verified('maya2', 'pm2'), isFalse);
    // An inviter with no verified number.
    rewards.left('nobody', 'p1');
    expect(rewards.verified('x1', 'p1'), isFalse);
    // An account from before the invite.
    rewards.left(maya, 'p2');
    since['x2'] = old;
    phones['x2'] = 'p2';
    expect(rewards.verified('x2', 'p2'), isFalse);
    // An invite left 46 days before.
    rewards.left(maya, 'p3');
    clock = clock.add(const Duration(days: 46));
    expect(rewards.verified('x3', 'p3'), isFalse);
  });

  test('an inviter is paid for at most ten people in 30 days', () {
    for (var i = 0; i < 12; i++) {
      final who = 'k$i';
      rewards.left(maya, 'q$i');
      since[who] = DateTime.utc(clock.year, clock.month, clock.day);
      phones[who] = 'q$i';
      expect(rewards.verified(who, 'q$i'), isTrue);
    }
    for (var d = 0; d < 7; d++) {
      for (var i = 0; i < 12; i++) {
        rewards.talked('k$i', ana);
      }
      clock = clock.add(const Duration(days: 1));
      rewards.tick();
    }
    expect(given.where((g) => g.$1 == maya).length, 10);
    expect(given.where((g) => g.$1 != maya).length, 12, reason: 'each person invited still gets theirs');
    // B, 30 days on, for the ten A was paid for and not the two past the cap.
    for (var d = 0; d < 3; d++) {
      for (var i = 0; i < 12; i++) {
        for (final t in [bo, cy]) {
          rewards.talked('k$i', t);
        }
      }
    }
    clock = clock.add(const Duration(days: 24));
    rewards.tick();
    expect(given.where((g) => g.$1 == maya).length, 20);
  });

  test('writing to oneself is no day active', () {
    expect(join(), isTrue);
    for (var d = 0; d < 7; d++) {
      rewards.talked(kevin, kevin);
      clock = clock.add(const Duration(days: 1));
      rewards.tick();
    }
    expect(rewards.standing(kevin)!['days'], 0);
    expect(given, isEmpty);
  });

  test('a number verified before invite rewards were on is seen: it brings no reward', () {
    rewards.seen(['pk']);
    expect(join(), isFalse);
  });

  test('found fake: what was paid for them is taken back, from both', () {
    join();
    use(7, [ana]);
    expect(given.length, 2);
    expect(rewards.fake(kevin, 'Not a person'), 500);
    expect(takenBack, unorderedEquals([(maya, 250), (kevin, 250)]));
    clock = clock.add(const Duration(days: 30));
    rewards.tick();
    expect(given.length, 2, reason: 'dropped: no B');
  });

  test('kept across a restart, salted, with no ids of who was written to', () {
    join();
    use(3, [ana, bo]);
    rewards.save();
    final text = File('${dir.path}/invite_rewards.json').readAsStringSync();
    expect(text.contains('"ana"') || text.contains('"bo"') || text.contains('phone|pa'), isFalse);
    rewards = open();
    expect(rewards.standing(kevin)!['days'], 3);
    use(4, [cy]);
    expect(given.length, 2);
  });
}
