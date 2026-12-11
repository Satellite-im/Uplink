// ignore_for_file: avoid_print
/// Who may do what in a circle, on Uplink's real relays (test/live/circles_live_kit.dart): admins the owner makes,
/// custom roles and a space's overrides, an announcement (read-only) space the relay itself holds to its writers, the
/// comment permission, and kicking and banning, with the circle's key changed so whoever is put out reads nothing said
/// after. Each person a new identity, each on a different relay.
///
///     UPLINK_LIVE=1 flutter test test/live/circles_roles_live_test.dart
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'circles_live_kit.dart';
import 'live_kit.dart';

void main() {
  setUpAll(openNetwork);

  test('an admin the owner makes changes the circle from another relay and kicks a member; unmade, they change nothing', () async {
    final [owner, ana, bo] = await Person.all([('fra', 'Owner'), ('nrt', 'Ana'), ('jnb', 'Bo')]);
    final c = (await owner.circles.make(name: fresh('e2e admins circle')))!;
    await owner.inRoom(c);
    ana.acceptInvite(owner.held(c), by: 'Owner');
    bo.acceptInvite(owner.held(c), by: 'Owner');
    await ana.inRoom(c);
    await bo.inRoom(c);
    await until(() => owner.circles.roomOf(c)!.inboxes.length >= 2, () => 'owner heard inboxes ${owner.circles.roomOf(c)!.inboxes.keys}', within: across);

    expect(await owner.circles.grantAdmin(owner.held(c), ana.id), isTrue);
    await took('Ana (nrt) and Bo (jnb) take the grant', () async {
      await until(() => ana.circles.canEdit(ana.held(c)), () => 'Ana may not change it yet', within: across);
      await until(() => bo.held(c).manifest.granted(ana.id), () => 'Bo doesn\'t see Ana as an admin', within: across);
    });
    expect(bo.circles.canEdit(bo.held(c)), isFalse);
    expect(bo.circles.systemNotesIn(bo.held(c)).any((n) => n.kind == SystemNoteKind.admin && n.id == ana.id), isTrue, reason: 'the system space says it');

    // The admin changes the circle: everyone takes it, signed by her.
    final notices = await ana.circles.addSpace(ana.held(c), 'Notices', kind: SpaceKind.text);
    expect(notices, isNotNull);
    final renamed = fresh('e2e admins circle, renamed');
    expect(await ana.circles.edit(ana.held(c), name: renamed), isTrue);
    await took('the admin\'s changes reach the owner and Bo', () async {
      for (final p in [owner, bo]) {
        await until(() => p.held(c).name == renamed && p.held(c).spaces.any((s) => s.name == 'Notices'), () => '${p.name} has ${p.held(c).name}: ${p.held(c).spaces.map((s) => s.name)}', within: across);
      }
    });
    expect(owner.held(c).manifest.by, ana.id, reason: 'the newest manifest is the admin\'s');
    // A member changes nothing.
    expect(await bo.circles.addSpace(bo.held(c), 'Bo\'s space'), isNull);
    // An admin puts out neither the owner nor themselves.
    expect(await ana.circles.removeMember(ana.held(c), owner.id), isFalse);
    expect(await ana.circles.kickMember(ana.held(c), owner.id), isFalse);

    // She kicks Bo: his app leaves, and the circle has a new key, made by her.
    expect(await ana.circles.kickMember(ana.held(c), bo.id), isTrue);
    await took('Bo\'s app leaves', () => until(() => bo.holds(c) == null, () => 'Bo still holds it', within: across));
    expect(bo.circles.removedFrom.value, renamed);
    expect(ana.epoch(c), 1);
    await until(() => owner.epoch(c) == 1, () => 'the owner holds key ${owner.epoch(c)}', within: across);
    expect(owner.circles.keys!.current(c.seed)!.by, ana.id);

    // Unmade: she may change nothing, and the others know it.
    expect(await owner.circles.grantAdmin(owner.held(c), ana.id, on: false), isTrue);
    await until(() => !ana.circles.canEdit(ana.held(c)), () => 'Ana may still change it', within: across);
    expect(await ana.circles.addSpace(ana.held(c), 'After'), isNull);
    expect(owner.circles.systemNotesIn(owner.held(c)).any((n) => n.kind == SystemNoteKind.unadmin && n.id == ana.id), isTrue);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));

  test('custom roles and a space\'s overrides reach every member: each app knows where it may write', () async {
    final [owner, maya, sam] = await Person.all([('ams', 'Owner'), ('sao', 'Maya'), ('bom', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e roles circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    await sam.inRoom(c);

    final speakers = CircleRole.make('Speakers', perms: {CirclePerm.write, CirclePerm.voice});
    final general = owner.held(c).spaces.firstWhere((s) => s.name == 'General').seed;
    expect(await owner.circles.saveRole(owner.held(c), speakers), isTrue);
    expect(await owner.circles.setRolesOf(owner.held(c), maya.id, [speakers.id]), isTrue);
    expect(await owner.circles.setOverride(owner.held(c), general, CircleManifest.everyoneId, CirclePerm.write, PermOverride.deny), isTrue);
    expect(await owner.circles.setOverride(owner.held(c), general, speakers.id, CirclePerm.write, PermOverride.allow), isTrue);
    await took('the roles reach Maya (sao) and Sam (bom)', () async {
      for (final p in [maya, sam]) {
        // The owner's newest version, the four changes each a version of their own.
        await until(() => p.held(c).manifest.version >= owner.held(c).manifest.version, () => '${p.name}\'s copy is v${p.held(c).manifest.version}, not v${owner.held(c).manifest.version}', within: across);
      }
    });
    VoiceChannel spaceOf(Person p, String name) => p.held(c).channelOf(p.space(c, name));
    // In General only Speakers write; in the Lounge's chat everyone still does.
    expect(maya.circles.allows(spaceOf(maya, 'General'), CirclePerm.write), isTrue, reason: 'a Speaker');
    expect(sam.circles.allows(spaceOf(sam, 'General'), CirclePerm.write), isFalse, reason: 'everyone else is denied');
    expect(sam.circles.allows(spaceOf(sam, 'Lounge'), CirclePerm.write), isTrue);
    expect(sam.circles.myPerms(sam.held(c)), containsAll([CirclePerm.write, CirclePerm.invite]), reason: 'the circle at large still lets him');
    // The owner's word on another device: Maya sees Sam held back too, as Sam's own app does.
    expect(maya.held(c).manifest.permsIn(sam.id, general), isNot(contains(CirclePerm.write)));
    expect(maya.held(c).manifest.permsIn(maya.id, general), contains(CirclePerm.write));

    // Taken off her: she is held back as everyone is.
    expect(await owner.circles.setRolesOf(owner.held(c), maya.id, []), isTrue);
    await until(() => !maya.circles.allows(spaceOf(maya, 'General'), CirclePerm.write), () => 'Maya still may write in General', within: across);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));

  // A space's override that denies writing is held by the writer's own app (spaceMayWrite, lib/ui/space_chat_files.dart).
  // Whoever reads should hold to it too, as they do for a read-only space and for a space's own roster ("every right is
  // checked here against the roster, since the hub checks none", lib/voice/hangout.dart): otherwise a changed app, or
  // one whose copy of the circle is old, puts words in front of everyone in a space they may not write in.
  test('a member a space denies writing: what their app sends anyway is not shown to the others', () async {
    final [owner, maya, sam] = await Person.all([('lhr', 'Owner'), ('sgp', 'Maya'), ('mex', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e denied circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final general = owner.held(c).spaces.firstWhere((s) => s.name == 'General').seed;
    expect(await owner.circles.setOverride(owner.held(c), general, CircleManifest.everyoneId, CirclePerm.write, PermOverride.deny), isTrue);
    for (final p in [maya, sam]) {
      await until(() => p.held(c).manifest.overrideOf(general, CircleManifest.everyoneId).of(CirclePerm.write) == PermOverride.deny, () => '${p.name} lacks the override', within: across);
    }
    final o = await owner.chat(c), m = await maya.chat(c), mine = await sam.chat(c);
    expect(sam.circles.allows(mine.channel, CirclePerm.write), isFalse, reason: 'his app would not offer the box');
    expect(mine.send('denied'), isFalse, reason: 'nor send');
    // A changed app of his, holding to none of it, sends all the same.
    final s = await sam.chat(c, wired: false);
    expect(s.send('denied, sent anyway'), isTrue);
    // The owner, who may write, says something after it: once that is heard, his would have been too.
    expect(o.send('the owner, after'), isTrue);
    await heard(m, 'the owner, after');
    await grace();
    expect(words(m), isNot(contains('denied, sent anyway')), reason: 'Maya\'s app shows a post General doesn\'t let Sam make');
    expect(words(o), isNot(contains('denied, sent anyway')), reason: 'the owner\'s app shows a post General doesn\'t let Sam make');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('an announcement space: only the owner and admins post, the relay holds everyone else to it, and a newer admin list reaches it', () async {
    final [owner, ana, bo, cy, dee] = await Person.all([('fra', 'Owner'), ('syd', 'Ana'), ('ewr', 'Bo'), ('lhr', 'Cy'), ('sgp', 'Dee')]);
    final c = (await owner.circles.make(name: fresh('e2e announce circle')))!;
    await owner.inRoom(c);
    final space = await owner.circles.addSpace(owner.held(c), 'Announcements', kind: SpaceKind.text);
    expect(await owner.circles.setReadOnly(owner.held(c), space!.seed, true), isTrue);
    expect(await owner.circles.grantAdmin(owner.held(c), ana.id), isTrue);
    for (final p in [ana, bo, cy, dee]) {
      p.acceptInvite(owner.held(c), by: 'Owner');
    }
    final ch = owner.held(c).channelOf(owner.space(c, 'Announcements'));
    expect(owner.circles.isReadOnly(ch), isTrue);
    final ro = owner.circles.readOnlyRoomFor(ch)!;

    // Each app as it is: the owner, the admin and Cy wired; Bo's a changed app that holds to nothing, in the room bound
    // to the owner's key all the same; Dee's a plain listener there, to see what the relay lets through.
    final o = await owner.chat(c, space: 'Announcements'), a = await ana.chat(c, space: 'Announcements'), y = await cy.chat(c, space: 'Announcements');
    final b = await bo.chat(c, space: 'Announcements', wired: false, ro: ro), d = await dee.chat(c, space: 'Announcements', wired: false, ro: ro);
    expect(o.hubRoom, ro.room);
    expect(y.hubRoom, ro.room, reason: 'a member\'s app is in the room bound to the owner\'s key');
    expect(y.mayWrite, isFalse);
    expect(y.send('Cy tries'), isFalse);
    expect(a.mayWrite, isTrue);

    expect(o.send('from the owner'), isTrue);
    expect(a.send('from an admin'), isTrue);
    await took('the owner\'s and the admin\'s posts reach every reader', () async {
      for (final r in [y, b, d]) {
        await heard(r, 'from the owner');
        await heard(r, 'from an admin');
      }
    });

    // Bo's changed app posts: kept and not kept. The relay keeps neither, hands the first to nobody and the second to the
    // writers alone, whose apps drop it.
    final atOwner = owner.count(ro.room, bo.id);
    expect(b.send('a reader posts, to be kept'), isTrue);
    bo.forge(b, {'t': 'msg', 'id': 'e2e-not-kept', 'x': 'a reader posts, not kept', 'at': DateTime.now().millisecondsSinceEpoch, 'n': 'Bo'}, keep: false);
    // A reader may react: after both, so once Dee has his reaction the posts would have come too.
    final post = b.messages.firstWhere((m) => m.text == 'from the owner');
    expect(b.react(post, '👍'), isTrue);
    await until(() => d.reactionsOn(d.messages.firstWhere((m) => m.text == 'from the owner')).any((r) => r.emoji == '👍'), () => 'Dee never saw Bo\'s reaction', within: across);
    await until(() => atOwner.n >= 2, () => 'the owner\'s device had ${atOwner.n} of Bo\'s packets', within: across);
    await grace();
    for (final r in [d, y, o, a]) {
      expect(words(r), isNot(contains('a reader posts, to be kept')), reason: '${r.name}: the relay passed a reader\'s post on');
      expect(words(r), isNot(contains('a reader posts, not kept')), reason: '${r.name} shows a reader\'s post');
    }

    // Unmade, the admin is a reader too: the relay is told the newer admin list and refuses her posts.
    expect(await owner.circles.grantAdmin(owner.held(c), ana.id, on: false), isTrue);
    await until(() => !ana.held(c).manifest.granted(ana.id) && !dee.held(c).manifest.granted(ana.id), () => 'the grant is still held', within: across);
    await until(() => !a.mayWrite, () => 'Ana\'s app still offers the box', within: across);
    ana.forge(a, {'t': 'msg', 'id': 'e2e-unmade', 'x': 'an unmade admin posts', 'at': DateTime.now().millisecondsSinceEpoch, 'n': 'Ana'}, keep: true);
    expect(o.send('the owner, after'), isTrue);
    await heard(d, 'the owner, after');
    expect(a.react(a.messages.firstWhere((m) => m.text == 'from the owner'), '🔥'), isTrue);
    await until(() => d.reactionsOn(d.messages.firstWhere((m) => m.text == 'from the owner')).any((r) => r.emoji == '🔥'), () => 'Dee never saw Ana\'s reaction', within: across);
    await grace();
    expect(words(d), isNot(contains('an unmade admin posts')), reason: 'the relay still took her for a writer');

    // Someone who comes later is handed the posts and nothing else.
    final eli = await Person.up('nrt', 'Eli');
    eli.acceptInvite(owner.held(c), by: 'Owner');
    final e = await eli.chat(c, space: 'Announcements', wired: false, ro: eli.circles.readOnlyRoomFor(eli.held(c).channelOf(eli.space(c, 'Announcements'))));
    await until(() => words(e).toSet().containsAll({'from the owner', 'from an admin', 'the owner, after'}), () => 'Eli has ${words(e)}', within: across);
    await grace();
    expect(words(e).where((w) => w.contains('posts')), isEmpty, reason: 'only what the owner and admins said');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 5)));

  // Matt, 2026-12-10/11 (0f0de0e4): Comment writes in a thread and nowhere else; Send messages covers it. Written against
  // that build by name, so it runs where lib/voice/roles.dart has Perm.comment and is skipped on a build from before.
  test('a feed: a role with Comment alone writes under a post and not in the chat itself; the others\' apps drop what it writes there', () async {
    final comment = Perm.named('comment');
    if (comment == null) {
      markTestSkipped('this build has no comment permission (lib/voice/roles.dart before 0f0de0e4)');
      return;
    }
    final [owner, maya, sam] = await Person.all([('cdg', 'Owner'), ('waw', 'Maya'), ('tlv', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e feed circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);
    // Leaders post, members comment: Send messages taken off members, Comment given (the space's roster, signed by the
    // circle's owner, who owns its spaces).
    final member = o.roster.roleById(Role.member)!;
    expect(await o.saveRole(member.copyWith(perms: ({...member.perms}..remove(Perm.chat))..add(comment))), isTrue);
    await until(() => !m.mayWrite && !s.mayWrite, () => 'the roster hasn\'t reached them', within: across);
    final dm = m as dynamic;
    expect(dm.mayComment, isTrue);
    expect(o.send('Long BTC at 64k'), isTrue);
    final post = await heard(m, 'Long BTC at 64k');
    await heard(s, 'Long BTC at 64k');
    expect(m.send('Me too'), isFalse, reason: 'not in the chat itself');
    expect(m.send('In at 64.2k', thread: post.id), isTrue);
    expect(m.react(post, '🔥'), isTrue);
    await until(() => o.threadOf(post.id).any((x) => x.text == 'In at 64.2k') && s.threadOf(post.id).any((x) => x.text == 'In at 64.2k'), () => 'the comment didn\'t reach the others', within: across);
    // Her app holding a roster from before (or a changed one): what she writes in the chat goes out, and nobody shows it.
    m.roster = Roster.first(o.channel.owner, kind: o.channel.kind);
    expect(m.send('Pump it'), isTrue);
    expect(m.send('Out at 66k', thread: post.id), isTrue);
    await until(() => o.threadOf(post.id).any((x) => x.text == 'Out at 66k') && s.threadOf(post.id).any((x) => x.text == 'Out at 66k'), () => 'her second comment didn\'t reach the others', within: across);
    await grace();
    expect(o.timeline.map((x) => x.text), isNot(contains('Pump it')));
    expect(s.timeline.map((x) => x.text), isNot(contains('Pump it')));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

  test('kicked: their app leaves, the circle gets a key they aren\'t given, and nothing said after opens for them; back by the link, they read again', () async {
    final [owner, maya, sam] = await Person.all([('fra', 'Owner'), ('syd', 'Maya'), ('ewr', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e kick circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    await sam.inRoom(c);
    await until(() => owner.circles.roomOf(c)!.inboxes.length >= 2, () => 'inboxes ${owner.circles.roomOf(c)!.inboxes.keys}', within: across);
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);
    expect(o.send('before the kick'), isTrue);
    await heard(m, 'before the kick');
    await heard(s, 'before the kick');

    expect(await owner.circles.kickMember(owner.held(c), sam.id), isTrue);
    await took('Sam\'s app leaves', () => until(() => sam.holds(c) == null, () => 'Sam still holds it', within: across));
    expect(sam.circles.removedFrom.value, c.name);
    expect(owner.epoch(c), 1);
    await took('Maya takes the new key', () => until(() => maya.epoch(c) == 1, () => 'Maya holds ${maya.epoch(c)}', within: across));
    expect(sam.epoch(c), 0, reason: 'his keys went with the circle, and he is handed none');
    // Out of the members list once his app has left the circle's room (isOut: kicked, and not here since).
    await until(() => owner.circles.isOut(owner.held(c), sam.id), () => 'the owner still lists Sam', within: across);
    await until(() => maya.circles.systemNotesIn(maya.held(c)).any((n) => n.kind == SystemNoteKind.kicked && n.id == sam.id), () => 'Maya\'s system space doesn\'t say it', within: across);

    // His chat is still open (a changed app that stays): what is said now reaches his device and doesn't open.
    final atSam = sam.count(s.hubRoom, owner.id);
    expect(o.send('after the kick'), isTrue);
    await heard(m, 'after the kick');
    await until(() => atSam.n >= 1, () => 'nothing of the owner\'s reached Sam\'s device', within: across);
    await grace();
    expect(words(s), isNot(contains('after the kick')));

    // Back by the link: he came after the kick, so he stays, and is handed a key made after he came.
    sam.circles.removedFrom.value = null;
    sam.joinLink(owner.held(c).link);
    await sam.hasCircle(c, spaces: 2);
    await took('Sam, back, is handed a newer key', () => until(() => sam.epoch(c) >= 2, () => 'Sam holds ${sam.epoch(c)}, the owner ${owner.epoch(c)}', within: const Duration(seconds: 75)));
    expect(sam.holds(c), isNotNull, reason: 'kicked before he came back: he stays');
    expect(sam.circles.removedFrom.value, isNull);
    expect(o.send('after he came back'), isTrue);
    await heard(s, 'after he came back');
    await heard(m, 'after he came back');
    expect(owner.circles.isOut(owner.held(c), sam.id), isFalse);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 5)));

  test('banned: out and kept out; coming back by the link they are told so and leave again, and are handed no key', () async {
    final [owner, maya, sam] = await Person.all([('cdg', 'Owner'), ('sao', 'Maya'), ('bom', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e ban circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    await sam.inRoom(c);
    await until(() => owner.circles.roomOf(c)!.inboxes.length >= 2, () => 'inboxes ${owner.circles.roomOf(c)!.inboxes.keys}', within: across);
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);

    expect(await owner.circles.removeMember(owner.held(c), sam.id), isTrue);
    await took('Sam\'s app leaves', () => until(() => sam.holds(c) == null, () => 'Sam still holds it', within: across));
    expect(owner.held(c).manifest.removed, {sam.id});
    await until(() => maya.epoch(c) == 1, () => 'Maya holds ${maya.epoch(c)}', within: across);
    final atSam = sam.count(s.hubRoom, owner.id);
    expect(o.send('after the ban'), isTrue);
    await heard(m, 'after the ban');
    await until(() => atSam.n >= 1, () => 'nothing reached Sam\'s device', within: across);
    await grace();
    expect(words(s), isNot(contains('after the ban')));
    expect(m.present.containsKey(sam.id) ? m.present[sam.id] : null, anything);

    // Back by the link: told he is banned, and out again.
    sam.circles.removedFrom.value = null;
    sam.joinLink(owner.held(c).link);
    await took('banned, his app leaves again', () => until(() => sam.holds(c) == null && sam.circles.removedFrom.value != null, () => 'Sam holds ${sam.holds(c)?.name}', within: across));
    expect(sam.epoch(c), 0);

    // Let back, a while later: he may come in again, stays, and is handed the key.
    await grace(const Duration(seconds: 5));
    expect(await owner.circles.removeMember(owner.held(c), sam.id, back: true), isTrue);
    await until(() => !maya.held(c).manifest.removed.contains(sam.id), () => 'Maya still has him banned', within: across);
    await grace(const Duration(seconds: 5));
    final putOut = <String>[];
    void note() {
      if (sam.circles.removedFrom.value != null) putOut.add(sam.circles.removedFrom.value!);
    }

    sam.circles.removedFrom.value = null;
    sam.circles.removedFrom.addListener(note);
    addTearDown(() => sam.circles.removedFrom.removeListener(note));
    sam.joinLink(owner.held(c).link);
    await until(() => putOut.isNotEmpty || (sam.holds(c)?.manifest.isSigned ?? false), () => 'Sam holds ${sam.holds(c)?.manifest.version}', within: across);
    expect(putOut, isEmpty, reason: 'let back, his app was put out again (read the manifest that banned him)');
    await sam.hasCircle(c, spaces: 2);
    await until(() => sam.epoch(c) >= 1, () => 'Sam, let back, holds ${sam.epoch(c)}', within: const Duration(seconds: 75));
    expect(sam.holds(c), isNotNull);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 5)));

  // What the circle's room keeps is handed oldest first (relay/lib/hub.dart keptFor), so someone let back after a ban
  // who opens the link reads the manifest that banned him before the one that let him back. Whoever is online answers
  // his asking with the newest (CircleRoom 'sync?'); with nobody online the room's history is all there is.
  test('let back after a ban, he opens the link while nobody is online: the room\'s history alone keeps him in', () async {
    final [owner, maya, sam] = await Person.all([('lhr', 'Owner'), ('nrt', 'Maya'), ('mex', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e let back circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    await sam.inRoom(c);
    expect(await owner.circles.removeMember(owner.held(c), sam.id), isTrue);
    await until(() => sam.holds(c) == null, () => 'Sam still holds it', within: across);
    expect(await owner.circles.removeMember(owner.held(c), sam.id, back: true), isTrue);
    await until(() => !maya.held(c).manifest.removed.contains(sam.id), () => 'Maya still has him banned', within: across);
    final newest = owner.held(c).manifest.version;
    await owner.hub.stop();
    await maya.hub.stop();
    await grace(const Duration(seconds: 3));

    final putOut = <String>[];
    void note() {
      if (sam.circles.removedFrom.value != null) putOut.add(sam.circles.removedFrom.value!);
    }

    sam.circles.removedFrom.value = null;
    sam.circles.removedFrom.addListener(note);
    addTearDown(() => sam.circles.removedFrom.removeListener(note));
    sam.joinLink(owner.held(c).link);
    await took('Sam takes the newest manifest from the room\'s history', () => until(() => (sam.holds(c)?.manifest.version ?? 0) >= newest || putOut.isNotEmpty, () => 'Sam holds v${sam.holds(c)?.manifest.version}, newest v$newest', within: across));
    expect(putOut, isEmpty, reason: 'let back, his app read the old manifest that banned him and left');
    expect(sam.holds(c)?.manifest.removed, isNot(contains(sam.id)));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));
}
