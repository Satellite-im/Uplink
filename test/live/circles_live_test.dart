// ignore_for_file: avoid_print
/// Circles on Uplink's real relays (test/live/circles_live_kit.dart): made, joined by link, by a friend's invite and by
/// an invite word, their key handed to newcomers, their chat across relays and its history for whoever comes in later
/// or was away, and a stranger without the link kept out. Each person a new identity, each on a different relay.
///
///     UPLINK_LIVE=1 flutter test test/live/circles_live_test.dart
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/invite_word.dart';
import 'package:ghost_messaging/invites/invite_relay.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'circles_live_kit.dart';
import 'live_kit.dart';

void main() {
  setUpAll(openNetwork);

  test('made on one relay, joined by link and by invite on two others; the owner hands the circle\'s key to each newcomer', () async {
    final [owner, maya, sam] = await Person.all([('fra', 'Owner'), ('syd', 'Maya'), ('ewr', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e circle')))!;
    expect(c.spaces.map((s) => s.name), ['General', 'Lounge']);
    await owner.inRoom(c);

    // By its link: only the name until the circle's room hands the manifest over.
    final linked = maya.joinLink(owner.held(c).link);
    expect(linked.manifest.isSigned, isFalse, reason: 'a link carries only the name');
    expect(linked.name, c.name);
    await took('Maya (syd) has the manifest by the link', () => maya.hasCircle(c, spaces: 2));
    expect(maya.held(c).spaces.map((s) => s.name), ['General', 'Lounge']);
    expect(maya.held(c).owner, c.owner);
    await maya.inRoom(c);
    await took('the owner hears Maya\'s inbox', () => until(() => owner.circles.roomOf(c)!.inboxes.keys.any((k) => k.startsWith(maya.id)), () => 'inboxes: ${owner.circles.roomOf(c)!.inboxes.keys}', within: across));

    // A key of its own, handed to Maya sealed.
    expect(owner.epoch(c), 0);
    expect(await owner.circles.renewKeyNow(owner.held(c)), isTrue);
    expect(owner.epoch(c), 1);
    expect(maya.circles.mayRenewKey(maya.held(c)), isFalse, reason: 'a member may not renew it');
    await took('Maya takes key 1', () => until(() => maya.epoch(c) == 1, () => 'Maya holds epoch ${maya.epoch(c)}', within: across));

    // Sam comes in by a friend's invite after the change: he asks, and the owner hands it to him.
    final invited = sam.acceptInvite(owner.held(c), by: 'Owner');
    expect(invited.manifest.isSigned, isTrue, reason: 'an invite carries the manifest');
    expect(sam.circles.invites, isEmpty, reason: 'the invite was answered');
    await sam.inRoom(c);
    await took('Sam (ewr), in after the key changed, is handed it', () => until(() => sam.epoch(c) == 1, () => 'Sam holds epoch ${sam.epoch(c)}; lacking ${sam.circles.keys!.lacking(c.seed)}', within: const Duration(seconds: 75)));

    // All three talk in General under the new key, each heard by the other two.
    final rooms = [for (final p in [owner, maya, sam]) await p.chat(c)];
    for (final r in rooms) {
      expect(r.send('from ${r.name}'), isTrue, reason: r.name);
    }
    await took('every message heard on every relay', () async {
      for (final r in rooms) {
        for (final w in ['from Owner', 'from Maya', 'from Sam']) {
          await heard(r, w);
        }
      }
    });
    // Who is in the circle's room now, as each sees it.
    await until(() => owner.circles.onlineIn(owner.held(c)) == 3, () => 'owner sees ${owner.circles.onlineIn(owner.held(c))} online', within: across);
    expect(owner.circles.presentIn(owner.held(c)), {maya.id, sam.id});
    await until(() => sam.circles.presentIn(sam.held(c)).containsAll({owner.id, maya.id}), () => 'Sam sees ${sam.circles.presentIn(sam.held(c))}', within: across);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 5)));

  test('an invite word: claimed for the circle, refused to anyone else, found and joined by from another relay, then let go', () async {
    final [owner, stranger] = await Person.all([('lhr', 'Owner'), ('sgp', 'Stranger')]);
    final c = (await owner.circles.make(name: fresh('e2e word circle')))!;
    await owner.inRoom(c);
    final word = freshWord();
    expect(inviteWordProblem(word), isNull);
    final mine = InviteWords(ask: (w) => askHub(owner.hub, w)), theirs = InviteWords(ask: (w) => askHub(stranger.hub, w));
    addTearDown(() async {
      try {
        await mine.drop(word);
      } catch (_) {}
    });

    await took('the word claimed and said in the manifest', () => owner.circles.setInviteWord(owner.held(c), word, words: mine));
    expect(owner.held(c).inviteWord, word);
    // Taken: nobody else may claim it, whatever link they offer.
    await expectLater(theirs.claim(word, 'https://satellite.im/join/#c.${'e' * 64}.RTJF'), throwsA(isA<InviteRelayError>()));

    // Found from a relay on the other side of the world: the circle's own link, sealed under the word.
    final link = await theirs.resolve(word);
    expect(link, isNotNull, reason: 'the word is found from sgp');
    final found = Circle.fromLink(link!)!;
    expect(found.seed, c.seed);
    expect(found.owner, c.owner);
    // The site's /c/ page asks the box over HTTP for the same thing.
    final web = await relayGet(box, '/word/${inviteWordHash(word)}');
    print('GET /word/… on ${box.host}: ${web.status}');
    expect(web.status, 200);
    expect(openInviteWord(word, (web.body! as Map)['b'] as String), link);

    // Joined by it: the manifest comes from the owner, the word with it.
    stranger.joinLink(link);
    await took('joined by the word', () => stranger.hasCircle(c, spaces: 2));
    // The room's history hands the circle's manifests oldest first: the newest, naming the word, a moment after.
    await until(() => stranger.held(c).inviteWord == word, () => 'the stranger holds v${stranger.held(c).manifest.version}, word ${stranger.held(c).inviteWord}', within: across);
    // A member who doesn't hold it can't let it go.
    await expectLater(theirs.drop(word), throwsA(isA<InviteRelayError>()));

    // Let go: no longer found, and gone from the manifest on the member's device too.
    await owner.circles.setInviteWord(owner.held(c), null, words: mine);
    expect(owner.held(c).inviteWord, isNull);
    expect(await theirs.resolve(word), isNull);
    await until(() => stranger.held(c).inviteWord == null, () => 'the stranger\'s copy still says ${stranger.held(c).inviteWord}', within: across);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));

  // A circle is joined by its link while nobody of it is online (its owner made it, sent the link and closed the app):
  // the newcomer has the circle, its spaces and not just its name, from what its room kept.
  test('a link opened while none of the circle\'s people is online: its manifest comes from the room\'s history', () async {
    final [owner, lee] = await Person.all([('ams', 'Owner'), ('yto', 'Lee')]);
    final c = (await owner.circles.make(name: fresh('e2e quiet circle')))!;
    await owner.inRoom(c);
    await grace();
    final link = owner.held(c).link;
    await owner.hub.stop();

    lee.joinLink(link);
    await took('Lee (yto) has the circle with nobody of it online', () => lee.hasCircle(c, spaces: 2));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  // One whose room kept no manifest (made by a build from before the first one was kept): the newcomer holds its name
  // alone until someone of it comes, then the circle.
  test('a link to a circle whose room kept nothing, opened while nobody is online: its manifest comes once the owner is back', () async {
    final [owner, lee] = await Person.all([('ams', 'Owner'), ('yto', 'Lee')]);
    final ownerKey = NetCrypto.hex(owner.install.keys.public);
    final m = await CircleManifest(owner: ownerKey, version: 1, name: fresh('e2e older circle'), spaces: [CircleSpace.make('General', kind: SpaceKind.text), CircleSpace.make('Lounge')])
        .signedBy(owner.id, owner.install.keys.public, (b) async => NetCrypto.sign(owner.install.keys, b));
    final c = owner.circles.join(Circle(seed: NetCrypto.hex(NetCrypto.randomBytes(32)), owner: ownerKey, manifest: m, mine: true));
    await owner.inRoom(c);
    final link = owner.held(c).link;
    await owner.hub.stop();

    lee.joinLink(link);
    await lee.inRoom(c);
    // Nobody to hand it over, and nothing kept: only its name.
    await grace(const Duration(seconds: 3));
    expect(lee.held(c).manifest.isSigned, isFalse);

    unawaited(owner.hub.start());
    await until(() => owner.hub.state.value == CarrierState.up, () => 'the owner is not back: ${owner.hub.problem}', within: const Duration(seconds: 30));
    await took('Lee has the circle once the owner is back', () => lee.hasCircle(c, spaces: 2, within: const Duration(seconds: 60)));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('chat across relays, and its history: for one who was offline, one who comes in later, and one who comes while everyone is away', () async {
    // A join counts once a device has stayed this long (HubCarrier.joinSettles): what was said while it was away is then
    // asked of the relay from that join on (`after`), as the app does it.
    final settles = HubCarrier.joinSettles;
    HubCarrier.joinSettles = const Duration(seconds: 2);
    addTearDown(() => HubCarrier.joinSettles = settles);
    final [owner, maya, sam] = await Person.all([('fra', 'Owner'), ('syd', 'Maya'), ('ewr', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e history circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);
    for (final r in [o, m, s]) {
      expect(r.send('hello from ${r.name}'), isTrue);
    }
    for (final r in [o, m, s]) {
      for (final w in ['hello from Owner', 'hello from Maya', 'hello from Sam']) {
        await heard(r, w);
      }
    }
    await grace(const Duration(seconds: 3));

    // Sam's connection goes; the others talk, and he writes too, offline.
    await sam.hub.stop();
    expect(o.send('while Sam was away 1'), isTrue);
    expect(m.send('while Sam was away 2'), isTrue);
    expect(s.send('written by Sam offline'), isTrue, reason: 'kept to go once he is back');
    expect(s.unsent, 1);
    await heard(m, 'while Sam was away 1');
    await heard(o, 'while Sam was away 2');
    unawaited(sam.hub.start());
    await took('Sam catches up and his own goes', () async {
      await heard(s, 'while Sam was away 1');
      await heard(s, 'while Sam was away 2');
      await heard(o, 'written by Sam offline');
      await heard(m, 'written by Sam offline');
    });
    expect(s.unsent, 0);
    final all = ['hello from Owner', 'hello from Maya', 'hello from Sam', 'while Sam was away 1', 'while Sam was away 2', 'written by Sam offline'];
    for (final r in [o, m, s]) {
      expect(words(r).toSet(), all.toSet(), reason: '${r.name} holds every message');
      expect(words(r).length, all.length, reason: '${r.name} holds each once');
    }
    expect(words(m), words(o), reason: 'in the same order on every device');
    expect(words(s), words(o), reason: 'in the same order on every device');

    // Lee comes in by the link, the others online: handed all of it.
    final lee = await Person.up('sgp', 'Lee');
    lee.joinLink(owner.held(c).link);
    await lee.hasCircle(c, spaces: 2);
    final l = await lee.chat(c);
    await took('Lee (sgp) has the history', () => until(() => words(l).length == all.length, () => 'Lee has ${words(l)}', within: across));
    expect(words(l), words(o));

    // Everyone away: Kai comes in by an invite, and only the relay holds what was said.
    for (final p in [owner, maya, sam, lee]) {
      await p.hub.stop();
    }
    final kai = await Person.up('nrt', 'Kai');
    kai.acceptInvite(owner.held(c), by: 'Owner');
    final k = await kai.chat(c);
    await took('Kai (nrt) has the history from the relay alone', () => until(() => words(k).length == all.length, () => 'Kai has ${words(k)}', within: across));
    expect(words(k), words(o));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 6)));

  test('a stranger without the circle\'s link is let into none of its rooms', () async {
    final [owner, eve] = await Person.all([('cdg', 'Owner'), ('mad', 'Eve')]);
    final c = (await owner.circles.make(name: fresh('e2e closed circle')))!;
    await owner.inRoom(c);
    final o = await owner.chat(c);
    // Eve has the rooms' names (say she saw them go by) but not the seed: any token she makes is refused.
    final wrong = NetCrypto.hex(NetCrypto.randomBytes(32));
    await expectLater(eve.hub.join(owner.held(c).room, wrong), throwsA(anything));
    await expectLater(eve.hub.join(o.hubRoom, wrong), throwsA(anything));
    expect(() => eve.hub.sendRoom(o.hubRoom, NetCrypto.randomBytes(40), keep: true), throwsA(anything), reason: 'not in the room, she can say nothing there');
    expect(owner.circles.presentIn(owner.held(c)), isEmpty);
    expect(o.present.keys, isNot(contains(eve.id)));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));
}
