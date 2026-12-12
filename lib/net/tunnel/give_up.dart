/// Giving up on a connection being made, and leaving nothing open behind it.
///
/// dart:io can't: cancelling a [ConnectionTask] reaches its TCP connection alone. Given up on while TLS is still being
/// agreed (HttpClient's `connectionTimeout`, or the client closed), the socket is out of anyone's reach and stays open
/// for good, and one whose TLS is agreed a moment too late is handed to nobody and stays open too. A slow server, a
/// network that changed, a laptop woken or a busy machine each leave one: Matt's Mac held 176 from the relays' status
/// check alone (docs/performance-audit-2.md, 2026-12-11, which then held its own socket: official_relays_io.dart).
/// This is for everything else the app asks over HTTPS (tunnel.dart).
library;

import 'dart:async';
import 'dart:io';

/// The connection [start] makes, as HttpClient's connection factory must hand back, whose cancelling closes it however
/// far it has come.
///
/// What is cut off is the handshake's own listening to the socket: it is told the other end has closed, as it would be
/// had it done so, and dart:io then fails the handshake and closes the socket itself. The way to tell it is the handler
/// it listens with, which is registered with the zone it is made in, as every stream's is: taken note of there. That
/// handler is dart:io's own business, so a later Dart may listen some other way; nothing then goes wrong but that the
/// socket stays open as before, and test/tunnel_test.dart says so.
///
/// (The other way would be to hold a RawSocket and speak TLS over it, RawSecureSocket, as the relays' status check does:
/// HttpClient wants a Socket, though, and dart:io makes none of one, so every byte the app sends and gets over HTTPS
/// would go through a Socket written here.)
Future<ConnectionTask<Socket>> givingUpCloses(Future<ConnectionTask<Socket>> Function() start) async {
  void Function(RawSocketEvent)? listening;
  var over = false, cancelled = false;
  void cutOff() {
    try {
      listening?.call(RawSocketEvent.readClosed);
    } catch (_) {}
  }

  final task = await runZoned(
    start,
    zoneSpecification: ZoneSpecification(
      registerUnaryCallback: <R, T>(self, parent, zone, f) {
        if (T == RawSocketEvent && !over) {
          listening = (e) => f(e as T);
          // Given up on before it had got this far (a proxy's own connection not made yet): cut off now.
          if (cancelled) scheduleMicrotask(cutOff);
        }
        return parent.registerUnaryCallback(zone, f);
      },
    ),
  );
  unawaited(task.socket.then((s) {
    over = true;
    listening = null;
    // Made after all, when nobody waits for it any more.
    if (cancelled) s.destroy();
  }, onError: (_) {
    over = true;
    listening = null;
  }));
  return ConnectionTask.fromSocket(task.socket, () {
    if (over || cancelled) return;
    cancelled = true;
    task.cancel();
    cutOff();
  });
}
