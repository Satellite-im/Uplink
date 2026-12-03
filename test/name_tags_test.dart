import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/ui/name_tags.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

/// The name tags (lib/ui/name_tags.dart): twenty, each with its emblem; the plate as long as the name, short or long;
/// a tag this build hasn't got is the name alone.
void main() {
  const names = ['Jo', 'Maya Chen', 'xX_GalacticWanderer_Xx'];

  Widget sheet(List<NameplateStyle> plates) => Builder(
    builder: (context) {
      final t = context.tokens;
      final style = pageText(
        t,
        15,
        weight: 'semibold',
        color: t.color('app-ink'),
      );
      return ColoredBox(
        color: t.color('app-paper'),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in plates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          CosmeticCatalog.find(
                            CosmeticKind.nameplate,
                            s.id,
                          )!.label,
                          style: pageText(t, 12, color: t.color('app-ink-3')),
                        ),
                      ),
                      for (final n in names)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: NameTag(
                            n,
                            key: ValueKey('tag-${s.id}-$n'),
                            id: s.id,
                            style: style,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  test(
    'sixty-two plates: twenty with a medallion and an emblem, twenty slim, twenty bare, two on the name\'s own line',
    () {
      expect(nameplateStyles, hasLength(62));
      expect({for (final s in nameplateStyles) s.id}, hasLength(62));
      expect(nameplateStyles.where((s) => s.cap.slim), hasLength(20));
      expect(
        nameplateStyles.where((s) => s.cap == PlateCap.none && !s.inline),
        hasLength(20),
      );
      expect(
        [for (final s in nameplateStyles.where((s) => s.inline)) s.id],
        ['brackets', 'squiggle'],
      );
      for (final s in nameplateStyles) {
        if (s.cap != PlateCap.none && s.glyph == PlateGlyph.emblem)
          expect(
            nameTagEmblems[s.art],
            isNotEmpty,
            reason: '${s.id} has its emblem',
          );
        expect(
          CosmeticCatalog.find(CosmeticKind.nameplate, s.id)?.price,
          500,
          reason: '${s.id} is in the shop',
        );
      }
      expect(
        [for (final c in CosmeticCatalog.of(CosmeticKind.nameplate)) if (c.id != 'galaxy' && c.id != 'orbit') c.id],
        unorderedEquals([for (final s in nameplateStyles) s.id]),
        reason: 'the catalog has each, and only these, the Galaxy plate and the Orbit plate',
      );
    },
  );

  // Matt, 2026-12-02: "we should only have the bracket squiggle and this new nameplate not 60 of them".
  test('only Galaxy, Orbit, Brackets and Squiggle are sold; the sixty sold before stay with whoever bought one', () {
    expect([for (final c in CosmeticCatalog.forSale) if (c.kind == CosmeticKind.nameplate) c.id], ['galaxy', 'orbit', 'brackets', 'squiggle']);
    expect([for (final c in CosmeticCatalog.listed(CosmeticKind.nameplate, const [])) c.id], ['galaxy', 'orbit', 'brackets', 'squiggle'], reason: 'nothing retired is listed to someone without it');
    expect(CosmeticCatalog.of(CosmeticKind.nameplate).where((c) => c.retired), hasLength(60));
    final bolt = CosmeticCatalog.find(CosmeticKind.nameplate, 'bolt')!;
    expect(bolt.retired, isTrue);
    expect(CosmeticCatalog.offered(CosmeticKind.nameplate, const ['np:bolt']).map((c) => c.id), ['bolt'], reason: 'bought in 0.13.0: still theirs to wear');
    expect(CosmeticCatalog.listed(CosmeticKind.nameplate, const ['np:bolt']).map((c) => c.id), ['bolt', 'galaxy', 'orbit', 'brackets', 'squiggle']);
    expect(nameplateStyle('bolt'), isNotNull, reason: 'still drawn on whoever wears it');
  });

  test('the Galaxy plate: 5,000 Stardust, four levels after it bought in order, its wings and frame chosen, worn as galaxy-<level>-<wings>-<frame>', () {
    final galaxy = CosmeticCatalog.find(CosmeticKind.nameplate, 'galaxy')!;
    expect(galaxy.price, 5000);
    expect(galaxy.levels, [1000, 2000, 3000, 5000]);
    expect(galaxy.topLevel, 5);
    expect([for (var n = 1; n <= 5; n++) galaxy.levelItem(n)], ['np:galaxy', 'np:galaxy-2', 'np:galaxy-3', 'np:galaxy-4', 'np:galaxy-5']);
    expect(galaxy.levelIn(const []), 0);
    expect(galaxy.levelIn(const ['np:galaxy']), 1);
    expect(galaxy.levelIn(const ['np:galaxy', 'np:galaxy-2', 'np:galaxy-3']), 3);
    expect(galaxy.levelIn(const ['np:galaxy', 'np:galaxy-3']), 1, reason: 'a level counts only with the ones before it');
    expect(galaxy.priceOfLevel(1), 1000, reason: 'from level 1 to 2');
    expect(galaxy.priceOfLevel(4), 5000, reason: 'from level 4 to 5');
    expect(galaxy.priceOfLevel(5), isNull);
    expect(galaxy.wornId(level: 3, picked: ['moonfae', 'filigree']), 'galaxy-3-moonfae-filigree');
    expect(galaxy.shownId, 'galaxy-5-prismatic-uplink');
    expect(galaxy.isWorn('galaxy-3-moonfae-filigree'), isTrue);
    expect(galaxy.isWorn('wings'), isFalse);
    expect(CosmeticCatalog.find(CosmeticKind.nameplate, 'galaxy-2-prismatic-filigree')?.id, 'galaxy');
    // Every way it can be worn draws its plate, at its level; nothing else that looks like it does.
    for (var level = 1; level <= 5; level++) {
      for (final wings in GalaxyWings.values) {
        for (final frame in GalaxyFrame.values) {
          final id = galaxy.wornId(level: level, picked: [wings.name, frame.name]);
          final s = nameplateStyle(id);
          expect(s, isNotNull, reason: id);
          expect(s!.level, level, reason: id);
          expect(s.sig, wings == GalaxyWings.prismatic ? PlateSig.holo : PlateSig.fairy, reason: id);
          expect(s.trim, frame == GalaxyFrame.uplink ? PlateTrim.uplink : PlateTrim.filigree, reason: id);
          expect(s.fx.contains(PlateFx.stars), level == 5, reason: '$id: the sparkles come at level 5');
        }
      }
    }
    for (final id in ['galaxy', 'galaxy-0-prismatic-uplink', 'galaxy-6-prismatic-uplink', 'galaxy-3-glasswing-uplink', 'galaxy-3-moonfae-segments']) {
      expect(nameplateStyle(id), isNull, reason: id);
    }
  });

  // Matt, 2026-12-03: the Lotus frame "for both wing types ... with the same pricing as the nametag".
  test('the Lotus frame: a decoration priced and levelled as the Galaxy plate, its wings chosen from level 3, worn as lotus-<level>-<wings>', () {
    final lotus = CosmeticCatalog.find(CosmeticKind.decoration, 'lotus')!;
    final galaxy = CosmeticCatalog.find(CosmeticKind.nameplate, 'galaxy')!;
    expect((lotus.price, lotus.levels, lotus.style, lotus.coded), (galaxy.price, galaxy.levels, NameStyle.frame, true));
    expect([for (var n = 1; n <= 5; n++) lotus.levelItem(n)], ['d:lotus', 'd:lotus-2', 'd:lotus-3', 'd:lotus-4', 'd:lotus-5']);
    expect(lotus.choices.single.from, 3);
    expect(lotus.shownId, 'lotus-5-prismatic');
    expect(CosmeticCatalog.find(CosmeticKind.decoration, 'lotus-2-moonfae')?.id, 'lotus');
    for (var level = 1; level <= 5; level++) {
      for (final moonfae in [false, true]) {
        final f = lotusFrameOf(lotus.wornId(level: level, picked: [moonfae ? 'moonfae' : 'prismatic']));
        expect(f.id, 'lotus-$level-${moonfae ? 'moonfae' : 'prismatic'}');
        expect(f.moonfae, moonfae);
      }
    }
    expect(lotusFrameOf('lotus').id, 'lotus-5-prismatic', reason: 'shown whole before it is bought');
  });

  // Matt, 2026-12-03: "Let's go with version 54 and add it to the profile frames", "for the same prices as the others".
  test('the Star Spine profile frame: priced and levelled as the Galaxy plate, worn as star-spine-<level>-<wings>', () {
    final s = CosmeticCatalog.find(CosmeticKind.frame, 'star-spine')!;
    expect((s.price, s.style, s.coded), (5000, NameStyle.frame, true));
    expect(s.levels, [1000, 2000, 3000, 5000]);
    expect(s.levelItem(5), 'fr:star-spine-5');
    expect(s.shownId, 'star-spine-5-prismatic');
    expect(CosmeticCatalog.find(CosmeticKind.frame, 'star-spine-3-moonfae')?.id, 'star-spine');
    expect(starSpineOf('star-spine-2-moonfae').id, 'star-spine-2-moonfae');
    expect(starSpineOf('star-spine').id, 'star-spine-5-prismatic');
  });

  // Matt, 2026-12-03: "make the profile border frame for the wing variants spine end hidden behind the hexagon shape at
  // the top of the spine".
  test('the Star Spine\'s spine starts square at the core\'s middle where there is a core, slanted above the card where not', () {
    const card = Rect.fromLTWH(100, 100, 300, 500);
    final slanted = starSpineShape(card, 100);
    expect(slanted.body.getBounds().top, closeTo(92, 0.01), reason: 'from the band\'s top');
    final hidden = starSpineShape(card, 100, topAt: 110);
    expect(hidden.body.getBounds().top, closeTo(110, 0.01));
    expect(hidden.edge.getBounds().top, closeTo(110, 0.01));
    // The core's hexagon (0.32 units high, its sides 0.36 × cos 30° of that from its middle) covers the square top.
    final hub = 0.32 * 100 * 0.36 * 0.866, middle = card.left - 0.18 * 100 * 0.6;
    expect(hidden.body.getBounds().left, greaterThan(middle - hub));
    expect(hidden.body.getBounds().right, lessThan(middle + hub));
  });

  // Matt, 2026-12-03: the Orbit set "at half the price of the current galaxy / wing frames", then "list the orbit set
  // in the next update".
  test('the Orbit frame and the Orbit plate: half the Galaxy price, levelled apart, each worn as orbit-<level>-<wings>', () {
    for (final kind in [CosmeticKind.decoration, CosmeticKind.nameplate]) {
      final o = CosmeticCatalog.find(kind, 'orbit')!;
      expect(o.price, 2500, reason: '$kind');
      expect(o.levels, [500, 1000, 1500, 2500], reason: '$kind');
      expect(o.coded, isTrue, reason: '$kind');
      expect(o.choices.single.from, 3);
      expect(o.shownId, 'orbit-5-prismatic');
      expect(CosmeticCatalog.find(kind, 'orbit-2-moonfae')?.id, 'orbit');
    }
    expect(CosmeticCatalog.find(CosmeticKind.decoration, 'orbit')!.levelItem(3), 'd:orbit-3');
    expect(CosmeticCatalog.find(CosmeticKind.nameplate, 'orbit')!.levelItem(5), 'np:orbit-5');
    expect(orbitFrameOf('orbit-2-moonfae').id, 'orbit-2-moonfae');
    expect(orbitFrameOf('orbit').id, 'orbit-5-prismatic', reason: 'shown whole before it is bought');
    expect(orbitPlateOf('orbit-4-moonfae').moonfae, isTrue);
    expect(nameplateStyle('orbit-3-prismatic'), isNotNull, reason: 'worn, it is a plate');
    expect(nameplateStyle('orbit-6-prismatic'), isNull);
    expect(NameTag.standsOutOf('orbit-1-moonfae'), isTrue);
  });

  testWidgets('the Orbit frame and the Orbit plate at each of their levels, with either core', (tester) async {
    final h = await SpaceHarness.load(tester);
    Widget dressed(String id) => SizedBox.square(
          dimension: 150,
          child: Center(
            child: SizedBox.square(
              dimension: 100,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                OverflowBox(maxWidth: 200, maxHeight: 200, child: LotusDecoration(id: id, face: 100, behind: true)),
                Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF6A5ACD))),
                OverflowBox(maxWidth: 200, maxHeight: 200, child: LotusDecoration(id: id, face: 100, behind: false)),
              ]),
            ),
          ),
        );
    for (final dark in [false, true]) {
      await h.shoot(
        tester,
        Builder(builder: (context) => ColoredBox(
              color: context.tokens.color('app-paper'),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final wings in ['prismatic', 'moonfae']) ...[
                  Row(mainAxisSize: MainAxisSize.min, children: [for (var lv = 1; lv <= 5; lv++) dressed('orbit-$lv-$wings')]),
                  for (var lv = 1; lv <= 5; lv++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (final name in ['Al', 'Maya Chen', 'Bartholomew Featherstone'])
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: NameTag(name, id: 'orbit-$lv-$wings', style: const TextStyle(fontSize: 15))),
                      ]),
                    ),
                ],
              ]),
            )),
        'orbit-set',
        size: const Size(900, 1100),
        dark: dark,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the Lotus frame at each of its levels, with either wings, round a face', (tester) async {
    final h = await SpaceHarness.load(tester);
    Widget dressed(String id) => SizedBox.square(
          dimension: 150,
          child: Center(
            child: SizedBox.square(
              dimension: 100,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                OverflowBox(maxWidth: 200, maxHeight: 200, child: LotusDecoration(id: id, face: 100, behind: true)),
                Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF6A5ACD))),
                OverflowBox(maxWidth: 200, maxHeight: 200, child: LotusDecoration(id: id, face: 100, behind: false)),
              ]),
            ),
          ),
        );
    for (final dark in [false, true]) {
      await h.shoot(
        tester,
        Builder(builder: (context) => ColoredBox(
              color: context.tokens.color('app-paper'),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final wings in ['prismatic', 'moonfae']) Row(mainAxisSize: MainAxisSize.min, children: [for (var lv = 1; lv <= 5; lv++) dressed('lotus-$lv-$wings')]),
              ]),
            )),
        'lotus-frames',
        size: const Size(750, 300),
        dark: dark,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'every tag fits a short name and a long one: the plate grows with the name',
    (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      final groups = {
        'name-tags': nameplateStyles
            .where((s) => s.cap != PlateCap.none && !s.cap.slim)
            .toList(),
        'name-tags-slim': nameplateStyles.where((s) => s.cap.slim).toList(),
        'name-tags-bare': nameplateStyles
            .where((s) => s.cap == PlateCap.none && !s.inline)
            .toList(),
        'name-tags-inline': nameplateStyles.where((s) => s.inline).toList(),
      };
      for (final MapEntry(key: name, value: plates) in groups.entries) {
        for (final dark in [false, true]) {
          await h.shoot(
            tester,
            sheet(plates),
            name,
            size: const Size(980, 1300),
            dark: dark,
          );
          expect(tester.takeException(), isNull);
        }
        _checkStretch(tester, plates);
      }
    },
  );

  testWidgets('a tag this build has not got is the name alone', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(
      tester,
      Builder(
        builder: (context) => Center(
          child: NameTag(
            'Maya',
            id: 'from-a-newer-build',
            style: pageText(context.tokens, 15),
          ),
        ),
      ),
      'name-tags-unknown',
    );
    expect(find.text('Maya'), findsOneWidget);
    expect(
      find
          .byType(CustomPaint)
          .evaluate()
          .where((e) => (e.widget as CustomPaint).painter is NameplatePainter),
      isEmpty,
    );
  });
}

void _checkStretch(WidgetTester tester, List<NameplateStyle> plates) {
  for (final s in plates) {
    final short = tester.getSize(find.byKey(ValueKey('tag-${s.id}-Jo')));
    final long = tester.getSize(
      find.byKey(ValueKey('tag-${s.id}-xX_GalacticWanderer_Xx')),
    );
    expect(
      long.width,
      greaterThan(short.width + 100),
      reason: '${s.id} stretches',
    );
    expect(long.height, short.height, reason: '${s.id} keeps its height');
    expect(find.text('xX_GalacticWanderer_Xx'), findsWidgets);
  }
}
