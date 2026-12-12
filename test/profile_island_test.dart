import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/island_notice.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent;
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/ui/fx_cache.dart' show FxCache;
import 'package:ghost_messaging/ui/ion_name.dart' show IonClock;
import 'package:ghost_messaging/ui/name_tags.dart' show NameTag;
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/voice_screen.dart' show CallBanner;
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/voice.dart';

import 'support/list_harness.dart';

/// The island: your profile at the sidebar's foot as one capsule that grows out of your face (Matt, 2026-12-11: "I
/// like the "from your face" version with the settings cog included to the right"; lib/ui/profile_island.dart). At
/// rest it is your face and Settings (test/profile_panel_test.dart). Here, what it grows across the list's foot to
/// hold, and that it draws back after: your status and the ways of being shown under a press, a message that came,
/// and the call you are in.
Finder _key(String k) => find.byKey(ValueKey(k));

final _circle = Circle(
  seed: '8' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '8b' * 32, name: 'Lounge'),
    CircleSpace(seed: '8a' * 32, name: 'General', kind: SpaceKind.text, order: 1),
  ]),
);

/// Whoever is in the first conversation, as a text's notice says them: her face in the island is the list's.
const _maya = [Person(address: '+15551230001', name: 'Maya Chen')];

Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')
    ..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

/// In [c]'s call as Voice.join leaves it, without a relay or WebRTC: the session, and everyone told.
void _join(VoiceChannel c) {
  final v = Voice.instance;
  v.session = VoiceSession(channel: c, route: _NoRoute(), media: _NoMedia(), name: 'Matt')
    ..members['a'] = const VoiceMember('a', name: 'Maya Chen')
    // A time gone, so the clock reads the same whenever this runs.
    ..since = null;
  v.putLook(c.room, const ['a']);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  late AppState state;

  setUp(() {
    // Each dated in a year gone, drawn the same whatever today is.
    ListPhone([
      {...ListPhone.conversation(1, '+15551230001', 'See you at 7', name: 'Maya Chen'), 'date': DateTime(2020, 1, 20).millisecondsSinceEpoch},
      {...ListPhone.conversation(2, '+15551230002', 'The new rail reads much calmer', name: 'Theo Brandt'), 'date': DateTime(2020, 1, 19).millisecondsSinceEpoch},
    ]).install();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost/voicefx'), (call) async => null);
    state = AppState();
    IslandNotices.latest.value = null;
  });
  tearDown(() async {
    Voice.instance.session = null;
    Voice.instance.putLook(_circle.channels.first.room, const []);
    IslandNotices.latest.value = null;
    await Circles.instance.clear();
  });

  Future<void> frame(WidgetTester tester, {Size size = const Size(1000, 760), bool dark = false, TextDirection? direction, String status = '', Cosmetics? wearing, bool moving = false, String platform = 'desktop'}) async {
    final store = MemoryMeStore()..set('me_username', 'matt')..set('me_display', 'Matt');
    if (status.isNotEmpty) store.set('me_status', status);
    if (wearing != null) {
      store.set('me_cosmetics', jsonEncode(wearing.toJson()));
      // The plate still at one moment, so it is drawn the same whenever this runs; [moving], as it is in the app.
      if (!moving) {
        NameTag.debugTime = 0;
        addTearDown(() => NameTag.debugTime = null);
      }
    }
    await tester.runAsync(() => Me.instance.start(store, ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    Circles.instance.join(_circle);
    state.set(NavStyle.pref, NavStyle.rail.name);
    if (dark) state.setTheme('dark');
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const AppShell(), state, size: size, platform: platform, direction: direction);
  }

  /// The island from the list's side to the other: grown across the foot.
  void expectGrown(WidgetTester tester, Rect rest) {
    final grown = tester.getRect(_key('profile-panel')), side = tester.getRect(_key('shell-side'));
    expect(grown.left, rest.left, reason: 'it grows out of your face, which stays where it is');
    expect(grown.top, rest.top);
    expect(grown.height, rest.height);
    expect(grown.right, greaterThan(side.right - 16));
    expect(grown.right, lessThan(side.right));
    // Settings went with its end, centred in it as at rest.
    final settings = tester.getRect(_key('rail-settings'));
    expect(grown.right - settings.right, closeTo(settings.top - grown.top, 2));
    expect(settings.left, greaterThan(side.center.dx));
  }

  testWidgets('pressed, it grows across the foot with your status and the four ways of being shown; the card leaves them out', (tester) async {
    await frame(tester);
    final rest = tester.getRect(_key('profile-panel'));
    final face = tester.getRect(_key('profile-bubble-face'));
    expect(_key('island-status'), findsNothing);
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    expectGrown(tester, rest);
    expect(tester.getRect(_key('profile-bubble-face')), face);
    // Between your face and Settings: the status, then the four ways, the one chosen marked.
    final status = tester.getRect(_key('island-status')), settings = tester.getRect(_key('rail-settings'));
    expect(status.left, greaterThan(face.right));
    var last = status.right;
    for (final mode in ['online', 'away', 'busy', 'invisible']) {
      final at = tester.getRect(_key('island-mode-$mode'));
      expect(at.left, greaterThanOrEqualTo(last - 0.5), reason: mode);
      expect(at.top, greaterThan(rest.top));
      expect(at.bottom, lessThan(rest.bottom));
      last = at.right;
    }
    expect(last, lessThan(settings.left));
    expect(status.width, greaterThan(100), reason: 'room to read a status in');
    // Your card above it, without a status and a way of being shown of its own.
    expect(_key('profile-peek-name'), findsOneWidget);
    expect(tester.getRect(_key('profile-peek-all')).bottom, lessThan(rest.top));
    expect(_key('profile-peek-status'), findsNothing);
    expect(_key('profile-peek-mode'), findsNothing);
    // A status written and Enter pressed: kept, and the card still there (the island is not outside it).
    await tester.enterText(find.descendant(of: _key('island-status'), matching: find.byType(EditableText)), 'Heads  down until 3');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(Me.instance.status, 'Heads down until 3');
    expect(_key('profile-peek-name'), findsOneWidget);
    // A way of being shown, in one press.
    await tester.tap(_key('island-mode-busy'));
    await settle(tester);
    expect(Me.instance.presenceMode, 'busy');
    expect(_key('profile-bubble-mode-busy'), findsOneWidget);
    expect(_key('profile-peek-name'), findsOneWidget);
    // A press anywhere else puts the card away, and the island draws back to your face and Settings.
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(_key('profile-peek-name'), findsNothing);
    expect(_key('island-status'), findsNothing);
    expect(tester.getRect(_key('profile-panel')), rest);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a status half written is kept as the island draws back', (tester) async {
    await frame(tester);
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    await tester.enterText(find.descendant(of: _key('island-status'), matching: find.byType(EditableText)), 'Lunch, back at 2');
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(_key('island-status'), findsNothing);
    expect(Me.instance.status, 'Lunch, back at 2');
    // And it is there to change the next time.
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    expect(tester.widget<EditableText>(find.descendant(of: _key('island-status'), matching: find.byType(EditableText))).controller.text, 'Lunch, back at 2');
  });

  testWidgets('a message that came is said for a few seconds; pressed, its conversation opens', (tester) async {
    await frame(tester);
    final rest = tester.getRect(_key('profile-panel'));
    IslandNotices.say(1, 'Maya Chen', 'See you at 7', people: _maya);
    await settle(tester);
    expectGrown(tester, rest);
    final words = find.descendant(of: _key('island-said'), matching: find.textContaining('See you at 7', findRichText: true));
    expect(words, findsOneWidget);
    expect(find.descendant(of: _key('island-said'), matching: find.textContaining('Maya Chen', findRichText: true)), findsOneWidget);
    expect(tester.getRect(_key('island-said')).left, greaterThan(tester.getRect(_key('profile-bubble-face')).right));
    expect(tester.getRect(_key('island-said')).right, lessThan(tester.getRect(_key('rail-settings')).left));
    // No card with it: nobody pressed.
    expect(_key('profile-peek-name'), findsNothing);
    // Said for a few seconds, then the island draws back.
    await tester.pump(const Duration(seconds: 7));
    await settle(tester);
    expect(_key('island-said'), findsNothing);
    expect(tester.getRect(_key('profile-panel')), rest);
    // Another, pressed: its conversation opens, and the island draws back at once.
    IslandNotices.say(1, 'Maya Chen', 'On my way');
    await settle(tester);
    await tester.tap(_key('island-said'));
    await settle(tester);
    expect(tester.state<AppShellState>(find.byType(AppShell)).thread, 1);
    expect(_key('island-said'), findsNothing);
    expect(tester.getRect(_key('profile-panel')), rest);
    // One more in the conversation now open is on the screen already: not said.
    IslandNotices.say(1, 'Maya Chen', 'Here');
    await settle(tester);
    expect(_key('island-said'), findsNothing);
    // One in another conversation is.
    IslandNotices.say(2, 'Theo Brandt', 'Lunch?');
    await settle(tester);
    expect(find.descendant(of: _key('island-said'), matching: find.textContaining('Lunch?', findRichText: true)), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a call that is not on the screen the island holds it, with Mute and Leave, and there is no bar above', (tester) async {
    await frame(tester);
    final rest = tester.getRect(_key('profile-panel'));
    expect(find.byType(CallBanner), findsNothing);
    _join(_circle.channels.first);
    // As it grows your name is drawn out before the call; once grown, the name is let go of and the call is the
    // same thing it was, its beat not begun again.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_key('island-name'), findsOneWidget);
    final growing = tester.state(find.byType(CallBanner));
    await settle(tester);
    expect(_key('island-name'), findsNothing);
    expect(tester.state(find.byType(CallBanner)), same(growing));
    expectGrown(tester, rest);
    // The call is in the island, between your face and Settings, and nowhere else.
    expect(find.byType(CallBanner), findsOneWidget);
    expect(find.descendant(of: _key('profile-panel'), matching: find.byType(CallBanner)), findsOneWidget);
    final call = tester.getRect(_key('call-island'));
    expect(call.left, greaterThan(tester.getRect(_key('profile-bubble-face')).right));
    expect(call.right, lessThan(tester.getRect(_key('rail-settings')).left));
    expect(find.descendant(of: _key('call-island'), matching: find.text('Lounge')), findsOneWidget);
    expect(tester.getRect(_key('call-island-mute')).right, lessThanOrEqualTo(tester.getRect(_key('call-island-leave')).left));
    // A message that comes does not take Mute and Leave away.
    IslandNotices.say(1, 'Maya Chen', 'See you at 7');
    await settle(tester);
    expect(_key('island-said'), findsNothing);
    expect(_key('call-island-leave'), findsOneWidget);
    // Pressed, your status is there, and the call again once the card is put away.
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    expect(_key('island-status'), findsOneWidget);
    expect(_key('call-island'), findsNothing);
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(_key('call-island'), findsOneWidget);
    // Mute.
    await tester.tap(_key('call-island-mute'));
    await settle(tester);
    expect(Voice.instance.session!.muted, isTrue);
    // Leave: the call ends, and the island draws back (the message said meanwhile has had its seconds).
    await tester.pump(const Duration(seconds: 7));
    await tester.tap(_key('call-island-leave'));
    await settle(tester);
    expect(Voice.instance.session, isNull);
    expect(_key('call-island'), findsNothing);
    expect(tester.getRect(_key('profile-panel')), rest);
    expect(tester.takeException(), isNull);
  });

  // The performance audit of 2026-12-11, finding 4 (Matt: "Still until you point at it"). The plate at the foot is on
  // every screen, and one that moves redraws itself and the window thirty times a second: it stands still, on no
  // clock, until the pointer is over your face and name, and again once the pointer has gone.
  testWidgets('a nameplate that moves stands still at the foot until the pointer is over it', (tester) async {
    await frame(tester, wearing: const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink'), moving: true);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final plate = tester.getRect(_key('island-plate'));
    expect(IonClock.instance.users, 0, reason: 'at rest nothing of the island is on the clock');
    expect(IonClock.instance.running, isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(500, 300));
    addTearDown(mouse.removePointer);
    await tester.pump();
    expect(IonClock.instance.users, 0);
    // A second at rest, a frame every sixtieth: no picture of it is made again.
    Future<int> picturesInASecond() async {
      final before = FxCache.drawn;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      return FxCache.drawn - before;
    }

    final atRest = await picturesInASecond();
    expect(atRest, 0);
    // Over the plate, and over your face: it moves, where it was and as large.
    for (final over in ['island-plate', 'profile-bubble-face']) {
      await mouse.moveTo(tester.getCenter(_key(over)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(IonClock.instance.users, 1, reason: over);
      expect(IonClock.instance.running, isTrue, reason: over);
      expect(tester.getRect(_key('island-plate')), plate, reason: over);
    }
    // Moving, its picture is made again at every tick of the clock: what it cost at rest before, on every screen.
    final pointedAt = await picturesInASecond();
    expect(pointedAt, inInclusiveRange(25, 31));
    // Uplink behind another window with the pointer left over it: still, and moving again in front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(IonClock.instance.running, isFalse);
    expect(await picturesInASecond(), 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(IonClock.instance.running, isTrue);
    expect(await picturesInASecond(), inInclusiveRange(25, 31));
    debugPrint('MEASURED pictures of the plate a second: at rest $atRest, pointed at $pointedAt');
    // The pointer gone: still again.
    await mouse.moveTo(const Offset(500, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(IonClock.instance.users, 0);
    expect(IonClock.instance.running, isFalse);
    expect(tester.getRect(_key('island-plate')), plate);
    expect(tester.takeException(), isNull);
  });

  // A phone has no pointer: the plate at the foot, where the phone shows it, is still, and a touch that opens your
  // card starts nothing at the foot.
  testWidgets('on a phone, which has no pointer, the plate at the foot is still and a touch leaves it so', (tester) async {
    await frame(tester, size: const Size(390, 844), wearing: const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink'), moving: true, platform: 'mobile');
    expect(IonClock.instance.users, 0);
    if (_key('island-plate').evaluate().isNotEmpty) {
      await tester.tap(_key('profile-bubble-face'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(_key('island-plate'), findsNothing, reason: 'the island has grown over it');
    }
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-12-11: "the nameplate should show when there is nothing else on the card". The nameplate you wear is
  // in the island only while it holds nothing else: it is drawn out as the island grows for something, and is back
  // once the island has drawn back. Pressed, it is on your card's name instead.
  testWidgets('a nameplate worn gives way to what the island holds, comes back after, and is on your card', (tester) async {
    await frame(tester, wearing: const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink'));
    final rest = tester.getRect(_key('profile-panel'));
    final face = tester.getRect(_key('profile-bubble-face')), plate = tester.getRect(_key('island-plate'));
    expect(plate.left, greaterThan(face.right));
    // A message: the island grows across the foot, and the message is where the plate was, a step after your face.
    IslandNotices.say(1, 'Maya Chen', 'See you at 7', people: _maya);
    await settle(tester);
    expectGrown(tester, rest);
    expect(_key('island-plate'), findsNothing, reason: 'grown over, it is not kept drawn');
    expect(tester.getRect(_key('island-said')).left, closeTo(plate.left, 1));
    // Said, the island draws back to your face, the plate and Settings, as it was.
    await tester.pump(const Duration(seconds: 7));
    await settle(tester);
    expect(_key('island-said'), findsNothing);
    expect(tester.getRect(_key('island-plate')), plate);
    expect(tester.getRect(_key('profile-panel')), rest);
    // A call: the same.
    _join(_circle.channels.first);
    await settle(tester);
    expectGrown(tester, rest);
    expect(_key('island-plate'), findsNothing);
    expect(tester.getRect(_key('call-island')).left, closeTo(plate.left, 1));
    await tester.tap(_key('call-island-leave'));
    await settle(tester);
    expect(tester.getRect(_key('island-plate')), plate);
    expect(tester.getRect(_key('profile-panel')), rest);
    // Pressed: your status where the plate was, and your name on the plate in the card above.
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    expectGrown(tester, rest);
    expect(_key('island-plate'), findsNothing);
    expect(tester.getRect(_key('island-status')).left, closeTo(plate.left, 1));
    expect(tester.widget<NameTag>(_key('profile-peek-plate')).id, 'galaxy-5-prismatic-uplink');
    expect(tester.getRect(_key('profile-peek-plate')).bottom, lessThan(rest.top));
    await tester.tapAt(const Offset(700, 100));
    await settle(tester);
    expect(tester.getRect(_key('island-plate')), plate);
    expect(tester.getRect(_key('profile-panel')), rest);
    expect(tester.takeException(), isNull);
  });

  // Pictures of the window's bottom left with the island holding each thing, dark and light.
  for (final dark in [true, false]) {
    final look = dark ? 'dark' : 'light';
    testWidgets('pictures: pressed ($look)', (tester) async {
      await frame(tester, size: const Size(760, 620), dark: dark, status: 'Heads down until 3');
      await tester.tap(_key('profile-bubble-face'));
      await settle(tester);
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-island-me-$look.png'));
    });

    testWidgets('pictures: a message that came ($look)', (tester) async {
      await frame(tester, size: const Size(760, 520), dark: dark);
      IslandNotices.say(1, 'Maya Chen', 'See you at 7', people: _maya);
      await settle(tester);
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-island-said-$look.png'));
      await tester.pump(const Duration(seconds: 7));
      await settle(tester);
    });

    testWidgets('pictures: in a call ($look)', (tester) async {
      await frame(tester, size: const Size(760, 520), dark: dark);
      _join(_circle.channels.first);
      await settle(tester);
      await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-island-call-$look.png'));
    });
  }

  // A nameplate worn: at rest it is in the island (test/shots/profile-panel-dark-plate.png); pressed, on the card.
  testWidgets('pictures: pressed, a nameplate worn (dark)', (tester) async {
    await frame(tester, size: const Size(760, 620), dark: true, status: 'Heads down until 3', wearing: const Cosmetics(nameplate: 'galaxy-5-prismatic-uplink'));
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-island-me-dark-plate.png'));
  });

  testWidgets('pictures: pressed, right to left', (tester) async {
    await frame(tester, size: const Size(760, 620), direction: TextDirection.rtl, status: 'Heads down until 3');
    await tester.tap(_key('profile-bubble-face'));
    await settle(tester);
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/profile-island-me-light-rtl.png'));
  });
}

/// A relay that is never reached.
class _NoRoute implements VoiceRoute {
  @override
  String get me => 'me-id';
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

/// No microphone, no camera.
class _NoMedia implements VoiceMedia {
  @override
  final ValueNotifier<Map<String, double>> levels = ValueNotifier(const {});
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  set muted(bool on) {}
  @override
  set deafened(bool on) {}
  @override
  Future<void> setVideo(bool on) async {}
  @override
  VoicePeer peer(String id, {required void Function(Map<String, dynamic> candidate) onCandidate}) => throw UnimplementedError();
  @override
  void setPeerVolume(String id, double volume) {}
  @override
  void setPeerMuted(String id, bool muted) {}
}
