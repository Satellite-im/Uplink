import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/standalone/welcome.dart';

import 'support/list_harness.dart';

/// A friend's invite code at sign-up (lib/standalone/welcome.dart; Matt, 2026-12-09: "on the signup flow there is
/// nowhere to enter a referral code").
void main() {
  test('nothing typed, nothing sent', () async {
    var asked = 0;
    expect(await sendSignupReferral('  ', (_) async {
      asked++;
      return {};
    }), isNull);
    expect(asked, 0);
  });

  test('a code taken is said so; one refused says why and where to enter it later', () async {
    final sent = <String>[];
    final ok = await sendSignupReferral(' K7PQ2MXR ', (code) async {
      sent.add(code);
      return {'claimed': true};
    });
    expect(sent, ['K7PQ2MXR']);
    expect(ok!.ok, isTrue);

    final no = await sendSignupReferral('NOPE', (_) async => {'claimed': false, 'err': 'code'});
    expect(no!.ok, isFalse);
    expect(no.words, contains('No one has that code'));
    expect(no.words, contains('Invite friends page'));

    final down = await sendSignupReferral('K7PQ2MXR', (_) async => throw StateError('no relay'));
    expect(down!.ok, isFalse);
    expect(down.words, contains('couldn\'t be sent just now'));
  });

  for (final direction in TextDirection.values) {
    testWidgets('the welcome has the field under the username (${direction.name})', (tester) async {
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, StandaloneWelcome(onDone: () {}), AppState(), direction: direction);
      final username = find.byKey(const ValueKey('welcome-username'));
      final code = find.byKey(const ValueKey('welcome-referral'));
      expect(code, findsOneWidget);
      expect(tester.getTopLeft(code).dy, greaterThan(tester.getTopLeft(username).dy));
      // The two fields share one column, mirrored or not.
      expect(tester.getRect(code).left, moreOrLessEquals(tester.getRect(username).left, epsilon: 1));
      expect(find.text('Optional. If a friend invited you, their code thanks them with Stardust.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
