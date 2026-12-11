import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/space_groups_ui.dart';
import 'package:ghost_messaging/ui/voice_screen.dart';
import 'package:ghost_messaging/voice/space_groups.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/space_call_harness.dart';

/// Spaces' groups (lib/voice/space_groups.dart, lib/ui/space_groups_ui.dart). Matt, 2026-11-16: "add grouping options
/// to spaces so we can group all of a servers spaces under one group". Discord servers linked by Uplink's bot were
/// taken out on 2026-12-10, in favour of the Discord plugin's workspaces in the rail.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    // The device's choices are written through the phone's channel; nothing answers it here.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
  });
  tearDown(() {
    SpaceGroups.instance.reset();
  });

  group('groups', () {
    test('make, move, rename, fold and delete, kept with the device\'s choices', () {
      final app = AppState();
      final g = SpaceGroups.instance..start(app);
      final a = VoiceChannel.make('Friday hang'), b = VoiceChannel.make('Study room'), c = VoiceChannel.make('Gym');
      final id = g.make('Weekend');
      g.move(a.seed, id);
      g.move(b.seed, id);
      expect(spaceRows([a, b, c]).map((r) => r is VoiceChannel ? r.name : (r as SpaceGroupHeading).name), ['Gym', 'Weekend', 'Friday hang', 'Study room']);
      g.fold(id, true);
      expect(spaceRows([a, b, c]).whereType<VoiceChannel>().map((c) => c.name), ['Gym'], reason: 'a folded group hides its spaces');
      expect((spaceRows([a, b, c])[1] as SpaceGroupHeading).count, 2, reason: 'its heading still counts them');
      g.rename(id, 'Weekends');
      // Read back as a fresh start would.
      SpaceGroups.instance.reset();
      final again = SpaceGroups.instance..start(app);
      expect(again.groups.single.name, 'Weekends');
      expect(again.groupOf(a.seed), id);
      expect(again.folded(id), isTrue);
      again.delete(id);
      expect(again.groupOf(a.seed), isNull, reason: 'its spaces go back to the top');
      expect(spaceRows([a, b, c]).whereType<VoiceChannel>().length, 3);
    });
  });

  testWidgets('pictures: the Spaces tab with a group', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final app = AppState();
    SpaceGroups.instance.start(app);
    final a = VoiceChannel.make('Friday hang'), b = VoiceChannel.make('Study room'), c = VoiceChannel.make('Gym');
    final id = SpaceGroups.instance.make('Weekend');
    SpaceGroups.instance.move(a.seed, id);
    SpaceGroups.instance.move(b.seed, id);
    Widget list() => ListView(children: [
          for (final r in spaceRows([a, b, c]))
            if (r is SpaceGroupHeading) SpaceGroupRow(heading: r) else VoiceRow(channel: r as VoiceChannel, onPress: () {}),
        ]);
    for (final dark in [false, true]) {
      await h.shoot(tester, list(), 'space-groups', dark: dark);
      expect(find.text('WEEKEND'), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
