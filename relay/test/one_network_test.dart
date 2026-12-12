import 'dart:convert';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

import 'fed_support.dart';

/// Uplink's relays as one network for everything an install keeps (Matt, 2026-12-06: "after this release goes through
/// work to get it to 100% then make the deploy across all relays"): on a relay whose rooms are on the box
/// (GHOST_ROOM_HOME) every `dir` message goes there with them, so usernames, souls, badges, linked accounts and what an
/// install keeps are the box's, whichever of the relays someone is on, and what happens for them there while they are
/// connected reaches them where they are.
void main() {
  const homeUrl = 'wss://home.test/hub', nearUrl = 'wss://near.test/hub';

  Future<(FakeNet, TestRelay, TestRelay)> twoRelays({bool approval = false}) async {
    final net = FakeNet();
    final home = TestRelay(net, 'home.test', seed: 1, keep: [homeUrl, nearUrl], dirFor: [nearUrl], withAccounts: true, approval: approval);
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

  // Found in the app's live end-to-end run (2026-12-10): an install new on Frankfurt claimed its username (held on the
  // box, its words going there with its rooms) and gave Frankfurt its home record; someone on New Jersey adding it by its
  // plain name got its id from the box but no record, as the box had never been given one, so New Jersey kept the request
  // for someone who never connects there and it never arrived. Its own record, given to a relay whose usernames the box
  // holds, is given to the box too: so the box's whois carries it and a packet from any other relay is routed.
  test('a record given on one near relay reaches the box, so someone on another near relay reaches them', () async {
    const otherUrl = 'wss://other.test/hub';
    final net = FakeNet();
    final home = TestRelay(net, 'home.test', seed: 1, keep: [homeUrl, nearUrl, otherUrl], dirFor: [nearUrl, otherUrl]);
    final near = TestRelay(net, 'near.test', seed: 2, keep: [homeUrl, nearUrl, otherUrl], roomHome: homeUrl, dirVia: homeUrl);
    final other = TestRelay(net, 'other.test', seed: 3, keep: [homeUrl, nearUrl, otherUrl], roomHome: homeUrl, dirVia: homeUrl);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect([near.fed.roomsAway, other.fed.roomsAway], [true, true]);

    final maya = Install(), sam = Install();
    await maya.signIn(near);
    await maya.giveHome(near);
    await sam.signIn(other);
    await sam.giveHome(other);
    expect(await ask(net, maya, {'dir': 'claim', 'name': 'maya'}), containsPair('ok', true));
    await net.settle();
    expect(home.fed.homes.of(maya.id)?.addresses.map((a) => a.url), [nearUrl], reason: 'the box holds where she lives');

    // Sam, on the other near relay, asks the directory (the app's Buddies._whoisPlain asks it by its host).
    final found = await ask(net, sam, {'dir': 'whois', 'name': 'maya', 'at': 'home.test'});
    expect([found['id'], (found['home'] as Map?)?['a']], [maya.id, maya.id], reason: 'with her record');

    // His friend request, sent to her id on his relay: passed to hers, and handed to her.
    final n = sam.send(maya.id, [1, 2, 3]);
    for (var i = 0; i < 6 && sam.answerTo(n) == null; i++) {
      await net.settle();
    }
    expect(sam.answerTo(n), containsPair('ack', n));
    for (var i = 0; i < 6 && maya.frames.isEmpty; i++) {
      await net.settle();
    }
    expect(maya.frames.last, handed(sam.id, [1, 2, 3]), reason: 'reached her on her relay');
  });

  // Found in the same run, once the record reached the box: Frankfurt's friend, accepting the request, checked the
  // username with the relay it came from (Buddies._lookUpWhy asks a name on another relay of that relay), and New Jersey,
  // whose usernames are held on the box, said nobody has it. A relay whose usernames the box holds asks the box.
  test('a username asked of a near relay, by another relay or its own people, is answered from the box', () async {
    const otherUrl = 'wss://other.test/hub';
    final net = FakeNet();
    final home = TestRelay(net, 'home.test', seed: 1, keep: [homeUrl, nearUrl, otherUrl], dirFor: [nearUrl, otherUrl]);
    final near = TestRelay(net, 'near.test', seed: 2, keep: [homeUrl, nearUrl, otherUrl], roomHome: homeUrl, dirVia: homeUrl);
    final other = TestRelay(net, 'other.test', seed: 3, keep: [homeUrl, nearUrl, otherUrl], roomHome: homeUrl, dirVia: homeUrl);
    await net.pass(const Duration(seconds: 1));
    await net.settle();
    expect([near.fed.roomsAway, other.fed.roomsAway, home.fed.roomsAway], [true, true, false]);

    final maya = Install(), sam = Install();
    await maya.signIn(near);
    await maya.giveHome(near);
    await sam.signIn(other);
    await sam.giveHome(other);
    expect(await ask(net, maya, {'dir': 'claim', 'name': 'maya'}), containsPair('ok', true));
    await net.settle();

    // Sam, on the other near relay, asks hers by name: passed relay to relay, and from there to the box.
    final found = await ask(net, sam, {'dir': 'whois', 'name': 'maya', 'at': 'near.test'});
    expect([found['id'], found['at'], (found['home'] as Map?)?['a']], [maya.id, 'near.test', maya.id], reason: 'her id and record, by way of her relay');
    // Nobody holds another name, on the box or anywhere.
    final none = await ask(net, sam, {'dir': 'whois', 'name': 'nobodyhere', 'at': 'near.test'});
    expect([none['none'], none['why']], [true, null]);
    // Maya asks her own relay by its host: the box's answer too.
    final own = await ask(net, maya, {'dir': 'whois', 'name': 'maya', 'at': 'near.test'});
    expect([own['id'], own['here']], [maya.id, true]);
  });

  // A sign-in by password approved by a device (accounts.dart, `approval`; the app's docs/DEVICE_APPROVAL.md): the
  // accounts are the box's, the account's device and the new one are each on a near relay, and the asking, the prompt,
  // the answer and the go-ahead all cross the link.
  test('a sign-in waiting for a device: asked, answered and told over the link, the asker and the device both on the near relay', () async {
    final (net, home, near) = await twoRelays(approval: true);
    final maya = Install(), fresh = Install();
    await maya.signIn(near);
    await fresh.signIn(near);
    expect(await ask(net, maya, {'dir': 'claim', 'name': 'maya'}), containsPair('ok', true));
    // Her account, made as the app makes one: signed by the account key, agreed by the identity.
    final account = someBytes(32);
    final address = Secp256k1.addressOfScalar(account).toLowerCase();
    Map<String, Object?> signed(String dir, String op, Map<String, Object?> more) {
      final body = jsonEncode({'op': op, 'a': address, 'by': maya.id, 'at': net.now().millisecondsSinceEpoch, ...more});
      return {'dir': dir, 'body': body, 'sig': hexOf(Secp256k1.sign(account, utf8.encode(body), someBytes(32)))};
    }

    final proof = sha256(utf8.encode('the password\'s proof'));
    final blob = jsonEncode({'v': 1, 'k': 'argon2id', 'm': 65536, 't': 3, 'p': 1, 's': base64Encode(List.filled(16, 1)), 'c': 'PW'});
    expect(await ask(net, maya, signed('acct-put', 'put', {'id': maya.id, 'key': base64Encode(maya.key), 'bind': base64Encode(P256.sign(maya.scalar, utf8.encode('ghost-account bind v1|$address'), someBytes(32))), 'pw': blob, 'pwv': hexOf(sha256(proof)), 'seed': 'SEED'})), containsPair('ok', true));
    expect(await ask(net, maya, signed('acct-devices', 'devices', {'add': {'d': 'ab' * 16, 'n': 'Phone', 'p': 'android'}})), containsPair('dir', 'acct-devices'));

    final waits = await ask(net, fresh, {'dir': 'acct-get', 'name': 'maya', 'auth': hexOf(proof), 'wait': true, 'ask': {'n': 'Laptop', 'p': 'macos'}});
    expect(waits, allOf(containsPair('wait', true), containsPair('online', 1)));
    await net.settle();
    final asked = maya.said.lastWhere((m) => m['dir'] == 'acct-ask');
    expect(asked, allOf(containsPair('req', waits['req']), containsPair('by', fresh.id), containsPair('n', 'Laptop')));
    final at = net.now().millisecondsSinceEpoch;
    final sig = P256.sign(maya.scalar, utf8.encode(Accounts.approveText(address, asked['req'] as String, fresh.id, true, at)), someBytes(32));
    maya.say({'dir': 'acct-answer', 'a': address, 'req': asked['req'], 'by': fresh.id, 'ok': true, 'at': at, 'sig': base64Encode(sig)});
    for (var i = 0; i < 6; i++) {
      await net.settle();
    }
    expect(maya.said, contains(equals({'dir': 'acct-answer', 'a': address, 'req': asked['req'], 'ok': true})));
    expect(fresh.said.last, {'dir': 'acct-go', 'req': waits['req'], 'ok': true});
    expect((await ask(net, fresh, {'dir': 'acct-get', 'name': 'maya', 'auth': hexOf(proof), 'wait': true}))['blob'], blob);
    expect(near.accounts, isNull, reason: 'nothing of it was the near relay\'s to decide');
  });
}
