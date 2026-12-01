import 'dart:async';
import 'dart:io';

import '../../platform_info.dart';
import 'lora_carrier.dart';
import 'mesh_link_usb.dart';

/// The link [where] names (LoraCarrier.hostChoice); null where it names none this device can open:
///
/// - `usb`: the board plugged into this Android phone ([AndroidUsbMeshLink]);
/// - `/dev/…` or `serial:/dev/…`: a serial port on a Mac or Linux computer ([SerialMeshLink]);
/// - anything else: `host` or `host:port` of a board on the network ([TcpMeshLink]).
MeshLink? meshLinkFor(String where) {
  final w = where.trim();
  if (w.isEmpty) return null;
  if (w == LoraCarrier.usb) return PlatformInfo.isAndroid ? AndroidUsbMeshLink() : null;
  final port = w.startsWith('serial:') ? w.substring(7) : w;
  if (port.startsWith('/dev/')) return PlatformInfo.isMacOS || PlatformInfo.isLinux ? SerialMeshLink(port) : null;
  return tcpMeshLink(w);
}

/// Where a board could be found from here now, as [meshLinkFor] takes them: the USB serial ports on a computer, and
/// `usb` on an Android phone with a board plugged in. For Settings.
Future<List<String>> boardPlaces() async {
  if (PlatformInfo.isAndroid) return (await AndroidUsbMeshLink.boards()).isEmpty ? const [] : const [LoraCarrier.usb];
  if (!PlatformInfo.isMacOS && !PlatformInfo.isLinux) return const [];
  final names = PlatformInfo.isMacOS ? RegExp(r'^cu\.(usbserial|SLAB_USBtoUART|usbmodem|wchusbserial)') : RegExp(r'^tty(USB|ACM)\d');
  try {
    return [
      await for (final e in Directory('/dev').list())
        if (names.hasMatch(e.uri.pathSegments.last)) e.path,
    ]..sort();
  } catch (_) {
    return const [];
  }
}

/// The link to a Meshtastic board at [where] (`host` or `host:port`; 4403 where no port is given), over TCP; null where
/// [where] says nowhere.
MeshLink? tcpMeshLink(String where) {
  final w = where.trim();
  if (w.isEmpty) return null;
  final colon = w.lastIndexOf(':');
  final port = colon > 0 ? int.tryParse(w.substring(colon + 1)) : null;
  final host = port == null ? w : w.substring(0, colon);
  if (host.isEmpty) return null;
  return TcpMeshLink(host, port ?? TcpMeshLink.defaultPort);
}

/// A Meshtastic board's client API over the network: the same frames as its serial port, on TCP port 4403.
class TcpMeshLink implements MeshLink {
  TcpMeshLink(this.host, [this.port = defaultPort]);
  static const defaultPort = 4403;
  final String host;
  final int port;
  Socket? _socket;
  StreamController<List<int>> _bytes = StreamController.broadcast();

  @override
  String get label => '$host:$port';

  @override
  Future<void> open() async {
    await close();
    _bytes = StreamController.broadcast();
    final s = _socket = await Socket.connect(host, port, timeout: const Duration(seconds: 8));
    s.setOption(SocketOption.tcpNoDelay, true);
    final out = _bytes;
    s.listen(out.add, onError: out.addError, onDone: out.close, cancelOnError: true);
  }

  @override
  Future<void> close() async {
    final s = _socket;
    _socket = null;
    if (s != null) s.destroy();
  }

  @override
  void write(List<int> bytes) {
    final s = _socket;
    if (s == null) throw StateError('not open');
    s.add(bytes);
  }

  @override
  Stream<List<int>> get bytes => _bytes.stream;
}

/// A Meshtastic board on a serial port of a Mac or Linux computer (`/dev/cu.usbserial-0001`, `/dev/ttyUSB0`), at
/// 115200 8N1.
///
/// Dart's own file reads don't stream a serial port: tried on a Heltec V3, they gave a few bytes and then none. So a
/// shell holds the port open, sets it raw with `stty`, and copies it both ways with `cat`, and the app speaks through
/// that shell's stdin and stdout. Closing stdin ends the writer, and the shell's trap ends the reader. The Mac app is
/// not sandboxed (macos/Runner/Release.entitlements), so it may open the port and run the shell.
class SerialMeshLink implements MeshLink {
  SerialMeshLink(this.port);
  final String port;
  Process? _process;
  StreamController<List<int>> _bytes = StreamController.broadcast();

  static const _script = r'''
exec 3<>"$1" || exit 2
stty 115200 raw -echo clocal cs8 -cstopb -parenb -crtscts <&3 || exit 3
cat <&3 &
reader=$!
trap 'kill $reader 2>/dev/null' EXIT INT TERM HUP
cat >&3
''';

  @override
  String get label => port;

  @override
  Future<void> open() async {
    await close();
    if (!await File(port).exists()) throw StateError('$port is not there: is the board plugged in?');
    _bytes = StreamController.broadcast();
    final out = _bytes;
    final p = _process = await Process.start('/bin/sh', ['-c', _script, 'uplink-lora', port]);
    p.stdout.listen(out.add, onError: out.addError, onDone: out.close);
    final err = StringBuffer();
    p.stderr.listen((b) => err.write(String.fromCharCodes(b)));
    // A port that can't be opened or set ends the shell at once, with a reason.
    final ended = await p.exitCode.timeout(const Duration(milliseconds: 400), onTimeout: () => -1);
    if (ended != -1) {
      _process = null;
      // 3: the port opened but refused its settings, every one of them. Seen on a Mac on 2026-12-01 with a CP2102 the
      // system's driver had got stuck on ("tcsetattr: Invalid argument" for any setting, even 9600 baud); unplugging the
      // board and plugging it back in cleared it.
      if (ended == 3) throw StateError('$port opened but would not take its settings. Unplug the board, plug it back in, and try again');
      throw StateError('$port could not be opened${err.isEmpty ? '' : ': ${err.toString().trim()}'}');
    }
  }

  @override
  Future<void> close() async {
    final p = _process;
    _process = null;
    if (p == null) return;
    try {
      await p.stdin.close();
    } catch (_) {}
    await p.exitCode.timeout(const Duration(seconds: 2), onTimeout: () {
      p.kill();
      return -1;
    });
  }

  @override
  void write(List<int> bytes) {
    final p = _process;
    if (p == null) throw StateError('not open');
    p.stdin.add(bytes);
  }

  @override
  Stream<List<int>> get bytes => _bytes.stream;
}
