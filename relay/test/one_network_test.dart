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
    final home = TestRelay(net, 'home.test', seed: 1, keep: [homeUrl, nearUrl], dirFor: [nearUrl], withAccounts: true);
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

  // Matt, 2026-12-09: "When trying to set a password on a new account it says "The relay server did not answer."". A
  // password's backup goes to the box as two sealed copies of the account's profile, friends and circles: from an install
  // with a few hundred friends and circles' worth that was past 64 KB, which the box took for a relay breaking the rules
  // and closed the whole link over (federation.dart's `_heard`), dropping everyone's rooms on the near relay with it and
  // answering nothing. What an app may say to its own relay is a megabyte (Hub.maxMessage); its words and their answers
  // go over the link as long as that.
  test('a long account message from the near relay reaches the box and is answered, and the link stays up', () async {
    final (net, home, near) = await twoRelays();
    final maya = Install(), sam = Install();
    await maya.signIn(near);
    await sam.signIn(near);
    // What an install keeps, 200 KB of it (handles.dart's maxKept is 256 KB): kept on the box, and the same handed back.
    final blob = List.filled(200 * 1024, 'x').join();
    expect(await ask(net, maya, {'dir': 'keep', 'blob': blob}), {'dir': 'keep', 'ok': true});
    expect(await ask(net, maya, {'dir': 'kept'}), {'dir': 'kept', 'blob': blob});
    expect(near.fed.roomsAway, isTrue, reason: 'the link to the box kept');
    expect((await ask(net, sam, {'dir': 'hello'}))['dir'], 'hello', reason: 'and still answers');
    // An account's sealed copies (relay/lib/accounts.dart, acct-put), past 64 KB: answered, not lost.
    final put = await ask(net, sam, {'dir': 'acct-put', 'body': List.filled(90 * 1024, 'y').join(), 'sig': '00'});
    expect(put, {'dir': 'err', 'about': 'acct-put', 'err': 'That is not signed.'}, reason: 'the box\'s accounts\' own answer, over the link');
  });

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
