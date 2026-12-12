import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/desktop/link/crypto.dart';
import 'package:ghost_messaging/desktop/link/link.dart';
import 'package:ghost_messaging/desktop/main.dart';
import 'package:ghost_messaging/desktop/remote.dart';
import 'package:ghost_messaging/desktop/store.dart';
import 'package:ghost_messaging/desktop/ui/desk_title_bar.dart';
import 'package:ghost_messaging/desktop/ui/link_offer.dart';
import 'package:ghost_messaging/desktop/ui/shell.dart';
import 'package:ghost_messaging/desktop/ui/wizard.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/standalone.dart';
import 'package:ghost_messaging/standalone/welcome.dart';
import 'package:ghost_messaging/ui/account_screens.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:glacier/glacier.dart';

/// A computer with no phone linked (Matt, 2026-11-18: "a user can use the app without linking the phone since some
/// people may be joining just to enter circles or use telegram and signal but not SMS. make setting up SMS and such and
/// linking to a phone an optional step"): a username, then linking offered and passed by, then the app; linking from
/// Settings opens the app again on the phone.
class _Store implements LinkStore {
  PairedPhone? kept;
  @override
  Future<PairedPhone?> load() async => kept;
  @override
  Future<void> save(PairedPhone phone) async => kept = phone;
  @override
  Future<void> clear() async => kept = null;
}

class _Link extends PhoneLink {
  _Link() : super(store: _Store(), name: 'Test Mac', app: '0.9.3');
  void linked(PairedPhone? p) {
    phone = p;
    notifyListeners();
  }
}

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('ghost-desk-alone');
  });
  tearDown(() {
    Sms.standalone = false;
    Sms.phoneTexts = false;
    DeskTitleBar.setup.value = false;
    dir.deleteSync(recursive: true);
  });

  Future<({_Link link, DeskStore store, int Function() restarts})> open(WidgetTester tester, {String? username, Size size = const Size(1100, 740), PairedPhone? phone}) async {
    tester.view.physicalSize = size * 2.0;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
    installSettingsStyles(sheet);
    final own = StandaloneCalls(Directory('${dir.path}/standalone'), keychain: false);
    await tester.runAsync(own.load);
    Sms.calls = own;
    Sms.standalone = true;
    final meStore = MemoryMeStore();
    if (username != null) meStore.set('me_username', username);
    await tester.runAsync(() => Me.instance.start(meStore, ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    final store = DeskStore(dir, keychain: false);
    final link = _Link();
    // A phone linked before the app opens, as lib/desktop/main.dart has it from the pairing kept.
    if (phone != null) link.linked(phone);
    var restarts = 0;
    await tester.pumpWidget(DesktopApp(sheet: sheet, state: AppState(), link: link, calls: LinkCalls(link, store), store: store, relaunch: () async => restarts++));
    await settle(tester);
    return (link: link, store: store, restarts: () => restarts);
  }

  // The window is small for signing up or in (lib/desktop/window_size.dart; Matt, 2026-11-20: "make the sign up / sign
  // in window smaller"): the welcome fits it, 480 by 720, with nothing cut off.
  testWidgets('the welcome fits the small window it is shown in', (tester) async {
    await open(tester, size: const Size(480, 720));
    expect(find.byType(StandaloneWelcome), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'nothing overflows');
  });

  testWidgets('first a username, said in a computer\'s words', (tester) async {
    await open(tester);
    expect(find.byType(StandaloneWelcome), findsOneWidget);
    // Only a username (Matt, 2026-11-30: "the signup flow should literally just be asking them for their username").
    expect(find.byKey(const ValueKey('welcome-username')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-password')), findsNothing);
    // The username, and a friend's invite code, which may be left empty (Matt, 2026-12-09).
    expect(find.byType(GlacierInput), findsNWidgets(2));
    expect(find.byKey(const ValueKey('welcome-referral')), findsOneWidget);
    expect(find.byType(PairWizard), findsNothing, reason: 'no phone is asked for before anything else');
    // Signing in is a section on this same page, not a page first (Matt, 2026-11-20: "it should have an 'already have
    // an account' section on the first page").
    expect(find.text('Already have an account?'), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-sign-in')), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    // The title strip holds none of the app's buttons (Stardust, Share feedback, the pills, Back) over signing up
    // (Matt, 2026-12-10), nor over signing in.
    expect(DeskTitleBar.setup.value, isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('welcome-sign-in')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('welcome-sign-in')));
    await settle(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(DeskTitleBar.setup.value, isTrue);
  });

  // No offer to link a phone after the username (Matt, 2026-11-30: "there should only be two setups to entry"): the
  // app opens, and Settings › Your phone links one whenever it is wanted.
  testWidgets('with a username the app opens at once, no phone offered; Settings › Your phone links one later', (tester) async {
    final o = await open(tester, username: 'matt');
    expect(find.byType(LinkOffer), findsNothing);
    expect(find.byType(DeskShell), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.textContaining('phone isn'), findsNothing, reason: 'nothing says a phone is missing');
    expect(DeskTitleBar.setup.value, isFalse, reason: 'the app\'s buttons are on the title strip over the app');
    tester.state<AppShellState>(find.byType(AppShell)).settings('phone');
    await settle(tester);
    expect(find.text('Link an Android phone'), findsWidgets);
    o.link.linked(PairedPhone(id: 'd387c0690aec58b7', name: 'Galaxy Z Fold8', key: DeskCrypto.randomBytes(32), mode: 'both', relay: 'wss://gogho.st/relay', since: DateTime.now()));
    await settle(tester);
    expect(find.byType(LinkRestarting), findsOneWidget);
    expect(DeskTitleBar.setup.value, isTrue, reason: 'and off it while the app opens again on the phone');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await tester.pump(const Duration(seconds: 1));
    expect(o.restarts(), 1);
  });

  // Linked, it stays itself (Matt, 2026-12-11: "desktop stands on it's own by default linking a phone should be a
  // secondary optional step that you can do just to sync things over the network and sync SMS"): opened with its phone
  // linked, the app opens at once and never again on its own; unlinked, it opens again, on its own.
  testWidgets('opened with a phone linked for its texts: the app at once, no restart; unlinked, it opens again on its own', (tester) async {
    Sms.phoneTexts = true;
    final o = await open(tester, username: 'matt', phone: PairedPhone(id: 'd387c0690aec58b7', name: 'Galaxy Z Fold8', key: DeskCrypto.randomBytes(32), mode: 'both', relay: 'wss://gogho.st/relay', since: DateTime.now()));
    expect(find.byType(DeskShell), findsOneWidget);
    expect(find.byType(LinkRestarting), findsNothing);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await tester.pump(const Duration(seconds: 1));
    expect(o.restarts(), 0, reason: 'a computer already linked opens as itself');
    // Settings › Your phone: the account each is on, said once the phone says.
    tester.state<AppShellState>(find.byType(AppShell)).settings('phone');
    await settle(tester);
    expect(find.text('Your phone\'s account'), findsOneWidget);
    o.link.linked(null);
    await settle(tester);
    expect(find.byType(LinkRestarting), findsOneWidget);
    expect(find.text('Your phone is unlinked'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await tester.pump(const Duration(seconds: 1));
    expect(o.restarts(), 1);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  // What is written to the folder (the choice to pass linking by) takes real time.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}
