// ignore_for_file: avoid_print
/// One account on two devices on two of Uplink's real relays, and a friend on a third (test/live/friends_live_kit.dart):
/// the copies of every direct message, the read marks and the catching up, by the account's own room
/// (lib/net/own_room.dart) and Friends (lib/friends/friends.dart), as test/dm_sync_relays_test.dart does on relays run
/// in memory. The phone measured New Jersey's relay nearest and the computer Toronto's (lib/net/auto_relay.dart); the
/// friend is in London.
///
///     UPLINK_LIVE=1 flutter test test/live/friends_own_devices_live_test.dart
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/notes_to_self.dart' show notesAddress;

import 'friends_live_kit.dart';
import 'live_kit.dart';

const _four = Timeout(Duration(minutes: 4));

void main() {
  setUpAll(friendsSetUpAll);

  /// The account's phone (ewr), friends with Ben (lhr) already; then its computer (yto), handed the phone's friends
  /// list as a computer is when it is linked (lib/friends/handover.dart). [history] false: the computer has had its
  /// history handed over already (as on a run after its first), so only what comes from now on is asked about.
  Future<({LiveFriend phone, LiveFriend desk, LiveFriend ben})> world({bool history = false}) async {
    final mine = NetCrypto.randomBytes(32);
    final phone = await LiveFriend.up(relay('ewr'), mine: mine, historyDone: true);
    final ben = await LiveFriend.up(relay('lhr'));
    await befriend(ben, phone);
    final desk = await LiveFriend.up(relay('yto'), keys: phone.keys, username: phone.username, mine: mine, list: phone.list, claim: false, historyDone: !history);
    await until(() => phone.own!.siblings && desk.own!.siblings, () => 'each never heard the account has the other: phone ${phone.own!.siblings}, desk ${desk.own!.siblings}', within: const Duration(seconds: 30));
    await until(() => desk.friends.isFriend('@${ben.username}'), () => 'the computer never took Ben as a friend');
    return (phone: phone, desk: desk, ben: ben);
  }

  String ben(LiveFriend b) => '@${b.username}';

  test('what Ben writes reaches both devices; what either device writes reaches Ben and shows on the other', () async {
    final w = await world();
    final t0 = DateTime.now();
    expect(await w.ben.friends.sendText('@${w.phone.username}', 'are you coming?'), isTrue, reason: w.ben.friends.lastRefusal);
    await until(() => w.phone.said(ben(w.ben)).contains(('are you coming?', false)) && w.desk.said(ben(w.ben)).contains(('are you coming?', false)),
        () => 'phone ${w.phone.said(ben(w.ben))}, computer ${w.desk.said(ben(w.ben))}');
    print('Ben→account: on both devices in ${DateTime.now().difference(t0).inMilliseconds} ms (direct to ${[for (final d in [w.phone, w.desk]) if (d.textsFrom(w.ben.id).isNotEmpty) d.relay.code]})');
    final t1 = DateTime.now();
    expect(await w.phone.friends.sendText(ben(w.ben), 'yes, from the phone'), isTrue, reason: w.phone.friends.lastRefusal);
    await until(() => w.desk.said(ben(w.ben)).contains(('yes, from the phone', true)), () => 'the phone\'s own message never showed on the computer: ${w.desk.said(ben(w.ben))}');
    print('phone→own computer copy: ${DateTime.now().difference(t1).inMilliseconds} ms');
    await until(() => w.ben.said('@${w.phone.username}').contains(('yes, from the phone', false)), () => 'never reached Ben');
    final t2 = DateTime.now();
    expect(await w.desk.friends.sendText(ben(w.ben), 'and from the computer'), isTrue, reason: w.desk.friends.lastRefusal);
    await until(() => w.phone.said(ben(w.ben)).contains(('and from the computer', true)), () => 'the computer\'s own message never showed on the phone: ${w.phone.said(ben(w.ben))}');
    print('computer→own phone copy: ${DateTime.now().difference(t2).inMilliseconds} ms');
    await until(() => w.ben.said('@${w.phone.username}').contains(('and from the computer', false)), () => 'never reached Ben');
    // Each message once, in the same order, on both devices.
    await until(() => w.phone.said(ben(w.ben)).length == 3 && w.desk.said(ben(w.ben)).length == 3, () => 'phone ${w.phone.said(ben(w.ben))}, computer ${w.desk.said(ben(w.ben))}');
    expect(w.desk.said(ben(w.ben)), w.phone.said(ben(w.ben)));
    // Each row Ben was sent is marked delivered on the device that sent it. The other device's copy says sent: only the
    // device that sent it hears Ben's answer (chats.dart textOut: "'sent' for a copy of what another device of the
    // account sent").
    bool delivered(LiveFriend d, String words) => d.rows(ben(w.ben)).any((r) => r.body == words && r.out && r.state == 'delivered');
    await until(() => delivered(w.phone, 'yes, from the phone') && delivered(w.desk, 'and from the computer'),
        () => 'phone ${[for (final r in w.phone.rows(ben(w.ben))) '${r.body}:${r.state}']}, computer ${[for (final r in w.desk.rows(ben(w.ben))) '${r.body}:${r.state}']}');
    print('copies of the other device\'s own: phone ${[for (final r in w.phone.rows(ben(w.ben))) if (r.out) r.state]}, computer ${[for (final r in w.desk.rows(ben(w.ben))) if (r.out) r.state]}');
  }, skip: unlessLive, timeout: _four);

  test('read on the phone, read on the computer: the read mark crosses to the other relay', () async {
    final w = await world();
    expect(await w.ben.friends.sendText('@${w.phone.username}', 'read me'), isTrue);
    await until(() => w.phone.said(ben(w.ben)).isNotEmpty && w.desk.said(ben(w.ben)).isNotEmpty, () => 'never on both devices');
    final onPhone = w.phone.chats.threadWith(ben(w.ben)), onDesk = w.desk.chats.threadWith(ben(w.ben));
    expect([onPhone.unread, onDesk.unread], [true, true]);
    final t0 = DateTime.now();
    w.phone.chats.markRead(onPhone.id);
    expect(onPhone.unread, isFalse);
    await until(() => !onDesk.unread && onDesk.readAt >= onPhone.readAt, () => 'the computer still shows it unread (read to ${onDesk.readAt}, the phone to ${onPhone.readAt})');
    print('read mark phone→computer: ${DateTime.now().difference(t0).inMilliseconds} ms');
  }, skip: unlessLive, timeout: _four);

  test('the computer closed meanwhile: what Ben and the phone said comes once it is open again, once each, and the two lists match', () async {
    final w = await world();
    expect(await w.ben.friends.sendText('@${w.phone.username}', 'one'), isTrue);
    await until(() => w.desk.said(ben(w.ben)).length == 1 && w.phone.said(ben(w.ben)).length == 1, () => 'the first never on both');
    await w.desk.close();
    expect(await w.ben.friends.sendText('@${w.phone.username}', 'two, while the computer was closed'), isTrue);
    await until(() => w.phone.said(ben(w.ben)).length == 2, () => 'the phone never had the second: ${w.phone.said(ben(w.ben))}');
    expect(await w.phone.friends.sendText(ben(w.ben), 'three, from the phone'), isTrue);
    await until(() => w.phone.said(ben(w.ben)).length == 3, () => 'the phone never kept its own');
    final t0 = DateTime.now();
    final desk = await LiveFriend.reopen(w.desk, relay('yto'));
    await until(() => desk.said(ben(w.ben)).length >= 3, () => 'the computer has ${desk.said(ben(w.ben))}', within: const Duration(seconds: 90));
    print('caught up ${DateTime.now().difference(t0).inMilliseconds} ms after the computer opened');
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(desk.said(ben(w.ben)), w.phone.said(ben(w.ben)), reason: 'each message once, in the same order');
    expect([for (final t in desk.chats.sorted()) t.address], [for (final t in w.phone.chats.sorted()) t.address]);
  }, skip: unlessLive, timeout: _four);

  test('three devices (New Jersey, Toronto, Frankfurt): the third, closed while the other two talked, has every message once it opens', () async {
    final w = await world();
    final laptop = await LiveFriend.up(relay('fra'), keys: w.phone.keys, username: w.phone.username, mine: w.phone.mine, list: w.phone.list, claim: false, historyDone: true);
    await until(() => laptop.own!.siblings && w.phone.own!.heard.length >= 2 && w.desk.own!.heard.length >= 2, () => 'the three never heard of each other: phone ${w.phone.own!.heard.length}, computer ${w.desk.own!.heard.length}, laptop ${laptop.own!.heard.length}', within: const Duration(seconds: 30));
    await laptop.close();
    expect(await w.ben.friends.sendText('@${w.phone.username}', 'one, from Ben'), isTrue);
    await until(() => w.phone.said(ben(w.ben)).length == 1 && w.desk.said(ben(w.ben)).length == 1, () => 'Ben\'s never on both open devices');
    // Each device of the account signs its own home record, and the newest is the account's: a relay takes what is
    // sent from another relay only where that names it (relay federation.dart, _speaksFor). Naming the signer's relay
    // alone, once Ben's relay held the computer's newer record, what the phone sent from its relay was refused (found
    // 2026-12-11, about a third of runs). Each record names the relays of the account's other devices too
    // (lib/net/homes.dart, Homes.others).
    String records() => '${w.phone.friends.lastRefusal}; records: phone ${w.phone.homes.mine?.n} ${w.phone.homes.mine?.h}, computer ${w.desk.homes.mine?.n} ${w.desk.homes.mine?.h}, laptop ${laptop.homes.mine?.n} ${laptop.homes.mine?.h}; Ben holds ${w.ben.buddies.byId(w.phone.id)?.home?['n']} ${w.ben.buddies.byId(w.phone.id)?.home?['h']}';
    expect(await w.phone.friends.sendText(ben(w.ben), 'two, from the phone'), isTrue, reason: records());
    expect(await w.desk.friends.sendText(ben(w.ben), 'three, from the computer'), isTrue, reason: '${w.desk.friends.lastRefusal}');
    await until(() => w.phone.said(ben(w.ben)).length == 3 && w.desk.said(ben(w.ben)).length == 3, () => 'phone ${w.phone.said(ben(w.ben))}, computer ${w.desk.said(ben(w.ben))}');
    final t0 = DateTime.now();
    final again = await LiveFriend.reopen(laptop, relay('fra'));
    await until(() => again.said(ben(w.ben)).length >= 3, () => 'the laptop has ${again.said(ben(w.ben))}', within: const Duration(seconds: 90));
    print('third device caught up ${DateTime.now().difference(t0).inMilliseconds} ms after it opened');
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(again.said(ben(w.ben)), w.phone.said(ben(w.ben)), reason: 'each message once, in the same order');
  }, skip: unlessLive, timeout: _four);

  test('Notes to self written on the computer show on the phone, on another relay', () async {
    final w = await world();
    final t0 = DateTime.now();
    expect(await w.desk.friends.sendText(notesAddress, 'buy milk'), isTrue);
    await until(() => w.phone.said(notesAddress).contains(('buy milk', true)), () => 'the note never reached the phone: ${w.phone.said(notesAddress)}');
    print('note computer→phone: ${DateTime.now().difference(t0).inMilliseconds} ms');
    expect(w.ben.said('@${w.phone.username}'), isEmpty, reason: 'a note goes to nobody else');
  }, skip: unlessLive, timeout: _four);

  test('a new device of the account, first opened after the talk: the phone hands it the conversation', () async {
    final mine = NetCrypto.randomBytes(32);
    final phone = await LiveFriend.up(relay('ewr'), mine: mine, historyDone: true);
    final ben = await LiveFriend.up(relay('lhr'));
    await befriend(ben, phone);
    for (final (who, words) in [(ben, 'from Ben, before'), (phone, 'from the phone, before'), (ben, 'and Ben again')]) {
      final to = who == ben ? '@${phone.username}' : '@${ben.username}';
      expect(await who.friends.sendText(to, words), isTrue);
      await until(() => phone.said('@${ben.username}').any((s) => s.$1 == words), () => 'the phone never kept "$words"');
    }
    final t0 = DateTime.now();
    // The computer is linked now: the friends list and nothing more (its history is the account's to hand over).
    final desk = await LiveFriend.up(relay('yto'), keys: phone.keys, username: phone.username, mine: mine, list: phone.list, claim: false, historyDone: false);
    await until(() => desk.said('@${ben.username}').length == 3, () => 'the computer has ${desk.said('@${ben.username}')}', within: const Duration(seconds: 120));
    print('history handed to the new computer in ${DateTime.now().difference(t0).inMilliseconds} ms');
    expect(desk.said('@${ben.username}'), phone.said('@${ben.username}'));
  }, skip: unlessLive, timeout: _four);
}
