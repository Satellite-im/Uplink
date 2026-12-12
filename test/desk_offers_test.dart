import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/ui/link_offer.dart';

import 'support/space_call_harness.dart';

/// What a computer offers once as it is set up (lib/desktop/ui/link_offer.dart): signing in to the phone's Uplink
/// account (Matt, 2026-11-18: "there doesn't seem to be a way to login on desktop"), and texts from an Android phone,
/// each optional, "Not now" as plain as the offer and each button doing only its own thing; and the moment before the
/// app opens again once a phone is linked.
void main() {
  Future<void> show(WidgetTester tester, Widget page) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, page, 'desk-offer', size: SpaceHarness.computer, dir: '../build/test-shots');
  }

  testWidgets('the phone\'s account is offered by its username where the phone said it', (tester) async {
    final done = <String>[];
    await show(tester, AccountOffer(phoneUsername: 'matt', onSignIn: () => done.add('sign in'), onSkip: () => done.add('skip')));
    expect(find.text('Sign in to your Uplink account'), findsOneWidget);
    expect(find.textContaining('Your phone is signed in as @matt.'), findsOneWidget);
    expect(find.text('Sign in as @matt'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-offer-sign-in')));
    await tester.tap(find.byKey(const ValueKey('account-offer-skip')));
    expect(done, ['sign in', 'skip']);
  });

  testWidgets('with no username from the phone, any account, and where to find it again', (tester) async {
    await show(tester, AccountOffer(phoneUsername: '', onSignIn: () {}, onSkip: () {}));
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('You can do it any time in Settings › Me.'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets('texts from a phone are optional: linking and Not now each do only their own', (tester) async {
    final done = <String>[];
    await show(tester, LinkOffer(onLink: () => done.add('link'), onSkip: () => done.add('skip')));
    expect(find.text('Texts from your phone? (optional)'), findsOneWidget);
    expect(find.textContaining('works without a phone'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('link-offer-skip')));
    expect(done, ['skip']);
    await tester.tap(find.byKey(const ValueKey('link-offer-link')));
    expect(done, ['skip', 'link']);
  });

  testWidgets('linked: which phone, and that the app opens again with its texts', (tester) async {
    await show(tester, const LinkRestarting(phone: 'Pixel 9'));
    expect(find.text('Linked with Pixel 9'), findsOneWidget);
    expect(find.text('Opening Uplink again with your texts…'), findsOneWidget);
  });
}
