import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/me/me.dart' show MemoryMeStore;
import 'package:ghost_messaging/ui/account_screens.dart';
import 'package:ghost_messaging/ui/sign_in_asks.dart';

import 'support/list_harness.dart';

/// The two screens of a sign-in approved by a device (docs/DEVICE_APPROVAL.md): the new device's wait, with the code
/// to compare, and the sheet on a device already signed in, with who asks, the same code, and Approve or Refuse.

/// An account signed in here that takes down each answer given to a sign-in.
class _Account extends Account {
  _Account() : super(relay: HubAccountRelay(), port: SmsAccountPort(), store: MemoryMeStore()..kept['acct_address'] = '0x${'ab' * 20}', profiles: AppAccountProfiles(home: '/nowhere'));
  final answers = <(String, bool)>[];
  @override
  Future<void> answerAsk(SignInAsk ask, bool ok) async => answers.add((ask.req, ok));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Account.instance = null);

  Future<void> show(WidgetTester tester, Widget page) async {
    final sheet = (await tester.runAsync(() => loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css'])))!;
    installSettingsStyles(sheet);
    await pumpScreen(tester, sheet, page, AppState(), size: const Size(412, 1400));
  }

  testWidgets('the new device says to approve on another, shows the code, and that none is connected', (tester) async {
    Account.instance = _Account();
    await show(tester, SignInScreen(waiting: AccountNeedsApproval('aa' * 16, '482 913', online: 0)));
    expect(find.byKey(const ValueKey('sign-in-waiting')), findsOneWidget);
    expect(find.textContaining('482 913'), findsOneWidget);
    expect(find.text('None of your devices is connected right now. Open Uplink on one of them.'), findsOneWidget);
    expect(find.text('Waiting for your other device…'), findsOneWidget);
    // Stopped: back to the plain sign-in.
    await tester.tap(find.text('Stop waiting'));
    await settle(tester);
    expect(find.byKey(const ValueKey('sign-in-waiting')), findsNothing);
    expect(find.text('Sign in'), findsWidgets);
  });

  testWidgets('a device already signed in is shown who asks and the same code, and its answer is the one pressed', (tester) async {
    final account = _Account();
    Account.instance = account;
    final ask = SignInAsk(req: 'cc' * 16, by: 'dd' * 16, name: 'Pixel 9', platform: 'android', at: DateTime(2026, 12, 11, 14, 5));
    late BuildContext page;
    await show(tester, Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    }));
    // Refused first: the toast that follows an answer lies over the foot of the next sheet.
    for (final ok in [false, true]) {
      showSignInAsk(page, ask);
      await settle(tester);
      expect(find.textContaining('Pixel 9 · Android'), findsOneWidget);
      expect(find.textContaining(ask.code), findsOneWidget);
      expect(find.textContaining('your whole account'), findsOneWidget);
      await tester.tap(find.text(ok ? 'Approve' : 'Refuse'));
      await settle(tester);
    }
    expect(account.answers, [('cc' * 16, false), ('cc' * 16, true)]);
  });

  testWidgets('one waiting out its days is shown with the day it was asked and the day it is let in', (tester) async {
    Account.instance = _Account();
    final ask = SignInAsk(req: 'cc' * 16, by: 'dd' * 16, name: 'Pixel 9', platform: 'android', at: DateTime(2026, 12, 11, 14, 5), until: DateTime(2026, 12, 14, 14, 5));
    late BuildContext page;
    await show(tester, Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    }));
    showSignInAsk(page, ask);
    await settle(tester);
    expect(find.textContaining('at 2026-12-11 14:05'), findsOneWidget);
    expect(find.textContaining('If nobody refuses, it is let in on 2026-12-14 14:05.'), findsOneWidget);
  });
}
