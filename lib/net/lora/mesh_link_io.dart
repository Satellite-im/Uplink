import 'dart:async';
import 'dart:io';

import 'lora_carrier.dart';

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
