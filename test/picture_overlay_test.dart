import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/ui/picture_overlay.dart';

import 'support/list_harness.dart';

// GMFB-92, Matt, Mac 0.13.6: "clicking should open fullscreen and give us options to copy, download, etc". The overlay
// every picture opens in (a conversation's, a circle's, another network's) has Copy and Save for the picture itself.

/// A one-pixel PNG.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
  0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, 0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  test('a picture\'s ending is read from its first bytes', () {
    expect(pictureEnding(_png), 'png');
    expect(pictureEnding(Uint8List.fromList('GIF89a....'.codeUnits)), 'gif');
    expect(pictureEnding(Uint8List.fromList([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits])), 'webp');
    expect(pictureEnding(Uint8List.fromList([0, 0, 0, 24, ...'ftypheic'.codeUnits])), 'heic');
    expect(pictureEnding(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), 'jpg');
  });

  testWidgets('on a Mac, Copy puts the picture on the clipboard and Download saves it where the person says', (tester) async {
    if (!Platform.isMacOS) return;
    final asked = <String>[];
    final to = '${Directory.systemTemp.createTempSync('overlay-').path}/saved.png';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_desktop/system'), (call) async {
      asked.add(call.method);
      if (call.method == 'copyImage') return File((call.arguments as Map)['path'] as String).existsSync();
      if (call.method == 'saveFile') return to;
      return null;
    });
    final sheet = await loadSheet(tester);
    await pumpScreen(
      tester,
      sheet,
      Builder(builder: (context) => GestureDetector(key: const ValueKey('open'), behavior: HitTestBehavior.opaque, onTap: () => showPictureOverlay(context, bytes: _png, title: 'Maya Chen'), child: const SizedBox.expand())),
      AppState(),
      size: const Size(1100, 760),
      platform: 'desktop',
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await settle(tester);
    expect(find.byKey(const ValueKey('picture-overlay')), findsOneWidget);
    expect(find.text('Maya Chen'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('picture-overlay-copy')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await settle(tester);
    expect(asked, contains('copyImage'));
    expect(find.text('Picture copied'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('picture-overlay-save')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(tester);
    expect(asked, contains('saveFile'));
    expect(File(to).readAsBytesSync(), _png, reason: 'the picture itself, saved');
  });

  testWidgets('the … closes the picture, then opens what it opens, once however fast it is pressed (GMFB-110)', (tester) async {
    final sheet = await loadSheet(tester);
    var more = 0;
    await pumpScreen(
      tester,
      sheet,
      Builder(builder: (context) => GestureDetector(key: const ValueKey('open'), behavior: HitTestBehavior.opaque, onTap: () => showPictureOverlay(context, bytes: _png, title: 'Maya Chen', more: () => more++), child: const SizedBox.expand())),
      AppState(),
      size: const Size(1100, 760),
      platform: 'desktop',
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await settle(tester);
    final button = find.byKey(const ValueKey('picture-overlay-more'));
    // Pressed twice before a frame is drawn: the second finds the picture already going.
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await settle(tester);
    expect(more, 1);
    expect(find.byKey(const ValueKey('picture-overlay')), findsNothing, reason: 'the picture closed first');
  });
}
