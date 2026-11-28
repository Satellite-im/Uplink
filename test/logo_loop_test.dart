import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/art/loading_logo.dart';
import 'package:ghost_messaging/art/logo_loop.dart';

/// The loading logo's film gone round once, whole (lib/art/logo_loop.dart; Matt, 2026-11-28: "make it so that the splash
/// screen loading plays at least once on loading all the way through"), counted in its frames as they are shown.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('LogoLoop.frames is the film\'s own count of frames', () async {
    final codec = await ui.instantiateImageCodec(File(LoadingLogo.asset).readAsBytesSync());
    addTearDown(codec.dispose);
    expect(codec.frameCount, LogoLoop.frames, reason: 'tool/loading_logo.sh makes the film; LogoLoop counts its frames');
  });

  test('whole once its last frame has been shown and its first has come round again', () async {
    final film = _Film();
    final loop = LogoLoop.listening(ImageStream()..setCompleter(film));
    final frame = await createTestImage(width: 4, height: 4);
    addTearDown(frame.dispose);
    for (var i = 0; i < LogoLoop.frames; i++) {
      film.show(frame);
    }
    expect(loop.isWhole, isFalse, reason: 'the last frame shown, but not yet for its time');
    film.show(frame);
    expect(loop.isWhole, isTrue);
    await loop.whole;
    // Done listening: a frame more is the logo's alone.
    film.show(frame);
    expect(loop.shown, LogoLoop.frames + 1);
  });

  test('a film that can\'t be read has nothing to play through', () async {
    final film = _Film();
    final loop = LogoLoop.listening(ImageStream()..setCompleter(film));
    film.fail();
    expect(loop.isWhole, isTrue);
  });

  test('a logo standing still (less motion asked for) is done at once', () async {
    final loop = LogoLoop.start(moving: false);
    expect(loop.isWhole, isTrue);
    await loop.whole;
  });

  test('cancelled, it stops listening and never says the film was whole', () async {
    final film = _Film();
    final loop = LogoLoop.listening(ImageStream()..setCompleter(film));
    final frame = await createTestImage(width: 4, height: 4);
    addTearDown(frame.dispose);
    loop.cancel();
    for (var i = 0; i <= LogoLoop.frames; i++) {
      film.show(frame);
    }
    expect(loop.shown, 0);
    expect(loop.isWhole, isFalse);
  });

  testWidgets('the real film, played on the page, goes round once', (tester) async {
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Center(child: LoadingLogo(width: 200, color: Color(0xFF000000)))));
    final loop = LogoLoop.start();
    addTearDown(loop.cancel);
    for (var i = 0; i < 600 && !loop.isWhole; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 42));
    }
    expect(loop.isWhole, isTrue, reason: 'all ${LogoLoop.frames} frames shown (${loop.shown} counted)');
    await tester.pumpWidget(const SizedBox());
  });
}

/// A film the test shows frame by frame, as the pictures' cache would hand them out.
class _Film extends ImageStreamCompleter {
  /// Kept alive as the logo on the page keeps the real one: the loop leaving it doesn't let it go.
  _Film() {
    keepAlive();
  }

  void show(ui.Image image) => setImage(ImageInfo(image: image.clone()));
  void fail() => reportError(exception: StateError('unreadable'), silent: true);
}
