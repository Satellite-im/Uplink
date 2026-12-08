import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glacier/glacier.dart';

import 'ghost_app.dart';

export 'ghost_app.dart' show AppPreferences, GhostApp, preferences;

/// A test draws text as boxes unless the faces are loaded by hand. This loads Ghost.md's own (test/assets/fonts.yaml,
/// as its pubspec.yaml lists them), so a picture taken here is the picture Ghost.md's tests took. (The icons are
/// drawn from their paths, uplink_icons, and need no face.)
Future<void> loadAppFonts() async {
  Future<void> family(String name, Iterable<String> files) async {
    final loader = FontLoader(name);
    for (final file in files) {
      loader.addFont(File(file).readAsBytes().then((bytes) => ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }

  Future<void> pubspec(String path, {String prefix = '', String root = ''}) async {
    String? current;
    final found = <String, List<String>>{};
    for (final line in File(path).readAsLinesSync()) {
      final name = RegExp(r'^\s*- family:\s*(.+)$').firstMatch(line);
      final asset = RegExp(r'^\s*- asset:\s*(.+)$').firstMatch(line);
      if (name != null) current = name.group(1)!.trim();
      if (asset != null && current != null) found.putIfAbsent(current, () => []).add('$root${asset.group(1)!.trim()}');
    }
    for (final entry in found.entries) {
      await family('$prefix${entry.key}', entry.value);
    }
  }

  await pubspec('test/assets/fonts.yaml');
  // KaTeX's faces, which a formula is drawn in (lib/editor/maths): the formula package's own, named as a
  // package's faces are.
  final packages = (jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, dynamic>)['packages'] as List<dynamic>;
  for (final package in packages.cast<Map<String, dynamic>>()) {
    if (package['name'] != 'flutter_math_fork') continue;
    // A package kept in the repository is named from the file that lists it; one from the cache, whole.
    var root = File('.dart_tool/package_config.json').absolute.uri.resolve(package['rootUri'] as String).toFilePath();
    if (!root.endsWith('/')) root = '$root/';
    await pubspec('${root}pubspec.yaml', prefix: 'packages/flutter_math_fork/', root: root);
  }
}

/// The app on a phone's screen (or [size]), ready for a picture: real fonts, real shadows, the token sheets the app
/// loads, and [prefs] as the person's choices. [home] puts one screen under the app's theme in place of the app's own.
///
/// [ratio] is the density the picture is drawn at. [measuredAt] is the device pixel ratio of the page the test's
/// rectangles were read from: the fixtures in this repo were measured in a desktop Chromium at 1, and a page rounds
/// a line of `line-height: normal` in device pixels, so the lines are rounded at that ratio and not at the
/// picture's. A test held to the phone's own page says the phone's (the emulator's is 2.625).
Future<void> pumpApp(WidgetTester tester, {Size size = const Size(390, 844), AppPreferences prefs = const AppPreferences(theme: 'light'), double ratio = 2, double measuredAt = 1, Widget? home}) async {
  debugDisableShadows = false;
  debugFixturePixelRatio = measuredAt;
  addTearDown(() => debugFixturePixelRatio = null);
  tester.view.physicalSize = size * ratio;
  tester.view.devicePixelRatio = ratio;
  tester.view.padding = FakeViewPadding(top: 36 * ratio, bottom: 20 * ratio);
  tester.view.viewPadding = FakeViewPadding(top: 36 * ratio, bottom: 20 * ratio);
  addTearDown(tester.view.reset);
  // The preferences as a launch leaves them on a device that has kept nothing, then the test's own choices over
  // them. Nothing is kept between tests.
  preferences.startWithoutStorage();
  preferences.value = prefs;
  final sheet = await tester.runAsync(() => loadAppSheet());
  await tester.pumpWidget(home == null ? GhostApp(sheet: sheet!) : GhostApp(sheet: sheet!, home: home));
  await tester.pump();
}

/// Writes or checks `test/shots/<name>.png` (`flutter test --update-goldens` writes). Call it last: it puts back the
/// test binding's own switch for shadows, which [pumpApp] turned on and the binding checks as a test ends.
Future<void> shot(WidgetTester tester, String name, {Duration settle = const Duration(seconds: 1)}) async {
  // Past the entrances, so the picture is the screen at rest; what loops (a working bar) is caught where it stands.
  for (var i = 0; i < 4; i++) {
    await tester.pump(settle ~/ 4);
  }
  await expectLater(find.byType(GhostApp), matchesGoldenFile('shots/$name.png'));
  debugDisableShadows = true;
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}
