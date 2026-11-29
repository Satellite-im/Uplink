import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/username_prompt.dart';
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

/// The drawer that asks someone with no username to pick one (Matt, 2026-11-29: "make it so that if a user hasn't
/// picked a username they get a prompt to set a username in a drawer with iconography and whatnot"): who is asked and
/// when, what the drawer shows, and what it says of a name that can't be had. Its picture is written to
/// test/shots/username-prompt-*.png with --update-goldens.
Future<Me> _me(String? username) async {
  final store = MemoryMeStore();
  if (username != null) store.set('me_username', username);
  final m = Me.forTest();
  await m.start(store, ValueNotifier(0), () => null);
  return m;
}

void main() {
  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  test('who is asked: someone with no username, whose name is this install\'s to choose, not put off this week', () async {
    final none = await _me(null), named = await _me('maya');
    final app = AppState();
    final now = DateTime(2026, 11, 29, 12);
    expect(usernamePromptDue(app, none, followsPhone: false, now: now), isTrue);
    expect(usernamePromptDue(app, named, followsPhone: false, now: now), isFalse);
    expect(usernamePromptDue(app, none, followsPhone: true, now: now), isFalse, reason: 'a paired computer takes its phone\'s');
    expect(usernamePromptDue(app, Me.forTest(), followsPhone: false, now: now), isFalse, reason: 'not loaded yet: nothing is known');
    // Put off: not for a week, then again.
    app.set(usernamePromptKey, '${now.millisecondsSinceEpoch}');
    expect(usernamePromptDue(app, none, followsPhone: false, now: now.add(const Duration(days: 6))), isFalse);
    expect(usernamePromptDue(app, none, followsPhone: false, now: now.add(const Duration(days: 7, minutes: 1))), isTrue);
  });

  testWidgets('the drawer says what a username is for, shows the name as it is typed, and Not now puts it off', (tester) async {
    final h = await SpaceHarness.load(tester);
    final me = (await tester.runAsync(() => _me(null)))!;
    Widget page() => Builder(
          builder: (context) => Center(
            child: GlacierPressable(
              key: const ValueKey('open'),
              onPressed: () => showUsernamePrompt(context, me: me),
              builder: (context, _) => const SizedBox(width: 80, height: 40),
            ),
          ),
        );
    for (final dark in [true, false]) {
      await h.shoot(tester, page(), 'username-prompt-closed', dark: dark, dir: '../build/shots');
      await tester.tap(find.byKey(const ValueKey('open')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await h.again(tester, 'username-prompt', dark: dark);
      if (dark) {
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    expect(find.byKey(const ValueKey('username-prompt')), findsOneWidget);
    expect(find.text('Pick your username'), findsOneWidget);
    expect(find.text('Friends can add you'), findsOneWidget);
    expect(find.text('3 to 20 letters, digits or _, starting with a letter.'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '@Maya_C');
    await tester.pump();
    expect(find.text('You\'ll be @maya_c'), findsOneWidget);
    // A name that can't be one is said, and nothing is asked of the relay.
    await tester.enterText(find.byType(EditableText), 'a');
    await tester.tap(find.byKey(const ValueKey('username-prompt-save')));
    await tester.pump();
    expect(find.text('3 to 20 letters, digits or _, starting with a letter.'), findsOneWidget);
    expect(me.username, isNull);
    final app = AppState.of(tester.element(find.byKey(const ValueKey('open'), skipOffstage: false)));
    expect(app.choice(usernamePromptKey, ''), isEmpty);
    await tester.tap(find.byKey(const ValueKey('username-prompt-later')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('username-prompt')), findsNothing);
    expect(usernamePromptDue(app, me, followsPhone: false), isFalse, reason: 'put off');
  });
}
