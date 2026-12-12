// ignore_for_file: avoid_print
/// A circle's chat on Uplink's real relays (test/live/circles_live_kit.dart): replies, threads, reactions, edits,
/// deletions, polls, the pin and the description, as each device sees them and as someone who comes later finds them
/// (from those online, and from the relay alone); what a changed app can't do to others' messages; and who is here, in
/// the circle and its chat, with a newcomer told of and greeted. Each person a new identity, each on a different relay.
///
///     UPLINK_LIVE=1 flutter test test/live/circles_messages_live_test.dart
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/space_seals.dart';

import 'circles_live_kit.dart';
import 'live_kit.dart';

/// What a space's chat shows, in a form two devices can be compared by.
Map<String, Object?> shown(HangoutRoom r) {
  final post = r.messages.where((m) => m.text == 'the post').firstOrNull;
  final poll = r.messages.where((m) => m.poll != null).firstOrNull;
  return {
    'timeline': [for (final m in r.timeline) m.text],
    'thread': post == null ? null : [for (final m in r.threadOf(post.id)) m.text],
    'reactions': post == null ? null : [for (final t in r.reactionsOn(post)) '${t.emoji}×${t.count}'],
    'reply to': r.messages.where((m) => m.reply != null && m.thread == null).map((m) => '${m.text} → ${m.reply!.id == post?.id ? 'the post' : m.reply!.id}').toList(),
    'edited': [for (final m in r.messages) if (m.edited != null) m.text],
    'poll': poll == null ? null : r.tally(poll).counts,
    'pinned': r.pinned == null ? null : r.messages.where((m) => m.id == r.pinned).map((m) => m.text).firstOrNull,
    'about': r.about,
  };
}

void main() {
  setUpAll(openNetwork);

  test('replies, threads, reactions, edits, deletions, a poll, the pin and the description: on every relay, and for whoever comes later', () async {
    final [owner, maya, sam] = await Person.all([('yto', 'Owner'), ('mad', 'Maya'), ('icn', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e messages circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);

    expect(o.send('the post'), isTrue);
    final post = await heard(m, 'the post');
    await heard(s, 'the post');
    // A reply, quoting it.
    expect(m.send('a reply', reply: SpaceReply.of(post)), isTrue);
    final reply = await heard(s, 'a reply');
    expect(reply.reply?.id, post.id);
    expect(reply.reply?.text, 'the post');
    // A thread under it: in the thread, not the chat.
    expect(s.send('in the thread', thread: post.id), isTrue);
    await until(() => o.threadOf(post.id).any((x) => x.text == 'in the thread') && m.threadOf(post.id).any((x) => x.text == 'in the thread'), () => 'the thread didn\'t reach the others', within: across);
    expect(o.timeline.map((x) => x.text), isNot(contains('in the thread')));
    expect(o.threads[post.id]?.count, 1);
    // Reactions from two relays.
    expect(m.react(post, '🔥'), isTrue);
    expect(s.react(s.messages.firstWhere((x) => x.id == post.id), '🔥'), isTrue);
    expect(s.react(s.messages.firstWhere((x) => x.id == post.id), '👀'), isTrue);
    await until(() => o.reactionsOn(o.messages.firstWhere((x) => x.id == post.id)).any((t) => t.emoji == '🔥' && t.count == 2), () => 'the owner sees ${o.reactionsOn(o.messages.firstWhere((x) => x.id == post.id))}', within: across);
    // Taken off again: one fewer.
    expect(s.react(s.messages.firstWhere((x) => x.id == post.id), '👀'), isTrue);
    await until(() => !o.reactionsOn(o.messages.firstWhere((x) => x.id == post.id)).any((t) => t.emoji == '👀'), () => 'the 👀 stayed on the owner\'s', within: across);
    // An edit, by its writer.
    final mine = m.messages.firstWhere((x) => x.text == 'a reply');
    expect(m.canEdit(mine), isTrue);
    expect(o.canEdit(o.messages.firstWhere((x) => x.id == mine.id)), isFalse, reason: 'nobody edits another\'s words');
    expect(m.edit(mine, 'a reply, edited'), isTrue);
    await heard(o, 'a reply, edited');
    await heard(s, 'a reply, edited');
    expect(o.messages.firstWhere((x) => x.id == mine.id).edited, isNotNull);
    // Deletions: one's own, and the owner taking away a member's.
    expect(s.send('Sam takes this back'), isTrue);
    expect(m.send('the owner takes this away'), isTrue);
    final back = await heard(o, 'Sam takes this back'), away = await heard(o, 'the owner takes this away');
    await heard(m, 'Sam takes this back');
    await heard(s, 'the owner takes this away');
    expect(m.canDelete(m.messages.firstWhere((x) => x.id == post.id)), isFalse, reason: 'a member deletes only her own');
    s.delete(s.messages.firstWhere((x) => x.id == back.id));
    expect(o.canDelete(away), isTrue);
    o.delete(away);
    await until(() => [o, m, s].every((r) => !r.messages.any((x) => x.id == back.id || x.id == away.id)), () => 'a deletion didn\'t reach everyone: ${[for (final r in [o, m, s]) '${r.name} ${words(r)}']}', within: across);
    // A poll, voted on from two relays.
    expect(o.sendPoll('In or out?', PollSpec.of(['In', 'Out'])!), isTrue);
    await heard(m, 'In or out?');
    await heard(s, 'In or out?');
    expect(m.vote(m.messages.firstWhere((x) => x.poll != null), [0]), isTrue);
    expect(s.vote(s.messages.firstWhere((x) => x.poll != null), [1]), isTrue);
    await until(() => o.tally(o.messages.firstWhere((x) => x.poll != null)).counts.join(',') == '1,1', () => 'the owner counts ${o.tally(o.messages.firstWhere((x) => x.poll != null)).counts}', within: across);
    // The pin and the description: the owner's (who owns the circle's spaces), never a member's.
    expect(await m.setPin(post.id), isFalse);
    expect(await m.setAbout('Maya\'s words'), isFalse);
    expect(await o.setPin(post.id), isTrue);
    expect(await o.setAbout('What this space is for'), isTrue);
    await until(() => m.pinned == post.id && s.pinned == post.id && m.about == 'What this space is for' && s.about == 'What this space is for', () => 'Maya pins ${m.pinned}, ${m.about}; Sam ${s.pinned}, ${s.about}', within: across);

    final want = shown(o);
    print('as it stands: $want');
    expect(want['timeline'], ['the post', 'a reply, edited', 'In or out?']);
    expect(want['thread'], ['in the thread']);
    expect(want['reactions'], ['🔥×2']);
    expect(want['poll'], [1, 1]);
    expect(want['pinned'], 'the post');
    await until(() => shown(m).toString() == want.toString() && shown(s).toString() == want.toString(), () => 'Maya ${shown(m)}\nSam ${shown(s)}', within: across);

    // Lee comes in later, the others online: everything as it stands.
    final lee = await Person.up('sgp', 'Lee');
    lee.acceptInvite(owner.held(c), by: 'Owner');
    final l = await lee.chat(c);
    await took('Lee (sgp) finds it as it stands', () => until(() => shown(l).toString() == want.toString(), () => 'Lee ${shown(l)}', within: across));

    // Everyone away: Kai finds it as it stands from the relay alone.
    for (final p in [owner, maya, sam, lee]) {
      await p.hub.stop();
    }
    final kai = await Person.up('nrt', 'Kai');
    kai.acceptInvite(owner.held(c), by: 'Owner');
    final k = await kai.chat(c);
    await took('Kai (nrt) finds it as it stands, from the relay alone', () => until(() => shown(k).toString() == want.toString(), () => 'Kai ${shown(k)}', within: across));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 6)));

  test('a member\'s changed app can\'t edit, delete or pin someone else\'s message, nor post as the roster', () async {
    final [owner, maya, sam] = await Person.all([('scl', 'Owner'), ('tlv', 'Maya'), ('waw', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e forged circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);
    expect(o.send('the owner\'s words'), isTrue);
    final theirs = await heard(m, 'the owner\'s words');
    await heard(s, 'the owner\'s words');
    final at = DateTime.now().millisecondsSinceEpoch;
    // Maya's changed app says what only the owner, or the writer, may.
    maya.forge(m, {'t': 'edit', 'id': theirs.id, 'x': 'words put in the owner\'s mouth', 'ed': at + 1000});
    maya.forge(m, {'t': 'del', 'id': theirs.id});
    // A pin and a roster signed by her own key: well made, but not by anyone the space's roster trusts.
    final pin = await SpacePin.sign(m.channel.chatRoom, theirs.id, 9, maya.id, maya.signer.publicKey, maya.signer.sign);
    maya.forge(m, {'t': 'pin', 'p': pin.toJson()});
    final roster = await m.roster.next(assigned: {...m.roster.assigned, maya.id: Role.admin}).signedBy(maya.id, maya.signer.publicKey, maya.signer.sign);
    maya.forge(m, {'t': 'roster', 'r': roster.toJson()});
    // Once her next word is heard, what she said before it has been too.
    expect(m.send('Maya, after'), isTrue);
    await heard(s, 'Maya, after');
    await heard(o, 'Maya, after');
    await grace();
    for (final r in [o, s]) {
      expect(words(r), contains('the owner\'s words'), reason: '${r.name}: a member deleted the owner\'s message');
      expect(words(r), isNot(contains('words put in the owner\'s mouth')), reason: '${r.name}: a member edited the owner\'s message');
      expect(r.pinned, isNull, reason: '${r.name}: a member pinned');
      expect(r.roster.canManage(maya.id), isFalse, reason: '${r.name}: a member made herself an admin');
    }
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  // Matt, 2026-12-11: "start on the per-message author signatures". Since 0.13.61 (0aed7901) a history answer was taken
  // only for its sender's own words, so what the relay hadn't kept of anyone else's was lost to a newcomer. Signed by
  // their writers, a device hands them on, and a forged one is still not taken.
  test('a latecomer gets another member\'s signed words, which no relay kept, from a device\'s history; and can\'t be fed a forged one', () async {
    final [owner, maya, sam] = await Person.all([('ams', 'Owner'), ('bom', 'Maya'), ('sao', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e signed history circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);

    // Maya's words as her app signs them, said live and kept by no relay (as if its month were past, or the circle's
    // key changed since): only a device can hand them on. And one her app says itself, kept, signed as every one now is.
    final unkept = fresh('Maya, kept by no relay');
    final frame = {'id': NetCrypto.hex(NetCrypto.randomBytes(8)), 'x': unkept, 'at': DateTime.now().millisecondsSinceEpoch, 'n': 'Maya'};
    final hash = SpaceSeals.wordsHash(unkept, const []);
    final seal = SpaceSeals.pack(maya.signer.publicKey, await maya.signer.sign(SpaceSeals.messageBytes(m.channel.chatRoom, maya.id, frame, hash)));
    maya.forge(m, {'t': 'msg', ...frame, 'sl': seal}, keep: false);
    final kept = fresh('Maya, kept');
    expect(m.send(kept), isTrue);
    for (final r in [o, s]) {
      await heard(r, unkept);
      await heard(r, kept);
      await until(() => r.messages.where((x) => x.from == maya.id).every((x) => x.handable), () => '${r.name} holds Maya\'s unsigned', within: across);
    }
    expect(SpaceSeals.signer(o.messages.firstWhere((x) => x.text == kept).seal), maya.id, reason: 'the app signs what it says');

    // Maya goes. Lee comes in later, on another relay: from those online, Maya's unkept words, by her signature.
    await maya.hub.stop();
    final lee = await Person.up('mex', 'Lee');
    lee.acceptInvite(owner.held(c), by: 'Owner');
    final l = await lee.chat(c);
    final got = await timed('Lee (mex) has Maya\'s unkept words from a device', () => heard(l, unkept));
    expect((got.from, SpaceSeals.signer(got.seal)), (maya.id, maya.id));
    await heard(l, kept);

    // Sam's changed app hands Lee a history of its own: the owner's name on words he never said; Maya's seal on other
    // words, as another message and as an edit of hers; and his own words, which come as ever.
    final forged = fresh('the owner, forged'), changed = fresh('Maya, changed'), his = fresh('Sam, his own');
    final now = DateTime.now().millisecondsSinceEpoch;
    sam.forge(s, {'t': 'hist', 'to': lee.id, 'm': [
      HangoutMessage(id: NetCrypto.hex(NetCrypto.randomBytes(8)), from: owner.id, name: 'Owner', text: forged, at: now).toStored(),
      {...frame, 'id': NetCrypto.hex(NetCrypto.randomBytes(8)), 'x': changed, 'f': maya.id, 'sl': seal},
      {...frame, 'x': changed, 'ed': now, 'f': maya.id, 'sl': seal, 'sh': SpaceSeals.packHash(hash), 'se': seal},
      HangoutMessage(id: NetCrypto.hex(NetCrypto.randomBytes(8)), from: sam.id, name: 'Sam', text: his, at: now).toStored(),
    ]}, keep: false);
    await heard(l, his);
    // His next word heard live, what he said before it has been too.
    final after = fresh('Sam, after');
    expect(s.send(after), isTrue);
    await heard(l, after);
    await grace();
    expect(words(l), isNot(contains(forged)), reason: 'the owner\'s words, forged in a history answer');
    expect(words(l), isNot(contains(changed)), reason: 'Maya\'s seal on words she didn\'t sign');
    expect(l.messages.firstWhere((x) => x.id == got.id).text, unkept);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));

  test('who is here, in the circle and its chat, across relays; a newcomer told of, welcomed and greeted, and their going seen', () async {
    final [owner, maya] = await Person.all([('fra', 'Owner'), ('syd', 'Maya')]);
    final c = (await owner.circles.make(name: fresh('e2e presence circle')))!;
    await owner.inRoom(c);
    final general = owner.held(c).spaces.firstWhere((x) => x.name == 'General').seed;
    expect(await owner.circles.setWelcome(owner.held(c), text: 'Welcome, {name}!', space: general), isTrue);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    final o = await owner.chat(c), m = await maya.chat(c);
    final joinsAtOwner = <CircleJoin>[], joinsAtMaya = <CircleJoin>[];
    final subs = [owner.circles.joined.listen(joinsAtOwner.add), maya.circles.joined.listen(joinsAtMaya.add)];
    addTearDown(() async {
      for (final x in subs) {
        await x.cancel();
      }
    });

    // Sam comes in by the link, from a third relay.
    final sam = await Person.up('ewr', 'Sam');
    sam.joinLink(owner.held(c).link);
    await sam.hasCircle(c, spaces: 2);
    await took('Maya is told Sam came', () => until(() => joinsAtMaya.any((j) => j.id == sam.id), () => 'told: Maya ${joinsAtMaya.map((j) => j.line)}', within: across));
    expect(joinsAtMaya.firstWhere((j) => j.id == sam.id).line, 'Sam joined ${c.name}');
    await until(() => owner.circles.greetingsIn(owner.held(c)).any((n) => n.id == sam.id), () => 'the owner\'s general chat asks no welcome for Sam', within: across);
    expect(owner.circles.seenIn(owner.held(c))[sam.id], 'Sam');
    // His app lands him where the circle says, with its words.
    expect(sam.held(c).manifest.welcomeText, 'Welcome, {name}!');
    expect(sam.circles.landingOf(sam.held(c))?.seed, general);
    expect(welcomeFor(sam.held(c).manifest.welcomeText, 'Sam'), 'Welcome, Sam!');

    // Who is in the circle now, as each sees it.
    await until(() => owner.circles.onlineIn(owner.held(c)) == 3 && maya.circles.presentIn(maya.held(c)).contains(sam.id), () => 'owner sees ${owner.circles.presentIn(owner.held(c))}, Maya ${maya.circles.presentIn(maya.held(c))}', within: across);
    expect(sam.circles.presentIn(sam.held(c)), containsAll({owner.id, maya.id}));

    // In the chat: each knows the others by name; Sam, the newcomer, is greeted by those there.
    final s = await sam.chat(c);
    await took('names in the chat both ways', () => until(() => o.present[sam.id]?.name == 'Sam' && m.present[sam.id]?.name == 'Sam' && s.present[owner.id]?.name == 'Owner' && s.present[maya.id]?.name == 'Maya', () => 'owner ${o.present.map((k, v) => MapEntry(k.substring(0, 6), v.name))}; Sam ${s.present.map((k, v) => MapEntry(k.substring(0, 6), v.name))}', within: across));

    // He goes: gone from the circle and the chat for both.
    await sam.hub.stop();
    await took('Sam seen going', () => until(() => !owner.circles.presentIn(owner.held(c)).contains(sam.id) && !m.present.containsKey(sam.id) && !o.present.containsKey(sam.id), () => 'still there: owner ${owner.circles.presentIn(owner.held(c))}', within: across));
    expect(owner.circles.onlineIn(owner.held(c)), 2);
    // Told of once, not again on his next coming.
    unawaited(sam.hub.start());
    await until(() => owner.circles.presentIn(owner.held(c)).contains(sam.id), () => 'Sam not back', within: across);
    await grace();
    expect(joinsAtMaya.where((j) => j.id == sam.id).length, 1, reason: 'told of once, not again on his next coming');
    // The owner, who made the circle on this device, is told too, as Maya is.
    expect(joinsAtOwner.map((j) => j.line), contains('Sam joined ${c.name}'), reason: 'the circle\'s maker is never told of a newcomer (until the app starts again)');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));
}
