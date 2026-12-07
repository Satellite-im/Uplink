import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circle.dart';
import 'package:ghost_messaging/net/circle_fallback.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/relay_host/address.dart';
import 'package:ghost_messaging/ui/circle_fallback_ui.dart';
import 'package:ghost_messaging/ui/relay_pill.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/relay_net.dart';
import 'support/space_call_harness.dart';

/// Falling back to a circle's relays when none of Uplink's can be reached (lib/net/circle_fallback.dart;
/// docs/CIRCLE_RELAYS.md, section 6). Two relays stand in for Uplink's and two for Book club's, in memory
/// (test/support/relay_net.dart); cutting Uplink's is adding them to [RelayNet.down].
void main() {
  const sea = 'wss://sea.test/hub', ewr = 'wss://ewr.test/hub', ana = 'wss://ana.test/hub', ben = 'wss://ben.test/hub';
  final book = Circle(seed: 'c1' * 32, owner: '', manifest: CircleManifest(owner: '', name: 'Book club'));
  // Each circle relay as its grant names it: ghost-relay://<name>?via=<official relay>, and Ana's `direct` (her device
  // on the direct network, given because she let her circles reach her directly while Uplink's relays are down).
  final anaName = 'a' * 32, benName = 'b' * 32, anaNode = 'd' * 64;
  final anaAddr = 'ghost-relay://$anaName?via=${Uri.encodeQueryComponent(sea)}', benAddr = 'ghost-relay://$benName?via=${Uri.encodeQueryComponent(sea)}';
  final anaDirect = 'ghost-relay://$anaName?n=$anaNode';
  final routes = [
    CircleRelayRoute(name: anaName, address: anaAddr, host: 'ana-id', hostName: 'Ana', direct: anaNode),
    CircleRelayRoute(name: benName, address: benAddr, host: 'ben-id', hostName: 'Ben'),
  ];

  /// The relay in memory a circle relay's address (by a hop, or over Direct) reaches.
  String memOf(String addr) => {anaName: ana, benName: ben}[GhostRelayAddress.parse(addr)!.relay]!;

  late RelayNet net;
  late DateTime clock;
  late String here;
  late List<String> moves, hops, asked;
  var busy = false, yes = false;
  Future<void> Function(String url)? onMove;

  /// Whether anything answers at [url]: dialled, and let go.
  Future<bool> reach(String url) async {
    try {
      final link = await net.appDial(url);
      await link.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  CircleFallback fallback({List<CircleRelayRoute>? relays}) => CircleFallback(
        circles: () => [book],
        relaysFor: (_) => relays ?? routes,
        answering: () async => [for (final u in [sea, ewr]) if (await reach(u)) u],
        answers: (r) => reach(memOf(r.address)),
        hubUrl: () => here,
        isOfficial: {sea, ewr}.contains,
        move: (url, {via}) async {
          moves.add(url);
          here = url;
          await onMove?.call(url);
        },
        me: () => 'me',
        busy: () => busy,
        now: () => clock,
        random: Random(1),
      )..confirm = (host) async {
          asked.add(host);
          return yes;
        };

  setUp(() {
    net = RelayNet();
    for (final h in ['sea.test', 'ewr.test', 'ana.test', 'ben.test']) {
      net.relay(h);
    }
    clock = DateTime(2026, 12, 6, 12);
    here = sea;
    moves = [];
    hops = [];
    asked = [];
    busy = yes = false;
    onMove = null;
    CircleFallback.hopVia = (via, to) async => hops.add('${via.hostName}>${to.hostName}');
  });
  tearDown(() => CircleFallback.hopVia = null);

  void cutOfficials() => net.down.addAll([sea, ewr]);

  test('none of Uplink\'s relays answering for 30 s: onto the circle\'s relays through a hop; back once one answers', () async {
    final f = fallback();
    expect(await f.look(), isNull, reason: 'Uplink\'s relays answer');
    expect(f.downSince, isNull);
    cutOfficials();
    expect(await f.look(), isNull, reason: 'not yet 30 s');
    expect(f.downSince, clock);
    clock = clock.add(const Duration(seconds: 29));
    expect(await f.look(), isNull);
    expect(moves, isEmpty);
    clock = clock.add(const Duration(seconds: 1));
    final to = await f.look();
    expect(to, isIn([anaAddr, benAddr]), reason: 'by its address, with no node id: reached through the hop');
    expect(here, to);
    expect(f.on?.circleName, 'Book club');
    expect(f.on?.from, sea);
    expect(hops, [to == anaAddr ? 'Ben>Ana' : 'Ana>Ben'], reason: 'the other of the circle\'s relays is the hop: neither end sees the other\'s address');
    expect(f.on?.via, to == anaAddr ? benAddr : anaAddr);
    expect(asked, isEmpty, reason: 'a hop, so nothing to ask');
    expect(onCircleRelaysWords(f.on!), 'On Book club\'s relays');

    // Still down: it stays.
    clock = clock.add(const Duration(minutes: 5));
    expect(await f.look(), isNull);
    expect(moves, [to]);

    // One of Uplink's answers, though not the one left: moved there.
    net.down.remove(ewr);
    expect(await f.look(), ewr);
    expect(f.on, isNull);
    expect(here, ewr);
    expect(f.downSince, isNull);
  });

  test('back to the very relay it left where that one answers', () async {
    final f = fallback();
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    expect(await f.look(), isNotNull);
    net.down.clear();
    expect(await f.look(), sea);
  });

  test('a circle with only one relay up: reached over Direct by its host\'s `direct`, asked first; a no is kept until Uplink\'s relays are back', () async {
    final f = fallback();
    net.down.add(ben);
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    expect(await f.look(), isNull, reason: 'the person said no');
    expect(asked, ['Ana'], reason: '"Ana\'s relay will see your IP address. Go on?"');
    expect(await f.look(), isNull);
    expect(asked, ['Ana'], reason: 'not asked again while Uplink\'s relays stay down');
    expect(moves, isEmpty);

    // Uplink's back, then down again: asked again, and a yes moves straight there.
    net.down.removeAll([sea, ewr]);
    await f.look();
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    yes = true;
    expect(await f.look(), anaDirect, reason: 'dialled over Direct at the node her grant gives');
    expect(asked, ['Ana', 'Ana']);
    expect(f.on?.via, isEmpty, reason: 'straight: no second relay to hop through');
    expect(hops, isEmpty);
  });

  test('a circle with only one relay up and no `direct` from its host is passed over, nothing asked', () async {
    final f = fallback();
    net.down.add(ana);
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    yes = true;
    expect(await f.look(), isNull);
    expect(asked, isEmpty, reason: 'Ben didn\'t let his circles reach him directly');
    expect(moves, isEmpty);
  });

  test('where nothing can hop yet, a circle with two relays up is not reached: `direct` is for a circle with no second relay', () async {
    CircleFallback.hopVia = null;
    final f = fallback();
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    yes = true;
    expect(await f.look(), isNull);
    expect(asked, isEmpty);
  });

  test('never during a call, either way', () async {
    final f = fallback();
    cutOfficials();
    busy = true;
    await f.look();
    clock = clock.add(const Duration(minutes: 2));
    expect(await f.look(), isNull);
    expect(moves, isEmpty);
    busy = false;
    expect(await f.look(), isIn([anaAddr, benAddr]), reason: 'the call over, it moves at once');
    net.down.clear();
    busy = true;
    expect(await f.look(), isNull);
    expect(f.on, isNotNull, reason: 'stays on the circle\'s relays until the call is over');
    busy = false;
    expect(await f.look(), sea);
  });

  test('never off a relay of the person\'s own, and no longer on the circle\'s once they choose another', () async {
    final f = fallback();
    here = 'wss://mine.test/hub';
    cutOfficials();
    await f.look();
    clock = clock.add(const Duration(minutes: 2));
    expect(await f.look(), isNull);
    expect(f.downSince, isNull);
    expect(moves, isEmpty);

    here = sea;
    await f.look();
    clock = clock.add(CircleFallback.after);
    await f.look();
    expect(f.on, isNotNull);
    here = 'wss://mine.test/hub';
    expect(await f.look(), isNull);
    expect(f.on, isNull, reason: 'moved by hand meanwhile');
  });

  test('a circle with no relay up, or none at all: nowhere to go', () async {
    final f = fallback(relays: const []);
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    expect(await f.look(), isNull);
    net.down.addAll([ana, ben]);
    expect(await fallback().look(), isNull);
  });

  test('kept across a restart: still on the circle\'s relays, and moving back from there', () async {
    final app = AppState();
    final f = fallback()..restore(app);
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    final to = await f.look();
    final again = fallback()..restore(app);
    expect(again.on?.to, to);
    expect(again.on?.circleName, 'Book club');
    net.down.clear();
    expect(await again.look(), sea);
    expect((fallback()..restore(AppState())).on, isNull);
    expect((fallback()..restore(app)).on, isNull, reason: 'back on Uplink\'s, kept so');
  });

  test('a circle chat open before the move is heard, and heard from, after it', () async {
    HubCarrier.joinSettles = const Duration(milliseconds: 50);
    addTearDown(() => HubCarrier.joinSettles = const Duration(seconds: 30));
    final annKeys = NetKeys.generate(), bobKeys = NetKeys.generate();
    final channel = VoiceChannel.make('General', owner: NetCrypto.hex(annKeys.public));
    var annHub = HubCarrier(url: sea, signer: KeysSigner(annKeys), dial: net.byUrl[sea]!.dial);
    await annHub.start();
    final annRoom = HangoutRoom(channel: channel, route: HubVoiceRoute(annHub), name: 'Ann', signer: KeysSigner(annKeys));
    await annRoom.open();
    // What Net.setHub and Channels._follow do as the app moves: a connection to the new relay, and every chat handed it.
    onMove = (url) async {
      final old = annHub;
      await old.stop();
      annHub = HubCarrier(url: memOf(url), signer: KeysSigner(annKeys), dial: net.byUrl[memOf(url)]!.dial);
      await annHub.start();
      await annRoom.useRoute(HubVoiceRoute(annHub));
    };

    final f = fallback();
    for (final p in net.byUrl[sea]!.pairs) {
      p.cut();
    }
    cutOfficials();
    await f.look();
    clock = clock.add(CircleFallback.after);
    final to = memOf((await f.look())!);
    expect(annHub.url, to);
    expect(annRoom.opened, isTrue);

    // Bob, on the same circle relay, comes into the chat.
    final bobHub = HubCarrier(url: to, signer: KeysSigner(bobKeys), dial: net.byUrl[to]!.dial);
    await bobHub.start();
    final bobRoom = HangoutRoom(channel: channel, route: HubVoiceRoute(bobHub), name: 'Bob', signer: KeysSigner(bobKeys));
    await bobRoom.open();
    await _until(() => annRoom.present.containsKey(bobKeys.id));
    expect(bobRoom.send('Anyone here while Uplink is down?'), isTrue);
    await _until(() => annRoom.messages.any((m) => m.text == 'Anyone here while Uplink is down?'));
    expect(annRoom.send('Here, on Book club\'s relays'), isTrue);
    await _until(() => bobRoom.messages.any((m) => m.text == 'Here, on Book club\'s relays'));
    await annRoom.close();
    await bobRoom.close();
    await annHub.stop();
    await bobHub.stop();
  });

  group('screens', () {

    testWidgets('the title bar\'s pill on Book club\'s relays, and its popunder saying what doesn\'t work', (tester) async {
      final h = await SpaceHarness.load(tester);
      final relays = OfficialRelays(ask: (r) async => null);
      final app = AppState()..set(CircleFallback.kept, '{"circle":"${book.seed}","name":"Book club","from":"$sea","to":"$ana","via":"$ben","host":"Ana"}');
      final f = CircleFallback()..restore(app);
      expect(f.on?.circleName, 'Book club');
      final strip = Align(
        alignment: Alignment.topRight,
        child: Padding(padding: const EdgeInsets.all(12), child: RelayPill(under: () => null, relays: relays, app: AppState(), fallback: f)),
      );
      await h.shoot(tester, strip, 'relay-pill-circle', size: const Size(700, 620), dir: '../build/relays');
      // Closed, the shield alone, ringed in the warning colour; open, the pill and the card say where it is.
      expect(find.text('On Book club\'s relays'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('relay-pill')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('On Book club\'s relays'), findsNWidgets(2));
      await h.again(tester, 'relay-pill-circle-card', dir: '../build/relays');
      expect(find.byKey(const ValueKey('relay-card-circle')), findsOneWidget);
      expect(find.textContaining('signing up, usernames, notifications'), findsOneWidget);
    });

    testWidgets('asked first before a circle\'s only relay is reached straight', (tester) async {
      final h = await SpaceHarness.load(tester);
      bool? said;
      await h.shoot(tester, const Center(key: ValueKey('ask'), child: SizedBox(width: 80, height: 40)), 'circle-relay-ask-under', size: const Size(420, 520), dir: '../build/relays');
      askCircleRelayDirect(tester.element(find.byKey(const ValueKey('ask'))), 'Ana').then((v) => said = v);
      await h.again(tester, 'circle-relay-ask', dir: '../build/relays');
      expect(find.text('Ana\'s relay will see your IP address. Go on?'), findsOneWidget);
      await tester.tap(find.text('Go on'));
      await tester.pumpAndSettle();
      expect(said, isTrue);
    });
  });
}

/// Waits, a little at a time, for [ok].
Future<void> _until(bool Function() ok) async {
  for (var i = 0; i < 200 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}
