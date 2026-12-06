import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/auto_relay.dart';
import 'package:ghost_messaging/net/official_relays.dart';

/// The fastest of Uplink's relays, chosen by itself (lib/net/auto_relay.dart).
void main() {
  OfficialRelay at(String code) => officialRelays.firstWhere((r) => r.code == code);
  final now = DateTime(2026, 12, 6);

  /// Every relay answering at [ms] (others 300 ms), linked to the box unless named in [cut], down where in [down].
  RelayStatus? Function(OfficialRelay) world(Map<String, int> ms, {Set<String> cut = const {}, Set<String> down = const {}}) =>
      (r) => down.contains(r.code)
          ? RelayStatus(up: false, at: now)
          : RelayStatus(up: true, ms: ms[r.code] ?? 300, links: {if (!cut.contains(r.code)) 'sea': (up: true, ms: 50)}, at: now);

  test('a clearly nearer relay is moved to; one within the margin is not', () {
    expect(fasterRelay(at('sea').hub, world({'sea': 160, 'fra': 20}))?.code, 'fra');
    expect(fasterRelay(at('sea').hub, world({'sea': 40, 'fra': 30})), isNull, reason: '10 ms nearer is under 25');
    expect(fasterRelay(at('sea').hub, world({'sea': 200, 'fra': 160})), isNull, reason: '40 ms nearer is under a quarter of 200');
    expect(fasterRelay(at('sea').hub, world({'sea': 200, 'fra': 140}))?.code, 'fra');
    expect(fasterRelay(at('fra').hub, world({'fra': 20, 'sea': 160})), isNull, reason: 'already the nearest');
  });

  test('the box is a relay like the others to move to', () {
    expect(fasterRelay(at('nrt').hub, world({'nrt': 180, 'sea': 30})), at('sea'));
    expect(at('sea').home, isTrue, reason: 'moved to by the empty address');
  });

  test('a relay whose link to the box is down is passed over: its circles would hear no one', () {
    expect(fasterRelay(at('sea').hub, world({'sea': 160, 'fra': 20, 'ams': 60}, cut: {'fra'}))?.code, 'ams');
    expect(fasterRelay(at('sea').hub, world({'sea': 160, 'fra': 20}, cut: {'fra'})), isNull);
  });

  test('where the relay in use does not answer, the nearest that does is moved to', () {
    expect(fasterRelay(at('fra').hub, world({'ams': 100, 'lhr': 90}, down: {'fra'}))?.code, 'lhr');
    expect(fasterRelay(at('fra').hub, (r) => null), isNull, reason: 'nothing asked yet');
  });

  test('a relay of someone\'s own is never left', () {
    expect(fasterRelay('wss://relay.example.com/hub', world({'fra': 5})), isNull);
  });

  test('on unless someone chose a relay', () {
    final app = AppState();
    expect(AutoRelay.onIn(app), isTrue);
    app.set(AutoRelay.choice, 'off');
    expect(AutoRelay.onIn(app), isFalse);
    expect(margin(40), 25);
    expect(margin(400), 100);
  });
}
