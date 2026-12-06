/// Hops carried over a link between relays (docs/CIRCLE_RELAYS.md in the app, section 4; Matt, 2026-12-06): most home
/// computers can't be dialled, so a circle relay keeps links open outward to the official relays, and a hop reaches it
/// over one of them. The host opens no port and nobody learns its address.
///
/// On a link, besides what federation carries:
///
/// - `{"t":"hop-open","h":<n>}`: a hop for the relay at the other end of the link, whose bytes are those of a
///   connection to its own hub. With `"to":"<relay name>"`, from a circle relay to an official one: carry it on to that
///   circle relay over its own link. Nothing else: never who the hop is for, their address, or a circle.
/// - `[43][h, 4][bytes]` (hop-data): the bytes, both ways.
/// - `[44][h, 4][n, 4]` (hop-ack): n bytes of that hop were passed on. Each side has [window] bytes of a hop on the
///   link unanswered at most, so a slow end slows the other and nothing piles up on the relay in the middle.
/// - `{"t":"hop-close","h":<n>}`: it ended, either way, or was refused.
///
/// A hop's number is its opener's: with the top bit set where the opener dialled the link, so the two ends never pick
/// the same one.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// One way of carrying a hop's bytes: over a link ([LinkPipe]), or a socket or WebSocket ([StreamPipe]).
abstract class HopPipe {
  /// Bytes that came from this side, the end of this side, and room again on this side for what is sent to it.
  void Function(List<int> bytes)? onBytes;
  void Function()? onEnd;
  void Function()? onRoom;

  /// Whether what is sent to it goes on without piling up.
  bool get hasRoom;

  void send(List<int> bytes);

  /// Ends this side; [onEnd] is not called for it.
  void end();

  /// Stops taking bytes from this side for now, and starts again.
  void pause();
  void resume();

  /// Starts taking bytes from this side: once its [onBytes] is set.
  void start() {}

  /// Whether it has ended, either way.
  bool get ended;
}

/// Carries [a] and [b] into each other until either ends.
void splice(HopPipe a, HopPipe b) {
  a
    ..onBytes = (x) {
      b.send(x);
      if (!b.hasRoom) a.pause();
    }
    ..onRoom = b.resume
    ..onEnd = b.end;
  b
    ..onBytes = (x) {
      a.send(x);
      if (!a.hasRoom) b.pause();
    }
    ..onRoom = a.resume
    ..onEnd = a.end;
  // One that ended before it was spliced (refused at once) ends the other.
  if (a.ended || b.ended) {
    a.end();
    b.end();
    return;
  }
  a.start();
  b.start();
}

/// The link a hop is carried on, as hops see it.
abstract class HopWire {
  void add(Object data);
  bool get isOpen;

  /// Whether this relay dialled it.
  bool get dialler;
}

/// Every hop carried on this relay's links.
class HopLinks {
  HopLinks({DateTime Function()? now, this.idle = const Duration(minutes: 5), this.mostEach = 64, this.mostAll = 2000}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// A hop nothing has crossed for this long is closed.
  final Duration idle;

  /// Hops open at once on one link, and on every link together.
  final int mostEach;
  final int mostAll;

  static const hopData = 43, hopAck = 44;

  /// What of one hop may be on a link unanswered, and the most bytes one frame carries.
  static const window = 256 << 10;
  static const chunk = 32 << 10;

  final Map<HopWire, Map<int, LinkPipe>> _open = {};
  int _seq = 0;

  /// How many hops are open on links now: all of them, and on [wire].
  int get running => _open.values.fold(0, (n, m) => n + m.length);
  int on(HopWire wire) => _open[wire]?.length ?? 0;

  /// How many hops have been carried in all.
  int carried = 0;

  /// Opens a hop on [wire] (asking the relay there to carry it on to [to], where given): null where [wire] has its
  /// share already, or every link together has.
  LinkPipe? open(HopWire wire, {String? to}) {
    if (!wire.isOpen || on(wire) >= mostEach || running >= mostAll) return null;
    _seq = (_seq + 1) & 0x7fffffff;
    final h = wire.dialler ? (_seq | 0x80000000) : _seq;
    final pipe = LinkPipe._(this, wire, h);
    (_open[wire] ??= {})[h] = pipe;
    carried++;
    wire.add(jsonEncode({'t': 'hop-open', 'h': h, 'to': ?to}));
    return pipe;
  }

  /// A `hop-open` heard on [wire]: the pipe for it, its number checked and counted, or null where it is refused (and
  /// the other side told so).
  LinkPipe? took(HopWire wire, Map m) {
    final h = m['h'];
    if (h is! int || h < 0 || h > 0xffffffff) return null;
    // The other side's numbers have the top bit where it dialled, which is where this relay did not.
    final theirs = wire.dialler ? (h & 0x80000000) == 0 : (h & 0x80000000) != 0;
    if (!theirs || (_open[wire]?.containsKey(h) ?? false)) return null;
    if (on(wire) >= mostEach || running >= mostAll) {
      refuse(wire, h);
      return null;
    }
    final pipe = LinkPipe._(this, wire, h);
    (_open[wire] ??= {})[h] = pipe;
    carried++;
    return pipe;
  }

  /// Says no to the hop numbered [h] on [wire].
  void refuse(HopWire wire, int h) {
    try {
      wire.add(jsonEncode({'t': 'hop-close', 'h': h}));
    } catch (_) {}
  }

  /// A frame of a hop's heard on [wire]: its bytes or an answer to them ([hopData], [hopAck]), or its end
  /// (`hop-close`). One for a hop that isn't open is passed over.
  void frame(HopWire wire, Object data) {
    if (data is List<int>) {
      if (data.length < 5) return;
      final h = (data[1] << 24) | (data[2] << 16) | (data[3] << 8) | data[4];
      final pipe = _open[wire]?[h];
      if (pipe == null) return;
      if (data[0] == hopData) {
        pipe._heard(Uint8List.sublistView(Uint8List.fromList(data), 5));
      } else if (data[0] == hopAck && data.length == 9) {
        pipe._acked((data[5] << 24) | (data[6] << 16) | (data[7] << 8) | data[8]);
      }
      return;
    }
    if (data is Map && data['t'] == 'hop-close' && data['h'] is int) _open[wire]?[data['h']]?._closed();
  }

  /// [wire] is gone: every hop on it ends.
  void gone(HopWire wire) {
    final pipes = _open.remove(wire);
    for (final p in pipes?.values.toList() ?? const <LinkPipe>[]) {
      p._closed();
    }
  }

  /// Closes the hops nothing has crossed for [idle].
  void tick() {
    final now = _now();
    for (final pipes in _open.values.toList()) {
      for (final p in pipes.values.toList()) {
        if (now.difference(p._last) >= idle) {
          p.end();
          p.onEnd?.call();
        }
      }
    }
  }

  void _drop(LinkPipe p) {
    final pipes = _open[p.wire];
    pipes?.remove(p.h);
    if (pipes != null && pipes.isEmpty) _open.remove(p.wire);
  }

  static List<int> _u(int n) => [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255];
}

/// A hop's bytes over a link.
class LinkPipe extends HopPipe {
  LinkPipe._(this._hops, this.wire, this.h) : _last = _hops._now();
  final HopLinks _hops;
  final HopWire wire;
  final int h;

  int _unanswered = 0;
  bool _paused = false, _ended = false;
  final List<Uint8List> _held = [];
  int _heldBytes = 0;
  DateTime _last;

  @override
  bool get ended => _ended;

  @override
  void start() {
    // What came before it was spliced goes now.
    if (_held.isNotEmpty && !_paused) {
      _paused = true;
      resume();
    }
  }

  @override
  bool get hasRoom => _unanswered < HopLinks.window;

  @override
  void send(List<int> bytes) {
    if (_ended || !wire.isOpen) return;
    _last = _hops._now();
    for (var i = 0; i < bytes.length; i += HopLinks.chunk) {
      final part = bytes.sublist(i, i + HopLinks.chunk < bytes.length ? i + HopLinks.chunk : bytes.length);
      try {
        wire.add(Uint8List.fromList([HopLinks.hopData, ...HopLinks._u(h), ...part]));
      } catch (_) {}
      _unanswered += part.length;
    }
  }

  @override
  void pause() => _paused = true;

  @override
  void resume() {
    if (!_paused || _ended) return;
    _paused = false;
    var n = 0;
    while (_held.isNotEmpty && !_paused) {
      final b = _held.removeAt(0);
      _heldBytes -= b.length;
      n += b.length;
      onBytes?.call(b);
    }
    if (n > 0) _ack(n);
  }

  @override
  void end() {
    if (_ended) return;
    _ended = true;
    _hops._drop(this);
    _hops.refuse(wire, h);
  }

  void _heard(Uint8List bytes) {
    if (_ended) return;
    _last = _hops._now();
    if (_paused || onBytes == null) {
      _held.add(bytes);
      _heldBytes += bytes.length;
      // More than the window unanswered: not a relay that keeps to it.
      if (_heldBytes > HopLinks.window + HopLinks.chunk) {
        end();
        onEnd?.call();
      }
      return;
    }
    onBytes!(bytes);
    _ack(bytes.length);
  }

  void _ack(int n) {
    try {
      wire.add(Uint8List.fromList([HopLinks.hopAck, ...HopLinks._u(h), ...HopLinks._u(n)]));
    } catch (_) {}
  }

  void _acked(int n) {
    final full = !hasRoom;
    _unanswered = (_unanswered - n).clamp(0, 1 << 40);
    _last = _hops._now();
    if (full && hasRoom) onRoom?.call();
  }

  void _closed() {
    if (_ended) return;
    _ended = true;
    _hops._drop(this);
    onEnd?.call();
  }
}

/// A hop's bytes over a socket or a WebSocket: [incoming]'s bytes are heard, what is sent goes to [sink], and [close]
/// ends it. Text on a WebSocket has no place on a hop and ends it.
class StreamPipe extends HopPipe {
  StreamPipe(this.incoming, StreamSink<dynamic> sink, this.close) {
    _sending = sink.addStream(_out.stream.map<List<int>>((b) {
      final full = !hasRoom;
      _queued -= b.length;
      if (full && hasRoom) onRoom?.call();
      return b;
    })).then<void>((_) {}, onError: (_) {}).whenComplete(_finish);
  }

  final Stream<Object?> incoming;
  final Future<void> Function() close;
  final _out = StreamController<List<int>>();
  late final Future<void> _sending;
  StreamSubscription<Object?>? _sub;
  int _queued = 0;
  bool _ended = false;

  @override
  bool get ended => _ended;

  /// What may wait to be written before it says it has no room.
  static const most = 256 << 10;

  @override
  bool get hasRoom => _queued < most;

  @override
  void start() {
    _sub ??= incoming.listen(
      (m) {
        if (m is! List<int>) {
          end();
          onEnd?.call();
          return;
        }
        onBytes?.call(m);
      },
      onDone: () {
        if (_ended) return;
        end();
        onEnd?.call();
      },
      onError: (_) {
        if (_ended) return;
        end();
        onEnd?.call();
      },
      cancelOnError: true,
    );
  }

  @override
  void send(List<int> bytes) {
    if (_ended || _out.isClosed) return;
    _queued += bytes.length;
    _out.add(bytes);
  }

  @override
  void pause() => _sub?.pause();

  @override
  void resume() {
    final s = _sub;
    if (s != null && s.isPaused) s.resume();
  }

  @override
  void end() {
    if (_ended) return;
    _ended = true;
    unawaited(_out.close());
    // What was sent goes first, then it is closed; a sink that never takes it is closed in five seconds.
    unawaited(_sending.timeout(const Duration(seconds: 5), onTimeout: () {}).whenComplete(_finish));
  }

  bool _closed = false;
  void _finish() {
    if (_closed) return;
    if (!_ended) {
      // The sink went first.
      _ended = true;
      unawaited(_out.close());
      onEnd?.call();
    }
    _closed = true;
    unawaited(_sub?.cancel());
    unawaited(close().catchError((_) {}));
  }
}
