import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/ui/circles/alpha_invite.dart';
import 'package:ghost_messaging/ui/whats_new.dart' show changelogSeenKey;
import 'package:ghost_messaging/voice/voice.dart';

import 'support/space_call_harness.dart';

/// The banner asking someone new into the alpha testers' circle (Matt, 2026-11-29: "add a full width banner that pops
/// up for new users inviting them to join the alpha circle"): who is new, which circle it is, and how it goes. Its
/// picture is written to test/shots/alpha-invite-*.png with --update-goldens.
void main() {
  late Circle alpha;

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    final owner = NetKeys.generate();
    final key = NetCrypto.hex(owner.public);
    alpha = Circle(seed: 'a7' * 32, owner: key, manifest: CircleManifest(owner: key, version: 1, name: 'Alpha Testers', hue: 'indigo', spaces: [CircleSpace(seed: 'b2' * 32, name: 'general', kind: SpaceKind.text)]));
  });
  tearDown(() async {
    Circles.instance.signerOverride = null;
    await Circles.instance.clear();
  });

  test('who is new: an install that has never been told what\'s new, or one the walkthrough marked; nobody twice', () {
    final fresh = AppState();
    expect(alphaInviteIsDue(fresh), isTrue);
    expect(fresh.choice(alphaInviteKey, ''), alphaInviteDue);
    // An install that ran a build before this one is not new, and stays so.
    final old = AppState()..set(changelogSeenKey, '0.12.60');
    expect(alphaInviteIsDue(old), isFalse);
    expect(old.choice(alphaInviteKey, ''), alphaInviteDone);
    alphaInviteForNewInstall(old);
    expect(alphaInviteIsDue(old), isFalse, reason: 'decided once');
    // The walkthrough's mark holds though it then says the notes are seen.
    final walked = AppState();
    alphaInviteForNewInstall(walked);
    walked.set(changelogSeenKey, '0.12.68');
    expect(alphaInviteIsDue(walked), isTrue);
  });

  testWidgets('the banner names the circle the word is, across the whole width; Join joins it, and it is not asked again', (tester) async {
    final h = await SpaceHarness.load(tester);
    final asked = <String>[];
    Future<String?> resolve(String word) async {
      asked.add(word);
      return alpha.link;
    }

    final page = Align(alignment: Alignment.topCenter, child: AlphaInviteBanner(resolve: resolve, named: () => true));
    for (final dark in [true, false]) {
      await h.shoot(tester, page, 'alpha-invite-phone', dark: dark);
    }
    expect(asked, contains(alphaInviteWord));
    expect(find.text('Join Alpha Testers'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('alpha-invite-banner'))).width, SpaceHarness.phone.width);
    await tester.tap(find.byKey(const ValueKey('alpha-invite-join')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(Circles.instance.bySeed(alpha.seed), isNotNull);
    expect(find.byKey(const ValueKey('alpha-invite-banner')), findsNothing);
    // The circle's page is over it now.
    expect(AppState.of(tester.element(find.byType(AlphaInviteBanner, skipOffstage: false))).choice(alphaInviteKey, ''), alphaInviteDone);
  });

  testWidgets('closed, it is gone for good; nobody without a username is asked; no circle with the word, no banner', (tester) async {
    final h = await SpaceHarness.load(tester);
    Widget page({Future<String?> Function(String)? resolve, bool named = true}) =>
        Align(alignment: Alignment.topCenter, child: AlphaInviteBanner(resolve: resolve ?? (_) async => alpha.link, named: () => named));
    await h.shoot(tester, page(named: false), 'alpha-invite-unnamed', dir: '../build/shots');
    expect(find.byKey(const ValueKey('alpha-invite-banner')), findsNothing);
    await h.shoot(tester, page(resolve: (_) async => null), 'alpha-invite-none', dir: '../build/shots');
    expect(find.byKey(const ValueKey('alpha-invite-banner')), findsNothing);
    await h.shoot(tester, page(), 'alpha-invite-close', dir: '../build/shots');
    expect(find.byKey(const ValueKey('alpha-invite-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('alpha-invite-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('alpha-invite-banner')), findsNothing);
    expect(Circles.instance.bySeed(alpha.seed), isNull);
    expect(AppState.of(tester.element(find.byType(AlphaInviteBanner))).choice(alphaInviteKey, ''), alphaInviteDone);
  });
}
