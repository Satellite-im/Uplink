// ignore_for_file: avoid_print
/// Friends and direct messages across Uplink's real relays (test/live/friends_live_kit.dart): new identities, each on
/// a relay of its own, becoming friends by username and writing to each other with the app's own Buddies and Friends,
/// sealed with forward secrecy and post-quantum on, as the app seals.
///
///     UPLINK_LIVE=1 flutter test test/live/friends_dm_live_test.dart
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/add_link.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/friends.dart';
import 'package:ghost_messaging/games/game_activity.dart';
import 'package:ghost_messaging/me/me.dart' show MeError;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/typing.dart';

import 'friends_live_kit.dart';
import 'live_kit.dart';

const _three = Timeout(Duration(minutes: 3));

void main() {
  setUpAll(friendsSetUpAll);

  /// [from] writes [words] to [to] by Friends.sendText, as the conversation's Send does; how long until [to]'s store
  /// holds it, and until [from]'s row for it says delivered.
  Future<({int there, int delivered})> write(LiveFriend from, LiveFriend to, String words) async {
    final t0 = DateTime.now();
    expect(await from.friends.sendText('@${to.username}', words), isTrue, reason: 'no route took it: ${from.friends.lastRefusal}');
    await until(() => to.said('@${from.username}').contains((words, false)), () => '"$words" never reached ${to.relay.code}');
    final there = DateTime.now().difference(t0).inMilliseconds;
    await until(() => from.rows('@${to.username}').any((r) => r.body == words && r.state == 'delivered'), () => '"$words" never marked delivered in ${from.relay.code}: ${[for (final r in from.rows('@${to.username}')) '${r.body}:${r.state}']}');
    final delivered = DateTime.now().difference(t0).inMilliseconds;
    final shown = words.length > 40 ? '${words.substring(0, 40)}… (${words.length} chars)' : words;
    print('"$shown" ${from.relay.code}→${to.relay.code}: there in $there ms, delivered mark back in $delivered ms');
    return (there: there, delivered: delivered);
  }

  test('two installs on two relays (Sydney, London) become friends by username, write both ways, and each row is marked delivered', () async {
    final a = await LiveFriend.up(relay('syd'));
    final b = await LiveFriend.up(relay('lhr'));
    await befriend(a, b);
    // Each holds the other as a friend under their username, with the other's own home record naming the other's relay
    // (told as they became friends, docs/OPEN_NETWORK.md section 4).
    await until(() => a.buddyNamed(b.username)?.homeHost == b.relay.host && b.buddyNamed(a.username)?.homeHost == a.relay.host,
        () => 'home records: ${a.buddyNamed(b.username)?.homeHost} / ${b.buddyNamed(a.username)?.homeHost}');
    expect([a.buddies.friends.single.id, b.buddies.friends.single.id], [b.id, a.id]);
    final one = await write(a, b, 'hello from Sydney');
    final two = await write(b, a, 'hello from London');
    expect(a.said('@${b.username}'), [('hello from Sydney', true), ('hello from London', false)]);
    expect(b.said('@${a.username}'), [('hello from Sydney', false), ('hello from London', true)]);
    expect([a.friends.unanswered, b.friends.unanswered], [0, 0], reason: 'nothing left to send again');
    expect([one.there, two.there], everyElement(lessThan(10000)), reason: 'each across the world in under ten seconds');
  }, skip: unlessLive, timeout: _three);

  test('both ask each other at once (New Jersey, Frankfurt): friends, once each', () async {
    final a = await LiveFriend.up(relay('ewr'));
    final b = await LiveFriend.up(relay('fra'));
    await Future.wait([a.buddies.add(b.username), b.buddies.add(a.username)]);
    await until(() => a.buddies.byId(b.id)?.state == 'yes' && b.buddies.byId(a.id)?.state == 'yes', () => 'states: ${a.buddies.byId(b.id)?.state} / ${b.buddies.byId(a.id)?.state}; packets from the other that reached each: ${a.rawFrom[b.id] ?? 0} / ${b.rawFrom[a.id] ?? 0}, greetings the switchboards passed on: ${a.hellos.length} / ${b.hellos.length}', within: const Duration(seconds: 60));
    expect([a.buddies.all.length, b.buddies.all.length], [1, 1]);
    await until(() => a.friends.isFriend('@${b.username}') && b.friends.isFriend('@${a.username}'), () => 'Friends never took them as friends');
    await write(a, b, 'we asked at once');
  }, skip: unlessLive, timeout: _three);

  test('a request declined (Seattle, Tokyo): neither keeps the other, and the asker can ask again', () async {
    final a = await LiveFriend.up(relay('sea'));
    final b = await LiveFriend.up(relay('nrt'));
    await a.buddies.add(b.username);
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request never reached Tokyo');
    expect(a.buddies.asked.single.id, b.id);
    final before = a.rawFrom[b.id] ?? 0;
    await b.buddies.decline(b.buddies.requests.single);
    expect(b.buddies.all, isEmpty);
    await until(() => a.buddies.all.isEmpty, () => 'the no never reached Seattle: ${a.buddies.all.map((x) => x.state)}; packets from Tokyo since: ${(a.rawFrom[b.id] ?? 0) - before}; Tokyo holds a key to seal it with: ${b.byId(a.id) != null}');
    expect(a.friends.isFriend('@${b.username}'), isFalse);
    expect(await a.friends.sendText('@${b.username}', 'not a friend'), isFalse, reason: 'words go to friends only');
    // Asked again: a request again.
    await a.buddies.add(b.username);
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the second request never reached Tokyo');
  }, skip: unlessLive, timeout: _three);

  test('a declined request is not asked again by itself (Seattle, Tokyo): the asker\'s periodic re-ask brings no new request', () async {
    final a = await LiveFriend.up(relay('sea'));
    final b = await LiveFriend.up(relay('nrt'));
    await a.buddies.add(b.username);
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request never reached Tokyo');
    await b.buddies.decline(b.buddies.requests.single);
    expect(b.buddies.all, isEmpty);
    // What Seattle's app does by itself a little after it starts and every five minutes for two weeks (Buddies.askAgain,
    // askEvery): each request with no answer is sent again.
    final hellos = b.hellos.length;
    await a.buddies.askAgain();
    await until(() => b.hellos.length > hellos || a.buddies.all.isEmpty, () => 'neither the no reached Seattle nor did a re-ask reach Tokyo');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(b.buddies.requests, isEmpty, reason: 'declined once, the request came back by itself: Seattle never heard the no and asked again');
  }, skip: unlessLive, timeout: _three);

  test('a friend request to someone away waits at their relay (Singapore, Amsterdam), and is there when they come back', () async {
    final a = await LiveFriend.up(relay('sgp'));
    final b = await LiveFriend.up(relay('ams'));
    await b.away();
    await a.buddies.add(b.username);
    final t0 = DateTime.now();
    await b.back();
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request never came to Amsterdam');
    print('held request there ${DateTime.now().difference(t0).inMilliseconds} ms after Amsterdam came back');
    await b.buddies.accept(b.buddies.requests.single);
    await until(() => a.buddies.byId(b.id)?.state == 'yes', () => 'the yes never reached Singapore');
  }, skip: unlessLive, timeout: _three);

  test('a name looked up, and one typed in full as name@relay (Paris, Seoul): someone, yourself, nobody; the full form is the same person by plain username', () async {
    final a = await LiveFriend.up(relay('cdg'));
    final b = await LiveFriend.up(relay('icn'));
    expect(await a.buddies.lookup(b.username), BuddyLookup.someone);
    expect(await a.buddies.lookup(a.username), BuddyLookup.you);
    expect(await a.buddies.lookup(testUsername()), BuddyLookup.nobody);
    // On Uplink's official relays a username is the same person on every one of them: name@relay is them, kept by name.
    final added = await a.buddies.add('${b.username}@${b.relay.host}');
    expect([added.id, added.username], [b.id, b.username]);
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request never reached Seoul');
    await b.buddies.accept(b.buddies.requests.single);
    await until(() => a.buddies.byId(b.id)?.state == 'yes', () => 'the yes never reached Paris');
    await until(() => a.friends.isFriend('@${b.username}'), () => 'Friends never took them as a friend');
    await write(a, b, 'found you by name@relay');
  }, skip: unlessLive, timeout: _three);

  test('an add-me link (Amsterdam, Mexico City): taken where the relay\'s answer is the key the link names; one naming another key sends nothing', () async {
    final a = await LiveFriend.up(relay('ams'));
    final b = await LiveFriend.up(relay('mex'));
    // A link naming someone else's key for B's username: the relay's answer is refused, and nothing is sent.
    final wrong = addMeLink(b.username, id: NetKeys.generate().id);
    await expectLater(a.buddies.add(addLinkUsername(wrong)!, keyPrefix: addLinkKey(wrong)), throwsA(isA<MeError>()));
    expect(a.buddies.all, isEmpty);
    // B's own link: a request.
    final link = addMeLink(b.username, id: b.id);
    expect(addLinkUsername(link), b.username);
    final added = await a.buddies.add(addLinkUsername(link)!, keyPrefix: addLinkKey(link));
    expect(added.id, b.id);
    await until(() => b.buddies.requests.any((r) => r.id == a.id), () => 'the request never reached Mexico City');
    expect(b.hellos.where((h) => h.from == a.id), hasLength(1), reason: 'the refused link sent nothing');
  }, skip: unlessLive, timeout: _three);

  test('a friend removed (São Paulo, Stockholm): both let go, and words are no longer sent to them', () async {
    final a = await LiveFriend.up(relay('sao'));
    final b = await LiveFriend.up(relay('sto'));
    await befriend(a, b);
    await write(a, b, 'before');
    await a.buddies.remove(a.buddies.friends.single);
    expect(a.buddies.all, isEmpty);
    await until(() => b.buddies.all.isEmpty, () => 'the end never reached Stockholm: ${b.buddies.all.map((x) => x.state)}');
    await until(() => !a.friends.isFriend('@${b.username}') && !b.friends.isFriend('@${a.username}'), () => 'Friends still takes them as friends');
    expect(await a.friends.sendText('@${b.username}', 'after'), isFalse);
    expect(await b.friends.sendText('@${a.username}', 'after'), isFalse);
    // The conversation stays where it was.
    expect(b.said('@${a.username}'), [('before', false)]);
  }, skip: unlessLive, timeout: _three);

  test('blocked (Mumbai, Stockholm): no longer friends, and a new request and sealed words from them are dropped', () async {
    final a = await LiveFriend.up(relay('bom'));
    final b = await LiveFriend.up(relay('sto'));
    await befriend(a, b);
    await b.buddies.block(a.id, username: a.username);
    expect(b.buddies.blocked.single.id, a.id);
    await until(() => a.buddies.all.isEmpty, () => 'the end never reached Mumbai: ${a.buddies.all.map((x) => x.state)}');
    // A asks again, and writes sealed as a friend would (its app holds them asked, so it holds a key for them).
    final hellos = b.hellos.length;
    await a.buddies.add(b.username);
    await until(() => b.hellos.length > hellos, () => 'the second request never reached Stockholm\'s switchboard');
    final peer = a.byId(b.id)!;
    final d = await a.board.send(peer, Envelope(kind: 'text', body: {'t': 'let me in'}), only: const {'hub'});
    expect(d.sent, isTrue, reason: '${d.tried}');
    // Nothing comes back for either (a blocked request is not answered, sealed words for a key not held can't be
    // opened): a while for both to have reached Stockholm.
    await Future<void>.delayed(const Duration(seconds: 5));
    expect(b.buddies.requests, isEmpty, reason: 'a blocked person\'s request is dropped');
    expect(b.buddies.blocked.single.id, a.id);
    expect(b.said('@${a.username}'), isEmpty);
  }, skip: unlessLive, timeout: _three);

  test('held while away (Paris, Seoul): the friend\'s app is away, the words wait at their relay, and come once it is back; the row then says delivered', () async {
    final a = await LiveFriend.up(relay('cdg'));
    final b = await LiveFriend.up(relay('icn'));
    await befriend(a, b);
    await b.away();
    expect(await a.friends.sendText('@${b.username}', 'while you were out'), isTrue, reason: a.friends.lastRefusal);
    expect(await a.friends.sendText('@${b.username}', 'and this'), isTrue);
    await Future<void>.delayed(const Duration(seconds: 3));
    expect([for (final r in a.rows('@${b.username}')) r.state], ['sent', 'sent'], reason: 'taken by the relays, not answered');
    expect(b.said('@${a.username}'), isEmpty);
    final t0 = DateTime.now();
    await b.back();
    await until(() => b.said('@${a.username}').length == 2, () => 'what was held never came: ${b.said('@${a.username}')}');
    print('held: both there ${DateTime.now().difference(t0).inMilliseconds} ms after Seoul came back');
    await until(() => a.rows('@${b.username}').every((r) => r.state == 'delivered'), () => 'never marked delivered: ${[for (final r in a.rows('@${b.username}')) r.state]}');
    print('held: delivered marks back in Paris ${DateTime.now().difference(t0).inMilliseconds} ms after');
    expect(b.said('@${a.username}'), [('while you were out', false), ('and this', false)]);
    // The sender's next try (Friends sends what is unanswered again) never makes a second copy.
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(b.said('@${a.username}'), hasLength(2));
  }, skip: unlessLive, timeout: _three);

  test('held while closed, opened next on another relay (Toronto, then Amsterdam rather than Warsaw): the words still come', () async {
    final a = await LiveFriend.up(relay('yto'));
    var b = await LiveFriend.up(relay('waw'));
    await befriend(a, b);
    await write(a, b, 'first');
    await b.close();
    expect(await a.friends.sendText('@${b.username}', 'written while you were closed'), isTrue, reason: a.friends.lastRefusal);
    final t0 = DateTime.now();
    b = await LiveFriend.reopen(b, relay('ams'));
    await until(() => b.said('@${a.username}').contains(('written while you were closed', false)), () => 'never came on Amsterdam: ${b.said('@${a.username}')}; Toronto still sends it again: ${a.friends.unanswered}', within: const Duration(minutes: 4));
    print('opened elsewhere: there ${DateTime.now().difference(t0).inMilliseconds} ms after it opened on ams');
    await until(() => a.rows('@${b.username}').every((r) => r.state == 'delivered'), () => 'never marked delivered: ${[for (final r in a.rows('@${b.username}')) r.state]}');
    expect(b.said('@${a.username}'), [('first', false), ('written while you were closed', false)]);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 6)));

  test('typing (Frankfurt, Singapore): shown to a friend on another relay who is here, and its stop too', () async {
    final a = await LiveFriend.up(relay('fra'));
    final b = await LiveFriend.up(relay('sgp'));
    await befriend(a, b);
    // Friends sends typing only to someone the hub says is here (Net.presenceOfId), as it watches each friend.
    await until(() => a.hub.here.value.contains(b.id), () => 'Frankfurt never saw Singapore here: ${a.hub.here.value}', within: const Duration(seconds: 30));
    final was = Friends.hereNow;
    Friends.hereNow = (id) => a.hub.here.value.contains(id);
    addTearDown(() => Friends.hereNow = was);
    final chat = Typing.friendChat('@${a.username}');
    final t0 = DateTime.now();
    await a.friends.sendTyping('@${b.username}', true);
    await until(() => Typing.instance.inChat(chat).contains(a.id), () => 'typing never shown in Singapore');
    print('typing fra→sgp: ${DateTime.now().difference(t0).inMilliseconds} ms');
    await a.friends.sendTyping('@${b.username}', false);
    await until(() => !Typing.instance.inChat(chat).contains(a.id), () => 'typing never stopped in Singapore');
    // Nothing of it is kept: no row, and nothing to send again.
    expect([b.said('@${a.username}'), a.friends.unanswered], [isEmpty, 0]);
  }, skip: unlessLive, timeout: _three);

  test('twenty in a row each way at once (Tokyo, Santiago): every one once, in the order written, all delivered', () async {
    final a = await LiveFriend.up(relay('nrt'));
    final b = await LiveFriend.up(relay('scl'));
    await befriend(a, b);
    final t0 = DateTime.now();
    Future<void> burst(LiveFriend from, LiveFriend to) async {
      for (var i = 0; i < 20; i++) {
        expect(await from.friends.sendText('@${to.username}', '${from.relay.code} $i'), isTrue);
      }
    }

    await Future.wait([burst(a, b), burst(b, a)]);
    bool all(LiveFriend x, LiveFriend from) => x.said('@${from.username}').where((s) => !s.$2).length == 20;
    await until(() => all(a, b) && all(b, a), () => 'Tokyo has ${a.said('@${b.username}').where((s) => !s.$2).length}, Santiago ${b.said('@${a.username}').where((s) => !s.$2).length}', within: const Duration(seconds: 90));
    print('40 messages crossed in ${DateTime.now().difference(t0).inMilliseconds} ms');
    await until(() => a.friends.unanswered == 0 && b.friends.unanswered == 0, () => 'unanswered: ${a.friends.unanswered} / ${b.friends.unanswered}', within: const Duration(seconds: 90));
    print('and all delivered in ${DateTime.now().difference(t0).inMilliseconds} ms');
    expect([for (final s in b.said('@${a.username}')) if (!s.$2) s.$1], [for (var i = 0; i < 20; i++) 'nrt $i']);
    expect([for (final s in a.said('@${b.username}')) if (!s.$2) s.$1], [for (var i = 0; i < 20; i++) 'scl $i']);
    expect([for (final s in a.said('@${b.username}')) if (s.$2) s.$1], [for (var i = 0; i < 20; i++) 'nrt $i']);
  }, skip: unlessLive, timeout: _three);

  test('long and unusual words (Madrid, Tel Aviv): 20 KB, emoji, right to left and new lines cross whole', () async {
    final a = await LiveFriend.up(relay('mad'));
    final b = await LiveFriend.up(relay('tlv'));
    await befriend(a, b);
    final long = List.generate(3000, (i) => 'word${i % 97} ').join();
    expect(utf8.encode(long).length, greaterThan(20000));
    await write(a, b, long);
    await write(b, a, 'שלום 👋🏽 مرحبا\nsecond line\t“quoted” — ✓');
    expect(b.said('@${a.username}').first.$1, long);
  }, skip: unlessLive, timeout: _three);

  test('sent again under the same name, as when an answer is lost (Mexico City, Warsaw): kept once', () async {
    final a = await LiveFriend.up(relay('mex'));
    final b = await LiveFriend.up(relay('waw'));
    await befriend(a, b);
    final e = Envelope(kind: 'text', body: {'t': 'only once'});
    final peer = a.byId(b.id)!;
    final first = await a.board.send(peer, e, only: const {'hub'});
    expect(first.sent, isTrue, reason: '${first.tried}');
    await until(() => b.said('@${a.username}').isNotEmpty, () => 'never came');
    final again = await a.board.send(peer, Envelope(id: e.id, kind: e.kind, body: e.body, at: e.at), only: const {'hub'});
    expect(again.sent, isTrue);
    await until(() => a.acks.containsKey(e.id), () => 'never answered');
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(b.said('@${a.username}'), [('only once', false)]);
    expect(b.heard.where((h) => h.envelope.id == e.id), hasLength(1), reason: 'the switchboard hands a name over once');
  }, skip: unlessLive, timeout: _three);

  test('what a friend is playing (Stockholm, Mumbai): told, and its stop', () async {
    final a = await LiveFriend.up(relay('sto'));
    final b = await LiveFriend.up(relay('bom'));
    await befriend(a, b);
    await a.buddies.sayActivity(GameActivity('Live Test Game', DateTime.now()));
    await until(() => GameActivities.instance.of(a.id)?.name == 'Live Test Game', () => 'never heard in Mumbai');
    await a.buddies.sayActivity(null);
    await until(() => GameActivities.instance.of(a.id) == null, () => 'the stop never heard in Mumbai');
  }, skip: unlessLive, timeout: _three);

  test('a changed name and a vouch (London, Sydney): told to a friend on another relay', () async {
    final a = await LiveFriend.up(relay('lhr'));
    final b = await LiveFriend.up(relay('syd'));
    await befriend(a, b);
    a.displayName = 'Ada Live';
    await a.buddies.shareProfile();
    await until(() => b.buddyNamed(a.username)?.name == 'Ada Live', () => 'the new name never reached Sydney: ${b.buddyNamed(a.username)?.name}');
    // A vouches that B is who they say (GMFB-33): B's app counts it.
    await a.buddies.vouch(a.buddies.friends.single);
    expect(a.buddies.vouchedFor(a.buddies.friends.single), isTrue);
    await until(() => b.buddies.vouchersOf(null).any((v) => v.id == a.id), () => 'the vouch never counted in Sydney: ${b.buddies.vouchersOf(null).map((v) => v.username)}');
    // And taken back.
    await a.buddies.vouch(a.buddies.friends.single, on: false);
    await until(() => b.buddies.vouchersOf(null).isEmpty, () => 'the vouch taken back never reached Sydney');
  }, skip: unlessLive, timeout: _three);
}
