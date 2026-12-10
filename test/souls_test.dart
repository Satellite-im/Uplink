import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/market/admin_sign_in.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/settings_panes.dart' show sealedWords;
import 'package:ghost_messaging/ui/souls.dart';
import 'package:ghost_messaging/ui/special_badges.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

/// Souls and special badges (Matt, 2026-11-19: "Build a new points system into the app called souls ... display the
/// points in the top bar next to the feedback button with a flame icon ... create a simple admin page for me to login
/// to ... make sure only my matt account can access it ... see all users who signed up on the relay and issue special
/// badges and souls").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  // GMFB-25: souls are counted by each relay apart, and nothing said whose count was shown on a relay of one's own.
  test('on a relay of your own the Souls page says whose count it is; on Uplink\'s it says nothing more', () {
    expect(soulsRelayWords(Net.defaultHub), isNull);
    expect(soulsRelayWords('wss://relay.example.com/hub'), startsWith('Each relay counts stardust apart. This is your count on relay.example.com, and stardust goes only between people on it.'));
    expect(soulsRelayWords('wss://relay.example.com/hub'), contains('still yours there'));
    expect(sealedWords(Net.defaultHub), 'Your texts stay on this phone. Friends, circles and spaces go through satellite.im\'s relay, sealed so it can\'t read them.');
    expect(sealedWords('wss://relay.example.com/hub'), 'Your texts stay on this phone. Friends, circles and spaces go through the relay you chose (relay.example.com), sealed so it can\'t read them.');
  });

  test('counts read short', () {
    expect(soulsCount(0), '0');
    expect(soulsCount(950), '950');
    expect(soulsCount(1234), '1,234');
    expect(soulsCount(12500), '12.5k');
    expect(soulsCount(250000), '250k');
  });

  test('what the relay says of souls and badges is kept, and a gift is told', () {
    final me = Me.forTest();
    me.hear({'dir': 'hello', 'ways': <String, String>{}, 'links': <Object>[], 'souls': 40, 'special': ['alpha']});
    expect(me.souls, 40);
    expect(me.special, ['alpha']);
    me.hear({'dir': 'souls', 'n': 65, 'special': ['alpha'], 'got': 25, 'why': 'Found the Windows crash'});
    expect(me.souls, 65);
    expect((me.gifts.value.last.souls, me.gifts.value.last.why), (25, 'Found the Windows crash'));
    me.hear({'dir': 'souls', 'n': 65, 'special': ['alpha', 'bughunter'], 'badge': 'bughunter'});
    expect(me.gifts.value.last.badge, 'bughunter');
    expect(specialBadgesOf(me.special).map((b) => b.name), ['Bug hunter', 'Alpha tester'], reason: 'in the order they are drawn');
  });

  test('the review queue is offered in developer mode, to @matt alone', () {
    final app = AppState();
    expect(adminOfferedFor(app), isFalse);
    app.setFlag('dev_mode', true);
    expect(adminOfferedFor(app), Me.instance.username == 'matt');
  });

  test('special badges heard with the verified answer: by id and by username, and none for the rest', () {
    final b = SpecialBadges()..heard(ids: ['aa', 'bb'], names: ['maya'], byId: {'aa': ['team', 'founder']}, byName: {'maya': ['helper']});
    expect(b.of('aa').map((x) => x.id), ['team', 'founder']);
    expect(b.of('bb'), isEmpty);
    expect(b.of('cc', username: 'Maya').map((x) => x.id), ['helper']);
  });

  testWidgets('the flame and the count in the top bar; a press shows the count and its small icon buttons, no badges', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(1250, ['bughunter', 'alpha']);
    await h.shoot(
      tester,
      GhostPage(title: 'Messages', actions: const [SoulsChip()], body: const SizedBox.expand()),
      'souls-chip',
    );
    expect(find.text('1,250'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('souls')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('souls-sheet')), findsOneWidget);
    // Badges are chosen on the profile, not here (Matt, 2026-12-10: "remove the badge selector from that area as its
    // unrelated"); the sheet's ways are small icon buttons, with the guide beside the count.
    expect(find.text('Bug hunter'), findsNothing);
    expect(find.byKey(const ValueKey('showcase-bughunter')), findsNothing);
    for (final k in ['souls-guide', 'souls-feedback', 'souls-invite', 'souls-send', 'souls-shop']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget, reason: k);
    }
    expect(tester.getSize(find.byKey(const ValueKey('souls-shop'))).height, lessThan(90), reason: 'a small button, not a wide card');
    await h.again(tester, 'souls-chip');
    // A gift while the app is open is said.
    Me.instance.hear({'dir': 'souls', 'n': 1275, 'got': 25, 'why': 'Found the crash'});
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('You got 25 stardust: Found the crash'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    // The shop, from the sheet (Matt, 2026-11-30: "also show the CTA for the shop where stardust is rendered"): the
    // sheet goes and the shop opens.
    await tester.ensureVisible(find.byKey(const ValueKey('souls-shop')));
    await tester.tap(find.byKey(const ValueKey('souls-shop')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('shop-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('souls-sheet')), findsNothing);
    Me.instance.seedSouls(0);
  });

  // Matt, 2026-11-21: "add the ability to notify a user when they have recieved souls wiht a description for why like
  // "bug bounty" etc it should notify them next time they connect to the app (or immediatly if they're connected in
  // real time)".
  test('gifts are kept until shown, said once each however often the relay says them, and the relay is told they were shown', () {
    final me = Me.forTest();
    me.hear({'dir': 'souls', 'n': 40, 'got': 40, 'why': 'Bug bounty', 'gift': 'g1'});
    me.hear({'dir': 'souls-gifts', 'n': 40, 'list': [{'g': 'g1', 'souls': 40, 'why': 'Bug bounty'}, {'g': 'g2', 'badge': 'bughunter'}]});
    expect([for (final g in me.gifts.value) (g.id, g.away)], [('g1', false), ('g2', true)]);
    final shown = me.takeGifts();
    expect(shown, hasLength(2));
    expect(me.gifts.value, isEmpty);
    expect(giftWords(shown.first), 'You got 40 stardust: Bug bounty');
    expect(giftWords(shown.last), 'You were given the Bug hunter badge');
  });

  testWidgets('given while away: a card on opening, each with why, and a way to the souls', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(140);
    Me.instance.hear({
      'dir': 'souls-gifts',
      'n': 140,
      'list': [
        {'g': 'a1', 'souls': 100, 'why': 'Bug bounty: the Windows crash'},
        {'g': 'a2', 'souls': 40, 'why': 'Helped test calls'},
      ],
    });
    await h.shoot(tester, GhostPage(title: 'Messages', actions: const [SoulsChip()], body: const SizedBox.expand()), 'souls-away');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('souls-gifts')), findsOneWidget);
    expect(find.text('You got 140 stardust'), findsOneWidget);
    expect(find.text('100 stardust · Bug bounty: the Windows crash'), findsOneWidget);
    expect(find.text('40 stardust · Helped test calls'), findsOneWidget);
    expect(find.text('See your stardust'), findsOneWidget);
    expect(Me.instance.gifts.value, isEmpty, reason: 'taken, and the relay told');
    await h.again(tester, 'souls-away');
    Me.instance.seedSouls(0);
  });

  testWidgets('stardust\'s mark is the icon pack\'s sparkles in gold, twinkling now and then and at rest between (Matt, 2026-11-30: "use an icon from the icon pack we\'re using instead of the emoji and do some effects to the icon subtly")', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(1250);
    await h.shoot(tester, GhostPage(title: 'Messages', actions: const [SoulsChip()], body: const SizedBox.expand()), 'souls-chip', dark: true);
    final mark = find.byType(SoulFlame);
    expect(tester.widget<SoulFlame>(mark).size, 16);
    final icon = tester.widget<AppIcon>(find.descendant(of: mark, matching: find.byType(AppIcon)));
    expect(icon.icon, Lucide.sparkles);
    final t = tester.element(mark).tokens;
    expect(icon.color, stardustGold(t));
    expect(stardustGold(t).r, greaterThan(stardustGold(t).b), reason: 'gold');
    expect(find.text('✨'), findsNothing, reason: 'not the emoji');
    expect(find.bySemanticsLabel('1,250 stardust'), findsOneWidget);
    double scale() => tester.widget<Transform>(find.descendant(of: mark, matching: find.byType(Transform)).last).transform.getMaxScaleOnAxis();
    // At rest as it is first drawn; a twinkle a moment later; at rest again after it.
    expect(scale(), closeTo(1, 0.001));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 450));
    expect(scale(), greaterThan(1.05));
    await tester.pump(const Duration(milliseconds: 600));
    expect(scale(), closeTo(1, 0.001));
    // And at once when the count goes up.
    Me.instance.seedSouls(1300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(scale(), greaterThan(1.05));
    await tester.pump(const Duration(seconds: 1));
    Me.instance.seedSouls(0);
  });

  testWidgets('stardust\'s mark keeps still where motion is turned down', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(40);
    await h.shoot(tester, MediaQuery(data: const MediaQueryData(disableAnimations: true), child: GhostPage(title: 'Messages', actions: const [SoulsChip()], body: const SizedBox.expand())), 'souls-chip-still');
    final mark = find.byType(SoulFlame);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<Transform>(find.descendant(of: mark, matching: find.byType(Transform)).last).transform.getMaxScaleOnAxis(), closeTo(1, 0.001));
    }
    Me.instance.seedSouls(0);
  });
}
