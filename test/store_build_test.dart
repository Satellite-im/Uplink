import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/plugins/networks.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/standalone/welcome.dart';
import 'package:ghost_messaging/store_build.dart';
import 'package:ghost_messaging/ui/settings_panes.dart';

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

  test('the welcome says when an account was deleted', () {
    expect(welcomeNote('deleted'), contains('deleted'));
  });
}
