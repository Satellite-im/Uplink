import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/shop_page.dart';

import 'support/space_call_harness.dart';

// The shop (lib/ui/shop_page.dart; Matt, 2026-11-30: "a shop area in the app that can be accessed from the profile page
// via a CTA button, include the upcoming name effects ... for sale via stardust names should be about 500 stardust").

Finder _key(String k) => find.byKey(ValueKey(k));

const _aurora = Cosmetic(CosmeticKind.name, 'test-aurora', 'Test Aurora', Color(0xFF46AAFF), second: Color(0xFF8CCFFF), style: NameStyle.gradient, price: 500);

/// Scrolls the shop until [k] is built and on screen (its grids build only what shows; its chips scroll sideways).
Future<void> _reveal(WidgetTester tester, String k) async {
  final page = find.descendant(of: _key('shop-page'), matching: find.byType(Scrollable)).first;
  // Down first, then back up where it is above what shows.
  if (_key(k).evaluate().isEmpty) {
    try {
      await tester.scrollUntilVisible(_key(k), 300, scrollable: page, maxScrolls: 20);
    } on StateError {
      await tester.scrollUntilVisible(_key(k), -300, scrollable: page);
    }
  }
  await tester.ensureVisible(_key(k));
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  tearDown(() {
    CosmeticCatalog.testPieces = [];
    Me.instance.asking = null;
    Me.instance.forgetOwned();
    Me.instance.seedSouls(0);
  });

  test('a piece with a price is sold, and worn only once bought', () {
    CosmeticCatalog.testPieces = [_aurora];
    expect(CosmeticCatalog.forSale.map((c) => c.id), containsAll(['test-aurora', 'prism', 'ghost-trail']), reason: 'the gift name effects are sold too');
    expect(_aurora.shopId, 'ne:test-aurora');
    expect(_aurora.openTo(const []), isFalse);
    expect(_aurora.openTo(const ['ne:test-aurora']), isTrue);
    expect(CosmeticCatalog.offered(CosmeticKind.name, const []).map((c) => c.id), isNot(contains('test-aurora')));
    expect(CosmeticCatalog.listed(CosmeticKind.name, const []).last.id, 'test-aurora', reason: 'listed locked');
    expect(CosmeticCatalog.offered(CosmeticKind.name, const ['ne:test-aurora']).first.id, 'test-aurora', reason: 'yours first');
  });

  testWidgets('the profile\'s shop button opens the shop, which sells the gift name effects', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(1250);
    await h.shoot(tester, const GhostPage(title: 'Profile', body: Padding(padding: EdgeInsets.all(16), child: ShopCta())), 'shop-cta');
    expect(find.text('1,250'), findsOneWidget);
    await tester.tap(_key('profile-shop'));
    await _settle(tester);
    expect(_key('shop-page'), findsOneWidget);
    expect(_key('shop-soon'), findsNothing);
    expect(_key('shop-item-prism'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // Matt, 2026-12-01: the shader decorations and profile effects, "please upload these to the store", then "rework the
  // store to be more like a marketplace".
  testWidgets('a marketplace: a featured piece, chips for each kind and for yours, cards that play, a press opening one large', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(1250);
    final asked = <Map<String, Object?>>[];
    Me.instance.asking = (what) async {
      asked.add(what);
      return {'dir': 'shop-buy', 'ok': true, 'item': what['item'], 'n': 750, 'owned': [what['item']]};
    };
    await h.shoot(tester, const ShopPage(), 'shop-market', size: const Size(412, 1400), dark: true);
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(_key('shop-featured'), findsOneWidget);
    expect(_key('shop-names'), findsOneWidget, reason: 'every kind, name effects first');
    expect(_key('shop-item-prism'), findsOneWidget);
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-market-loaded', dark: true);
    // One kind at a time.
    await _reveal(tester, 'shop-filter-decorations');
    await tester.tap(_key('shop-filter-decorations'));
    await _settle(tester);
    expect(_key('shop-names'), findsNothing);
    expect(_key('shop-decorations'), findsOneWidget);
    expect(_key('shop-item-d-fire-crown'), findsOneWidget);
    expect(find.byKey(const ValueKey('decoration-fire-crown')), findsWidgets, reason: 'shown round your picture');
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-market-borders', dark: true);
    await _reveal(tester, 'shop-filter-effects');
    await tester.tap(_key('shop-filter-effects'));
    await _settle(tester);
    expect(_key('shop-effects'), findsOneWidget);
    // A Nebula name effect and a Nebula profile effect, each its own.
    expect(_key('shop-item-pe-nebula'), findsOneWidget);
    expect(find.byKey(const ValueKey('effect-aurora')), findsWidgets, reason: 'shown over a small card');
    expect(tester.widget<Text>(_key('shop-price-pe-aurora')).data, '500');
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-market-effects', dark: true);
    // A card pressed: it large, and Buy from there.
    await tester.tap(_key('shop-item-pe-aurora'));
    await _settle(tester);
    expect(_key('shop-open-pe-aurora'), findsOneWidget);
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-market-open', dark: true);
    await tester.tap(find.text('Not now').last);
    await _settle(tester);
    // Bought from a card's button: asked first, then the relay's answer taken, by kind.
    await _reveal(tester, 'shop-filter-decorations');
    await tester.tap(_key('shop-filter-decorations'));
    await _settle(tester);
    await _reveal(tester, 'shop-action-d-saturn');
    await tester.tap(_key('shop-action-d-saturn'));
    await _settle(tester);
    expect(find.text('Buy Saturn for 500 Stardust?'), findsOneWidget);
    await tester.tap(find.text('Buy').last);
    await _settle(tester);
    expect(asked.single, {'dir': 'shop-buy', 'item': 'd:saturn'});
    expect(Me.instance.owned, ['d:saturn']);
    expect(CosmeticCatalog.offered(CosmeticKind.decoration, Me.instance.held).first.id, 'saturn', reason: 'yours to put on');
    // What is yours, together.
    await _reveal(tester, 'shop-filter-yours');
    await tester.tap(_key('shop-filter-yours'));
    await _settle(tester);
    expect(_key('shop-yours'), findsOneWidget);
    expect(_key('shop-item-d-saturn'), findsOneWidget);
    expect(_key('shop-item-prism'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('buying: asked first, the relay\'s answer taken (Stardust and what is owned), then Put on', (tester) async {
    final h = await SpaceHarness.load(tester);
    CosmeticCatalog.testPieces = [_aurora];
    Me.instance.seedSouls(700);
    final asked = <Map<String, Object?>>[];
    Me.instance.asking = (what) async {
      asked.add(what);
      return {'dir': 'shop-buy', 'ok': true, 'item': what['item'], 'n': 200, 'owned': ['ne:test-aurora']};
    };
    await h.shoot(tester, const ShopPage(), 'shop-page');
    await _reveal(tester, 'shop-item-test-aurora');
    expect(_key('shop-item-test-aurora'), findsOneWidget);
    expect(_key('shop-price-test-aurora'), findsOneWidget);
    expect(tester.widget<Text>(_key('shop-price-test-aurora')).data, '500');
    await _reveal(tester, 'shop-action-test-aurora');
    await tester.tap(_key('shop-action-test-aurora'));
    await _settle(tester);
    expect(find.text('Buy Test Aurora for 500 Stardust?'), findsOneWidget);
    await tester.tap(find.text('Buy').last);
    await _settle(tester);
    expect(asked.single, {'dir': 'shop-buy', 'item': 'ne:test-aurora'});
    expect(Me.instance.souls, 200);
    expect(Me.instance.owned, ['ne:test-aurora']);
    expect(find.text('Put on'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  // Matt, 2026-12-02: "add them into the app for 5,000 stardust", "have the badge cost additional stardust to level up".
  testWidgets('the Galaxy plate: bought for 5,000, put on at level 1, then levelled up a level at a time, each at its own price', (tester) async {
    final h = await SpaceHarness.load(tester);
    await tester.runAsync(() => Me.instance.start(MemoryMeStore()..set('me_username', 'me'), ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    var souls = 20000;
    Me.instance.seedSouls(souls);
    final owned = <String>[];
    final asked = <Object?>[];
    Me.instance.asking = (what) async {
      final item = what['item'] as String;
      asked.add(item);
      souls -= switch (item) { 'np:galaxy' => 5000, 'np:galaxy-2' => 1000, 'np:galaxy-3' => 2000, _ => 0 };
      owned.add(item);
      return {'dir': 'shop-buy', 'ok': true, 'item': item, 'n': souls, 'owned': [...owned]};
    };
    await h.shoot(tester, const ShopPage(), 'shop-galaxy', size: const Size(412, 1400));
    await _reveal(tester, 'shop-filter-nameplates');
    await tester.tap(_key('shop-filter-nameplates'));
    await _settle(tester);
    await _reveal(tester, 'shop-action-np-galaxy');
    expect(tester.widget<Text>(_key('shop-price-np-galaxy')).data, '5,000');
    await tester.tap(_key('shop-action-np-galaxy'));
    await _settle(tester);
    expect(find.text('Buy Galaxy for 5,000 Stardust?'), findsOneWidget);
    await tester.tap(find.text('Buy').last);
    await _settle(tester);
    expect(asked, ['np:galaxy']);
    // Put on: at level 1, with the first wings and frame.
    await tester.tap(_key('shop-action-np-galaxy'));
    await _settle(tester);
    expect(Me.instance.cosmetics.nameplate, 'galaxy-1-prismatic-uplink');
    expect(tester.widget<Text>(find.descendant(of: _key('shop-level-np-galaxy'), matching: find.byType(Text))).data, 'Level 1');
    expect(tester.widget<Text>(_key('shop-price-np-galaxy')).data, '1,000', reason: 'worn, the next level\'s price');
    // Level up from the card: asked first, then worn at the new level.
    await tester.tap(_key('shop-action-np-galaxy'));
    await _settle(tester);
    expect(find.text('Take Galaxy to level 2 for 1,000 Stardust?'), findsOneWidget);
    await tester.tap(find.text('Level up').last);
    await _settle(tester);
    expect(asked, ['np:galaxy', 'np:galaxy-2']);
    expect(Me.instance.cosmetics.nameplate, 'galaxy-2-prismatic-uplink');
    // Opened large: every level, what each adds, and Level up to the next.
    await tester.pump(const Duration(seconds: 5));
    await _reveal(tester, 'shop-item-np-galaxy');
    await tester.tap(_key('shop-item-np-galaxy'));
    await _settle(tester);
    expect(_key('shop-levels-galaxy'), findsOneWidget);
    expect(find.text('Adds the wings.'), findsOneWidget);
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-galaxy-open');
    await tester.tap(find.text('Level up to 3 for 2,000 Stardust'));
    await _settle(tester);
    expect(asked, ['np:galaxy', 'np:galaxy-2', 'np:galaxy-3']);
    expect(Me.instance.cosmetics.nameplate, 'galaxy-3-prismatic-uplink');
    expect(Me.instance.souls, 12000);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  // Matt, 2026-12-03: the Lotus frame "for both wing types ... with the same pricing as the nametag".
  testWidgets('the Lotus frame: a decoration bought for 5,000 and levelled up as the Galaxy plate, every level drawn round your face', (tester) async {
    final h = await SpaceHarness.load(tester);
    await tester.runAsync(() => Me.instance.start(MemoryMeStore()..set('me_username', 'me'), ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    var souls = 20000;
    Me.instance.seedSouls(souls);
    final owned = <String>[];
    final asked = <Object?>[];
    Me.instance.asking = (what) async {
      final item = what['item'] as String;
      asked.add(item);
      souls -= switch (item) { 'd:lotus' => 5000, 'd:lotus-2' => 1000, _ => 0 };
      owned.add(item);
      return {'dir': 'shop-buy', 'ok': true, 'item': item, 'n': souls, 'owned': [...owned]};
    };
    await h.shoot(tester, const ShopPage(), 'shop-lotus', size: const Size(412, 1400));
    await _reveal(tester, 'shop-filter-decorations');
    await tester.tap(_key('shop-filter-decorations'));
    await _settle(tester);
    await _reveal(tester, 'shop-action-d-lotus');
    expect(tester.widget<Text>(_key('shop-price-d-lotus')).data, '5,000');
    await tester.tap(_key('shop-action-d-lotus'));
    await _settle(tester);
    await tester.tap(find.text('Buy').last);
    await _settle(tester);
    expect(asked, ['d:lotus']);
    await tester.tap(_key('shop-action-d-lotus'));
    await _settle(tester);
    expect(Me.instance.cosmetics.decoration, 'lotus-1-prismatic');
    expect(tester.widget<Text>(_key('shop-price-d-lotus')).data, '1,000', reason: 'worn, the next level\'s price');
    await tester.tap(_key('shop-action-d-lotus'));
    await _settle(tester);
    await tester.tap(find.text('Level up').last);
    await _settle(tester);
    expect(asked, ['d:lotus', 'd:lotus-2']);
    expect(Me.instance.cosmetics.decoration, 'lotus-2-prismatic');
    await tester.pump(const Duration(seconds: 5));
    await _reveal(tester, 'shop-item-d-lotus');
    await tester.tap(_key('shop-item-d-lotus'));
    await _settle(tester);
    expect(_key('shop-levels-lotus'), findsOneWidget);
    expect(find.text('Adds the core at its heart.'), findsOneWidget);
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-lotus-open');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  // Matt, 2026-12-03: "list the orbit set in the next update", at "half the price of the current galaxy / wing frames".
  testWidgets('the Orbit set: the frame and the plate each bought for 2,500 and levelled up apart, drawn on your face and name', (tester) async {
    final h = await SpaceHarness.load(tester);
    await tester.runAsync(() => Me.instance.start(MemoryMeStore()..set('me_username', 'me'), ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    var souls = 10000;
    Me.instance.seedSouls(souls);
    final owned = <String>[];
    final asked = <Object?>[];
    Me.instance.asking = (what) async {
      final item = what['item'] as String;
      asked.add(item);
      souls -= switch (item) { 'd:orbit' || 'np:orbit' => 2500, 'np:orbit-2' => 500, _ => 0 };
      owned.add(item);
      return {'dir': 'shop-buy', 'ok': true, 'item': item, 'n': souls, 'owned': [...owned]};
    };
    await h.shoot(tester, const ShopPage(), 'shop-orbit', size: const Size(412, 1400));
    for (final (filter, item) in [('shop-filter-decorations', 'd-orbit'), ('shop-filter-nameplates', 'np-orbit')]) {
      await _reveal(tester, filter);
      await tester.tap(_key(filter));
      await _settle(tester);
      await _reveal(tester, 'shop-action-$item');
      expect(tester.widget<Text>(_key('shop-price-$item')).data, '2,500', reason: item);
      await tester.tap(_key('shop-action-$item'));
      await _settle(tester);
      await tester.tap(find.text('Buy').last);
      await _settle(tester);
      await tester.tap(_key('shop-action-$item'));
      await _settle(tester);
    }
    expect(asked, ['d:orbit', 'np:orbit']);
    expect(Me.instance.cosmetics.decoration, 'orbit-1-prismatic');
    expect(Me.instance.cosmetics.nameplate, 'orbit-1-prismatic');
    expect(tester.widget<Text>(_key('shop-price-np-orbit')).data, '500', reason: 'worn, the next level\'s price');
    await tester.tap(_key('shop-action-np-orbit'));
    await _settle(tester);
    await tester.tap(find.text('Level up').last);
    await _settle(tester);
    expect(asked, ['d:orbit', 'np:orbit', 'np:orbit-2']);
    expect(Me.instance.cosmetics.nameplate, 'orbit-2-prismatic');
    await tester.pump(const Duration(seconds: 5));
    await _reveal(tester, 'shop-item-np-orbit');
    await tester.tap(_key('shop-item-np-orbit'));
    await _settle(tester);
    expect(find.text('Adds an orbit circling it.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (autoUpdateGoldenFiles) await h.again(tester, 'shop-orbit-open');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without the Stardust it says how much more, and asks the relay nothing', (tester) async {
    final h = await SpaceHarness.load(tester);
    CosmeticCatalog.testPieces = [_aurora];
    Me.instance.seedSouls(120);
    var asked = 0;
    Me.instance.asking = (what) async {
      asked++;
      return const {'ok': false};
    };
    await h.shoot(tester, const ShopPage(), 'shop-page-short');
    await _reveal(tester, 'shop-action-test-aurora');
    await tester.tap(_key('shop-action-test-aurora'));
    await _settle(tester);
    expect(find.text('You need 380 more Stardust for that.'), findsOneWidget);
    expect(asked, 0);
    await tester.pump(const Duration(seconds: 3));
  });
}
