import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner;
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/ui/circles/blend_invite.dart';
import 'package:ghost_messaging/ui/circles/blend_ui.dart';
import 'package:ghost_messaging/ui/circles/circle_invite_card.dart';
import 'package:ghost_messaging/ui/circles/circle_list.dart';
import 'package:ghost_messaging/ui/circles/circle_view.dart';
import 'package:ghost_messaging/ui/thread.dart' show LinkedText;
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

/// The friends a test's drawer offers, as the app keeps them.
class _KeptBuddies implements BuddiesPort {
  _KeptBuddies(this.list);
  final List<Buddy> list;
  @override
  Future<({String id, String key})> me() async => (id: 'me', key: 'k');
  @override
  String? get username => 'matt';
  @override
  String get displayName => 'Matt';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => null;
  @override
  Future<void> keep(String json) async {}
  @override
  Future<String> kept() async => jsonEncode([for (final b in list) b.toJson()]);
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => true;
  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => const Stream.empty();
}

/// A blend's look (lib/ui/circles/blend_ui.dart): its mark of three circles of light, the circle tag beside a name, and
/// a blend's row in a circle's list, in every look, light and dark. THEME_SHOTS=1 keeps pictures in build/themes/blend.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final shots = Platform.environment['THEME_SHOTS'] == '1';
  late TokenSheet sheet;

  setUpAll(() async {
    Future<void> family(String name, String file) async {
      final loader = FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
      await loader.load();
    }

    await family('Inter Variable', 'assets/fonts/InterVariable-latin.ttf');
    await family('Arimo', 'assets/fonts/ArimoVariable.ttf');
    sheet = await loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css']);
    installSettingsStyles(sheet);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null);
  });

  Future<void> draw(WidgetTester tester, Widget child, {required Look look, required String theme}) async {
    tester.view.physicalSize = const Size(360, 300) * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final app = AppState()
      ..setTheme(theme)
      ..setLook(look);
    await tester.pumpWidget(AppScope(
      state: app,
      child: WidgetsApp(
        key: ValueKey('${look.name}-$theme'),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        builder: (context, _) => GlacierTheme(sheet: sheet, attrs: ghostAttrs(app, 'mobile'), typography: ghostTypography('noto'), child: InkOverrides(child: Builder(builder: (context) => Container(color: context.tokens.color('glacier-bg'), child: child)))),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  const seed = '7171717171717171717171717171717171717171717171717171717171717171';

  /// [child] as a page of the app, with a navigator under it and somewhere for its toasts: for what raises a sheet or
  /// says something.
  Future<void> page(WidgetTester tester, Widget child, {Look look = Look.ghost, String theme = 'light', Size size = const Size(390, 800)}) async {
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final app = AppState()
      ..setTheme(theme)
      ..setLook(look);
    await tester.pumpWidget(AppScope(
      state: app,
      child: WidgetsApp(
        key: ValueKey('page-${look.name}-$theme-${identityHashCode(child)}'),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        builder: (context, nav) => GlacierTheme(
          sheet: sheet,
          attrs: ghostAttrs(app, 'mobile'),
          typography: ghostTypography('noto'),
          child: InkOverrides(child: GlacierToastProvider(child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: nav!)))),
        ),
        onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (context, _, _) => child),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// What a sheet's work takes of real time (signing, the blends kept in step), then a frame.
  Future<void> work(WidgetTester tester, [int ms = 120]) async {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    if (!shots) return;
    final element = find.byType(WidgetsApp).evaluate().single;
    await tester.runAsync(() async {
      final image = await captureImage(element);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('build/themes/blend/$name.png');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// A device in two circles, Night Owls (whose Lounge is opened to blend) and Comets, which it manages both of.
  Future<({Circles circles, Circle owls, Circle comets, String seed})> twoCircles(WidgetTester tester) async {
    return (await tester.runAsync(() async {
      BlendKeys.app.clear();
      final circles = Circles.forTest(signer: KeysSigner(NetKeys.generate()));
      final owls = (await circles.make(name: 'Night Owls', hue: 'purple', spaces: [CircleSpace.make('Lounge')]))!;
      final comets = (await circles.make(name: 'Comets', hue: 'mint'))!;
      final seed = owls.spaces.first.seed;
      await circles.blends.enable(owls, seed);
      return (circles: circles, owls: owls, comets: comets, seed: seed);
    }))!;
  }

  testWidgets('the strip under a blend\'s header: nothing to invite into yet says so to whoever may; then its circles, and a press opens the blend\'s drawer', (tester) async {
    final w = await twoCircles(tester);
    final circles = w.circles;
    VoiceChannel channel() => circles.bySeed(w.owls.seed)!.channelOf(circles.bySeed(w.owls.seed)!.space(w.seed)!);
    await page(tester, Column(children: [BlendStrip(channel: channel(), circles: circles)]));
    expect(find.textContaining('No other circle yet'), findsOneWidget, reason: 'opened to blend, nobody in it: the way to invite');
    expect(find.byType(CircleTagChip), findsNothing);

    await tester.runAsync(() => circles.blends.bringIn(circles.bySeed(w.owls.seed)!, w.seed, w.comets));
    await work(tester);
    expect(find.byKey(const ValueKey('circle-tag-h')), findsOneWidget);
    expect(find.text('Night Owls'), findsOneWidget);
    expect(find.text('Comets'), findsOneWidget);
    // GMFB-86 (@jerbo): said in words, the circle this device speaks from first.
    expect(find.text('Blend chat with:'), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('circle-tag-h'))).left, lessThan(tester.getRect(find.text('Comets')).left), reason: 'your own circle first');
    expect(find.byKey(const ValueKey('blend-strip-more')), findsNothing, reason: 'two circles: both named');
    await shoot(tester, 'strip');

    // Two more circles: two are named, the rest behind "2 more", pressed for their list.
    for (final name in ['Larks', 'Moths']) {
      await tester.runAsync(() async {
        final other = (await circles.make(name: name, hue: 'orange'))!;
        await circles.blends.bringIn(circles.bySeed(w.owls.seed)!, w.seed, other);
      });
      await work(tester);
    }
    expect(find.byKey(const ValueKey('blend-strip-more')), findsOneWidget);
    expect(find.text('2 more'), findsOneWidget);
    expect(find.text('Larks'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('blend-strip-more')));
    await tester.pump(const Duration(milliseconds: 300));
    final list = find.byKey(const ValueKey('blend-strip-more-list'));
    expect(find.descendant(of: list, matching: find.text('Larks')), findsOneWidget);
    expect(find.descendant(of: list, matching: find.text('Moths')), findsOneWidget);
    expect(find.byType(BlendDrawerList), findsNothing, reason: 'the list, not the drawer');
    await shoot(tester, 'strip-more');
    await tester.tapAt(const Offset(5, 400));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('blend-strip')));
    await work(tester, 20);
    expect(find.byType(BlendDrawerList), findsOneWidget);
    expect(find.byKey(const ValueKey('blend-drawer-circle-h')), findsOneWidget);
    expect(find.byKey(const ValueKey('blend-drawer-invite')), findsOneWidget, reason: 'it manages the host circle\'s spaces');
    expect(find.byKey(const ValueKey('blend-drawer-as')), findsOneWidget, reason: 'in two of its circles: which it writes as');
    expect(find.byKey(ValueKey('blend-drawer-leave-${w.comets.seed}')), findsOneWidget);
    await shoot(tester, 'drawer');
    await tester.runAsync(circles.clear);
  });

  testWidgets('the Invite a circle drawer: a circle of one\'s own at a press, a friend sent an invite of their own, a link that waits with who it is for', (tester) async {
    final w = await twoCircles(tester);
    final circles = w.circles;
    final buddies = Buddies(_KeptBuddies(const [Buddy(username: 'maya', id: 'maya-id', key: 'k', name: 'Maya Chen'), Buddy(username: 'sam', id: 'sam-id', key: 'k', name: 'Sam Ortiz')]));
    await tester.runAsync(buddies.start);
    final sent = <String>[];
    circles.blends.sendOverride = (f, body) async {
      sent.add('${f.shown}: ${body['t']}');
      return true;
    };
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add('${(call.arguments as Map)['text']}');
      return null;
    });
    await page(tester, SingleChildScrollView(child: InviteCircleList(circle: w.owls.seed, seed: w.seed, buddies: buddies, circles: circles)), size: const Size(390, 1100));
    expect(find.byKey(const ValueKey('invite-circle-intro')), findsOneWidget);
    expect(find.byKey(ValueKey('invite-circle-own-${w.comets.seed}')), findsOneWidget);
    expect(find.text('Bring it in now'), findsOneWidget);
    expect(find.text('Maya Chen'), findsOneWidget);
    await shoot(tester, 'invite-drawer');

    // A circle of one's own: in, with nothing to pass on.
    await tester.tap(find.byKey(ValueKey('invite-circle-own-${w.comets.seed}')));
    await work(tester);
    expect(circles.bySeed(w.comets.seed)!.space(w.seed)?.blendGuest, isNotNull);
    expect(find.text('In the blend'), findsOneWidget);

    // A friend: an invite of their own, said to be sent, and waiting under their name.
    await tester.tap(find.byKey(const ValueKey('invite-circle-friend-maya-id')));
    await work(tester);
    expect(sent, ['Maya Chen: blend-invite']);
    expect(find.text('Invite sent'), findsNWidgets(2), reason: 'said as it goes, and kept on their row');
    var host = circles.bySeed(w.owls.seed)!.space(w.seed)!.blendHost!;
    expect(host.waiting.map((g) => g.to), ['Maya Chen']);
    expect(find.byKey(ValueKey('invite-circle-waiting-${host.waiting.single.id}')), findsOneWidget);
    expect(find.textContaining('lapses in 7 days'), findsOneWidget);

    // A link: made as it is copied, the same one for the QR code after.
    await tester.tap(find.byKey(const ValueKey('invite-circle-copy')));
    await work(tester);
    expect(copied.single, startsWith('https://satellite.im/join/#b.'));
    host = circles.bySeed(w.owls.seed)!.space(w.seed)!.blendHost!;
    expect(host.waiting.map((g) => g.to), ['Maya Chen', '']);
    expect(find.text('A link'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('invite-circle-qr')));
    await tester.tap(find.byKey(const ValueKey('invite-circle-qr')));
    await work(tester);
    expect(find.byKey(const ValueKey('invite-circle-qr-code')), findsOneWidget);
    expect(circles.bySeed(w.owls.seed)!.space(w.seed)!.blendHost!.waiting.length, 2, reason: 'no second link for the code');
    await shoot(tester, 'invite-drawer-used');
    circles.blends.sendOverride = null;
    await tester.runAsync(circles.clear);
  });

  testWidgets('an invite opened: the blend and who hosts it, this device\'s circles to choose from, and why one can\'t be', (tester) async {
    final w = await twoCircles(tester);
    final circles = w.circles;
    final inv = (await tester.runAsync(() => circles.blends.invite(circles.bySeed(w.owls.seed)!, w.seed)))!;
    final o = circles.blends.offer('Maya sent this: ${inv.link}.', from: 'Maya Chen')!;
    expect(o.link, inv.link);
    await page(tester, SingleChildScrollView(child: BlendOfferList(offer: o, circles: circles)));
    expect(find.byKey(const ValueKey('blend-offer-what')), findsOneWidget);
    expect(find.text('Maya Chen invited your circle into Lounge'), findsOneWidget);
    expect(find.textContaining('hosts this blend'), findsOneWidget, reason: 'its host can\'t be brought into it');
    await shoot(tester, 'offer');
    await tester.tap(find.byKey(ValueKey('blend-offer-circle-${w.comets.seed}')));
    await work(tester);
    expect(circles.bySeed(w.comets.seed)!.space(w.seed)?.blendGuest?.hostName, 'Night Owls');
    expect(circles.blends.offers, isEmpty, reason: 'answered');

    // One nobody took up in a week.
    final stale = BlendOffer(link: 'x', invite: BlendInvite(seed: w.seed, secret: 'ab' * 32, hostOwner: w.owls.owner, hostName: 'Night Owls', hostHue: 'purple', name: 'Den', kind: SpaceKind.voice, made: DateTime.now().millisecondsSinceEpoch - 8 * Duration.millisecondsPerDay), at: DateTime.now());
    await page(tester, SingleChildScrollView(child: BlendOfferList(offer: stale, circles: circles)));
    expect(find.byKey(const ValueKey('blend-offer-lapsed')), findsOneWidget);
    expect(find.byKey(ValueKey('blend-offer-circle-${w.comets.seed}')), findsNothing);
    await tester.runAsync(circles.clear);
  });

  testWidgets('an invite waiting in the Circles tab, its link in a message, and a blend the circle was taken out of, in every look', (tester) async {
    final owner = NetCrypto.hex(NetKeys.generate().public);
    final inv = BlendInvite(seed: seed, secret: 'cd' * 32, hostOwner: owner, hostName: 'Night Owls', hostHue: 'purple', name: 'Owls × Rockets', kind: SpaceKind.voice, made: DateTime.now().millisecondsSinceEpoch);
    final offer = BlendOffer(link: inv.link, invite: inv, from: 'Maya Chen', at: DateTime.now(), fresh: true);
    final circles = Circles.forTest(signer: KeysSigner(NetKeys.generate()));
    for (final look in Look.values) {
      for (final theme in [if (look.light) 'light', if (look.dark) 'dark']) {
        await page(
          tester,
          look: look,
          theme: theme,
          size: const Size(390, 720),
          Builder(builder: (context) {
            final t = context.tokens;
            // Scrolled where a look's wide letters make it taller than the screen.
            return SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BlendOfferCard(offer: offer, onChoose: () {}, onLater: () {}),
              BlendOfferRow(offer: offer.copyWith(later: true), onChoose: () {}, onDismiss: () {}),
              Padding(padding: EdgeInsets.all(t.space(3)), child: BlendOfferBannerCard(offer: offer, onOpen: () {}, onLater: () {}, onChoose: () {})),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.space(3)),
                child: LinkedText('Bring your circle: ${inv.link}', ink: t.color('app-ink'), style: pageText(t, t.fontSize('md'), color: t.color('app-ink'))),
              ),
              const Padding(padding: EdgeInsets.all(12), child: BlendCircleHeading(tag: BlendTag(id: 'a1', name: 'Rockets', hue: 'coral'), count: 4)),
              Padding(padding: EdgeInsets.all(t.space(3)), child: BlendOutFoot(channel: VoiceChannel(seed: seed, name: 'Lounge', circle: 'c', blend: true), circles: circles)),
            ]));
          }),
        );
        expect(tester.takeException(), isNull, reason: '${look.name} $theme');
        expect(find.text('Choose a circle'), findsNWidgets(2), reason: 'the card and the banner');
        expect(find.textContaining('Maya Chen invited one of your circles'), findsNWidgets(2));
        // The link's two hundred letters give way to what it is an invite into, with its card under the words.
        expect(find.byType(BlendLinkCard), findsOneWidget);
        expect(find.textContaining('Invite into Owls × Rockets', findRichText: true), findsOneWidget);
        expect(find.textContaining(inv.link.substring(30, 60), findRichText: true), findsNothing);
        expect(find.byKey(const ValueKey('blend-out-foot')), findsOneWidget);
        await shoot(tester, 'cards-${look.name}-$theme');
      }
    }
  });

  // Shared with another circle: only then is it drawn as a blend (a space just opened to blend keeps its kind's mark).
  final space = const CircleSpace(seed: seed, name: 'Owls × Rockets').withBlendHost(BlendHost.fresh().withCircles([BlendCircle.invite().copyWith(name: 'Rockets', hue: 'coral', joined: 1)]));
  Widget sample() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        const Row(children: [SizedBox(width: 16), BlendBadge(size: 18), SizedBox(width: 12), BlendBadge(size: 30), SizedBox(width: 12), BlendBadge(size: 30, live: true), SizedBox(width: 12), BlendMark(size: 40)]),
        const SizedBox(height: 16),
        const Row(children: [
          SizedBox(width: 16),
          CircleTagChip(tag: BlendTag(id: 'h', name: 'Night Owls', hue: 'purple'), small: true),
          SizedBox(width: 8),
          CircleTagChip(tag: BlendTag(id: 'a1', name: 'Rockets', hue: 'coral'), small: true),
          SizedBox(width: 8),
          CircleTagChip(tag: BlendTag(id: 'b2', name: 'Comets', hue: 'mint')),
        ]),
        const SizedBox(height: 12),
        CircleSpaceTile(
          space: CircleSpaceView(space: space, channel: VoiceChannel(seed: seed, name: space.name, circle: 'c', blend: true), unread: 2, lastMessage: 'Ben: anyone up for a game?'),
          onPress: () {},
        ),
      ]);

  for (final look in Look.values) {
    testWidgets('a blend\'s mark, its tags and its row draw in ${look.name}', (tester) async {
      for (final theme in [if (look.light) 'light', if (look.dark) 'dark']) {
        await draw(tester, sample(), look: look, theme: theme);
        expect(tester.takeException(), isNull, reason: '${look.name} $theme');
        expect(find.byType(BlendMark), findsNWidgets(5));
        expect(find.text('Rockets'), findsOneWidget);
        if (shots) {
          final element = find.byType(WidgetsApp).evaluate().single;
          await tester.runAsync(() async {
            final image = await captureImage(element);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            final file = File('build/themes/blend/${look.name}-$theme.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }
    });
  }

  test('the three circles meet in the middle, each the same size, the box holding them all', () {
    for (final s in [18.0, 40.0]) {
      final at = BlendMarkPainter.centres(s), r = BlendMarkPainter.radius(s);
      final middle = Offset(at.map((c) => c.dx).reduce((a, b) => a + b) / 3, at.map((c) => c.dy).reduce((a, b) => a + b) / 3);
      for (final c in at) {
        expect((c - middle).distance, lessThan(r), reason: 'every circle covers the middle, where all three add up to white');
        expect(c.dx - r, greaterThanOrEqualTo(0));
        expect(c.dx + r, lessThanOrEqualTo(s));
        expect(c.dy - r, greaterThanOrEqualTo(0));
        expect(c.dy + r, lessThanOrEqualTo(s + 0.01));
      }
    }
  });
}
