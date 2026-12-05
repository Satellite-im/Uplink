import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/art/lucide_more.dart';
import 'package:ghost_messaging/ui/call_layouts.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart' show RoleTag;
import 'package:ghost_messaging/ui/ripple_avatar.dart';
import 'package:ghost_messaging/ui/space_designs/space_design.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';

import 'support/call_crowd.dart' show cameraStandIn;
import 'support/space_call_harness.dart';

/// The Telegram-like voice chat (lib/ui/space_designs/telegram.dart), the app's default call screen in its own colours:
/// drawn on a phone and a computer, full, alone, with the chat open and with video; its buttons do what they say; your
/// own face is there and moving when alone; the chat docked a third of a computer's window; no gradients; the app's
/// ripples on every face.
///
/// Its people are laid out as the layout that picks for itself unless the list was chosen (lib/ui/call_layouts.dart;
/// Matt, 2026-12-04, asked which is the default: "Automatic"). What is the list's own (a row's words, the videos over
/// or beside the list) is tried with the list chosen, and what the page holds to whatever the layout as a device that
/// never chose has it; the pictures kept in test/shots are of that, and the list's go beside the build.
void main() {
  const list = {CallLayout.pref: 'list'}, listShots = '../build/call-list';
  Finder keyed(String key) => find.byKey(ValueKey(key));

  Future<void> both(WidgetTester tester, SpaceHarness h, Widget Function() page, String name, {Size size = SpaceHarness.phone}) async {
    for (final dark in [false, true]) {
      await h.shoot(tester, page(), name, size: size, dark: dark);
      expect(tester.takeException(), isNull, reason: '$name dark: $dark');
    }
  }

  testWidgets('pictures: phone, computer, alone, chat, video', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    await both(tester, h, () => TelegramCall(call: h.call()), 'space-telegram-phone');
    await both(tester, h, () => TelegramCall(call: h.call()), 'space-telegram-computer', size: SpaceHarness.computer);
    await both(tester, h, () => TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-alone');
    await both(tester, h, () => TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-alone-computer', size: SpaceHarness.computer);
    // With cameras on: a stand-in where each one's picture would be, a test having no camera.
    CallPeople.debugPicture = cameraStandIn;
    addTearDown(() => CallPeople.debugPicture = null);
    await both(tester, h, () => TelegramCall(call: h.call(people: 5, video: const {'a', 'c', 'd'}, myVideo: true)), 'space-telegram-video');
    for (final id in ['me', 'a', 'c', 'd']) {
      expect(find.descendant(of: keyed('call-tile-$id'), matching: find.byType(CustomPaint)), findsWidgets, reason: '$id: a picture in the tile');
    }
    CallPeople.debugPicture = null;
    for (final dark in [false, true]) {
      await h.shoot(tester, TelegramCall(call: h.call()), 'space-telegram-chat-closed', dark: dark);
      await tester.tap(find.bySemanticsLabel('Chat'));
      await h.again(tester, 'space-telegram-chat', dark: dark);
      expect(find.text('Saving you a seat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  for (final layout in [CallLayout.fallback, CallLayout.list]) {
    testWidgets('the buttons write what they say (the people as ${layout.name})', (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final log = <String>[];
      final rows = layout == CallLayout.list;
      await h.shoot(tester, TelegramCall(call: h.call(log: log)), 'space-telegram-buttons', dir: rows ? listShots : 'shots', choices: {CallLayout.pref: layout.name});
      Future<void> tap(String label) async {
        await tester.tap(find.bySemanticsLabel(label).first);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tap('Mute');
      await tap('Video');
      await tap('Deafen');
      await tap('Leave');
      await tap('Back'); // the way back puts the call away (it was a chevron, Minimise)
      // The list's first row. Where everyone is a tile or a face, Invite is in the menu (below), and a button of its
      // own while alone (test/call_layouts_test.dart).
      if (rows) await tap('Invite to space');
      await tap('Maya Chen');
      await tap('More: invite, devices, settings, leave');
      await tap('Settings');
      await tap('More: invite, devices, settings, leave');
      await tap('Devices');
      await tap('More: invite, devices, settings, leave');
      await tap('Invite');
      expect(log, ['mute', 'video', 'deafen', 'leave', 'minimize', if (rows) 'invite', 'person a', 'settings', 'devices', 'invite']);

      // Held, a person opens too.
      log.clear();
      await tester.longPress(find.bySemanticsLabel('Sam Ortiz').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(log, ['person b']);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }

  // GMFB-78: the call in a short box over the chat (a computer's call with the chat under it): its menu draws past the
  // call's own edge, over what is under it, and every row of it is there to press.
  testWidgets('the header menu is not cut off by a short call: it lies over what is under the call', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final log = <String>[];
    const callHeight = 250.0;
    await h.shoot(
      tester,
      Column(children: [
        SizedBox(height: callHeight, child: ClipRect(child: TelegramCall(call: h.call(log: log, withChat: false)))),
        const Expanded(child: ColoredBox(color: Color(0xFF223344), child: SizedBox.expand())),
      ]),
      'space-telegram-menu-short',
      size: SpaceHarness.computer,
    );
    await tester.tap(find.bySemanticsLabel('More: invite, devices, settings, leave').first);
    await tester.pump(const Duration(milliseconds: 300));
    // The menu's own Leave, its last row, is wholly under the call's edge: the call's Leave button comes first.
    final leave = find.bySemanticsLabel(RegExp('^Leave')).last;
    expect(tester.getRect(leave).top, greaterThan(callHeight), reason: 'the menu reaches past the call');
    await tester.tap(leave);
    await tester.pump(const Duration(milliseconds: 300));
    expect(log, ['leave']);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  // GMFB-49 (Kevin: "muting should be split in communities"): which mute it is, on each person's row, and by its mark
  // on their tile where everyone is a tile.
  testWidgets('muted for everyone, muted for you and muted are told apart; a locked microphone says why when pressed', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final base = h.call(people: 0, withChat: false);
    const why = 'A moderator muted you for everyone. Only a moderator can unmute you.';
    final call = SpaceCall(
      channel: base.channel,
      levels: base.levels,
      changes: base.changes,
      muted: true,
      micLocked: true,
      micLockedWhy: why,
      people: const [
        SpacePerson(id: 'me', name: 'Me', me: true, muted: true, mutedForAll: true),
        SpacePerson(id: 'a', name: 'Maya Chen', muted: true, mutedForAll: true),
        SpacePerson(id: 'b', name: 'Sam Ortiz', muted: true, mutedForMe: true),
        SpacePerson(id: 'c', name: 'Riley', muted: true),
      ],
    );
    expect(SpaceWords.mutedIcon(call.people[1]), Lucide.lock);
    expect(SpaceWords.mutedIcon(call.people[2]), LucideMore.volumeX);
    expect(SpaceWords.mutedIcon(call.people[3]), LucideMore.micOff);
    await h.shoot(tester, TelegramCall(call: call), 'space-telegram-mutes', dir: listShots, choices: list);
    expect(find.text('muted for everyone'), findsNWidgets(2));
    expect(find.text('muted for you'), findsOneWidget);
    expect(find.text('muted'), findsOneWidget);
    await tester.tap(find.text('Muted by a moderator'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(why), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    // Everyone a tile: each one's mark is their own kind of mute's, and the locked microphone says why as it did.
    await h.shoot(tester, TelegramCall(call: call), 'space-telegram-mutes');
    expect(tester.takeException(), isNull);
    Finder mark(String id, LucideIcon icon) => find.descendant(of: keyed('call-tile-$id'), matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon));
    for (final (id, icon) in [('me', Lucide.lock), ('a', Lucide.lock), ('b', LucideMore.volumeX), ('c', LucideMore.micOff)]) {
      expect(mark(id, icon), findsOneWidget, reason: id);
      for (final other in {Lucide.lock, LucideMore.volumeX, LucideMore.micOff}.difference({icon})) {
        expect(mark(id, other), findsNothing, reason: '$id has one mark');
      }
    }
    await tester.tap(find.text('Muted by a moderator'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(why), findsOneWidget);
    // A stage's listener is locked by their role, not by a moderator.
    await h.shoot(tester, TelegramCall(call: SpaceCall(channel: base.channel, levels: base.levels, changes: base.changes, muted: true, micLocked: true, micLockedByRole: true, people: const [SpacePerson(id: 'me', name: 'Me', me: true, muted: true)])), 'space-telegram-listener');
    expect(find.text('Muted by a moderator'), findsNothing);
    expect(find.text('Your role can\'t speak'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a moderator\'s mute disables the microphone and says why', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final log = <String>[];
    await h.shoot(tester, TelegramCall(call: h.call(log: log, muted: true, micLocked: true)), 'space-telegram-locked');
    expect(find.text('Muted by a moderator'), findsOneWidget);
    await tester.tap(find.text('Muted by a moderator'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(log, isEmpty);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('deafened, the big button undeafens rather than muting you', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final log = <String>[];
    await h.shoot(tester, TelegramCall(call: h.call(log: log, deafened: true)), 'space-telegram-deafened');
    expect(find.text('Undeafen'), findsWidgets);
    expect(find.text('Tap to listen and speak'), findsOneWidget);
    expect(find.text('Unmute'), findsNothing);
    await tester.tap(find.text('Tap to listen and speak'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(log, ['deafen']);
    // The words a screen reader hears are the ones on the button.
    expect(find.bySemanticsLabel('Undeafen'), findsNWidgets(2));
    expect(find.bySemanticsLabel('Mute'), findsNothing);

    // Muted as well, undeafening brings back hearing only, and says so.
    await h.shoot(tester, TelegramCall(call: h.call(log: log, deafened: true, muted: true)), 'space-telegram-deafened-muted');
    expect(find.text('Tap to listen'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('on a computer the chat is docked open, a third of the window', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, TelegramCall(call: h.call()), 'space-telegram-docked', size: SpaceHarness.computer);
    final chat = tester.getSize(find.byKey(const ValueKey('tg-chat-panel')));
    final voice = tester.getSize(find.byKey(const ValueKey('tg-voice-panel')));
    expect(chat.width, closeTo(1280 / 3, 2));
    expect(voice.width, closeTo(1280 - chat.width, 2));
    expect(find.text('Saving you a seat'), findsOneWidget);
    // Closed, the voice chat takes the whole window; Chat opens it again at a third.
    await tester.tap(find.bySemanticsLabel('Close chat'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('tg-chat-panel')), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('tg-voice-panel'))).width, closeTo(1280, 1));
    await tester.tap(find.bySemanticsLabel('Chat'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(find.byKey(const ValueKey('tg-chat-panel'))).width, closeTo(1280 / 3, 2));
    await tester.pumpWidget(const SizedBox());
  });

  // GMFB-104 (tintin, Windows): in a short window the list was squeezed under a shared screen to a sliver.
  testWidgets('as the list, on a wide computer with video the people are a column beside it, the video all the height', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const short = Size(1400, 640);
    await h.shoot(tester, TelegramCall(call: h.call(people: 3, video: const {'a'})), 'space-telegram-video-side', size: short, dir: '../build/telegram', choices: list);
    final side = tester.getRect(find.byKey(const ValueKey('tg-people-side')));
    final video = tester.getRect(find.byKey(const ValueKey('tg-voice-panel')));
    expect(side.width, 300);
    expect(side.right, lessThanOrEqualTo(video.right));
    expect(side.height, greaterThan(300), reason: 'the column runs the panel\'s height, not a sliver');
    expect(find.text('Invite to space'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Narrow, under the video as before.
    await h.shoot(tester, TelegramCall(call: h.call(people: 3, video: const {'a'})), 'space-telegram-video-under', dir: '../build/telegram', choices: list);
    expect(find.byKey(const ValueKey('tg-people-side')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('the design has no gradients', () {
    final source = File('lib/ui/space_designs/telegram.dart').readAsStringSync();
    expect(source.contains('Gradient'), isFalse);
    expect(source.contains('ShaderMask'), isFalse);
  });

  testWidgets('faces are the app\'s rippling faces, alone too', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    // Everyone a tile: each one's face is the app's rippling face.
    await h.shoot(tester, TelegramCall(call: h.call()), 'space-telegram-faces');
    expect(tester.takeException(), isNull);
    for (final id in ['me', 'a', 'b', 'c', 'd']) {
      expect(find.descendant(of: keyed('call-tile-$id'), matching: find.byType(RippleAvatar)), findsOneWidget, reason: id);
    }
    await h.shoot(tester, TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-faces-alone');
    expect(find.descendant(of: keyed('call-alone'), matching: find.byType(RippleAvatar)), findsOneWidget);
    // The microphone wears the ripples too.
    expect(keyed('tg-mic-ripples'), findsOneWidget);
    // As the list.
    await h.shoot(tester, TelegramCall(call: h.call()), 'space-telegram-faces', dir: listShots, choices: list);
    expect(find.byType(SpaceFace), findsNWidgets(5 + 1)); // five in the list, Riley's video tile
    expect(find.byType(RippleAvatar), findsWidgets);
    await h.shoot(tester, TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-faces-alone', dir: listShots, choices: list);
    expect(find.byType(SpaceFace), findsNWidgets(2)); // the list's row and the big one
    expect(find.byKey(const ValueKey('tg-alone-me')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('tg-alone-me')), matching: find.byType(RippleAvatar)), findsOneWidget);
    expect(find.byKey(const ValueKey('tg-mic-ripples')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('alone, your own face is drawn and its ripples follow your voice', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    // As a device that never chose has it: you, that you wait, and the microphone's words; no row of your own.
    await h.shoot(tester, TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-alone-check');
    expect(tester.takeException(), isNull);
    final face = find.descendant(of: keyed('call-alone'), matching: find.byType(RippleAvatar));
    expect(face, findsOneWidget);
    expect(tester.widget<RippleAvatar>(face).level, closeTo(0.18, 0.001));
    expect(find.text('Waiting for others to join'), findsOneWidget);
    expect(find.text('Invite to space'), findsOneWidget);
    expect(find.text('Mic on'), findsOneWidget);
    expect(find.text('Just you'), findsOneWidget);
    h.levels.value = const {'me': 0};
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<RippleAvatar>(face).level, 0);
    h.levels.value = const {'a': 0.42, 'me': 0.18};
    // As the list.
    await h.shoot(tester, TelegramCall(call: h.call(people: 0, video: const {})), 'space-telegram-alone-check', dir: listShots, choices: list);
    expect(find.byKey(const ValueKey('tg-face-me')), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('talking'), findsOneWidget);
    expect(find.text('Waiting for others to join'), findsOneWidget);
    expect(find.text('Mic on'), findsOneWidget);
    expect(find.text('Just you'), findsOneWidget);
    h.levels.value = const {'me': 0};
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('listening'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('the words are the app\'s whatever the layout: the space\'s name, in voice, Mic on and Muted, a role by its colour and a guest', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final call = h.call();
    await h.shoot(tester, TelegramCall(call: call), 'space-telegram-words');
    expect(tester.takeException(), isNull);
    expect(find.text(call.channel.name), findsWidgets);
    expect(find.text('${call.people.length} in voice'), findsOneWidget);
    expect(find.text('Voice Chat'), findsNothing);
    expect(find.textContaining('participant'), findsNothing);
    expect(find.textContaining('members'), findsNothing);
    expect(find.text('speaking'), findsNothing);
    expect(find.text('Mic on'), findsOneWidget);
    expect(find.text('Tap to mute'), findsOneWidget);
    // No role tags and no crown, on a tile as on a row; Riley is a quiet "guest" on their own tile.
    expect(find.byType(RoleTag), findsNothing);
    expect(find.bySemanticsLabel('Owner'), findsNothing);
    expect(find.text('Owner'), findsNothing);
    expect(find.descendant(of: keyed('call-tile-c'), matching: find.text('guest')), findsOneWidget);
    expect(find.text('guest'), findsOneWidget);
    // Everyone by name, once.
    for (final p in call.people) {
      expect(find.descendant(of: keyed('call-tile-${p.id}'), matching: find.text(p.shown)), findsOneWidget, reason: p.id);
    }

    await h.shoot(tester, TelegramCall(call: h.call(muted: true)), 'space-telegram-muted');
    expect(find.text('Muted'), findsOneWidget);
    expect(find.text('Tap to unmute'), findsOneWidget);
    expect(find.text('Mic on'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('as the list, the words are the app\'s: the space\'s name, in voice, talking, Mic on and Muted, RoleTag', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final call = h.call();
    await h.shoot(tester, TelegramCall(call: call), 'space-telegram-words', dir: listShots, choices: list);
    // Headed by the space's name and how many are in voice, not "Voice Chat" and participants.
    expect(find.text(call.channel.name), findsWidgets);
    expect(find.text('${call.people.length} in voice'), findsOneWidget);
    expect(find.text('Voice Chat'), findsNothing);
    expect(find.textContaining('participant'), findsNothing);
    expect(find.textContaining('members'), findsNothing);
    expect(find.text('talking'), findsWidgets);
    expect(find.text('speaking'), findsNothing);
    expect(find.text('listening'), findsWidgets);
    expect(find.text('muted'), findsWidgets);
    expect(find.text('Mic on'), findsOneWidget);
    expect(find.text('Tap to mute'), findsOneWidget);
    expect(find.text('Invite to space'), findsOneWidget);
    // No role tags: names in their role's colour, and the owner (this device) has a crown alone (Matt, 2026-11-17:
    // "Don't show the badges for owner moderator etc, instead assign role colors like discord does and for the owner
    // just show a singlular crown icon"); Riley is a quiet "guest".
    expect(find.byType(RoleTag), findsNothing);
    // No crown: the owner shows by their role's colour alone (Matt, 2026-11-18: "Remove the crown icon").
    expect(find.bySemanticsLabel('Owner'), findsNothing);
    expect(find.text('Owner'), findsNothing);
    expect(find.text('guest'), findsOneWidget);

    await h.shoot(tester, TelegramCall(call: h.call(muted: true)), 'space-telegram-muted', dir: listShots, choices: list);
    expect(find.text('Muted'), findsOneWidget);
    expect(find.text('Tap to unmute'), findsOneWidget);
    expect(find.text('Mic on'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  // Matt, 2026-11-16: "the chatbar doesn't move up when in the chat section of a space".
  testWidgets('on a phone the chat\'s message bar stands above the keyboard', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, TelegramCall(call: h.call()), 'space-telegram-chat-closed');
    await tester.tap(find.bySemanticsLabel('Chat'));
    await h.again(tester, 'space-telegram-chat');
    final field = find.byType(EditableText);
    expect(field, findsOneWidget);
    final before = tester.getRect(field).bottom;
    // A keyboard 300 high comes up (the view's insets, in device pixels).
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final after = tester.getRect(field).bottom;
    expect(after, lessThanOrEqualTo(SpaceHarness.phone.height - 300), reason: 'above the keyboard');
    expect(after, greaterThan(SpaceHarness.phone.height - 300 - 80), reason: 'just above it, not far up');
    expect(after, lessThan(before));
    tester.view.resetViewInsets();
    await tester.pump();
    expect(tester.getRect(field).bottom, closeTo(before, 1), reason: 'back down when it goes');
    await tester.pumpWidget(const SizedBox());
  });
}
