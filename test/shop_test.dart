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
    expect(_key('shop-item-test-aurora'), findsOneWidget);
    expect(_key('shop-price-test-aurora'), findsOneWidget);
    expect(tester.widget<Text>(_key('shop-price-test-aurora')).data, '500');
    await tester.ensureVisible(_key('shop-action-test-aurora'));
    await tester.pump();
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
    await tester.ensureVisible(_key('shop-action-test-aurora'));
    await tester.pump();
    await tester.tap(_key('shop-action-test-aurora'));
    await _settle(tester);
    expect(find.text('You need 380 more Stardust for that.'), findsOneWidget);
    expect(asked, 0);
    await tester.pump(const Duration(seconds: 3));
  });
}
