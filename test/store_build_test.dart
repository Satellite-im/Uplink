import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/plugins/networks.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/welcome.dart';
import 'package:ghost_messaging/store_build.dart';
import 'package:ghost_messaging/ui/account_screens.dart' show SignInScreen;
import 'package:ghost_messaging/ui/settings.dart' show SectionPage, SettingsModel;
import 'package:ghost_messaging/ui/settings_panes.dart';
import 'package:flutter/widgets.dart' show ValueKey;

import 'support/space_call_harness.dart';

/// The App Store build (lib/store_build.dart, docs/app-store.md): what it leaves out is out, and nothing else is.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async => null));
  tearDown(() {
    StoreBuild.testAs(null);
    Inbox.instance = null;
  });

  test('the tests are not built as the App Store build', () {
    expect(appStoreBuild, isFalse);
    expect(StoreBuild.on, isFalse);
  });

  test('every plugin it leaves out is one the app ships, and the other networks\' all go', () {
    expect(PluginRegistry.shippedIds, containsAll(StoreBuild.pluginsLeftOut.keys));
    StoreBuild.testAs(true);
    for (final id in StoreBuild.pluginsLeftOut.keys) {
      expect(StoreBuild.leavesOutPlugin(id), isTrue, reason: id);
    }
    for (final p in networkPlugins) {
      expect(StoreBuild.leavesOutPlugin(p.id), isTrue, reason: p.id);
    }
    // What Uplink is for stays.
    for (final id in ['translate', 'recordcall', 'scribe', 'soundboard', 'watch', 'captions']) {
      expect(PluginRegistry.shippedIds, contains(id));
      expect(StoreBuild.leavesOutPlugin(id), isFalse, reason: id);
    }
    StoreBuild.testAs(false);
    for (final id in PluginRegistry.shippedIds) {
      expect(StoreBuild.leavesOutPlugin(id), isFalse, reason: id);
    }
  });

  test('its Settings have none of the sections it leaves out, and the rest are as they were', () {
    final every = [for (final s in settingsSections) s.id];
    StoreBuild.testAs(true);
    final store = [for (final s in settingsSections) s.id];
    expect(store, isNot(anyElement(isIn(StoreBuild.sectionsLeftOut.keys))));
    expect(store, [for (final id in every) if (!StoreBuild.sectionsLeftOut.containsKey(id)) id]);
    expect(store, containsAll(['me', 'about']), reason: 'Me, with the account and deleting it, and About, with the privacy policy and terms');
  });

  test('it has no other networks', () {
    Inbox.instance = null;
    StoreBuild.testAs(true);
    expect(Inbox.instance.networks, isEmpty);
  });

  test('developer mode is never on in it', () {
    final app = AppState()..setFlag('dev_mode', true);
    expect(app.flag('dev_mode'), isTrue);
    StoreBuild.testAs(true);
    expect(app.flag('dev_mode'), isFalse);
  });

  // Only Uplink on an Android phone scans the sign-in code (GMFB-45), so the App Store build signs in by username or
  // recovery words alone, even where it was asked to start on the phone's tab.
  testWidgets('its sign-in has no Phone tab', (tester) async {
    final h = await SpaceHarness.load(tester);
    StoreBuild.testAs(true);
    await h.shoot(tester, const SignInScreen(phone: true), 'store-signin');
    expect(find.text('Recovery words'), findsOneWidget);
    expect(find.text('Phone'), findsNothing);
    expect(find.byKey(const ValueKey('handover-qr')), findsNothing);
    StoreBuild.testAs(false);
    await h.shoot(tester, const SignInScreen(), 'signin');
    expect(find.text('Phone'), findsOneWidget);
  });

  // The App Store updates an App Store app (2.5.2, 2.4.5): the build never looks for a newer version, fetches one or
  // installs one, and the phone's channel is never asked.
  test('it never looks for an update, fetches one or installs one', () async {
    final asked = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      asked.add(call.method);
      return call.method == 'update' ? const {'phase': 'available', 'available': '9.9.9'} : null;
    });
    StoreBuild.testAs(true);
    expect((await Sms.instance.update()).phase, 'disabled');
    await Sms.instance.updateBackground();
    await Sms.instance.updateOnPage();
    await Sms.instance.updateCheck(install: true);
    await Sms.instance.updateInstall();
    await Sms.instance.setAutoUpdate(true);
    expect(asked, isEmpty);
    StoreBuild.testAs(false);
    expect((await Sms.instance.update()).available, '9.9.9');
    expect(asked, ['update']);
  });

  // An iPhone or iPad has no texts and no number of its own to verify, so Settings › Me has no Number row, and what
  // "Remove everything about me" clears is on this device, not "this phone", with no number among it.
  testWidgets('its Settings › Me has no number and no phone', (tester) async {
    final h = await SpaceHarness.load(tester);
    final me = settingsSections.firstWhere((s) => s.id == 'me');
    final model = SettingsModel(AppState());
    addTearDown(model.dispose);
    StoreBuild.testAs(true);
    await h.shoot(tester, SectionPage(section: me, model: model), 'store-me', size: const Size(412, 2400));
    expect(find.text('Number'), findsNothing);
    expect(find.text('Encryption key'), findsNothing);
    expect(find.textContaining('on this device and on the relay server'), findsOneWidget);
    expect(find.textContaining('your number'), findsNothing);
    StoreBuild.testAs(false);
    await h.shoot(tester, SectionPage(section: me, model: model), 'me', size: const Size(412, 2400));
    expect(find.text('Number'), findsOneWidget);
    expect(find.textContaining('your number, and clears the people you watch for, on this phone'), findsOneWidget);
  });

  test('the welcome says when an account was deleted', () {
    expect(welcomeNote('deleted'), contains('deleted'));
  });
}
