import 'dart:async';
import 'dart:io';

/// One copy of Uplink Relay at a time. The Mac keeps an app to one copy by its bundle id; Windows and Linux don't, so a
/// second copy, started from the menu or at sign-in twice, would sit in the tray beside the first. The first holds
/// `app.lock` in Uplink Relay's own folder (the system's lock, let go when it ends); a second finds it held, leaves a
/// `show` file asking the first to open its window, and ends.
///
/// This is Uplink Relay's own lock, not the relay's (lib/relay_host/handover.dart): Uplink and Uplink Relay never share
/// it, so neither keeps the other from opening.
class OneCopy {
  OneCopy(this.dir);

  final Directory dir;
  RandomAccessFile? _held;
  Timer? _watch;

  File get _lock => File('${dir.path}${Platform.pathSeparator}app.lock');
  File get _show => File('${dir.path}${Platform.pathSeparator}show');

  /// True where this is the only copy: it holds the lock from now until it ends.
  Future<bool> claim() async {
    await dir.create(recursive: true);
    RandomAccessFile? raf;
    try {
      raf = await _lock.open(mode: FileMode.append);
      await raf.lock(FileLock.exclusive);
      _held = raf;
      return true;
    } catch (_) {
      try {
        await raf?.close();
      } catch (_) {}
      return false;
    }
  }

  /// From a second copy: asks the first to open its window.
  Future<void> askToShow() async {
    try {
      await _show.writeAsString('${DateTime.now().millisecondsSinceEpoch}', flush: true);
    } catch (_) {}
  }

  /// In the first copy: [then] each time a second copy asked, looked at every [every].
  void listen(void Function() then, {Duration every = const Duration(milliseconds: 700)}) {
    _watch?.cancel();
    _watch = Timer.periodic(every, (_) async {
      try {
        if (await _show.exists()) {
          await _show.delete();
          then();
        }
      } catch (_) {}
    });
  }

  Future<void> release() async {
    _watch?.cancel();
    final raf = _held;
    _held = null;
    try {
      await raf?.unlock();
      await raf?.close();
    } catch (_) {}
  }
}
