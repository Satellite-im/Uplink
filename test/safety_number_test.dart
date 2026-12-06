import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/friends/safety_number.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/ui/safety_number_ui.dart';

import 'support/list_harness.dart';

// Safety numbers for friends by username (docs/COMPROMISE_RECOVERY.md, stage 0; Matt, 2026-12-06: "Start, safety
// numbers first").
void main() {
  // As friends' keys are kept (Buddy.key, Buddies.me): base64.
  String keyOf(NetKeys k) => base64Encode(k.public);

  group('the sixty digits', () {
    test('both sides make the same sixty, in twelve groups of five; another key on either side makes others', () {
      final maya = NetKeys.generate(), sam = NetKeys.generate(), eve = NetKeys.generate();
      final hers = SafetyNumber.of(myId: maya.id, myKey: keyOf(maya), theirId: sam.id, theirKey: keyOf(sam))!;
      final his = SafetyNumber.of(myId: sam.id, myKey: keyOf(sam), theirId: maya.id, theirKey: keyOf(maya))!;
      expect(hers, his);
      expect(hers, matches(RegExp(r'^[0-9]{60}$')));
      expect(SafetyNumber.groups(hers), hasLength(12));
      expect(SafetyNumber.groups(hers).every((g) => g.length == 5), isTrue);
      // Someone in the middle puts Eve's key where Sam's is: Maya's phone shows other digits than Sam's.
      final swapped = SafetyNumber.of(myId: maya.id, myKey: keyOf(maya), theirId: sam.id, theirKey: keyOf(eve))!;
      expect(swapped, isNot(his));
      // And the same key under another id.
      expect(SafetyNumber.of(myId: maya.id, myKey: keyOf(maya), theirId: eve.id, theirKey: keyOf(sam)), isNot(his));
      expect(SafetyNumber.of(myId: maya.id, myKey: keyOf(maya), theirId: sam.id, theirKey: 'not a key'), isNull);
      // The same keys written in hex make the same digits.
      SafetyNumber.forget();
      expect(SafetyNumber.of(myId: maya.id, myKey: NetCrypto.hex(maya.public), theirId: sam.id, theirKey: NetCrypto.hex(sam.public)), hers);
    });

    test('fixed: the same keys give the same digits on every build (a change here would break comparing across versions)', () {
      final key = '02${'11' * 32}';
      SafetyNumber.forget();
      final a = SafetyNumber.half(id: 'a' * 32, key: key);
      expect(a, '717964001434049741277818269396');
      expect(SafetyNumber.half(id: 'a' * 32, key: key), a);
      expect(SafetyNumber.half(id: 'a' * 32, key: base64Encode(NetCrypto.unhex(key))), a, reason: 'base64, as friends\' keys are kept');
      expect(SafetyNumber.half(id: 'b' * 32, key: key), isNot(a));
      expect(SafetyNumber.iterations, 5200);
      expect(String.fromCharCodes(SafetyNumber.versionBytes), 'ghost safety v1');
    });

    test('scanning their code: the same, another safety number, or not one at all', () {
      final digits = '0' * 60;
      expect(SafetyNumber.compare(SafetyNumber.code(digits), digits), SafetyScan.same);
      expect(SafetyNumber.compare(' ${SafetyNumber.code(digits)}\n', digits), SafetyScan.same);
      expect(SafetyNumber.compare(SafetyNumber.code('1' * 60), digits), SafetyScan.other);
      expect(SafetyNumber.compare('ghost-pair:xyz', digits), SafetyScan.notOne);
    });
  });

  group('marked as compared', () {
    test('kept by friend and key: a friend whose key changes is no longer marked', () {
      final app = AppState();
      final sam = NetKeys.generate(), eve = NetKeys.generate();
      expect(SafetyNumber.verified(app, id: sam.id, key: keyOf(sam)), isFalse);
      SafetyNumber.setVerified(app, id: sam.id, key: keyOf(sam), on: true);
      expect(SafetyNumber.verified(app, id: sam.id, key: keyOf(sam)), isTrue);
      expect(SafetyNumber.verified(app, id: sam.id, key: keyOf(eve)), isFalse, reason: 'another key under his id');
      SafetyNumber.setVerified(app, id: sam.id, key: keyOf(sam), on: false);
      expect(SafetyNumber.verified(app, id: sam.id, key: keyOf(sam)), isFalse);
      app.set(SafetyNumber.keptName, 'not json');
      expect(SafetyNumber.verified(app, id: sam.id, key: keyOf(sam)), isFalse);
    });
  });

  group('drawn', () {
    for (final direction in TextDirection.values) {
      testWidgets('three rows of four groups, read left to right even ${direction == TextDirection.rtl ? 'mirrored' : 'unmirrored'}, with the code', (tester) async {
        final digits = List.generate(60, (i) => '${i % 10}').join();
        final sheet = await loadSheet(tester);
        await pumpScreen(tester, sheet, Center(child: FriendSafetyNumber(digits: digits, name: 'Sam')), AppState(), direction: direction);
        final rows = tester.widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('friend-safety-digits')), matching: find.byType(Text))).map((t) => t.data).toList();
        expect(rows, ['01234  56789  01234  56789', '01234  56789  01234  56789', '01234  56789  01234  56789']);
        for (final row in find.descendant(of: find.byKey(const ValueKey('friend-safety-digits')), matching: find.byType(Text)).evaluate()) {
          expect(Directionality.of(row), TextDirection.ltr);
        }
        expect(find.bySemanticsLabel('The safety number, as a QR code'), findsOneWidget);
      });
    }
  });
}
