import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/circles/circle_list.dart';
import 'package:ghost_messaging/ui/circles/circle_screen.dart' show showCircleSpaceMenu;
import 'package:ghost_messaging/ui/circles/circle_settings.dart';
import 'package:ghost_messaging/ui/circles/circle_view.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/voice/channels.dart';
import 'package:ghost_messaging/voice/rtc.dart' show VoiceMedia, VoicePeer;
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart' show settle;
import 'support/space_call_harness.dart';

/// A circle's admins-only voice space (Matt, 2026-12-01: "permission gated voice channels so that I can have a voice
/// channel in the public server that only admins can get in, it should show up for everyone but show a locked badge
/// next to the name"): listed for everyone with a lock by its name, its call shut to all but the owner and admins
/// whatever a role or override says, and switched on from the space's settings. Pictures: test/shots/circle-admins-only-*.png.

Future<CircleManifest> _sign(CircleManifest m, NetKeys k) => m.signedBy(k.id, k.public, (b) async => NetCrypto.sign(k, b));

class _Route implements VoiceRoute {
  _Route(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async {
    joined.add(room);
    return const [];
  }

  final joined = <String>[];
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

/// A relay the test speaks for, that may know admins-only rooms: what each call was joined with.
class _Relay implements VoiceRoute, ReadOnlyRoute, AdminsOnlyRoute {
  _Relay(this.me, {required this.takesAdminsOnly});
  @override
  final String me;
  @override
  final bool takesAdminsOnly;
  final joins = <({String room, Map<String, Object?>? ro})>[];
  final said = StreamController<RoomEvent>.broadcast();
  @override
  Future<List<String>> join(String room, String token) async {
    joins.add((room: room, ro: null));
    return const [];
  }

  @override
  Future<List<String>> joinReadOnly(String room, String token, Map<String, Object?> ro) async {
    joins.add((room: room, ro: ro));
    return const [];
  }

  @override
  void anchor(String room, Map<String, Object?> grants) {}
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => said.stream;
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

class _Media implements VoiceMedia {
  @override
  final ValueNotifier<Map<String, double>> levels = ValueNotifier(const {});
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  set muted(bool on) {}
  @override
  set deafened(bool on) {}
  @override
  Future<void> setVideo(bool on) async {}
  @override
  VoicePeer peer(String id, {required void Function(Map<String, dynamic> candidate) onCandidate}) => throw UnimplementedError();
  @override
  void setPeerVolume(String id, double volume) {}
  @override
  void setPeerMuted(String id, bool muted) {}
}

void main() {
  late NetKeys owner, admin, member;
  final general = CircleSpace(seed: 'b1' * 32, name: 'general', kind: SpaceKind.text, section: 'Chat');
  final lounge = CircleSpace(seed: 'b2' * 32, name: 'Lounge', order: 1, section: 'Voice');
  final stage = CircleSpace(seed: 'b3' * 32, name: 'Mod Room', order: 2, section: 'Voice', extra: const {'adm': true});

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() async {
    Circles.instance.signerOverride = null;
    await Circles.instance.clear();
  });

  Future<CircleManifest> manifest({Map<String, Map<String, CircleOverride>> overrides = const {}}) async {
    final ownerKey = NetCrypto.hex(owner.public);
    final grants = {admin.id: NetCrypto.hex(NetCrypto.sign(owner, CircleManifest.grantMessage(ownerKey, admin.id)))};
    final gs = NetCrypto.hex(NetCrypto.sign(owner, CircleManifest.grantsMessage(ownerKey, 1, grants)));
    final base = CircleManifest(owner: ownerKey, version: 1, name: 'Public', hue: 'indigo', spaces: [general, lounge, stage], adminGrants: grants, grantsVersion: 1, grantsSig: gs);
    return _sign(overrides.isEmpty ? base : base.next(extra: base.withOverrides(overrides)), owner);
  }

  Future<Circle> join(WidgetTester tester, NetKeys as) async {
    final m = (await tester.runAsync(manifest))!;
    final c = Circle(seed: 'c4' * 32, owner: m.owner, manifest: m);
    Circles.instance.signerOverride = KeysSigner(as);
    Circles.instance.join(c);
    return Circles.instance.bySeed(c.seed)!;
  }

  void keys() {
    owner = NetKeys.generate();
    admin = NetKeys.generate();
    member = NetKeys.generate();
  }

  test('only the owner and admins may talk in an admins-only space, whatever an override says; the rest as before', () async {
    keys();
    final everyone = CircleManifest.everyoneId;
    final m = await manifest(overrides: {
      stage.seed: {everyone: const CircleOverride(allow: {CirclePerm.voice})},
    });
    expect(m.spaces.firstWhere((s) => s.seed == stage.seed).adminsOnly, isTrue);
    expect(m.permsIn(member.id, stage.seed).contains(CirclePerm.voice), isFalse, reason: 'an Allow doesn\'t open it');
    expect(m.permsIn(member.id, stage.seed).contains(CirclePerm.write), isTrue, reason: 'only its call is shut');
    expect(m.permsIn(admin.id, stage.seed).contains(CirclePerm.voice), isTrue);
    expect(m.permsIn(owner.id, stage.seed).contains(CirclePerm.voice), isTrue);
    expect(m.permsIn(member.id, lounge.seed).contains(CirclePerm.voice), isTrue, reason: 'another voice space is open');
    // Only a space with a call is ever admins-only.
    expect(CircleSpace(seed: 'b4' * 32, name: 'notes', kind: SpaceKind.text, extra: const {'adm': true}).adminsOnly, isFalse);
    // Round its JSON, signed, the flag kept.
    final back = CircleManifest.fromJson(jsonDecode(jsonEncode(m.toJson())))!;
    expect(back.trustedFor(m.owner), isTrue);
    expect(back.spaces.firstWhere((s) => s.seed == stage.seed).adminsOnly, isTrue);
  });

  testWidgets('its call is a room bound to the owner\'s key, joined with the owner\'s signed admin list where the relay keeps such rooms', (tester) async {
    keys();
    await SpaceHarness.load(tester);
    final c = await join(tester, admin);
    final call = c.channelOf(stage), open = c.channelOf(lounge);
    expect(call.adminsOnlyBy, c.manifest.owner);
    expect(open.adminsOnlyBy, isNull);
    final plain = VoiceChannel(seed: stage.seed, name: stage.name);
    expect(call.room, isNot(plain.room), reason: 'not the room an older build, or one without the owner\'s list, would ask for');
    expect(call.room, NetCrypto.hex(NetCrypto.sha256([...utf8.encode('ghost-adm|'), ...NetCrypto.unhex(call.adminsOnlyBase), ...NetCrypto.unhex(c.manifest.owner)]).sublist(0, 16)), reason: 'as the relay makes it (Hub.adminsOnlyName)');
    expect(call.chatRoom, plain.chatRoom, reason: 'its chat is everyone\'s');
    final ro = Circles.instance.adminsOnlyJoinFor(call)!;
    expect(ro, {'base': call.adminsOnlyBase, 'owner': c.manifest.owner, 'only': true, 'gv': 1, 'g': c.manifest.adminGrants, 'gs': c.manifest.grantsSig});
    expect(Circles.instance.adminsOnlyJoinFor(open), isNull);

    // A relay that keeps them: joined with the list. One from before: joined as any call.
    for (final keeps in [true, false]) {
      final relay = _Relay(admin.id, takesAdminsOnly: keeps);
      final s = VoiceSession(channel: call, route: relay, media: _Media(), name: 'Maya', adminsOnly: ro);
      await tester.runAsync(() => s.join());
      expect(relay.joins.single.room, call.room);
      expect(relay.joins.single.ro, keeps ? ro : null);
      if (keeps) {
        // Put out by the relay (no longer an admin): the call is left.
        var out = 0;
        s.onPutOut = () => out++;
        relay.said.add(RoomEvent(call.room, putOut: true));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        expect(out, 1);
      }
      await tester.runAsync(s.leave);
    }
  });

  testWidgets('a member sees the space with a lock, and is kept out of its call; an admin goes in', (tester) async {
    keys();
    final h = await SpaceHarness.load(tester);
    var c = await join(tester, member);
    final channel = c.channelOf(stage);
    expect(Circles.instance.isAdminsOnly(channel), isTrue);
    expect(Circles.instance.allows(channel, CirclePerm.voice), isFalse);
    expect(Circles.instance.allows(c.channelOf(lounge), CirclePerm.voice), isTrue);
    final route = _Route(member.id);
    Voice.instance.testRoute = route;
    addTearDown(() => Voice.instance.testRoute = null);
    Object? said;
    await tester.runAsync(() async {
      try {
        await Voice.instance.join(channel);
      } catch (e) {
        said = e;
      }
    });
    expect(said, isA<StateError>());
    expect((said as StateError).message, 'Only the circle\'s admins can join Mod Room.');
    expect(route.joined, isEmpty);

    final rows = Column(mainAxisSize: MainAxisSize.min, children: [
      for (final s in [lounge, stage]) CircleSpaceTile(space: CircleSpaceView(space: c.space(s.seed)!, channel: c.channelOf(s)), onPress: () {}),
    ]);
    for (final dark in [false, true]) {
      await h.shoot(tester, GhostPage(title: 'Public', body: Padding(padding: const EdgeInsets.only(top: 16), child: rows)), 'circle-admins-only-row', dark: dark);
    }
    expect(find.byKey(ValueKey('circle-space-locked-${stage.seed}')), findsOneWidget);
    expect(find.byKey(ValueKey('circle-space-locked-${lounge.seed}')), findsNothing);

    await Circles.instance.clear();
    c = await join(tester, admin);
    expect(Circles.instance.allows(c.channelOf(stage), CirclePerm.voice), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  group('settings', () {
    late TokenSheet sheet;

    Future<void> pump(WidgetTester tester, Widget page, {required Size size, bool dark = false, String key = ''}) async {
      tester.view.physicalSize = size * 2.0;
      tester.view.devicePixelRatio = 2.0;
      tester.view.padding = size.width < 720 ? const FakeViewPadding(top: 48, bottom: 32) : FakeViewPadding.zero;
      addTearDown(tester.view.reset);
      final state = AppState()..setTheme(dark ? 'dark' : 'light');
      await tester.pumpWidget(AppScope(
        state: state,
        child: WidgetsApp(
          key: ValueKey('app-$key-$dark-${size.width}'),
          color: const Color(0xFF4F5BD5),
          debugShowCheckedModeBanner: false,
          pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
          builder: (context, child) => GlacierTheme(
            sheet: sheet,
            attrs: ghostAttrs(state, size.width < 720 ? 'mobile' : 'desktop'),
            typography: ghostTypography('noto'),
            child: InkOverrides(child: GlacierToastProvider(child: child!)),
          ),
          home: KeyedSubtree(key: ValueKey('$key-$dark-${size.width}'), child: page),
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

    Future<void> until(WidgetTester tester, bool Function() ok) async {
      for (var i = 0; i < 100 && !ok(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('the owner makes a voice space admins-only from its settings, and open again', (tester) async {
      keys();
      await SpaceHarness.load(tester);
      sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
      installSettingsStyles(sheet);
      final c = await join(tester, owner);
      await pump(tester, CircleSettingsPage(seed: c.seed, section: CircleSettingsSection.spaces), size: const Size(1180, 900), key: 'spaces');
      await tap(tester, find.byKey(ValueKey('circle-settings-space-${lounge.seed}')));
      expect(find.byKey(const ValueKey('space-admins-only')), findsOneWidget);
      if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/circle-admins-only-settings-wide-light.png'));
      bool on() => Circles.instance.bySeed(c.seed)!.space(lounge.seed)!.adminsOnly;
      await tap(tester, find.descendant(of: find.byKey(const ValueKey('space-admins-only')), matching: find.byType(GlacierSwitch)));
      await until(tester, on);
      expect(on(), isTrue);
      await tap(tester, find.descendant(of: find.byKey(const ValueKey('space-admins-only')), matching: find.byType(GlacierSwitch)));
      await until(tester, () => !on());
      expect(on(), isFalse);
      expect(tester.takeException(), isNull);
    });

    // Matt, 2026-12-01: "how do i make a voice chat private? add a small settings page available for each kind of space
    // make it accessable via the press and hold / right click menu".
    testWidgets('a space\'s menu, by press and hold or a right click, opens its own settings; a voice space\'s has its call made private there', (tester) async {
      keys();
      final h = await SpaceHarness.load(tester);
      sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
      installSettingsStyles(sheet);
      final c = await join(tester, owner);
      final list = Builder(
        builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
          for (final s in [general, lounge])
            CircleSpaceTile(
              space: CircleSpaceView(space: c.space(s.seed)!, channel: c.channelOf(s)),
              onPress: () {},
              onLongPress: () => showCircleSpaceMenu(context, Circles.instance.bySeed(c.seed)!, CircleSpaceView(space: Circles.instance.bySeed(c.seed)!.space(s.seed)!, channel: c.channelOf(s))),
            ),
        ]),
      );
      await pump(tester, GhostPage(title: 'Public', body: list), size: const Size(412, 860), key: 'menu');
      // A right click opens the menu as a press and hold does.
      await tester.tap(find.byKey(ValueKey('circle-space-${lounge.seed}')), buttons: kSecondaryButton);
      await settle(tester);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Make the call private, and more'), findsOneWidget);
      await tap(tester, find.text('Settings'));
      expect(find.byKey(const ValueKey('space-settings-head')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-settings-call')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-admins-only')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-settings-chat')), findsOneWidget);
      if (autoUpdateGoldenFiles) await h.again(tester, 'space-settings-voice');
      bool on() => Circles.instance.bySeed(c.seed)!.space(lounge.seed)!.adminsOnly;
      await tap(tester, find.descendant(of: find.byKey(const ValueKey('space-admins-only')), matching: find.byType(GlacierSwitch)));
      await until(tester, on);
      expect(on(), isTrue, reason: 'made private from its own page');
      expect(find.byKey(const ValueKey('space-settings-locked')), findsOneWidget, reason: 'its lock shown by its name');
      if (autoUpdateGoldenFiles) await h.again(tester, 'space-settings-voice-private');
      // Its permissions by role, a page of their own.
      await tap(tester, find.byKey(const ValueKey('space-settings-perms')));
      expect(find.byKey(const ValueKey('space-perm-role-@')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-rename')), findsNothing, reason: 'its permissions alone there');
      expect(tester.takeException(), isNull);
    });

    // Matt, 2026-12-12: "a real space linked to the alpha testers circle through the SDK ... users should be able to pick
    // a username and chat from the website".
    testWidgets('the owner opens a text space to websites from its settings, asked first, and copies its link there; its chat says so to everyone', (tester) async {
      keys();
      final h = await SpaceHarness.load(tester);
      sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
      installSettingsStyles(sheet);
      final c = await join(tester, owner);
      // Opening one gives the circle a key of its own first.
      Circles.instance.keys = CircleKeys.fresh();
      addTearDown(() => Circles.instance.keys = null);
      CircleSpace? web() => Circles.instance.bySeed(c.seed)!.spaces.where((s) => s.webOpen).firstOrNull;
      await pump(tester, SpaceSettingsPage(seed: c.seed, spaceSeed: general.seed), size: const Size(412, 860), key: 'web');
      final toggle = find.descendant(of: find.byKey(const ValueKey('space-web')), matching: find.byType(GlacierSwitch));
      expect(find.byKey(const ValueKey('space-web-link')), findsNothing);
      await tap(tester, toggle);
      expect(web(), isNull, reason: 'asked first: what was said there goes');
      await tap(tester, find.text('Open to websites').last);
      await until(tester, () => web() != null);
      await settle(tester);
      expect(web()!.name, general.name);
      expect(web()!.seed, isNot(general.seed));
      expect(find.byKey(const ValueKey('space-web-link')), findsOneWidget, reason: 'the page stays on the space, whose seed is new');
      if (autoUpdateGoldenFiles) await h.again(tester, 'space-settings-web');
      final now = Circles.instance.bySeed(c.seed)!;
      await pump(tester, HangoutScreen(channel: now.channelOf(web()!)), size: const Size(412, 860), key: 'web-chat');
      expect(find.byKey(const ValueKey('space-web-notice')), findsOneWidget);
      if (autoUpdateGoldenFiles) await h.again(tester, 'space-web-chat');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a text space\'s own settings have its chat and no call; press and hold opens them too', (tester) async {
      keys();
      await SpaceHarness.load(tester);
      sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
      installSettingsStyles(sheet);
      final c = await join(tester, owner);
      final tile = Builder(
        builder: (context) => CircleSpaceTile(
          space: CircleSpaceView(space: c.space(general.seed)!, channel: c.channelOf(general)),
          onPress: () {},
          onLongPress: () => showCircleSpaceMenu(context, c, CircleSpaceView(space: c.space(general.seed)!, channel: c.channelOf(general))),
        ),
      );
      await pump(tester, GhostPage(title: 'Public', body: tile), size: const Size(412, 860), key: 'text');
      await tester.longPress(find.byKey(ValueKey('circle-space-${general.seed}')));
      await settle(tester);
      await tap(tester, find.text('Settings'));
      expect(find.byKey(const ValueKey('space-settings-head')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-settings-call')), findsNothing);
      expect(find.byKey(const ValueKey('space-admins-only')), findsNothing);
      expect(find.byKey(const ValueKey('space-read-only')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-slow')), findsOneWidget);
    });

    testWidgets('a text space has no such switch', (tester) async {
      keys();
      await SpaceHarness.load(tester);
      sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
      installSettingsStyles(sheet);
      final c = await join(tester, owner);
      await pump(tester, CircleSettingsPage(seed: c.seed, section: CircleSettingsSection.spaces), size: const Size(1180, 900), key: 'spaces');
      await tap(tester, find.byKey(ValueKey('circle-settings-space-${general.seed}')));
      expect(find.byKey(const ValueKey('space-read-only')), findsOneWidget);
      expect(find.byKey(const ValueKey('space-admins-only')), findsNothing);
    });
  });
}
