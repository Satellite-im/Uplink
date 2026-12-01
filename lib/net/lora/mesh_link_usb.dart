import 'dart:async';

import 'package:flutter/services.dart';

import 'lora_carrier.dart';

/// A Meshtastic board plugged into an Android phone by USB (android/.../LoraUsb.kt): the phone's own USB host drives the
/// board's serial bridge, and the bytes come and go over a channel. The same frames as over TCP.
class AndroidUsbMeshLink implements MeshLink {
  static const _calls = MethodChannel('ghost_messaging/lora_usb');
  static const _events = EventChannel('ghost_messaging/lora_usb/bytes');
  static const _plugged = EventChannel('ghost_messaging/lora_usb/plugged');

  /// `attached` or `detached` as a board this can drive is plugged into the phone or taken out (LoraUsb.notice), the
  /// app opened for one being plugged in among them.
  static Stream<String> get plugged => _plugged.receiveBroadcastStream().map((e) => '$e');

  StreamController<List<int>> _bytes = StreamController.broadcast();
  StreamSubscription<dynamic>? _sub;
  bool _open = false;

  @override
  String get label => 'USB';

  /// The boards plugged in now, as Android names them: for Settings.
  static Future<List<String>> boards() async {
    try {
      final list = await _calls.invokeListMethod<Map<dynamic, dynamic>>('list') ?? const [];
      return [for (final m in list) '${m['label'] ?? m['name']}'];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> open() async {
    await close();
    _bytes = StreamController.broadcast();
    final out = _bytes;
    _sub = _events.receiveBroadcastStream().listen((b) {
      if (b is Uint8List) out.add(b);
    }, onError: out.addError, onDone: out.close);
    try {
      await _calls.invokeMethod<bool>('open');
    } on PlatformException catch (e) {
      await close();
      throw StateError(e.message ?? e.code);
    }
    _open = true;
  }

  @override
  Future<void> close() async {
    _open = false;
    await _sub?.cancel();
    _sub = null;
    try {
      await _calls.invokeMethod<bool>('close');
    } catch (_) {}
  }

  @override
  void write(List<int> bytes) {
    if (!_open) throw StateError('not open');
    unawaited(_calls.invokeMethod<bool>('write', {'bytes': Uint8List.fromList(bytes)}).then((ok) {
      if (ok != true && !_bytes.isClosed) _bytes.addError(StateError('the board did not take what was written'));
    }, onError: (Object e) {
      if (!_bytes.isClosed) _bytes.addError(e);
    }));
  }

  @override
  Stream<List<int>> get bytes => _bytes.stream;
}
