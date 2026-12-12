import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/automod_screens.dart';
import 'package:ghost_messaging/automod/automod.dart';
import 'package:ghost_messaging/automod/automod_ai.dart';
import 'package:ghost_messaging/automod/automod_signed.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart';
import 'package:glacier/glacier.dart';

/// The automod (lib/automod/; Matt, 2026-12-11: "building in an Automod into our circles and the SDK to prevent hate
/// speech, racism, bad usernames ... avoid flagging every message but it should be trusted to block most").
///
/// Its engine is the SDK's Dart one, copied (uplink-sdk dart/lib/src/automod.dart), and answers the SDK's shared
/// cases (test/automod_vectors.json, a copy of uplink-sdk vectors/automod.json) as every Uplink library must; the
/// relay's copy is the same file. The hub is stood in for as in hangout_test, keeping what the relay keeps.
class _Hub {
  final Map<String, Map<String, _Route>> rooms = {};

  /// Kept as the relay keeps them for whoever joins later (relay/lib/hub.dart keptFor), each from who sent it: what a
  /// room says to be kept (a message, an edit, a deletion, a vote, the roster, the description, the pin), told apart
  /// here by opening it with [keeps], the space's key. A device's history passes on only what it wrote itself.
  final Map<String, List<({String from, Uint8List bytes})>> kept = {};
  Uint8List? keeps;
  static const keptKinds = {'msg', 'edit', 'del', 'vote', 'roster', 'about', 'pin', 'automod', 'amok'};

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
  final v = jsonDecode(File('test/automod_vectors.json').readAsStringSync()) as Map;

  group('the engine answers the SDK\'s cases', () {
    test('messages', () {
      for (final c in v['messages'] as List) {
        final got = automodCheck(c['text'] as String, AutomodRules.fromJson(c['rules'] ?? const {}));
        final cats = {for (final r in got.reasons) r.category}.toList()..sort();
        expect({'action': got.action.name, 'severity': got.severity, 'categories': cats}, {'action': c['action'], 'severity': c['severity'], 'categories': c['categories']}, reason: jsonEncode(c['text']));
      }
    });

    test('names', () {
      for (final c in v['names'] as List) {
        final got = automodCheckName(c['name'] as String, AutomodRules.fromJson(c['rules'] ?? const {}));
        expect(got.ok, c['ok'], reason: jsonEncode(c['name']));
        if (c['ok'] == false) expect(got.category, c['category'], reason: jsonEncode(c['name']));
      }
    });

    test('the signed rules and approval, byte for byte as the SDK writes them', () {
      final s = v['signed'] as Map, room = s['room'] as String;
      final a = SpaceAutomod.fromJson(s['rules']['packet'])!;
      expect(utf8.decode(SpaceAutomod.signedBytes(room, a.rules, a.version, a.by, a.byKey)), s['rules']['bytes']);
      expect(a.toJson(), s['rules']['packet']);
      final roster = Roster.first(a.byKey);
      expect(a.trustedFor(room, roster), isTrue);
      expect(a.trustedFor('another-room', roster), isFalse);
      expect(a.trustedFor(room, Roster.first(NetCrypto.hex(NetKeys.generate().public))), isFalse, reason: 'not the owner\'s');
      // The owner's, which start an epoch: later than any version without one.
      final e = SpaceAutomod.fromJson(s['epoch']['packet'])!;
      expect(utf8.decode(SpaceAutomod.signedBytes(room, e.rules, e.version, e.by, e.byKey, e.epoch, e.epochSig)), s['epoch']['bytes']);
      expect(e.toJson(), s['epoch']['packet']);
      expect(e.trustedFor(room, roster), isTrue);
      expect(e.trustedFor('another-room', roster), isFalse);
      expect(e.newerThan(a), isTrue);
      expect(a.newerThan(e), isFalse);
      final ok = AutomodApproval.fromJson(s['approval']['packet'])!, text = s['approval']['text'] as String;
      expect(utf8.decode(AutomodApproval.signedBytes(room, ok.id, ok.edited, ok.by, ok.byKey, ok.words)), s['approval']['bytes']);
      expect(ok.toJson(), s['approval']['packet']);
      expect(ok.signedIn(room), isTrue);
      expect(ok.signedIn('another-room'), isFalse);
      expect(ok.covers(ok.edited, text), isTrue);
      expect(ok.covers(0, text), isTrue, reason: 'as it was before that edit');
      expect(ok.covers(ok.edited + 1, text), isFalse, reason: 'edited since');
      expect(ok.covers(ok.edited, '$text.'), isFalse, reason: 'other words');
    });

    test('a signed piece with a field missing, or a number out of its range, is not read', () {
      final s = v['signed'] as Map;
      final rules = (s['rules']['packet'] as Map).cast<String, Object?>(), epoch = (s['epoch']['packet'] as Map).cast<String, Object?>();
      final ok = (s['approval']['packet'] as Map).cast<String, Object?>();
      const past = 9007199254740992;
      for (final bad in [
        {...rules, 'v': 0}, {...rules, 'v': past}, {...rules, 'v': 1.5}, {...rules, 'v': '3'},
        {...rules, 'e': 0, 'es': epoch['es']}, {...rules, 'e': 5}, {...rules, 'es': epoch['es']}, {...rules, 'e': null, 'es': null},
        {...epoch, 'e': past}, {...epoch, 'e': -1}, {...epoch, 'es': 'ab'}, {...epoch}..remove('es'), {...epoch}..remove('e'),
      ]) {
        expect(SpaceAutomod.fromJson(bad), isNull, reason: '$bad');
      }
      for (final bad in [{...ok}..remove('h'), {...ok, 'h': 'ab'}, {...ok, 'h': null}, {...ok, 'e': -1}, {...ok, 'e': past}, {...ok, 'm': ''}, {...ok, 'm': 'x' * 65}]) {
        expect(AutomodApproval.fromJson(bad), isNull, reason: '$bad');
      }
    });

    test('what an approval covers: every word a message shows, the empty parts left out', () {
      HangoutMessage of(Map<String, Object?> j) => HangoutMessage.fromJson({'id': '0' * 16, 'x': '', 'at': 1, ...j}, 'ann')!;
      expect(automodTextOf(of({'x': 'hello'})), 'hello');
      expect(
        automodTextOf(of({
          'w': 'a trade',
          'em': [
            {
              'k': 'trade',
              'ti': 'BTC long',
              'fl': [{'n': 'Entry', 'v': '61,200'}, {'n': '', 'v': '3x'}],
              'ac': [{'l': 'Open', 'u': 'https://example.com/t/1'}, {'l': 'Copy', 'id': 'copy'}],
              'ft': 'paper',
            },
            {'k': 'order', 'ds': 'filled'},
          ],
        })),
        'a trade\nBTC long\npaper\nEntry 61,200\n3x\nOpen\nCopy\norder\nfilled',
      );
      expect(automodTextOf(of({'w': 'where to?', 'pl': {'o': ['the pub', 'home']}})), 'where to?\nthe pub\nhome');
    });

    test('a message\'s words, as the SDK reads them for the automod and for an approval', () {
      // Those no app writes (a poll's answers of other kinds, files with no key) read differently here: what is shown
      // here is what is read, and an approval of one read otherwise there just isn't taken.
      final shown = (v['texts'] as List).where((c) => !(c['about'] as String).startsWith(RegExp('a poll|files'))).toList();
      expect(shown, hasLength(greaterThanOrEqualTo(3)));
      for (final c in shown) {
        final m = HangoutMessage.fromJson((c['message'] as Map).cast(), 'someone')!;
        expect(automodTextOf(m), c['text'], reason: c['about'] as String);
        expect(automodWords(automodTextOf(m)), c['h'], reason: c['about'] as String);
      }
      // And a poll and files as the app writes them, read by the SDK in test/live/automod_sdk_live_test.dart.
    });

    test('the relay\'s copy is this one', () {
      for (final f in ['automod.dart', 'automod_lexicon.dart']) {
        expect(File('relay/lib/automod/$f').readAsStringSync(), File('lib/automod/$f').readAsStringSync(), reason: f);
      }
    });
  });

  group('in a space', () {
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

    List<String> texts(HangoutRoom r) => [for (final m in r.messages) m.text];

    test('blocked is never sent; held waits for the owner, who lets it through for everyone, a latecomer too', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();

      expect(a.automodRefuses('n1gg3r')?.reasons.first.category, 'slur');
      expect(a.send('n1gg3r'), isFalse, reason: 'blocked: not sent');
      await _settle();
      expect(texts(b), isNot(contains('n1gg3r')));
      expect(o.reviewable, isEmpty, reason: 'nothing went to be held');

      expect(a.send('you are a stupid bitch'), isTrue, reason: 'held: sent, and waits');
      await _settle();
      expect(texts(a), contains('you are a stupid bitch'), reason: 'its writer sees it');
      expect(a.heldOwn, hasLength(1));
      expect(texts(b), isNot(contains('you are a stupid bitch')), reason: 'another member isn\'t shown it');
      expect(b.mayReview, isFalse);
      expect(b.reviewable, isEmpty);
      expect(o.mayReview, isTrue);
      expect(o.reviewable.single.verdict.reasons.first.category, 'harassment');

      expect(await o.approve(o.reviewable.single), isTrue);
      await _settle();
      expect(texts(b), contains('you are a stupid bitch'), reason: 'let through for everyone');
      expect(o.reviewable, isEmpty);
      expect(a.heldOwn, isEmpty, reason: 'no longer marked held for its writer');

      // Someone who comes later is handed the message and its approval, as the relay kept them.
      final c = cat.room(channel);
      await c.open();
      await _settle();
      expect(texts(c), contains('you are a stupid bitch'));
      expect(c.heldMessages, isEmpty);
    });

    test('a member\'s own approval stands in nobody\'s way: the owner\'s counts all the same', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(a.send('you are a stupid bitch'), isTrue);
      await _settle();
      final id = b.heldMessages.single.message.id;

      // Ann signs one for her own message, edited far in the future, and says it as the app would.
      final forged = await AutomodApproval.sign(channel.chatRoom, id, 1 << 52, 'you are a stupid bitch', ann.id, ann.keys.public, KeysSigner(ann.keys).sign);
      ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'amok', 'a': forged.toJson()}))));
      await _settle();
      expect(b.heldMessages, hasLength(1), reason: 'hers doesn\'t count');

      expect(await o.approve(o.reviewable.single), isTrue);
      await _settle();
      expect(texts(b), contains('you are a stupid bitch'), reason: 'the owner\'s does');
    });

    test('an admin\'s rules heard before the roster that makes them one are taken with it; a member\'s own never', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      Future<void> say(_Install who, AutomodRules rules, int version) async {
        final signed = await SpaceAutomod.sign(channel.chatRoom, rules, version, who.id, who.keys.public, KeysSigner(who.keys).sign);
        who.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'automod', 'a': signed.toJson()}))));
        await _settle();
      }

      // Bob's own, far ahead; then Cat's, before she is an admin.
      await say(bob, const AutomodRules(level: AutomodLevel.off), 1000000);
      await say(cat, const AutomodRules(level: AutomodLevel.strict), 1);
      expect(a.automod.level, AutomodLevel.standard, reason: 'neither trusted yet');
      expect(await o.setRole(cat.id, Role.admin), isTrue);
      await _settle();
      expect(a.automod.level, AutomodLevel.strict, reason: 'Cat\'s, now she is an admin');
    });

    test('an approval lets through the words it was made of, not others its writer says under the same id', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(a.send('you are a stupid bitch'), isTrue);
      await _settle();
      final held = o.reviewable.single.message;
      expect(await o.approve(o.reviewable.single), isTrue);
      await _settle();
      // The same id and time with a slur, unsigned, as an app from before signatures would: kept by the relay ahead of
      // the first, so whoever comes later hears it first. (Under the first's own seal it is no message at all: below.)
      hub.kept[channel.chatRoom]!.insert(0, (from: ann.id, bytes: NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'msg', ...held.copyWith(unsealed: true).toJson(), 'x': 'all niggers out'})))));
      final b = bob.room(channel);
      await b.open();
      await _settle();
      expect(texts(b), isNot(contains('all niggers out')));
      expect(b.heldMessages.single.verdict.action, AutomodAction.block);
    });

    // Each message is signed by its writer too (lib/voice/space_seals.dart): what the automod holds keeps its seal,
    // and is checked like any other.
    test('a held message whose seal isn\'t its writer\'s leaves the review list', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(a.send('you are a stupid bitch'), isTrue);
      await _settle();
      final held = o.reviewable.single.message;
      expect(held.handable, isTrue, reason: 'held with its seal');
      ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'msg', ...held.toJson(), 'id': 'a' * 16}))));
      await _settle();
      expect([for (final h in o.heldMessages) h.message.id], [held.id], reason: 'the same words and seal under another id');
    });

    test('a held message let through, and one changed, are handed on signed by another member', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(a.send('you are a stupid bitch'), isTrue);
      await _settle();
      expect(await o.approve(o.reviewable.single), isTrue);
      await _settle();
      expect(a.send('i know where you live'), isTrue);
      await _settle();
      expect(a.edit(a.messages.last, 'see you saturday'), isTrue);
      await _settle();
      expect(texts(b), ['you are a stupid bitch', 'see you saturday']);
      expect([for (final m in b.messages) m.handable], [true, true]);
      // The relay has none of it, and only Bob is here to ask.
      hub.kept.clear();
      await a.close();
      await o.close();
      await _settle();
      final c = cat.room(channel);
      await c.open();
      await _settle();
      expect(texts(c), ['you are a stupid bitch', 'see you saturday'], reason: 'the owner\'s approval is handed on with them');
    });

    test('a held message taken away doesn\'t come back, from the relay or a device\'s history', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(a.send('i know where you live'), isTrue);
      await _settle();
      final held = b.heldMessages.single.message;
      expect(o.dismiss(o.reviewable.single), isTrue);
      await _settle();
      void say(Map<String, Object?> j) => ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode(j))));
      say({'t': 'msg', ...held.toJson()});
      say({'t': 'hist', 'm': [held.toStored()]});
      await _settle();
      for (final r in [o, b]) {
        expect(r.heldMessages, isEmpty);
        expect(texts(r), isNot(contains('i know where you live')));
      }
    });

    test('a message shown without its unfit quote keeps no seal, so it is never handed on as its writer\'s', () async {
      final a = ann.room(channel), b = bob.room(channel);
      await a.open();
      await b.open();
      await _settle();
      expect(a.send('he said it', reply: SpaceReply(id: '9' * 16, from: owner.id, name: 'Matt', text: 'all niggers out')), isTrue);
      expect(a.send('good morning'), isTrue);
      await _settle();
      HangoutMessage of(HangoutRoom r, String words) => r.messages.singleWhere((m) => m.text == words);
      expect(of(b, 'he said it').reply!.text, '…');
      expect(of(b, 'he said it').handable, isFalse);
      expect(of(b, 'good morning').handable, isTrue);
      expect(of(a, 'he said it').handable, isTrue, reason: 'its writer\'s own copy is whole');
    });

    test('an admin\'s rules at the highest version don\'t keep the owner from setting them', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel), c = cat.room(channel);
      for (final r in [o, a, b, c]) {
        await r.open();
      }
      await _settle();
      expect(await o.setRole(ann.id, Role.admin), isTrue);
      expect(await o.setRole(bob.id, Role.admin), isTrue);
      await _settle();
      // Said by a changed app of Ann's, whose own room here doesn't hear it.
      void say(Map<String, Object> j) => ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'automod', 'a': j}))));
      final most = await SpaceAutomod.sign(channel.chatRoom, const AutomodRules(level: AutomodLevel.off), automodNumberMost, ann.id, ann.keys.public, KeysSigner(ann.keys).sign);
      say(most.toJson());
      await _settle();
      expect(c.automod.level, AutomodLevel.off, reason: 'an admin\'s rules, as any');

      // Another admin can't go past it; the owner can, and admins go on from the owner's.
      expect(await b.setAutomod(const AutomodRules(level: AutomodLevel.relaxed)), isFalse);
      expect(await o.setAutomod(const AutomodRules(level: AutomodLevel.strict)), isTrue);
      await _settle();
      say(most.toJson());
      await _settle();
      for (final r in [o, a, b, c]) {
        expect(r.automod.level, AutomodLevel.strict, reason: 'the owner\'s epoch is later');
      }
      expect(await b.setAutomod(const AutomodRules(level: AutomodLevel.relaxed)), isTrue);
      await _settle();
      expect(c.automod.level, AutomodLevel.relaxed);

      // An epoch nobody but the owner signed is none.
      final forged = await SpaceAutomod.next(channel.chatRoom, const AutomodRules(level: AutomodLevel.off), null,
          owner: true, now: automodNumberMost, by: ann.id, publicKey: ann.keys.public, sign: KeysSigner(ann.keys).sign);
      say(forged!.toJson());
      await _settle();
      expect(c.automod.level, AutomodLevel.relaxed);

      // Someone who comes later, with rules of their own from before the owner's, is handed the newest.
      await c.close();
      expect(await o.setAutomod(const AutomodRules(level: AutomodLevel.strict)), isTrue);
      await _settle();
      hub.kept.clear();
      await c.open();
      await _settle();
      expect(c.automod.level, AutomodLevel.strict, reason: 'a later epoch, though a lower version than the one held');
    });

    test('rules signed wrongly under a name don\'t keep that one\'s own out', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      final cats = await SpaceAutomod.sign(channel.chatRoom, const AutomodRules(level: AutomodLevel.strict), 2, cat.id, cat.keys.public, KeysSigner(cat.keys).sign);
      for (final j in [{...cats.toJson(), 'v': 900}, cats.toJson()]) {
        bob.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'automod', 'a': j}))));
      }
      await _settle();
      expect(a.automod.level, AutomodLevel.standard, reason: 'Cat is no admin yet');
      expect(await o.setRole(cat.id, Role.admin), isTrue);
      await _settle();
      expect(a.automod.level, AutomodLevel.strict);
    });

    test('an admin removed takes their rules with them; what the next admin sets wins on every device', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(await o.setRole(ann.id, Role.admin), isTrue);
      expect(await o.setRole(bob.id, Role.admin), isTrue);
      await _settle();
      for (final level in [AutomodLevel.relaxed, AutomodLevel.strict, AutomodLevel.off]) {
        expect(await a.setAutomod(AutomodRules(level: level)), isTrue);
        await _settle();
      }
      expect(b.automod.level, AutomodLevel.off);
      expect(await o.setRole(ann.id, Role.member), isTrue);
      await _settle();
      expect(o.automod.level, AutomodLevel.standard);
      expect(b.automod.level, AutomodLevel.standard);
      expect(await b.setAutomod(const AutomodRules(level: AutomodLevel.strict)), isTrue);
      expect(b.ownAutomod!.version, 4, reason: 'goes on from Ann\'s third');
      await _settle();
      expect(o.automod.level, AutomodLevel.strict);
    });

    test('an edit is looked at however it comes: before its message, or in its writer\'s history', () async {
      final a = ann.room(channel), b = bob.room(channel);
      await a.open();
      await b.open();
      await _settle();
      void say(Map<String, Object> j) => ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode(j))));
      final at = DateTime.now().millisecondsSinceEpoch;
      say({'t': 'edit', 'id': 'e' * 16, 'x': 'all niggers out', 'ed': at + 1});
      say({'t': 'msg', 'id': 'e' * 16, 'x': 'good morning', 'n': 'Ann', 'at': at});
      await _settle();
      expect(texts(b), isEmpty);
      expect(b.heldMessages.single.message.text, 'all niggers out');

      say({'t': 'msg', 'id': 'f' * 16, 'x': 'good evening', 'n': 'Ann', 'at': at + 2});
      await _settle();
      expect(texts(b), ['good evening']);
      Map<String, Object> later(String x, int ed) => {'t': 'hist', 'm': [{'id': 'f' * 16, 'x': x, 'n': 'Ann', 'at': at + 2, 'ed': ed, 'f': ann.id}]};
      say(later('all niggers out', at + 3));
      await _settle();
      expect(texts(b), isEmpty);
      expect(b.heldMessages, hasLength(2));
      say(later('good night', at + 4));
      await _settle();
      expect(texts(b), ['good night'], reason: 'changed again, into what is fine');
    });

    test('what a message shows beside its words is fit to show: the words it quotes, a card\'s facts and buttons', () async {
      final o = owner.room(channel), b = bob.room(channel);
      await o.open();
      await b.open();
      await _settle();
      void say(Map<String, Object> j) => ann.route.send(channel.chatRoom, NetCrypto.seal(channel.key, utf8.encode(jsonEncode({'t': 'msg', 'n': 'Ann', ...j}))));
      expect(o.send('you are a stupid bitch'), isTrue, reason: 'the owner\'s words are not looked at');
      await _settle();
      final said = b.messages.single;
      // Quoted as it was said: shown. Words nobody said, or under a name unfit to show: not.
      say({'id': '1' * 16, 'x': 'rude', 'at': said.at + 1, 'rp': SpaceReply.of(said).toJson()});
      say({'id': '2' * 16, 'x': 'he said it', 'at': said.at + 2, 'rp': {'id': '9' * 16, 'f': owner.id, 'n': 'xX_n1gger_Xx', 'x': 'all niggers out'}});
      say({'id': '3' * 16, 'x': 'x', 'w': '', 'at': said.at + 3, 'em': [{'k': 'trade', 'ti': 'BTC', 'fl': [{'n': 'who', 'v': 'all niggers out'}]}]});
      say({'id': '4' * 16, 'x': 'x', 'w': '', 'at': said.at + 4, 'em': [{'k': 'trade', 'ti': 'BTC', 'ac': [{'l': 'all niggers out', 'u': 'https://example.com'}]}]});
      say({'id': '5' * 16, 'x': 'recording', 'at': said.at + 5, 'pn': {'p': 'recordcall', 'k': 'started', 'd': {'by': 'all niggers out'}}});
      await _settle();
      HangoutMessage at(String n) => b.messages.singleWhere((m) => m.id == n * 16);
      expect(at('1').reply!.text, 'you are a stupid bitch');
      expect(at('2').reply!.text, '…');
      expect(at('2').reply!.name, 'Member ${owner.id.substring(0, 4)}');
      expect(at('5').note, isNull);
      expect({for (final h in b.heldMessages) h.message.id}, {'3' * 16, '4' * 16});
    });

    test('a message changed into one the automod holds is taken out of sight; a held one changed into a fine one is shown', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(a.send('see you friday'), isTrue);
      await _settle();
      final sent = a.messages.last;
      expect(a.edit(sent, 'i know where you live'), isTrue, reason: 'held, not blocked: changed');
      await _settle();
      expect(texts(b), isNot(contains('i know where you live')));
      expect(texts(b), isNot(contains('see you friday')), reason: 'not left as it was either');
      expect(o.reviewable.single.message.text, 'i know where you live');
      expect(a.edit(a.messages.last, 'see you saturday'), isTrue);
      await _settle();
      expect(texts(b), contains('see you saturday'));
      expect(o.reviewable, isEmpty);
      // Changed into what is blocked (a death threat is): not changed at all.
      expect(a.edit(a.messages.last, 'kys'), isFalse);
      expect(a.edit(a.messages.last, 'i will kill you'), isFalse);
    });

    test('the owner removes a held message: gone for everyone; a moderator lets through only those below them', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(await o.setRole(bob.id, Role.moderator), isTrue);
      await _settle();
      expect(b.mayReview, isTrue);
      expect(a.send('i know where you live'), isTrue);
      await _settle();
      expect(b.reviewable, hasLength(1), reason: 'a moderator reviews a member\'s');
      expect(o.dismiss(o.reviewable.single), isTrue);
      await _settle();
      expect(b.heldMessages, isEmpty, reason: 'removed everywhere');
      expect(texts(b), isNot(contains('i know where you live')));
      // A moderator's own words are never looked at.
      expect(b.send('you are a stupid bitch'), isTrue);
      await _settle();
      expect(texts(a), contains('you are a stupid bitch'));
    });

    test('an unfit name is shown as a stand-in; the owner sets the space\'s rules, signed, and only they can', () async {
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      b.name = 'xX_n1gger_Xx';
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(a.present[bob.id]?.name, 'Member ${bob.id.substring(0, 4)}');
      expect(b.send('hello'), isTrue);
      await _settle();
      expect(a.messages.last.name, 'Member ${bob.id.substring(0, 4)}');

      expect(await a.setAutomod(const AutomodRules(level: AutomodLevel.off)), isFalse, reason: 'a member can\'t');
      expect(await o.setAutomod(const AutomodRules(level: AutomodLevel.strict, block: ['mixtape'])), isTrue);
      await _settle();
      expect(a.automod.level, AutomodLevel.strict);
      expect(a.automodRefuses('buy my MIXTAPES'), isNotNull, reason: 'the space\'s own word');
      expect(a.send('this is fucking great'), isTrue, reason: 'held at strict');
      await _settle();
      expect(texts(b), isNot(contains('this is fucking great')));
      // Back to standard: what it held that standard lets through is shown.
      expect(await o.setAutomod(const AutomodRules()), isTrue);
      await _settle();
      expect(texts(b), contains('this is fucking great'));
      // A latecomer is handed the rules.
      final c = cat.room(channel);
      await c.open();
      await _settle();
      expect(c.automod, const AutomodRules());
    });

    test('in a circle\'s space the circle says the rules and who moderates', () async {
      var rules = const AutomodRules();
      final o = owner.room(channel), a = ann.room(channel), b = bob.room(channel);
      for (final r in [o, a, b]) {
        r.circleAutomod = () => rules;
        r.moderates = (id) => id == cat.id;
      }
      for (final r in [o, a, b]) {
        await r.open();
      }
      await _settle();
      expect(await o.setAutomod(const AutomodRules(level: AutomodLevel.off)), isFalse, reason: 'the circle\'s list says it');
      expect(a.send('you are a stupid bitch'), isTrue);
      await _settle();
      expect(texts(b), isNot(contains('you are a stupid bitch')));
      rules = const AutomodRules(level: AutomodLevel.relaxed);
      b.automodChanged();
      expect(texts(b), contains('you are a stupid bitch'), reason: 'relaxed holds nothing');
    });

    test('a held message is kept for review across a restart', () async {
      final o = owner.room(channel), a = ann.room(channel);
      await o.open();
      await a.open();
      await _settle();
      expect(a.send('show me your tits'), isTrue);
      await _settle();
      expect(o.reviewable, hasLength(1));
      await o.close();
      final again = HangoutRoom(channel: channel, route: owner.route, name: 'Matt', signer: KeysSigner(owner.keys), store: owner.store);
      expect(again.reviewable.single.message.text, 'show me your tits');
    });
  });

  group('its screens', () {
    late TokenSheet sheet;

    setUpAll(() async {
      final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
      await loader.load();
      sheet = await loadTokenSheet(more: const ['assets/css/ink.css', 'assets/css/app.css']);
      installSettingsStyles(sheet);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    });

    /// [child] as a page of the app, with a navigator under it and somewhere for its toasts.
    Future<void> page(WidgetTester tester, Widget child, {String theme = 'light'}) async {
      tester.view.physicalSize = const Size(390, 800) * 2.0;
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final app = AppState()
        ..setTheme(theme)
        ..setLook(Look.ghost);
      await tester.pumpWidget(AppScope(
        state: app,
        child: WidgetsApp(
          key: ValueKey('page-$theme-${identityHashCode(child)}'),
          color: const Color(0xFF4F5BD5),
          debugShowCheckedModeBanner: false,
          builder: (context, nav) => GlacierTheme(
            sheet: sheet,
            attrs: ghostAttrs(app, 'mobile'),
            typography: ghostTypography('noto'),
            child: InkOverrides(child: GlacierToastProvider(child: Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg'), child: nav!)))),
          ),
          onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (context, _, _) => child),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('a space\'s automod: what it held, let through from the list for everyone; its level set by the owner', (tester) async {
      final hub = _Hub(), owner = _Install(hub, 'Matt'), ann = _Install(hub, 'Ann');
      final channel = VoiceChannel.make('Friday hang', owner: owner.key);
      hub.keeps = Uint8List.fromList(channel.key);
      late HangoutRoom o, a;
      await tester.runAsync(() async {
        o = owner.room(channel);
        a = ann.room(channel);
        await o.open();
        await a.open();
        await _settle();
        a.send('you are a stupid bitch');
        await _settle();
      });

      for (final theme in ['dark', 'light']) {
        await page(tester, SpaceAutomodScreen(room: o), theme: theme);
        expect(tester.takeException(), isNull, reason: theme);
        expect(find.text('1 HELD FOR REVIEW'), findsOneWidget);
        expect(find.text('you are a stupid bitch'), findsOneWidget);
        expect(find.text('Held · Abuse'), findsOneWidget, reason: 'why it is held');
      }

      await tester.tap(find.text('you are a stupid bitch'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(find.text('Let it through').last);
      // The sheet goes, then its choice is made: signed, said, and heard back.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await _settle();
        });
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(o.reviewable, isEmpty);
      expect(a.heldOwn, isEmpty, reason: 'let through for its writer too');
      expect(find.text('Nothing is waiting'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('automod-level-strict')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await _settle();
      });
      await tester.pump(const Duration(milliseconds: 100));
      expect(o.automod.level, AutomodLevel.strict);
      expect(a.automod.level, AutomodLevel.strict, reason: 'signed, and taken by everyone in the space');

      // Swearing blocked whatever the level does, chosen by kind: signed, and taken by everyone.
      await tester.ensureVisible(find.byKey(const ValueKey('automod-kind-profanity')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey('automod-kind-profanity')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.tap(find.text('Blocked').last);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await _settle();
        });
      }
      expect(o.automod.kinds, {'profanity': AutomodAction.block});
      expect(a.automod.kinds, {'profanity': AutomodAction.block});
      expect(automodCheck('this is fucking great', a.automod).action, AutomodAction.block);
      expect(a.send('this is fucking great'), isFalse, reason: 'refused on the writer\'s own device');

      // A member sees the rules, and can't change them.
      await page(tester, SpaceAutomodScreen(room: a));
      expect(find.text('1 HELD FOR REVIEW'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('automod-level-off')));
      await tester.runAsync(_settle);
      expect(a.automod.level, AutomodLevel.strict);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('a moderator\'s model', () {
    test('its answer is read alike from any model', () {
      expect(automodAiRead('FINE - it quotes the word')?.call, AutomodAiCall.fine);
      expect(automodAiRead('Breaks — a slur at someone')?.why, 'a slur at someone');
      expect(automodAiRead('**UNSURE**: no context')?.call, AutomodAiCall.unsure);
      expect(automodAiRead('I think it is fine'), isNull);
      expect(LocalServerReviewer.local(Uri.parse('http://127.0.0.1:11434/v1')), isTrue);
      expect(LocalServerReviewer.local(Uri.parse('https://api.example.com/v1')), isFalse, reason: 'nothing leaves the computer');
    });
  });
}
