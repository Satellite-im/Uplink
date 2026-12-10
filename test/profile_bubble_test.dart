import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/common.dart' show Avatar;
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/pack_gift.dart' show packGiftSeenKey;
import 'package:ghost_messaging/ui/profile.dart';
import 'package:ghost_messaging/ui/profile_card.dart' show ProfileFace;
import 'package:ghost_messaging/ui/shell.dart';
import 'package:glacier/glacier.dart';

import '../tool/l10n.dart' as l10n;
import 'support/list_harness.dart';

/// The profile bubble at the rail's foot (lib/ui/profile_bubble.dart; Matt, 2026-11-25: "in the bottom of the
/// navigation rail just above the settings add a profile bubble with our indicator status (online afk etc) and have a
/// popup for quickly managing a few profile settings ... and have a button at the bottom to open all profile
/// settings"): where it stands, the mark it wears, and what its card does.
Finder _key(String k) => find.byKey(ValueKey(k));

const _phone = Size(412, 892), _wide = Size(1000, 760);

void main() {
  late AppState state;

  setUp(() {
    // Three days back, so the list shows its weekday, the same width at any hour, where the time of day ("1:42 PM",
    // "12:42 PM") made the pictures differ by the hour they were made.
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen', minutes: 3 * 24 * 60)]).install();
    state = AppState();
  });

  Future<void> frame(WidgetTester tester,
      {Size size = _wide, Map<String, String> more = const {}, String platform = 'mobile', bool dark = false, TextDirection? direction}) async {
    final store = MemoryMeStore()..set('me_username', 'matt')..set('me_display', 'Matt');
    more.forEach(store.set);
    await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    state.set(NavStyle.pref, NavStyle.rail.name);
    if (dark) state.setTheme('dark');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), state, size: size, platform: platform, direction: direction);
  }

  // Matt, 2026-11-30: the Space Station set: "the profile frame", then "the profile popup decoration".
  testWidgets('wearing the Space Station set: the frame round your face and the frame round the card', (tester) async {
    const station = Cosmetics(decoration: 'space-station', frame: 'space-station');
    CosmeticArt.instance.reset({for (final k in [CosmeticKind.decoration, CosmeticKind.frame]) CosmeticCatalog.find(k, 'space-station')!.asset});
    addTearDown(() => CosmeticArt.instance.reset());
    await frame(tester, more: {'me_cosmetics': jsonEncode(station.toJson())});
    await tester.tap(_key('rail-profile'));
    // The frame's art is read off the main thread.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_key('decoration-space-station'), findsOneWidget);
    expect(_key('frame-space-station'), findsOneWidget);
    if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/space-station-look/profile-popup.png'));
    await tester.tap(_key('rail-profile'));
    await settle(tester);
  });

  testWidgets('it is in the panel over the foot, Settings at its end, and wears how you are shown', (tester) async {
    await frame(tester);
    // In the profile panel over the foot of the rail and the list, Settings at its end (Matt, 2026-12-10: "make the
    // profile render over the bottom of the sidebar like discord does"; test/profile_panel_test.dart); Contacts under
    // the circles, above it.
    final bubble = tester.getRect(_key('rail-profile')), settings = tester.getRect(_key('rail-settings')), contacts = tester.getRect(_key('rail-contacts'));
    expect(bubble.top, greaterThan(contacts.bottom - 1));
    expect(bubble.right, lessThan(settings.left + 1));
    expect(settings.center.dy, closeTo(bubble.center.dy, 1));
    expect(_key('profile-bubble-mode-online'), findsOneWidget);
    // No card until it is pressed.
    expect(_key('profile-peek-name'), findsNothing);
  });

  // The mark was over half the rail's face twice (Matt, 2026-12-04: "The online offline etc indicator is too large on
  // the navigation rail"; 2026-12-06: "the activity indicator is humungous on profiles and in the navigation rail"):
  // In the profile panel the face is larger than the panel (Matt, 2026-12-10: "I want the circle for the avatar to be a
  // bit larger than the rest of the frame"), so its mark is a profile's share of it, at its corner as the card's is.
  for (final platform in ['mobile', 'desktop']) {
    testWidgets('its mark is a profile\'s share of the panel\'s large face ($platform)', (tester) async {
      await frame(tester, platform: platform);
      final ring = tester.element(_key('rail-profile')).tokens.lenOf('3.325rem');
      final face = tester.getRect(_key('profile-bubble-face')), mark = tester.getRect(_key('profile-bubble-mode-online'));
      expect(face.width, closeTo(ring, 0.01));
      final dot = Avatar.dotOnProfile(ring);
      expect(mark.width, closeTo(dot, 0.01));
      expect(mark.width, lessThan(face.width * 0.35), reason: 'not humungous');
      expect(face.right - mark.center.dx, closeTo(Avatar.dotAt(ring, dot) + dot / 2, 0.01));
      expect(face.bottom - mark.center.dy, closeTo(Avatar.dotAt(ring, dot) + dot / 2, 0.01));
    });
  }

  // The card's mark was anyone's 0.58 of its big face, "humungous" (Matt, 2026-12-06): a profile's own share now.
  testWidgets('its card\'s mark is a profile\'s share of the face', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    final face = tester.element(_key('rail-profile')).tokens.lenOf('4.5rem');
    final mark = tester.getSize(_key('profile-peek-mark-online'));
    expect(mark.width, closeTo(Avatar.dotOnProfile(face), 0.01));
    expect(mark.width, lessThan(face * 0.35));
  });

  // Pictures of the rail's foot and the card open from it, on a computer, light and dark (Matt, 2026-12-06: "the status
  // indicator is still giant in the navigation rail and the profile popup").
  for (final dark in [false, true]) {
    testWidgets('pictures: the rail\'s face and its card (${dark ? 'dark' : 'light'})', (tester) async {
      await frame(tester, platform: 'desktop', dark: dark);
      await tester.tap(_key('rail-profile'));
      await settle(tester);
      expect(_key('profile-peek-mark-online'), findsOneWidget);
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-card-rail-${dark ? 'dark' : 'light'}.png'));
    });
  }

  // Drawn right to left the marks keep to the face's end corner, its bottom left there, as on anyone's face.
  for (final lang in ['ar', 'fa', 'he', 'ur']) {
    testWidgets('$lang: the marks at the bottom left of the face, right to left', (tester) async {
      final en = l10n.readArb(File('assets/l10n/app_en.arb')), there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
      Words.instance.setForTest(lang, {for (final e in there.entries) if (en[e.key] != null) en[e.key]!: e.value});
      addTearDown(() => Words.instance.setForTest('en', const {}));
      await frame(tester, platform: 'desktop', direction: TextDirection.rtl);
      final face = tester.getRect(_key('profile-bubble-face')), mark = tester.getRect(_key('profile-bubble-mode-online'));
      final dot = Avatar.dotOnProfile(face.width), at = Avatar.dotAt(face.width, dot) + dot / 2;
      expect(mark.center.dx - face.left, closeTo(at, 0.01));
      expect(face.bottom - mark.center.dy, closeTo(at, 0.01));
      await tester.tap(_key('rail-profile'));
      await settle(tester);
      final big = tester.element(_key('rail-profile')).tokens.lenOf('4.5rem');
      final card = tester.getRect(_key('profile-peek-mark-online'));
      final pic = tester.getRect(find.byWidgetPredicate((w) => w is ProfileFace && w.size == big));
      expect(card.width, closeTo(Avatar.dotOnProfile(big), 0.01));
      expect(card.left, lessThan(pic.center.dx - big * 0.2), reason: 'on the face\'s left, where its end is');
      expect(card.bottom, greaterThan(pic.center.dy + big * 0.2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('its card: who you are, how you are shown changed in place, the status kept', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    expect(find.descendant(of: _key('profile-peek-name'), matching: find.text('Matt')), findsOneWidget);
    expect(find.text('@matt'), findsOneWidget);
    // Above the panel it hangs from, inside the window.
    final card = tester.getRect(_key('profile-peek-all'));
    expect(card.bottom, lessThan(tester.getRect(_key('rail-profile')).top));
    expect(card.top, greaterThan(0));
    // The ways of being shown open out under the one chosen.
    expect(_key('profile-peek-mode-busy'), findsNothing);
    await tester.tap(_key('profile-peek-mode'));
    await settle(tester);
    await tester.tap(_key('profile-peek-mode-busy'));
    await settle(tester);
    expect(Me.instance.presenceMode, 'busy');
    expect(_key('profile-bubble-mode-busy'), findsOneWidget);
    expect(_key('profile-peek-mode-busy'), findsNothing);
    // A status written and Enter pressed.
    await tester.enterText(find.descendant(of: _key('profile-peek-status'), matching: find.byType(EditableText)), 'Out  walking');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(Me.instance.status, 'Out walking');
  });

  testWidgets('a status half written is kept as the card is put away', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    await tester.enterText(find.descendant(of: _key('profile-peek-status'), matching: find.byType(EditableText)), 'Heads down');
    // A press anywhere else puts the card away.
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(_key('profile-peek-name'), findsNothing);
    expect(Me.instance.status, 'Heads down');
  });

  // Matt, 2026-12-03: "Unify the edit profile right now there are two different pages that open, additionally make it
  // a modal on desktop and fullscreen on mobile".
  testWidgets('All profile settings opens the profile in a window of its own and puts the card away', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    await tester.tap(_key('profile-peek-all'));
    await settle(tester);
    expect(find.descendant(of: _key('profile-modal'), matching: find.byType(ProfileScreen)), findsOneWidget);
    expect(_key('profile-peek-name'), findsNothing);
    expect(profileEditorOpen.value, isTrue);
    // Its cross closes it.
    await tester.tap(_key('profile-close'));
    await settle(tester);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(profileEditorOpen.value, isFalse);
    // A press outside it closes it too.
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    await tester.tap(_key('profile-peek-all'));
    await settle(tester);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await tester.tapAt(const Offset(4, 400));
    await settle(tester);
    expect(find.byType(ProfileScreen), findsNothing);
  });

  testWidgets('on a phone the profile opens over the whole screen, with a cross to close it', (tester) async {
    await frame(tester, size: const Size(412, 892));
    final shell = AppShellState.live!;
    unawaited(openProfileEditor(shell.context));
    await settle(tester);
    expect(_key('profile-modal'), findsNothing);
    final page = find.byType(ProfileScreen);
    expect(page, findsOneWidget);
    expect(tester.getSize(page), const Size(412, 892));
    await tester.tap(_key('profile-close'));
    await settle(tester);
    expect(page, findsNothing);
  });

  // Matt, 2026-11-25: "I need a setting to change my banner"; "add the ability to pick your badge (show it next to your
  // name) and show a popover when picking the badge".
  testWidgets('the banner is changed from the card: the pencil on it opens the banners, a press wears one', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    expect(_key('profile-peek-banners'), findsNothing);
    await tester.tap(_key('profile-peek-banner-change'));
    await settle(tester);
    expect(_key('profile-peek-banner-none'), findsOneWidget);
    await tester.tap(_key('profile-peek-banner-midnight-fog'));
    await settle(tester);
    expect(Me.instance.cosmetics.banner, 'midnight-fog');
    expect(_key('profile-peek-name'), findsOneWidget, reason: 'the card stays');
    await tester.tap(_key('profile-peek-banner-none'));
    await settle(tester);
    expect(Me.instance.cosmetics.banner, isEmpty);
    // The pencil again puts them away.
    await tester.tap(_key('profile-peek-banner-change'));
    await settle(tester);
    expect(_key('profile-peek-banners'), findsNothing);
  });

  testWidgets('the badge beside your name is chosen from a list hung from it, and the card stays open', (tester) async {
    // An alpha tester, already told of the Alpha pack (lib/ui/pack_gift.dart), so its gift doesn't open over the card.
    state.setFlag(packGiftSeenKey(CosmeticPack.alpha), true);
    await frame(tester, more: {'me_special': 'founder,alpha'});
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    expect(_key('profile-peek-badge'), findsOneWidget);
    expect(_key('profile-peek-badge-alpha'), findsNothing);
    await tester.tap(_key('profile-peek-badge'));
    await settle(tester);
    expect(find.text('Founder'), findsOneWidget);
    expect(find.text('Tried it before anyone else'), findsOneWidget);
    await tester.tap(_key('profile-peek-badge-alpha'));
    await settle(tester);
    expect(Me.instance.showcase, 'alpha');
    expect(_key('profile-peek-badge-alpha'), findsNothing, reason: 'the list is put away');
    expect(_key('profile-peek-name'), findsOneWidget, reason: 'the card is not');
    // A press outside both now puts the card away.
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(_key('profile-peek-name'), findsNothing);
  });

  testWidgets('no badge to choose where you have none', (tester) async {
    await frame(tester);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    expect(_key('profile-peek-badge'), findsNothing);
  });

  testWidgets('on a phone the card fits above the panel', (tester) async {
    await frame(tester, size: _phone);
    await tester.tap(_key('rail-profile'));
    await settle(tester);
    final all = tester.getRect(_key('profile-peek-all'));
    expect(all.bottom, lessThan(tester.getRect(_key('rail-profile')).top));
    expect(all.left, greaterThan(0));
    expect(all.right, lessThan(_phone.width));
    expect(tester.takeException(), isNull);
  });
}
