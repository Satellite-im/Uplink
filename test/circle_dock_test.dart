import 'dart:async';

import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/circles/circle_screen.dart' show showCircleMenu;
import 'package:ghost_messaging/ui/circles/circle_settings.dart';
import 'package:ghost_messaging/ui/settings.dart' show SettingsScreen;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys, NetCrypto;
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent, KeysSigner;
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/ui/circles/members_drawer.dart';
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/composer_box.dart';
import 'package:ghost_messaging/ui/contacts.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/circles/circle_dock.dart';
import 'package:ghost_messaging/ui/nav_bar.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/split_handle.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind, VoiceChannel, VoiceRoute;
import 'package:glacier/glacier.dart' show GlacierContext;

import 'support/list_harness.dart';

/// The dock inside a circle (Matt, 2026-11-17: "add a 'home' button on the dock while on the space and transform all
/// the icons inside the dock to be related to the circle instead of the whole app"), its members in a drawer with Add
/// people at its top ("the member list should show up as a drawer like the add user, it should include a button to
/// switch to add user at the top"), and the room under the composer matching the room under the dock ("the space below
/// the navbar and the space below the composer input should be the same").
Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

final _circle = Circle(
  seed: '7' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '7a' * 32, name: 'General', kind: SpaceKind.text),
    CircleSpace(seed: '7b' * 32, name: 'Lounge', order: 1),
  ]),
);

Finder _ring(String id) => find.byKey(ValueKey('nav-$id'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  setUp(() => ListPhone([ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen')]).install());
  tearDown(() async {
    await Circles.instance.clear();
  });

  for (final (name, size) in [('a phone', const Size(412, 892)), ('a wide window', const Size(900, 832))]) {
    testWidgets('on $name the dock is the circle\'s while it is open, and Home takes it back to the main layout', (tester) async {
      Circles.instance.join(_circle);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: size);
      expect(_ring('messages'), findsOneWidget);
      expect(_ring('home'), findsNothing);

      AppShellState.live!.openCircle(_circle);
      await settle(tester);
      // The circle's rings, and none of the app's: Home, its spaces, its members, its settings. Not its owner here, so
      // no New space.
      for (final id in ['home', 'circle-spaces', 'circle-members', 'circle-settings']) {
        expect(_ring(id), findsOneWidget, reason: id);
      }
      for (final id in ['new', 'messages', 'contacts', 'archive', 'settings', 'circle-new']) {
        expect(_ring(id), findsNothing, reason: id);
      }

      await tester.tap(_ring('home'));
      await settle(tester);
      expect(AppShellState.live!.circleOpen, isFalse);
      expect(_ring('home'), findsNothing);
      expect(_ring('messages'), findsOneWidget);
      expect(find.text('Lounge'), findsNothing, reason: 'the circle\'s list is gone from the list\'s place');
      expect(tester.takeException(), isNull);
    });
  }

  // Matt, 2026-11-18: "make the settings button in circles dock open the global app settings, to manage settings in a
  // given circle we shoould click the circle name and chevron in the top of the sidebar and replace "about this circle"
  // with "Circle Settings"".
  testWidgets('the dock\'s Settings is the app\'s; the circle\'s are in its menu, over the whole window', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: const Size(900, 832));
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    await tester.tap(_ring('circle-settings'));
    await settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget, reason: 'the app\'s own Settings');
    expect(find.byType(CircleSettingsPage), findsNothing);
    // Its back arrow (Matt, 2026-11-18: "add a back arrow to the settings page") takes it away, back to the circle.
    await tester.tap(find.descendant(of: find.byType(SettingsScreen), matching: find.byWidgetPredicate((w) => w is IconTap && w.label == 'Back')).first);
    await settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(AppShellState.live!.circleOpen, isTrue);
    AppShellState.live!.home();
    await settle(tester);
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    showCircleMenu(tester.element(find.byType(AppShell)), _circle);
    await settle(tester);
    expect(find.text('About this circle'), findsNothing);
    await tester.tap(find.text('Circle settings'));
    await settle(tester);
    // Over the whole window, its sidebar beside the section (Matt, 2026-11-17: "a full screen sidebar and main page").
    expect(find.byType(CircleSettingsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-settings-sidebar')), findsOneWidget);
    expect(tester.getRect(find.byType(CircleSettingsPage)).width, 900, reason: 'the whole window, not the pane');
    // A member is shown only what they may change (GMFB-120): not Roles; Leave circle always.
    expect(find.byKey(const ValueKey('circle-settings-tab-roles')), findsNothing);
    expect(find.byKey(const ValueKey('circle-leave')), findsOneWidget);
    // Closed, the circle is as it was.
    await tester.tap(find.byKey(const ValueKey('circle-settings-close')));
    await settle(tester);
    expect(find.byType(CircleSettingsPage), findsNothing);
    expect(AppShellState.live!.circleOpen, isTrue);
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-11-17: "replace the circle icon with the home page, hide the settings cog that's outside of the navbar
  // remove the users icon from the header as well find some other icon to fill the missing space".
  testWidgets('the header holds only Add people, and the dock leads with Home, Invite in the face\'s room', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name));
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    expect(find.byKey(const ValueKey('circle-invite')), findsNothing, reason: 'Add people is in the Members drawer');
    expect(find.byKey(const ValueKey('circle-header-settings')), findsNothing, reason: 'the dock has Settings');
    expect(find.byKey(const ValueKey('nav-head')), findsNothing, reason: 'no face at the dock\'s head');
    final items = tester.widget<NavPill>(find.byKey(const ValueKey('circle-dock'))).items;
    expect([for (final i in items) i.id].first, CircleDock.home);
    expect([for (final i in items) i.id], isNot(contains(CircleDock.invite)));
  });

  testWidgets('from a circle, Home then a ring of the app\'s dock: that place in the main layout, nothing of the circle\'s', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: const Size(900, 832));
    final shell = AppShellState.live!;
    // A space of the circle open beside its list, then Home and Contacts: the contacts in the pane, nothing of the
    // circle's anywhere.
    shell.openCircle(_circle);
    await settle(tester);
    expect(find.text('Lounge'), findsWidgets);
    await tester.tap(_ring('home'));
    await settle(tester);
    await tester.tap(_ring('contacts'));
    await settle(tester);
    expect(find.byType(ContactsScreen), findsOneWidget);
    expect(shell.circleOpen, isFalse);
    expect(find.text('Lounge'), findsNothing);
  });

  // Matt, 2026-11-23: "add a \"mark as read\" to the context menu for circles".
  testWidgets('a circle\'s menu has Mark as read: every space in it is read, and its unread count is gone', (tester) async {
    Circles.instance.join(_circle);
    final mine = NetKeys.generate();
    final now = DateTime.now().millisecondsSinceEpoch;
    final v = Voice.instance;
    v.clearRead();
    for (final (i, c) in _circle.channels.indexed) {
      final store = MemoryHangoutStore()
        ..keepRoster(c.chatRoom, Roster.first(c.owner, kind: SpaceKind.text))
        ..keepMessages(c.chatRoom, [HangoutMessage(id: 'm$i', from: 'a', name: 'Maya Chen', text: 'Anyone up?', at: now - 60000 + i)]);
      v.putHangout(HangoutRoom(channel: c, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: store));
    }
    addTearDown(() {
      v.clearHangouts();
      v.clearRead();
    });
    expect(Circles.instance.unread(_circle), 2, reason: 'one in each of its two spaces');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), AppState(), size: const Size(900, 832));
    showCircleMenu(tester.element(find.byType(AppShell)), _circle);
    await settle(tester);
    await tester.tap(find.text('Mark as read'));
    await settle(tester);
    expect(Circles.instance.unread(_circle), 0);
    for (final c in _circle.channels) {
      expect(v.unreadIn(c), 0);
    }
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-11-29: "make sure the users list opens in an aside instead of a modal drawer". A Galaxy Z Fold 8 opened
  // out (2448 by 1848 at 420 dpi: 933 by 704) has the list and the chat side by side but no room for the members as a
  // third column (Matt, 2026-12-07: "on the galaxy fold 8 the members list shouldn't show when unfolded it's still too
  // narrow of a screen for three panels"): they are behind the members button and open over the page, as on a phone.
  for (final (name, size, shot) in [
    ('a phone', const Size(412, 892), 'phone'),
    ('a Galaxy Z Fold 8 opened out, on its side', const Size(933, 704), 'fold'),
    ('a Galaxy Z Fold 8 opened out, upright', const Size(704, 933), 'fold-upright'),
    ('a wide window', const Size(1100, 832), 'wide'),
  ]) {
    testWidgets('Members opens the circle\'s people in an aside at the window\'s end, not a drawer, on $name; Members again or its close button puts it away', (tester) async {
      Circles.instance.join(_circle);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: size);
      // Beside the chat only where the window has room for three columns.
      final wide = size.width >= AppShell.membersBesideAt;
      Circles.instance.noteSeen(Circles.instance.bySeed(_circle.seed)!, {'a1' * 33: 'Maya Chen', 'b2' * 33: 'Sam Rivera'});
      AppShellState.live!.openCircle(_circle);
      await settle(tester);
      // On a wide window it opens with its members beside it (GMFB-125); put away here, to open by its button.
      expect(find.byType(CircleMembersAside), wide ? findsOneWidget : findsNothing);
      // The list and the chat side by side wherever the window is wide enough for two, the chat to the window's end
      // where the members are not beside it.
      if (size.width >= AppShell.wideAt) {
        expect(tester.getRect(find.byKey(const ValueKey('shell-pane'))).left, greaterThan(300));
        if (!wide) expect(tester.getRect(find.byKey(const ValueKey('shell-pane'))).right, size.width);
        if (!wide && autoUpdateGoldenFiles) await expectLater(find.byType(AppShell), matchesGoldenFile('shots/circle-members-closed-$shot.png'));
      }
      if (wide) {
        AppShellState.live!.closeCircleMembers();
        await settle(tester);
      }
      await tester.tap(_ring('circle-members'));
      await settle(tester);
      expect(find.byType(MembersDrawer), findsNothing);
      final aside = find.byType(CircleMembersAside);
      expect(aside, findsOneWidget);
      expect(find.byType(CircleMembersList), findsOneWidget);
      expect(AppShellState.live!.circleMembersOpen, _circle.seed);
      // Who this device has seen in it, listed (away, so under Offline).
      expect(find.byType(CircleMemberRow), findsNWidgets(2));
      expect(find.text('OFFLINE — 2'), findsOneWidget);
      // At the window's end, as tall as the window.
      expect(tester.getRect(aside).right, size.width);
      expect(tester.getRect(aside).height, size.height);
      if (wide) {
        // Beside the pane, which gives it its width: nothing dimmed, nothing covered.
        expect(tester.getRect(find.byKey(const ValueKey('shell-pane'))).right, lessThanOrEqualTo(tester.getRect(aside).left));
        expect(find.byKey(const ValueKey('circle-members-scrim')), findsNothing);
      } else {
        expect(tester.getRect(aside).width, lessThan(size.width));
        expect(find.byKey(const ValueKey('circle-members-scrim')), findsOneWidget);
      }
      if (autoUpdateGoldenFiles) await expectLater(find.byType(AppShell), matchesGoldenFile('shots/circle-members-aside-$shot.png'));
      // Add people in its head opens the invite drawer; the aside stays where it is on a wide window.
      await tester.tap(find.byKey(const ValueKey('members-add-people')));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Invite people'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircleMembersAside), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('members-close')));
      await settle(tester);
      expect(find.byType(CircleMembersAside), findsNothing);
      expect(AppShellState.live!.circleMembersOpen, isNull);
      // Open again, and Members again closes it (a wide window), or a touch on the dimmed page does (a phone).
      AppShellState.live!.toggleCircleMembers(_circle);
      await settle(tester);
      expect(find.byType(CircleMembersAside), findsOneWidget);
      if (wide) {
        AppShellState.live!.toggleCircleMembers(_circle);
      } else {
        await tester.tapAt(const Offset(10, 400));
      }
      await settle(tester);
      expect(find.byType(CircleMembersAside), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  // Matt, 2026-12-04: "allow resizing the members list aside like the sidebar".
  testWidgets('the line between the chat and the members is dragged to make them wider or narrower, kept, and put back with a double tap', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    final app = AppState()..set(NavStyle.pref, NavStyle.classic.name);
    await pumpScreen(tester, sheet, const AppShell(), app, size: const Size(1100, 832), platform: 'desktop');
    Circles.instance.noteSeen(Circles.instance.bySeed(_circle.seed)!, {'a1' * 33: 'Maya Chen', 'b2' * 33: 'Sam Rivera'});
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    final aside = find.byType(CircleMembersAside);
    final pane = find.byKey(const ValueKey('shell-pane'));
    final split = find.byKey(const ValueKey('members-split'));
    expect(aside, findsOneWidget);
    expect(split, findsOneWidget);
    // As it is made, the handle on the line between it and the chat.
    final made = tester.getRect(aside).width;
    expect(made, CircleMembersAside.widthOf(tester.element(aside).tokens));
    expect(tester.getCenter(split).dx, closeTo(tester.getRect(aside).left, 1));
    expect(PaneWidth.of(app, 'members'), isNull);
    // Toward the chat it is wider, the chat giving up the room; still at the window's end, and the line went with it.
    await tester.drag(split, const Offset(-60, 0));
    await tester.pump();
    expect(tester.getRect(aside).width, closeTo(made + 60, 1));
    expect(tester.getRect(aside).right, 1100);
    expect(tester.getRect(pane).right, lessThanOrEqualTo(tester.getRect(aside).left));
    expect(tester.getCenter(split).dx, closeTo(tester.getRect(aside).left, 1));
    expect(PaneWidth.of(app, 'members'), closeTo(made + 60, 1));
    // Its names have the room: nobody's is cut short.
    expect(find.text('Maya Chen'), findsOneWidget);
    // The grip shows under the pointer, as the list's does.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(split));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(split) + const Offset(1, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<AnimatedOpacity>(find.descendant(of: split, matching: find.byType(AnimatedOpacity))).opacity, 1);
    if (autoUpdateGoldenFiles) await expectLater(find.byType(AppShell), matchesGoldenFile('shots/circle-members-aside-dragged.png'));
    await mouse.moveTo(const Offset(500, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<AnimatedOpacity>(find.descendant(of: split, matching: find.byType(AnimatedOpacity))).opacity, 0, reason: 'unseen until the pointer is over it');
    // No wider than leaves the chat 360.
    await tester.drag(split, const Offset(-900, 0));
    await tester.pump();
    expect(tester.getRect(pane).width, closeTo(360, 1));
    expect(tester.getRect(aside).right, 1100);
    // No narrower than a name is still read in.
    await tester.drag(split, const Offset(900, 0));
    await tester.pump();
    expect(tester.getRect(aside).width, AppShell.membersLeast);
    expect(PaneWidth.of(app, 'members'), AppShell.membersLeast);
    // Put away and opened again, it is as it was left.
    AppShellState.live!.closeCircleMembers();
    await settle(tester);
    expect(split, findsNothing);
    AppShellState.live!.toggleCircleMembers(_circle);
    await settle(tester);
    expect(tester.getRect(aside).width, AppShell.membersLeast);
    // A double tap on the line: as it was made, and nothing kept.
    await tester.tap(split);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(split);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getRect(aside).width, made);
    expect(PaneWidth.of(app, 'members'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the members\' width kept is theirs when the app opens again; right to left the line is dragged the other way; over a phone\'s page there is no line', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    final app = AppState()..set(NavStyle.pref, NavStyle.classic.name);
    PaneWidth.keep(app, 'members', 320);
    // Arabic, Hebrew, Persian and Urdu draw the app mirrored (lib/l10n/words.dart): the members are at the window's left.
    await pumpScreen(tester, sheet, const Directionality(textDirection: TextDirection.rtl, child: AppShell()), app, size: const Size(1100, 832), platform: 'desktop');
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    final aside = find.byType(CircleMembersAside);
    final split = find.byKey(const ValueKey('members-split'));
    expect(tester.getRect(aside).left, 0);
    expect(tester.getRect(aside).width, 320);
    expect(tester.getCenter(split).dx, closeTo(320, 1));
    // Toward the chat, which is to the right here, is still wider.
    await tester.drag(split, const Offset(30, 0));
    await tester.pump();
    expect(tester.getRect(aside).width, closeTo(350, 1));
    expect(tester.getCenter(split).dx, closeTo(350, 1));
    await tester.drag(split, const Offset(-100, 0));
    await tester.pump();
    expect(tester.getRect(aside).width, closeTo(250, 1));
    expect(PaneWidth.of(app, 'members'), closeTo(250, 1));

    // A phone: the aside is over the page's end, as wide as it is made whatever was dragged on a computer.
    await pumpScreen(tester, sheet, const AppShell(key: ValueKey('phone')), app, size: const Size(412, 892));
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    AppShellState.live!.toggleCircleMembers(_circle);
    await settle(tester);
    expect(aside, findsOneWidget);
    expect(split, findsNothing);
    final t = tester.element(aside).tokens;
    expect(tester.getRect(aside).width, CircleMembersAside.widthOf(t) + t.space(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('every Members button is the one aside: the space\'s own opens it and the dock\'s closes it, and the other way round', (tester) async {
    Circles.instance.join(_circle);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: const Size(1100, 832));
    AppShellState.live!.openCircle(_circle);
    await settle(tester);
    AppShellState.live!.closeCircleMembers();
    await settle(tester);
    // What Members in a space's header does (showSpaceMembers), for a space of this circle, inside the app's frame.
    final mine = NetKeys.generate();
    final channel = Circles.instance.bySeed(_circle.seed)!.channels.first;
    final room = HangoutRoom(channel: channel, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: MemoryHangoutStore());
    final inside = AppShellState.live!.context;
    unawaited(showSpaceMembers(inside, room));
    await settle(tester);
    expect(find.byType(MembersDrawer), findsNothing, reason: 'not the drawer it used to open');
    expect(find.byType(CircleMembersAside), findsOneWidget);
    await tester.tap(_ring('circle-members'));
    await settle(tester);
    expect(find.byType(CircleMembersAside), findsNothing, reason: 'the dock\'s Members closes what the space\'s opened');
    await tester.tap(_ring('circle-members'));
    await settle(tester);
    expect(find.byType(CircleMembersAside), findsOneWidget);
    unawaited(showSpaceMembers(inside, room));
    await settle(tester);
    expect(find.byType(CircleMembersAside), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a circle\'s space has Members where the shield was, listing the circle\'s people in it (Matt, 2026-11-20: "remove the shield icon for the quick space settings, instead show a members icon there")', (tester) async {
    final mine = NetKeys.generate();
    Circles.instance.join(_circle);
    Circles.instance.noteSeen(_circle, {'cccccccccccccccccccccccccccccccc': 'Cara Diaz'});
    final c = _circle.channelOf(_circle.manifest.spaces.first);
    final store = MemoryHangoutStore()..keepRoster(c.chatRoom, Roster.first(c.owner, kind: SpaceKind.text));
    final room = HangoutRoom(channel: c, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: store);
    Voice.instance.putHangout(room);
    addTearDown(Voice.instance.clearHangouts);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, HangoutScreen(channel: c), AppState());
    expect(find.bySemanticsLabel('Space settings'), findsNothing, reason: 'no shield in a circle\'s space');
    expect(find.byKey(const ValueKey('space-members')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('space-members')));
    await settle(tester);
    expect(find.byType(SpaceMembers), findsOneWidget);
    expect(find.textContaining('Cara Diaz', findRichText: true), findsWidgets, reason: 'a member of the circle, though not yet in the space');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a space\'s Members opens the drawer, and Add people switches it to the space\'s invite drawer', (tester) async {
    final mine = NetKeys.generate();
    final c = VoiceChannel.make('Book club', owner: NetCrypto.hex(mine.public), kind: SpaceKind.text);
    final store = MemoryHangoutStore()..keepRoster(c.chatRoom, Roster.first(c.owner, kind: SpaceKind.text));
    final room = HangoutRoom(channel: c, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: store);
    Voice.instance.putHangout(room);
    addTearDown(Voice.instance.clearHangouts);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, HangoutScreen(channel: c), AppState());
    await tester.tap(find.byKey(const ValueKey('space-members')));
    await settle(tester);
    expect(find.byType(MembersDrawer), findsOneWidget);
    expect(find.byType(SpaceMembers), findsOneWidget);
    expect(find.byType(HangoutChat), findsOneWidget, reason: 'the chat stays where it was, under the drawer');
    await tester.tap(find.byKey(const ValueKey('members-add-people')));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(MembersDrawer), findsNothing);
    expect(find.text('Invite people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('someone a space does not let invite sees Add people greyed in its members drawer', (tester) async {
    final owner = NetKeys.generate(), mine = NetKeys.generate();
    final c = VoiceChannel.make('Book club', owner: NetCrypto.hex(owner.public));
    final store = MemoryHangoutStore()
      ..keepRoster(c.chatRoom, Roster.first(c.owner).next(roles: [...Role.defaults, const Role(id: 'listener', name: 'Listener', rank: 5, perms: {Perm.speak, Perm.chat})], newcomer: 'listener'));
    final room = HangoutRoom(channel: c, route: _NoRoute(mine.id), name: 'Me', signer: KeysSigner(mine), store: store);
    expect(room.can(Perm.invite), isFalse);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Builder(builder: (context) => GestureDetector(onTap: () => showSpaceMembers(context, room), child: const ColoredBox(color: Color(0xFFFFFFFF)))), AppState());
    await tester.tapAt(const Offset(200, 200));
    await settle(tester);
    expect(find.byKey(const ValueKey('members-add-people')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('members-add-people')));
    await settle(tester);
    expect(find.byType(MembersDrawer), findsOneWidget, reason: 'greyed: nothing happens');
    expect(find.text('Invite people'), findsNothing);
  });

  // Matt, 2026-11-17: "the space below the navbar and the space below the composer input should be the same increase
  // the space below the composer bar just a bit". Measured from the screen's foot: the dock's lowest edge over the
  // list on a phone, and the composer's box in a conversation, with the bar a phone keeps at its foot.
  testWidgets('the composer stands as far above the screen\'s foot as the dock does', (tester) async {
    final sheet = await loadSheet(tester);
    tester.view.padding = const FakeViewPadding(top: 48, bottom: 32);
    addTearDown(tester.view.reset);
    await pumpScreen(tester, sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name));
    final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final pill = tester.getRect(find.descendant(of: find.byType(NavPill), matching: find.byType(ClipRRect)).first);
    final dockGap = screen - pill.bottom;

    await pumpScreen(tester, sheet, const ThreadScreen(thread: 1, people: [Person(address: '+15551230001', name: 'Maya Chen')]), AppState());
    final box = tester.getRect(find.byType(ComposerBox));
    final composerGap = screen - box.bottom;
    // 25 and 34 points before (2026-11-17); the same since.
    expect(composerGap, moreOrLessEquals(dockGap, epsilon: 0.5), reason: 'composer $composerGap above the foot, the dock $dockGap');
  });
}

/// A relay that is never reached: the room is drawn from its store alone.
class _NoRoute implements VoiceRoute {
  _NoRoute(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}
