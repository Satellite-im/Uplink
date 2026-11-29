import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_kit.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';

/// A menu is a finger's hold and a mouse's other button alike, everywhere (Matt, 2026-11-29: "Audit the whole app and
/// add right click and press and hold context menus everywhere it makes sense like circles, spaces etc"): the kit's
/// press (GlacierPressable) answers both with the one thing, and a settings row (lib/kit/settings_kit.dart) can have
/// a menu of its own, with a press or without, or say that its press is its menu.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> show(WidgetTester tester, Widget child) async {
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, Center(child: child), AppState());
  }

  testWidgets('what a control brings up held, it brings up on the other button', (tester) async {
    var pressed = 0, menus = 0;
    await show(tester, GlacierPressable(onPressed: () => pressed++, onLongPress: () => menus++, builder: (context, _) => const SizedBox(key: ValueKey('it'), width: 120, height: 48)));
    final it = find.byKey(const ValueKey('it'));
    await tester.tap(it, buttons: kSecondaryButton);
    expect((pressed, menus), (0, 1));
    await tester.longPress(it);
    expect((pressed, menus), (0, 2));
    await tester.tap(it);
    expect((pressed, menus), (1, 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a control with nothing to bring up does nothing on the other button', (tester) async {
    var pressed = 0;
    await show(tester, GlacierPressable(onPressed: () => pressed++, builder: (context, _) => const SizedBox(key: ValueKey('it'), width: 120, height: 48)));
    await tester.tap(find.byKey(const ValueKey('it')), buttons: kSecondaryButton, warnIfMissed: false);
    expect(pressed, 0);
  });

  testWidgets('a settings row has its menu, with a press or without, or its press is its menu', (tester) async {
    final said = <String>[];
    await show(
      tester,
      Column(mainAxisSize: MainAxisSize.min, children: [
        SettingRow(key: const ValueKey('both'), label: 'Both', onPress: () => said.add('both press'), onMenu: () => said.add('both menu')),
        SettingRow(key: const ValueKey('menu'), label: 'Menu alone', onMenu: () => said.add('alone menu')),
        SettingRow(key: const ValueKey('same'), label: 'Press is menu', pressIsMenu: true, onPress: () => said.add('same')),
        SettingRow(key: const ValueKey('plain'), label: 'Plain', onPress: () => said.add('plain')),
      ]),
    );
    for (final row in ['both', 'menu', 'same', 'plain']) {
      await tester.tap(find.byKey(ValueKey(row)), buttons: kSecondaryButton);
      await tester.longPress(find.byKey(ValueKey(row)));
    }
    // A row that goes somewhere when pressed goes nowhere on the other button or a hold.
    expect(said, ['both menu', 'both menu', 'alone menu', 'alone menu', 'same', 'same']);
    await tester.tap(find.byKey(const ValueKey('both')));
    expect(said.last, 'both press');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a row with a control and no press has its menu, and the control its own tap', (tester) async {
    var menus = 0, taps = 0;
    await show(
      tester,
      SizedBox(
        width: 300,
        child: SettingRow(
          key: const ValueKey('probe'),
          label: 'With a control',
          onMenu: () => menus++,
          control: GlacierPressable(onPressed: () => taps++, builder: (context, _) => const ColoredBox(key: ValueKey('control'), color: Color(0xFF000000), child: SizedBox(width: 40, height: 24))),
        ),
      ),
    );
    await tester.tap(find.text('With a control'), buttons: kSecondaryButton);
    expect((menus, taps), (1, 0));
    await tester.tap(find.byKey(const ValueKey('control')));
    expect((menus, taps), (1, 1));
  });
}
