import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/net/moves.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/ui/thread.dart';

import '../tool/l10n.dart' as l10n;
import 'support/list_harness.dart';

/// A friend who started over with new keys (docs/COMPROMISE_RECOVERY.md, section 5; stage 1, the read side): folded into
/// the same friend under the new id, contested where two new keys are claimed, picked by this person after comparing.
void main() {
  late Moves moves;
  late _Port port;
  late Buddies buddies;
  final me = KeysSigner(NetKeys.generate());
  late KeysSigner maya, mayaNew, thief;

  String b64(KeysSigner k) => base64Encode(k.publicKey);
  Buddy friend(KeysSigner k, {String state = 'yes'}) => Buddy(username: 'maya', id: k.id, key: b64(k), name: 'Maya Chen', bio: 'hi', state: state, at: 5);

  Future<void> start(List<Buddy> list) async {
    port = _Port(me, jsonEncode([for (final b in list) b.toJson()]));
    buddies = Buddies(port);
    await buddies.start();
  }

  setUp(() {
    maya = KeysSigner(NetKeys.generate());
    mayaNew = KeysSigner(NetKeys.generate());
    thief = KeysSigner(NetKeys.generate());
    Moves.instance = moves = Moves();
  });
  tearDown(() {
    buddies.dispose();
    Moves.instance = Moves();
  });

  group('folded', () {
    test('the same friend under the new id and key: username, name and what they said kept, the old id in was, kept on the phone', () async {
      await start([friend(maya)]);
      expect(moves.take(await MoveStatement.make(maya, mayaNew)), MoveTake.first);
      await buddies.foldMoves();
      final b = buddies.byId(mayaNew.id)!;
      expect(b.key, b64(mayaNew));
      expect((b.username, b.name, b.bio, b.state), ('maya', 'Maya Chen', 'hi', 'yes'));
      expect(b.was, [maya.id]);
      expect(buddies.byId(maya.id), isNull);
      expect(buddies.friends.map((f) => f.id), [mayaNew.id]);
      final kept = [for (final j in jsonDecode(port.list) as List) Buddy.fromJson(j)!];
      expect(kept.single.id, mayaNew.id);
      expect(kept.single.was, [maya.id]);
      // Heard again: nothing changes.
      expect(moves.take(await MoveStatement.make(maya, mayaNew)), MoveTake.repeat);
      expect(await buddies.foldMoves(), 0);
    });

    test('a move comes in an envelope of kind moved, in the clear; one for a stranger is dropped', () async {
      await start([friend(maya)]);
      port.hello(mayaNew.id, Envelope(kind: Buddies.movedKind, body: {'m': (await MoveStatement.make(maya, mayaNew)).toJson()}));
      final stranger = KeysSigner(NetKeys.generate());
      port.hello(stranger.id, Envelope(kind: Buddies.movedKind, body: {'m': (await MoveStatement.make(stranger, thief)).toJson()}));
      await _settle();
      expect(buddies.byId(mayaNew.id)?.was, [maya.id]);
      expect(moves.retired(stranger.id), isFalse);
      // A friend request from the old id now is dropped: it is no one.
      port.hello(maya.id, Envelope(kind: 'buddy', body: {'buddy': 'ask', 'k': b64(maya), 'u': 'maya'}));
      await _settle();
      expect(buddies.byId(maya.id), isNull);
    });

    test('a blocked person who starts over stays blocked under the new id', () async {
      await start([friend(maya, state: 'blocked')]);
      moves.take(await MoveStatement.make(maya, mayaNew));
      await buddies.foldMoves();
      expect(buddies.isBlocked(mayaNew.id), isTrue);
    });
  });

  group('contested', () {
    test('a second new id claimed for the old one: sent nothing, then the one picked after comparing is the friend and the other is blocked', () async {
      await start([friend(maya)]);
      moves.take(await MoveStatement.make(maya, mayaNew));
      await buddies.foldMoves();
      moves.take(await MoveStatement.make(maya, thief));
      await buddies.foldMoves();
      final b = buddies.byId(mayaNew.id)!;
      expect(b.state, Buddies.contestedState);
      expect(buddies.friends, isEmpty, reason: 'nothing is sealed to either while it is contested');
      expect(buddies.contested.single.username, 'maya');
      expect(buddies.claimsFor(b).map((c) => c.id), [mayaNew.id, thief.id]);
      // Compared in person: the second keys are really Maya's (the first was the copier racing her).
      await buddies.chooseMove(b, thief.id);
      final now = buddies.byId(thief.id)!;
      expect((now.state, now.name, now.key), ('yes', 'Maya Chen', b64(thief)));
      expect(now.was, contains(maya.id));
      expect(buddies.isBlocked(mayaNew.id), isTrue);
      expect(buddies.friends.map((f) => f.id), [thief.id]);
    });

    test('picking the first heard keeps the record and makes it a friend again', () async {
      // Both heard before the list was read (this device was away while the race ran).
      moves.take(await MoveStatement.make(maya, mayaNew));
      moves.take(await MoveStatement.make(maya, thief));
      await start([friend(maya)]);
      await buddies.foldMoves();
      final b = buddies.contested.single;
      expect(b.id, maya.id, reason: 'heard together: still under the old id, sent nothing');
      await buddies.chooseMove(b, mayaNew.id);
      expect(buddies.byId(mayaNew.id)!.state, 'yes');
      expect(buddies.isBlocked(thief.id), isTrue);
    });
  });

  group('telling friends (the write side)', () {
    test('each friend is sent the move in the clear, once; someone blocked or only asked is not', () async {
      final sam = KeysSigner(NetKeys.generate()), stranger = KeysSigner(NetKeys.generate());
      await start([
        friend(maya),
        Buddy(username: 'sam', id: sam.id, key: b64(sam), name: 'Sam', bio: '', state: 'yes', at: 5),
        Buddy(username: 'x', id: stranger.id, key: b64(stranger), name: 'X', bio: '', state: 'blocked', at: 5),
      ]);
      final mv = await MoveStatement.make(me, KeysSigner(NetKeys.generate()));
      final done = <String>{};
      expect(await buddies.tellMoved(mv, done), (told: 2, of: 2));
      expect(port.sent.map((s) => s.to), unorderedEquals([maya.id, sam.id]));
      expect(port.sent.every((s) => s.envelope.kind == Buddies.movedKind && !s.sealed), isTrue);
      expect(MoveStatement.check(port.sent.first.envelope.body['m'])?.n, mv.n);
      expect(await buddies.tellMoved(mv, done), (told: 2, of: 2));
      expect(port.sent.length, 2, reason: 'nobody told twice');
    });
  });

  group('the line in the conversation', () {
    const person = Person(address: '@maya', name: 'Maya Chen');
    setUp(_phone);
    tearDown(() {
      Buddies.instance = null;
      Words.instance.setForTest('en', const {});
    });

    Future<void> moved(WidgetTester tester, {bool contest = false}) async {
      await tester.runAsync(() async {
        await start([friend(maya)]);
        Buddies.instance = buddies;
        moves.take(await MoveStatement.make(maya, mayaNew));
        if (contest) moves.take(await MoveStatement.make(maya, thief));
        await buddies.foldMoves();
      });
    }

    testWidgets('says the friend started over where it falls, and opens the safety number with the new keys', (tester) async {
      await moved(tester);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [person]), AppState());
      await settle(tester);
      final line = find.textContaining('Maya Chen started over with new keys');
      expect(line, findsOneWidget);
      await tester.tap(line);
      await settle(tester);
      expect(find.text('Safety number with Maya Chen'), findsOneWidget);
    });

    testWidgets('contested: the line says so, and opens each new key\'s safety number to compare', (tester) async {
      await moved(tester, contest: true);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [person]), AppState());
      await settle(tester);
      final line = find.textContaining('old keys were moved twice, to two different new keys');
      expect(line, findsOneWidget);
      await tester.tap(line);
      await settle(tester);
      expect(find.text('Compare new keys 1'), findsOneWidget);
      expect(find.text('Compare new keys 2'), findsOneWidget);
      await tester.tap(find.text('Compare new keys 2'));
      await settle(tester);
      expect(find.text('They match: these are Maya Chen\'s'), findsOneWidget);
    });

    for (final lang in ['ar', 'fa', 'he', 'ur']) {
      testWidgets('$lang: drawn right to left, translated, nothing cut off', (tester) async {
        await moved(tester);
        final en = l10n.readArb(File('assets/l10n/app_en.arb')), there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
        Words.instance.setForTest(lang, {for (final e in there.entries) if (en[e.key] != null) en[e.key]!: e.value});
        final sheet = await loadSheet(tester);
        await pumpScreen(tester, sheet, const Directionality(textDirection: TextDirection.rtl, child: ThreadScreen(thread: 9, people: [person])), AppState());
        await settle(tester);
        final words = '{name} started over with new keys. Messages now go to the new ones. Compare the safety number to be sure it\'s {name}.'.tf({'name': 'Maya Chen'});
        expect(words, isNot(contains('started over')));
        final line = find.textContaining(words);
        expect(line, findsOneWidget);
        final row = find.ancestor(of: line, matching: find.byType(Row)).first;
        final icon = find.descendant(of: row, matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AppIcon'));
        expect(tester.getCenter(icon.first).dx, greaterThan(tester.getRect(line).right - 1));
        expect(tester.takeException(), isNull);
      });
    }
  });
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void _phone() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
    switch (call.method) {
      case 'status':
        return const {'isDefault': true, 'contacts': true, 'notifications': true, 'phone': true};
      case 'messages':
        return const <Object>[];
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

/// One install's routes and phone: what is kept, and what comes in, sealed or in the clear.
class _Port implements BuddiesPort {
  _Port(this.signer, this.list);
  final KeysSigner signer;
  String list;
  final _in = StreamController<({String from, Envelope envelope})>.broadcast();
  final _hellos = StreamController<({String from, Envelope envelope})>.broadcast();

  void hello(String from, Envelope e) => _hellos.add((from: from, envelope: e));

  @override
  Future<({String id, String key})> me() async => (id: signer.id, key: base64Encode(signer.publicKey));
  @override
  String? get username => 'matt';
  @override
  String get displayName => 'Matt';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => null;
  @override
  Future<void> keep(String json) async => list = json;
  @override
  Future<String> kept() async => list;
  /// What was sent, to whom, sealed or not.
  final sent = <({String to, Envelope envelope, bool sealed})>[];
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async {
    sent.add((to: id, envelope: envelope, sealed: sealed));
    return true;
  }
  @override
  Stream<({String from, Envelope envelope})> get received => _in.stream;
  @override
  Stream<({String from, Envelope envelope})> get greetings => _hellos.stream;
}
