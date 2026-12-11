import 'dart:math' as math;
import 'dart:typed_data';

/// Cuts what the microphone says into phrases: from a little before speech starts to a pause after it (or
/// [longest] at most), 16-bit little-endian mono at [rate]. A blip shorter than [shortest] of speech is not a phrase.
class PhraseCutter {
  /// Samples a second, as the microphone engine gives them (VoiceFx.take, voice_fx.dart).
  static const rate = 16000;

  /// 20 ms: what loudness is judged over.
  static const _step = rate ~/ 50;

  /// Speech is louder than this (RMS, of 32768).
  static const speaking = 450.0;

  /// How much from before speech starts is kept with a phrase, the quiet that ends one, the least speech that makes
  /// one, and the longest one runs before it is cut anyway.
  static const before = Duration(milliseconds: 250);
  static const pause = Duration(milliseconds: 550);
  static const shortest = Duration(milliseconds: 250);
  static const longest = Duration(seconds: 4);

  static int _samples(Duration d) => rate * d.inMilliseconds ~/ 1000;

  // The samples just heard while nobody speaks ([before] of them), the phrase being made, and the 20 ms being
  // gathered; whether a phrase is being made, and how much of it so far was quiet since speech and how much speech.
  final List<int> _pre = [];
  final List<int> _phrase = [];
  final List<int> _part = [];
  bool _in = false;
  int _quiet = 0, _spoken = 0;

  /// Lets go of everything heard so far: a phrase half made is never finished.
  void reset() {
    _pre.clear();
    _phrase.clear();
    _part.clear();
    _in = false;
    _quiet = 0;
    _spoken = 0;
  }

  /// The phrases [pcm] completes.
  List<Uint8List> add(Uint8List pcm) {
    final out = <Uint8List>[];
    final data = ByteData.sublistView(pcm);
    for (var i = 0; i + 1 < pcm.length; i += 2) {
      _part.add(data.getInt16(i, Endian.little));
      if (_part.length < _step) continue;
      var sum = 0.0;
      for (final s in _part) {
        sum += s * s;
      }
      final loud = math.sqrt(sum / _part.length) > speaking;
      if (!_in) {
        _pre.addAll(_part);
        final keep = _samples(before);
        if (_pre.length > keep) _pre.removeRange(0, _pre.length - keep);
        if (loud) {
          _in = true;
          _phrase.addAll(_pre);
          _pre.clear();
          _spoken = _part.length;
          _quiet = 0;
        }
      } else {
        _phrase.addAll(_part);
        if (loud) {
          _spoken += _part.length;
          _quiet = 0;
        } else {
          _quiet += _part.length;
        }
        if (_quiet >= _samples(pause) || _phrase.length >= _samples(longest)) {
          if (_spoken >= _samples(shortest)) out.add(_bytes(_phrase));
          _phrase.clear();
          _in = false;
          _quiet = 0;
          _spoken = 0;
        }
      }
      _part.clear();
    }
    return out;
  }

  static Uint8List _bytes(List<int> samples) {
    final b = ByteData(samples.length * 2);
    for (var i = 0; i < samples.length; i++) {
      b.setInt16(i * 2, samples[i], Endian.little);
    }
    return b.buffer.asUint8List();
  }
}
