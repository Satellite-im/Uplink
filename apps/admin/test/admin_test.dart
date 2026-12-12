import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/ui/account_screens.dart' show SignInScreen;
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';
import 'package:uplink_admin/admin_model.dart';
import 'package:uplink_admin/sdk_keep_io.dart';
import 'package:uplink_admin/sdk_spaces.dart';
import 'package:uplink_admin/ui/admin_home.dart';
import 'package:uplink_admin/ui/admin_notice.dart';
import 'package:uplink_admin/ui/blueprint.dart' show BlueprintGround, adminAttrs, installAdminLook;
import 'package:uplink_admin/ui/pane_frame.dart' show embedSnippet;
import 'package:uplink_admin/ui/sdk_pane.dart';
import 'package:uplink_admin/ui/admin_welcome.dart' show AdminFramedPage;

/// Uplink Admin over made-up circles: which circles it looks after, the overview's counts, finding people, kicking,
/// banning in one circle and in every one, unbanning, a circle's own settings drawn inside it, and adding a space
/// made with the SDK. Pictures of each page, light and dark: run with --update-goldens and they are written to
/// test/shots/admin-*.png.

Future<void> _fonts() async {
  Future<void> family(String name, String file) async {
    final loader = FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await loader.load();
  }

  await family('Inter Variable', 'assets/fonts/InterVariable-latin.ttf');
  await family('JetBrains Mono Variable', 'assets/fonts/JetBrainsMonoVariable-latin.ttf');
  await family('Ghost Emoji Noto', 'assets/emoji/NotoColor.ttf');
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> until(WidgetTester tester, bool Function() ok) async {
  for (var i = 0; i < 100 && !ok(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<CircleManifest> _sign(CircleManifest m, NetKeys k) => m.signedBy(k.id, k.public, (b) async => NetCrypto.sign(k, b));

/// This account, and the circles it is in: two it owns (Book Club, Night Owls), one where it was made an admin (Film
/// Night) and one it is only a member of (Runners), which the admin leaves out.
class _Cast {
  // Fixed keys, so the pictures come out the same each time.
  final me = NetKeys.fromScalar(List.filled(32, 1)), other = NetKeys.fromScalar(List.filled(32, 2)), maya = NetKeys.fromScalar(List.filled(32, 3));
  final theo = 'f2a7c1d9e0b34f5a8c6d7e8f9a0b1c2d', sam = 'a39e5b7c1d2f4e6a8b0c9d1e2f3a4b5c', riley = 'c71d2e3f4a5b6c7d8e9f0a1b2c3d4e5f', jo = 'd84e5f6a7b8c9d0e1f2a3b4c5d6e7f80';

  Future<Circle> circle(String name, {required NetKeys owner, String hue = 'coral', String icon = 'book', Set<String> removed = const {}, bool grantMe = false, int spaces = 2}) async {
    final ownerKey = NetCrypto.hex(owner.public);
    final grants = <String, String>{
      if (owner != maya) maya.id: NetCrypto.hex(NetCrypto.sign(owner, CircleManifest.grantMessage(ownerKey, maya.id))),
      if (grantMe) me.id: NetCrypto.hex(NetCrypto.sign(owner, CircleManifest.grantMessage(ownerKey, me.id))),
    };
    final base = CircleManifest(
      owner: ownerKey,
      version: 1,
      name: name,
      hue: hue,
      icon: icon,
      spaces: [CircleSpace.make('General', kind: SpaceKind.text), if (spaces > 1) CircleSpace.make('Lounge', order: 1)],
      adminGrants: grants,
    );
    final mods = CircleRole.make('Moderators', hue: 'green', perms: {CirclePerm.invite, CirclePerm.write, CirclePerm.voice});
    var m = base.next(extra: base.withRoles(roles: [mods], assignments: {theo: [mods.id]}));
    for (final id in removed) {
      m = m.next(extra: m.withRemoved(id));
    }
    return Circle(seed: NetCrypto.hex(NetCrypto.sha256(name.codeUnits)), owner: ownerKey, manifest: await _sign(m, owner), mine: owner == me);
  }
}

void main() {
  late TokenSheet sheet;
  setUpAll(_fonts);
  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  /// The cast's circles joined here, this install signing as the cast's account.
  Future<Map<String, Circle>> join(WidgetTester tester, _Cast cast) async {
    sheet = installAdminLook((await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!);
    installSettingsStyles(sheet);
    final circles = <String, Circle>{
      'book': (await tester.runAsync(() => cast.circle('Book Club', owner: cast.me, removed: {cast.jo})))!,
      'owls': (await tester.runAsync(() => cast.circle('Night Owls', owner: cast.me, hue: 'violet', icon: 'moon', spaces: 1)))!,
      'film': (await tester.runAsync(() => cast.circle('Film Night', owner: cast.other, hue: 'amber', icon: 'film', grantMe: true)))!,
      'run': (await tester.runAsync(() => cast.circle('Runners', owner: cast.other, hue: 'green', icon: 'zap')))!,
    };
    Circles.instance.signerOverride = KeysSigner(cast.me);
    for (final c in circles.values) {
      Circles.instance.join(c);
    }
    final names = {cast.maya.id: 'Maya Chen', cast.theo: 'Theo Park', cast.sam: 'Sam Rivera', cast.riley: 'Riley', cast.jo: 'Jo Banner'};
    Circles.instance.noteSeen(circles['book']!, names);
    Circles.instance.noteSeen(circles['owls']!, {cast.sam: 'Sam Rivera', cast.riley: 'Riley'});
    Circles.instance.noteSeen(circles['film']!, {cast.sam: 'Sam Rivera', cast.maya.id: 'Maya Chen'});
    addTearDown(() async {
      Circles.instance.signerOverride = null;
      await Circles.instance.clear();
    });
    return {for (final e in circles.entries) e.key: Circles.instance.bySeed(e.value.seed)!};
  }

  Future<void> pump(WidgetTester tester, Widget page, {Size size = const Size(1320, 860), bool dark = false}) async {
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final state = AppState()..setTheme(dark ? 'dark' : 'light');
    await tester.pumpWidget(AppScope(
      state: state,
      child: WidgetsApp(
        key: ValueKey('app-$dark'),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        builder: (context, child) => GlacierTheme(
          sheet: sheet,
          attrs: adminAttrs(state),
          typography: ghostTypography('noto'),
          child: InkOverrides(child: GlacierToastProvider(child: child!)),
        ),
        home: page,
      ),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle(tester);
  }

  AdminHomeState home(WidgetTester tester) => tester.state<AdminHomeState>(find.byType(AdminHome));

  testWidgets('looks after the circles it owns or was made an admin of, and not one it is only in', (tester) async {
    final cast = _Cast();
    final c = await join(tester, cast);
    expect([for (final x in managedCircles()) x.name], ['Book Club', 'Film Night', 'Night Owls']);
    await pump(tester, const AdminHome());
    for (final k in ['book', 'owls', 'film']) {
      expect(find.byKey(ValueKey('admin-place-circle-${c[k]!.seed}')), findsOneWidget);
    }
    expect(find.byKey(ValueKey('admin-place-circle-${c['run']!.seed}')), findsNothing);
    // The overview's counts: three circles, five spaces, the people seen in them, the one banned.
    // (A stat's caption comes first, its figure second.)
    Text stat(String key) => tester.widget<Text>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text)).at(1));
    expect(stat('admin-stat-circles').data, '3');
    expect(stat('admin-stat-spaces').data, '5');
    expect(stat('admin-stat-banned').data, '1');
    expect(stat('admin-stat-people').data, '6', reason: 'Maya, Theo, Sam, Riley, Jo (banned) and Film Night\'s owner, each once');
    // Who is banned is listed beside the tables, with where from.
    expect(find.descendant(of: find.byKey(const ValueKey('admin-banned-list')), matching: find.text('Book Club')), findsOneWidget);
    for (final dark in [true]) {
      await pump(tester, const AdminHome(), dark: dark);
      await expectLater(find.byType(AdminHome), matchesGoldenFile('shots/admin-overview-${dark ? 'dark' : 'light'}.png'));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('people: found by name, kicked and banned in a circle, banned from every one at once, and let back', (tester) async {
    final cast = _Cast();
    final c = await join(tester, cast);
    await pump(tester, const AdminHome());
    await tap(tester, find.byKey(const ValueKey('admin-place-people')));
    expect(find.byKey(ValueKey('admin-person-row-${cast.theo}')), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('admin-people-find')), matching: find.byType(EditableText)), 'sam');
    await settle(tester);
    expect(find.byKey(ValueKey('admin-person-row-${cast.theo}')), findsNothing);
    expect(find.byKey(ValueKey('admin-person-row-${cast.sam}')), findsOneWidget);

    // Sam is in all three: banned from them all at once.
    await tap(tester, find.byKey(ValueKey('admin-person-row-${cast.sam}')));
    expect(find.byKey(const ValueKey('admin-ban-everywhere')), findsOneWidget);
    for (final dark in [true]) {
      if (dark) await pump(tester, const AdminHome(), dark: true);
      if (dark) {
        await tap(tester, find.byKey(const ValueKey('admin-place-people')));
        await tap(tester, find.byKey(ValueKey('admin-person-row-${cast.sam}')));
      }
      await expectLater(find.byType(AdminHome), matchesGoldenFile('shots/admin-people-${dark ? 'dark' : 'light'}.png'));
    }
    await tap(tester, find.byKey(const ValueKey('admin-ban-everywhere')));
    await tap(tester, find.text('Ban from 3 circles'));
    bool out(String k, String id) => Circles.instance.bySeed(c[k]!.seed)!.manifest.removed.contains(id);
    await until(tester, () => out('book', cast.sam) && out('owls', cast.sam) && out('film', cast.sam));
    expect([out('book', cast.sam), out('owls', cast.sam), out('film', cast.sam)], [true, true, true]);
    expect(out('run', cast.sam), isFalse, reason: 'a circle not looked after here is left alone');

    // Let back into Night Owls only.
    await settle(tester);
    await tap(tester, find.byKey(ValueKey('admin-unban-${c['owls']!.seed}')));
    await until(tester, () => !out('owls', cast.sam));
    expect(out('owls', cast.sam), isFalse);
    expect(out('book', cast.sam), isTrue);

    // Riley: kicked out of Book Club, then banned from Night Owls alone.
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('admin-people-find')), matching: find.byType(EditableText)), '');
    await settle(tester);
    await tap(tester, find.byKey(ValueKey('admin-person-row-${cast.riley}')));
    await tap(tester, find.byKey(ValueKey('admin-kick-${c['book']!.seed}')));
    await tap(tester, find.text('Kick').last);
    await until(tester, () => Circles.instance.bySeed(c['book']!.seed)!.manifest.kicked.containsKey(cast.riley));
    expect(Circles.instance.bySeed(c['book']!.seed)!.manifest.kicked.containsKey(cast.riley), isTrue);
    await settle(tester);
    await tap(tester, find.byKey(ValueKey('admin-ban-${c['owls']!.seed}')));
    await tap(tester, find.text('Ban').last);
    await until(tester, () => out('owls', cast.riley));
    expect(out('owls', cast.riley), isTrue);
    expect(out('book', cast.riley), isFalse, reason: 'kicked is not banned');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the owner can\'t be put out, and an admin can\'t put out another admin the owner made', (tester) async {
    final cast = _Cast();
    final c = await join(tester, cast);
    final people = peopleOf(managedCircles());
    final maya = people.firstWhere((p) => p.id == cast.maya.id);
    expect(maya.mayRemoveFrom(c['book']!), isTrue, reason: 'the owner may remove an admin they made');
    expect(maya.mayRemoveFrom(c['film']!), isFalse, reason: 'in Film Night this account is an admin, as Maya is');
    expect(people.any((p) => p.id == cast.me.id), isFalse, reason: 'the account itself is not listed');
    expect(personMatches(maya, 'maya'), isTrue);
    expect(personMatches(maya, cast.maya.id.substring(0, 6)), isTrue);
    expect(personMatches(maya, 'theo'), isFalse);
  });

  testWidgets('a circle opens on Uplink\'s own settings, drawn inside the pane with no way to close it', (tester) async {
    final cast = _Cast();
    final c = await join(tester, cast);
    await pump(tester, const AdminHome());
    home(tester).choose((kind: AdminKind.circle, id: c['book']!.seed));
    await settle(tester);
    expect(find.byKey(const ValueKey('circle-settings-sidebar')), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-settings-close')), findsNothing);
    expect(find.byKey(const ValueKey('admin-pane-tabs')), findsOneWidget);
    for (final dark in [true]) {
      if (dark) {
        await pump(tester, const AdminHome(), dark: true);
        home(tester).choose((kind: AdminKind.circle, id: c['book']!.seed));
        await settle(tester);
      }
      await expectLater(find.byType(AdminHome), matchesGoldenFile('shots/admin-circle-${dark ? 'dark' : 'light'}.png'));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page a second browser tab gets is in the admin\'s look, and its button runs once at a time', (tester) async {
    tester.view.physicalSize = const Size(1320, 860) * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final done = Completer<void>();
    var runs = 0;
    await tester.pumpWidget(AdminNotice(
      words: 'Uplink Admin is open in another tab.',
      more: 'It runs in one tab at a time, as Uplink does.',
      action: 'Use it here',
      onAction: () {
        runs++;
        return done.future;
      },
    ));
    await tester.runAsync(() => precacheImage(const AssetImage('assets/art/ghost-mark.png'), tester.element(find.byType(AdminNotice))));
    await tester.pump();
    await expectLater(find.byType(AdminNotice), matchesGoldenFile('shots/admin-notice.png'));
    await tester.tap(find.byKey(const ValueKey('admin-notice-action')));
    await tester.pump();
    expect(find.text('Opening…'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('admin-notice-action')));
    expect(runs, 1);
    done.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Use it here'), findsOneWidget);
  });

  // Matt, 2026-12-11: "make sure nothing uses the default styling, it should all use the admin styling so it's clear".
  // Every screen of Uplink's the admin shows, drawn here in its look: a circle's settings section by section, its
  // chats, signing in, and a choice asked.
  testWidgets('Uplink\'s own screens shown here are drawn in the admin\'s look', (tester) async {
    final cast = _Cast();
    final c = await join(tester, cast);
    await pump(tester, const AdminHome(), dark: true);
    home(tester).choose((kind: AdminKind.circle, id: c['book']!.seed));
    await settle(tester);
    for (final section in ['roles', 'members', 'invite', 'spaces', 'automod']) {
      await tap(tester, find.byKey(ValueKey('circle-settings-tab-$section')));
      await expectLater(find.byType(AdminHome), matchesGoldenFile('shots/admin-tour-circle-$section.png'));
    }
    await tap(tester, find.descendant(of: find.byKey(const ValueKey('admin-pane-tabs')), matching: find.text('Chats')));
    await expectLater(find.byType(AdminHome), matchesGoldenFile('shots/admin-tour-circle-chats.png'));
    await pump(tester, const AdminFramedPage(child: SignInScreen()), dark: true);
    await expectLater(find.byType(AdminFramedPage), matchesGoldenFile('shots/admin-tour-sign-in.png'));
    expect(tester.takeException(), isNull);
  });

  group('SDK spaces', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('admin-sdk');
    });
    tearDown(() {
      SdkSpaces.instance.clearForTest();
      dir.deleteSync(recursive: true);
    });

    String linkFor(NetKeys owner, {String name = 'Launch chat'}) => VoiceChannel(seed: NetCrypto.hex(NetCrypto.sha256(name.codeUnits)), name: name, owner: NetCrypto.hex(owner.public), kind: SpaceKind.text).link;

    test('a link and its owner\'s key are checked, kept only readable by this computer\'s person, and read again', () async {
      final owner = NetKeys.generate();
      final link = linkFor(owner);
      expect(sdkSpaceProblem('not a link', NetCrypto.hex(owner.scalar)), 'That isn\'t a space\'s link.');
      expect(sdkSpaceProblem(link, 'abc'), 'A key is 64 hex digits (0–9, a–f).');
      expect(sdkSpaceProblem(link, NetCrypto.hex(NetKeys.generate().scalar)), contains('isn\'t this space\'s owner\'s'));
      expect(sdkSpaceProblem(link, NetCrypto.hex(owner.scalar)), isNull);
      final file = File('${dir.path}/sdk-spaces.json');
      await SdkSpaces.instance.load(FileSdkKeep(file));
      final id = await SdkSpaces.instance.add(link, NetCrypto.hex(owner.scalar), as: 'Launch team');
      expect(await SdkSpaces.instance.add(link, NetCrypto.hex(owner.scalar)), id, reason: 'the same space once');
      if (!Platform.isWindows) expect((await file.stat()).mode & 0x1FF, 0x180, reason: 'rw------- : it holds owners\' keys');
      SdkSpaces.instance.clearForTest();
      await SdkSpaces.instance.load(FileSdkKeep(file));
      final s = SdkSpaces.instance.byId(id)!;
      expect(s.as, 'Launch team');
      expect(s.space.name, 'Launch chat');
      expect(s.ownerId, owner.id);
      expect(s.hubUrl, sdkDefaultHub);
      await SdkSpaces.instance.remove(id);
      SdkSpaces.instance.clearForTest();
      await SdkSpaces.instance.load(FileSdkKeep(file));
      expect(SdkSpaces.instance.all, isEmpty);
    });

    test('a space made here: its link and its new key belong together, on the relay given', () {
      final made = makeSdkSpace('  Launch  ');
      expect(sdkSpaceProblem(made.link, made.keyHex), isNull);
      expect(VoiceChannel.fromLink(made.link)!.name, 'Launch');
      expect(VoiceChannel.fromLink(made.link)!.kind, SpaceKind.text);
      final elsewhere = makeSdkSpace('', relay: 'wss://Relay.Example.com/hub');
      expect(elsewhere.link, endsWith('@relay.example.com'));
      expect(VoiceChannel.fromLink(elsewhere.link)!.name, 'Chat');
      expect(sdkSpaceProblem(elsewhere.link, elsewhere.keyHex), isNull);
      expect(made.keyHex, isNot(elsewhere.keyHex));
    });

    test('the HTML for a page is the SDK dashboard\'s', () {
      expect(embedSnippet('https://satellite.im/join/#ab', mode: 'feed', theme: 'dark'),
          '<script src="https://satellite.im/sdk/uplink-chat.js" defer></script>\n<uplink-chat space="https://satellite.im/join/#ab" mode="feed" theme="dark"></uplink-chat>');
      expect(embedSnippet('x"<'), contains('space="x&quot;&lt;"'));
    });

    testWidgets('adding one: a wrong key is said, the right one adds it', (tester) async {
      sheet = installAdminLook((await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!);
      installSettingsStyles(sheet);
      await tester.runAsync(() => SdkSpaces.instance.load(FileSdkKeep(File('${dir.path}/sdk-spaces.json'))));
      final owner = NetKeys.fromScalar(List.filled(32, 9));
      final link = linkFor(owner);
      String? added;
      await pump(tester, BlueprintGround(child: AddSdkPane(onAdded: (id) => added = id)));
      Finder field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));
      await tester.enterText(field('admin-add-link'), link);
      await tester.enterText(field('admin-add-key'), NetCrypto.hex(NetKeys.generate().scalar));
      await tap(tester, find.byKey(const ValueKey('admin-add-go')));
      await until(tester, () => find.textContaining('isn\'t this space\'s owner\'s').evaluate().isNotEmpty);
      expect(find.textContaining('isn\'t this space\'s owner\'s'), findsOneWidget);
      for (final dark in [true]) {
        await expectLater(find.byType(AddSdkPane), matchesGoldenFile('shots/admin-add-sdk-${dark ? 'dark' : 'light'}.png'));
      }
      await tester.enterText(field('admin-add-key'), NetCrypto.hex(owner.scalar));
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('admin-add-go')));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await settle(tester);
      expect(added, isNotNull);
      expect(SdkSpaces.instance.byId(added!)!.space.name, 'Launch chat');
      expect(tester.takeException(), isNull);
    });
  });
}
