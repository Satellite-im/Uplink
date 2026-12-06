// One circle on every one of Uplink's relays, drawn (Matt, 2026-12-06: "can you load a physical version of the app for
// all tests with the circle open so I can see it working"). The live check (test/live_relays_test.dart) as a window: an
// app's connection on each official relay, each a new identity, a circle made on the box and joined by all, and each
// one's chat in the circle drawn with the app's own HangoutChat, composer and all. Type in any of them, or press "Send
// from every relay" (or leave Rounds on) and watch each message reach the other sixteen.
//
//   flutter run -d macos -t tool/relay_wall.dart
//
// Nothing here is kept: new identities each run, the circle forgotten as the window closes.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/desktop/window_size.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/looks.dart' show ghostAttrs;
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sheet = await loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css']);
  installSettingsStyles(sheet);
  final state = AppState()..setTheme('dark');
  // Out of the launch splash's small window, to the window's own size (lib/desktop/window_size.dart).
  unawaited(DeskWindow.leaveSplash(compact: false));
  final wall = Wall()..start();
  runApp(AppScope(
    state: state,
    child: WidgetsApp(
      color: const Color(0xFF4F5BD5),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
      builder: (context, child) => GlacierTheme(
        sheet: sheet,
        attrs: ghostAttrs(state, 'desktop'),
        typography: ghostTypography('noto'),
        child: InkOverrides(child: GlacierToastProvider(child: Overlay.wrap(child: child!))),
      ),
      home: WallPage(wall: wall),
    ),
  ));
}

/// One relay's person: their connection, circles and, once the circle is made, its chat.
class Seat {
  Seat(this.relay) : keys = NetKeys.generate() {
    hub = HubCarrier(url: relay.hub, signer: KeysSigner(keys));
    circles = Circles.forTest(signer: KeysSigner(keys), route: HubVoiceRoute(hub));
  }
  final OfficialRelay relay;
  final NetKeys keys;
  late final HubCarrier hub;
  late final Circles circles;
  HangoutRoom? room;

  /// When each message from another relay was first heard here, after it was said, in milliseconds.
  final heardIn = <String, int>{};
}

class Wall extends ChangeNotifier {
  final seats = [for (final r in officialRelays) Seat(r)];
  String status = 'Connecting to ${officialRelays.length} relays…';
  bool rounds = false;
  int round = 0;
  Timer? _rounds;

  Future<void> start() async {
    for (final s in seats) {
      s.hub.state.addListener(notifyListeners);
      unawaited(s.hub.start());
    }
    final t0 = DateTime.now();
    while (!seats.every((s) => s.hub.state.value == CarrierState.up)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (DateTime.now().difference(t0).inSeconds > 60) {
        status = 'Not up: ${[for (final s in seats) if (s.hub.state.value != CarrierState.up) s.relay.city].join(', ')}';
        notifyListeners();
      }
    }
    status = 'All ${seats.length} connected in ${DateTime.now().difference(t0).inMilliseconds} ms. Making the circle…';
    notifyListeners();

    final owner = seats.first;
    final c = (await owner.circles.make(name: 'Every relay'))!;
    for (final s in seats.skip(1)) {
      s.circles.join(Circle.fromJson(jsonDecode(jsonEncode(owner.circles.bySeed(c.seed)!.toJson())))!);
    }
    final t1 = DateTime.now();
    while ((owner.circles.roomOf(c)?.inboxes.length ?? 0) < seats.length - 1) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final text = owner.circles.bySeed(c.seed)!.spaces.firstWhere((s) => s.kind == SpaceKind.text);
    for (final s in seats) {
      final room = HangoutRoom(channel: owner.circles.bySeed(c.seed)!.channelOf(text), route: HubVoiceRoute(s.hub), name: s.relay.city, signer: KeysSigner(s.keys))
        ..circleKeys = s.circles.keys;
      await room.open();
      room.addListener(() => _heard(s));
      s.room = room;
    }
    status = 'Circle "Every relay" open on all ${seats.length} (everyone in after ${DateTime.now().difference(t1).inMilliseconds} ms).';
    notifyListeners();
  }

  void _heard(Seat s) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    for (final m in s.room!.messages) {
      if (m.from == s.room!.me || s.heardIn.containsKey(m.id)) continue;
      s.heardIn[m.id] = (now - m.at).clamp(0, 1 << 30);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// One message from every relay at once.
  void sendAll() {
    round++;
    for (final s in seats) {
      s.room?.send('Round $round from ${s.relay.city}');
    }
  }

  void setRounds(bool on) {
    rounds = on;
    _rounds?.cancel();
    if (on) {
      sendAll();
      _rounds = Timer.periodic(const Duration(seconds: 8), (_) => sendAll());
    }
    notifyListeners();
  }

  /// Of what everyone has heard from the others: how many, and the slowest and the middle, in milliseconds.
  ({int heard, int expected, int median, int slowest}) get totals {
    final all = [for (final s in seats) ...s.heardIn.values]..sort();
    final said = [for (final s in seats) ...?s.room?.messages.where((m) => m.from == s.room!.me)].length;
    return (heard: all.length, expected: said * (seats.length - 1), median: all.isEmpty ? 0 : all[all.length ~/ 2], slowest: all.isEmpty ? 0 : all.last);
  }
}

class WallPage extends StatelessWidget {
  const WallPage({super.key, required this.wall});
  final Wall wall;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ColoredBox(
      color: t.color('app-paper'),
      child: ListenableBuilder(
        listenable: wall,
        builder: (context, _) {
          final n = wall.totals;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 30, 16, 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(wall.status, style: pageText(t, t.fontSize('lg'), weight: 'semibold', color: t.color('app-ink'))),
                    Text(
                      n.expected == 0 ? 'Type in any chat, or send from every relay.' : '${n.heard} of ${n.expected} deliveries · middle ${n.median} ms · slowest ${n.slowest} ms',
                      style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')),
                    ),
                  ]),
                ),
                Text('Rounds every 8 s', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
                const SizedBox(width: 8),
                GlacierSwitch(checked: wall.rounds, onCheckedChange: wall.setRounds, ariaLabel: 'Rounds every 8 s'),
                const SizedBox(width: 16),
                GlacierPressable(
                  semanticLabel: 'Send from every relay',
                  onPressed: wall.seats.every((s) => s.room != null) ? wall.sendAll : null,
                  builder: (context, press) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: t.color(press.hovered ? 'app-paper-3' : 'app-paper-2'), borderRadius: BorderRadius.circular(8), border: Border.all(color: t.color('app-rule'))),
                    child: Text('Send from every relay', style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink'))),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final cols = box.maxWidth > 1700 ? 6 : (box.maxWidth > 1200 ? 5 : 4);
                final rows = (wall.seats.length / cols).ceil();
                // Tiles fill the window where they can, and scroll where it is too small for them.
                final w = ((box.maxWidth - 8) / cols).clamp(220.0, double.infinity), h = ((box.maxHeight - 8) / rows).clamp(280.0, double.infinity);
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(4),
                  child: Wrap(children: [for (final s in wall.seats) SizedBox(width: w, height: h, child: Padding(padding: const EdgeInsets.all(4), child: _Tile(seat: s)))]),
                );
              }),
            ),
          ]);
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.seat});
  final Seat seat;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final up = seat.hub.state.value == CarrierState.up;
    final heard = seat.heardIn.values.toList()..sort();
    return DecoratedBox(
      decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(10), border: Border.all(color: t.color('app-rule'))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: up ? const Color(0xFF3FB950) : const Color(0xFFE5534B))),
              const SizedBox(width: 6),
              Expanded(child: Text('${seat.relay.city} · ${seat.relay.code}', maxLines: 1, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink')))),
              Text(heard.isEmpty ? (up ? 'up' : seat.hub.state.value.name) : '${heard.length} heard · last ${seat.heardIn.values.last} ms', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
          Expanded(child: seat.room == null ? const SizedBox() : HangoutChat(room: seat.room!, circles: seat.circles)),
        ]),
      ),
    );
  }
}
