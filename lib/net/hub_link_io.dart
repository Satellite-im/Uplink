import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'hub_link.dart';
import 'tunnel/tunnel.dart' show Tunnel;

/// [dialHub] where there is dart:io (a phone, a computer, the tests): its WebSocket, given as long to connect as the
/// way there takes ([Tunnel.dialWithin]: ten seconds; through Tor, as long as Tor itself is given, since a relay's
/// onion address reached cold often takes more than ten; through the VPN, as long as its proxy is) and pinged every 25
/// once it has, so one that died without saying so is found out. One given up on that connects after all is closed,
/// not left open and never signed in on.
///
/// Over [client] where one is given (a test's, made under the HttpOverrides it put in); over dart:io's own for
/// WebSockets where not, which it makes once, at the first WebSocket, under the HttpOverrides in force then: the app's
/// (TunnelHttpOverrides, put in on main's first line).
Future<HubLink> dialHub(String url, {HttpClient? client}) async {
  final within = Tunnel.instance.dialWithin(Uri.tryParse(url)?.host ?? '');
  // No compression: what a hub sends is held whole before its length is looked at, and sealed packets don't shrink.
  final connecting = WebSocket.connect(url, customClient: client, compression: CompressionOptions.compressionOff);
  final WebSocket ws;
  try {
    ws = await connecting.timeout(within);
  } on TimeoutException {
    unawaited(connecting.then<void>((late) => late.close(), onError: (Object _) {}));
    rethrow;
  }
  ws.pingInterval = const Duration(seconds: 25);
  return _WebSocketLink(ws);
}

/// [dialGiven] here: [direct], or as much longer as the way to [url]'s host is given ([Tunnel.dialWithin]).
Duration dialGiven(String url, Duration direct) => Tunnel.instance.dialWithin(Uri.tryParse(url)?.host ?? '', direct: direct);

/// [dialProblem] here: a socket's or a WebSocket's own message, without the address and the numbers put around it.
String dialProblem(Object error) => error is SocketException ? error.message.isEmpty ? '$error' : error.message : error is WebSocketException ? error.message : '$error';

/// [HubLink] over dart:io's WebSocket.
class _WebSocketLink implements HubLink, HubLinkEnd {
  _WebSocketLink(this._ws);
  final WebSocket _ws;

  @override
  int? get closeCode => _ws.closeCode;

  @override
  late final Stream<Object> said = _ws.map<Object>((data) => data is String || data is Uint8List ? data as Object : Uint8List.fromList(data as List<int>));

  @override
  void say(Object message) => _ws.add(message);

  @override
  Future<void> close() => _ws.close();
}
