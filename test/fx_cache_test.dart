import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/ui/fx_cache.dart';
import 'package:ghost_messaging/ui/name_tags.dart';
import 'package:glacier/glacier.dart';

// Matt, 2026-12-04: "any chat where my profile nameplate is rendered is laggy same with the profile border we need to
// significantly improve the performance of them". lib/ui/fx_cache.dart: each worn look drawn once a tick and that
// picture stamped on every copy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Widget> host(WidgetTester tester, Widget child) async {
    final accents = (await tester.runAsync(AccentSheets.load))!;
    final app = AppState()..setLook(Look.values.first);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2),
        child: GlacierTheme(sheet: accents.of(app), attrs: ghostAttrs(app, 'desktop'), child: child),
      ),
    );
  }

  Future<Uint8List> shot(WidgetTester tester, GlobalKey key) async {
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return bytes!.buffer.asUint8List();
    }))!;
  }

  /// How many pixels differ by more than a fraction of a pixel's move would make them, between drawn directly and from the kept picture: a piece reaching
  /// past the room kept round it would be cut off in the picture.
  int differing(Uint8List a, Uint8List b) {
    var n = 0;
    for (var i = 0; i < a.length; i += 4) {
      var d = 0;
      for (var j = 0; j < 4; j++) {
        final x = (a[i + j] - b[i + j]).abs();
        if (x > d) d = x;
      }
      if (d > 48) n++;
    }
    return n;
  }

  final pieces = <(String, Widget)>[
    for (final level in [1, 3, 5])
      for (final wings in ['prismatic', 'moonfae']) ...[
        ('galaxy plate $level $wings', NameTag('Matt Wisniewski', id: 'galaxy-$level-$wings-filigree', style: const TextStyle(fontSize: 15))),
        ('orbit plate $level $wings', NameTag('Matt Wisniewski', id: 'orbit-$level-$wings', style: const TextStyle(fontSize: 15))),
        ('lotus frame $level $wings', SizedBox.square(dimension: 120, child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [LotusDecoration(id: 'lotus-$level-$wings', face: 48, behind: true), LotusDecoration(id: 'lotus-$level-$wings', face: 48, behind: false)]))),
        ('orbit frame $level $wings', SizedBox.square(dimension: 120, child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [LotusDecoration(id: 'orbit-$level-$wings', face: 48, behind: true), LotusDecoration(id: 'orbit-$level-$wings', face: 48, behind: false)]))),
        ('star spine $level $wings', SizedBox(width: 340, height: 420, child: Stack(children: [Positioned.fill(child: CodedCardFrame(id: 'star-spine-$level-$wings', behind: true)), Positioned.fill(child: CodedCardFrame(id: 'star-spine-$level-$wings', behind: false))]))),
      ],
  ];

  for (final (says, piece) in pieces) {
    testWidgets('$says: the kept picture is the piece as drawn, nothing cut off', (tester) async {
      tester.view.physicalSize = const Size(1400, 1400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      NameTag.debugTime = 3.2;
      addTearDown(() {
        NameTag.debugTime = null;
        FxCache.enabled = true;
        FxCache.clear();
      });
      final key = GlobalKey();
      final page = await host(tester, RepaintBoundary(key: key, child: SizedBox(width: 700, height: 700, child: Center(child: piece))));
      // The plate shader and the fonts loaded first, so both are drawn with them.
      await tester.pumpWidget(page);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      FxCache.enabled = false;
      NameTag.debugTime = 3.2;
      await tester.pump();
      final direct = await shot(tester, key);
      FxCache.enabled = true;
      FxCache.clear();
      NameTag.debugTime = 3.2; // drawn again
      await tester.pump();
      final kept = await shot(tester, key);
      // Cut off, a pixel the piece draws is empty in the picture; drawn from a picture, the rest moves by a fraction of a
      // pixel at most, its edges a little softer.
      var missing = 0;
      for (var i = 3; i < direct.length; i += 4) {
        if (direct[i] > 96 && kept[i] < 8) missing++;
      }
      expect(missing, lessThan(40), reason: 'nothing the piece draws is missing from its picture');
      expect(differing(direct, kept), lessThan(direct.length ~/ 4 ~/ 500), reason: 'next to no pixel much changed');
    });
  }

  testWidgets('twenty of one person\'s plates and frames: each look drawn once, not twenty times', (tester) async {
    NameTag.debugTime = 1.0;
    addTearDown(() {
      NameTag.debugTime = null;
      FxCache.clear();
    });
    FxCache.clear();
    final before = FxCache.drawn;
    await tester.pumpWidget(await host(
      tester,
      SingleChildScrollView(
        child: Column(children: [
          for (var i = 0; i < 20; i++)
            Row(children: [
              SizedBox.square(dimension: 60, child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [LotusDecoration(id: 'lotus-5-moonfae', face: 40, behind: true), LotusDecoration(id: 'lotus-5-moonfae', face: 40, behind: false)])),
              NameTag('Matt', id: 'galaxy-5-moonfae-uplink', style: const TextStyle(fontSize: 14)),
            ]),
        ]),
      ),
    ));
    expect(FxCache.drawn - before, 3, reason: 'the frame behind the face, over it, and the plate');
    NameTag.debugTime = 1.5;
    await tester.pump();
    expect(FxCache.drawn - before, 6, reason: 'the next moment: each look once more');
  });
}
