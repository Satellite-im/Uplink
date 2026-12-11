import 'dart:typed_data';

/// The little of Meshtastic's client protocol the LoRa route speaks (docs/LORA.md): the frames a Meshtastic board's
/// serial and TCP API carry, and the few protobuf messages in them that matter here, written by hand so the app takes
/// on no protobuf package. Field numbers are meshtastic/protobufs' mesh.proto (checked against the Python client's
/// generated code, firmware 2.7).
///
/// A frame on the stream: `0x94 0xC3`, the length as two bytes high first (at most 512), then a ToRadio (app to board)
/// or a FromRadio (board to app). Anything between frames is the board's own log text, and is passed over.
class MeshWire {
  static const start1 = 0x94, start2 = 0xC3;
  static const maxFrame = 512;

  /// The longest payload one mesh packet carries (Constants.DATA_PAYLOAD_LEN).
  static const maxPayload = 233;

  /// Ports: what a mesh packet's payload is for. Uplink's packets go on PRIVATE_APP, which a Meshtastic app shows as
  /// nothing; ROUTING_APP carries the mesh's own answers (an ack, or why it failed).
  static const portRouting = 5;
  static const portPrivate = 256;

  /// Meshtastic's "everyone" address.
  static const broadcast = 0xFFFFFFFF;

  /// What wakes a board's serial API before the first frame: its second marker byte, 32 times. Passed over as log text
  /// where nothing sleeps (TCP).
  static final wake = Uint8List.fromList(List.filled(32, start2));

  /// [message] as one frame.
  static Uint8List frame(List<int> message) {
    if (message.length > maxFrame) throw ArgumentError('frame too long: ${message.length}');
    return Uint8List.fromList([start1, start2, message.length >> 8, message.length & 0xFF, ...message]);
  }

  /// ToRadio{want_config_id}: asks the board to say who it is and how it is set (FromRadio.my_info ... config_complete_id).
  static Uint8List wantConfig(int nonce) => (_Out()..varint(3, nonce)).bytes;

  /// ToRadio{heartbeat{}}: keeps a TCP link from being dropped as idle.
  static Uint8List heartbeat() => (_Out()..message(7, const [])).bytes;

  /// ToRadio{packet: MeshPacket{to, channel, decoded: Data{portnum, payload}, id, want_ack, hop_limit}}.
  static Uint8List sendPacket({required int to, required int id, required List<int> payload, int port = portPrivate, int channel = 0, bool wantAck = true, int? hopLimit}) {
    final data = _Out()
      ..varint(1, port)
      ..bytesField(2, payload);
    final packet = _Out()
      ..fixed32(2, to)
      ..varint(3, channel)
      ..message(4, data.bytes)
      ..fixed32(6, id);
    if (hopLimit != null) packet.varint(9, hopLimit);
    if (wantAck) packet.varint(10, 1);
    return (_Out()..message(1, packet.bytes)).bytes;
  }

  /// A FromRadio, as far as this route reads one; null where it can't be read.
  static FromRadio? parseFromRadio(List<int> bytes) {
    try {
      final f = FromRadio();
      for (final field in _fields(bytes)) {
        switch (field.number) {
          case 2:
            f.packet = _meshPacket(field.bytes!);
          case 3:
            for (final m in _fields(field.bytes!)) {
              if (m.number == 1) f.myNodeNum = m.value;
            }
          case 7:
            f.configCompleteId = field.value;
          case 8:
            f.rebooted = field.value != 0;
          case 11:
            final q = QueueStatus();
            for (final m in _fields(field.bytes!)) {
              switch (m.number) {
                case 1:
                  q.res = m.value.toSigned(32);
                case 2:
                  q.free = m.value;
                case 4:
                  q.meshPacketId = m.value;
              }
            }
            f.queueStatus = q;
        }
      }
      return f;
    } on FormatException {
      return null;
    }
  }

  static MeshPacket _meshPacket(List<int> bytes) {
    final p = MeshPacket();
    for (final f in _fields(bytes)) {
      switch (f.number) {
        case 1:
          p.from = f.value;
        case 2:
          p.to = f.value;
        case 3:
          p.channel = f.value;
        case 4:
          for (final d in _fields(f.bytes!)) {
            switch (d.number) {
              case 1:
                p.port = d.value;
              case 2:
                p.payload = Uint8List.fromList(d.bytes!);
              case 6:
                p.requestId = d.value;
            }
          }
        case 5:
          p.encrypted = true;
        case 6:
          p.id = f.value;
      }
    }
    return p;
  }

  /// Reads ToRadio{packet} back: what a test's stand-in mesh does with what the route sent.
  static MeshPacket? parseToRadioPacket(List<int> bytes) {
    try {
      for (final f in _fields(bytes)) {
        if (f.number == 1) {
          final p = _meshPacket(f.bytes!);
          for (final m in _fields(f.bytes!)) {
            if (m.number == 10) p.wantAck = m.value != 0;
          }
          return p;
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  /// What a ROUTING_APP payload says became of a packet: Routing.error_reason (field 3), 0 (none) for delivered; -1
  /// where it can't be read.
  static int routingError(List<int> payload) {
    try {
      for (final f in _fields(payload)) {
        if (f.number == 3) return f.value;
      }
      return 0;
    } on FormatException {
      return -1;
    }
  }

  /// A FromRadio{packet} as a board would write it: for tests.
  static Uint8List fromRadioPacket({required int from, required int to, required List<int> payload, int port = portPrivate, int channel = 0, int id = 1, int? requestId}) {
    final data = _Out()
      ..varint(1, port)
      ..bytesField(2, payload);
    if (requestId != null) data.fixed32(6, requestId);
    final packet = _Out()
      ..fixed32(1, from)
      ..fixed32(2, to)
      ..varint(3, channel)
      ..message(4, data.bytes)
      ..fixed32(6, id);
    return (_Out()..message(2, packet.bytes)).bytes;
  }

  /// A FromRadio{my_info{my_node_num}} and a FromRadio{config_complete_id}, as a board answers want_config: for tests.
  static Uint8List fromRadioMyInfo(int nodeNum) => (_Out()..message(3, (_Out()..varint(1, nodeNum)).bytes)).bytes;
  static Uint8List fromRadioConfigComplete(int nonce) => (_Out()..varint(7, nonce)).bytes;

  /// The fields of a protobuf message, in order: wire types 0 (varint), 1 (64 bits), 2 (bytes), 5 (32 bits).
  static Iterable<_Field> _fields(List<int> b) sync* {
    var i = 0;
    int varint() {
      var v = 0, shift = 0;
      while (true) {
        if (i >= b.length || shift > 63) throw const FormatException('varint cut short');
        final x = b[i++];
        v |= (x & 0x7F) << shift;
        if (x & 0x80 == 0) return v;
        shift += 7;
      }
    }

    while (i < b.length) {
      final key = varint();
      final number = key >> 3;
      switch (key & 7) {
        case 0:
          yield _Field(number, varint());
        case 1:
          if (i + 8 > b.length) throw const FormatException('fixed64 cut short');
          yield _Field(number, ByteData.sublistView(Uint8List.fromList(b.sublist(i, i + 8))).getUint64(0, Endian.little));
          i += 8;
        case 2:
          final n = varint();
          if (n < 0 || i + n > b.length) throw const FormatException('bytes cut short');
          yield _Field(number, n, b.sublist(i, i + n));
          i += n;
        case 5:
          if (i + 4 > b.length) throw const FormatException('fixed32 cut short');
          yield _Field(number, b[i] | b[i + 1] << 8 | b[i + 2] << 16 | b[i + 3] << 24);
          i += 4;
        default:
          throw const FormatException('unknown wire type');
      }
    }
  }
}

/// Splits a byte stream from a board into its frames, passing over the log text between them.
class MeshFramer {
  final List<int> _buf = [];

  /// The whole frames [chunk] finishes, in order.
  List<Uint8List> add(List<int> chunk) {
    _buf.addAll(chunk);
    final out = <Uint8List>[];
    while (true) {
      final s = _start();
      if (s < 0) {
        // Keep a lone first marker byte at the end: the second may come in the next chunk.
        final keep = _buf.isNotEmpty && _buf.last == MeshWire.start1 ? 1 : 0;
        _buf.removeRange(0, _buf.length - keep);
        return out;
      }
      if (s > 0) _buf.removeRange(0, s);
      if (_buf.length < 4) return out;
      final n = _buf[2] << 8 | _buf[3];
      if (n > MeshWire.maxFrame) {
        // Not a frame after all: two bytes of log that looked like one.
        _buf.removeRange(0, 2);
        continue;
      }
      if (_buf.length < 4 + n) return out;
      out.add(Uint8List.fromList(_buf.sublist(4, 4 + n)));
      _buf.removeRange(0, 4 + n);
    }
  }

  int _start() {
    for (var i = 0; i + 1 < _buf.length; i++) {
      if (_buf[i] == MeshWire.start1 && _buf[i + 1] == MeshWire.start2) return i;
    }
    return -1;
  }
}

class FromRadio {
  MeshPacket? packet;
  int? myNodeNum;
  int? configCompleteId;
  bool rebooted = false;
  QueueStatus? queueStatus;
}

class MeshPacket {
  int from = 0, to = 0, channel = 0, id = 0, port = 0;
  int? requestId;
  Uint8List payload = Uint8List(0);

  /// It came still sealed with a channel key the board doesn't hold: not for this board.
  bool encrypted = false;
  bool wantAck = false;
}

class QueueStatus {
  int res = 0, free = 0, meshPacketId = 0;
}

class _Field {
  const _Field(this.number, this.value, [this.bytes]);
  final int number;
  final int value;
  final List<int>? bytes;
}

class _Out {
  final _b = BytesBuilder(copy: false);
  Uint8List get bytes => _b.toBytes();
  void _raw(int v) {
    var x = v;
    while (x >= 0x80) {
      _b.addByte((x & 0x7F) | 0x80);
      x >>= 7;
    }
    _b.addByte(x);
  }

  void varint(int field, int v) {
    _raw(field << 3);
    _raw(v);
  }

  void fixed32(int field, int v) {
    _raw(field << 3 | 5);
    _b.add([v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF, v >> 24 & 0xFF]);
  }

  void bytesField(int field, List<int> v) {
    _raw(field << 3 | 2);
    _raw(v.length);
    _b.add(v);
  }

  void message(int field, List<int> v) => bytesField(field, v);
}
