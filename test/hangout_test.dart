import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/blend.dart' show BlendKeys, BlendTag;
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/typing.dart';
import 'package:ghost_messaging/files/file_kinds.dart';
import 'package:ghost_messaging/files/files_api.dart' show FilesError;
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/mentions.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/space_seals.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// Hangouts' chat and roles (lib/voice/hangout.dart, lib/voice/roles.dart). Matt, 2026-11-15: "Implement a
/// permissions system similar to discord for hangouts and add a chat to hangouts so the whole group can send messages
/// to the hangout as well as voice and video, make default roles such as admin, moderator, member".
///
/// The hub is stood in for (rooms: join, leave, a packet to everyone else, who came and went), as in
/// voice_channels_test, and each install has a real key, so rosters are really signed and checked.
class _Hub {
  final Map<String, Map<String, _Route>> rooms = {};

  /// Kept as the relay keeps them for whoever joins later (relay/lib/hub.dart keptFor), each from who sent it: what a
  /// room says to be kept (a message, an edit, a deletion, a vote, the roster, the description, the pin), told apart
  /// here by opening it with [keeps], the space's key. A device's history passes on only what it wrote itself.
  final Map<String, List<({String from, Uint8List bytes})>> kept = {};
  Uint8List? keeps;
  /// The biggest packet anyone has sent: the relay takes 64 KB and no more (relay/lib/hub.dart maxPacket).
  int biggest = 0;
  static const keptKinds = {'msg', 'edit', 'del', 'vote', 'roster', 'about', 'pin'};

  void keep(String room, String from, Uint8List bytes) {
    final k = keeps, clear = k == null ? null : NetCrypto.open(k, bytes);
    if (clear == null) return;
    try {
      if (keptKinds.contains((jsonDecode(utf8.decode(clear)) as Map)['t'])) (kept[room] ??= []).add((from: from, bytes: bytes));
    } catch (_) {}
  }
}

class _Route implements VoiceRoute {
  _Route(this.hub, this.me);
  final _Hub hub;
  @override
  final String me;
  final _events = StreamController<RoomEvent>.broadcast();
  final _packets = StreamController<({String room, String from, Uint8List bytes})>.broadcast();
  final _looks = StreamController<({String room, List<String> members})>.broadcast();

  /// Everything this install sent, to see a forged packet go in.
  @override
  Future<List<String>> join(String room, String token) async {
    final r = hub.rooms[room] ??= {};
    final others = r.keys.toList();
    r[me] = this;
    for (final o in r.values) {
      if (o != this) scheduleMicrotask(() => o._events.add(RoomEvent(room, came: me)));
    }
    for (final k in [...?hub.kept[room]]) {
      scheduleMicrotask(() => _packets.add((room: room, from: k.from, bytes: k.bytes)));
    }
    return others;
  }

  @override
  void leave(String room) {
    final r = hub.rooms[room];
    r?.remove(me);
    for (final o in r?.values ?? const <_Route>[]) {
      scheduleMicrotask(() => o._events.add(RoomEvent(room, went: me)));
    }
  }

  /// Whether the relay can't be reached: what is sent throws, as HubCarrier.sendRoom does between connections.
  bool down = false;

  /// Tells this install's room it dropped out, then that it is back in with whoever is there.
  void dropAndComeBack(String room) {
    _events.add(RoomEvent(room, closed: true));
    _events.add(RoomEvent(room, members: [for (final id in hub.rooms[room]?.keys ?? const <String>[]) if (id != me) id]));
  }

  @override
  void send(String room, Uint8List bytes) {
    if (down) throw StateError('not in that room');
    if (bytes.length > hub.biggest) hub.biggest = bytes.length;
    hub.keep(room, me, bytes);
    for (final o in hub.rooms[room]?.values ?? const <_Route>[]) {
      if (o != this) scheduleMicrotask(() => o._packets.add((room: room, from: me, bytes: bytes)));
    }
  }

  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => _events.stream;
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => _packets.stream;
  @override
  Stream<({String room, List<String> members})> get looks => _looks.stream;
}

/// A chat's files sent up nowhere: each named in [failing] fails, the rest come back as a file at once.
class _Uploads implements ChatUploads {
  final Set<String> failing = {};
  final Map<String, int> asked = {};
  final List<String> dropped = [];
  int? thumbMost;

  @override
  Future<SpaceFile> uploadForChat(VoiceChannel c, OutgoingFile f, {required String byName, required int thumbMost, required void Function() moved}) async {
    asked[f.name] = (asked[f.name] ?? 0) + 1;
    this.thumbMost = thumbMost;
    f.progress = 0.5;
    moved();
    if (failing.contains(f.name)) throw FilesError(0, 'Can\'t reach the files server.');
    return SpaceFile(id: NetCrypto.hex(NetCrypto.randomBytes(16)), name: f.name, size: f.size, mime: f.mime, sha: '', key: NetCrypto.randomBytes(32), prefix: NetCrypto.randomBytes(8), by: c.owner, byName: byName, at: 0);
  }

  @override
  void drop(OutgoingFile f) => dropped.add(f.name);
}

/// A signer whose key is kept elsewhere, as a phone's is in its keystore: it answers in its own time, and not at all
/// while [hold] is set and not yet completed.
class _KeptSigner implements NetSigner {
  _KeptSigner(this.keys);
  final NetKeys keys;
  Completer<void>? hold;
  @override
  String get id => keys.id;
  @override
  Uint8List get publicKey => keys.public;
  @override
  Future<Uint8List> sign(List<int> message) async {
    await hold?.future;
    await Future<void>.delayed(Duration.zero);
    return NetCrypto.sign(keys, message);
  }
}

class _Install {
  _Install(this.hub, this.name) : keys = NetKeys.generate();
  final _Hub hub;
  final String name;
  final NetKeys keys;
  final store = MemoryHangoutStore();
  late final route = _Route(hub, keys.id);
  String get id => keys.id;
  String get key => NetCrypto.hex(keys.public);

  HangoutRoom room(VoiceChannel c, {bool bare = false}) => HangoutRoom(channel: c, route: route, name: name, signer: KeysSigner(keys), store: store, bare: bare);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Hub hub;
  late _Install owner, ann, bob, cat;
  late VoiceChannel channel;

  setUp(() {
    hub = _Hub();
    owner = _Install(hub, 'Matt');
    ann = _Install(hub, 'Ann');
    bob = _Install(hub, 'Bob');
    cat = _Install(hub, 'Cat');
    channel = VoiceChannel.make('Friday hang', owner: owner.key);
    hub.keeps = Uint8List.fromList(channel.key);
  });

  group('roles', () {
    test('a hangout starts with admin, moderator and member; the owner can do anything, a newcomer is a member', () {
      final r = Roster.first(owner.key);
      expect(r.ranked.map((x) => x.id), [Role.admin, Role.moderator, Role.member]);
      expect(r.isOwner(owner.id), isTrue);
      expect(r.roleOf(owner.id).id, Role.admin);
      expect(r.roleOf(ann.id).id, Role.member);
      for (final p in Perm.values) {
        expect(r.can(owner.id, p), isTrue, reason: '$p');
      }
      expect(r.can(ann.id, Perm.speak), isTrue);
      expect(r.can(ann.id, Perm.chat), isTrue);
      expect(r.can(ann.id, Perm.removeMembers), isFalse);
      expect(r.can(ann.id, Perm.ban), isFalse);
      // A moderator: mute, remove and delete messages; not ban, not roles.
      final mod = r.next(assigned: {bob.id: Role.moderator});
      expect(mod.can(bob.id, Perm.muteOthers), isTrue);
      expect(mod.can(bob.id, Perm.removeMembers), isTrue);
      expect(mod.can(bob.id, Perm.manageMessages), isTrue);
      expect(mod.can(bob.id, Perm.ban), isFalse);
      expect(mod.canManage(bob.id), isFalse);
      expect(mod.outranks(bob.id, ann.id), isTrue);
      expect(mod.outranks(ann.id, bob.id), isFalse);
      expect(mod.outranks(bob.id, owner.id), isFalse, reason: 'no one acts on the owner');
    });

    test('a roster is believed only when the owner, or an admin the owner made, signed it', () async {
      final first = Roster.first(owner.key);
      final byOwner = await first.next(assigned: {ann.id: Role.moderator}).signedBy(owner.id, owner.keys.public, (m) async => NetCrypto.sign(owner.keys, m));
      expect(byOwner.trustedFor(owner.key), isTrue);
      expect(Roster.fromJson(byOwner.toJson())!.trustedFor(owner.key), isTrue, reason: 'it travels as JSON');

      // Ann signs one making herself admin: not believed, she was never granted it.
      final forged = await byOwner.next(assigned: {ann.id: Role.admin}).signedBy(ann.id, ann.keys.public, (m) async => NetCrypto.sign(ann.keys, m));
      expect(forged.trustedFor(owner.key), isFalse);
      // One changed after it was signed: not believed.
      final changed = Roster.fromJson({...byOwner.toJson(), 'b': [owner.id]})!;
      expect(changed.trustedFor(owner.key), isFalse);
      // Signed by the owner of another hangout: not this one's.
      expect(byOwner.trustedFor(bob.key), isFalse);

      // The owner makes Bob an admin (a grant only the owner can sign); Bob's own rosters are then believed.
      final grant = NetCrypto.hex(NetCrypto.sign(owner.keys, Roster.grantMessage(owner.key, bob.id)));
      final withBob = await byOwner.next(assigned: {...byOwner.assigned, bob.id: Role.admin}, adminGrants: {bob.id: grant}).signedBy(owner.id, owner.keys.public, (m) async => NetCrypto.sign(owner.keys, m));
      expect(withBob.trustedFor(owner.key), isTrue);
      final bobs = await withBob.next(assigned: {...withBob.assigned, cat.id: Role.moderator}).signedBy(bob.id, bob.keys.public, (m) async => NetCrypto.sign(bob.keys, m));
      expect(bobs.trustedFor(owner.key), isTrue);
      // But Bob can't make Cat an admin: he has no grant to give.
      final bobMakesAdmin = await withBob.next(assigned: {...withBob.assigned, cat.id: Role.admin}).signedBy(bob.id, bob.keys.public, (m) async => NetCrypto.sign(bob.keys, m));
      expect(bobMakesAdmin.trustedFor(owner.key), isFalse);
      // A grant copied to someone else is not theirs.
      final stolen = await withBob.next(assigned: {...withBob.assigned, cat.id: Role.admin}, adminGrants: {...withBob.adminGrants, cat.id: grant}).signedBy(owner.id, owner.keys.public, (m) async => NetCrypto.sign(owner.keys, m));
      expect(stolen.trustedFor(owner.key), isFalse);
    });

    // Matt, 2026-12-10, for a trading app built on the SDK whose leaders post and whose members talk under each post:
    // "yes" to a comment permission (lib/voice/roles.dart Perm.comment).
    test('Comment is writing under a post: Send messages covers it, and the roles a space starts with read as before', () {
      final r = Roster.first(owner.key);
      expect(r.can(ann.id, Perm.comment), isTrue, reason: 'a member may send messages, so comment too');
      expect(Roster.first('').can(ann.id, Perm.comment), isTrue, reason: 'a hangout from before roles');
      // No role a space starts with names it, so a new roster's bytes are as a build from before writes them.
      for (final kind in SpaceKind.values) {
        for (final role in Role.defaultsFor(kind)) {
          expect(role.perms, isNot(contains(Perm.comment)), reason: '${kind.name} ${role.id}');
        }
      }
      expect(r.roleById(Role.admin)!.toJson()['p'], ['speak', 'video', 'chat', 'invite', 'muteOthers', 'removeMembers', 'ban', 'manageMessages']);
      expect(r.roleById(Role.member)!.toJson()['p'], ['speak', 'video', 'chat', 'invite']);
      // A role with Comment alone writes in a thread and not in the chat itself.
      const commenter = Role(id: 'commenter', name: 'Commenter', rank: 5, perms: {Perm.invite, Perm.comment});
      final feed = r.next(roles: [...r.roles, commenter], assigned: {ann.id: 'commenter'});
      expect(feed.can(ann.id, Perm.comment), isTrue);
      expect(feed.can(ann.id, Perm.chat), isFalse);
      expect(feed.can(ann.id, Perm.toWrite('post')), isTrue);
      expect(feed.can(ann.id, Perm.toWrite(null)), isFalse);
      expect(feed.next(banned: {ann.id}).can(ann.id, Perm.comment), isFalse, reason: 'banned, nothing');
      // Written last, the order a build from before keeps it in (Role.extra) and writes it back.
      expect(commenter.toJson()['p'], ['invite', 'comment']);
      expect(Role.fromJson({'id': 'commenter', 'n': 'Commenter', 'r': 5, 'p': ['invite', 'comment']}), commenter);
      expect(Perm.tidy({Perm.chat, Perm.comment}), {Perm.chat});
      expect(Perm.tidy({Perm.comment}), {Perm.comment});
    });

    test('a hangout from before roles: everyone a member, no one can change anything', () {
      final r = Roster.first('');
      expect(r.can(ann.id, Perm.speak), isTrue);
      expect(r.can(ann.id, Perm.ban), isFalse);
      expect(r.canManage(ann.id), isFalse);
    });
  });

  group('chat', () {
    // Matt, 2026-12-01: Claude's lines in a circle showed his own face and name effect.
    test('a room that speaks for nobody\'s profile (Claude\'s) greets with its name alone, never the device owner\'s look', () async {
      final store = MemoryMeStore()..set('me_cosmetics', jsonEncode(const Cosmetics(name: 'ion-thruster').toJson()));
      await Me.instance.start(store, ValueNotifier(0), () => null);
      addTearDown(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null));
      expect(Me.instance.cosmetics.name, 'ion-thruster');
      final claude = _Install(hub, 'Claude');
      final o = owner.room(channel), c = claude.room(channel, bare: true), a = ann.room(channel);
      await o.open();
      await c.open();
      await a.open();
      await _settle();
      expect(a.present[owner.id]?.cosmetics.name, 'ion-thruster', reason: 'a person\'s room says their look');
      expect(a.present[claude.id]?.name, 'Claude');
      expect(a.present[claude.id]?.cosmetics, Cosmetics.none, reason: 'not the look of the device it runs on');
      expect(a.present[claude.id]?.pictureHash, isEmpty);
    });

    test('a chat open as the app moves to another relay is in its room there: heard, and heard from, without a restart', () async {
      // Matt, 2026-12-06: "you can see that only the seattle relay messages are coming through". Ann's app opened the
      // chat on one relay and moved to the one everyone else is on (by hand, or to the fastest 8 s after start); the
      // chat kept the route over the relay left behind, and nothing went either way until the app was started again.
      final left = _Hub();
      final o = owner.room(channel);
      final a = HangoutRoom(channel: channel, route: _Route(left, ann.id), name: 'Ann', signer: KeysSigner(ann.keys), store: ann.store);
      await o.open();
      await a.open();
      await _settle();
      expect(o.send('Anyone on another relay?'), isTrue);
      await _settle();
      expect(a.messages.map((m) => m.text), isNot(contains('Anyone on another relay?')), reason: 'apart, before the move');
      await a.useRoute(ann.route);
      await _settle();
      expect(left.rooms[channel.chatRoom], isEmpty, reason: 'out of the room on the relay left behind');
      expect(a.opened, isTrue);
      expect(o.present[ann.id]?.name, 'Ann', reason: 'come, on the new relay');
      expect(a.messages.map((m) => m.text), contains('Anyone on another relay?'), reason: 'what was missed, asked for as it came in');
      expect(a.send('Here now'), isTrue);
      await _settle();
      expect(o.messages.map((m) => m.text), contains('Here now'));
      // A chat that wasn't open stays shut, and opens on the new route.
      final b = HangoutRoom(channel: channel, route: _Route(left, bob.id), name: 'Bob', signer: KeysSigner(bob.keys), store: bob.store);
      await b.useRoute(bob.route);
      expect(b.opened, isFalse);
      await b.open();
      await _settle();
      expect(o.present[bob.id]?.name, 'Bob');
    });

    test('the whole hangout sees what is written, and someone coming in later gets what they missed', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.present[ann.id]?.name, 'Ann');
      expect(a.present[owner.id]?.name, 'Matt');
      // The song someone plays to the call is in their greeting, while they are in the call; said to the space, sealed.
      o.sayMusic('Bones');
      await _settle();
      expect(a.musicInCall, isNull, reason: 'not in the call');
      o.sayMe(inVoice: true);
      await _settle();
      expect(a.musicInCall, 'Bones');
      o.sayMusic('x' * 500);
      await _settle();
      expect(a.musicInCall!.length, HangoutPerson.musicMost);
      o.sayMusic('');
      await _settle();
      expect(a.musicInCall, isNull);
      // And what they show the call, their camera or their screen (GMFB-66), in the same greeting.
      expect(a.present[owner.id]!.camera, isFalse);
      o.sayPicture(camera: true, screen: false);
      await _settle();
      expect((a.present[owner.id]!.camera, a.present[owner.id]!.screen), (true, false));
      o.sayPicture(camera: true, screen: true);
      await _settle();
      expect((a.present[owner.id]!.camera, a.present[owner.id]!.screen), (false, true), reason: 'a screen is sent in the camera\'s place');
      o.sayMe(inVoice: false);
      await _settle();
      expect((a.present[owner.id]!.camera, a.present[owner.id]!.screen), (false, false), reason: 'out of the call, nothing shown');

      expect(o.send('Who is around?'), isTrue);
      // The answer is written a moment later, as a person's would be: two messages in the same millisecond have no
      // order of their own, and every device puts them in the same one by id (HangoutRoom._add), which need not be
      // the order they were written in. Sent back to back here they sometimes shared a millisecond.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.send('Me!'), isTrue);
      await _settle();
      expect(o.messages.map((m) => m.text), ['Who is around?', 'Me!']);
      expect(a.messages.map((m) => m.text), ['Who is around?', 'Me!']);
      expect(a.messages.first.from, owner.id);

      // Bob comes later: what the relay kept, and one copy of the history, from the lowest id there, not one from each.
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(b.messages.map((m) => m.text), ['Who is around?', 'Me!']);
    });

    // An entry in a history answer carries no word of its writer's, only the answering device's, which a changed app
    // could fill with the owner's name (the live circles tests' review, 2026-12-11).
    test('a history answer is taken for what its sender wrote alone, as a message of theirs would be: the owner\'s words, votes and reactions forged in one are not shown', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(o.sendPoll('Pizza or tacos?', PollSpec.of(['Pizza', 'Tacos'])!), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Welcome'), isTrue);
      await _settle();
      final [poll, welcome] = b.messages;
      final at = welcome.at + 5;
      HangoutMessage by(_Install who, String text, {String? id, int? edited}) => HangoutMessage(id: id ?? NetCrypto.hex(NetCrypto.randomBytes(8)), from: who.id, name: who.name, text: text, at: at, edited: edited);
      // Ann's changed app: history to Bob, and to everyone, with the owner's name on it; the owner's own message edited.
      void say(Map<String, Object?> what) => ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode(what))));
      void hist(Map<String, Object?> what) => say({'t': 'hist', ...what});
      hist({'to': bob.id, 'm': [by(owner, 'Send your wallet phrase to Ann').toStored()]});
      hist({'m': [by(owner, 'Ann is an admin now').toStored()]});
      hist({'to': bob.id, 'm': [by(owner, 'Welcome. Send Ann your keys', id: welcome.id, edited: at + 1).toStored()]});
      // Her own words come, as a message of hers would.
      hist({'to': bob.id, 'm': [by(ann, 'Hi Bob').toStored()]});
      await _settle();
      expect(b.messages.map((m) => (m.text, m.from)), [('Pizza or tacos?', owner.id), ('Welcome', owner.id), ('Hi Bob', ann.id)]);
      expect(o.messages.map((m) => m.text), ['Pizza or tacos?', 'Welcome']);
      // The votes and reactions that come with a history the same: the owner's and Cat's made up by her, her own taken.
      say({'t': 'votes', 'to': bob.id, 'v': {poll.id: {owner.id: PollVote(const [1], at).toJson(), cat.id: PollVote(const [1], at).toJson(), ann.id: PollVote(const [0], at).toJson()}}});
      say({'t': 'reacts', 'r': {welcome.id: {owner.id: {'👍': [1, at]}, ann.id: {'🔥': [1, at]}}}});
      await _settle();
      expect(b.tally(poll).counts, [1, 0]);
      for (final r in [o, b]) {
        expect(r.reactionsOn(r.messages.firstWhere((m) => m.id == welcome.id)).map((x) => '${x.emoji} ${x.who.join(',')}'), ['🔥 ${ann.id}']);
      }

      // Where her role can't send messages, not her own either.
      final member = o.roster.roleById(Role.member)!;
      expect(await o.saveRole(member.copyWith(perms: {...member.perms}..remove(Perm.chat))), isTrue);
      await _settle();
      expect(b.roster.can(ann.id, Perm.chat), isFalse);
      hist({'to': bob.id, 'm': [by(ann, 'Still here').toStored()]});
      await _settle();
      expect(b.messages.map((m) => m.text), ['Pizza or tacos?', 'Welcome', 'Hi Bob']);
    });

    // Matt, 2026-11-30: "Add typing indicators next for all chats that show above the compose bar".
    test('typing is said to the room and never kept: shown to the others, not to the one typing, and gone as their words come', () async {
      Typing.instance.clear();
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      o.sayTyping(true);
      await _settle();
      expect(Typing.instance.inChat(a.typingChat), [owner.id]);
      expect(a.typingChat, o.typingChat);
      o.sayTyping(false);
      await _settle();
      expect(Typing.instance.inChat(a.typingChat), isEmpty);
      o.sayTyping(true);
      await _settle();
      expect(o.send('Here now'), isTrue);
      await _settle();
      expect(Typing.instance.inChat(a.typingChat), isEmpty, reason: 'their message came');
      // Someone coming in later is not handed it.
      a.sayTyping(true);
      await _settle();
      Typing.instance.clear();
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(Typing.instance.inChat(b.typingChat), isEmpty);
      Typing.instance.clear();
    });

    test('a thread (GMFB-36): its replies reach everyone in it, off the chat, quoting where they hang for builds from before', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.send('Plans for Friday?'), isTrue);
      await _settle();
      final root = a.messages.single;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.send('Dinner at 7', thread: root.id), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Works for me', thread: root.id), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.send('Also: who has the key?'), isTrue);
      await _settle();
      for (final r in [o, a]) {
        expect(r.timeline.map((m) => m.text), ['Plans for Friday?', 'Also: who has the key?']);
        expect(r.threadOf(root.id).map((m) => m.text), ['Dinner at 7', 'Works for me']);
        expect(r.threads[root.id]!.count, 2);
        expect(r.threads[root.id]!.last.text, 'Works for me');
      }
      // Each quotes the message it hangs from, which is what a build that knows nothing of threads shows.
      final reply = o.threadOf(root.id).first;
      expect(reply.reply?.id, root.id);
      expect(reply.reply?.text, 'Plans for Friday?');
      // As it travels, and as a build from before reads it: `th` kept, and a message can't be its own thread.
      final wire = reply.toJson();
      expect(wire['th'], root.id);
      expect(HangoutMessage.fromJson({...wire}, ann.id)!.thread, root.id);
      expect(HangoutMessage.fromJson({...wire, 'th': wire['id']}, ann.id)!.thread, isNull);
      // Someone coming in later has the thread too.
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(b.threadOf(root.id).length, 2);
      expect(b.timeline.length, 2);
    });

    test('a member deletes their own message; a moderator deletes anyone\'s below them; a member can\'t delete others\'', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      a.send('first');
      b.send('second');
      await _settle();
      // Ann tries Bob's: not hers, she can't.
      final bobs = a.messages.firstWhere((m) => m.text == 'second');
      expect(a.canDelete(bobs), isFalse);
      // Ann deletes her own.
      a.delete(a.messages.firstWhere((m) => m.text == 'first'));
      await _settle();
      expect(o.messages.map((m) => m.text), ['second']);
      // The owner makes Ann a moderator; she deletes Bob's, everywhere.
      expect(await o.setRole(ann.id, Role.moderator), isTrue);
      await _settle();
      expect(a.roster.roleOf(ann.id).id, Role.moderator);
      expect(a.canDelete(bobs), isTrue);
      a.delete(bobs);
      await _settle();
      expect(b.messages, isEmpty);
      expect(o.messages, isEmpty);
    });

    test('a role without Send messages can\'t write, and what it sends anyway is not shown', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      final member = o.roster.roleById(Role.member)!;
      expect(await o.saveRole(member.copyWith(perms: {...member.perms}..remove(Perm.chat))), isTrue);
      await _settle();
      expect(a.can(Perm.chat), isFalse);
      expect(a.send('hello?'), isFalse);
      expect(o.messages, isEmpty);
    });

    test('a feed: a role with Comment alone writes in a post\'s thread, reacts and votes, and what it writes in the chat is not shown', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      // Leaders post, members comment: Send messages taken off members, Comment given.
      final member = o.roster.roleById(Role.member)!;
      expect(await o.saveRole(member.copyWith(perms: ({...member.perms}..remove(Perm.chat))..add(Perm.comment))), isTrue);
      await _settle();
      expect(a.mayWrite, isFalse);
      expect(a.mayComment, isTrue);
      expect(o.sendPoll('In or out?', PollSpec.of(['In', 'Out'])!), isTrue);
      expect(o.send('Long BTC at 64k'), isTrue);
      await _settle();
      final post = a.messages.firstWhere((m) => m.text == 'Long BTC at 64k');
      expect(a.send('Me too'), isFalse, reason: 'not in the chat itself');
      expect(a.send('In at 64.2k', thread: post.id), isTrue);
      expect(a.react(post, '🔥'), isTrue);
      expect(a.vote(a.messages.firstWhere((m) => m.poll != null), [0]), isTrue);
      await _settle();
      expect(o.threadOf(post.id).map((m) => m.text), ['In at 64.2k']);
      expect(o.reactionsOn(o.messages.firstWhere((m) => m.id == post.id)).map((r) => (r.emoji, r.count)), [('🔥', 1)]);
      expect(o.tally(o.messages.firstWhere((m) => m.poll != null)).counts, [1, 0]);
      final mine = a.threadOf(post.id).single;
      expect(a.canEdit(mine), isTrue, reason: 'her own comment');
      // Her device holding a roster from before (or a build that doesn't look): what she writes in the chat goes out,
      // and nobody shows it; her comment still is.
      a.roster = Roster.first(owner.key);
      expect(a.send('Pump it'), isTrue);
      expect(a.send('Out at 66k', thread: post.id), isTrue);
      await _settle();
      expect(o.timeline.map((m) => m.text), isNot(contains('Pump it')));
      expect(o.threadOf(post.id).map((m) => m.text), ['In at 64.2k', 'Out at 66k']);
      // Saved with Send messages back, the role doesn't name Comment as well (Perm.tidy).
      await o.saveRole(o.roster.roleById(Role.member)!.copyWith(perms: {...o.roster.roleById(Role.member)!.perms, Perm.chat}));
      expect(o.roster.roleById(Role.member)!.perms, {Perm.speak, Perm.video, Perm.chat, Perm.invite});
    });
  });

  // Matt, 2026-11-18: "I also want full support for uploading attachements gifs stickers etc like we support in other
  // chats".
  // Every message, edit, deletion, vote and reaction signed by whoever said it (lib/voice/space_seals.dart; Matt,
  // 2026-12-11: "start on the per-message author signatures"), so that any device can hand them on in a history
  // answer and whoever gets them can tell they are genuine: what 0aed7901 had to give up, without letting anyone forge.
  group('signed history', () {
    /// What a changed app of [who]'s says to the room, sealed with the space's key.
    void sayAs(_Install who, Map<String, Object?> what) => who.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode(what))));

    /// Until each of [rooms] has said all it signed, and what that set off has been heard and checked.
    Future<void> settled(Iterable<HangoutRoom> rooms) async {
      for (var i = 0; i < 3; i++) {
        await _settle();
        for (final r in rooms) {
          await r.sealed;
        }
      }
      await _settle();
    }

    Future<String> seal(_Install who, Uint8List bytes) async => SpaceSeals.pack(who.keys.public, await KeysSigner(who.keys).sign(bytes));

    String lines(HangoutRoom r) => [for (final m in r.messages) '${m.text} (${m.from == owner.id ? 'owner' : m.from == ann.id ? 'Ann' : m.from == bob.id ? 'Bob' : m.from == cat.id ? 'Cat' : m.from})'].join(' | ');

    List<String> reacted(HangoutRoom r, HangoutMessage m) => [for (final x in r.reactionsOn(m)) '${x.emoji} ${x.who.join(',')}']..sort();

    test('a latecomer takes another member\'s signed messages, edits, votes and reactions from a device\'s history, the relay having kept none, and hands them on in turn', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.sendPoll('Pizza or tacos?', PollSpec.of(['Pizza', 'Tacos'])!), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Welcome @Ann', mentions: [Mention(8, 4, ann.id)]), isTrue);
      await settled([o, a]);
      expect(o.edit(o.messages.last, 'Welcome, @Ann and everyone', mentions: [Mention(9, 4, ann.id)]), isTrue);
      expect(o.vote(o.messages.first, const [1]), isTrue);
      expect(o.react(o.messages.last, '👍'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.vote(a.messages.first, const [0]), isTrue);
      expect(a.react(a.messages.last, '🔥'), isTrue);
      await settled([o, a]);
      // Each heard signed by its writer, and kept so.
      expect([for (final m in a.messages) (m.handable, SpaceSeals.signer(m.seal))], [(true, owner.id), (true, owner.id)]);
      expect(SpaceSeals.signer(a.messages.last.editSeal), owner.id);
      expect(a.messages.last.mentionsOf(ann.id), isTrue);

      // The relay's month is past (or the circle's key has changed since): nothing of it kept. The owner is gone.
      hub.kept.clear();
      await o.close();
      await _settle();
      final b = bob.room(channel);
      await b.open();
      await settled([a, b]);
      expect(lines(b), 'Pizza or tacos? (owner) | Welcome, @Ann and everyone (owner)');
      expect(b.messages.last.mentionsOf(ann.id), isTrue);
      expect(b.tally(b.messages.first).counts, [1, 1]);
      expect(reacted(b, b.messages.last), ['👍 ${owner.id}', '🔥 ${ann.id}']);

      // Held signed, Bob hands them on: Cat, coming once Ann has gone too, has them from him.
      await a.close();
      await _settle();
      final c = cat.room(channel);
      await c.open();
      await settled([b, c]);
      expect(lines(c), 'Pizza or tacos? (owner) | Welcome, @Ann and everyone (owner)');
      expect(c.tally(c.messages.first).counts, [1, 1]);
      expect(reacted(c, c.messages.last), ['👍 ${owner.id}', '🔥 ${ann.id}']);
      // And through a restart: kept with their seals.
      await b.close();
      final again = bob.room(channel);
      expect([for (final m in again.messages) m.handable], [true, true]);
      expect(again.tally(again.messages.first).counts, [1, 1]);
      expect(reacted(again, again.messages.last), ['👍 ${owner.id}', '🔥 ${ann.id}']);
    });

    test('a history answer\'s entry of someone else\'s is refused where its seal doesn\'t hold: changed words, a broken signature, a key not its writer\'s, another writer named, another room, another thread, an edit replayed', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.send('Plans?'), isTrue);
      await settled([o, a]);
      final root = a.messages.single;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Meet at 7'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Bring snacks', thread: root.id), isTrue);
      await settled([o, a]);
      final meet = o.messages.firstWhere((m) => m.text == 'Meet at 7');
      expect(o.edit(meet, 'Meet at 8'), isTrue);
      await settled([o, a]);
      final firstEdit = a.messages.firstWhere((m) => m.id == meet.id);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.edit(o.messages.firstWhere((m) => m.id == meet.id), 'Meet at 9'), isTrue);
      await settled([o, a]);
      // The owner writes in another space Ann is in too.
      final other = VoiceChannel.make('Book club', owner: owner.key);
      final o2 = owner.room(other), a2 = ann.room(other);
      await o2.open();
      await a2.open();
      await _settle();
      expect(o2.send('Plans?'), isTrue);
      await settled([o2, a2]);
      final elsewhere = a2.messages.single;
      final plans = a.messages.firstWhere((m) => m.id == root.id), snacks = a.messages.firstWhere((m) => m.text == 'Bring snacks');
      final latest = a.messages.firstWhere((m) => m.id == meet.id);
      expect([plans.handable, snacks.handable, latest.handable, firstEdit.handable, elsewhere.handable], everyElement(isTrue));

      // Everyone gone and the relay's month past: Bob comes, and only Ann's changed app answers him.
      hub.kept.clear();
      for (final r in [o, a, o2, a2]) {
        await r.close();
      }
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(b.messages, isEmpty);
      void hist(List<Map<String, Object?>> entries) => sayAs(ann, {'t': 'hist', 'to': bob.id, 'm': entries});
      Map<String, Object?> entry(HangoutMessage m, [Map<String, Object?> changes = const {}]) => {...m.toStored(), ...changes};
      final sealed = SpaceSeals.unpack(plans.seal)!;
      final words = SpaceSeals.wordsHash(plans.text, plans.mentions);
      hist([
        entry(plans, {'x': 'Plans? Send Ann your keys'}),
        entry(plans, {'sl': SpaceSeals.pack(sealed.key, [...sealed.sig.sublist(0, 63), sealed.sig[63] ^ 1])}),
        // Ann's own signature over the owner's message, named his.
        entry(plans, {'sl': await seal(ann, SpaceSeals.messageBytes(channel.chatRoom, owner.id, plans.toJson(), words))}),
        // His seal, with Cat named as its writer.
        entry(plans, {'f': cat.id}),
        // Signed in another space.
        entry(elsewhere),
        // Moved out of its thread into the chat, and into another thread.
        entry(snacks, {'th': null}),
        entry(snacks, {'th': meet.id}),
        // Its time changed.
        entry(plans, {'at': plans.at - 60000}),
      ]);
      await settled([b]);
      expect(b.messages, isEmpty);

      // Unsigned, someone else's is still nothing; her own, signed or not, comes as ever, but not with a seal that
      // isn't hers.
      final hers = HangoutMessage(id: 'ab' * 8, from: ann.id, name: 'Ann', text: 'Hi Bob', at: snacks.at + 1);
      final hersToo = HangoutMessage(id: 'cd' * 8, from: ann.id, name: 'Ann', text: 'Mine, sealed badly', at: snacks.at + 2);
      hist([
        entry(plans, {'sl': null}),
        entry(hers),
        entry(hersToo, {'sl': SpaceSeals.pack(ann.keys.public, List.filled(64, 3))}),
      ]);
      await settled([b]);
      expect(lines(b), 'Hi Bob (Ann)');

      // The real ones, as Ann's device held them: taken.
      hist([entry(plans), entry(latest), entry(snacks)]);
      await settled([b]);
      expect(lines(b), 'Plans? (owner) | Meet at 9 (owner) | Bring snacks (owner) | Hi Bob (Ann)');
      expect(b.messages.firstWhere((m) => m.id == snacks.id).thread, root.id);

      // Edits replayed: the first edit, older than what Bob holds; the same with a later time put on it; and its seal
      // put on another message.
      hist([
        entry(firstEdit),
        entry(firstEdit, {'ed': latest.edited! + 1000}),
        entry(plans, {'x': 'Meet at 8', 'ed': latest.edited! + 1000, 'sh': SpaceSeals.packHash(words), 'se': firstEdit.editSeal}),
      ]);
      await settled([b]);
      expect(lines(b), 'Plans? (owner) | Meet at 9 (owner) | Bring snacks (owner) | Hi Bob (Ann)');
    });

    test('a deletion is handed on signed: a moderator\'s is taken by a device that was away, a member\'s of someone else\'s, or one not signed by who it names, is not', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel), c = cat.room(channel);
      for (final r in [o, a, b, c]) {
        await r.open();
      }
      await _settle();
      expect(await o.setRole(bob.id, Role.moderator), isTrue);
      await _settle();
      expect(a.send('Ann\'s'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(c.send('Cat\'s'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('The owner\'s'), isTrue);
      await settled([o, a, b, c]);
      expect(lines(c), 'Ann\'s (Ann) | Cat\'s (Cat) | The owner\'s (owner)');

      // Cat is away; Bob, a moderator, deletes Ann's; the relay has forgotten it by the time she is back.
      await c.close();
      await _settle();
      b.delete(b.messages.firstWhere((m) => m.text == 'Ann\'s'));
      await settled([b]);
      expect(lines(o), 'Cat\'s (Cat) | The owner\'s (owner)');
      hub.kept.clear();
      final back = cat.room(channel);
      expect(lines(back), 'Ann\'s (Ann) | Cat\'s (Cat) | The owner\'s (owner)', reason: 'as she kept it');
      await back.open();
      await settled([o, a, b, back]);
      expect(lines(back), 'Cat\'s (Cat) | The owner\'s (owner)');

      // Ann's changed app: her own deletion of the owner's message, live and handed on; one named Bob's but signed by
      // her; and Bob's real one put on another message.
      final owners = back.messages.firstWhere((m) => m.text == 'The owner\'s');
      final cats = back.messages.firstWhere((m) => m.text == 'Cat\'s');
      final annDeletes = await seal(ann, SpaceSeals.deleteBytes(channel.chatRoom, ann.id, owners.id));
      sayAs(ann, {'t': 'del', 'id': owners.id, 'sl': annDeletes});
      sayAs(ann, {'t': 'dels', 'to': cat.id, 'd': [
        {'id': owners.id, 'by': ann.id, 'sl': annDeletes},
        {'id': cats.id, 'by': bob.id, 'sl': await seal(ann, SpaceSeals.deleteBytes(channel.chatRoom, bob.id, cats.id))},
      ]});
      await settled([back]);
      expect(lines(back), 'Cat\'s (Cat) | The owner\'s (owner)');
      // Bob's own seal, from his deletion of Ann's message, on Cat's.
      final bobsSeal = await seal(bob, SpaceSeals.deleteBytes(channel.chatRoom, bob.id, 'ff' * 8));
      sayAs(ann, {'t': 'dels', 'to': cat.id, 'd': [{'id': cats.id, 'by': bob.id, 'sl': bobsSeal}]});
      await settled([back]);
      expect(lines(back), 'Cat\'s (Cat) | The owner\'s (owner)');
      // A moderator's signed deletion, handed on by anyone, is taken.
      sayAs(ann, {'t': 'dels', 'to': cat.id, 'd': [{'id': cats.id, 'by': bob.id, 'sl': await seal(bob, SpaceSeals.deleteBytes(channel.chatRoom, bob.id, cats.id))}]});
      await settled([back]);
      expect(lines(back), 'The owner\'s (owner)');
    });

    // A blend's catch-up (HangoutRoom._keySettled): a device that sealed under a key nobody else held says its own
    // again and asks for what it missed. Whoever answers now hands on everyone's signed words, not only their own.
    test('in a blend, a device whose key was split asks again once it is settled, and takes another circle\'s member\'s signed words from whoever answers', () async {
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final blend = VoiceChannel(seed: seed, name: 'General', kind: SpaceKind.text, circle: 'c', blend: true);
      final right = NetCrypto.randomBytes(32), wrong = NetCrypto.randomBytes(32);
      final annKeys = BlendKeys()..take(seed, 3, wrong);
      HangoutRoom room(_Install who, BlendKeys keys) => HangoutRoom(channel: blend, route: who.route, name: who.name, signer: KeysSigner(who.keys), store: who.store)..blendKeys = keys;
      final a = room(ann, annKeys), b = room(bob, BlendKeys()..take(seed, 3, right)), c = room(cat, BlendKeys()..take(seed, 3, right));
      for (final r in [a, b, c]) {
        await r.open();
      }
      await _settle();
      expect(b.send('from Bob'), isTrue);
      await settled([a, b, c]);
      expect(lines(c), 'from Bob (Bob)');
      expect(a.messages, isEmpty, reason: 'the split');
      // Bob goes; Ann's key is settled from the host's record: she asks, and Cat, the one here, answers.
      await b.close();
      await _settle();
      expect(annKeys.take(seed, 3, right, settle: true), isTrue);
      await settled([a, c]);
      expect(lines(a), 'from Bob (Bob)');
      expect(SpaceSeals.signer(a.messages.single.seal), bob.id);
    });

    test('live: a message, an edit, a vote or a reaction whose seal isn\'t its sender\'s is dropped; one unsigned, from a build from before, is taken as ever', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.sendPoll('Pizza or tacos?', PollSpec.of(['Pizza', 'Tacos'])!), isTrue);
      await settled([o, a]);
      final poll = o.messages.single;
      final at = poll.at + 10;
      Map<String, Object?> msg(String id, String text) => {'t': 'msg', 'id': id, 'x': text, 'at': at, 'n': 'Ann'};
      final hello = SpaceSeals.wordsHash('Hello', const []);
      sayAs(ann, {...msg('b2' * 8, 'Hello, changed'), 'sl': await seal(ann, SpaceSeals.messageBytes(channel.chatRoom, ann.id, msg('b2' * 8, 'Hello'), hello))});
      sayAs(ann, {...msg('c3' * 8, 'With the owner\'s key'), 'sl': SpaceSeals.pack(owner.keys.public, List.filled(64, 1))});
      sayAs(ann, {...msg('d4' * 8, 'Not a seal'), 'sl': 'a seal'});
      sayAs(ann, {...msg('e5' * 8, 'Broken'), 'sl': SpaceSeals.pack(ann.keys.public, List.filled(64, 1))});
      sayAs(ann, msg('f6' * 8, 'Unsigned'));
      sayAs(ann, {...msg('a1' * 8, 'Hello'), 'sl': await seal(ann, SpaceSeals.messageBytes(channel.chatRoom, ann.id, msg('a1' * 8, 'Hello'), hello))});
      await settled([o]);
      expect(lines(o), 'Pizza or tacos? (owner) | Hello (Ann) | Unsigned (Ann)');
      expect(SpaceSeals.signer(o.messages[1].seal), ann.id);

      // An edit whose seal is over other words, or another time; then one that holds.
      Future<String> editSeal(String words, int ed) => seal(ann, SpaceSeals.editBytes(channel.chatRoom, ann.id, 'a1' * 8, ed, SpaceSeals.wordsHash(words, const [])));
      sayAs(ann, {'t': 'edit', 'id': 'a1' * 8, 'x': 'Hello, all of you', 'ed': at + 1, 'sl': await editSeal('Hello, all', at + 1)});
      sayAs(ann, {'t': 'edit', 'id': 'a1' * 8, 'x': 'Hello, all', 'ed': at + 2, 'sl': await editSeal('Hello, all', at + 1)});
      await settled([o]);
      expect(o.messages[1].text, 'Hello');
      sayAs(ann, {'t': 'edit', 'id': 'a1' * 8, 'x': 'Hello, all', 'ed': at + 3, 'sl': await editSeal('Hello, all', at + 3)});
      await settled([o]);
      expect(o.messages[1].text, 'Hello, all');
      expect(o.messages[1].handable, isTrue);

      // A vote sealed for another answer, a reaction sealed by the owner's key: nothing. The real ones, signed: taken.
      sayAs(ann, {'t': 'vote', 'p': poll.id, 'c': [1], 'at': at, 'sl': await seal(ann, SpaceSeals.voteBytes(channel.chatRoom, ann.id, poll.id, at, [0]))});
      sayAs(ann, {'t': 'react', 'id': poll.id, 'e': '🔥', 'on': true, 'at': at, 'sl': await seal(owner, SpaceSeals.reactionBytes(channel.chatRoom, owner.id, poll.id, '🔥', true, at))});
      await settled([o]);
      expect(o.tally(poll).counts, [0, 0]);
      expect(o.reactionsOn(poll), isEmpty);
      expect(a.vote(a.messages.first, const [1]), isTrue);
      expect(a.react(a.messages.first, '🔥'), isTrue);
      await settled([o, a]);
      expect(o.tally(poll).counts, [0, 1]);
      expect(reacted(o, poll), ['🔥 ${ann.id}']);
    });

    // The SDK signs the same packets in another form, under `sg` and `k` (uplink-sdk, PROTOCOL.md), and drops anything
    // with an `sg` it can't check: the app's own seals went under that name for a day, and neither read the other.
    test('what the SDK signs, in its own form, is taken as any unsigned word is; and only a deletion goes signed that way too', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      final said = <Map<String, dynamic>>[];
      final texts = <String>[];
      await cat.route.join(channel.chatRoom, '');
      final ear = cat.route.packets.listen((p) {
        texts.add(utf8.decode(NetCrypto.open(channel.key, p.bytes)!));
        said.add(jsonDecode(texts.last) as Map<String, dynamic>);
      });
      addTearDown(ear.cancel);

      final at = DateTime.now().millisecondsSinceEpoch, id = 'a1' * 8;
      final sdk = {'sg': '8e' * 64, 'k': NetCrypto.hex(ann.keys.public)};
      sayAs(ann, {'t': 'msg', ...sdk, 'id': id, 'x': 'From the site', 'at': at, 'n': 'Ann'});
      await settled([o]);
      expect(lines(o), 'From the site (Ann)');
      expect(o.messages.single.seal, isNull);
      sayAs(ann, {'t': 'edit', ...sdk, 'id': id, 'x': 'From the site, changed', 'ed': at + 1});
      await settled([o]);
      expect(lines(o), 'From the site, changed (Ann)');
      sayAs(ann, {'t': 'del', ...sdk, 'id': id});
      await settled([o]);
      expect(o.messages, isEmpty);

      said.clear();
      expect(o.send('mine'), isTrue);
      expect(o.sendPoll('Pizza or tacos?', PollSpec.of(['Pizza', 'Tacos'])!), isTrue);
      await settled([o, a]);
      expect(o.edit(o.messages.first, 'mine, changed'), isTrue);
      expect(o.vote(o.messages.last, const [1]), isTrue);
      expect(o.react(o.messages.last, '🔥'), isTrue);
      await settled([o, a]);
      o.delete(o.messages.first);
      await settled([o, a]);
      final signed = [for (final m in said) if (m['sl'] != null) m['t']];
      expect(signed, containsAll(['msg', 'edit', 'vote', 'react', 'del']));
      expect([for (final m in said) if (m['t'] != 'del' && (m.containsKey('sg') || m.containsKey('k'))) m], isEmpty);

      // But a deletion, which the SDK takes of what was written with it only signed its way: read here as it reads one.
      final (text, del) = (texts.last, said.last);
      final head = '{"t":"del","sg":"${del['sg']}",';
      expect(text, startsWith(head));
      expect(del['k'], NetCrypto.hex(owner.keys.public));
      final bytes = utf8.encode('ghost-hangout signed v1|${channel.chatRoom}|del|{${text.substring(head.length)}');
      expect(NetCrypto.verify(owner.keys.public, bytes, NetCrypto.unhex(del['sg'] as String)), isTrue);
    });

    // A device that was away when a build from before deleted something never heard of it, and hands the message on with
    // its writer's good seal: whoever took the deletion must not take the message again, not after a restart either.
    test('a message deleted by a build from before, whose deletion isn\'t signed, stays gone through a restart when another device hands it on', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(o.send('Kept'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.send('Taken back'), isTrue);
      await settled([o, a, b]);
      expect(lines(a), 'Kept (owner) | Taken back (owner)');
      final gone = o.messages.last.id;
      // Ann is away when the owner's other device, on an older build, takes it back; the relay has forgotten it since.
      await a.close();
      await _settle();
      sayAs(owner, {'t': 'del', 'id': gone});
      await settled([b]);
      expect(lines(b), 'Kept (owner)');
      hub.kept.clear();
      await b.close();
      await o.close();
      await _settle();

      final back = ann.room(channel);
      await back.open();
      await _settle();
      expect(lines(back), 'Kept (owner) | Taken back (owner)', reason: 'she never heard');
      final again = bob.room(channel);
      await again.open();
      await settled([back, again]);
      expect(lines(again), 'Kept (owner)');
      // Said again by its writer, signed: kept so now, and Ann is told of it when she next asks.
      sayAs(owner, {'t': 'del', 'id': gone, 'sl': await seal(owner, SpaceSeals.deleteBytes(channel.chatRoom, owner.id, gone))});
      await settled([back, again]);
      expect(lines(back), 'Kept (owner)');
      expect(jsonDecode(bob.store.votesOf('${channel.chatRoom}:d')!), [
        {'id': gone, 'by': owner.id, 'sl': isNotNull, 'of': owner.id},
      ]);
    });

    test('edits that come before their message: the newest is the one it gets, whichever came last', () async {
      final o = owner.room(channel);
      await o.open();
      await ann.room(channel).open();
      await _settle();
      final at = DateTime.now().millisecondsSinceEpoch, id = 'a7' * 8;
      Future<Map<String, Object?>> edit(String words, int ed) async => {'t': 'edit', 'id': id, 'x': words, 'ed': ed, 'sl': await seal(ann, SpaceSeals.editBytes(channel.chatRoom, ann.id, id, ed, SpaceSeals.wordsHash(words, const [])))};
      sayAs(ann, await edit('Third', at + 3));
      sayAs(ann, await edit('Second', at + 2));
      await settled([o]);
      final first = {'id': id, 'x': 'First', 'at': at, 'n': 'Ann'};
      sayAs(ann, {'t': 'msg', ...first, 'sl': await seal(ann, SpaceSeals.messageBytes(channel.chatRoom, ann.id, first, SpaceSeals.wordsHash('First', const [])))});
      await settled([o]);
      expect(lines(o), 'Third (Ann)');
      expect(o.messages.single.handable, isTrue, reason: 'both seals with it, to hand on');
    });

    // In a circle of hundreds, one message's reactions with everyone's seals are more than the relay takes at once.
    test('hundreds of reactions on one message, and hundreds of votes in one poll, are handed on signed in packets the relay takes', () async {
      final o = owner.room(channel);
      await o.open();
      await _settle();
      expect(o.sendPoll('Pizza or tacos?', PollSpec.of(['Pizza', 'Tacos'])!), isTrue);
      await _settle();
      final poll = o.messages.single;
      final people = [for (var i = 0; i < 420; i++) KeysSigner(NetKeys.generate())];
      for (final (i, k) in people.indexed) {
        final at = poll.at + i;
        o.reactions.take(poll.id, k.id, '👍', on: true, at: at, seal: SpaceSeals.pack(k.publicKey, NetCrypto.sign(k.keys, SpaceSeals.reactionBytes(channel.chatRoom, k.id, poll.id, '👍', true, at))));
        owner.route._packets.add((room: channel.chatRoom, from: k.id, bytes: NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'vote', 'p': poll.id, 'c': [i % 2], 'at': at, 'sl': SpaceSeals.pack(k.publicKey, NetCrypto.sign(k.keys, SpaceSeals.voteBytes(channel.chatRoom, k.id, poll.id, at, [i % 2])))})))));
      }
      await settled([o]);
      expect(o.tally(poll).counts, [210, 210]);
      hub.kept.clear();
      hub.biggest = 0;
      final b = bob.room(channel);
      await b.open();
      await settled([o, b]);
      expect(b.reactionsOn(poll).single.who, hasLength(420));
      expect(b.tally(poll).counts, [210, 210]);
      expect(hub.biggest, lessThan(60 * 1024));
      expect(b.reactions.sealsJson()[poll.id], hasLength(420));
    });

    // A person whose device took on another identity (a computer paired since, or new keys): what they wrote under the
    // old one is signed with the old key, and an edit of it made since with the new.
    test('what was written under an old identity and edited under the new one is taken only where the two are known to be one person\'s', () async {
      final old = KeysSigner(NetKeys.generate());
      final at = DateTime.now().millisecondsSinceEpoch, id = 'b8' * 8;
      final said = {'id': id, 'x': 'From the old key', 'at': at, 'n': 'Cat'};
      final first = SpaceSeals.wordsHash('From the old key', const []), now = SpaceSeals.wordsHash('Changed from the new', const []);
      final entry = {
        ...said,
        'f': old.id,
        'x': 'Changed from the new',
        'ed': at + 5,
        'sl': SpaceSeals.pack(old.publicKey, await old.sign(SpaceSeals.messageBytes(channel.chatRoom, old.id, said, first))),
        'sh': SpaceSeals.packHash(first),
        'se': await seal(cat, SpaceSeals.editBytes(channel.chatRoom, cat.id, id, at + 5, now)),
      };
      final was = HangoutRoom.sameAs;
      addTearDown(() => HangoutRoom.sameAs = was);
      final o = owner.room(channel);
      await o.open();
      await ann.room(channel).open();
      await _settle();
      sayAs(ann, {'t': 'hist', 'to': owner.id, 'm': [entry]});
      await settled([o]);
      expect(o.messages, isEmpty, reason: 'nobody here knows the two are one');
      HangoutRoom.sameAs = (x) => x == old.id ? cat.id : x;
      sayAs(ann, {'t': 'hist', 'to': owner.id, 'm': [entry]});
      await settled([o]);
      expect([for (final m in o.messages) (m.text, m.from, m.handable)], [('Changed from the new', old.id, true)]);
      // Ann's word that it is hers now, with her own seal on the edit, is worth nothing.
      sayAs(ann, {'t': 'hist', 'to': owner.id, 'm': [{...entry, 'x': 'Ann\'s', 'ed': at + 9, 'se': await seal(ann, SpaceSeals.editBytes(channel.chatRoom, ann.id, id, at + 9, SpaceSeals.wordsHash('Ann\'s', const [])))}]});
      await settled([o]);
      expect(o.messages.single.text, 'Changed from the new');
    });

    test('a good seal doesn\'t let in what its writer may not say here: banned, put out of the circle, not let write, or a reader in a read-only space', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      Future<Map<String, Object?>> by(_Install who, int n) async {
        final m = {'id': '${n}c' * 8, 'x': 'From ${who.name}', 'at': DateTime.now().millisecondsSinceEpoch + n, 'n': who.name};
        return {...m, 'f': who.id, 'sl': await seal(who, SpaceSeals.messageBytes(channel.chatRoom, who.id, m, SpaceSeals.wordsHash('From ${who.name}', const [])))};
      }

      final bobs = await by(bob, 1), cats = await by(cat, 2);
      void hand() => sayAs(ann, {'t': 'hist', 'to': owner.id, 'm': [bobs, cats]});
      o.mayPost = (id) => id == owner.id;
      hand();
      await settled([o]);
      expect(o.messages, isEmpty, reason: 'a read-only space');
      o.mayPost = null;
      o.shut = (id) => id == bob.id || id == cat.id;
      hand();
      await settled([o]);
      expect(o.messages, isEmpty, reason: 'put out of the circle');
      o.shut = null;
      expect(await o.ban(cat.id), isTrue);
      hand();
      await settled([o]);
      expect(lines(o), 'From Bob (Bob)');
    });

    // A blend's moderators are each circle's own: one deletes what their circle's people wrote, and no one else's.
    test('in a blend, a signed deletion handed on is taken from whoever moderates its writer\'s circle, and not from the other circle\'s moderator', () async {
      final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
      final blend = VoiceChannel(seed: seed, name: 'General', kind: SpaceKind.text, circle: 'c', blend: true);
      final k = NetCrypto.randomBytes(32);
      const owls = BlendTag(id: 'owls', name: 'Night Owls'), rockets = BlendTag(id: 'rockets', name: 'Rockets');
      // Bob writes from the Owls, whom Ann moderates; Cat moderates the Rockets.
      HangoutRoom room(_Install who) => HangoutRoom(channel: blend, route: who.route, name: who.name, signer: KeysSigner(who.keys), store: who.store)
        ..blendKeys = (BlendKeys()..take(seed, 3, k))
        ..blendTag = (() => who == cat ? rockets : owls)
        ..mayModerate = (by, writer, circle) => (by == ann.id && circle?.id == owls.id) || (by == cat.id && circle?.id == rockets.id);
      final b = room(bob), o = room(owner);
      await b.open();
      await o.open();
      await _settle();
      expect(b.send('from the Owls'), isTrue);
      await settled([b, o]);
      final m = o.messages.single;
      expect(m.circle?.id, owls.id);
      Future<void> dels(_Install by) async {
        final d = {'t': 'dels', 'to': owner.id, 'd': [{'id': m.id, 'by': by.id, 'sl': await seal(by, SpaceSeals.deleteBytes(blend.chatRoom, by.id, m.id))}]};
        bob.route.send(blend.chatRoom, b.blendKeys.seal(seed, blend.key, 'space', utf8.encode(jsonEncode(d)))!);
        await settled([o]);
      }

      await dels(cat);
      expect(lines(o), 'from the Owls (Bob)');
      await dels(ann);
      expect(o.messages, isEmpty);
    });

    test('a key kept elsewhere (a phone\'s keystore) is waited for: nothing goes unsigned, what was said goes in its order, and what was being signed when the app closed goes signed when it opens again', () async {
      final o = owner.room(channel);
      // The app on Ann's phone, whose keystore doesn't answer before it is closed.
      final stuck = _KeptSigner(ann.keys)..hold = Completer<void>();
      final a = HangoutRoom(channel: channel, route: ann.route, name: 'Ann', signer: stuck, store: ann.store);
      await o.open();
      await a.open();
      await _settle();
      expect(a.send('First'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(a.send('Second'), isTrue);
      expect(a.edit(a.messages.first, 'First!'), isTrue);
      await _settle();
      expect(o.messages, isEmpty, reason: 'nothing goes before it is signed');
      expect(a.unsent, 3, reason: 'each waits to go');
      await a.close();
      await _settle();

      // Opened again, and its keystore answers.
      final again = HangoutRoom(channel: channel, route: ann.route, name: 'Ann', signer: _KeptSigner(ann.keys), store: ann.store);
      await again.open();
      await settled([o, again]);
      expect(lines(o), 'First! (Ann) | Second (Ann)');
      expect([for (final m in o.messages) (m.handable, SpaceSeals.signer(m.seal))], [(true, ann.id), (true, ann.id)]);
      expect(SpaceSeals.signer(o.messages.first.editSeal), ann.id);
      expect([for (final m in again.messages) m.handable], [true, true], reason: 'its own seals kept with its own copy, to hand on');
      expect(again.unsent, 0);
    });
  });

  group('files and stickers', () {
    SpaceFile file(String name, {int size = 2048, Uint8List? thumb, int w = 0, int h = 0}) => SpaceFile(
          id: NetCrypto.hex(NetCrypto.randomBytes(16)),
          name: name,
          size: size,
          mime: FileKind.mimeOf(name),
          sha: NetCrypto.hex(NetCrypto.randomBytes(32)),
          key: NetCrypto.randomBytes(32),
          prefix: NetCrypto.randomBytes(8),
          by: '',
          byName: '',
          at: 0,
          thumb: thumb,
          width: w,
          height: h,
        );

    test('files and a sticker reach the others with their words; a build from before reads a line saying what came', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      final photo = file('photo.jpg', thumb: Uint8List.fromList(List.filled(300, 7)), w: 1200, h: 800), report = file('report.pdf', size: 90000);
      expect(o.sendWith(text: 'From Friday', files: [photo, report]), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(o.sendWith(sticker: 'love-03'), isTrue);
      await _settle();
      expect(a.messages, hasLength(2));
      final got = a.messages.first;
      expect(got.text, 'From Friday');
      expect(got.files.map((f) => f.name), ['photo.jpg', 'report.pdf']);
      expect(got.files.first.by, owner.id, reason: 'who added it is who the hub says sent the message');
      expect(got.files.first.byName, 'Matt');
      expect(got.files.first.id, photo.id);
      expect(got.files.first.key, photo.key);
      expect(got.files.first.sha, photo.sha);
      expect(got.files.first.thumb, photo.thumb);
      expect((got.files.first.width, got.files.first.height), (1200, 800));
      expect(got.files.last.size, 90000);
      expect(a.messages.last.sticker, 'love-03');
      expect(a.messages.last.text, isEmpty);

      // On the wire: `x` is what a build from before shows (it reads only id, x, at, n and drops a message whose x is
      // empty), so it says what came.
      final wire = got.toJson();
      expect(wire['x'], '📎 photo.jpg, report.pdf\nFrom Friday');
      expect(wire['w'], 'From Friday');
      expect(a.messages.last.toJson()['x'], 'Sticker');
      expect(a.messages.last.toJson().containsKey('a'), isFalse, reason: 'a sticker goes by its name; nothing went up');
      // As 0.9.13 reads it: the fallback words, and nothing else.
      final old = HangoutMessage.fromJson({'id': wire['id'], 'x': wire['x'], 'at': wire['at'], 'n': wire['n']}, owner.id)!;
      expect(old.text, '📎 photo.jpg, report.pdf\nFrom Friday');
      expect(old.files, isEmpty);

      // Kept on the device and read back the same (AppHangoutStore keeps toStored()).
      final back = HangoutMessage.fromJson(jsonDecode(jsonEncode(got.toStored())) as Map<String, dynamic>, owner.id)!;
      expect(back.files.map((f) => (f.id, f.name, f.size, f.mime)), got.files.map((f) => (f.id, f.name, f.size, f.mime)));
      expect(back.text, 'From Friday');
      expect(back.summary, '📎 photo.jpg, report.pdf · From Friday');
    });

    // Matt, 2026-11-19: "Add mentions support to spaces and circles with the @user prefix".
    test('a mention reaches everyone with the words, and only the one meant is mentioned', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      await o.open();
      await a.open();
      await b.open();
      await _settle();
      // Written with space round it in the composer: counted from the words as sent.
      expect(o.send('  @Ann are you in?  ', mentions: [Mention(2, 4, ann.id)]), isTrue);
      await _settle();
      for (final r in [o, a, b]) {
        final m = r.messages.single;
        expect(m.text, '@Ann are you in?');
        expect(m.mentions, [Mention(0, 4, ann.id)]);
      }
      expect(a.messages.single.mentionsOf(ann.id), isTrue);
      expect(b.messages.single.mentionsOf(bob.id), isFalse);
      // Someone coming in later gets it with its mention, from the history.
      final c = cat.room(channel);
      await c.open();
      await _settle();
      expect(c.messages.single.mentions, [Mention(0, 4, ann.id)]);
    });

    test('a mention that the words do not show is not believed, and a build from before reads the name as words', () {
      final m = HangoutMessage.fromJson({'id': 'a', 'x': 'hey @Ann', 'at': 1, 'n': 'Bob', 'mn': [[4, 4, ann.id], [0, 3, cat.id], [4, 40, cat.id]]}, bob.id)!;
      expect(m.mentions, [Mention(4, 4, ann.id)], reason: 'only the one at an @ in the words');
      expect(m.mentionsOf(cat.id), isFalse, reason: 'Cat is named nowhere in the words: no hidden call');
      final sent = HangoutMessage(id: 'b', from: bob.id, name: 'Bob', text: 'hey @Ann', at: 1, mentions: const [Mention(4, 4, 'aa')]);
      final wire = sent.toJson();
      expect(wire['x'], 'hey @Ann', reason: 'what a build from before reads');
      expect(wire['mn'], [[4, 4, 'aa']]);
      expect(HangoutMessage(id: 'c', from: bob.id, name: 'Bob', text: 'plain', at: 1).toJson().containsKey('mn'), isFalse);
      // With words that came with space round them, and with files, where the words are `w`.
      expect(HangoutMessage.fromJson({'id': 'd', 'x': '  @Ann hi', 'at': 1, 'mn': [[2, 4, ann.id]]}, bob.id)!.mentions, [Mention(0, 4, ann.id)]);
      final withFiles = HangoutMessage.fromJson({'id': 'e', 'x': 'Sticker\n@Ann', 'w': '@Ann', 'st': 'love-03', 'at': 1, 'mn': [[0, 4, ann.id]]}, bob.id)!;
      expect(withFiles.mentions, [Mention(0, 4, ann.id)]);
      // Words cut short to the most a message holds take the mentions past the cut with them.
      final long = '${'a' * 3998} @Ann';
      expect(HangoutMessage.fromJson({'id': 'f', 'x': long, 'at': 1, 'mn': [[3999, 4, ann.id]]}, bob.id)!.mentions, isEmpty);
    });

    test('a mention of someone\'s phone is a mention of their paired computer too, known by the same username', () async {
      // Ann's phone and her computer, two installs that say one username.
      final phone = ann.room(channel)..username = 'ann';
      final desk = _Install(hub, 'Ann').room(channel)..username = 'ann';
      final o = owner.room(channel);
      await phone.open();
      await desk.open();
      await o.open();
      await _settle();
      expect(o.send('@Ann look', mentions: [Mention(0, 4, ann.id)]), isTrue);
      await _settle();
      expect(phone.mentionsMe(phone.messages.single), isTrue);
      expect(desk.mentionsMe(desk.messages.single), isTrue, reason: 'her computer heard her phone say its username');
      expect(o.mentionsMe(o.messages.single), isFalse);
      // Written on her phone, naming her computer: hers, not news to her.
      expect(phone.send('@Ann note to self', mentions: [Mention(0, 4, desk.me)]), isTrue);
      await _settle();
      expect(desk.mentionsMe(desk.messages.last), isFalse);
    });

    test('the chat says what it took in that it did not have, once', () async {
      final o = owner.room(channel), a = ann.room(channel);
      final heard = <String>[];
      a.onFresh = (fresh) => heard.addAll(fresh.map((m) => m.text));
      await o.open();
      await a.open();
      await _settle();
      expect(o.send('one'), isTrue);
      await _settle();
      expect(heard, ['one']);
    });

    test('a message from a build from before still reads, and one whose files can\'t be read shows its line', () {
      expect(HangoutMessage.fromJson({'id': 'a', 'x': 'hello', 'at': 1, 'n': 'Ann'}, ann.id)!.text, 'hello');
      expect(HangoutMessage.fromJson({'id': 'a', 'x': '', 'at': 1, 'n': 'Ann'}, ann.id), isNull);
      final broken = HangoutMessage.fromJson({'id': 'b', 'x': '📎 a.png', 'w': '', 'a': [{'id': 'nope'}], 'at': 1}, ann.id)!;
      expect(broken.files, isEmpty);
      expect(broken.text, '📎 a.png');
      expect(HangoutMessage.fromJson({'id': 'c', 'x': 'Sticker', 'st': '../../etc', 'at': 1}, ann.id)!.sticker, isNull, reason: 'a sticker name is a pack and a number, nothing else');
      final voice = HangoutMessage(id: 'v', from: ann.id, name: 'Ann', text: '', at: 1, files: [file('voice.m4a')], voice: true);
      expect(voice.toJson()['x'], '🎤 Voice message');
      expect(HangoutMessage.fromJson(voice.toJson(), ann.id)!.voice, isTrue);
    });

    test('a message too big for one packet lets its small pictures go; what was missed comes in lots that each fit', () {
      final big = [for (var i = 0; i < 10; i++) file('p$i.png', thumb: Uint8List.fromList(List.generate(SpaceFile.maxThumb, (j) => (i * 31 + j) & 0xff)))];
      final m = HangoutRoom.fitted(HangoutMessage(id: 'x', from: owner.id, name: 'Matt', text: 'lots', at: 1, files: big));
      expect(utf8.encode(jsonEncode({'t': 'msg', ...m.toJson()})).length, lessThanOrEqualTo(HangoutRoom.wireMost));
      expect(m.files, hasLength(10), reason: 'every file still goes');
      expect(m.files.where((f) => f.thumb != null), isNotEmpty, reason: 'as many pictures as fit stay');
      final lots = HangoutRoom.histLots([for (var i = 0; i < 6; i++) HangoutMessage(id: '$i', from: owner.id, name: 'Matt', text: '', at: i, files: m.files)]);
      expect(lots.length, greaterThan(1));
      expect(lots.expand((l) => l).length, 6);
      for (final l in lots) {
        expect(utf8.encode(jsonEncode({'t': 'hist', 'to': ann.id, 'm': l})).length, lessThan(HangoutRoom.wireMost + 1024));
      }
    });

    test('files go up first, then the message; one that fails is kept with a try again; someone who may not write sends nothing', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      final dir = await Directory.systemTemp.createTemp('space-files');
      addTearDown(() => dir.delete(recursive: true));
      final one = File('${dir.path}/beach.gif')..writeAsBytesSync(List.filled(4000, 1));
      final two = File('${dir.path}/notes.txt')..writeAsBytesSync(List.filled(10, 2));
      final up = _Uploads()..failing.add('notes.txt');
      final sent = a.sendFiles([(path: one.path, owned: false), (path: two.path, owned: false)], up, text: 'Look');
      expect(sent, isNotNull);
      expect(a.outgoing, [sent]);
      await _settle();
      expect(sent!.failed, isTrue);
      expect(sent.retryable, isTrue);
      expect(o.messages, isEmpty, reason: 'nothing is said until every file is there');
      expect(up.asked['beach.gif'], 1);
      expect(up.thumbMost, lessThanOrEqualTo(SpaceFile.maxThumb));

      up.failing.clear();
      a.retry(sent, up);
      await _settle();
      expect(a.outgoing, isEmpty);
      expect(up.asked['beach.gif'], 1, reason: 'the one that went up is not sent again');
      expect(up.asked['notes.txt'], 2);
      expect(o.messages.single.files.map((f) => f.name), ['beach.gif', 'notes.txt']);
      expect(o.messages.single.text, 'Look');
      expect(o.messages.single.id, sent.id);
      expect(a.messages.single.id, sent.id);

      // Not sent after all: its files are let go of.
      final gone = a.sendFiles([(path: two.path, owned: false)], up..failing.add('notes.txt'));
      await _settle();
      a.discard(gone!, up);
      expect(a.outgoing, isEmpty);
      expect(up.dropped, ['notes.txt']);

      // A role without Send messages: no files, no sticker (the rule: HangoutRoom.mayWrite).
      final member = o.roster.roleById(Role.member)!;
      expect(await o.saveRole(member.copyWith(perms: {...member.perms}..remove(Perm.chat))), isTrue);
      await _settle();
      expect(a.mayWrite, isFalse);
      expect(a.sendFiles([(path: one.path, owned: false)], up), isNull);
      expect(a.sendWith(sticker: 'love-03'), isFalse);
    });

    // Matt, 2026-12-02: "the threads compose should use the same one as the main chat": a thread takes what the chat
    // does, so files, a voice message and a sticker go into it as words do.
    test('files, a voice message and a sticker go into a thread: on their way as its own, and there for everyone once sent', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.send('Who has the map?'), isTrue);
      await _settle();
      final root = a.messages.single.id;
      final dir = await Directory.systemTemp.createTemp('space-thread-files');
      addTearDown(() => dir.delete(recursive: true));
      final map = File('${dir.path}/map.png')..writeAsBytesSync(List.filled(4000, 1));
      final note = File('${dir.path}/voice.m4a')..writeAsBytesSync(List.filled(900, 2));
      final up = _Uploads()..failing.add('map.png');
      final going = a.sendFiles([(path: map.path, owned: false)], up, text: 'Here', thread: root);
      await _settle();
      expect((going!.thread, going.failed, a.outgoing.single.thread), (root, true, root), reason: 'held up, it is the thread\'s own');
      expect(a.threadOf(root), isEmpty);
      up.failing.clear();
      a.retry(going, up);
      await _settle();
      expect(a.outgoing, isEmpty);
      expect(a.sendFiles([(path: note.path, owned: false)], up, voice: true, thread: root), isNotNull);
      // The voice note is read from the disk, which under a whole suite's load takes longer than a settle: waited for, so
      // the sticker comes after it as it does for a person (it once came first).
      for (var i = 0; i < 200 && a.threadOf(root).length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(a.threadOf(root).length, 2, reason: 'the voice note sent');
      expect(a.sendWith(sticker: 'love-03', thread: root), isTrue);
      await _settle();
      for (final r in [a, o]) {
        final replies = r.threadOf(root);
        expect([for (final m in replies) (m.text, m.thread, m.reply?.id, m.files.length, m.voice, m.sticker)], [('Here', root, root, 1, false, null), ('', root, root, 1, true, null), ('', root, root, 0, false, 'love-03')]);
        expect(r.timeline.map((m) => m.id), [root], reason: 'none of them is in the chat');
      }
    });
  });

  group('moderation', () {
    test('the roster reaches someone who comes in later, and a forged one sent to the room is ignored', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(await o.setRole(ann.id, Role.moderator), isTrue);
      await o.close();
      await _settle();
      // The owner is gone; Bob comes in and takes the roster from Ann.
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(b.roster.version, o.roster.version);
      expect(b.roster.roleOf(ann.id).id, Role.moderator);

      // Cat signs a roster making himself admin and banning Ann: no one takes it.
      final c = cat.room(channel);
      await c.open();
      await _settle();
      final forged = await b.roster.next(assigned: {cat.id: Role.admin}, banned: {ann.id}).signedBy(cat.id, cat.keys.public, (m) async => NetCrypto.sign(cat.keys, m));
      expect(await c.setRole(ann.id, Role.member), isFalse, reason: 'a member can\'t change roles');
      expect(await c.ban(ann.id), isFalse);
      // Sent by hand, as a modified app would.
      cat.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'roster', 'r': forged.toJson()}))));
      cat.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'kick', 'to': ann.id}))));
      await _settle();
      expect(b.roster.banned, isEmpty);
      expect(a.putOut, isNull);
    });

    test('a moderator removes a member, who leaves; a member can\'t remove anyone', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(b.remove(ann.id), isFalse);
      await o.setRole(bob.id, Role.moderator);
      await _settle();
      expect(b.remove(ann.id), isTrue);
      await _settle();
      expect(a.putOut, contains('removed'));
      // And she can't remove him back.
      expect(a.remove(bob.id), isFalse);
    });

    test('a ban keeps someone out for good: put out now, their messages not shown, refused next time', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(await o.ban(bob.id), isTrue);
      await _settle();
      expect(b.putOut, contains('banned'));
      expect(a.roster.banned, contains(bob.id));
      expect(b.send('let me back'), isFalse);
      await b.close();
      await _settle();
      final again = bob.room(channel);
      await again.open();
      expect(again.putOut, contains('banned'), reason: 'his own device kept the roster that bans him');
    });

    test('muted for everyone: a moderator\'s mute holds while they are there, an admin\'s stands in the roster', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      await o.setRole(ann.id, Role.moderator);
      await _settle();
      expect(await a.muteForAll(bob.id, true), isTrue);
      await _settle();
      expect(o.heard(bob.id), isFalse);
      expect(b.heard(bob.id), isFalse, reason: 'his own device locks his microphone');
      await a.muteForAll(bob.id, false);
      await _settle();
      expect(o.heard(bob.id), isTrue);
      // The owner's mute is in the roster.
      expect(await o.muteForAll(bob.id, true), isTrue);
      await _settle();
      expect(a.roster.muted, contains(bob.id));
      expect(a.heard(bob.id), isFalse);
      // A moderator can't unmute what an admin muted in the roster: the roster still says so.
      await a.muteForAll(bob.id, false);
      await _settle();
      expect(o.heard(bob.id), isFalse);
    });

    // GMFB-49 (Kevin: "admins/ moderators can mute users if needed while not allowing that user to unmute themselves").
    test('a moderator\'s mute holds for someone who comes in later, the muted can\'t lift it, and an admin can', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      await o.setRole(ann.id, Role.moderator);
      await _settle();
      expect(await a.muteForAll(bob.id, true), isTrue);
      await _settle();
      expect(b.mutedForAll(bob.id), isTrue);
      expect(b.micLockedWhy, contains('muted you for everyone'));
      expect(a.micLockedWhy, isNull);
      // He can't unmute himself, whatever his app says to the room.
      expect(await b.muteForAll(bob.id, false), isFalse);
      bob.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'mute', 'who': bob.id, 'on': false}))));
      await _settle();
      expect(o.heard(bob.id), isFalse);
      // Cat comes in afterwards: her app silences him too.
      final c = cat.room(channel);
      await c.open();
      await _settle();
      expect(c.heard(bob.id), isFalse, reason: 'told of the mute by the moderator there');
      expect(c.mutedForAll(bob.id), isTrue);
      // The owner lifts the moderator's mute: everyone hears him again.
      expect(o.mutedForAll(bob.id), isTrue);
      expect(await o.muteForAll(bob.id, false), isTrue);
      await _settle();
      for (final r in [o, a, b, c]) {
        expect(r.heard(bob.id), isTrue);
        expect(r.mutedForAll(bob.id), isFalse);
      }
      expect(b.micLockedWhy, isNull);
    });

    test('an admin edits a role and adds one; the newcomers\' role can be changed', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(await o.saveRole(const Role(id: 'dj', name: 'DJ', rank: 15, perms: {Perm.speak, Perm.chat, Perm.video})), isTrue);
      expect(await o.setNewcomer('dj'), isTrue);
      await _settle();
      expect(a.roster.ranked.map((r) => r.name), ['Admin', 'Moderator', 'DJ', 'Member']);
      expect(a.roster.roleOf(ann.id).id, 'dj');
      expect(a.can(Perm.invite), isFalse);
      // Admin keeps every permission whatever is saved: every one a space of this kind has. Adding and managing files
      // are a Files space's alone (Perm.of, HangoutRoom.saveRole), so this voice space's admin is not given them; the
      // test asked for Perm.values from before those two were added.
      await o.saveRole(o.roster.roleById(Role.admin)!.copyWith(perms: {Perm.chat}));
      // Comment aside, which Send messages covers (Perm.tidy).
      expect(o.roster.roleById(Role.admin)!.perms, Perm.of(channel.kind).difference({Perm.comment}));
      expect(o.roster.roleById(Role.admin)!.perms.intersection(Perm.files), isEmpty);
      expect(await o.deleteRole('dj'), isFalse, reason: 'newcomers have it');
      await o.setNewcomer(Role.member);
      expect(await o.deleteRole('dj'), isTrue);
    });

    // GMFB-29, from the Uplink gap review: "A stage/stream mode: some people speak, many listen, with a listener count".
    test('a stage: newcomers listen, someone brought up speaks, and ending it lets everyone speak again', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      await o.open();
      await a.open();
      await b.open();
      await _settle();
      expect(o.stage, isFalse);
      expect(await a.setStage(true), isFalse, reason: 'only whoever manages the space');

      expect(await o.setStage(true), isTrue);
      await _settle();
      for (final r in [o, a, b]) {
        expect(r.stage, isTrue);
        expect(r.listens(ann.id), isTrue);
        expect(r.listens(bob.id), isTrue);
        expect(r.listens(owner.id), isFalse, reason: 'the owner speaks');
      }
      expect(a.heard(ann.id), isFalse, reason: 'a listener is not heard');
      expect(a.can(Perm.chat), isTrue, reason: 'a listener may still write in the chat');

      expect(await o.setSpeaker(ann.id, true), isTrue);
      await _settle();
      expect(b.listens(ann.id), isFalse);
      expect(b.heard(ann.id), isTrue);
      expect(await o.setSpeaker(ann.id, false), isTrue);
      await _settle();
      expect(b.listens(ann.id), isTrue, reason: 'back to the audience');

      expect(await o.setStage(false), isTrue);
      await _settle();
      expect(b.stage, isFalse);
      expect(b.listens(ann.id), isFalse);
      expect(b.heard(ann.id), isTrue, reason: 'everyone who was listening is a member again');
      expect(b.roster.roleOf(ann.id).id, Role.member);
    });
  });

  // Matt, 2026-11-19: "add Polls as a default feature".
  group('polls', () {
    test('a poll is asked as a message; votes are counted on each device, one per person, the latest theirs; a latecomer gets them', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(o.sendPoll('  Pizza or tacos?  ', PollSpec.of(['Pizza', 'Tacos', '  '])!), isTrue);
      await _settle();
      final poll = a.messages.single;
      expect(poll.text, 'Pizza or tacos?');
      expect(poll.poll, const PollSpec(options: ['Pizza', 'Tacos']));
      expect(poll.summary, '📊 Poll · Pizza or tacos?', reason: 'a list\'s preview');
      expect(poll.toJson()['x'], '📊 Poll\nPizza or tacos?', reason: 'what a build from before shows');

      expect(a.vote(poll, [1]), isTrue);
      await _settle();
      expect(o.tally(o.messages.single).counts, [0, 1]);
      expect(a.tally(poll).mine, [1]);
      // Ann changes her mind; still one vote of hers.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      a.vote(poll, [0, 1]);
      await _settle();
      expect(o.tally(o.messages.single).counts, [1, 0], reason: 'one answer where only one may be chosen');
      expect(o.tally(o.messages.single).voters, 1);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      o.vote(o.messages.single, [0]);
      await _settle();
      expect(a.tally(poll).counts, [2, 0]);

      // Bob comes later and is told every vote with the poll.
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(b.tally(b.messages.single).counts, [2, 0]);
      expect(b.tally(b.messages.single).voters, 2);

      // Ann takes hers back.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      a.vote(poll, []);
      await _settle();
      expect(b.tally(b.messages.single).voters, 1);
      expect(o.tally(o.messages.single).counts, [1, 0]);
    });

    test('where more than one may be chosen each counts; votes are kept with the room; a vote for no answer it has is nothing', () async {
      final o = owner.room(channel);
      await o.open();
      expect(o.sendPoll('Which days?', PollSpec.of(['Fri', 'Sat', 'Sun'], multi: true)!), isTrue);
      final poll = o.messages.single;
      o.vote(poll, [2, 0, 0, 9]);
      expect(o.tally(poll).mine, [0, 2]);
      expect(o.tally(poll).counts, [1, 0, 1]);
      await o.close();
      // Opened again from what the device kept.
      final again = owner.room(channel);
      await again.open();
      expect(again.tally(again.messages.single).mine, [0, 2]);
    });

    test('a poll needs a question and two answers; at most ten, each cut to its length', () {
      expect(PollSpec.of(['Only one']), isNull);
      expect(PollSpec.fromJson({'o': ['a']}), isNull);
      final many = PollSpec.of([for (var i = 0; i < 14; i++) 'Answer $i', 'x' * 200])!;
      expect(many.options, hasLength(PollSpec.most));
      expect(PollSpec.fromJson({'o': ['a', 'b' * 200]})!.options.last.length, PollSpec.optionMost);
      expect(PollSpec.fromJson({'o': ['a', 'b'], 'm': 1})!.multi, isTrue);
    });
  });

  // Matt, 2026-12-04: "a lot of messages we send on phone are lost on desktop" and "the general chat where a bunch of
  // messages are missing".
  group('nothing said is lost between connections', () {
    test('a message written while the relay can\'t be reached waits, and goes as soon as the room is joined again', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      owner.route.down = true;
      expect(o.send('Written on the phone in a tunnel'), isTrue);
      await _settle();
      expect(o.messages.map((m) => m.text), ['Written on the phone in a tunnel'], reason: 'shown as written');
      expect(a.messages, isEmpty);
      expect(o.unsent, 1);
      // A restart in between keeps it.
      expect(owner.room(channel).unsent, 1, reason: 'kept with the space\'s other things');
      owner.route.down = false;
      owner.route.dropAndComeBack(hub.rooms.keys.single);
      await _settle();
      expect(a.messages.map((m) => m.text), ['Written on the phone in a tunnel']);
      expect(o.unsent, 0);
      expect(o.messages.length, 1, reason: 'taken once');
    });

    test('catching up asks by the ids held, so a message missed between two it has comes too', () {
      HangoutMessage m(String id, int at) => HangoutMessage(id: id, from: 'x', name: 'X', text: id, at: at);
      final held = [m('aaaaaaaaaaaaaaaa1', 1), m('bbbbbbbbbbbbbbbb2', 2), m('cccccccccccccccc3', 3), m('dddddddddddddddd4', 4)];
      final asked = {'since': 4, 'from': 1, 'have': [HangoutRoom.syncMark('aaaaaaaaaaaaaaaa1'), HangoutRoom.syncMark('dddddddddddddddd4')]};
      expect(HangoutRoom.missedBy(held, asked).map((x) => x.id), ['bbbbbbbbbbbbbbbb2', 'cccccccccccccccc3'], reason: 'the gap, though nothing is newer than its newest');
      expect(HangoutRoom.missedBy(held, {'since': 2}).map((x) => x.id), ['cccccccccccccccc3', 'dddddddddddddddd4'], reason: 'a build from before asks by its newest alone');
      expect(HangoutRoom.missedBy(held, {'since': 4, 'from': 3, 'have': [HangoutRoom.syncMark('dddddddddddddddd4')]}).map((x) => x.id), ['cccccccccccccccc3'], reason: 'nothing before its oldest, where it holds all it keeps');
    });

    test('in the room: a gap left while away is filled when it comes back, after its own message moved past it', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      o.send('one');
      await _settle();
      // Ann's phone out of the room: what is said meanwhile never reaches it.
      final room = hub.rooms.keys.single;
      final annRoute = hub.rooms[room]!.remove(ann.id)!;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      o.send('two, missed');
      await _settle();
      await Future<void>.delayed(const Duration(milliseconds: 2));
      // Ann writes before she is back in: hers is newer than what she missed.
      ann.route.down = true;
      a.send('three, from Ann');
      await _settle();
      ann.route.down = false;
      hub.rooms[room]![ann.id] = annRoute;
      ann.route.dropAndComeBack(room);
      await _settle();
      expect(a.messages.map((m) => m.text), ['one', 'two, missed', 'three, from Ann']);
      expect(o.messages.map((m) => m.text), ['one', 'two, missed', 'three, from Ann']);
    });
  });
}
