import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/ion_name.dart' show IonClock;
import 'package:ghost_messaging/ui/shader_name.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

// The gift name effects drawn by shaders (lib/ui/shader_name.dart, shaders/names/; Matt, 2026-11-30, his picks from the
// "Gift Name Effects" preview page).

const effects = [
  'prism', 'embers', 'nebula', 'quantum', 'ghost-trail', 'gold-drip', 'kaleidoscope', 'holo-card', 'shadow-clones', 'spotlight', 'hearts', 'shards',
  'blue-flame', 'god-rays', 'rainbow-flame', 'one-bit', 'chroma-pulse', 'moonlight', 'sakura', 'crystal', 'velvet', 'scanner', 'demo-plasma',
];

void main() {
  tearDown(shaderMasksClear);

  testWidgets('every effect loads its shader and draws the name, read as the name, one picture of it however often it shows', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(
      tester,
      GhostPage(
        title: 'Effects',
        body: Builder(builder: (c) {
          final t = c.tokens;
          return Wrap(spacing: 40, runSpacing: 26, children: [
            for (final e in effects) ShaderNameText('Watney', key: ValueKey('fx-$e'), effect: e, style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
          ]);
        }),
      ),
      'shader-names',
      size: const Size(412, 900),
      dark: true,
      dir: '../build/gift-look',
    );
    // The shaders load off the test's clock.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    for (final e in effects) {
      expect(find.byKey(ValueKey('shader-name-$e')), findsOneWidget, reason: e);
    }
    expect(find.text('Watney'), findsNWidgets(effects.length), reason: 'read as the name');
    expect(shaderMasksKept(), 1, reason: 'one picture of the name for all of them');
    expect(IonClock.instance.users, effects.length, reason: 'all on the one clock');
    if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/gift-look/shader-names-loaded.png'));
    await tester.pumpWidget(const SizedBox());
    expect(IonClock.instance.users, 0);
  });

  test('every effect has its shader among the app\'s assets', () {
    for (final e in effects) {
      expect(ShaderNameText.assetOf(e), 'shaders/names/$e.frag');
    }
  });
}
