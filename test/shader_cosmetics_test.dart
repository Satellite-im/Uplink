import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/cosmetics_ui.dart';
import 'package:ghost_messaging/ui/ion_name.dart' show IonClock;
import 'package:ghost_messaging/ui/profile_card.dart' show ProfileFace;
import 'package:ghost_messaging/ui/shader_cosmetics.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

// The shader decorations and profile effects (lib/ui/shader_cosmetics.dart, shaders/decorations/, shaders/effects/;
// Matt, 2026-12-01: his picks from the "Decorations and Profile Effects" page, "the effects should play and then fade out
// when looking at a profile picture then after some time fade back in and animate again").

final decorations = [for (final c in CosmeticCatalog.of(CosmeticKind.decoration)) if (c.style == NameStyle.shader) c.id];
final effects = [for (final c in CosmeticCatalog.of(CosmeticKind.effect)) if (c.style == NameStyle.shader) c.id];

Widget _sheet() => GhostPage(
      title: 'Look',
      body: Builder(builder: (c) {
        final t = c.tokens;
        const face = 56.0;
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 20, runSpacing: 20, children: [
              for (final d in decorations)
                SizedBox.square(
                  dimension: ShaderCosmetic.boxOf(face),
                  child: Center(
                    child: DressedFace(key: ValueKey('dressed-$d'), size: face, cosmetics: Cosmetics(decoration: d), face: const ProfileFace(name: 'Watney', picture: '', size: face)),
                  ),
                ),
            ]),
            SizedBox(height: t.space(6)),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final e in effects)
                ClipRRect(
                  borderRadius: BorderRadius.circular(t.radius('lg')),
                  child: SizedBox(
                    width: 120,
                    height: 156,
                    child: Stack(children: [
                      Positioned.fill(child: ColoredBox(color: t.color('app-paper-2'))),
                      Positioned(left: 10, top: 12, child: Text('Watney', style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink')))),
                      Positioned.fill(child: ProfileEffectLayer(id: e)),
                    ]),
                  ),
                ),
            ]),
          ]),
        );
      }),
    );

void main() {
  test('the cycle: played, wound down, at rest, wound up; a decoration is not drawn while wholly at rest', () {
    expect(ShaderCycle.period, 18);
    expect(ShaderCycle.quiet(ShaderCycle.start), isFalse, reason: 'it begins playing');
    expect(ShaderCycle.quiet(ShaderCycle.play + ShaderCycle.down * 0.5), isFalse, reason: 'winding down is drawn');
    expect(ShaderCycle.quiet(ShaderCycle.play + ShaderCycle.down + 3), isTrue);
    expect(ShaderCycle.quiet(ShaderCycle.period - ShaderCycle.up * 0.5), isFalse, reason: 'winding up is drawn');
    expect(ShaderCycle.quiet(ShaderCycle.period * 3 + ShaderCycle.play + ShaderCycle.down + 3), isTrue, reason: 'and so on, every cycle');
  });

  test('every piece has its shader among the app\'s assets', () {
    expect(decorations, hasLength(8));
    expect(effects, hasLength(9));
    for (final d in decorations) {
      expect(ShaderCosmetic.assetOf(CosmeticKind.decoration, d), 'shaders/decorations/$d.frag');
    }
    for (final e in effects) {
      expect(ShaderCosmetic.assetOf(CosmeticKind.effect, e), 'shaders/effects/$e.frag');
    }
  });

  testWidgets('every decoration and effect loads its shader and plays, winds down, rests and comes back, on the one clock', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, _sheet(), 'shader-cosmetics', size: const Size(412, 900), dark: true, dir: '../build/shader-cosmetics');
    // The shaders load off the test's clock.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    for (final d in decorations) {
      expect(find.byKey(ValueKey('decoration-$d')), findsWidgets, reason: d);
    }
    for (final e in effects) {
      expect(find.byKey(ValueKey('effect-$e')), findsWidgets, reason: e);
    }
    expect(IonClock.instance.users, decorations.length + effects.length, reason: 'all on the one clock');
    // Each moment of its cycle, for a look: playing, halfway down, at rest, and back.
    final began = IonClock.instance.seconds;
    for (final (name, at) in [('playing', 3.0), ('winding-down', ShaderCycle.play + ShaderCycle.down * 0.45), ('at-rest', ShaderCycle.play + ShaderCycle.down + 3), ('back', ShaderCycle.period + 2)]) {
      while (IonClock.instance.seconds - began + ShaderCycle.start < at) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/shader-cosmetics/$name.png'));
    }
    // Held at each moment of a wind-down and a wind-up, for a look.
    if (autoUpdateGoldenFiles) {
      for (final at in [7.0, 7.5, 8.0, 8.5, 9.0, 16.5, 17.2]) {
        ShaderCosmetic.holdAt = at;
        await tester.pump(const Duration(milliseconds: 40));
        await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/shader-cosmetics/held-$at.png'));
      }
      ShaderCosmetic.holdAt = null;
    }
    await tester.pumpWidget(const SizedBox());
    expect(IonClock.instance.users, 0);
  });

  testWidgets('where motion is turned down they stand still at their fullest: no clock runs for them', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, MediaQuery(data: const MediaQueryData(disableAnimations: true), child: _sheet()), 'shader-cosmetics-still', size: const Size(412, 900), dark: true, dir: '../build/shader-cosmetics');
    expect(IonClock.instance.users, 0);
    expect(find.byKey(ValueKey('decoration-${decorations.first}')), findsWidgets);
  });
}
