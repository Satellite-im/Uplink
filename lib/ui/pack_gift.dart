/// A cosmetic pack given (lib/me/cosmetics.dart, CosmeticPack): said once, as the app opens after an update or as the
/// badge that gives it arrives, with the pack's picture and a press to put it on (Matt, 2026-11-30: "i want users to see
/// a popup when they update if they're an alpha user that states that they've been gifted the alpha cosmetic pack and
/// show this image with a "customize" button that takes them to where they can apply the pack").
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/cosmetics.dart';
import '../me/me.dart';
import 'common.dart';
import '../store_build.dart';

/// The choice kept once a pack's gift was said, so it is said once on each device.
String packGiftSeenKey(CosmeticPack pack) => 'pack_gift_${pack.badge}';

bool _showing = false;

/// Says each pack this person holds and hasn't been told of yet, one after another; [customize] opens where the pack
/// is put on (Profile › Look). Nothing where they hold none, or were told of all of them.
Future<void> showPackGiftsIfDue(BuildContext context, {required VoidCallback customize}) async {
  // Not in the App Store build (lib/store_build.dart): the Alpha pack's thanks "for testing Uplink early" reads as a
  // test version there (App Review 2.2). What the pack gives is worn all the same.
  if (_showing || StoreBuild.on) return;
  final app = AppState.of(context);
  final due = [for (final p in CosmeticPack.of(Me.instance.packs)) if (!app.flag(packGiftSeenKey(p), fallback: false)) p];
  if (due.isEmpty) return;
  _showing = true;
  try {
    for (final pack in due) {
      if (!context.mounted) return;
      // Kept as said before it shows: a pack is said once, whether the sheet is closed or Customize pressed.
      app.setFlag(packGiftSeenKey(pack), true);
      await showPackGift(context, pack, customize: customize);
    }
  } finally {
    _showing = false;
  }
}

/// The gift of [pack]: its picture, what it is, and Customize.
Future<void> showPackGift(BuildContext context, CosmeticPack pack, {required VoidCallback customize}) {
  final t = context.tokens;
  final screen = MediaQuery.sizeOf(context);
  return showChoices(
    context,
    header: Padding(
      key: ValueKey('pack-gift-${pack.badge}'),
      padding: EdgeInsets.fromLTRB(t.space(2), 0, t.space(2), t.space(2)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The picture as wide as the sheet allows (a small margin, the same above as beside it), no taller than 65% of
        // the screen.
        LayoutBuilder(builder: (context, box) {
          final w = math.min(box.maxWidth, screen.height * 0.65 * 3 / 4);
          return Padding(
            padding: EdgeInsets.only(top: t.space(2) + (box.maxWidth - w) / 2),
            child: Center(
              child: SizedBox(
                width: w,
                height: w * 4 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(t.radius('lg')),
                  child: Image.asset(pack.picture, fit: BoxFit.cover, semanticLabel: pack.label, gaplessPlayback: true),
                ),
              ),
            ),
          );
        }),
        SizedBox(height: t.space(3)),
        Tr('You\'ve been gifted the Alpha cosmetic pack', textAlign: TextAlign.center, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
        SizedBox(height: t.space(1)),
        Tr(
          'Thanks for testing Uplink early. A frame for your picture, a frame for your profile card and the Ion Thruster name effect are yours.',
          textAlign: TextAlign.center,
          style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.45),
        ),
      ]),
    ),
    choices: [
      Choice('Customize', Lucide.palette, customize),
      Choice('Later', Lucide.x, () {}),
    ],
  );
}
