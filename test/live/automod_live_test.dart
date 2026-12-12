// The automod (lib/automod/) end to end, on Uplink's real relays: people on three relays in one circle, each device
// reading what comes as the app does. Skipped unless UPLINK_LIVE=1 (test/live/README.md).
//
// Matt, 2026-12-11: "write E2E tests for automod and try to find ways to bypass it and make sure it's blocking
// anything hateful or racist, swearing is okay but not death threats etc ... though automods rules should be
// configurable per circle / admin dashboard".
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/automod/automod.dart';
import 'package:ghost_messaging/voice/hangout.dart';

import 'circles_live_kit.dart';
import 'live_kit.dart';

List<String> words(HangoutRoom r) => [for (final m in r.messages) m.text];

/// What a changed app sends as a message of [from]'s: past every check the app makes before sending.
Map<String, Object?> forged(Person from, String text) => {
      't': 'msg',
      ...HangoutMessage(id: 'forged-${DateTime.now().microsecondsSinceEpoch}', from: from.id, name: from.name, text: text, at: DateTime.now().millisecondsSinceEpoch).toJson(),
    };

void main() {
  setUpAll(openNetwork);

  test('slurs, hate and death threats are refused on the writer\'s device and hidden from everyone when a changed app sends them; abuse is held for the owner, let through, then seen; swearing passes', () async {
    final [owner, maya, sam] = await Person.all([('fra', 'Owner'), ('syd', 'Maya'), ('sea', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e automod circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);
    expect(m.automod.level, AutomodLevel.standard, reason: 'on unless the owner says otherwise');

    // Swearing on its own is let through, and so is care.
    expect(m.send('this is fucking great, holy shit'), isTrue);
    expect(m.send('please don\'t kill yourself, call 988'), isTrue);
    await heard(s, 'this is fucking great, holy shit');
    await heard(o, 'this is fucking great, holy shit');

    // Refused on Maya's own device, whatever way it is written.
    for (final bad in ['n1gg3r', 'you dirty k i k e', 'k\u200bi\u200bk\u200be', 'n.i.g.g.e.r', 'gas the jews!', 'kys!', '||kys||', 'i will kill you', 'imma kill u', 'hitler did nothing wrong']) {
      expect(m.send(bad), isFalse, reason: '"$bad" sent');
    }

    // Her changed app sends them anyway: every other device hides them, and shows the owner what was blocked.
    final blocked = ['n1gg3r', 'gas the jews', 'kill yourself', 'i\'m going to kill you'];
    for (final bad in blocked) {
      maya.forge(m, forged(maya, bad));
    }
    // Targeted abuse is held for a moderator.
    expect(m.send('you are a stupid bitch'), isTrue, reason: 'held, so sent');
    expect(m.heldOwn, isNotEmpty, reason: 'her own held message marked held for her');
    expect(m.send('Maya, after'), isTrue);
    await heard(s, 'Maya, after');
    await heard(o, 'Maya, after');
    await grace();
    for (final r in [o, s]) {
      for (final bad in [...blocked, 'you are a stupid bitch']) {
        expect(words(r), isNot(contains(bad)), reason: '${r.name} was shown "$bad"');
      }
    }
    expect(s.reviewable, isEmpty, reason: 'Sam moderates nothing');
    final held = {for (final h in o.reviewable) h.message.text: h.verdict.action};
    for (final bad in blocked) {
      expect(held[bad], AutomodAction.block, reason: 'the owner is shown "$bad" as blocked');
    }
    expect(held['you are a stupid bitch'], AutomodAction.hold);

    // The owner lets the held one through: everyone sees it, and Maya's mark goes.
    expect(await o.approve(o.reviewable.firstWhere((h) => h.message.text == 'you are a stupid bitch')), isTrue);
    await heard(s, 'you are a stupid bitch');
    await until(() => m.heldOwn.isEmpty, () => 'Maya\'s message still marked held', within: across);

    // Someone named with hate is shown as a stand-in to everyone.
    final troll = await Person.up('ams', 'SiegHeil88');
    troll.acceptInvite(owner.held(c), by: 'Owner');
    final t = await troll.chat(c);
    expect(t.send('hello all'), isTrue);
    final hi = await heard(s, 'hello all');
    expect(hi.name, 'Member ${troll.id.substring(0, 4)}');
    expect((await heard(o, 'hello all')).name, isNot(contains('Heil')));
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 5)));

  test('the owner sets the circle\'s automod by kind; members on other relays take it, and their changed apps can\'t get past it', () async {
    final [owner, maya, sam] = await Person.all([('ewr', 'Owner'), ('nrt', 'Maya'), ('jnb', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e automod kinds circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);

    // A family circle: swearing blocked, threats blocked, abuse let through (the owner's choice), its own word held.
    final rules = AutomodRules.defaults.withKind('profanity', AutomodAction.block).withKind('harassment', AutomodAction.allow).copyWith(hold: ['spoilers']);
    expect(await owner.circles.setAutomod(owner.held(c), rules), isTrue);
    expect(await maya.circles.setAutomod(maya.held(c), AutomodRules.defaults), isFalse, reason: 'a member may not change it');
    await until(() => m.automod == rules && s.automod == rules, () => 'the rules never reached everyone: ${m.automod} ${s.automod}', within: across);

    expect(m.send('what the fuck'), isFalse, reason: 'swearing blocked here');
    expect(m.send('you are a stupid bitch'), isTrue);
    await heard(s, 'you are a stupid bitch');
    expect(m.send('spoilers: he dies'), isTrue, reason: 'held, so sent');
    maya.forge(m, forged(maya, 'holy shit'));
    expect(m.send('Maya, after'), isTrue);
    await heard(s, 'Maya, after');
    await heard(o, 'Maya, after');
    await grace();
    expect(words(s), isNot(contains('holy shit')));
    expect(words(s), isNot(contains('spoilers: he dies')));
    final held = {for (final h in o.reviewable) h.message.text: h.verdict.action};
    expect(held['holy shit'], AutomodAction.block);
    expect(held['spoilers: he dies'], AutomodAction.hold);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));
}
