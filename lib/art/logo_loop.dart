import 'dart:async';

import 'package:flutter/widgets.dart';

import 'loading_logo.dart';

/// The loading logo's film, gone round once whole (Matt, 2026-11-28: "make it so that the splash screen loading plays
/// at least once on loading all the way through"): what a launch splash waits for before it goes, on a phone
/// (lib/ui/launch_gate.dart) and a computer (lib/desktop/main.dart). Both went as soon as the app was ready, which was
/// often a second or two into the film's four.
///
/// Counted in the film's frames as they are shown, not in seconds: the film is read from the same picture as the
/// logo on the page (the pictures' cache hands both the one stream), and on a device busy opening the app its frames
/// can come late, so four seconds on the clock may not be the whole film. It is whole once its last frame has been
/// shown and the first has come round again.
///
/// Where it won't turn (the device asks for less motion: the logo is its first frame and no more, LoadingLogo.still)
/// or can't be read, there is nothing to play through and it is done at once.
class LogoLoop {
  LogoLoop._(this._stream);

  /// The film's frames: tool/loading_logo.sh makes 97 at 24 a second, a little over four seconds
  /// (test/logo_loop_test.dart holds the picture to it).
  static const frames = 97;

  /// The longest anything waits for the film: past this it has stalled (no screen to draw on, a picture never
  /// read), and the splash goes without it.
  static const longest = Duration(seconds: 8);

  /// Starts listening to the film from now, as the logo is put on the page; [moving] false is done at once.
  /// [bundle] is where the picture is read from (the app's own where null).
  static LogoLoop start({bool moving = true, AssetBundle? bundle}) {
    if (!moving) return LogoLoop._(null).._finish();
    return LogoLoop._(AssetImage(LoadingLogo.asset, bundle: bundle).resolve(ImageConfiguration(bundle: bundle))).._listen();
  }

  /// One that is done already: where there is no film to wait for, or a test's.
  static LogoLoop done() => LogoLoop._(null).._finish();

  /// For a test: one listening to [stream], a film the test shows frame by frame.
  @visibleForTesting
  static LogoLoop listening(ImageStream stream) => LogoLoop._(stream).._listen();

  final ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(_frame, onError: (_, _) => _finish());
  final Completer<void> _done = Completer<void>();
  int _shown = 0;

  /// Listening to [_stream] now: taken off it once only, since a stream left with no listener is let go of, and
  /// taking one off again then is an error.
  bool _listening = false;

  void _listen() {
    _listening = true;
    _stream!.addListener(_listener);
  }

  void _stopListening() {
    if (!_listening) return;
    _listening = false;
    _stream?.removeListener(_listener);
  }

  /// Done once the film has been shown whole, or at once where there is none to show.
  Future<void> get whole => _done.future;

  /// Whether it has been.
  bool get isWhole => _done.isCompleted;

  /// How many of the film's frames have been shown so far.
  int get shown => _shown;

  void _frame(ImageInfo info, bool synchronous) {
    // Each listener is handed a copy of the frame of its own to let go of.
    info.dispose();
    _shown++;
    // The [frames]th has been shown for its time once the one after it comes: the first, round again.
    if (_shown > frames) _finish();
  }

  void _finish() {
    _stopListening();
    if (!_done.isCompleted) _done.complete();
  }

  /// Stops listening (the splash went without it): the film is the logo's alone again.
  void cancel() => _stopListening();
}
