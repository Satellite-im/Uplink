import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/conversations.dart' show ConversationsScreen;
import 'package:ghost_messaging/ui/name_tags.dart' show NameTag;
import 'package:ghost_messaging/ui/nav_bar.dart' show NavRing;
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind;

import 'support/list_harness.dart';

/// New and Contacts under the circles, scrolling with them, and your profile and Settings as a panel over the foot of
/// the rail and the list together (Matt, 2026-12-10: "also justify the +, friends buttons under the circles in the same
/// sliding part of the navigation rail, make the profile render over the bottom of the sidebar like discord does in
/// this screenshot but replace the notification bell with the settings button"; lib/ui/profile_bubble.dart's
/// ProfilePanel, lib/ui/nav_rail.dart, lib/ui/shell.dart).
Finder _key(String k) => find.byKey(ValueKey(k));

Circle _circle(int i) => Circle(
      seed: '${i % 10}' * 64,
      owner: '',
      manifest: CircleManifest(owner: '', version: 1, name: 'Circle $i', hue: 'indigo', icon: 'sparkles', spaces: [CircleSpace(seed: '${i % 10}a' * 32, name: 'General', kind: SpaceKind.text)]),
    );

Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')
    ..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

const _wide = Size(1000, 760);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  late AppState state;

  setUp(() {
    ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install();
    state = AppState();
  });
  tearDown(Circles.instance.clear);

  Future<void> frame(WidgetTester tester, {Size size = _wide, int circles = 3, Cosmetics? wearing, bool dark = false, TextDirection? direction, String name = 'Matt'}) async {
    final store = MemoryMeStore()..set('me_username', 'matt')..set('me_display', name);
    if (wearing != null) store.set('me_cosmetics', jsonEncode(wearing.toJson()));
    await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    for (var i = 0; i < circles; i++) {
      Circles.instance.join(_circle(i));
    }
    state.set(NavStyle.pref, NavStyle.rail.name);
    if (dark) state.setTheme('dark');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), state, size: size, platform: 'desktop', direction: direction);
  }

  final circlesList = find.byKey(const PageStorageKey('rail-circles'));

  testWidgets('Contacts and New are under the circles, in the part that scrolls, and scroll with them', (tester) async {
    await frame(tester, size: const Size(1000, 520), circles: 10);
    // Ten circles fill the rail: Contacts and New are past them, out of sight until the rail is scrolled.
    expect(_key('rail-contacts').hitTestable(), findsNothing);
    await tester.dragUntilVisible(_key('rail-contacts'), circlesList, const Offset(0, -120));
    await tester.pumpAndSettle();
    for (final ring in ['rail-new', 'rail-contacts']) {
      expect(find.descendant(of: circlesList, matching: _key(ring)), findsOneWidget, reason: '$ring scrolls with the circles');
    }
    // No circle's plus beside New's: New's plus starts a circle or joins one too.
    expect(_key('rail-add-circle'), findsNothing);
    // Under the last circle, Contacts and then New's plus, at the very bottom (Matt, 2026-12-10: "move the + button to
    // the very bottom of the list of items in the navigation rail").
    final last = tester.getRect(_key('rail-circle-${_circle(9).seed}'));
    final plus = tester.getRect(_key('rail-new')), friends = tester.getRect(_key('rail-contacts'));
    expect(friends.top, greaterThan(last.bottom - 1));
    expect(plus.top, greaterThan(friends.bottom - 1));
    // Scrolled to the end, the plus is clear of the panel over the rail's foot.
    await tester.drag(circlesList, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('rail-new')).bottom, lessThanOrEqualTo(tester.getRect(_key('profile-panel')).top));
    // And they go with the circles as the rail scrolls back.
    final before = tester.getRect(_key('rail-contacts')).top;
    await tester.drag(circlesList, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('rail-contacts')).top, greaterThan(before + 30));
    // The friend requests' count stays on Contacts.
    expect(tester.widget<NavRing>(_key('rail-contacts')).item.label, 'Contacts');
  });

  testWidgets('the panel lies over the foot of the rail and the list: your name, how you are shown, Settings at its end', (tester) async {
    await frame(tester, name: 'Matt Wilson the Very Long Named');
    final panel = tester.getRect(_key('profile-panel'));
    final rail = tester.getRect(_key('shell-rail')), side = tester.getRect(_key('shell-side'));
    expect(panel.left, lessThan(rail.right), reason: 'over the rail');
    expect(panel.right, greaterThan(rail.right + side.width / 2), reason: 'and over the list beside it');
    expect(panel.right, lessThan(side.right));
    expect(panel.bottom, lessThan(side.bottom));
    // Its face, larger than the frame (Matt, 2026-12-10: "I want the circle for the avatar to be a bit larger than the
    // rest of the frame"), hangs out past its start, top and foot, a little in from the window's edge; the name starts clear of it; and the lists' room
    // covers what stands out above.
    final face = tester.getRect(_key('profile-bubble-face'));
    expect(face.left, lessThan(panel.left));
    expect(face.left, greaterThanOrEqualTo(6), reason: 'a little space between the face and the window\'s edge');
    expect(face.top, lessThan(panel.top - 2));
    expect(face.bottom, greaterThan(panel.bottom + 2));
    // 30% smaller than it first was (Matt, 2026-12-10: "I want it to be 30% smaller"), 76 then.
    expect(face.width, closeTo(76 * 0.7, 1));
    expect(tester.getRect(_key('profile-panel-name')).left, greaterThan(face.right));
    expect(side.bottom - AppShell.pillRoom(tester.element(find.byType(ConversationsScreen).first)), lessThanOrEqualTo(face.top));
    expect(_key('profile-bubble-mode-online'), findsOneWidget);
    expect(find.descendant(of: _key('profile-panel-name'), matching: find.textContaining('Matt Wilson')), findsWidgets);
    expect(tester.getRect(_key('profile-panel-name')).right, lessThan(tester.getRect(_key('rail-settings')).left), reason: 'a long name is cut short before Settings');
    // No word for how you are shown: the mark on the face says it (Matt, 2026-12-10: "don't show the \"online\" text").
    expect(_key('profile-panel-mode'), findsNothing);
    expect(find.text('Online'), findsNothing);
    // Settings is the circle at its end, a step in from it, and only there: no face and no Settings left at the rail's
    // foot.
    final settings = tester.getRect(_key('rail-settings'));
    expect(settings.right, closeTo(panel.right - 15, 4));
    // A little room inside the bar above and below it (Matt, 2026-12-10: "add just a bit of padding inside the bar").
    expect(settings.top - panel.top, greaterThanOrEqualTo(4));
    expect(panel.bottom - settings.bottom, greaterThanOrEqualTo(4));
    expect(_key('rail-settings'), findsOneWidget);
    expect(_key('rail-profile'), findsOneWidget);
    expect(find.descendant(of: _key('shell-rail'), matching: _key('rail-settings')), findsNothing);
    // No nameplate worn: the name in plain words.
    expect(find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('profile-panel-plate')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // The name on the nameplate itself, just after the face, crisp on the panel's tone (Matt, 2026-12-10: "show the name
  // inside the nametag frame and adjust the frame to be more to the left, it's also showing behind a gradient which I
  // don't like").
  testWidgets('your name is on the nameplate you wear, just after the face, with no fade', (tester) async {
    await frame(tester, wearing: const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink'));
    final plate = _key('profile-panel-plate-galaxy-5-prismatic-uplink');
    expect(plate, findsOneWidget);
    expect(tester.widget<NameTag>(plate).name, 'Matt');
    expect(find.descendant(of: _key('profile-panel-name'), matching: plate), findsOneWidget);
    final face = tester.getRect(_key('profile-bubble-face')), at = tester.getRect(plate);
    expect(at.left, greaterThan(face.right - 1));
    expect(at.left, lessThan(face.right + 24), reason: 'right after the face, not pushed to the end');
    expect(find.descendant(of: _key('shell-profile-panel'), matching: find.byType(ShaderMask)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('its Settings button opens Settings, and wears its count', (tester) async {
    await frame(tester);
    expect(tester.widget<NavRing>(_key('rail-settings')).shown, isFalse);
    await tester.tap(_key('rail-settings'));
    await settle(tester);
    expect(tester.widget<NavRing>(_key('rail-settings')).shown, isTrue);
    expect(find.text('Search settings'), findsOneWidget);
  });

  // Matt, 2026-12-10: "remove the hover effects profile and make the settings button a circle".
  testWidgets('the pointer on your face or name changes nothing, and Settings is round', (tester) async {
    await frame(tester);
    BoxDecoration? ringOf() => tester
        .widgetList<Container>(find.descendant(of: _key('rail-settings'), matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.border != null);
    final ring = ringOf()!;
    final size = tester.getSize(_key('rail-settings'));
    expect((ring.borderRadius! as BorderRadius).topLeft.x, greaterThanOrEqualTo(size.width / 2), reason: 'a circle, not a square');
    Iterable<Object?> panelPaint() => [
          for (final c in tester.widgetList<Container>(find.descendant(of: _key('rail-profile'), matching: find.byType(Container)))) c.decoration,
          for (final a in tester.widgetList<AnimatedScale>(find.descendant(of: _key('rail-profile'), matching: find.byType(AnimatedScale)))) a.scale,
        ];
    final before = panelPaint().toList();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    for (final at in ['profile-panel-name', 'profile-bubble-face']) {
      await mouse.moveTo(tester.getCenter(_key(at)));
      await tester.pumpAndSettle();
      expect(panelPaint().toList(), before, reason: 'nothing lights or grows with the pointer on $at');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a press on the face or the name hangs your card above the panel', (tester) async {
    await frame(tester);
    expect(_key('profile-peek-name'), findsNothing);
    await tester.tap(_key('profile-panel-name'));
    await settle(tester);
    expect(_key('profile-peek-name'), findsOneWidget);
    expect(tester.getRect(_key('profile-peek-status')).bottom, lessThan(tester.getRect(_key('profile-panel')).top));
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    expect(_key('profile-peek-name'), findsNothing);
  });

  testWidgets('the lists leave the panel room at their foot', (tester) async {
    await frame(tester);
    final scope = tester.element(find.byType(ConversationsScreen).first);
    expect(AppShell.pillRoom(scope), greaterThanOrEqualTo(tester.getSize(_key('profile-panel')).height));
  });

  // What scrolls behind the panel fades out under it, in the rail's tone and the list's (Matt, 2026-12-10: "Add a
  // gradient overlay beneath the profile banner at the bottom of the sidebar so that content behind it is faded behind
  // it instead of the content being full brightness and blending in to the profile").
  testWidgets('under the panel the rail and the list fade out, each in its own tone', (tester) async {
    await frame(tester);
    final panel = tester.getRect(_key('profile-panel')), face = tester.getRect(_key('profile-bubble-face'));
    final rail = tester.getRect(_key('shell-rail')), side = tester.getRect(_key('shell-side'));
    final railFade = tester.getRect(_key('shell-profile-fade-rail')), sideFade = tester.getRect(_key('shell-profile-fade-side'));
    expect(railFade.left, rail.left);
    expect(railFade.right, rail.right);
    expect(sideFade.left, side.left, reason: 'the line between the rail and the list left showing');
    expect(sideFade.right, side.right);
    for (final fade in [railFade, sideFade]) {
      expect(fade.bottom, side.bottom, reason: 'down to the window\'s foot');
      expect(fade.top, lessThan(face.top - 16), reason: 'beginning above the panel, so what nears it fades');
    }
    expect(panel.right, lessThan(sideFade.right));
    // Laid under the panel, and no press is taken from what is behind it.
    for (final fade in ['shell-profile-fade-rail', 'shell-profile-fade-side']) {
      expect(find.descendant(of: _key(fade), matching: find.byType(IgnorePointer)), findsWidgets);
    }
    // At the list's end what is last stands clear of the fade: only what scrolls on fades.
    expect(side.bottom - AppShell.pillRoom(tester.element(find.byType(ConversationsScreen).first)), lessThanOrEqualTo(sideFade.top + 0.5));
    final order = tester.allElements.map((e) => e.widget.key).whereType<ValueKey<String>>().map((k) => k.value).toList();
    expect(order.indexOf('shell-profile-fade-side'), lessThan(order.indexOf('shell-profile-panel')));
    expect(tester.takeException(), isNull);
  });

  // Right to left (ar, fa, he, ur): the face hangs out past the panel's right edge, Settings at its left end.
  testWidgets('right to left: the face out past the right edge, Settings at the left end', (tester) async {
    await frame(tester, direction: TextDirection.rtl);
    final panel = tester.getRect(_key('profile-panel'));
    final face = tester.getRect(_key('profile-bubble-face')), settings = tester.getRect(_key('rail-settings'));
    expect(face.right, greaterThan(panel.right));
    expect(face.right, lessThanOrEqualTo(tester.view.physicalSize.width / tester.view.devicePixelRatio - 6));
    expect(settings.left, closeTo(panel.left + 15, 4));
    expect(settings.right, lessThan(tester.getRect(_key('profile-panel-name')).left));
    expect(tester.takeException(), isNull);
  });

  // A picture of a list and a rail full to the panel: what is behind it fades out under it.
  testWidgets('pictures: the panel over a full list (dark)', (tester) async {
    // Each dated in a year gone, drawn the same whatever today is.
    ListPhone([
      for (var i = 1; i <= 14; i++) {...ListPhone.conversation(i, '+1555123${'$i'.padLeft(4, '0')}', 'Message $i', name: 'Person $i'), 'date': DateTime(2020, 1, 20 - i).millisecondsSinceEpoch},
    ]).install();
    NameTag.debugTime = 0;
    addTearDown(() => NameTag.debugTime = null);
    await frame(tester, size: const Size(760, 520), dark: true, circles: 10);
    // Partway down, rows and circles under the panel.
    await tester.drag(find.descendant(of: _key('shell-side'), matching: find.byType(Scrollable)).first, const Offset(0, -90));
    await tester.drag(circlesList, const Offset(0, -90));
    await tester.pumpAndSettle();
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-panel-dark-full.png'));
  });

  // Pictures of the window's bottom left with the panel: light, dark, a nameplate worn, and right to left.
  for (final (name, dark, rtl, plate) in [('light', false, false, false), ('dark', true, false, false), ('dark-plate', true, false, true), ('light-rtl', false, true, false)]) {
    testWidgets('pictures: the panel ($name)', (tester) async {
      // No conversation, whose time would be today's, and the plate still at one moment.
      ListPhone([]).install();
      NameTag.debugTime = 0;
      addTearDown(() => NameTag.debugTime = null);
      await frame(tester, size: const Size(760, 520), dark: dark, direction: rtl ? TextDirection.rtl : null, wearing: plate ? const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink') : null);
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-panel-$name.png'));
    });
  }
}
