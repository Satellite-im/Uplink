import 'dart:convert';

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
import 'package:ghost_messaging/ui/circles/circle_list.dart';
import 'package:ghost_messaging/ui/circles/circle_settings.dart';
import 'package:ghost_messaging/ui/circles/circle_view.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/voice/channels.dart';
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
