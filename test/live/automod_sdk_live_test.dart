// The app and the SDK in one space on a relay: what either writes, changes or takes away, the other shows so; what either
// lets through the automod, the other shows; and the rules either sets, the other takes. An approval signs the SHA-256 of
// what the automod read of a message (automodTextOf here, automodText there), so the two must read every kind of message
// alike; and each signs what it says in a form of its own (lib/voice/space_seals.dart), which the other must not drop.
//
//     UPLINK_SDK=<a checkout of uplink-sdk, npm ci run in js/> UPLINK_LIVE=1 flutter test test/live/automod_sdk_live_test.dart
//
// UPLINK_TEST_HUB=ws://127.0.0.1:8811/hub runs it on a relay of your own instead of the box.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/automod/automod.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'live_kit.dart';

final _sdk = Platform.environment['UPLINK_SDK'] ?? '';
final _hub = Platform.environment['UPLINK_TEST_HUB'] ?? box.hub;

/// Someone in the space with the app.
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

/// Someone in it with the SDK (automod_sdk_peer.mjs).
class _Peer {
  _Peer._(this._p, this._lines);
  final Process _p;
  final StreamIterator<String> _lines;

  static Future<_Peer> open(VoiceChannel channel, String name) async {
    final p = await Process.start('node', ['test/live/automod_sdk_peer.mjs', _sdk, channel.link, _hub, name]);
    addTearDown(p.kill);
    unawaited(p.stderr.transform(utf8.decoder).forEach(stderr.write));
    final peer = _Peer._(p, StreamIterator(p.stdout.transform(utf8.decoder).transform(const LineSplitter())));
    peer.id = (await peer._answer())['id'] as String;
    return peer;
  }

  late final String id;

  Future<Map<String, Object?>> _answer() async {
    if (!await _lines.moveNext().timeout(const Duration(seconds: 30))) fail('the SDK\'s side stopped');
    return (jsonDecode(_lines.current) as Map).cast();
  }

  Future<Map<String, Object?>> say(Map<String, Object?> command) async {
    _p.stdin.writeln(jsonEncode(command));
    final a = await _answer();
    expect(a['error'], isNull);
    return a;
  }

  Future<void> until(bool Function(Map<String, Object?> state) done, String why) async {
    final end = DateTime.now().add(const Duration(seconds: 20));
    for (var s = await say({'do': 'state'}); !done(s); s = await say({'do': 'state'})) {
      if (DateTime.now().isAfter(end)) fail('$why: $s');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}

void main() {
  openNetwork();

  test('what either writes, changes or takes away the other shows so; what either lets through too; either\'s rules hold in both', () async {
    final ownerKeys = NetKeys.generate();
    final channel = VoiceChannel.make('automod live test', owner: NetCrypto.hex(ownerKeys.public), kind: SpaceKind.text);
    final owner = await _app(channel, ownerKeys, 'Owner'), member = await _app(channel, NetKeys.generate(), 'Member');
    final writer = await _Peer.open(channel, 'Writer'), reader = await _Peer.open(channel, 'Reader');
    const abuse = 'you are a stupid bitch';

    // Words, then cards: one with no words of its own, a fact with no name, buttons; one that is only its kind.
    for (final (what, send) in [
      ('words', {'text': abuse}),
      ('a card', {
        'text': abuse,
        'embeds': [
          {
            'kind': 'trade',
            'title': 'BTC long',
            'fields': [{'name': 'Entry', 'value': '61,200'}, {'name': '', 'value': '3x'}],
            'actions': [{'label': 'Open', 'link': 'https://example.com/t/1'}, {'label': 'Copy', 'id': 'copy'}],
          },
          {'kind': 'order', 'link': 'https://example.com/o/1'},
        ],
      }),
    ]) {
      final id = (await writer.say({'do': 'send', ...send}))['sent'] as String;
      await until(() => owner.reviewable.any((h) => h.message.id == id), () => 'the app never held $what');
      await reader.until((s) => (s['held'] as List).contains(id), 'the SDK never held $what');
      expect(member.messages.where((m) => m.id == id), isEmpty);
      expect(await owner.approve(owner.reviewable.singleWhere((h) => h.message.id == id)), isTrue);
      await until(() => member.messages.any((m) => m.id == id), () => 'the app\'s member was never shown $what');
      await reader.until((s) => (s['shown'] as List).contains(id), 'the SDK didn\'t take the app\'s approval of $what');
    }

    // The other way: the SDK's reader a moderator, letting through what the app's member wrote.
    expect(await owner.setRole(reader.id, Role.moderator), isTrue);
    await reader.until((s) => s['role'] == Role.moderator, 'the SDK never took the role');
    final other = await _app(channel, NetKeys.generate(), 'Other');
    for (final (what, send) in [
      ('words', () => member.send(abuse)),
      ('a poll', () => member.sendPoll('who is it?', const PollSpec(options: ['nobody', abuse]))),
    ]) {
      expect(send(), isTrue);
      final id = member.messages.last.id;
      await reader.until((s) => (s['held'] as List).contains(id), 'the SDK never held $what');
      await until(() => other.heldMessages.any((h) => h.message.id == id), () => 'the app never held $what');
      await reader.say({'do': 'approve', 'id': id});
      await until(() => other.messages.any((m) => m.id == id), () => 'the app didn\'t take the SDK\'s approval of $what');
    }

    // Each changes and takes away their own, and the other shows it so. Both sign these, each in a form of their own.
    final fromSdk = (await writer.say({'do': 'send', 'text': 'good morning'}))['sent'] as String;
    await until(() => member.messages.any((m) => m.id == fromSdk), () => 'the app never showed the SDK\'s message');
    await writer.say({'do': 'edit', 'id': fromSdk, 'text': 'good morning, all'});
    await until(() => member.messages.any((m) => m.id == fromSdk && m.text == 'good morning, all'), () => 'the app didn\'t take the SDK\'s edit');
    await writer.say({'do': 'delete', 'id': fromSdk});
    await until(() => !member.messages.any((m) => m.id == fromSdk), () => 'the app didn\'t take the SDK\'s deletion');
    expect(member.send('good evening'), isTrue);
    final fromApp = member.messages.last;
    await writer.until((s) => (s['shown'] as List).contains(fromApp.id), 'the SDK never showed the app\'s message');
    expect(member.edit(fromApp, 'good evening, all'), isTrue);
    await writer.until((s) => (s['texts'] as List).contains('good evening, all'), 'the SDK didn\'t take the app\'s edit');
    member.delete(fromApp);
    await writer.until((s) => !(s['shown'] as List).contains(fromApp.id), 'the SDK didn\'t take the app\'s deletion');

    // And a moderator takes away what someone on the other side wrote: the SDK's here, then the owner in the app.
    expect(member.send('to be taken away'), isTrue);
    final moderated = member.messages.last.id;
    await reader.until((s) => (s['shown'] as List).contains(moderated), 'the SDK\'s moderator never saw it');
    await reader.say({'do': 'delete', 'id': moderated});
    await until(() => !member.messages.any((m) => m.id == moderated), () => 'the app didn\'t take the SDK\'s moderator\'s deletion');
    final visitor = (await writer.say({'do': 'send', 'text': 'to be taken away too'}))['sent'] as String;
    await until(() => owner.messages.any((m) => m.id == visitor), () => 'the owner never saw it');
    owner.delete(owner.messages.singleWhere((m) => m.id == visitor));
    await reader.until((s) => !(s['shown'] as List).contains(visitor), 'the SDK didn\'t take the owner\'s deletion of what its writer wrote');

    // The rules: the owner's from the app, an admin's from the SDK going on from them, and the owner's again.
    expect(await owner.setAutomod(const AutomodRules(level: AutomodLevel.strict)), isTrue);
    await writer.until((s) => s['level'] == 'strict', 'the SDK never took the owner\'s rules');
    expect(await owner.setRole(reader.id, Role.admin), isTrue);
    await reader.until((s) => s['role'] == Role.admin, 'the SDK never took the role');
    await reader.say({'do': 'rules', 'level': 'relaxed'});
    await until(() => other.automod.level == AutomodLevel.relaxed, () => 'the app never took the admin\'s rules');
    expect(await owner.setAutomod(const AutomodRules()), isTrue);
    await writer.until((s) => s['level'] == 'standard', 'the SDK never took the owner\'s next');
  }, skip: !live ? unlessLive : (_sdk.isEmpty ? 'set UPLINK_SDK to a checkout of uplink-sdk' : false), timeout: const Timeout(Duration(minutes: 3)));
}
