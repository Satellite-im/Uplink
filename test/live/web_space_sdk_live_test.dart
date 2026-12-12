// A circle's space opened to websites (CircleSpace.web; Matt, 2026-12-12), on a relay: the app's people in it as the
// circle's, and a page's visitor with the SDK, holding the space's link alone. Each shows what the other writes, the page
// goes by the circle's bans, moderators and automod, and what is the circle's alone never reaches it. What else it keeps
// to, test/circle_keys_test.dart has.
//
//     UPLINK_SDK=<a checkout of uplink-sdk, npm ci run in js/> UPLINK_LIVE=1 flutter test test/live/web_space_sdk_live_test.dart
//
// UPLINK_TEST_HUB=ws://127.0.0.1:8811/hub runs it on a relay of your own instead of the box.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/automod/automod.dart';
import 'package:ghost_messaging/circles/claude_voice.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart' show MemoryFsStore;
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'live_kit.dart';

final _sdk = Platform.environment['UPLINK_SDK'] ?? '';
final _hub = Platform.environment['UPLINK_TEST_HUB'] ?? box.hub;

Future<HangoutRoom> _app(VoiceChannel channel, NetKeys keys, String name) async {
  final hub = HubCarrier(url: _hub, signer: KeysSigner(keys));
  addTearDown(hub.stop);
  unawaited(hub.start());
  await until(() => hub.state.value == CarrierState.up, () => hub.problem ?? hub.state.value.name);
  final room = HangoutRoom(channel: channel, route: HubVoiceRoute(hub), name: name, signer: KeysSigner(keys));
  addTearDown(room.close);
  await room.open();
  await until(() => room.reached, () => '$name never got into the room');
  return room;
}

void main() {
  openNetwork();

  test('a circle\'s space opened to websites: the app and a page with the SDK read each other, under the circle\'s bans, moderators and automod', () async {
    final ownerKeys = NetKeys.generate(), memberKeys = NetKeys.generate(), modKeys = NetKeys.generate(), out = NetKeys.generate();
    final made = VoiceChannel.make('Website', owner: NetCrypto.hex(ownerKeys.public), kind: SpaceKind.text);
    final space = VoiceChannel(seed: made.seed, name: made.name, owner: made.owner, kind: made.kind, circle: circleSeed, web: DateTime.now().millisecondsSinceEpoch);
    final owner = await _app(space, ownerKeys, 'Owner'), member = await _app(space, memberKeys, 'Member'), mod = await _app(space, modKeys, 'Moderator');
    for (final r in [owner, member, mod]) {
      r.moderates = (id) => id == ownerKeys.id || id == modKeys.id;
    }
    Future<void> mirror(HangoutRoom by, Set<String> removed, {String changedBy = ''}) =>
        by.mirrorToWeb(admins: {modKeys.id}, moderators: const {}, removed: removed, rules: const AutomodRules(level: AutomodLevel.strict), changedBy: changedBy);
    await mirror(owner, {out.id});

    final p = await Process.start('node', ['test/live/automod_sdk_peer.mjs', _sdk, owner.channel.link, _hub, 'Visitor']);
    addTearDown(p.kill);
    unawaited(p.stderr.transform(utf8.decoder).forEach(stderr.write));
    final lines = StreamIterator(p.stdout.transform(utf8.decoder).transform(const LineSplitter()));
    Future<Map<String, Object?>> answer() async {
      if (!await lines.moveNext().timeout(const Duration(seconds: 30))) fail('the page stopped');
      return (jsonDecode(lines.current) as Map).cast();
    }

    Future<Map<String, Object?>> say(Map<String, Object?> c) {
      p.stdin.writeln(jsonEncode(c));
      return answer();
    }

    Future<Map<String, Object?>> pageShows(bool Function(Map<String, Object?>) done, String why) async {
      final end = DateTime.now().add(const Duration(seconds: 20));
      for (var s = await say({'do': 'state'});; s = await say({'do': 'state'})) {
        if (done(s)) return s;
        if (DateTime.now().isAfter(end)) fail('$why: $s');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }

    await answer();
    expect((await say({'do': 'send', 'text': 'hello from the website'}))['error'], isNull);
    await until(() => owner.messages.any((m) => m.text == 'hello from the website') && member.messages.any((m) => m.text == 'hello from the website'), () => 'the app never showed the page\'s words');
    expect(member.send('hello from the app'), isTrue);
    await pageShows((s) => (s['texts'] as List).contains('hello from the app') && s['level'] == 'strict', 'the page never showed the app\'s words or took the circle\'s rules');

    // What a member takes back goes from the page.
    final mine = member.messages.firstWhere((m) => m.text == 'hello from the app');
    member.delete(mine);
    await pageShows((s) => !(s['shown'] as List).contains(mine.id), 'the page went on showing what was taken back');

    // A moderator of the circle's takes the visitor's words away: on the page too.
    final theirs = mod.messages.firstWhere((m) => m.text == 'hello from the website');
    expect(mod.canDelete(theirs), isTrue);
    expect(member.canDelete(theirs), isFalse);
    mod.delete(theirs);
    await pageShows((s) => !(s['shown'] as List).contains(theirs.id), 'the page went on showing what a moderator took away');

    // And puts the member out, with no owner about: a page hears no more of them.
    await until(() => mod.webRoster != null, () => 'the moderator never had the roster pages go by');
    await mirror(mod, {out.id, memberKeys.id}, changedBy: modKeys.id);
    expect(mod.webRoster!.banned, {out.id, memberKeys.id});
    await until(() => owner.webRoster?.banned.contains(memberKeys.id) ?? false, () => 'the owner never took the moderator\'s ban');
    await Future<void>.delayed(const Duration(seconds: 1));
    member.send('from someone put out');
    owner.send('from the owner');
    final after = await pageShows((s) => (s['texts'] as List).contains('from the owner'), 'the page never showed the owner\'s words');
    expect(after['texts'], isNot(contains('from someone put out')));

    // Claude's own connection, kept between its answers, hears that the space was closed as it is next asked.
    final claude = ClaudeVoice(secrets: MemoryFsStore(), hubFor: (signer) => HubCarrier(url: _hub, signer: signer));
    addTearDown(claude.stop);
    final open = (await claude.roomFor(space))!;
    expect(open.send('Claude, while it is open'), isTrue);
    await pageShows((s) => (s['texts'] as List).contains('Claude, while it is open'), 'the page never showed Claude\'s words');
    final closed = VoiceChannel(seed: space.seed, name: space.name, owner: space.owner, kind: space.kind, circle: space.circle, web: 0);
    owner.updateChannel(closed);
    final again = (await claude.roomFor(closed))!;
    expect(identical(again, open), isTrue);
    expect(again.send('Claude, once closed'), isTrue);
    owner.send('the owner, once closed');
    await until(() => owner.messages.any((m) => m.text == 'Claude, once closed'), () => 'the circle never had Claude\'s words');
    await Future<void>.delayed(const Duration(seconds: 2));
    final last = await say({'do': 'state'});
    expect(last['texts'], isNot(contains('Claude, once closed')));
    expect(last['texts'], isNot(contains('the owner, once closed')));
  }, skip: live && _sdk.isNotEmpty ? false : 'needs UPLINK_LIVE=1 and UPLINK_SDK', timeout: const Timeout(Duration(minutes: 3)));
}

final circleSeed = NetCrypto.hex(NetCrypto.randomBytes(32));
