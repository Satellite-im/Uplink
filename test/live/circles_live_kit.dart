// ignore_for_file: avoid_print
/// What the live circle tests share (test/live/circles_*_live_test.dart): a person is a new identity on one of Uplink's
/// real relays with the app's own [Circles] over its connection, and a space's chat is a [HangoutRoom] wired as the app
/// wires a circle's space (lib/voice/channels.dart hangoutFor: who was put out is not heard, a read-only space's room
/// is the one bound to the owner's key, posts billed where the circle says). Everything a person made is cleared, and
/// every room left, when the test ends.
///
/// A circle's rooms are on the box (relay/lib/hub.dart, "rooms kept on one relay"): a person on any other relay reaches
/// them over that relay's link to it, which is what these tests put to work.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/automod/automod.dart' show AutomodRules;
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'live_kit.dart';

/// How long something said on one relay may take to be heard on another, through the box: generous, since the relays
/// are the real ones with real people on them.
const across = Duration(seconds: 45);

/// A name no run has used: for a circle, a message, an invite word.
String fresh(String what) => '$what ${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 16).toRadixString(36)}';

/// A random invite word, for a test to claim and let go: "e2e-" and letters, never one a person would pick.
String freshWord() {
  final r = Random.secure();
  const abc = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return 'e2e-${List.generate(14, (_) => abc[r.nextInt(abc.length)]).join()}';
}

/// One person: a new identity on a real relay, the app's circles over its connection, and the chats it opened.
class Person {
  Person._(this.install, this.name, this.circles);
  final LiveInstall install;
  final String name;
  final Circles circles;
  final List<HangoutRoom> _chats = [];
  final List<VoidCallback> _unfollow = [];
  final List<StreamSubscription<Object?>> _subs = [];

  String get id => install.id;
  HubCarrier get hub => install.hub;
  NetSigner get signer => install.signer;
  String get at => install.relay.code;

  /// A new person on the relay [code], connected before it returns; cleared and gone when the test ends.
  static Future<Person> up(String code, String name) async {
    final i = await LiveInstall.up(relay(code), within: const Duration(seconds: 30));
    final p = Person._(i, name, Circles.forTest(signer: i.signer, route: HubVoiceRoute(i.hub), name: name));
    // Torn down before the connection is (a test's tear-downs run last-added first).
    addTearDown(p.down);
    return p;
  }

  /// Several at once, each on its own relay.
  static Future<List<Person>> all(List<(String, String)> who) => Future.wait([for (final (code, name) in who) up(code, name)]);

  Future<void> down() async {
    for (final s in _subs) {
      await s.cancel();
    }
    for (final u in _unfollow) {
      u();
    }
    for (final r in _chats) {
      await r.close();
    }
    await circles.clear();
  }

  /// [c] as this person holds it now.
  Circle held(Circle c) => circles.bySeed(c.seed)!;
  Circle? holds(Circle c) => circles.bySeed(c.seed);

  /// [c] taken up as a friend's invite brings it: its manifest with it (Circles.inviteBody), offered, then Join pressed.
  Circle acceptInvite(Circle c, {String by = 'A friend'}) {
    final offered = Circles.fromInvite(Circles.inviteBody(c, by));
    expect(offered, isNotNull, reason: 'an invite into ${c.name}');
    expect(circles.offer(offered!, from: by), isNotNull);
    return circles.acceptInvite(c.seed)!;
  }

  /// [c]'s link pasted into the app (+ New › Join a circle by link): only its name until its manifest comes.
  Circle joinLink(String link) => circles.joinLink(link)!;

  /// Waits until this person holds [c]'s signed manifest (from its room, or the invite) with [spaces] spaces at least.
  Future<void> hasCircle(Circle c, {int spaces = 1, Duration within = across}) =>
      until(() => (holds(c)?.manifest.isSigned ?? false) && holds(c)!.spaces.length >= spaces, () => '$name ($at) has ${holds(c)?.manifest.isSigned == true ? '${holds(c)!.spaces.length} spaces' : 'no signed manifest'} of ${c.name}', within: within);

  /// Waits until this person is in [c]'s own room on the relay.
  Future<void> inRoom(Circle c, {Duration within = across}) async {
    await until(() => circles.roomOf(c) != null, () => '$name has no room for ${c.name}', within: within);
    final ok = await circles.roomOf(c)!.joined.timeout(within, onTimeout: () => false);
    expect(ok, isTrue, reason: '$name ($at) into ${c.name}\'s room');
  }

  /// The circle's key epoch this person holds (0: none, sealed with the seed's key).
  int epoch(Circle c) => circles.keys?.current(c.seed)?.epoch ?? 0;

  /// The space of [c] named [space], as this person holds the circle.
  CircleSpace space(Circle c, String space) => (holds(c) ?? c).spaces.firstWhere((s) => s.name == space);

  /// [space]'s chat in [c], opened on this person's connection and in its room on the relay before it returns.
  ///
  /// [wired]: as the app wires a circle's space (lib/voice/channels.dart hangoutFor): the circle's removed people not
  /// heard, its read-only rule held, its read-only space's room the one bound to the owner's key (followed as the
  /// circle changes), posts billed where it says. Unwired, it is a changed app that holds to none of it: what reaches it
  /// is what the relay let through; [ro] puts it in a read-only space's room all the same.
  Future<HangoutRoom> chat(Circle c, {String space = 'General', bool wired = true, HangoutStore? store, ReadOnlyRoom? ro, Duration within = across}) async {
    final held = holds(c) ?? c;
    final s = held.spaces.firstWhere((x) => x.name == space, orElse: () => throw StateError('$name holds no space $space in ${c.name}: ${held.spaces.map((x) => x.name)}'));
    final ch = held.channelOf(s);
    final room = HangoutRoom(channel: ch, route: HubVoiceRoute(hub), name: name, signer: signer, store: store)..circleKeys = circles.keys;
    if (wired) {
      room.shut = (id) => circles.putOutOf(room.channel, id);
      room.mayPost = (id) => circles.mayPostIn(room.channel, id);
      circles.wirePaidPosts(room);
      // The automod as the app wires it in a circle's space: the circle's rules and its moderators, looked at again
      // as the circle changes.
      room.circleAutomod = () {
        final circle = circles.circleOf(room.channel);
        return circle == null ? AutomodRules.defaults : circles.automodOf(circle);
      };
      room.moderates = (id) => circles.moderatesIn(room.channel, id);
      circles.addListener(room.automodChanged);
      _unfollow.add(() => circles.removeListener(room.automodChanged));
      void follow() => unawaited(room.setReadOnly(circles.readOnlyRoomFor(room.channel)));
      circles.addListener(follow);
      _unfollow.add(() => circles.removeListener(follow));
      await room.setReadOnly(circles.readOnlyRoomFor(ch));
    } else if (ro != null) {
      await room.setReadOnly(ro);
    }
    _chats.add(room);
    await room.open();
    await until(() => room.reached, () => '$name ($at) never got into $space\'s room', within: within);
    return room;
  }

  /// Every packet this person's connection is handed in [room] from [from], counted as it comes: what reached the
  /// device whether or not it could open it.
  PacketCount count(String room, String from) {
    final c = PacketCount();
    _subs.add(hub.roomPackets.where((p) => p.room == room && p.from == from).listen((_) => c.n++));
    _subs.add(hub.roomReactions.where((p) => p.room == room && p.from == from).listen((_) => c.n++));
    return c;
  }

  /// What a changed app of this person's sends into [chat]'s room: [what] sealed as the app seals it (under the
  /// circle's newest key this device holds), past every check the app makes before sending.
  void forge(HangoutRoom chat, Map<String, Object?> what, {bool keep = true}) {
    final ch = chat.channel;
    final sealed = circles.keys!.seal(ch.circle!, ch.key, 'space', utf8.encode(jsonEncode(what)));
    expect(sealed, isNotNull, reason: '$name holds the circle\'s newest key');
    hub.sendRoom(chat.hubRoom, Uint8List.fromList(sealed!), keep: keep);
  }
}

class PacketCount {
  int n = 0;
}

/// Waits until [room] holds a message whose words are [text].
Future<HangoutMessage> heard(HangoutRoom room, String text, {Duration within = across}) async {
  await until(() => room.messages.any((m) => m.text == text), () => '${room.name} never heard "$text" (has ${room.messages.map((m) => m.text).toList()})', within: within);
  return room.messages.firstWhere((m) => m.text == text);
}

/// The words [room] shows, oldest first.
List<String> words(HangoutRoom room) => [for (final m in room.messages) m.text];

/// A short grace after a condition that proves a packet would have come by now (a later one from the same sender did).
Future<void> grace([Duration d = const Duration(seconds: 2)]) => Future<void>.delayed(d);

/// How long [body] took, in ms, printed under [what].
Future<int> took(String what, Future<void> Function() body) async {
  final t0 = DateTime.now();
  await body();
  final ms = DateTime.now().difference(t0).inMilliseconds;
  print('$what: $ms ms');
  return ms;
}
