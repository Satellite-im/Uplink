import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/friend_devices.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/me/me.dart' show MeStore;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart';
import 'package:ghost_messaging/sms.dart' show E2eState, Person;
import 'package:ghost_messaging/ui/thread.dart';

import '../tool/l10n.dart' as l10n;
import 'support/fake_friends.dart';
import 'support/list_harness.dart';

/// A friend's account using a device not seen before: a quiet line in their conversation (lib/friends/friend_devices.dart;
/// Matt, 2026-12-06, of "Keys heal after a device is broken into": "Yes, A2 next").
void main() {
  final ann = 'a' * 32, phone = '1' * 32, laptop = '2' * 32, thief = '3' * 32, other = '4' * 32;
  const hour = Duration(hours: 1), day = Duration(days: 1);
  final start = DateTime.utc(2026, 12, 6, 9);

  group('when it is said', () {
    test('nothing in the first day an account is heard from; after it, a device not seen before is said once', () {
      var now = start;
      final d = FriendDevices(_Store(), now: () => now);
      expect(d.heard(ann, phone), isNull, reason: 'first heard from');
      now = start.add(const Duration(hours: 20));
      expect(d.heard(ann, laptop), isNull, reason: 'still its first day: a friend just added, or just updated, shows all their devices then');
      now = start.add(day + hour);
      expect(d.heard(ann, phone), isNull, reason: 'a device seen before');
      expect(d.heard(ann, laptop), isNull);
      final said = d.heard(ann, thief);
      expect(said, isNotNull);
      expect(said!.count, 1);
      expect(d.notesFor(ann).single.at, now.millisecondsSinceEpoch);
      expect(d.heard(ann, thief), isNull, reason: 'once');
      expect(d.notesFor(ann), hasLength(1));
      expect(d.notesFor(other), isEmpty);
    });

    test('new devices within a day are folded into one line; one later is a line of its own', () {
      var now = start;
      final d = FriendDevices(_Store(), now: () => now);
      d.heard(ann, phone);
      now = start.add(const Duration(days: 2));
      d.heard(ann, laptop);
      now = now.add(const Duration(hours: 5));
      final folded = d.heard(ann, thief);
      expect(folded!.count, 2);
      expect(d.notesFor(ann), hasLength(1));
      expect(d.notesFor(ann).single.count, 2);
      now = now.add(const Duration(days: 3));
      d.heard(ann, other);
      expect([for (final n in d.notesFor(ann)) n.count], [2, 1]);
    });

    test('a device that may be a build from before updated is held, and said only if a device still sends the old way after it', () {
      var now = start;
      final d = FriendDevices(_Store(), now: () => now);
      d.heard(ann, phone);
      now = start.add(const Duration(days: 3));
      expect(d.heard(ann, laptop, unnamedOld: true), isNull, reason: 'it may be the old build, updated');
      now = now.add(hour);
      final said = d.sawUnnamedOld(ann);
      expect(said, isNotNull, reason: 'the old build is still there: this one was added beside it');
      expect(d.notesFor(ann).single.at, start.add(const Duration(days: 3)).millisecondsSinceEpoch, reason: 'said for when it was seen');
      // Held and never contradicted: let go unsaid.
      d.heard(ann, thief, unnamedOld: true);
      now = now.add(FriendDevices.holdFor + hour);
      expect(d.sawUnnamedOld(ann), isNull);
      expect(d.notesFor(ann), hasLength(1));
    });

    test('a device saying it took the place of one seen before is held; said if that one offers a newer prekey after', () {
      var now = start;
      final d = FriendDevices(_Store(), now: () => now);
      d.heard(ann, phone);
      now = start.add(const Duration(days: 4));
      expect(d.heard(ann, laptop, replaces: phone), isNull, reason: 'restored from the phone\'s backup');
      now = now.add(const Duration(days: 2));
      expect(d.notesFor(ann), isEmpty);
      // A copy claiming the same: the phone goes on, so it is said.
      expect(d.heard(ann, thief, replaces: phone), isNull);
      final said = d.heard(ann, phone);
      expect(said, isNotNull);
      expect([for (final n in d.notesFor(ann)) n.count], [1, 1], reason: 'both claimed the phone, which is still in use: each said for when it was seen, two days apart');
      // Naming a device never seen here says nothing for it.
      now = now.add(const Duration(days: 5));
      expect(d.heard(ann, other, replaces: '5' * 32), isNotNull);
    });

    test('what is known and said is kept across a restart, and forgotten at sign-out', () {
      var now = start;
      final store = _Store();
      final d = FriendDevices(store, now: () => now);
      d.heard(ann, phone);
      now = start.add(const Duration(days: 2));
      d.heard(ann, laptop, unnamedOld: true);
      d.heard(ann, thief);
      final again = FriendDevices(store, now: () => now);
      expect(again.devicesOf(ann), {phone, laptop, thief});
      expect(again.notesFor(ann), hasLength(1));
      expect(again.sawUnnamedOld(ann)!.count, 2, reason: 'what was held is kept too, and folds into the line said');
      var told = 0;
      again.addListener(() => told++);
      again.clear();
      expect(told, 1);
      expect(FriendDevices(store, now: () => now).notesFor(ann), isEmpty);
    });

    test('no more than 24 device names are kept for an account, and no more than 10 lines', () {
      var now = start;
      final d = FriendDevices(_Store(), now: () => now);
      d.heard(ann, phone);
      for (var i = 0; i < 40; i++) {
        now = now.add(const Duration(days: 2));
        d.heard(ann, i.toRadixString(16).padLeft(32, 'e'));
      }
      expect(d.devicesOf(ann), hasLength(FriendDevices.mostDevices));
      expect(d.notesFor(ann), hasLength(FriendDevices.mostNotes));
    });
  });

  group('forward secrecy tells it', () {
    late DateTime now;
    late ForwardSecrecy mine, theirs;
    setUp(() async {
      ForwardSecrecy.offThread = false;
      now = DateTime.now();
      mine = ForwardSecrecy(device: '6' * 32, secrets: MemoryFsStore(), plain: MemoryFsStore(), now: () => now);
      theirs = ForwardSecrecy(device: laptop, secrets: MemoryFsStore(), plain: MemoryFsStore(), now: () => now);
      await mine.load();
      await theirs.load();
    });

    test('each newer prekey of another account\'s device, with whether an unnamed old build was there, once each', () {
      final told = <(String, String, bool)>[];
      mine.onDevice = (peer, b, {required unnamedOld}) => told.add((peer, b.device, unnamedOld));
      final unnamed = <String>[];
      mine.onUnnamedOld = unnamed.add;
      mine.sawOld(ann);
      expect(unnamed, [ann]);
      expect(mine.heard(ann, theirs.bundle!.toJson()), isTrue);
      expect(told, [(ann, laptop, true)]);
      expect(mine.heard(ann, theirs.bundle!.toJson()), isFalse);
      expect(told, hasLength(1), reason: 'the same prekey again says nothing');
      // A device named as it said it couldn't yet ('nofs') is not an unnamed one.
      mine.sawOld(other, device: phone);
      expect(unnamed, [ann]);
    });

    test('a device restored from another\'s backup says which for 30 days, in every prekey it offers', () async {
      theirs
        ..replaced = phone
        ..replacedAt = now.millisecondsSinceEpoch;
      final said = FsBundle.fromJson(jsonDecode(jsonEncode(theirs.bundleFor(ann, me: other)!.toJson())));
      expect(said!.replaces, phone);
      expect(theirs.bundle!.replaces, phone);
      now = now.add(ForwardSecrecy.replacedFor);
      expect(theirs.bundleFor(ann, me: other)!.replaces, isNull);
      // A word that names itself, or no device, is left out; the prekey with it is kept.
      final j = theirs.bundle!.toJson()..['r'] = laptop;
      expect(FsBundle.fromJson(j)!.replaces, isNull);
      expect(FsBundle.fromJson({...theirs.bundle!.toJson(), 'r': 'nope'})!.prekey, theirs.bundle!.prekey);
    });
  });

  group('the line in the conversation', () {
    const maya = Person(address: '@maya', name: 'Maya Chen');
    final mayaId = NetCrypto.hex(NetCrypto.randomBytes(16));

    Future<void> friendsWith({String? safety}) async {
      _safety = safety;
      final port = FakePort('@matt')..twin = FakePort('@matt');
      port.book[maya.address] = E2eState(address: maya.address, state: 'on', friend: 'yes', id: mayaId, safety: safety);
      final friends = Friends(port);
      Friends.instance = friends;
      await friends.refresh();
    }

    FriendDevices noted() {
      var now = DateTime.fromMillisecondsSinceEpoch(1000);
      final d = FriendDevices(_Store(), now: () => now);
      d.heard(mayaId, phone);
      now = DateTime.fromMillisecondsSinceEpoch(1000 + const Duration(days: 2).inMilliseconds);
      d.heard(mayaId, thief);
      return FriendDevices.instance = d;
    }

    setUp(() {
      _safety = null;
      _phone(const []);
    });
    tearDown(() {
      FriendDevices.instance = null;
      Friends.instance = null;
      Words.instance.setForTest('en', const {});
    });

    testWidgets('says the new device where it falls, quietly, and opens the safety number where there is one', (tester) async {
      await tester.runAsync(() => friendsWith(safety: '123451234512345123451234512345'));
      noted();
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
      await settle(tester);
      final line = find.textContaining('Maya Chen\'s account has a new device');
      expect(line, findsOneWidget);
      expect(find.textContaining('Press to compare the safety number'), findsOneWidget);
      await tester.tap(line);
      await settle(tester);
      expect(find.text('Safety number with Maya Chen'), findsOneWidget);
    });

    testWidgets('two devices in a day are one line, and with no safety number it is only words', (tester) async {
      await tester.runAsync(() => friendsWith());
      final d = noted();
      d.heard(mayaId, other);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
      await settle(tester);
      expect(find.text('Maya Chen\'s account has 2 new devices'), findsOneWidget);
      expect(find.textContaining('safety number'), findsNothing);
    });

    testWidgets('not in a conversation with someone who isn\'t a friend', (tester) async {
      await tester.runAsync(() async {
        final friends = Friends(FakePort('@matt')..twin = FakePort('@matt'));
        Friends.instance = friends;
        await friends.refresh();
      });
      noted();
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
      await settle(tester);
      expect(find.textContaining('new device'), findsNothing);
    });

    for (final lang in ['ar', 'fa', 'he', 'ur']) {
      testWidgets('$lang: drawn right to left, translated, nothing cut off', (tester) async {
        await tester.runAsync(() => friendsWith(safety: '123451234512345123451234512345'));
        noted();
        final en = l10n.readArb(File('assets/l10n/app_en.arb')), there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
        Words.instance.setForTest(lang, {for (final e in there.entries) if (en[e.key] != null) en[e.key]!: e.value});
        final sheet = await loadSheet(tester);
        await pumpScreen(tester, sheet, const Directionality(textDirection: TextDirection.rtl, child: ThreadScreen(thread: 9, people: [maya])), AppState());
        await settle(tester);
        final words = '{name}\'s account has a new device'.tf({'name': 'Maya Chen'});
        expect(words, isNot(contains('account has')));
        final line = find.textContaining(words);
        expect(line, findsOneWidget);
        expect(find.textContaining('Press to compare the safety number'.t), findsOneWidget);
        // Its icon sits on the right of its words, where a line starts in these languages.
        final row = find.ancestor(of: line, matching: find.byType(Row)).first;
        final icon = find.descendant(of: row, matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AppIcon'));
        expect(tester.getCenter(icon.first).dx, greaterThan(tester.getRect(line).right - 1));
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// The safety number the phone says it has with the person; none where null.
String? _safety;

void _phone(List<Map<String, Object?>> messages) {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
    final a = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'status':
        return const {'isDefault': true, 'contacts': true, 'notifications': true, 'phone': true};
      case 'messages':
        return messages;
      case 'e2e':
        return {'address': a['address'], 'state': 'on', 'verified': false, 'changed': false, 'friend': 'yes', 'safety': ?_safety};
      case 'prefs':
        return <String, String>{};
      case 'ghostPeers':
      case 'netSmsAvailable':
        return false;
      default:
        return null;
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
