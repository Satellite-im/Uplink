import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

  testWidgets('New and Contacts are under the circles, in the part that scrolls, and scroll with them', (tester) async {
    await frame(tester, size: const Size(1000, 520), circles: 10);
    // Ten circles fill the rail: New and Contacts are past them, out of sight until the rail is scrolled.
    expect(_key('rail-contacts').hitTestable(), findsNothing);
    await tester.dragUntilVisible(_key('rail-contacts'), circlesList, const Offset(0, -120));
    await tester.pumpAndSettle();
    for (final ring in ['rail-new', 'rail-contacts']) {
      expect(find.descendant(of: circlesList, matching: _key(ring)), findsOneWidget, reason: '$ring scrolls with the circles');
    }
    // No circle's plus beside New's: New's plus starts a circle or joins one too.
    expect(_key('rail-add-circle'), findsNothing);
    // Under the last circle, New and then Contacts.
    final last = tester.getRect(_key('rail-circle-${_circle(9).seed}'));
    final plus = tester.getRect(_key('rail-new')), friends = tester.getRect(_key('rail-contacts'));
    expect(plus.top, greaterThan(last.bottom - 1));
    expect(friends.top, greaterThan(plus.bottom - 1));
    // Scrolled to the end, Contacts is clear of the panel over the rail's foot.
    await tester.drag(circlesList, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('rail-contacts')).bottom, lessThanOrEqualTo(tester.getRect(_key('profile-panel')).top));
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
    // Settings is the square at its end, and only there: no face and no Settings left at the rail's foot.
    final settings = tester.getRect(_key('rail-settings'));
    expect(settings.right, closeTo(panel.right - 8, 4));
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

  // Right to left (ar, fa, he, ur): the face hangs out past the panel's right edge, Settings at its left end.
  testWidgets('right to left: the face out past the right edge, Settings at the left end', (tester) async {
    await frame(tester, direction: TextDirection.rtl);
    final panel = tester.getRect(_key('profile-panel'));
    final face = tester.getRect(_key('profile-bubble-face')), settings = tester.getRect(_key('rail-settings'));
    expect(face.right, greaterThan(panel.right));
    expect(face.right, lessThanOrEqualTo(tester.view.physicalSize.width / tester.view.devicePixelRatio - 6));
    expect(settings.left, closeTo(panel.left + 8, 4));
    expect(settings.right, lessThan(tester.getRect(_key('profile-panel-name')).left));
    expect(tester.takeException(), isNull);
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
