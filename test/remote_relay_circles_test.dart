// The first circle chosen for a relay on another device (Matt, 2026-12-06: "when i try to offer the server to alpha
// testers nothing happens"): kept, where adding it to the empty choice used to throw.

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/remote_relay.dart';

void main() {
  test('circles chosen for a relay on another device are kept, the first one too, and let go', () {
    final kept = <String, String>{};
    final relay = RemoteRelay(const PairedRelay(relay: '969fa76a9b0401793a7cae03452d3408', label: 'Relay 969fa7'), link: null, read: (k) => kept[k] ?? '', write: (k, v) => kept[k] = v);
    addTearDown(relay.dispose);
    final a = 'a' * 64, b = 'b' * 64;
    expect(relay.circlesChosen, isEmpty);
    relay.chooseCircle(a, true, name: 'Alpha Testers');
    expect(relay.circlesChosen, {a});
    relay.chooseCircle(b, true, name: 'Deep Space Shipping, co.');
    expect(relay.circlesChosen, {a, b});
    relay.chooseCircle(a, false, name: 'Alpha Testers');
    expect(relay.circlesChosen, {b});
  });
}
