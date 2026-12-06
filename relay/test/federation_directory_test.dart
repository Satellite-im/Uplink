import 'dart:convert';

import 'package:ghost_relay/federation.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// One username directory for Uplink's official relays (GHOST_DIR_VIA, GHOST_DIR_FOR; docs/USERNAME_DIRECTORY.md in the
/// app; Matt, 2026-12-06: "All official relays should work together in a mesh so usernames are not suffixed"): the box
/// holds every username, the other relays pass `claim`, `release`, `name` and `whois` on to it over the link they keep.
void main() {
  late FakeNet net;
  late TestRelay box, sat;
  const boxUrl = 'wss://box.test/hub', satUrl = 'wss://sat.test/hub';

  Future<void> make() async {
    net = FakeNet();
    box = TestRelay(net, 'box.test', seed: 1, keep: [boxUrl, satUrl], dirFor: [satUrl]);
    sat = TestRelay(net, 'sat.test', seed: 2, keep: [boxUrl, satUrl], dirVia: boxUrl);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect(sat.fed.linkedWith(box.id), isTrue);
  }

  /// Says [what] as [who] and waits for its answer, across the link where it goes there.
  Future<Map> ask(Install who, Map<String, Object?> what) async {
    final before = who.said.length;
    who.say(what);
    for (var i = 0; i < 6 && who.said.length == before; i++) {
      await net.settle();
    }
    expect(who.said.length, greaterThan(before), reason: 'no answer to $what');
    return who.said.last;
  }

  test('read from the environment: hosts or hubs\' addresses; anything else said as a problem', () {
    final c = FedConfig.fromEnvironment({'GHOST_FED': 'list', 'GHOST_DIR_VIA': 'box.test', 'GHOST_DIR_FOR': 'a.test, wss://b.test/hub,a.test,https://x'});
    expect(c.dirVia, boxUrl);
    expect(c.dirFor, ['wss://a.test/hub', 'wss://b.test/hub']);
    expect(c.problems.where((p) => p.startsWith('GHOST_DIR_FOR')), hasLength(1));
    final none = FedConfig.fromEnvironment({});
    expect([none.dirVia, none.dirFor], ['', isEmpty]);
  });

  test('a username claimed on a relay that passes them on is held on the box, one name for both', () async {
    await make();
    final maya = Install(), kevin = Install(), sam = Install();
    await maya.signIn(sat);
    await maya.giveHome(sat);
    await kevin.signIn(box);
    await sam.signIn(sat);

    expect(await ask(maya, {'dir': 'claim', 'name': 'Maya'}), containsPair('ok', true));
    expect(box.handles.holder('maya')?.id, maya.id, reason: 'held on the box');
    expect(sat.handles.holder('maya'), isNull, reason: 'and not on the relay it was said to');

    // Found from either relay by the plain name, with what it takes to write to her.
    final fromBox = await ask(kevin, {'dir': 'whois', 'name': 'maya'});
    expect([fromBox['id'], fromBox['key']], [maya.id, base64Encode(maya.key)]);
    final fromSat = await ask(sam, {'dir': 'whois', 'name': 'maya'});
    expect([fromSat['id'], fromSat['key']], [maya.id, base64Encode(maya.key)]);
    expect(fromSat['home'], isA<Map>(), reason: 'with her record, so a packet to her can be routed');

    // Nobody else can hold it, on either relay; and a name held on the box can't be taken from the other.
    expect(await ask(kevin, {'dir': 'claim', 'name': 'maya'}), containsPair('err', 'taken'));
    await kevin.claim('kevin');
    expect(await ask(sam, {'dir': 'claim', 'name': 'kevin'}), containsPair('err', 'taken'));

    // Which name she holds, asked where she is.
    final name = await ask(maya, {'dir': 'name'});
    expect([name['n'], name['k']], ['maya', isA<String>()]);

    // Given up from the other relay: free on the box.
    expect(await ask(maya, {'dir': 'release'}), {'dir': 'released'});
    expect(box.handles.holder('maya'), isNull);
    expect(await ask(sam, {'dir': 'claim', 'name': 'maya'}), containsPair('ok', true));
  });

  test('while the box can\'t be reached: who holds a name lately asked is still said; nothing is claimed', () async {
    await make();
    final maya = Install(), sam = Install();
    await maya.signIn(sat);
    await maya.giveHome(sat);
    await sam.signIn(sat);
    await ask(maya, {'dir': 'claim', 'name': 'maya'});
    expect((await ask(sam, {'dir': 'whois', 'name': 'maya'}))['id'], maya.id);

    net.down.add(box.url);
    net.cut(box.url);
    await net.settle();
    sam.say({'dir': 'whois', 'name': 'maya'});
    await net.settle();
    await net.pass(Federation.whoisWithin);
    await net.settle();
    expect(sam.said.last['id'], maya.id, reason: 'remembered for an hour');
    sam.say({'dir': 'claim', 'name': 'sam'});
    await net.settle();
    await net.pass(Federation.whoisWithin);
    await net.settle();
    expect(sam.said.last, {'dir': 'err', 'about': 'claim', 'err': "Uplink's usernames can't be reached just now. Try again in a moment."});
    expect(sat.handles.holder('sam'), isNull, reason: 'never taken on the relay itself');
    sam.say({'dir': 'whois', 'name': 'nobody'});
    await net.settle();
    await net.pass(Federation.whoisWithin);
    await net.settle();
    expect(sam.said.last, {'dir': 'whois', 'name': 'nobody', 'none': true, 'why': 'down'});
  });

  test('the box takes usernames only from the relays it holds them for, and only for their own people', () async {
    net = FakeNet();
    const otherUrl = 'wss://other.test/hub';
    box = TestRelay(net, 'box.test', seed: 1, keep: [boxUrl, satUrl, otherUrl], dirFor: [satUrl]);
    sat = TestRelay(net, 'sat.test', seed: 2, keep: [boxUrl, satUrl], dirVia: boxUrl);
    final other = TestRelay(net, 'other.test', seed: 3, keep: [boxUrl, otherUrl], dirVia: boxUrl);
    await net.pass(const Duration(seconds: 1));
    await net.settle();

    // A relay the box doesn't hold usernames for.
    final eve = Install();
    await eve.signIn(other);
    expect(await ask(eve, {'dir': 'claim', 'name': 'eve'}), containsPair('err', 'This relay keeps no usernames for yours.'));
    expect(box.handles.holder('eve'), isNull);

    // Someone whose own record says they live elsewhere: the relay doesn't speak for them.
    final mallory = Install();
    await mallory.signIn(sat);
    sat.fed.said(mallory.id, {
      'dir': 'home',
      'rec': mallory.record([otherUrl]),
    }, (_) {});
    expect((await ask(mallory, {'dir': 'claim', 'name': 'mallory'}))['err'], startsWith('Your relay does not speak for you'));
    expect(box.handles.holder('mallory'), isNull);
  });

  test('a relay with neither setting keeps its own usernames, as before', () async {
    net = FakeNet();
    final a = TestRelay(net, 'a.test', seed: 1);
    final maya = Install();
    await maya.signIn(a);
    await maya.claim('maya');
    expect(a.handles.holder('maya')?.id, maya.id);
  });
}
