import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/voice/rtc.dart';

/// A connection through the relay alone asks no STUN server (Matt, 2026-12-04, on what the privacy page says about
/// calls: Google's STUN servers see every caller's address). lib/voice/rtc.dart RtcMedia.relayedOnlyBy, used by
/// RtcMedia.make for every connection a call, a shared screen's sound or the music makes. And one that may go direct
/// asks the relay's own STUN server, never Google's (RtcMedia.stunBeside; Matt, later that day: "Close the three
/// leaks").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const turn = {'urls': ['turn:gogho.st:3478?transport=udp', 'turns:gogho.st:5349'], 'username': 'u', 'credential': 'c'};

  test('through the relay alone: only the relay\'s TURN addresses, no STUN server', () {
    final made = RtcMedia.relayedOnlyBy({
      'iceServers': [{'urls': ['stun:stun.l.google.com:19302']}, ...RtcMedia.stunBeside(turn), turn, {'urls': 'stun:gogho.st:3478'}],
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

  test('no public STUN server of anyone else\'s is ever asked: Google\'s are gone (Matt, 2026-12-04: "Close the three leaks")', () {
    expect(RtcMedia.defaultIce, isEmpty);
  });

  test('the relay\'s own STUN server is the one beside its TURN server, each host and port once', () {
    const both = {
      'urls': ['turn:gogho.st:3478?transport=udp', 'turn:gogho.st:3478?transport=tcp', 'turns:gogho.st:5349?transport=tcp'],
      'username': 'u',
      'credential': 'c',
    };
    expect(RtcMedia.stunBeside(both), [
      {'urls': ['stun:gogho.st:3478']},
    ]);
    expect(RtcMedia.stunBeside({'urls': 'turn:[2001:db8::1]:3478'}), [
      {'urls': ['stun:[2001:db8::1]:3478']},
    ]);
  });

  test('no relay for calls, or one reached by TLS alone: no STUN server at all', () {
    expect(RtcMedia.stunBeside(null), isEmpty);
    expect(RtcMedia.stunBeside({'urls': ['turns:gogho.st:5349']}), isEmpty);
    expect(RtcMedia.stunBeside({'urls': <String>[]}), isEmpty);
  });
}
