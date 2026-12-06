import 'package:test/test.dart';

import 'fed_support.dart';

/// Uplink's relays as one network for everything an install keeps (Matt, 2026-12-06: "after this release goes through
/// work to get it to 100% then make the deploy across all relays"): on a relay whose rooms are on the box
/// (GHOST_ROOM_HOME) every `dir` message goes there with them, so usernames, souls, badges, linked accounts and what an
/// install keeps are the box's, whichever of the relays someone is on, and what happens for them there while they are
/// connected reaches them where they are.
void main() {
  const homeUrl = 'wss://home.test/hub', nearUrl = 'wss://near.test/hub';

  Future<(FakeNet, TestRelay, TestRelay)> twoRelays() async {
    final net = FakeNet();
    final home = TestRelay(net, 'home.test', seed: 1, keep: [homeUrl, nearUrl], dirFor: [nearUrl]);
    final near = TestRelay(net, 'near.test', seed: 2, keep: [homeUrl, nearUrl], roomHome: homeUrl, dirVia: homeUrl);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect(near.fed.roomsAway, isTrue);
    return (net, home, near);
  }

  Future<Map> ask(FakeNet net, Install who, Map<String, Object?> what) async {
    final before = who.said.length;
    who.say(what);
    for (var i = 0; i < 6 && who.said.length == before; i++) {
      await net.settle();
    }
    expect(who.said.length, greaterThan(before), reason: 'no answer to $what');
    return who.said.last;
  }

  test('a username, what an install keeps and its souls are the box\'s, from the near relay as from the box', () async {
    final (net, home, near) = await twoRelays();
    final maya = Install(), kevin = Install();
    await maya.signIn(near);
    await kevin.signIn(home);

    expect(await ask(net, maya, {'dir': 'claim', 'name': 'maya'}), containsPair('ok', true));
    expect(home.handles.holder('maya')?.id, maya.id);
    expect(near.handles.holder('maya'), isNull);
    expect((await ask(net, kevin, {'dir': 'whois', 'name': 'maya'}))['id'], maya.id);

    // Souls given on the box reach her on the near relay while she is connected there.
    home.handles.giveBounty(maya.id, 50, 'a bug found');
    await net.settle();
    expect(maya.said.any((m) => m['dir'] == 'souls' && m['n'] == home.handles.soulsOf(maya.id)), isTrue, reason: 'told over the link');

    // What she keeps, kept on the box: the same blob from her device on the box.
    expect(await ask(net, maya, {'dir': 'keep', 'blob': 'sealed-1'}), {'dir': 'keep', 'ok': true});
    final mayaAtHome = Install.copyOf(maya);
    await mayaAtHome.signIn(home);
    expect(await ask(net, mayaAtHome, {'dir': 'kept'}), {'dir': 'kept', 'blob': 'sealed-1'});

    // Her hello, from the near relay, says the box's count.
    final hello = await ask(net, maya, {'dir': 'hello'});
    expect([hello['dir'], hello['souls']], ['hello', home.handles.soulsOf(maya.id)]);
    expect(near.handles.soulsOf(maya.id), 0, reason: 'nothing of hers on the near relay');
  });

  test('gone from the near relay, the box no longer tells her there', () async {
    final (net, home, near) = await twoRelays();
    final maya = Install();
    await maya.signIn(near);
    await ask(net, maya, {'dir': 'hello'});
    maya.leave();
    await net.settle();
    final before = maya.said.length;
    home.handles.giveBounty(maya.id, 50, 'later');
    await net.settle();
    expect(maya.said.length, before);
  });
}
