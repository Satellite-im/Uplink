/// SOCKS5 (RFC 1928, with RFC 1929's username and password) on this device's loopback, both ends: the app's
/// connections go out through a SOCKS5 proxy on this device ([socksConnect]), which is either Tor's (Arti, in the
/// Rust core: tor_core.dart) or the hop's bridge to another relay (hop_bridge.dart, the server end: [readSocksAsk]).
/// One way out, whichever carries it (tunnel.dart).
///
/// The name, never an address looked up here, is what is handed on (address type 3): the device never asks its own
/// DNS for a host it reaches through a tunnel, which would say where it is going to whoever answers.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A SOCKS5 proxy refused, or couldn't make, a connection: [code] is the reply's (RFC 1928, 6), 0 where the proxy
/// itself failed to answer as one.
class SocksError implements IOException {
  const SocksError(this.message, [this.code = 0]);
  final String message;
  final int code;
  @override
  String toString() => 'SocksError: $message';
}

/// Reads what a socket says, a number of bytes at a time, until what reads it from then on takes over ([subscription]).
class SocketBytes {
  SocketBytes(Socket socket) {
    _sub = socket.listen(
      (b) {
        _have.add(b);
        _wake();
      },
      onError: (Object e) {
        _failed = e;
        _wake();
      },
      onDone: () {
        _ended = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  late final StreamSubscription<Uint8List> _sub;
  final _have = BytesBuilder(copy: false);
  Completer<void>? _waiting;
  Object? _failed;
  bool _ended = false;

  void _wake() {
    final w = _waiting;
    _waiting = null;
    w?.complete();
  }

  /// The next [n] bytes.
  Future<Uint8List> take(int n) async {
    while (_have.length < n) {
      if (_failed != null) throw SocksError('the proxy\'s connection failed: $_failed');
      if (_ended) throw const SocksError('the proxy closed the connection');
      await (_waiting ??= Completer<void>()).future;
    }
    final all = _have.takeBytes();
    if (all.length > n) _have.add(Uint8List.sublistView(all, n));
    return Uint8List.sublistView(all, 0, n);
  }

  /// What was read past what was taken.
  Uint8List get rest => _have.takeBytes();

  /// Stops reading, for TLS to take the socket over: nothing must have come past the handshake.
  void pauseForTls() => _sub.pause();

  /// The subscription, for what reads the bytes from here on.
  StreamSubscription<Uint8List> get subscription => _sub;
}

/// How long [socksConnect] waits for the proxy to make a connection, unless told otherwise: two minutes, for Tor, which
/// may have to fetch an onion address's descriptor and make a rendezvous before it can answer.
const socksWithin = Duration(seconds: 120);

/// A connection to [host]:[port] through the SOCKS5 proxy on this device's [proxyPort]: with TLS spoken to [tlsHost]
/// (the host itself unless named: a relay's own name, over its onion address) where [secure], as HttpClient's
/// connection factory must hand back for an https address. [isolation], where given, goes as the username: Tor keeps
/// connections with different ones on different circuits, so one service can't be told from another by its exit.
Future<Socket> socksConnect(int proxyPort, String host, int port, {bool secure = false, String? tlsHost, String? isolation, SecurityContext? context, Duration timeout = socksWithin}) async {
  final socket = await Socket.connect(InternetAddress.loopbackIPv4, proxyPort, timeout: const Duration(seconds: 5));
  final reader = SocketBytes(socket);
  try {
    await _ask(socket, reader, host, port, isolation).timeout(timeout, onTimeout: () => throw const SocksError('no answer from the proxy in time', 6));
  } catch (_) {
    socket.destroy();
    rethrow;
  }
  if (secure) {
    // TLS takes the socket's own reading over (SecureSocket.secure detaches it): this reader must stop, not end, since
    // ending a socket's only listener closes its reading side.
    reader.pauseForTls();
    return SecureSocket.secure(socket, host: tlsHost ?? host, context: context);
  }
  return _AfterHandshake(socket, reader.subscription, reader.rest);
}

Future<void> _ask(Socket socket, SocketBytes reader, String host, int port, String? isolation) async {
  final name = utf8.encode(host);
  if (name.isEmpty || name.length > 255) throw SocksError('a host name SOCKS can\'t carry: $host');
  final user = isolation == null ? null : utf8.encode(isolation.length > 200 ? isolation.substring(0, 200) : isolation);
  socket.add([5, 1, user == null ? 0 : 2]);
  final chose = await reader.take(2);
  if (chose[0] != 5) throw const SocksError('not a SOCKS5 proxy');
  if (chose[1] == 2 && user != null) {
    socket.add([1, user.length, ...user, 1, 0x2d]);
    final ok = await reader.take(2);
    if (ok[1] != 0) throw const SocksError('the proxy refused the username');
  } else if (chose[1] != 0) {
    throw const SocksError('the proxy wants a way of signing in this doesn\'t have');
  }
  socket.add([5, 1, 0, 3, name.length, ...name, port >> 8, port & 0xff]);
  final head = await reader.take(4);
  if (head[0] != 5) throw const SocksError('not a SOCKS5 proxy');
  if (head[1] != 0) throw SocksError('the proxy couldn\'t connect: ${socksReplyWords(head[1])}', head[1]);
  // The address the proxy says it bound: read past and never used.
  final skip = switch (head[3]) {
    1 => 4,
    4 => 16,
    3 => (await reader.take(1))[0],
    _ => throw const SocksError('the proxy\'s answer names no address'),
  };
  await reader.take(skip + 2);
}

/// What a SOCKS5 reply's code means, in words (RFC 1928, 6).
String socksReplyWords(int code) => switch (code) {
  1 => 'general failure',
  2 => 'not allowed',
  3 => 'network unreachable',
  4 => 'host unreachable',
  5 => 'connection refused',
  6 => 'timed out',
  7 => 'command not supported',
  8 => 'address type not supported',
  _ => 'error $code',
};

/// What an app asked the proxy for, as its server end reads it ([readSocksAsk]).
typedef SocksAsk = ({String host, int port, String? user});

/// The server end's handshake on [socket] up to the request: what it asks to connect to (CONNECT to a name, IPv4 or
/// IPv6 address; no auth or any username and password), or a [SocksError] (the socket answered as RFC 1928 says).
/// Then [socksAnswer] says whether it was reached. [take] is the socket's next bytes ([SocketBytes.take]).
Future<SocksAsk> readSocksAsk(Socket socket, Future<Uint8List> Function(int n) take) async {
  final hello = await take(2);
  if (hello[0] != 5) throw const SocksError('not SOCKS5');
  final methods = await take(hello[1]);
  String? user;
  if (methods.contains(2)) {
    socket.add([5, 2]);
    final v = await take(2);
    final name = await take(v[1]);
    final passLength = (await take(1))[0];
    await take(passLength);
    user = utf8.decode(name, allowMalformed: true);
    socket.add([1, 0]);
  } else if (methods.contains(0)) {
    socket.add([5, 0]);
  } else {
    socket.add([5, 0xff]);
    throw const SocksError('no way of signing in in common');
  }
  final head = await take(4);
  if (head[0] != 5) throw const SocksError('not SOCKS5');
  if (head[1] != 1) {
    socksAnswer(socket, 7);
    throw const SocksError('only CONNECT', 7);
  }
  final String host;
  switch (head[3]) {
    case 1:
      host = InternetAddress.fromRawAddress(await take(4)).address;
    case 4:
      host = InternetAddress.fromRawAddress(await take(16)).address;
    case 3:
      host = utf8.decode(await take((await take(1))[0]), allowMalformed: true);
    default:
      socksAnswer(socket, 8);
      throw const SocksError('address type not supported', 8);
  }
  final p = await take(2);
  return (host: host, port: p[0] << 8 | p[1], user: user);
}

/// The server end's answer to a request: [code] 0 where it was reached (with no bound address worth saying).
void socksAnswer(Socket socket, int code) => socket.add([5, code, 0, 1, 0, 0, 0, 0, 0, 0]);

/// A socket after a SOCKS handshake read on it, as HttpClient wants one: what it says from here on (anything read past
/// the handshake first), the rest as the socket itself.
class _AfterHandshake extends Stream<Uint8List> implements Socket {
  _AfterHandshake(this._socket, StreamSubscription<Uint8List> reading, Uint8List early) {
    _out = StreamController<Uint8List>(
      onPause: reading.pause,
      onResume: reading.resume,
      onCancel: reading.cancel,
    );
    if (early.isNotEmpty) _out.add(early);
    reading
      ..onData(_out.add)
      ..onError(_out.addError)
      ..onDone(_out.close);
  }

  final Socket _socket;
  late final StreamController<Uint8List> _out;

  @override
  StreamSubscription<Uint8List> listen(void Function(Uint8List event)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      _out.stream.listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  Encoding get encoding => _socket.encoding;
  @override
  set encoding(Encoding value) => _socket.encoding = value;
  @override
  void add(List<int> data) => _socket.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) => _socket.addError(error, stackTrace);
  @override
  Future<void> addStream(Stream<List<int>> stream) => _socket.addStream(stream);
  @override
  Future<void> close() => _socket.close();
  @override
  Future<void> get done => _socket.done;
  @override
  Future<void> flush() => _socket.flush();
  @override
  void write(Object? object) => _socket.write(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) => _socket.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _socket.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => _socket.writeln(object);
  @override
  InternetAddress get address => _socket.address;
  @override
  int get port => _socket.port;
  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;
  @override
  int get remotePort => _socket.remotePort;
  @override
  void destroy() => _socket.destroy();
  @override
  bool setOption(SocketOption option, bool enabled) => _socket.setOption(option, enabled);
  @override
  Uint8List getRawOption(RawSocketOption option) => _socket.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => _socket.setRawOption(option);
}
