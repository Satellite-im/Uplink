import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/updates.dart';
import 'package:ghost_messaging/net/required_version.dart';
import 'package:ghost_messaging/ui/required_version_gate.dart';

import 'support/space_call_harness.dart';

/// The least version let on (lib/net/required_version.dart; Matt, 2026-12-07: "Is there a way to force update all
/// users"): what a feed's minVersion makes of this copy, and the cover over the app while it is too old
/// (lib/ui/required_version_gate.dart).
void main() {
  group('RequiredVersion', () {
    test('older than a least version the feed offers: behind', () {
      final v = RequiredVersion(installed: '0.13.35');
      var told = 0;
      v.addListener(() => told++);
      v.heard('0.13.36', offers: '0.13.36');
      expect(v.behind, isTrue);
      expect(v.minimum, '0.13.36');
      expect(told, 1);
      // Heard again the same: nothing said.
      v.heard('0.13.36', offers: '0.13.37');
      expect(told, 1);
      // Taken back from the feed: let on again.
      v.heard(null, offers: '0.13.37');
      expect(v.behind, isFalse);
      expect(told, 2);
    });

    test('at or past it, never behind; parts are numbers, not letters', () {
      final v = RequiredVersion(installed: '0.13.10');
      v.heard('0.13.10', offers: '0.13.10');
      expect(v.behind, isFalse);
      v.heard('0.13.9', offers: '0.13.12');
      expect(v.behind, isFalse);
      v.heard('0.13.11', offers: '0.13.12');
      expect(v.behind, isTrue);
    });

    test('a least version the feed does not offer yet, or one that is not a version, is not taken', () {
      final v = RequiredVersion(installed: '0.13.35');
      v.heard('0.13.36', offers: '0.13.35');
      expect(v.behind, isFalse);
      expect(v.minimum, isNull);
      v.heard('0.13', offers: '0.13.36');
      expect(v.behind, isFalse);
      v.heard('lots', offers: '0.13.36');
      expect(v.behind, isFalse);
      v.heard('0.13.36', offers: null);
      expect(v.behind, isFalse);
    });

    test('a description\'s minVersion is read where it is a version', () {
      final feed = Uri.parse('https://satellite.im/mac.json');
      String said(Object? min) => '{"version":"0.13.36","versionCode":9,"sha256":"${'ab' * 32}","bytes":${2 << 20},"url":"u.zip"${min == null ? '' : ',"minVersion":"$min"'}}';
      expect(MacRelease.parse(said('0.13.36'), feed)!.minVersion, '0.13.36');
      expect(MacRelease.parse(said(null), feed)!.minVersion, isNull);
      expect(MacRelease.parse(said('soon'), feed)!.minVersion, isNull);
    });
  });

  group('RequiredVersionGate', () {
    Future<SpaceHarness> load(WidgetTester tester) async {
      final h = await SpaceHarness.load(tester);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
        return switch (call.method) {
          'update' => <String, Object?>{'phase': 'idle', 'current': '0.13.35'},
          'prefs' => <String, String>{},
          _ => null,
        };
      });
      return h;
    }

    const installed = InstalledMac(version: '0.13.35', build: 400, dir: '/tmp/none');
    Widget app() => const Center(child: Text('The app', key: ValueKey('the-app')));

    testWidgets('let on: the app alone', (tester) async {
      final h = await load(tester);
      addTearDown(tester.view.reset);
      final floor = RequiredVersion(installed: '0.13.35');
      final desk = MacUpdates.standing(installed: installed, phase: MacUpdatePhase.idle);
      await h.shoot(tester, RequiredVersionGate(floor: floor, desk: desk, child: app()), 'required-version-none', size: SpaceHarness.computer);
      expect(find.byKey(const ValueKey('required-version-cover')), findsNothing);
      expect(find.byKey(const ValueKey('the-app')).hitTestable(), findsOneWidget);
    });

    testWidgets('too old: the cover over the app, and Relaunch now once the update is in place', (tester) async {
      final h = await load(tester);
      addTearDown(tester.view.reset);
      final floor = RequiredVersion(installed: '0.13.35')..heard('0.13.36', offers: '0.13.36');
      for (final dark in [false, true]) {
        final desk = MacUpdates.standing(installed: installed, phase: MacUpdatePhase.ready);
        await h.shoot(tester, RequiredVersionGate(floor: floor, desk: desk, child: app()), 'required-version-ready', size: SpaceHarness.computer, dark: dark);
        expect(find.byKey(const ValueKey('required-version-cover')), findsOneWidget);
        expect(find.text('Update Uplink to keep going'), findsOneWidget);
        expect(find.text('Relaunch now'), findsOneWidget);
        expect(find.byKey(const ValueKey('the-app')).hitTestable(), findsNothing);
      }
    });

    testWidgets('too old and the update failed: Try again, and Download for the site', (tester) async {
      final h = await load(tester);
      addTearDown(tester.view.reset);
      final floor = RequiredVersion(installed: '0.13.35')..heard('0.13.36', offers: '0.13.36');
      final desk = MacUpdates.standing(installed: installed, phase: MacUpdatePhase.failed, problem: 'The update could not be reached');
      await h.shoot(tester, RequiredVersionGate(floor: floor, desk: desk, child: app()), 'required-version-failed', size: SpaceHarness.phone);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      expect(find.text('The update could not be reached'), findsOneWidget);
    });

    testWidgets('the cover goes once the least version is taken back, and the app is as it was', (tester) async {
      final h = await load(tester);
      addTearDown(tester.view.reset);
      final floor = RequiredVersion(installed: '0.13.35')..heard('0.13.36', offers: '0.13.36');
      final desk = MacUpdates.standing(installed: installed, phase: MacUpdatePhase.idle);
      await h.shoot(tester, RequiredVersionGate(floor: floor, desk: desk, child: app()), 'required-version-idle', size: SpaceHarness.computer);
      expect(find.text('Update now'), findsOneWidget);
      floor.heard(null, offers: '0.13.36');
      await tester.pump();
      expect(find.byKey(const ValueKey('required-version-cover')), findsNothing);
      expect(find.byKey(const ValueKey('the-app')).hitTestable(), findsOneWidget);
    });
  });
}
