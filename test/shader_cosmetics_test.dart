import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/voice/hangout.dart' show HangoutPerson;
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/cosmetics_ui.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart' show ChatFace, HangoutChat;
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
  test('the cycle a profile effect runs: played, wound down, at rest, wound up', () {
    expect(ShaderCycle.period, ShaderCycle.play + ShaderCycle.down + ShaderCycle.rest + ShaderCycle.up);
    expect(ShaderCycle.period, 18);
    expect(ShaderCycle.start, lessThan(ShaderCycle.play), reason: 'it begins playing');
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

  testWidgets('every decoration plays on, and every effect plays, winds down, rests and comes back, all on the one clock', (tester) async {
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

  // Matt, 2026-12-01: "the profile picture effect should remain indefinitely, also show it on chats", then GMFB-83: "only
  // show them when a user hovers a profile picture in chat", then 2026-12-03: "always show avatar frames unless disabled
  // in apperance".
  testWidgets('in a space\'s chat, a face by someone\'s messages wears their decoration; with the switch off, only while it is hovered; someone wearing none is as before', (tester) async {
    final h = await SpaceHarness.load(tester);
    final room = h.room();
    room.present['a'] = const HangoutPerson('a', name: 'Maya Chen', cosmetics: Cosmetics(decoration: 'fire-crown'));
    room.present['c'] = const HangoutPerson('c', name: 'Riley');
    await room.open();
    await h.shoot(tester, GhostPage(title: '# Friday hang', body: HangoutChat(room: room)), 'shader-cosmetics-chat', dark: true, dir: '../build/shader-cosmetics');
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    // Shown as it is: her ring round her face, nobody hovering.
    final maya = find.byWidgetPredicate((w) => w is ChatFace && w.id == 'a');
    expect(maya, findsOneWidget, reason: 'by her run\'s last message');
    expect(find.byKey(const ValueKey('chat-face-dressed-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('decoration-fire-crown')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-face-dressed-c')), findsNothing);
    if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('../build/shader-cosmetics/chat.png'));

    // Settings › Appearance › Profile picture borders in chats off: the face alone until it is hovered.
    AppState.maybeOf(tester.element(maya))!.setFlag(ChatFace.framesKey, false);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('chat-face-dressed-a')), findsNothing);
    expect(find.byKey(const ValueKey('decoration-fire-crown')), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(maya));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('chat-face-dressed-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-face-dressed-c')), findsNothing);
    // And away: gone.
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('chat-face-dressed-a')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('where motion is turned down they stand still at their fullest: no clock runs for them', (tester) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, MediaQuery(data: const MediaQueryData(disableAnimations: true), child: _sheet()), 'shader-cosmetics-still', size: const Size(412, 900), dark: true, dir: '../build/shader-cosmetics');
    expect(IonClock.instance.users, 0);
    expect(find.byKey(ValueKey('decoration-${decorations.first}')), findsWidgets);
  });
}
