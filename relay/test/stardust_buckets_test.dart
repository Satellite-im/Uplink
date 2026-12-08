import 'dart:io';

import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/stardust_buckets.dart';
import 'package:test/test.dart';

/// Which Stardust may leave an account (stardust_buckets.dart), through handles.dart as the relay runs it: gifts are
/// bound, earnings held until final, only free Stardust is withdrawn, and the shop spends bound, then free, then held.
void main() {
  late Directory dir;
  late DateTime clock;
  late Handles handles;
  late StardustBuckets buckets;
  final maya = 'a' * 32, kevin = 'b' * 32;
  var made = 0;
  String fresh() => (++made).toRadixString(16).padLeft(32, '0');

  Future<void> open({int welcome = 1000}) async {
    handles = Handles(dataDir: dir, now: () => clock, welcome: welcome)..load();
    buckets = StardustBuckets(dataDir: dir, now: () => clock)..load();
    handles.buckets = buckets;
    buckets.seed(handles.balances);
  }

  Future<void> named(String id, String name) async {
    handles.came(id, (_) {}, key: List.filled(33, id.codeUnitAt(0)));
    await handles.said(id, {'dir': 'claim', 'name': name});
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stardust_buckets_test');
    clock = DateTime.utc(2026, 12, 8, 12);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('the welcome gift is bound: it spends and sends, and is never free', () async {
    await open();
    await named(maya, 'maya');
    await named(kevin, 'kevin');
    expect(handles.soulsOf(maya), 1000);
    expect(buckets.boundOf(maya), 1000);
    expect(buckets.freeOf(maya, 1000), 0);
    expect(handles.takeFree(maya, 1, 'To the chain', 'chain'), isFalse);

    final sent = handles.sendSouls(maya, kevin, 100, fresh());
    expect(sent.error, isNull);
    expect(buckets.boundOf(maya), 900);
    // It arrives as it left: bound.
    expect(buckets.boundOf(kevin), 1100);
    expect(buckets.freeOf(kevin, handles.soulsOf(kevin)), 0);
  });

  test('earned Stardust is held until its date, can\'t be sent meanwhile, and is free after', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    await named(kevin, 'kevin');
    handles.earn(maya, 200, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.soulsOf(maya), 200);
    expect(buckets.heldOf(maya), 200);
    expect(handles.sendSouls(maya, kevin, 50, fresh()).error, 'held');
    expect(buckets.freeOf(maya, 200), 0);

    clock = clock.add(const Duration(days: 30, minutes: 1));
    expect(buckets.heldOf(maya), 0);
    expect(buckets.freeOf(maya, 200), 200);
    expect(handles.sendSouls(maya, kevin, 50, fresh()).error, isNull);
    expect(buckets.boundOf(kevin), 0, reason: 'free Stardust arrives free');
    expect(handles.takeFree(maya, 150, 'To the chain', 'chain'), isTrue);
    expect(handles.soulsOf(maya), 0);
  });

  test('the shop spends bound first, then free, then held', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.giveBounty(maya, 500, 'A bug found');
    handles.creditFree(maya, 500, 'From the chain', 'chain');
    handles.earn(maya, 600, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.soulsOf(maya), 1600);

    expect(handles.buy(maya, 'np:brackets').error, isNull);
    expect((buckets.boundOf(maya), buckets.freeOf(maya, handles.soulsOf(maya)), buckets.heldOf(maya)), (0, 500, 600));
    expect(handles.buy(maya, 'np:squiggle').error, isNull);
    expect((buckets.boundOf(maya), buckets.freeOf(maya, handles.soulsOf(maya)), buckets.heldOf(maya)), (0, 0, 600));
    expect(handles.buy(maya, 'ne:aurora').error, isNull);
    expect(buckets.heldOf(maya), 100);
    expect(handles.soulsOf(maya), 100);
  });

  test('VPN data bought with Stardust spends as the shop does: bound first', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.giveBounty(maya, 300, 'A bug found');
    handles.creditFree(maya, 500, 'From the chain', 'chain');
    expect(handles.spendSouls(maya, 400, 'VPN: 4 GB'), 400);
    expect((buckets.boundOf(maya), buckets.freeOf(maya, handles.soulsOf(maya))), (0, 400));
    expect(handles.takeFree(maya, 400, 'To the chain', 'chain'), isTrue, reason: 'what was free stays free');
  });

  test('taking back what was held: what is left is taken, what was spent is owed, and earnings pay it', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.earn(maya, 600, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.buy(maya, 'ne:aurora').error, isNull);
    expect(handles.soulsOf(maya), 100);

    expect(handles.clawback(maya, 'relay:r1', 'The relay was not real'), 100);
    expect(handles.soulsOf(maya), 0);
    expect(buckets.debtOf(maya), 500);

    handles.creditFree(maya, 300, 'From the chain', 'chain');
    expect((handles.soulsOf(maya), buckets.debtOf(maya)), (0, 200));
    handles.creditFree(maya, 400, 'From the chain', 'chain');
    expect((handles.soulsOf(maya), buckets.debtOf(maya)), (200, 0));
    expect(buckets.freeOf(maya, 200), 200);
  });

  test('taking back never takes what is bound: bound sent in doesn\'t stand in for what was spent', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.earn(maya, 200, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.spendSouls(maya, 200, 'VPN: 2 GB'), 0);
    handles.giveBounty(maya, 1000, 'A bug found');
    expect(handles.clawback(maya, 'relay:r1', 'Fake'), 0);
    expect((handles.soulsOf(maya), buckets.boundOf(maya), buckets.debtOf(maya)), (1000, 1000, 200));
  });

  test('earnings that paid a debt are owed again when they are taken back', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.earn(maya, 600, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.buy(maya, 'ne:aurora').error, isNull);
    expect(handles.clawback(maya, 'relay:r1', 'Fake'), 100);
    expect(buckets.debtOf(maya), 500);
    // A second fake relay's day pays the debt...
    handles.earn(maya, 500, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r2:2026-12-08');
    expect((handles.soulsOf(maya), buckets.debtOf(maya)), (0, 0));
    // ...and taken back, the debt is owed again.
    handles.clawback(maya, 'relay:r2', 'Fake');
    expect(buckets.debtOf(maya), 500);
  });

  test('a gift taken back after it was sent on is owed', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    await named(kevin, 'kevin');
    handles.giveBound(maya, 100, 'Welcome: you were invited');
    expect(handles.sendSouls(maya, kevin, 100, fresh()).error, isNull);
    expect(handles.takeBack(maya, 100, 'Not a person'), 0);
    expect(buckets.debtOf(maya), 100);
  });

  test('every change to someone\'s Stardust is written at once, with the buckets on', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.giveBounty(maya, 500, 'A bug found');
    expect(handles.buy(maya, 'np:brackets').error, isNull);
    // Read back now, as after a crash: the total and the bound agree.
    final again = Handles(dataDir: dir, now: () => clock)..load();
    expect(again.soulsOf(maya), handles.soulsOf(maya));
  });

  test('a stardust.json that can\'t be read binds everything again', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.creditFree(maya, 800, 'From the chain', 'chain');
    handles.giveBounty(maya, 200, 'A bug found');
    handles.save();
    File('${dir.path}/stardust.json').writeAsStringSync('{"seeded":true,"bound":{"${'a' * 32}":"x"}}');
    await open(welcome: 0);
    expect(buckets.freeOf(maya, handles.soulsOf(maya)), 0);
    expect(buckets.boundOf(maya), 1000);
  });

  test('a debt blocks sending what would pay it', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    await named(kevin, 'kevin');
    handles.earn(maya, 600, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    expect(handles.buy(maya, 'ne:aurora').error, isNull);
    expect(handles.clawback(maya, 'relay:r1', 'Fake'), 100);
    expect(buckets.debtOf(maya), 500);
    handles.giveBounty(maya, 700, 'A bug found');
    // 700 bound, 500 owed: 200 may be sent.
    expect(buckets.sendableOf(maya, handles.soulsOf(maya)), 200);
    expect(handles.sendSouls(maya, kevin, 100, fresh()).error, isNull);
    expect(handles.sendSouls(maya, kevin, 100, fresh()).error, isNull);
    expect(handles.sendSouls(maya, kevin, 1, fresh()).error, 'held');
  });

  test('turned on over balances that exist, they are all bound; release frees some by hand', () async {
    handles = Handles(dataDir: dir, now: () => clock, welcome: 1000)..load();
    await named(maya, 'maya');
    handles.save();
    await open();
    expect(buckets.boundOf(maya), 1000);
    expect(buckets.release(maya, 400), 400);
    expect(buckets.freeOf(maya, handles.soulsOf(maya)), 400);
    // Seeded once: opening again binds nothing more.
    handles.save();
    await open();
    expect(buckets.boundOf(maya), 600);
  });

  test('kept across a restart, and moved with an identity', () async {
    await open(welcome: 0);
    await named(maya, 'maya');
    handles.giveBounty(maya, 300, 'A bug found');
    handles.earn(maya, 200, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1:2026-12-07');
    handles.save();
    await open(welcome: 0);
    expect((buckets.boundOf(maya), buckets.heldOf(maya)), (300, 200));

    handles.moveKept(maya, kevin);
    expect(handles.soulsOf(kevin), 500);
    expect((buckets.boundOf(kevin), buckets.heldOf(kevin), buckets.boundOf(maya)), (300, 200, 0));
  });

  test('without buckets, everything is as it was', () async {
    handles = Handles(dataDir: dir, now: () => clock, welcome: 1000)..load();
    await named(maya, 'maya');
    expect(handles.takeFree(maya, 1000, 'To the chain', 'chain'), isTrue);
    expect(handles.soulsOf(maya), 0);
    handles.earn(maya, 50, 'Running a relay', hold: const Duration(days: 30), ref: 'relay:r1');
    expect(handles.soulsOf(maya), 50);
    expect(handles.clawback(maya, 'relay:r1', 'Fake'), 0);
  });
}
