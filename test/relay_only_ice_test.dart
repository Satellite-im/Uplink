import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/voice/rtc.dart';

/// A connection through the relay alone asks no STUN server (Matt, 2026-12-04, on what the privacy page says about
/// calls: Google's STUN servers see every caller's address). lib/voice/rtc.dart RtcMedia.relayedOnlyBy, used by
/// RtcMedia.make for every connection a call, a shared screen's sound or the music makes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const turn = {'urls': ['turn:gogho.st:3478?transport=udp', 'turns:gogho.st:5349'], 'username': 'u', 'credential': 'c'};

  test('through the relay alone: only the relay\'s TURN addresses, Google\'s STUN servers gone', () {
    final made = RtcMedia.relayedOnlyBy({
      'iceServers': [...RtcMedia.defaultIce, turn, {'urls': 'stun:gogho.st:3478'}],
      'sdpSemantics': 'unified-plan',
      'iceTransportPolicy': 'relay',
    });
    expect(made['iceServers'], [turn]);
    expect(made['iceTransportPolicy'], 'relay');
    expect(made['sdpSemantics'], 'unified-plan');
  });

  test('a TURN entry with a STUN address in it keeps only its TURN ones', () {
    final made = RtcMedia.relayedOnlyBy({
      'iceServers': [
        {'urls': ['stun:gogho.st:3478', 'turn:gogho.st:3478'], 'username': 'u', 'credential': 'c'},
      ],
      'iceTransportPolicy': 'relay',
    });
    expect(made['iceServers'], [
      {'urls': ['turn:gogho.st:3478'], 'username': 'u', 'credential': 'c'},
    ]);
  });

  test('a connection that may go every way is left as it is, STUN servers and all', () {
    final config = {'iceServers': [...RtcMedia.defaultIce, turn], 'sdpSemantics': 'unified-plan'};
    expect(RtcMedia.relayedOnlyBy(config), same(config));
  });

  test('RtcMedia.make hands the platform the relay alone where that is asked', () async {
    final asked = <Map<String, dynamic>>[];
    RtcMedia.connect = (config) async {
      asked.add(config);
      throw StateError('no platform here');
    };
    addTearDown(() => RtcMedia.connect = null);
    await expectLater(RtcMedia.make({'iceServers': [...RtcMedia.defaultIce, turn], 'iceTransportPolicy': 'relay'}), throwsStateError);
    expect(asked.single['iceServers'], [turn]);
  });
}
