import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/packet.dart' show Envelope;
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/cosmetics_picker.dart';
import 'package:ghost_messaging/ui/shader_cosmetics.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/profile.dart';
import 'package:ghost_messaging/ui/shop_page.dart' show ShopCta, ShopPage;
import 'package:ghost_messaging/net/net.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// Profile cosmetics (GMFB-34; Matt, 2026-11-22: "get ready for supporting profile decorations, profile picture
/// borders, custom name effects and more like discord supports"): what is sent, what a friend's card wears, and the
/// picker that puts a piece on.
// Maya as the harness's space has her ('a'), and as a friend by the same id.
const _maya = 'a';
const _dressed = {'d': 'wisp-halo', 'r': 'neon-tube', 'bn': 'aurora', 'ne': 'rainbow', 'pe': 'embers'};

class _Friends implements BuddiesPort {
  final sent = <Envelope>[];
  @override
  Future<({String id, String key})> me() async => (id: 'me', key: 'k');
  @override
  String? get username => 'me';
  @override
  String get displayName => 'Me';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => null;
  @override
  Future<void> keep(String json) async {}
  @override
  Future<String> kept() async => jsonEncode([
        {'u': 'maya', 'i': _maya, 'k': 'k', 'n': 'Maya Chen', 's': 'yes', 'st': 'Out walking', 'cx': _dressed},
      ]);
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async {
    sent.add(envelope);
    return true;
  }

  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => const Stream.empty();
}

void main() {
  group('what is sent', () {
    test('ids by kind, empty ones left out, and read back the same', () {
      const c = Cosmetics(banner: 'aurora', name: 'flame');
      expect(c.toJson(), {'bn': 'aurora', 'ne': 'flame'});
      expect(Cosmetics.fromJson(c.toJson()), c);
      // The border is not worn any more (Matt, 2026-11-25: "remove the profile decoration, the profile border and the
      // profile effect"): not sent, and not read from a build that sends it. The decoration is worn again since the
      // Space Station set (2026-11-30), with its frame round the card, and the profile effect since the shader ones
      // (2026-12-01); an old effect this build no longer has is passed on and drawn as nothing.
      expect(const Cosmetics(decoration: 'space-station', border: 'neon-tube', effect: 'aurora', banner: 'aurora').toJson(), {'d': 'space-station', 'bn': 'aurora', 'pe': 'aurora'});
      expect(Cosmetics.fromJson({'d': 'space-station', 'r': 'neon-tube', 'pe': 'embers', 'ne': 'flame'}), const Cosmetics(decoration: 'space-station', name: 'flame', effect: 'embers'));
      expect(CosmeticCatalog.find(CosmeticKind.effect, 'embers'), isNull);
      const station = Cosmetics(decoration: 'space-station', frame: 'space-station');
      expect(station.toJson(), {'d': 'space-station', 'fr': 'space-station'});
      expect(Cosmetics.fromJson(station.toJson()), station);
      expect(Cosmetics.none.toJson(), isEmpty);
      expect(Cosmetics.fromJson(null), isNull, reason: 'a build from before says nothing');
    });

    test('a newer build\'s piece is kept to be drawn later; anything not shaped like an id is not', () {
      final c = Cosmetics.fromJson({'bn': 'jetpack-2027', 'r': '<script>', 'ne': 'x' * 60})!;
      expect(c.banner, 'jetpack-2027');
      expect(CosmeticCatalog.find(CosmeticKind.banner, c.banner), isNull, reason: 'unknown here: drawn as nothing');
      expect((c.border, c.name), ('', ''));
      expect(Cosmetics.fromJson({'ne': 42})!.name, '');
    });

    test('a friend\'s profile carries it, and a friend\'s kept record keeps it', () {
      final said = Buddies.saidOf({'st': '', 'cx': _dressed});
      expect(said.cosmetics, Cosmetics.fromJson(_dressed));
      expect(Buddies.saidOf({'st': ''}).cosmetics, isNull, reason: 'a build from before: what was known stays');
      final b = Buddy(username: 'maya', id: _maya, key: 'k', cosmetics: Cosmetics.fromJson(_dressed)!);
      expect(Buddy.fromJson(b.toJson())!.cosmetics, b.cosmetics);
      expect(Buddy(username: 'maya', id: _maya, key: 'k').toJson().containsKey('cx'), isFalse, reason: 'nothing worn, nothing kept');
    });

    test('the catalog has the Space Station set, the pieces asked of Lovart, each with its file name, and the app\'s own name effects', () {
      expect(CosmeticCatalog.all.where((c) => !c.coded), hasLength(26));
      expect({for (final k in CosmeticKind.values) k: CosmeticCatalog.of(k).where((c) => !c.coded).length},
          {CosmeticKind.decoration: 1, CosmeticKind.border: 8, CosmeticKind.banner: 10, CosmeticKind.name: 6, CosmeticKind.effect: 0, CosmeticKind.frame: 1, CosmeticKind.nameplate: 0});
      for (final k in [CosmeticKind.decoration, CosmeticKind.frame]) {
        final art = CosmeticCatalog.of(k).where((c) => !c.coded).single;
        expect(art.id, 'space-station');
        expect(File(art.asset).existsSync(), isTrue, reason: '$k\'s art is in the build');
      }
      // The shader decorations and profile effects (lib/ui/shader_cosmetics.dart): each its own shader, in the build and
      // listed for it, sold in the shop.
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final shaded = {
        CosmeticKind.decoration: ['aurora-ring', 'fire-crown', 'galaxy-swirl', 'glitch', 'corona', 'saturn', 'nebula-ring', 'diamond-ring'],
        CosmeticKind.effect: ['aurora', 'nebula', 'thunderstorm', 'god-rays', 'meteor-shower', 'ink-drift', 'solar-wind', 'fireworks', 'love'],
      };
      for (final MapEntry(key: k, value: ids) in shaded.entries) {
        final pieces = CosmeticCatalog.of(k).where((c) => c.style == NameStyle.shader).toList();
        expect(pieces.map((c) => c.id), ids);
        for (final c in pieces) {
          expect((c.coded, c.price, c.pack), (true, 500, null), reason: c.id);
          final asset = ShaderCosmetic.assetOf(k, c.id);
          expect(File(asset).existsSync(), isTrue, reason: asset);
          expect(pubspec, contains('- $asset'), reason: asset);
        }
      }
      expect(CosmeticCatalog.find(CosmeticKind.frame, 'space-station')!.asset, 'assets/cosmetics/frames/space-station.png');
      expect(CosmeticCatalog.all.where((c) => c.coded).map((c) => c.id), containsAll(['shimmer', 'rainbow', 'spectral-glow']));
      expect(CosmeticCatalog.all.map((c) => '${c.kind}/${c.id}').toSet(), hasLength(CosmeticCatalog.all.length), reason: 'no id twice in a kind');
    });
  });

  test('a piece that moves is drawn from its animation, and from its still where motion is off', () {
    final ring = CosmeticCatalog.find(CosmeticKind.decoration, 'space-station')!;
    final art = CosmeticArt.instance;
    art.reset({ring.asset, ring.animated});
    expect(art.artOf(ring, moving: true), 'assets/cosmetics/decorations/space-station.webp');
    expect(art.artOf(ring, moving: false), 'assets/cosmetics/decorations/space-station.png');
    art.reset({ring.animated});
    expect(art.artOf(ring, moving: false), ring.animated, reason: 'no still: the animation, which Flutter draws still');
    art.reset(const {});
    expect(art.artOf(ring, moving: true), isNull, reason: 'neither: its stand-in');
    expect(art.has(ring), isFalse);
    art.reset();
  });

  group('on screen', () {
    late _Friends friends;
    setUp(() async {
      friends = _Friends();
      Buddies.instance = Buddies(friends);
      await Buddies.instance.start();
      CosmeticArt.instance.reset();
    });
    tearDown(() => Buddies.instance = null);

    for (final dark in [false, true]) {
      testWidgets('a friend\'s card wears their banner and name effect, and no decoration, border or profile effect (${dark ? 'dark' : 'light'})', (tester) async {
        final h = await SpaceHarness.load(tester);
        final room = h.room();
        await room.open();
        await h.shoot(tester, GhostPage(title: '# Friday hang', body: HangoutChat(room: room)), 'cosmetics-card', dark: dark);
        // Maya the friend: her card, from her kept profile.
        await tester.runAsync(() async {});
        final chat = find.text('Maya Chen').first;
        await tester.tap(chat);
        await tester.pump(const Duration(milliseconds: 400));
        for (final key in ['banner-aurora', 'name-rainbow']) {
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        }
        for (final key in ['decoration-wisp-halo', 'border-neon-tube', 'effect-embers']) {
          expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
        }
        await h.again(tester, 'cosmetics-card-open', dark: dark);
        await tester.pump(const Duration(seconds: 1));
      });
    }

    for (final dark in [false, true]) {
      testWidgets('Profile has Show me as and Look; choosing Busy keeps it and tells the hub (${dark ? 'dark' : 'light'})', (tester) async {
        final h = await SpaceHarness.load(tester);
        final store = MemoryMeStore()
          ..set('me_username', 'matt')
          ..set('me_display', 'Matt')
          ..set('me_cosmetics', jsonEncode(const Cosmetics(decoration: 'frost-crystals', banner: 'deep-space', name: 'shimmer').toJson()));
        await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
        addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
        Me.instance.hear({'dir': 'souls', 'n': 5, 'special': ['alpha', 'bughunter'], 'show': 'alpha'});
        addTearDown(() => Me.instance.hear({'dir': 'souls', 'n': 0, 'special': const <String>[], 'show': ''}));
        await h.shoot(tester, const ProfileScreen(), 'profile-look', dark: dark, size: const Size(412, 1900));
        expect(find.byKey(const ValueKey('look-preview')), findsOneWidget);
        expect(find.byKey(const ValueKey('decoration-frost-crystals')), findsNothing);
        expect(find.byKey(const ValueKey('look-banner')), findsOneWidget);
        expect(find.byKey(const ValueKey('look-name')), findsOneWidget);
        for (final kind in ['look-decoration', 'look-frame', 'look-effect']) {
          expect(find.byKey(ValueKey(kind)), findsOneWidget, reason: kind);
        }
        for (final gone in ['look-border']) {
          expect(find.byKey(ValueKey(gone)), findsNothing, reason: gone);
        }
        expect(find.byType(BadgeSection), findsOneWidget, reason: 'the badge is chosen on the profile page');
        await tester.tap(find.byKey(const ValueKey('presence-mode-busy')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(Me.instance.presenceMode, 'busy');
        expect(store.kept['me_presence'], 'busy');
        // The badges you have, the one shown ticked; a press shows another beside your name.
        expect(find.byKey(const ValueKey('profile-badge-alpha')), findsOneWidget);
        expect(Me.instance.showcase, 'alpha');
        await tester.ensureVisible(find.byKey(const ValueKey('profile-badge-bughunter')));
        await tester.tap(find.byKey(const ValueKey('profile-badge-bughunter')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(Me.instance.showcase, 'bughunter');
        Net.instance.setMode('online');
        await tester.pump(const Duration(seconds: 1));
      });
    }

    // Matt, 2026-12-02: "update the profile page editing to include an aside to change things like the frames and
    // nameplates and other profile decorations without having to go to the store".
    testWidgets('in a wide window the profile opens in a window of its own with Your look beside it: every kind with the pieces you have, worn with a press', (tester) async {
      final h = await SpaceHarness.load(tester);
      final store = MemoryMeStore()..set('me_username', 'matt')..set('me_display', 'Matt');
      await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
      addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
      ListPhone(const []).install();
      await pumpScreen(tester, h.sheet, const AppShell(), AppState()..set(NavStyle.pref, NavStyle.classic.name), size: const Size(1280, 832));
      await settle(tester);
      final shell = AppShellState.live!;
      unawaited(openProfileEditor(shell.context));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final aside = find.byKey(const ValueKey('look-aside'));
      expect(find.descendant(of: find.byKey(const ValueKey('profile-modal')), matching: aside), findsOneWidget, reason: 'beside the page in its window');
      expect(shell.asideOpen, isNull, reason: 'not the shell\'s aside');
      expect(find.byKey(const ValueKey('look-aside-close')), findsNothing, reason: 'the window has its own cross');
      // Every kind a profile wears has its pieces there, None first; none of another's pack or still in the shop.
      final listed = find.descendant(of: aside, matching: find.byType(Text));
      for (final kind in LookAside.order.where(CosmeticKind.worn.contains)) {
        expect(find.descendant(of: aside, matching: find.text(kind.label)), findsWidgets, reason: kind.label);
        expect(find.byKey(ValueKey('look-${kind.name}-none'), skipOffstage: false), findsOneWidget, reason: kind.label);
        for (final p in CosmeticCatalog.listed(kind, Me.instance.held).where((p) => !p.openTo(Me.instance.held))) {
          expect(find.byKey(ValueKey('look-${kind.name}-${p.id}'), skipOffstage: false), findsNothing, reason: '${p.id} isn\'t theirs');
        }
      }
      expect(listed, findsWidgets);
      // The whole screen, the window over the app: the root navigator's overlay.
      if (autoUpdateGoldenFiles) await expectLater(find.byType(Overlay).first, matchesGoldenFile('shots/look-aside-light.png'));
      // A banner of theirs, worn with a press; None takes it off.
      await tester.ensureVisible(find.byKey(const ValueKey('look-banner-aurora')));
      await tester.tap(find.byKey(const ValueKey('look-banner-aurora')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.banner, 'aurora');
      expect(store.kept['me_cosmetics'], contains('aurora'), reason: 'kept');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      expect(friends.sent.where((e) => (e.body['cx'] as Map?)?['bn'] == 'aurora'), isNotEmpty, reason: 'friends told');
      await tester.ensureVisible(find.byKey(const ValueKey('look-banner-none')));
      await tester.tap(find.byKey(const ValueKey('look-banner-none')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.banner, '');
      // A kind's row on the page brings the aside to that kind, not a page over the profile.
      final page = find.descendant(of: find.byType(ProfileScreen), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const ValueKey('look-nameplate')), 200, scrollable: page);
      await tester.ensureVisible(find.byKey(const ValueKey('look-nameplate')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('look-nameplate')));
      await settle(tester);
      expect(find.byKey(const ValueKey('look-nameplate-none')).hitTestable(), findsOneWidget, reason: 'scrolled back to the top');
      expect(find.byKey(const ValueKey('look-effect-none')).hitTestable(), findsNothing, reason: 'below the fold');
      await tester.scrollUntilVisible(find.byKey(const ValueKey('look-effect')), 200, scrollable: page);
      await tester.ensureVisible(find.byKey(const ValueKey('look-effect')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('look-effect')));
      await settle(tester);
      expect(find.byType(CosmeticPickerScreen), findsNothing);
      expect(find.byKey(const ValueKey('look-effect-none')).hitTestable(), findsOneWidget, reason: 'scrolled to');
      // The shop opens in the window, and Escape goes back to the profile, then closes it.
      await tester.scrollUntilVisible(find.byType(ShopCta), -200, scrollable: page);
      await tester.tap(find.byType(ShopCta));
      await settle(tester);
      expect(find.descendant(of: find.byKey(const ValueKey('profile-modal')), matching: find.byType(ShopPage)), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.byType(ShopPage), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
      // Its cross closes it.
      await tester.tap(find.byKey(const ValueKey('profile-close')));
      await settle(tester);
      expect(find.byKey(const ValueKey('profile-modal')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the picker puts a piece on, tells friends, and None takes it off', (tester) async {
      final h = await SpaceHarness.load(tester);
      final store = MemoryMeStore()..set('me_username', 'me')..set('me_display', 'Matt');
      await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
      addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
      await h.shoot(tester, const CosmeticPickerScreen(kind: CosmeticKind.banner), 'cosmetics-picker-banner');
      await tester.tap(find.byKey(const ValueKey('piece-aurora')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.banner, 'aurora');
      expect(store.kept['me_cosmetics'], contains('aurora'), reason: 'kept');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      expect(friends.sent.where((e) => (e.body['cx'] as Map?)?['bn'] == 'aurora'), isNotEmpty, reason: 'friends told');
      await h.again(tester, 'cosmetics-picker-banner-worn');
      await tester.tap(find.byKey(const ValueKey('piece-none')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.banner, '');
      // The other kind's grid builds too.
      await h.shoot(tester, const CosmeticPickerScreen(kind: CosmeticKind.name), 'cosmetics-picker-name');
      await tester.pump(const Duration(seconds: 1));
    });

    // Matt, 2026-12-02: the Galaxy plate's wings and frame chosen by whoever wears it, its parts coming level by level.
    testWidgets('the Galaxy plate worn: its level, Level up, and its wings (from level 3) and frame chosen and worn at once', (tester) async {
      final h = await SpaceHarness.load(tester);
      final store = MemoryMeStore()..set('me_username', 'me')..set('me_display', 'Matt');
      await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
      addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
      addTearDown(() => Me.instance.asking = null);
      var owned = <String>['np:galaxy', 'np:galaxy-2'];
      Me.instance.asking = (what) async => {'dir': 'shop-buy', 'ok': true, 'item': what['item'], 'n': 0, 'owned': owned};
      await Me.instance.buy('np:galaxy-2');
      await h.shoot(tester, const CosmeticPickerScreen(kind: CosmeticKind.nameplate), 'cosmetics-picker-galaxy');
      expect(find.byKey(const ValueKey('level-panel-galaxy')), findsNothing, reason: 'not worn yet');
      await tester.tap(find.byKey(const ValueKey('piece-galaxy')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.nameplate, 'galaxy-2-prismatic-uplink', reason: 'worn at the level it has');
      expect(find.byKey(const ValueKey('level-panel-galaxy')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('level-of-galaxy'))).data, 'Level 2 of 5');
      expect(find.byKey(const ValueKey('choice-galaxy-wings-moonfae')), findsNothing, reason: 'no wings to choose before level 3');
      await tester.tap(find.byKey(const ValueKey('choice-galaxy-frame-filigree')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.nameplate, 'galaxy-2-prismatic-filigree');
      expect(store.kept['me_choice_galaxy'], 'prismatic,filigree', reason: 'kept');
      // Level 3: the wings to choose too.
      owned = ['np:galaxy', 'np:galaxy-2', 'np:galaxy-3'];
      await Me.instance.buy('np:galaxy-3');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey('choice-galaxy-wings-moonfae')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(Me.instance.cosmetics.nameplate, 'galaxy-3-moonfae-filigree');
      await h.again(tester, 'cosmetics-picker-galaxy-worn');
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
