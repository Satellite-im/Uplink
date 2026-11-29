import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/ui/common.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/list_harness.dart';

// GMFB-77, Android 0.12.51: "When I'm in a circle and I try to go back to my messages area by pressing the button on
// the top left it does nothing and I can only get there by going back". The arrow at the circle's top left goes back
// to the conversations, as Android's back does.

final _one = Circle(
  seed: '7' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'OnlyGhosts', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '7a' * 32, name: 'General', kind: SpaceKind.text),
  ]),
);

void main() {
  tearDown(() async {
    await Circles.instance.clear();
  });

  for (final (name, size, platform) in [('a phone', const Size(390, 800), 'android'), ('a computer', const Size(1100, 760), 'desktop')]) {
    testWidgets('on $name the circle\'s back arrow takes it back to the conversations', (tester) async {
      ListPhone([ListPhone.conversation(1, '+15550100', 'Call me when you land', name: 'Dad')]).install();
      Circles.instance.join(_one);
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, const AppShell(), AppState(), size: size, platform: platform);
      final shell = AppShellState.live!;
      shell.openCircle(_one);
      await settle(tester);
      expect(shell.circleOpen, isTrue);

      final arrow = find.descendant(of: find.byKey(ValueKey('circle-${_one.seed}')), matching: find.byWidgetPredicate((w) => w is IconTap && w.label == 'Back'));
      expect(arrow, findsOneWidget);
      await tester.tap(arrow, warnIfMissed: true);
      await settle(tester);
      expect(find.byKey(ValueKey('circle-${_one.seed}')), findsNothing, reason: 'the circle is put away');
      expect(shell.circleOpen, isFalse);
      expect(find.text('Dad'), findsWidgets, reason: 'the conversations are there again');
    });
  }
}
