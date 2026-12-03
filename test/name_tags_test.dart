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
    'sixty plates: twenty with a medallion and an emblem, twenty slim, twenty bare',
    () {
      expect(nameplateStyles, hasLength(60));
      expect({for (final s in nameplateStyles) s.id}, hasLength(60));
      expect(nameplateStyles.where((s) => s.cap.slim), hasLength(20));
      expect(
        nameplateStyles.where((s) => s.cap == PlateCap.none),
        hasLength(20),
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
        CosmeticCatalog.of(CosmeticKind.nameplate),
        hasLength(60),
        reason: 'the catalog has each, and only these',
      );
    },
  );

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
            .where((s) => s.cap == PlateCap.none)
            .toList(),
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
