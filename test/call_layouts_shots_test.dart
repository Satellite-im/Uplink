// Every way a call's people are laid out (lib/ui/call_layouts.dart), drawn with 2, 6, 12, 25 and 50 people in it, on a
// phone and in a computer's pane, with video off and on, with a screen shared and alone, to be looked at side by side
// (Matt, 2026-12-04: "come up with a few alternate versions for calls that automaticlaly fits a lot of users").
//
//   THEME_SHOTS=1 flutter test test/call_layouts_shots_test.dart
//
// keeps the pictures at build/themes/call-layouts/<where>-<what>-<people>-<layout>.png, and lays them side by side,
// a layout to a column, in build/themes/call-layouts/sheets/. Without THEME_SHOTS each is still drawn, and fails on
// anything that does not fit.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ui/call_layouts.dart';
import 'package:ghost_messaging/ui/screen_share.dart';
import 'package:ghost_messaging/ui/space_designs/telegram.dart';
import 'package:ghost_messaging/ui/voice_screen.dart';
import 'package:ghost_messaging/voice/channels.dart';

import 'support/call_crowd.dart';
import 'support/drawn_ink.dart';
import 'support/space_call_harness.dart';

/// Where a shared screen's picture would be: a window with a side column and lines of words, 16:9, whole on black.
Widget screenStandIn() => ColoredBox(
      color: const Color(0xFF000000),
      child: Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: LayoutBuilder(builder: (context, box) {
            final u = box.maxWidth / 100;
            Widget line(double w, Color c) => Container(width: w * u, height: 1.6 * u, margin: EdgeInsets.only(bottom: 1.5 * u), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(u)));
            return ColoredBox(
              color: const Color(0xFFF4F4F6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(height: 4.5 * u, color: const Color(0xFFDADAE0)),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(width: 22 * u, color: const Color(0xFFE9E9EE), padding: EdgeInsets.all(2.5 * u), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final w in <double>[14, 11, 15, 9, 13, 12, 10]) line(w, const Color(0xFFB9B9C4))])),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.all(4 * u),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          line(34, const Color(0xFF2B2B33)),
                          SizedBox(height: 2 * u),
                          for (final w in <double>[62, 58, 64, 40, 0, 60, 55, 30]) w == 0 ? SizedBox(height: 2.5 * u) : line(w, const Color(0xFF9A9AA6)),
                          SizedBox(height: 2 * u),
                          Container(width: 44 * u, height: 10 * u, decoration: BoxDecoration(color: const Color(0xFF4F5BD5), borderRadius: BorderRadius.circular(1.5 * u))),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ]),
            );
          }),
        ),
      ),
    );

/// Pictures the tests below kept, side by side on one sheet named [name]: [across] is written over the columns, and
/// each of [down] is what is written before a row and the pictures in it, every one drawn [cell] large. Kept in
/// build/themes/call-layouts/sheets, two dots to a point.
Future<void> sheet(WidgetTester tester, String name, {required String title, required String about, required List<String> across, required List<(String, List<String>)> down, required Size cell}) async {
  const dir = 'build/themes/call-layouts';
  final pictures = <String, ui.Image>{};
  await tester.runAsync(() async {
    for (final row in down) {
      for (final f in row.$2) {
        final file = File('$dir/$f.png');
        if (!file.existsSync()) continue;
        final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
        pictures[f] = (await codec.getNextFrame()).image;
        codec.dispose();
      }
    }
  });
  const gutter = 118.0, gap = 14.0, head = 84.0, cap = 32.0, edge = 26.0;
  final size = Size(edge * 2 + gutter + across.length * cell.width + (across.length - 1) * gap, edge * 2 + head + cap + down.length * cell.height + (down.length - 1) * gap);
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.view.padding = FakeViewPadding.zero;
  TextStyle words(double size, {FontWeight weight = FontWeight.w600, Color color = const Color(0xFFECECF0)}) => TextStyle(fontFamily: 'Inter Variable', fontSize: size, fontWeight: weight, color: color, decoration: TextDecoration.none, height: 1.25);
  final key = ValueKey('sheet-$name');
  await tester.pumpWidget(Directionality(
    key: key,
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF1B1B1F),
      child: Padding(
        padding: const EdgeInsets.all(edge),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: head,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, style: words(25, weight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: words(15, weight: FontWeight.w400, color: const Color(0xFFA4A4AE))),
            ]),
          ),
          SizedBox(
            height: cap,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(width: gutter),
              for (var i = 0; i < across.length; i++) ...[if (i > 0) const SizedBox(width: gap), SizedBox(width: cell.width, child: Text(across[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: words(16)))],
            ]),
          ),
          for (var r = 0; r < down.length; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: gutter, child: Padding(padding: const EdgeInsets.only(right: 10), child: Text(down[r].$1, style: words(16)))),
              for (var i = 0; i < down[r].$2.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Container(
                  width: cell.width,
                  height: cell.height,
                  foregroundDecoration: BoxDecoration(border: Border.all(color: const Color(0xFF3A3A42))),
                  child: pictures[down[r].$2[i]] == null ? null : RawImage(image: pictures[down[r].$2[i]], fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                ),
              ],
            ]),
          ],
        ]),
      ),
    ),
  ));
  await tester.pump();
  expect(tester.takeException(), isNull, reason: name);
  (await Drawn.of(tester, find.byKey(key).evaluate().single)).keep('$dir/sheets/$name.png');
  await tester.pumpWidget(const SizedBox());
  for (final picture in pictures.values) {
    picture.dispose();
  }
}

void main() {
  final shots = Platform.environment['THEME_SHOTS'] == '1';

  setUp(() => CallPeople.debugPicture = cameraStandIn);
  tearDown(() {
    CallPeople.debugPicture = null;
    Voice.instance.session = null;
  });

  Future<void> keep(WidgetTester tester, String name) async {
    if (!shots) return;
    (await Drawn.of(tester, find.byType(WidgetsApp).evaluate().single)).keep('build/themes/call-layouts/$name.png');
  }

  /// Draws [page] with [layout] chosen, and keeps its picture.
  Future<void> draw(WidgetTester tester, SpaceHarness h, Widget page, String name, CallLayout layout, {Size size = SpaceHarness.phone, bool dark = true, Map<String, String> choices = const {}}) async {
    await h.shoot(tester, page, 'call-layouts-$name-${layout.name}', size: size, dark: dark, choices: {CallLayout.pref: layout.name, ...choices});
    expect(tester.takeException(), isNull, reason: '$name, ${layout.name}');
    await keep(tester, '$name-${layout.name}');
  }

  Future<void> away(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  /// The top of a computer's pane, the space's chat under it: 66% of an 800-high window beside the list.
  const pane = Size(900, 520);
  Widget inPane(Widget page) => Align(alignment: Alignment.topLeft, child: SizedBox(width: pane.width, height: pane.height, child: page));

  for (final n in [2, 6, 12, 25, 50]) {
    testWidgets('a space\'s call with $n, each layout, on a phone and in a pane', (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      final video = (n / 3).ceil();
      for (final layout in CallLayout.values) {
        await draw(tester, h, TelegramCall(call: crowd(h, n)), 'phone-voice-$n', layout);
        await draw(tester, h, TelegramCall(call: crowd(h, n, video: video, myVideo: true)), 'phone-video-$n', layout);
        await draw(tester, h, inPane(TelegramCall(call: crowd(h, n, chatBelow: true))), 'pane-voice-$n', layout, size: pane);
        await draw(tester, h, inPane(TelegramCall(call: crowd(h, n, video: video, myVideo: true, chatBelow: true))), 'pane-video-$n', layout, size: pane);
      }
      await away(tester);
    });

    testWidgets('a friend\'s or a group\'s call with $n, each layout', (tester) async {
      final h = await SpaceHarness.load(tester);
      addTearDown(tester.view.reset);
      Voice.instance.session = crowdSession(n);
      for (final layout in CallLayout.values) {
        await draw(tester, h, const VoiceScreen(), 'friend-phone-$n', layout);
        await draw(tester, h, const VoiceScreen(), 'friend-pane-$n', layout, size: const Size(900, 700));
      }
      await away(tester);
    });
  }

  testWidgets('a screen shared, each layout', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final layout in CallLayout.values) {
      for (final n in [8, 25]) {
        Widget stage(bool desk) => ScreenStage(name: 'Maya Chen', stream: null, onBack: () {}, onPin: () {}, desk: desk, picture: screenStandIn());
        await draw(tester, h, TelegramCall(call: crowd(h, n), stage: stage(false)), 'phone-screen-$n', layout);
        await draw(tester, h, inPane(TelegramCall(call: crowd(h, n, chatBelow: true), stage: stage(true))), 'pane-screen-$n', layout, size: pane);
      }
    }
    await away(tester);
  });

  testWidgets('alone, connecting and in the light theme, each layout', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    for (final layout in CallLayout.values) {
      await draw(tester, h, TelegramCall(call: crowd(h, 1)), 'phone-alone-1', layout);
      await draw(tester, h, inPane(TelegramCall(call: crowd(h, 1, chatBelow: true))), 'pane-alone-1', layout, size: pane);
      await draw(tester, h, TelegramCall(call: crowd(h, 4, coming: 5)), 'phone-coming-9', layout);
      // The app in its light theme: the call is black all the same, the chat beside it the app's own paper.
      await draw(tester, h, TelegramCall(call: crowd(h, 12, video: 4)), 'phone-light-12', layout, dark: false);
      await draw(tester, h, TelegramCall(call: crowd(h, 12, video: 4)), 'window-light-12', layout, size: SpaceHarness.computer, dark: false);
      await draw(tester, h, TelegramCall(call: crowd(h, 25, video: 6)), 'window-video-25', layout, size: SpaceHarness.computer);
    }
    await away(tester);
  });

  // Cameras on a phone: a tile is the shape of the picture in it, all of it shown (GMFB-71), upright from a phone
  // held upright and wide from a computer. As a device that never chose has a call, and as the list has it.
  testWidgets('cameras on a phone, upright and wide, where nobody chose and as the list', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const upright = 9 / 16, wide = 16 / 9;
    for (final layout in [CallLayout.fallback, CallLayout.list]) {
      await draw(tester, h, TelegramCall(call: crowd(h, 2, video: 1, myVideo: true, shapes: const {'me': upright, 'p0': upright})), 'phone-shapes-2', layout);
      await draw(tester, h, TelegramCall(call: crowd(h, 3, video: 2, myVideo: true, shapes: const {'me': upright, 'p0': wide, 'p1': upright})), 'phone-shapes-3', layout);
      await draw(tester, h, TelegramCall(call: crowd(h, 4, video: 3, myVideo: true, shapes: const {'me': upright, 'p0': upright, 'p1': upright, 'p2': upright})), 'phone-shapes-4', layout);
      await draw(tester, h, TelegramCall(call: crowd(h, 6, video: 2, myVideo: true, shapes: const {'me': upright, 'p0': wide, 'p1': upright})), 'phone-shapes-6', layout);
      // One camera among faces: everyone's tile as it is with none on.
      await draw(tester, h, TelegramCall(call: crowd(h, 6, video: 1, shapes: const {'p0': upright})), 'phone-shapes-6one', layout);
    }
    await away(tester);
  });

  // The view button (Matt, 2026-12-04: "Add a view button"): the call as a device that never chose has it, its menu
  // open, and the call after each of the three is chosen there; a space's call and a friend's or a group's.
  testWidgets('the view button and its menu, in a space\'s call and a friend\'s', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    Finder keyed(String key) => find.byKey(ValueKey(key));
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> walk(Widget page, String name, {Size size = SpaceHarness.phone, bool dark = true, bool every = true}) async {
      await h.shoot(tester, page, 'call-view-$name', size: size, dark: dark);
      expect(tester.takeException(), isNull, reason: name);
      await keep(tester, 'view-$name-as-it-opens');
      await tester.tap(keyed('call-view'));
      await settle();
      expect(keyed('call-view-menu'), findsOneWidget, reason: name);
      await keep(tester, 'view-$name-menu');
      if (!every) return;
      for (final l in [CallLayout.grid, CallLayout.speaker, CallLayout.faces]) {
        await tester.tap(keyed('call-view-${l.name}'));
        await settle();
        expect(tester.takeException(), isNull, reason: '$name, ${l.name}');
        await keep(tester, 'view-$name-${l.name}');
        await tester.tap(keyed('call-view'));
        await settle();
      }
    }

    await walk(TelegramCall(call: crowd(h, 12, video: 3, myVideo: true)), 'space-phone');
    Voice.instance.session = crowdSession(12);
    await walk(const VoiceScreen(), 'friend-phone');
    Voice.instance.session = null;
    await walk(TelegramCall(call: crowd(h, 12, video: 3, myVideo: true)), 'space-window', size: SpaceHarness.computer, every: false);
    await walk(TelegramCall(call: crowd(h, 12, video: 3, myVideo: true)), 'space-window-light', size: SpaceHarness.computer, dark: false, every: false);
    await walk(Directionality(textDirection: TextDirection.rtl, child: TelegramCall(call: crowd(h, 12, video: 3, myVideo: true))), 'space-phone-rtl', every: false);
    Voice.instance.session = crowdSession(12);
    await walk(const Directionality(textDirection: TextDirection.rtl, child: VoiceScreen()), 'friend-phone-rtl', every: false);
    await away(tester);
  });

  // Last, the pictures above side by side: on a phone a layout to a column and a call's size to a row; on a computer,
  // whose pictures are wide, a layout to a row.
  testWidgets('the pictures side by side, a layout beside the next', (tester) async {
    if (!shots) return;
    await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const layouts = CallLayout.values;
    String named(CallLayout l) => l == CallLayout.list ? 'List (as it was)' : (l == CallLayout.fallback ? '${l.label} (the default)' : l.label);
    final columns = [for (final l in layouts) named(l)];
    const phone = Size(206, 446), paned = Size(540, 312), tall = Size(540, 420), window = Size(640, 400);
    List<(String, List<String>)> byPeople(String what, List<int> sizes) => [for (final n in sizes) ('$n ${n == 1 ? 'person' : 'people'}', [for (final l in layouts) '$what-$n-${l.name}'])];
    List<(String, List<String>)> byLayout(List<String> whats) => [for (final l in layouts) (named(l), [for (final w in whats) '$w-${l.name}'])];
    const same = 'The call\'s buttons are the same in every one. Automatic picks among Grid, Faces and Speaker by itself.';

    await sheet(tester, '1-phone-voice', title: 'A space\'s call on a phone, nobody on video', about: same, across: columns, down: byPeople('phone-voice', [2, 6, 12, 25, 50]), cell: phone);
    await sheet(tester, '2-phone-video', title: 'A space\'s call on a phone, a third of them on video', about: same, across: columns, down: byPeople('phone-video', [2, 6, 12, 25, 50]), cell: phone);
    await sheet(tester, '3-computer-voice', title: 'A space\'s call on a computer, over its chat, nobody on video', about: same, across: ['6 people', '25 people', '50 people'], down: byLayout(['pane-voice-6', 'pane-voice-25', 'pane-voice-50']), cell: paned);
    await sheet(tester, '4-computer-video', title: 'A space\'s call on a computer, over its chat, a third of them on video', about: same, across: ['6 people', '25 people', '50 people'], down: byLayout(['pane-video-6', 'pane-video-25', 'pane-video-50']), cell: paned);
    await sheet(tester, '5-phone-screen-shared', title: 'A screen shared, on a phone', about: 'Speaker and Automatic keep the people and the buttons beside it; the others lay it over the call, as the list always did.', across: columns, down: byPeople('phone-screen', [8, 25]), cell: phone);
    await sheet(tester, '6-computer-screen-shared', title: 'A screen shared, on a computer', about: 'Only Speaker takes it in among the people; Automatic leaves it over the call there, where it is far larger.', across: ['8 people', '25 people'], down: byLayout(['pane-screen-8', 'pane-screen-25']), cell: paned);
    await sheet(tester, '7-friend-phone', title: 'A friend\'s or a group\'s call on a phone', about: 'Its dock is the same in every one.', across: columns, down: byPeople('friend-phone', [2, 6, 12, 25, 50]), cell: phone);
    await sheet(tester, '8-friend-computer', title: 'A friend\'s or a group\'s call on a computer', about: 'Its dock is the same in every one.', across: ['6 people', '25 people', '50 people'], down: byLayout(['friend-pane-6', 'friend-pane-25', 'friend-pane-50']), cell: tall);
    await sheet(tester, '9-phone-alone-connecting-light', title: 'Alone, still connecting, and the app in its light theme', about: 'The call is black whatever the app\'s theme.', across: columns, down: [('Alone', [for (final l in layouts) 'phone-alone-1-${l.name}']), ('4 here, 5 still coming', [for (final l in layouts) 'phone-coming-9-${l.name}']), ('Light theme, 12 people', [for (final l in layouts) 'phone-light-12-${l.name}'])], cell: phone);
    await sheet(tester, '10-computer-window', title: 'A whole window, the chat docked beside the call', about: 'The call is black whatever the app\'s theme; the chat beside it stays the app\'s own.', across: ['Light theme, 12 people, 4 on video', 'Dark theme, 25 people, 6 on video'], down: byLayout(['window-light-12', 'window-video-25']), cell: window);
    await sheet(tester, '11-phone-cameras-whole', title: 'Cameras on a phone: a tile is the shape of its picture', about: 'Upright from a phone held upright, wide from a computer, all of each picture shown, as the list\'s tiles are.', across: ['2, both upright', '3, one of them wide', '4, all upright', '6, three cameras on', '6, one camera on'], down: [for (final l in [CallLayout.fallback, CallLayout.list]) (named(l), [for (final n in ['2', '3', '4', '6', '6one']) 'phone-shapes-$n-${l.name}'])], cell: phone);
    // The view button: what it is, what it opens, and the call after each view is chosen from it.
    const steps = ['as-it-opens', 'menu', 'grid', 'speaker', 'faces'];
    await sheet(tester, '12-view-button', title: 'The view button: a call\'s layout, chosen in the call', about: 'In a space\'s call it is in the header beside the menu; in a friend\'s or a group\'s, at the end of the page\'s bar. The choice is kept for every call.', across: ['As it opens (Automatic)', 'Its menu', 'Grid chosen', 'Speaker chosen', 'Faces chosen'], down: [('A space\'s call, 12 people, 4 on video', [for (final w in steps) 'view-space-phone-$w']), ('A friend\'s or a group\'s call, 12 people', [for (final w in steps) 'view-friend-phone-$w'])], cell: phone);
    await sheet(tester, '13-view-button-computer', title: 'The view button on a computer', about: 'The menu is dark on the call\'s black ground whatever the app\'s theme; the chat beside the call stays the app\'s own.', across: ['A window, dark theme', 'A window, light theme'], down: [('Its menu open', ['view-space-window-menu', 'view-space-window-light-menu'])], cell: window);
    await sheet(tester, '14-view-button-right-to-left', title: 'The view button drawn right to left', about: 'Arabic, Hebrew, Persian and Urdu: the button and its menu are at the left. (The words here are still English: the test draws no translation.)', across: ['A space\'s call', 'Its menu', 'A friend\'s call', 'Its menu'], down: [('12 people', ['view-space-phone-rtl-as-it-opens', 'view-space-phone-rtl-menu', 'view-friend-phone-rtl-as-it-opens', 'view-friend-phone-rtl-menu'])], cell: phone);
  });
}
