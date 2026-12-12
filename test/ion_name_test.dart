import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/cosmetics_ui.dart';
import 'package:ghost_messaging/ui/ion_name.dart';
import 'package:ghost_messaging/ui/pack_gift.dart';

import 'support/space_call_harness.dart';

// The Ion Thruster name effect and the Alpha cosmetic pack it comes in (lib/ui/ion_name.dart, lib/ui/pack_gift.dart;
// Matt, 2026-11-30: "build ion bare into the app it will be given to the users that have the alpha cosmetic pack make
// sure they're performant as well since they'll be rendered quite a bit", then "users ... see a popup when they update
// if they're an alpha user that states that they've been gifted the alpha cosmetic pack ... with a "customize" button").

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  tearDown(() {
    Me.instance.seedSouls(0);
    ionRastersClear();
  });

  test('the Alpha pack: its pieces are offered to alpha testers alone, first; anyone else is offered the rest', () {
    final alphaNames = CosmeticCatalog.offered(CosmeticKind.name, const ['alpha']);
    expect(alphaNames.first.id, 'ion-thruster', reason: 'the pack\'s first');
    final free = CosmeticCatalog.of(CosmeticKind.name).where((c) => c.price == null).length;
    expect(alphaNames.length, free, reason: 'every name effect but those sold in the shop');
    final others = CosmeticCatalog.offered(CosmeticKind.name, const ['bughunter']);
    expect(others.map((c) => c.id), isNot(contains('ion-thruster')));
    expect(others, hasLength(free - 1));
    for (final k in [CosmeticKind.decoration, CosmeticKind.frame]) {
      expect(CosmeticCatalog.offered(k, const []), isEmpty, reason: '$k is the pack\'s alone');
      expect(CosmeticCatalog.offered(k, const ['alpha']).single.id, 'space-station');
    }
    // The picker lists the pack's pieces to everyone, locked where the pack isn't theirs: last, never first.
    final listed = CosmeticCatalog.listed(CosmeticKind.name, const []).map((c) => c.id).toList();
    expect(listed.indexOf('ion-thruster'), greaterThanOrEqualTo(CosmeticCatalog.offered(CosmeticKind.name, const []).length), reason: 'listed among the locked, after what may be worn');
    // The frames listed to everyone: the pack's Space Station, locked, beside those sold in the shop (Star Spine).
    expect(CosmeticCatalog.listed(CosmeticKind.frame, const []).where((c) => c.pack == CosmeticPack.alpha).single.id, 'space-station');
    expect(CosmeticCatalog.listed(CosmeticKind.name, const ['alpha']).first.id, 'ion-thruster');
    expect(CosmeticKind.decoration.label, 'Profile picture border');
    expect(CosmeticPack.of(const ['alpha', 'team']), [CosmeticPack.alpha]);
    expect(CosmeticPack.of(const ['team']), isEmpty);
    final ion = CosmeticCatalog.find(CosmeticKind.name, 'ion-thruster')!;
    expect((ion.style, ion.coded, ion.pack), (NameStyle.thruster, true, CosmeticPack.alpha), reason: 'drawn by the app, no art to load');
    // Worn and sent like any name effect.
    expect(Cosmetics.fromJson(const Cosmetics(name: 'ion-thruster').toJson())!.name, 'ion-thruster');
  });

  testWidgets('the name with its plume: room kept for it, read as the name, one picture of a name however often it shows', (tester) async {
    final h = await SpaceHarness.load(tester);
    const style = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);
    await h.shoot(
      tester,
      GhostPage(
        title: 'Messages',
        body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < 6; i++) const NameEffectText('Watney', id: 'ion-thruster', style: style),
          const NameEffectText('Lewis', id: 'ion-thruster', style: style),
        ]),
      ),
      'ion-name',
    );
    expect(_key('name-ion-thruster'), findsNWidgets(7));
    expect(find.byKey(const ValueKey('ion-name')), findsNWidgets(7));
    // Read as the name, and as wide as it and the room kept for its plume.
    expect(find.text('Watney'), findsNWidgets(6));
    final text = tester.getSize(find.text('Watney').first), whole = tester.getSize(_key('name-ion-thruster').first);
    expect(whole.width, closeTo(text.width + IonNameText.roomOf(style, TextScaler.noScaling), 0.5));
    expect(IonNameText.plumeOf(style, TextScaler.noScaling), greaterThan(IonNameText.roomOf(style, TextScaler.noScaling)), reason: 'its tail runs over what follows');
    // Six of one name and one of another: two pictures drawn, not seven.
    expect(ionRastersKept(), 2);
    // One clock for all of them, running while they show and stopped once they go.
    expect(IonClock.instance.users, 7);
    final before = IonClock.instance.seconds;
    await tester.pump(const Duration(milliseconds: 200));
    expect(IonClock.instance.seconds, greaterThan(before));
    await tester.pumpWidget(const SizedBox());
    expect(IonClock.instance.users, 0);
  });

  testWidgets('a role\'s colour is not used: the name is white turning to the flame\'s blue, whatever its colour', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(
      tester,
      const GhostPage(
        title: 'Messages',
        body: Column(children: [
          NameEffectText('Watney', id: 'ion-thruster', style: TextStyle(fontSize: 20, color: Color(0xFFE91E63))),
          NameEffectText('Watney', id: 'ion-thruster', style: TextStyle(fontSize: 20, color: Color(0xFF2ECC71))),
          NameEffectText('Watney', id: 'ion-thruster', style: TextStyle(fontSize: 20)),
        ]),
      ),
      'ion-name-roles',
      dark: true,
    );
    expect(ionRastersKept(), 1, reason: 'one picture: the same white name whatever the role');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('where motion is turned down it stands still: no clock runs for it', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(
      tester,
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: GhostPage(title: 'Messages', body: Center(child: NameEffectText('Watney', id: 'ion-thruster', style: TextStyle(fontSize: 20)))),
      ),
      'ion-name-still',
    );
    expect(find.byKey(const ValueKey('ion-name')), findsOneWidget);
    expect(IonClock.instance.users, 0);
  });

  testWidgets('a pack the relay gives (to everyone, or to one person) is kept for good, and told like a badge\'s', (tester) async {
    final h = await SpaceHarness.load(tester);
    late BuildContext ctx;
    await h.shoot(tester, GhostPage(title: 'Messages', body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    })), 'pack-gift-relay');
    final app = AppState.of(ctx);
    app.setFlag(packGiftSeenKey(CosmeticPack.alpha), false);
    // No badge at all; the relay says the Alpha pack is theirs.
    Me.instance.hear({'dir': 'souls', 'n': 0, 'special': const <String>[], 'packs': const ['alpha']});
    expect(Me.instance.packs, contains('alpha'));
    expect(CosmeticCatalog.offered(CosmeticKind.name, Me.instance.packs).first.id, 'ion-thruster');
    // The relay stops giving it to everyone: it stays theirs.
    Me.instance.hear({'dir': 'souls', 'n': 0, 'special': const <String>[], 'packs': const <String>[]});
    expect(Me.instance.packs, contains('alpha'));
    var customized = 0;
    final shown = showPackGiftsIfDue(ctx, customize: () => customized++);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_key('pack-gift-alpha'), findsOneWidget);
    await tester.tap(find.text('Later'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await shown;
    expect(customized, 0);
    Me.instance.forgetPacks();
    app.setFlag(packGiftSeenKey(CosmeticPack.alpha), false);
  });

  testWidgets('an alpha tester is told of the pack once, with its picture; Customize opens where it is put on', (tester) async {
    final h = await SpaceHarness.load(tester);
    var customized = 0;
    late BuildContext ctx;
    await h.shoot(tester, GhostPage(title: 'Messages', body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    })), 'pack-gift-none');
    final app = AppState.of(ctx);
    // Not an alpha tester: nothing.
    Me.instance.seedSouls(0, ['bughunter']);
    await showPackGiftsIfDue(ctx, customize: () => customized++);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_key('pack-gift-alpha'), findsNothing);
    expect(app.flag(packGiftSeenKey(CosmeticPack.alpha), fallback: false), isFalse);
    // An alpha tester: the gift, its picture and Customize.
    Me.instance.seedSouls(0, ['alpha']);
    final shown = showPackGiftsIfDue(ctx, customize: () => customized++);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_key('pack-gift-alpha'), findsOneWidget);
    expect(find.text('You\'ve been gifted the Alpha cosmetic pack'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == CosmeticPack.alpha.picture), findsOneWidget);
    expect(app.flag(packGiftSeenKey(CosmeticPack.alpha), fallback: false), isTrue, reason: 'kept as said');
    if (autoUpdateGoldenFiles) {
      // Pictures decode off the test's clock: the pack's, read before the picture is taken.
      final img = tester.widget<Image>(find.byWidgetPredicate((w) => w is Image && w.image is AssetImage));
      await tester.runAsync(() => precacheImage(img.image, tester.element(find.byWidget(img))));
      await tester.pump(const Duration(milliseconds: 50));
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/space-station-look/pack-gift.png'));
    }
    await tester.tap(find.text('Customize'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await shown;
    expect(customized, 1);
    // Once only.
    await showPackGiftsIfDue(ctx, customize: () => customized++);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_key('pack-gift-alpha'), findsNothing);
    app.setFlag(packGiftSeenKey(CosmeticPack.alpha), false);
  });
  // The performance audit of 2026-12-11, finding 4: one moving piece on screen kept Uplink drawing thirty times a
  // second for as long as it was open, behind other windows too. The clock runs only while the app is in front, and
  // goes on from where it stopped.
  testWidgets('the clock stops while the app is behind another, and goes on from there when it is in front again', (tester) async {
    final clock = IonClock.instance;
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      while (clock.users > 0) {
        clock.detach();
      }
    });
    clock.attach();
    expect(clock.running, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final front = clock.seconds;
    for (final behind in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(behind);
      expect(clock.running, isFalse, reason: '$behind');
      expect(clock.users, 1, reason: 'what uses it is still shown');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 5));
      expect(clock.seconds, front, reason: '$behind: no tick, so nothing is drawn again');
      expect(tester.binding.transientCallbackCount, 0, reason: '$behind: nothing asks for a frame');
    }
    var ticks = 0;
    void tick() => ticks++;
    clock.addListener(tick);
    addTearDown(() => clock.removeListener(tick));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(clock.running, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(ticks, greaterThan(0), reason: 'the pieces are told again');
    expect(clock.seconds, greaterThan(front));
    expect(clock.seconds, lessThan(front + 1), reason: 'on from where it stopped, not ten seconds later');
    // The last piece goes while the app is behind: nothing starts when it comes back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    clock.detach();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(clock.running, isFalse);
    // And one shown while the app is behind starts as it comes to the front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    clock.attach();
    expect(clock.running, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(clock.running, isTrue);
    clock.detach();
    expect(clock.running, isFalse);
  });
}
