import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/ui/remote_call_ui.dart';
import 'package:ghost_messaging/voice/channels.dart' show MovedAway;
import 'package:ghost_messaging/voice/remote_call.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/space_call_harness.dart';

/// The remote control for a call on another device (GMFB-67; lib/ui/remote_call_ui.dart): the pill over every page and
/// its drawer, the big mute button, deafen, the volume, Leave and Switch to this device each asking what they say.

class _Port implements RemoteCallPort {
  final sent = <Map<String, Object?>>[];
  @override
  String get device => 'phone-1';
  @override
  String get deviceName => 'Android phone';
  @override
  Future<void> sendMine(Envelope envelope) async => sent.add(envelope.body);
}

class _Here extends ChangeNotifier implements RemoteCallHere {
  final joined = <VoiceChannel>[];
  @override
  ({VoiceChannel channel, bool muted, bool deafened, bool locked, int volume})? get now => null;
  @override
  Listenable get changes => this;
  @override
  void setMuted(bool on) {}
  @override
  void setDeafened(bool on) {}
  @override
  void setVolume(int percent) {}
  @override
  Future<void> leave() async {}
  @override
  Future<void> join(VoiceChannel channel) async => joined.add(channel);
}

void main() {
  late _Port port;
  late _Here here;
  late RemoteCall remote;
  final moved = MovedAway(bring: (_) async {});

  setUp(() {
    port = _Port();
    here = _Here();
    remote = RemoteCall(port: port, here: here);
  });

  tearDown(() => remote.dispose());

  void macInCall({bool muted = false, bool locked = false}) => remote.received({
        't': 'rcs', 'd': 'mac-1', 'n': 'Mac', 'c': {'s': 'f' * 64, 'n': 'Friday hang', 'c': 'circle-1'}, 'm': muted ? 1 : 0, 'f': 0, 'o': 100, if (locked) 'l': 1,
      }, mine: true);

  Widget page() => RemoteCallNote(remote: remote, moved: moved, child: const SizedBox.expand());

  Map<String, Object?> lastAsk() => port.sent.lastWhere((b) => b['t'] == 'rcc');

  Future<void> frames(WidgetTester tester, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('nothing while no other device is in a call; the pill names the device and the call when one is', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    await h.shoot(tester, page(), 'remote-call-none');
    expect(find.byKey(const ValueKey('remote-call-pill')), findsNothing);
    macInCall();
    for (final dark in [false, true]) {
      await h.shoot(tester, page(), 'remote-call-pill', dark: dark);
      expect(find.text('In a call on your Mac · Friday hang'), findsOneWidget);
    }
    // The pill's own microphone mutes the Mac.
    await tester.tap(find.byKey(const ValueKey('remote-call-pill-mute')));
    await tester.pump();
    expect(lastAsk(), containsPair('c', 'mute'));
    expect(lastAsk(), containsPair('v', true));
    expect(lastAsk(), containsPair('to', 'mac-1'));
    // Not now: put away.
    await tester.tap(find.byKey(const ValueKey('remote-call-pill-hide')));
    await tester.pump();
    expect(find.byKey(const ValueKey('remote-call-pill')), findsNothing);
  });

  testWidgets('the drawer: the big mute button, deafen, volume, Leave, and Switch to this device', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    macInCall();
    await h.shoot(tester, page(), 'remote-call-panel');
    await tester.tap(find.byKey(const ValueKey('remote-call-pill')));
    await h.again(tester, 'remote-call-panel');
    expect(find.text('Remote control'), findsOneWidget);
    expect(find.text('Friday hang'), findsOneWidget);
    expect(find.text('Mic on'), findsOneWidget);
    expect(find.text('Switch to this device'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('remote-call-mute')));
    await frames(tester);
    expect(lastAsk(), containsPair('c', 'mute'));
    expect(find.text('Muted'), findsOneWidget, reason: 'shown muted at once');

    await tester.tap(find.byKey(const ValueKey('remote-call-deafen')));
    await frames(tester);
    expect(lastAsk(), containsPair('c', 'deafen'));
    expect(find.text('Undeafen'), findsOneWidget);

    // A tap along the volume's track asks for that volume.
    final track = tester.getRect(find.byKey(const ValueKey('remote-call-volume')));
    await tester.tapAt(Offset(track.left + track.width / 4, track.center.dy));
    await frames(tester);
    expect(lastAsk(), containsPair('c', 'volume'));
    expect((lastAsk()['v'] as int), inInclusiveRange(30, 70));

    await tester.tap(find.byKey(const ValueKey('remote-call-switch')));
    await frames(tester);
    expect(here.joined.single.name, 'Friday hang');
    await frames(tester);
    expect(find.text('Remote control'), findsNothing, reason: 'the call is here now: the drawer goes');
  });

  testWidgets('Leave from the drawer hangs up on the Mac and the drawer goes', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    macInCall();
    await h.shoot(tester, page(), 'remote-call-leave');
    await tester.tap(find.byKey(const ValueKey('remote-call-pill')));
    await frames(tester);
    await tester.tap(find.byKey(const ValueKey('remote-call-leave')));
    await frames(tester);
    expect(lastAsk(), containsPair('c', 'leave'));
    expect(find.text('Remote control'), findsNothing);
    expect(find.byKey(const ValueKey('remote-call-pill')), findsNothing);
  });

  testWidgets('muted by a moderator: shown so, and not unmuted from here', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    macInCall(muted: true, locked: true);
    await h.shoot(tester, page(), 'remote-call-locked');
    await tester.tap(find.byKey(const ValueKey('remote-call-pill')));
    await frames(tester);
    expect(find.text('Muted by a moderator'), findsOneWidget);
    final before = port.sent.length;
    await tester.tap(find.byKey(const ValueKey('remote-call-mute')));
    await frames(tester);
    expect(port.sent.length, before, reason: 'nothing asked');
  });
}
