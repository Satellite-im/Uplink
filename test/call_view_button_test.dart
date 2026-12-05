// A call's view button (lib/ui/call_layouts.dart's CallViewMenu; Matt, 2026-12-04, asked whether a call gets a view
// button to switch to Grid, Speaker or Faces: "Add a view button"): in the header of a space's call beside its menu,
// and on the bar of a friend's or a group's call. Its menu offers the one that picks for itself and the three it
// picks among, with a check on the one this device has; a press keeps the choice and the call is drawn that way at
// once. Tried on a phone, a small phone, in a computer's pane and in a window, drawn left to right and right to left.
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/ui/call_layouts.dart';
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/space_designs/space_design.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';
import 'package:ghost_messaging/ui/voice_screen.dart';
import 'package:ghost_messaging/voice/channels.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

import '../tool/l10n.dart' as l10n;
import 'support/call_crowd.dart';
import 'support/space_call_harness.dart';

Finder keyed(String key) => find.byKey(ValueKey(key));

/// Where a run with --update-goldens writes the pages a test only measures; the ones kept are in test/shots.
const probes = '../build/call-view';

/// The top of a computer's pane, the space's chat under it.
const pane = Size(900, 520);
Widget inPane(Widget page) => Align(alignment: Alignment.topLeft, child: SizedBox(width: pane.width, height: pane.height, child: page));

/// What each view draws, by the key of its people.
const draws = {CallLayout.grid: 'call-grid', CallLayout.speaker: 'call-speaker', CallLayout.faces: 'call-faces'};

void main() {
  tearDown(() {
    Words.instance.setForTest('en', const {});
    Voice.instance.session = null;
    CallPeople.debugPicture = null;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> away(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  /// The device's choices, as the page drawn now has them.
  AppState choices(WidgetTester tester) => AppState.of(tester.element(find.byType(CallGround).first));

  /// The words of every row of the open menu, top to bottom: each row's name and its line.
  List<(String, String)> rows(WidgetTester tester) => [
        for (final l in CallLayout.offered)
          () {
            final words = tester.renderObjectList<RenderParagraph>(find.descendant(of: keyed('call-view-${l.name}'), matching: find.byType(RichText))).map((p) => p.text.toPlainText()).toList();
            return (words[0], words[1]);
          }(),
      ];

  /// The open menu is whole inside the window, under the header, and its rows are in the order offered with a check
  /// on [chosen] alone.
  void menuStands(WidgetTester tester, Size window, CallLayout? chosen, String why) {
    final menu = tester.getRect(keyed('call-view-menu'));
    expect(menu.left, greaterThanOrEqualTo(4), reason: why);
    expect(menu.right, lessThanOrEqualTo(window.width - 4), reason: why);
    expect(menu.bottom, lessThanOrEqualTo(window.height - 4), reason: why);
    expect(menu.top, greaterThanOrEqualTo(tester.getRect(keyed('call-view')).bottom), reason: 'under its button: $why');
    var before = menu.top;
    for (final l in CallLayout.offered) {
      final row = tester.getRect(keyed('call-view-${l.name}'));
      expect(row.top, greaterThanOrEqualTo(before - 0.5), reason: '${l.name}: $why');
      expect(menu.contains(row.topLeft) && menu.contains(row.bottomRight - const Offset(0.5, 0.5)), isTrue, reason: '${l.name}: $why');
      before = row.bottom;
      final check = find.descendant(of: keyed('call-view-${l.name}'), matching: keyed('call-view-chosen'));
      expect(check, l == chosen ? findsOneWidget : findsNothing, reason: '${l.name}: $why');
    }
    expect(keyed('call-view-list'), findsNothing, reason: 'the list is not a view to choose: $why');
  }

  group('a space\'s call', () {
    final where = <String, (Size, Widget Function(SpaceHarness h, int n))>{
      'phone': (SpaceHarness.phone, (h, n) => TelegramCall(call: crowd(h, n))),
      'small phone': (const Size(320, 568), (h, n) => TelegramCall(call: crowd(h, n))),
      'pane': (pane, (h, n) => inPane(TelegramCall(call: crowd(h, n, chatBelow: true)))),
      'window': (SpaceHarness.computer, (h, n) => TelegramCall(call: crowd(h, n))),
    };

    for (final place in where.entries) {
      for (final way in TextDirection.values) {
        testWidgets('${place.key}, ${way.name}: the view button is in the header before the menu\'s, the name still in the middle; its menu stands inside the window and each choice is kept and drawn', (tester) async {
          final h = await SpaceHarness.load(tester);
          addTearDown(tester.view.reset);
          final (size, page) = place.value;
          final why = '${place.key}, ${way.name}';
          final rtl = way == TextDirection.rtl;
          // Twenty-five with nobody on video: picked for itself that is faces, so each of the four draws differently
          // from the one before it.
          await h.shoot(tester, Directionality(textDirection: way, child: page(h, 25)), 'space-${place.key}-${way.name}', size: size, dark: true, dir: probes);
          expect(tester.takeException(), isNull, reason: why);
          expect(choices(tester).choice(CallLayout.pref, ''), '', reason: 'nothing chosen yet: $why');
          expect(keyed('call-faces'), findsOneWidget, reason: why);

          // The button: in the header, beside the menu's and before it as the app is read, the same size.
          final view = tester.getRect(keyed('call-view')), more = tester.getRect(find.bySemanticsLabel('More: invite, devices, settings, leave'));
          expect(view.size, more.size, reason: why);
          expect(view.center.dy, closeTo(more.center.dy, 0.5), reason: why);
          final t = tester.element(keyed('call-view')).tokens;
          if (rtl) {
            expect(view.left - more.right, closeTo(t.space(2), 0.5), reason: why);
          } else {
            expect(more.left - view.right, closeTo(t.space(2), 0.5), reason: why);
          }
          // Said to a screen reader by what it opens.
          expect(tester.getRect(find.bySemanticsLabel('Call layout')), view, reason: why);
          // The header's other buttons are where they were before it had this one: each level with the middle of the
          // header, the menu's at its far end and the way back (a pane has none) at its near end.
          final head = tester.getRect(find.descendant(of: find.byType(TelegramCall), matching: find.byType(CustomSingleChildLayout)).first);
          expect(head.height, 58, reason: why);
          expect(view.center.dy, closeTo(head.center.dy, 0.5), reason: why);
          expect(more.center.dy, closeTo(head.center.dy, 0.5), reason: why);
          expect(rtl ? more.left - head.left : head.right - more.right, closeTo(t.space(3), 0.5), reason: why);
          if (place.key == 'pane') {
            expect(find.bySemanticsLabel('Back'), findsNothing, reason: why);
          } else {
            final back = tester.getRect(find.bySemanticsLabel('Back'));
            expect(back.center.dy, closeTo(head.center.dy, 0.5), reason: why);
            expect(rtl ? head.right - back.right : back.left - head.left, closeTo(t.space(3), 0.5), reason: why);
          }
          // The space's name is in the middle of the header, as it was with one button either side of it.
          // (In a window the call is the part beside its chat, which has the space's name on it too.)
          final panel = tester.getRect(keyed('tg-voice-panel').evaluate().isEmpty ? find.byType(TelegramCall) : keyed('tg-voice-panel'));
          final name = tester.getRect(find.text('Friday hang').first);
          expect(name.center.dx, closeTo(panel.center.dx, 0.5), reason: 'the name in the middle: $why');
          expect(rtl ? name.left >= view.right : name.right <= view.left, isTrue, reason: 'the name clear of the buttons: $why');

          // Its menu: over the page, inside the window, the four in order, a check on the one that picks for itself
          // (what a device that never chose has).
          await tester.tap(keyed('call-view'));
          await settle(tester);
          expect(keyed('call-view-menu'), findsOneWidget, reason: why);
          menuStands(tester, size, CallLayout.auto, why);
          expect(rows(tester), [('Automatic', 'Picks the layout for you'), ('Grid', 'Everyone the same size'), ('Speaker', 'Whoever is talking, large'), ('Faces', 'Round faces, for a big call')], reason: why);
          await h.again(tester, 'space-${place.key}-${way.name}-menu', dark: true, dir: probes);
          // The header's own menu is not open with it.
          expect(find.text('Leave voice'), findsNothing, reason: why);

          // A press anywhere else puts it away and changes nothing.
          await tester.tapAt(Offset(size.width / 2, size.height - 20));
          await settle(tester);
          expect(keyed('call-view-menu'), findsNothing, reason: why);
          expect(choices(tester).choice(CallLayout.pref, ''), '', reason: why);
          expect(keyed('call-faces'), findsOneWidget, reason: why);

          // Each choice is kept on the device, the menu put away, and the call drawn that way at once.
          for (final l in [CallLayout.grid, CallLayout.speaker, CallLayout.faces]) {
            await tester.tap(keyed('call-view'));
            await settle(tester);
            await tester.tap(keyed('call-view-${l.name}'));
            await settle(tester);
            expect(tester.takeException(), isNull, reason: '${l.name}: $why');
            expect(keyed('call-view-menu'), findsNothing, reason: '${l.name}: $why');
            expect(choices(tester).choice(CallLayout.pref, ''), l.name, reason: why);
            for (final d in draws.entries) {
              expect(keyed(d.value), d.key == l ? findsOneWidget : findsNothing, reason: '${l.name} draws ${d.value}: $why');
            }
            // And the menu says so the next time it is opened.
            await tester.tap(keyed('call-view'));
            await settle(tester);
            menuStands(tester, size, l, '${l.name} chosen: $why');
            await tester.tapAt(Offset(size.width / 2, size.height - 20));
            await settle(tester);
          }
          // Back to the one that picks for itself: faces again, for this many with nobody on video.
          await tester.tap(keyed('call-view'));
          await settle(tester);
          await tester.tap(keyed('call-view-auto'));
          await settle(tester);
          expect(choices(tester).choice(CallLayout.pref, ''), 'auto', reason: why);
          expect(keyed('call-faces'), findsOneWidget, reason: why);

          // The header's own menu still opens, alone.
          await tester.tap(find.bySemanticsLabel('More: invite, devices, settings, leave'));
          await settle(tester);
          expect(find.text('Leave voice'), findsOneWidget, reason: why);
          expect(keyed('call-view-menu'), findsNothing, reason: why);
          await tester.tapAt(Offset(size.width / 2, size.height - 20));
          await settle(tester);
          expect(find.text('Leave voice'), findsNothing, reason: why);
          await away(tester);
        });
      }
    }
  });

  group('a friend\'s or a group\'s call', () {
    for (final (place, size) in [('phone', SpaceHarness.phone), ('small phone', const Size(320, 568)), ('window', SpaceHarness.computer)]) {
      for (final way in TextDirection.values) {
        testWidgets('$place, ${way.name}: the view button is at the far end of the page\'s bar, its menu hangs under it inside the window, and each choice is kept and drawn', (tester) async {
          final h = await SpaceHarness.load(tester);
          addTearDown(tester.view.reset);
          final why = '$place, ${way.name}';
          final rtl = way == TextDirection.rtl;
          Voice.instance.session = crowdSession(25);
          await h.shoot(tester, Directionality(textDirection: way, child: const VoiceScreen()), 'friend-$place-${way.name}', size: size, dark: true, dir: probes);
          expect(tester.takeException(), isNull, reason: why);
          expect(choices(tester).choice(CallLayout.pref, ''), '', reason: 'nothing chosen yet: $why');
          // What the one that picks for itself draws here: faces on a phone, for this many with nobody on video, and
          // a grid in a window, which has the room.
          final picked = draws.entries.singleWhere((d) => keyed(d.value).evaluate().isNotEmpty).key;
          expect(picked, place == 'window' ? CallLayout.grid : CallLayout.faces, reason: why);

          // The button: one of the bar's own, at its far end, level with the way back.
          expect(tester.widget(keyed('call-view')), isA<IconTap>(), reason: why);
          final view = tester.getRect(keyed('call-view')), back = tester.getRect(find.bySemanticsLabel('Back'));
          final t = tester.element(keyed('call-view')).tokens;
          expect(rtl ? view.left : size.width - view.right, closeTo(t.space(2), 0.5), reason: why);
          expect(view.center.dy, closeTo(back.center.dy, 0.5), reason: why);
          expect(view.size, back.size, reason: why);
          expect(tester.getRect(find.bySemanticsLabel('Call layout')), view, reason: why);

          // Its menu: under the button, its far corner under the button's, inside the window.
          await tester.tap(keyed('call-view'));
          await settle(tester);
          menuStands(tester, size, CallLayout.auto, why);
          final menu = tester.getRect(keyed('call-view-menu'));
          expect(menu.top, closeTo(view.bottom + t.space(1), 0.5), reason: why);
          expect(rtl ? menu.left : menu.right, closeTo(rtl ? view.left : view.right, 0.5), reason: why);
          expect(rows(tester).map((r) => r.$1), ['Automatic', 'Grid', 'Speaker', 'Faces'], reason: why);
          await h.again(tester, 'friend-$place-${way.name}-menu', dark: true, dir: probes);

          // A press anywhere else puts it away and changes nothing: not the choice, and not what is under the press
          // (the call's own buttons, here).
          await tester.tapAt(Offset(size.width / 2, size.height - 60));
          await settle(tester);
          expect(keyed('call-view-menu'), findsNothing, reason: why);
          expect(choices(tester).choice(CallLayout.pref, ''), '', reason: why);
          expect(Voice.instance.session, isNotNull, reason: 'still in the call: $why');

          for (final l in [CallLayout.grid, CallLayout.speaker, CallLayout.faces, CallLayout.auto]) {
            await tester.tap(keyed('call-view'));
            await settle(tester);
            await tester.tap(keyed('call-view-${l.name}'));
            await settle(tester);
            expect(tester.takeException(), isNull, reason: '${l.name}: $why');
            expect(keyed('call-view-menu'), findsNothing, reason: '${l.name}: $why');
            expect(choices(tester).choice(CallLayout.pref, ''), l.name, reason: why);
            final drawn = l == CallLayout.auto ? picked : l;
            for (final d in draws.entries) {
              expect(keyed(d.value), d.key == drawn ? findsOneWidget : findsNothing, reason: '${l.name} draws ${d.value}: $why');
            }
            await tester.tap(keyed('call-view'));
            await settle(tester);
            menuStands(tester, size, l, '${l.name} chosen: $why');
            await tester.tapAt(Offset(size.width / 2, size.height - 60));
            await settle(tester);
          }
          // The call's buttons are where they were, the dock under the people.
          expect(find.byType(CallDock), findsOneWidget, reason: why);
          await away(tester);
        });
      }
    }
  });

  testWidgets('in the light theme the menu is drawn dark, as everything on a call\'s black ground is; a choice made in one kind of call is the other\'s too', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    Color paper() => (tester.widget<Container>(keyed('call-view-menu')).decoration! as BoxDecoration).color!;
    Color ink(String row) => tester.renderObjectList<RenderParagraph>(find.descendant(of: keyed(row), matching: find.byType(RichText))).first.text.style!.color!;

    await h.shoot(tester, TelegramCall(call: crowd(h, 6)), 'light-space', dir: probes);
    await tester.tap(keyed('call-view'));
    await settle(tester);
    expect(paper().computeLuminance(), lessThan(0.05));
    expect(ink('call-view-grid').computeLuminance(), greaterThan(0.7));
    await h.again(tester, 'light-space-menu', dir: probes);
    await tester.tap(keyed('call-view-speaker'));
    await settle(tester);
    expect(keyed('call-speaker'), findsOneWidget);

    // The same device's other kind of call: one choice for every call.
    Voice.instance.session = crowdSession(6);
    await h.shoot(tester, const VoiceScreen(), 'light-friend', dir: probes, choices: const {CallLayout.pref: 'speaker'});
    expect(keyed('call-speaker'), findsOneWidget);
    await tester.tap(keyed('call-view'));
    await settle(tester);
    expect(paper().computeLuminance(), lessThan(0.05));
    expect(ink('call-view-grid').computeLuminance(), greaterThan(0.7));
    expect(find.descendant(of: keyed('call-view-speaker'), matching: keyed('call-view-chosen')), findsOneWidget);
    await h.again(tester, 'light-friend-menu', dir: probes);
    await away(tester);
  });

  testWidgets('a long name is cut short between the header\'s buttons, never drawn under them; a short one is in the middle', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final way in TextDirection.values) {
      for (final (size, name) in [(SpaceHarness.phone, 'The Saturday morning long run and coffee club'), (const Size(320, 568), 'Weekend board games'), (SpaceHarness.phone, 'Hi')]) {
        final why = '"$name" in ${size.width.round()}, ${way.name}';
        final call = crowd(h, 6);
        await h.shoot(tester, Directionality(textDirection: way, child: TelegramCall(call: SpaceCall(channel: VoiceChannel.make(name), people: call.people, levels: call.levels, changes: call.changes, since: call.since, onMinimize: () {}))), 'name-${name.length}-${size.width.round()}-${way.name}', size: size, dark: true, dir: probes);
        expect(tester.takeException(), isNull, reason: why);
        final words = tester.getRect(find.text(name)), view = tester.getRect(keyed('call-view')), back = tester.getRect(find.bySemanticsLabel('Back'));
        final (left, right) = way == TextDirection.rtl ? (view.right, back.left) : (back.right, view.left);
        expect(words.left, greaterThanOrEqualTo(left - 0.5), reason: why);
        expect(words.right, lessThanOrEqualTo(right + 0.5), reason: why);
        if (name == 'Hi') expect(words.center.dx, closeTo(size.width / 2, 0.5), reason: why);
      }
    }
    await away(tester);
  });

  testWidgets('the menu in the language the app is in: each view\'s name and line, and what the button is called', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const es = {
      'Call layout': 'Diseño de la llamada',
      'Automatic': 'Automático',
      'Grid': 'Cuadrícula',
      'Speaker': 'Orador',
      'Faces': 'Caras',
      'Picks the layout for you': 'Elige el diseño por ti',
      'Everyone the same size': 'Todos del mismo tamaño',
      'Whoever is talking, large': 'Quien habla, en grande',
      'Round faces, for a big call': 'Caras redondas, para una llamada grande',
    };
    for (final friend in [false, true]) {
      Words.instance.setForTest('es', es);
      Voice.instance.session = friend ? crowdSession(6) : null;
      await h.shoot(tester, friend ? const VoiceScreen() : TelegramCall(call: crowd(h, 6)), 'es-$friend', dark: true, dir: probes);
      expect(find.bySemanticsLabel('Diseño de la llamada'), findsOneWidget, reason: 'friend: $friend');
      await tester.tap(keyed('call-view'));
      await settle(tester);
      expect(rows(tester), [('Automático', 'Elige el diseño por ti'), ('Cuadrícula', 'Todos del mismo tamaño'), ('Orador', 'Quien habla, en grande'), ('Caras', 'Caras redondas, para una llamada grande')], reason: 'friend: $friend');
      expect(tester.takeException(), isNull, reason: 'friend: $friend');
      // Said to a screen reader in it too, with which one is chosen.
      final said = tester.getSemantics(find.descendant(of: keyed('call-view-auto'), matching: find.bySemanticsLabel('Automático')));
      expect(said.flagsCollection.isSelected.toBoolOrNull(), isTrue, reason: 'friend: $friend');
      final other = tester.getSemantics(find.descendant(of: keyed('call-view-grid'), matching: find.bySemanticsLabel('Cuadrícula')));
      expect(other.flagsCollection.isSelected.toBoolOrNull(), isFalse, reason: 'friend: $friend');
      await h.again(tester, 'es-$friend-menu', dark: true, dir: probes);
      Words.instance.setForTest('en', const {});
      await away(tester);
    }
  });

  test('every language the app has says each of the menu\'s words in its own', () {
    final words = ['Call layout', for (final l in CallLayout.offered) ...[l.label, l.hint]];
    expect(words.length, 9);
    final en = l10n.readArb(File('assets/l10n/app_en.arb'));
    for (final w in words) {
      expect(en[l10n.keyOf(w)], w, reason: 'in app_en.arb: $w');
    }
    for (final lang in Words.languages.keys.where((l) => l != 'en')) {
      final there = l10n.readArb(File('assets/l10n/app_$lang.arb'));
      for (final w in words) {
        expect(there[l10n.keyOf(w)]?.trim(), isNotEmpty, reason: '$lang: $w');
      }
      // No two of the four views are called the same thing.
      expect({for (final l in CallLayout.offered) there[l10n.keyOf(l.label)]}.length, 4, reason: lang);
    }
  });

  test('the views to choose between: the one that picks for itself first, then the three it picks among; the list is not one', () {
    expect(CallLayout.offered, [CallLayout.auto, CallLayout.grid, CallLayout.speaker, CallLayout.faces]);
    expect(CallLayout.offered.first, CallLayout.fallback);
    expect(CallLayout.offered.contains(CallLayout.list), isFalse);
    for (final l in CallLayout.offered) {
      expect(l.label, isNotEmpty);
      expect(l.hint, isNotEmpty, reason: l.name);
    }
    expect(CallLayout.pref, 'call_layout');
    // Chosen once, still drawn (a choice kept from before the view button), though no button offers it now.
    expect(CallLayout.of(AppState()..set(CallLayout.pref, 'list')), CallLayout.list);
  });
}
