import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// The sample rate WebRTC's audio processing works at on a Mac, for a test to see: of what a call plays, and of the
/// microphone as it is handed on. flutter_webrtc gives each side a hook that WebRTC tells its rate whenever it sets its
/// processing up (AudioManager's renderPreProcessingAdapter and capturePostProcessingAdapter, the second the one
/// macos/Runner/VoiceFx.swift cleans the microphone in). An object made here is added to both and keeps what it was
/// last told. The playout's rate is the one that is heard: the plugin has WebRTC hand what it plays back out of that
/// hook's buffer, so a call played through a 32000 Hz one has lost everything above 16 kHz.
///
/// The object is an Objective-C one made at run time, in the app's own process, where an integration test runs. Its
/// "set up" call comes over to Dart with the two numbers alone; the hook's two other calls go to a C function that
/// takes no notice of what it is handed.
class ProcessingRateFixture {
  ProcessingRateFixture._();

  static final _lib = DynamicLibrary.process();
  static final _cls = _lib.lookupFunction<Pointer<Void> Function(Pointer<Utf8>), Pointer<Void> Function(Pointer<Utf8>)>('objc_getClass');
  static final _selOf = _lib.lookupFunction<Pointer<Void> Function(Pointer<Utf8>), Pointer<Void> Function(Pointer<Utf8>)>('sel_registerName');
  static final _send = _lib.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>), Pointer<Void> Function(Pointer<Void>, Pointer<Void>)>('objc_msgSend');
  static final _sendOne = _lib.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>), Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)>('objc_msgSend');
  static final _pair = _lib.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, IntPtr), Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int)>('objc_allocateClassPair');
  static final _method = _lib.lookupFunction<Uint8 Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Utf8>), int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Utf8>)>('class_addMethod');
  static final _register = _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('objc_registerClassPair');

  static Pointer<Void> _c(String name) => using((a) => _cls(name.toNativeUtf8(allocator: a)));
  static Pointer<Void> _s(String name) => using((a) => _selOf(name.toNativeUtf8(allocator: a)));

  static NativeCallable<Void Function(Pointer<Void>, Pointer<Void>, IntPtr, IntPtr)>? _told;
  static int _playoutProbe = 0;

  /// The rate the playout was last set up at, and the microphone; null until WebRTC has said one.
  static int? playout, microphone;

  /// Forgets what was told, before a call whose own rates are wanted.
  static void forget() => playout = microphone = null;

  /// Adds the object to both hooks, once.
  static void attach() {
    if (_told != null) return;
    final told = _told = NativeCallable<Void Function(Pointer<Void>, Pointer<Void>, IntPtr, IntPtr)>.listener((Pointer<Void> self, Pointer<Void> cmd, int rate, int channels) {
      if (self.address == _playoutProbe) {
        playout = rate;
      } else {
        microphone = rate;
      }
    });
    final nothing = _lib.lookup<NativeFunction<Void Function()>>('getpid').cast<Void>();
    // The class and its method types stay for the life of the process, as Objective-C keeps them.
    final made = _pair(_c('NSObject'), 'UplinkProcessingRateProbe'.toNativeUtf8(), 0);
    _method(made, _s('audioProcessingInitializeWithSampleRate:channels:'), told.nativeFunction.cast(), 'v@:QQ'.toNativeUtf8());
    _method(made, _s('audioProcessingProcess:'), nothing, 'v@:@'.toNativeUtf8());
    _method(made, _s('audioProcessingRelease'), nothing, 'v@:'.toNativeUtf8());
    _register(made);
    final manager = _send(_c('AudioManager'), _s('sharedInstance'));
    for (final hook in ['renderPreProcessingAdapter', 'capturePostProcessingAdapter']) {
      final one = _send(_send(made, _s('alloc')), _s('init'));
      if (hook == 'renderPreProcessingAdapter') _playoutProbe = one.address;
      _sendOne(_send(manager, _s(hook)), _s('addProcessing:'), one);
    }
  }
}
