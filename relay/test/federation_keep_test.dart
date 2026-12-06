import 'package:ghost_relay/federation.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Relays kept linked all the time (`GHOST_FED_KEEP`; Matt, 2026-12-05: "all relays should talk to each other"), as
/// Uplink's official relays are: each dialled as the relay starts and again whenever its link is down, never let go
/// for being idle, pinged, and said at /mesh (Federation.mesh) for the app's network web.
void main() {
  test('read from the environment: hosts or hubs\' addresses, each once; anything else said as a problem', () {
    final c = FedConfig.fromEnvironment({'GHOST_FED': 'list', 'GHOST_FED_KEEP': 'a.test, wss://b.test/hub,a.test,https://x'});
    expect(c.keep, ['wss://a.test/hub', 'wss://b.test/hub']);
    expect(c.problems.where((p) => p.startsWith('GHOST_FED_KEEP')), hasLength(1));
    expect(FedConfig.fromEnvironment({}).keep, isEmpty);
  });

  test('three relays keeping each other: linked from the start, kept past idle, pinged, and said at /mesh', () async {
    final net = FakeNet();
    final urls = ['wss://a.test/hub', 'wss://b.test/hub', 'wss://c.test/hub'];
    final a = TestRelay(net, 'a.test', seed: 1, keep: urls);
    final b = TestRelay(net, 'b.test', seed: 2, keep: urls);
    final c = TestRelay(net, 'c.test', seed: 3, keep: urls);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    for (final (x, others) in [(a, [b, c]), (b, [a, c]), (c, [a, b])]) {
      for (final o in others) {
        expect(x.fed.linkedWith(o.id), isTrue, reason: '${x.host} with ${o.host}');
      }
    }
    // An hour with nothing crossing: still linked (an ordinary link goes after ten minutes idle).
    await net.pass(const Duration(hours: 1));
    await net.settle();
    expect([a.fed.linkedWith(b.id), a.fed.linkedWith(c.id), b.fed.linkedWith(c.id)], [true, true, true]);
    final mesh = a.fed.mesh!;
    expect([mesh['id'], mesh['url']], [a.id, a.url]);
    final links = (mesh['links'] as List).cast<Map>();
    expect(links.map((l) => l['url']), ['wss://b.test/hub', 'wss://c.test/hub'], reason: 'its own address passed over');
    expect(links.map((l) => [l['id'], l['up']]), [[b.id, true], [c.id, true]]);
    expect(links.every((l) => l['ms'] is int), isTrue, reason: 'pinged, and the pong timed');
  });

  test('a kept relay that goes away is said down, and linked again once it is back', () async {
    final net = FakeNet();
    final urls = ['wss://a.test/hub', 'wss://b.test/hub'];
    final a = TestRelay(net, 'a.test', seed: 1, keep: urls);
    final b = TestRelay(net, 'b.test', seed: 2, keep: urls);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect(a.fed.linkedWith(b.id), isTrue);
    net.down.add(b.url);
    net.cut(b.url);
    await net.settle();
    await net.pass(const Duration(seconds: 1));
    final down = (a.fed.mesh!['links'] as List).single as Map;
    expect(down['up'], isFalse);
    net.down.remove(b.url);
    await net.pass(const Duration(minutes: 11));
    await net.settle();
    expect(a.fed.linkedWith(b.id), isTrue);
  });

}
