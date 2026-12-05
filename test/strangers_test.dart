import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/account/strangers.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/me/me.dart' show MeStore;
import 'package:ghost_messaging/ui/account_screens.dart' show DevicesScreen;

import '../tool/l10n.dart' as l10n;
import 'support/list_harness.dart';

/// A device using the account that isn't on its list (lib/account/strangers.dart; Matt, 2026-12-05, of "Keys heal
/// after a device is broken into": "Start with A1").
void main() {
  final here = 'a' * 32, phone = 'b' * 32, thief = 'c' * 32, computer = 'd' * 32;
  const hour = Duration(hours: 1), day = Duration(days: 1);
  final start = DateTime.utc(2026, 12, 5, 9);

  AccountDevice listed(String hub, {bool isHere = false}) =>
      AccountDevice(id: hub.substring(0, 1) * 32, name: 'Device', platform: 'android', since: '2026-12-01', seen: '2026-12-05', here: isHere, hub: hub);

  test('a device on the list is never warned of, however long it is heard from', () {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    final list = [listed(here, isHere: true), listed(phone)];
    for (var d = 0; d < 5; d++) {
      expect(s.judge({phone: now.millisecondsSinceEpoch}, list, here: here), isEmpty);
      now = now.add(day);
    }
    expect(s.warned, isEmpty);
    expect(s.wantsList({phone: 1}, here: here, listedHubs: {phone}), isFalse);
  });

  test('one not on the list that goes on making prekeys is warned of once, after six hours and a newer prekey', () {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    final list = [listed(here, isHere: true)];
    final made = start.subtract(hour).millisecondsSinceEpoch;
    expect(s.judge({thief: made}, list, here: here), isEmpty, reason: 'first heard from');
    // The same prekey again, a day on: no newer one, nothing said (a reinstalled device's old name says no more).
    now = start.add(day);
    expect(s.judge({thief: made}, list, here: here), isEmpty);
    // A newer prekey, but within six hours of first hearing it: a device signing in lists itself well before.
    now = start;
    final s2 = StrangerDevices(_Store(), now: () => now);
    s2.judge({thief: made}, list, here: here);
    now = start.add(const Duration(hours: 5));
    expect(s2.judge({thief: made + day.inMilliseconds}, list, here: here), isEmpty, reason: 'not yet six hours');
    now = start.add(const Duration(hours: 7));
    final warned = s2.judge({thief: made + day.inMilliseconds}, list, here: here);
    expect([for (final w in warned) w.hub], [thief]);
    expect(s2.warned.single.first, start.millisecondsSinceEpoch);
    // Said once: the next look says nothing new, and no longer asks the list about it.
    now = now.add(hour);
    expect(s2.judge({thief: made + day.inMilliseconds}, list, here: here), isEmpty);
    expect(s2.wantsList({thief: 1}, here: here, listedHubs: const {}), isFalse);
  });

  test('a device that has just signed in, and lists itself, is never warned of', () {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    final made = start.millisecondsSinceEpoch;
    // Heard from in its first copies before the list asked here shows it.
    expect(s.judge({phone: made}, [listed(here, isHere: true)], here: here), isEmpty);
    now = start.add(day);
    expect(s.judge({phone: made + day.inMilliseconds}, [listed(here, isHere: true), listed(phone)], here: here), isEmpty);
    expect(s.warned, isEmpty);
    now = start.add(const Duration(days: 3));
    expect(s.judge({phone: made + 3 * day.inMilliseconds}, [listed(here, isHere: true), listed(phone)], here: here), isEmpty);
  });

  test('a name not heard from for 30 days is let go, its warning with it', () {
    var now = start;
    final store = _Store();
    final s = StrangerDevices(store, now: () => now);
    final list = [listed(here, isHere: true)];
    s.judge({thief: 1}, list, here: here);
    now = start.add(const Duration(hours: 7));
    expect(s.judge({thief: 2}, list, here: here), hasLength(1));
    now = start.add(const Duration(days: 31));
    expect(s.judge(const {}, list, here: here), isEmpty);
    expect(s.warned, isEmpty);
    expect(store.choice(StrangerDevices.keptName, ''), '');
  });

  test('as many devices as are listed without a hub name may be those heard from, and nothing is said of them', () {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    final old = AccountDevice(id: 'e' * 32, name: 'Old build', platform: 'android', since: '2026-11-01', seen: '2026-12-05');
    final list = [listed(here, isHere: true), old];
    s.judge({thief: 1}, list, here: here);
    now = start.add(const Duration(hours: 7));
    expect(s.judge({thief: 2}, list, here: here), isEmpty, reason: 'one listed without a hub name covers one');
    // Two heard from, one listed without a name: both said.
    now = start;
    final s2 = StrangerDevices(_Store(), now: () => now);
    s2.judge({thief: 1, phone: 1}, list, here: here);
    now = start.add(const Duration(hours: 7));
    expect(s2.judge({thief: 2, phone: 2}, list, here: here), hasLength(2));
  });

  test('the computer linked to this phone is never warned of, and saying so takes a warning back', () {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    final list = [listed(here, isHere: true)];
    s.judge({computer: 1, thief: 1}, list, here: here);
    now = start.add(const Duration(hours: 7));
    expect([for (final w in s.judge({computer: 2, thief: 2}, list, here: here)) w.hub]..sort(), [thief, computer]..sort());
    s.linked(computer);
    expect([for (final w in s.warned) w.hub], [thief]);
    expect(s.linkedNames, {computer});
    now = now.add(day);
    expect(s.judge({computer: 3, thief: 3}, list, here: here), isEmpty);
    expect(s.wantsList({computer: 3}, here: here, listedHubs: const {}), isFalse);
    s.linked('not a name');
    expect(s.linkedNames, {computer});
  });

  test('"It\'s mine" puts a device away for good, and what was noticed is kept across a restart', () {
    var now = start;
    final store = _Store();
    final s = StrangerDevices(store, now: () => now);
    final list = [listed(here, isHere: true)];
    s.judge({thief: 1}, list, here: here);
    now = start.add(const Duration(hours: 7));
    s.judge({thief: 2}, list, here: here);
    final again = StrangerDevices(store, now: () => now);
    expect([for (final w in again.warned) w.hub], [thief], reason: 'kept');
    var told = 0;
    again.addListener(() => told++);
    again.mine(thief);
    expect(again.warned, isEmpty);
    expect(told, 1);
    now = now.add(const Duration(days: 3));
    expect(again.judge({thief: 9}, list, here: here), isEmpty);
    expect(StrangerDevices(store, now: () => now).warned, isEmpty);
  });

  test('the watch asks the account\'s list only for a device not on the one it has, at most hourly, and warns once', () async {
    var now = start;
    final s = StrangerDevices(_Store(), now: () => now);
    var siblings = <String, int>{phone: 1};
    var asks = 0;
    final warned = <String>[];
    final w = StrangerWatch(
      devices: s,
      siblings: () => siblings,
      here: () => here,
      listed: () async {
        asks++;
        return [listed(here, isHere: true), listed(phone)];
      },
      warn: (x) => warned.add(x.hub),
      now: () => now,
    );
    await w.check();
    expect(asks, 1, reason: 'nothing asked yet');
    now = now.add(const Duration(minutes: 30));
    await w.check();
    expect(asks, 1, reason: 'every device heard from is on it');
    siblings = {phone: 1, thief: 1};
    await w.check();
    expect(asks, 1, reason: 'not an hour since it was asked');
    now = now.add(hour);
    await w.check();
    expect(asks, 2);
    now = now.add(const Duration(hours: 7));
    siblings = {phone: 2, thief: 2};
    await w.check();
    expect(warned, [thief]);
    now = now.add(const Duration(hours: 2));
    await w.check();
    expect(warned, [thief], reason: 'once');
    expect(asks, 3, reason: 'nothing left to ask about once it is warned of');
    // Nothing is asked where the account isn't signed in here, or forward secrecy hasn't loaded.
    final quiet = StrangerWatch(devices: s, siblings: () => null, here: () => here, listed: () async => throw StateError('asked'), warn: (_) {});
    await quiet.check();
  });

  group('Settings › Me › Signed in on these devices', () {
    setUp(() {
      var now = start;
      final s = StrangerDevices(_Store(), now: () => now);
      s.judge({thief: 1}, [listed(here, isHere: true)], here: here);
      now = start.add(const Duration(hours: 7));
      s.judge({thief: 2}, [listed(here, isHere: true)], here: here);
      StrangerWatch.instance = StrangerWatch(devices: s, siblings: () => null, here: () => here, listed: () async => const [], warn: (_) {});
    });
    tearDown(() {
      StrangerWatch.instance = null;
      Words.instance.setForTest('en', const {});
    });

    testWidgets('shows a device not on the list first, and "It\'s mine" puts it away', (tester) async {
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, DevicesScreen(devices: [listed(here, isHere: true)]), AppState());
      final section = find.byKey(const ValueKey('devices-strangers'));
      expect(section, findsOneWidget);
      expect(find.text('A device not on your list'), findsOneWidget);
      expect(find.textContaining('Heard from since'), findsOneWidget);
      // Above the devices on the list.
      expect(tester.getRect(section).bottom, lessThanOrEqualTo(tester.getTopLeft(find.text('Device')).dy));
      await tester.tap(find.text('A device not on your list'));
      await settle(tester);
      await tester.tap(find.text('It\'s mine'));
      await settle(tester);
      expect(find.byKey(const ValueKey('devices-strangers')), findsNothing);
      expect(StrangerWatch.instance!.devices.warned, isEmpty);
    });

    for (final lang in ['ar', 'fa', 'he', 'ur']) {
      testWidgets('$lang: drawn right to left, the warning at the start of its row, nothing cut off', (tester) async {
        final sheet = await loadSheet(tester);
        final en = l10n.readArb(File('assets/l10n/app_en.arb')), there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
        Words.instance.setForTest(lang, {for (final e in there.entries) if (en[e.key] != null) en[e.key]!: e.value});
        await pumpScreen(tester, sheet, Directionality(textDirection: TextDirection.rtl, child: DevicesScreen(devices: [listed(here, isHere: true)])), AppState());
        final row = find.text('A device not on your list'.t);
        expect(row, findsOneWidget);
        expect('A device not on your list'.t, isNot('A device not on your list'));
        // The warning's icon sits on the right of its words, where a row starts in these languages.
        final label = tester.getRect(row);
        final icons = find.descendant(of: find.ancestor(of: row, matching: find.byType(Row)).first, matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AppIcon'));
        expect(icons, findsWidgets);
        expect(tester.getCenter(icons.first).dx, greaterThan(label.right - 1));
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _Store implements MeStore {
  final Map<String, String> _m = {};
  @override
  String choice(String key, String fallback) => _m[key] ?? fallback;
  @override
  bool flag(String key, {bool fallback = true}) => fallback;
  @override
  void set(String key, String value) => _m[key] = value;
  @override
  void setFlag(String key, bool on) {}
}
