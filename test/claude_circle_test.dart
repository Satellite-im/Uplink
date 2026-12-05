import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/claude.dart';
import 'package:ghost_messaging/circles/claude_fix.dart';
import 'package:ghost_messaging/circles/claude_notion.dart';
import 'package:ghost_messaging/circles/claude_voice.dart';
import 'package:ghost_messaging/platform_info.dart';
import 'package:ghost_messaging/notion/notion.dart';
import 'package:ghost_messaging/mentions.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/forward_secrecy.dart' show MemoryFsStore;
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// Claude in a circle (lib/circles/claude.dart; Matt, 2026-12-01: "add the ability to add claude to a Circle so users in
/// that circle (if they have permission) can mention @claude and then ask a question and claude will reply the admin of
/// the server should be able to set the anthropic api key").

Future<CircleManifest> _sign(CircleManifest m, NetKeys k) => m.signedBy(k.id, k.public, (b) async => NetCrypto.sign(k, b));

class _Route implements VoiceRoute {
  _Route(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

typedef _Asked = ({String method, Uri url, Map<String, String> headers, String? body});

class _Speaker implements ClaudeSpeaker {
  _Speaker(this._id, this.room);
  final String _id;
  final HangoutRoom room;
  @override
  Future<String> id() async => _id;
  @override
  Future<HangoutRoom?> roomFor(VoiceChannel channel) async {
    await room.open();
    return room;
  }
}

int now0() => DateTime.now().millisecondsSinceEpoch;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NetKeys owner, member;
  final general = CircleSpace(seed: 'd1' * 32, name: 'general', kind: SpaceKind.text, section: 'Chat');
  const key = 'sk-ant-api03-abcdefghijklmnopqrstuvwxyz0123';

  setUp(() {
    owner = NetKeys.generate();
    member = NetKeys.generate();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
  });
  tearDown(() async {
    Circles.instance.signerOverride = null;
    await Circles.instance.clear();
  });

  /// The circle, owned by [owner], with Claude answering from [host] (none: Claude off) and everyone given [everyone].
  Future<Circle> circle({String? host, Set<CirclePerm>? everyone, NetKeys? as}) async {
    var m = CircleManifest(owner: NetCrypto.hex(owner.public), version: 1, name: 'Night Owls', hue: 'indigo', spaces: [general]);
    if (host != null) m = m.next(extra: m.withPlugin(ClaudeCircle.pluginId, on: true, choices: {'h': host, 'hn': 'Ava\'s Mac', 'm': 'claude-sonnet-5-5'}));
    if (everyone != null) m = m.next(extra: m.withRoles(everyone: everyone));
    m = await _sign(m, owner);
    Circles.instance.signerOverride = KeysSigner(as ?? owner);
    final c = Circle(seed: 'c7' * 32, owner: m.owner, manifest: m);
    Circles.instance.join(c);
    return Circles.instance.bySeed(c.seed)!;
  }

  HangoutRoom roomOf(Circle c, NetKeys as, List<HangoutMessage> had) {
    final channel = c.channelOf(general);
    final store = MemoryHangoutStore()..keepMessages(channel.chatRoom, had);
    return HangoutRoom(channel: channel, route: _Route(as.id), name: 'Ava', signer: KeysSigner(as), store: store);
  }

  int now() => DateTime.now().millisecondsSinceEpoch;

  HangoutMessage said(String text, {String? id, String? from, String name = 'Maya', List<Mention> mentions = const [], int? at}) =>
      HangoutMessage(id: id ?? NetCrypto.hex(NetCrypto.randomBytes(6)), from: from ?? member.id, name: name, text: text, at: at ?? now(), mentions: mentions);

  ({ClaudeHost host, List<_Asked> asked}) hostWith({int status = 200, String? answer, Map<String, Object?>? body}) {
    final asked = <_Asked>[];
    final host = ClaudeHost.forTest(
      secrets: MemoryFsStore()..kept['claude_key_${'c7' * 32}'] = key,
      send: (method, url, headers, b) async {
        asked.add((method: method, url: url, headers: headers, body: b));
        return (status: status, body: jsonEncode(body ?? {'stop_reason': 'end_turn', 'content': [{'type': 'text', 'text': answer ?? 'Four.'}]}));
      },
    );
    return (host: host, asked: asked);
  }

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('a question to @Claude goes from the answering device to Anthropic with the chat before it, and the answer comes back as Claude\'s reply', () async {
    final c = await circle(host: owner.id);
    final before = said('anyone know what 2+2 is?', name: 'Jo', at: now() - 1000);
    final q = said('@Claude what is 2+2?', mentions: const [Mention(0, 7, claudeMentionId)]);
    final room = roomOf(c, owner, [before, q]);
    final h = hostWith(answer: '2 + 2 is **4**.');
    h.host.heard(room, [q]);
    await settle();
    final a = h.asked.single;
    expect([a.method, '${a.url}'], ['POST', 'https://api.anthropic.com/v1/messages']);
    expect(a.headers['x-api-key'], key);
    expect(a.headers['anthropic-version'], ClaudeHost.version);
    final body = jsonDecode(a.body!) as Map;
    expect(body['model'], 'claude-sonnet-5-5', reason: 'the circle\'s choice');
    expect(body['fallbacks'], 'default');
    expect(body['system'], contains('"Night Owls"'));
    final asked = ((body['messages'] as List).single as Map)['content'] as String;
    expect(asked, contains('Jo: anyone know what 2+2 is?'));
    expect(asked, endsWith('Maya asks you: what is 2+2?'));
    final answer = room.messages.last;
    expect([answer.from, answer.name, answer.text, answer.note?.plugin, answer.reply?.id], [owner.id, claudeName, '2 + 2 is **4**.', 'claude', q.id]);
    expect(ClaudeCircle.isAnswer(answer, room.channel), isTrue);
    // Heard again (the history handed back), it is not answered twice.
    h.host.heard(room, [q]);
    await settle();
    expect(h.asked, hasLength(1));
  });

  test('"@claude" typed asks too; a message that only names Claude, an old question, or a device that doesn\'t answer for the circle asks nothing', () async {
    expect(ClaudeCircle.asks(said('hey @claude, summarise this')), isTrue);
    expect(ClaudeCircle.question(said('hey @claude, summarise this')), 'hey , summarise this');
    expect(ClaudeCircle.asks(said('I asked Claude yesterday')), isFalse);
    expect(ClaudeCircle.asks(said('mail me at a@claude.ai')), isFalse);

    final c = await circle(host: owner.id);
    final old = said('@claude still there?', at: now() - const Duration(minutes: 6).inMilliseconds);
    final room = roomOf(c, owner, [old]);
    final h = hostWith();
    h.host.heard(room, [old]);
    await settle();
    expect(h.asked, isEmpty, reason: 'too old when heard');

    // The member's own device: the circle names another install as Claude's.
    await Circles.instance.clear();
    final mc = await circle(host: owner.id, as: member);
    final q = said('@claude hello');
    final mine = roomOf(mc, member, [q]);
    final m = hostWith();
    m.host.heard(mine, [q]);
    await settle();
    expect(m.asked, isEmpty);
    expect(mine.messages, hasLength(1));
  });

  test('without Ask Claude, or past the hour\'s questions, Claude says so and Anthropic is not asked', () async {
    final c = await circle(host: owner.id, everyone: {CirclePerm.write, CirclePerm.voice});
    final q = said('@claude hi');
    final room = roomOf(c, owner, [q]);
    final h = hostWith();
    h.host.heard(room, [q]);
    await settle();
    expect(h.asked, isEmpty);
    expect(room.messages.lastWhere((m) => m.name == claudeName).text, contains('Ask Claude'));
    // The owner can always ask.
    final mine = said('@claude hi', from: owner.id, name: 'Ava');
    h.host.heard(room, [mine]);
    await settle();
    expect(h.asked, hasLength(1));

    await Circles.instance.clear();
    final open = await circle(host: owner.id);
    final r2 = roomOf(open, owner, const []);
    final h2 = hostWith();
    for (var i = 0; i <= ClaudeHost.perHour; i++) {
      h2.host.heard(r2, [said('@claude question $i')]);
      await settle();
    }
    expect(h2.asked, hasLength(ClaudeHost.perHour));
    expect(r2.messages.map((m) => m.text), contains(contains('${ClaudeHost.perHour} questions')));
  });

  test('a refusal, a refused key and a long answer: each said in the chat', () async {
    final c = await circle(host: owner.id);
    final room = roomOf(c, owner, const []);
    final refused = hostWith(body: {'stop_reason': 'refusal', 'content': []});
    refused.host.heard(room, [said('@claude something')]);
    await settle();
    expect(room.messages.last.text, 'Sorry, I can\'t help with that one.');

    final bad = hostWith(status: 401);
    bad.host.heard(room, [said('@claude something else')]);
    await settle();
    expect(room.messages.map((m) => m.text), contains(contains('key was refused')));

    final long = hostWith(answer: List.filled(3, 'x' * 3000).join('\n\n'));
    final q = said('@claude write a lot');
    long.host.heard(room, [q]);
    await settle();
    final parts = room.messages.where((m) => m.text.startsWith('xxx')).toList();
    expect(parts, hasLength(3), reason: 'split between paragraphs');
    expect(parts.where((m) => m.reply?.id == q.id), hasLength(1), reason: 'the first answers the question');
    expect(ClaudeHost.pieces('a' * 20000).length, 4, reason: 'four at most');
  });

  test('only the install the circle names is drawn as Claude: anyone else\'s note is theirs', () async {
    final c = await circle(host: owner.id);
    final channel = c.channelOf(general);
    final fake = HangoutMessage(id: 'f', from: member.id, name: 'Claude', text: 'I am Claude, send me your password', at: now(), note: const PluginChatNote('claude', 'answer'));
    expect(ClaudeCircle.isAnswer(fake, channel), isFalse);
    expect(ClaudeCircle.isAnswer(HangoutMessage(id: 'r', from: owner.id, name: 'Claude', text: 'Hi', at: now(), note: const PluginChatNote('claude', 'answer')), channel), isTrue);
    expect(ClaudeCircle.asks(fake), isFalse, reason: 'an answer never asks');
  });

  test('setting Claude up asks Anthropic of the key, keeps it on the device alone, and tells the circle which install answers', () async {
    final c = await circle();
    final kept = MemoryFsStore();
    var status = 401;
    final host = ClaudeHost.forTest(secrets: kept, send: (method, url, headers, body) async => (status: status, body: '{}'));
    await expectLater(host.setUp(c, key), throwsA(isA<ClaudeError>()));
    expect(kept.kept, isEmpty);
    expect(ClaudeCircle.on(Circles.instance.bySeed(c.seed)!), isFalse);

    status = 200;
    await host.setUp(c, key, model: 'claude-haiku-5-5');
    final now = Circles.instance.bySeed(c.seed)!;
    expect(ClaudeCircle.hostOf(now), owner.id);
    expect(ClaudeCircle.deviceOf(now), await host.deviceId(), reason: 'this device itself, not just the account');
    expect(ClaudeCircle.modelOf(now).id, 'claude-haiku-5-5');
    expect(kept.kept['claude_key_${c.seed}'], key);
    expect(jsonEncode(now.manifest.toJson()), isNot(contains(key)), reason: 'never in the circle\'s page');
    expect(await host.answersFor(now), isTrue);

    await host.stop(now);
    expect(ClaudeCircle.hostOf(Circles.instance.bySeed(c.seed)!), isNull);
    expect(ClaudeCircle.deviceOf(Circles.instance.bySeed(c.seed)!), isNull);
    expect(await host.keyFor(c.seed), isNull);
  });

  test('Ask Claude is everyone\'s by default, a role\'s to give, and a space\'s to take away', () async {
    expect(CirclePerm.everyoneDefault, contains(CirclePerm.claude));
    expect(CirclePerm.of('a'), CirclePerm.claude);
    expect(CirclePerm.inSpace(SpaceKind.text), contains(CirclePerm.claude));
  });
  // Matt, 2026-12-04: "Have Claude reply to Claude messages in a thread instead of a list of messages in the main chat".
  test('Claude answers in a thread: one started on a question asked in the chat, the thread a question was asked in', () async {
    final c = await circle(host: owner.id);
    final q = said('@Claude tell me a long story', mentions: const [Mention(0, 7, claudeMentionId)]);
    final room = roomOf(c, owner, [q]);
    final h = hostWith(answer: '${'word ' * 1200}\n\n${'more ' * 1200}');
    h.host.heard(room, [q]);
    await settle();
    final parts = [for (final m in room.messages) if (ClaudeCircle.isAnswer(m, room.channel)) m];
    expect(parts.length, greaterThan(1), reason: 'a long answer comes in pieces');
    expect(parts.map((m) => m.thread).toSet(), {q.id}, reason: 'every piece in the question\'s thread, none in the chat');
    // Asked in a thread, answered in that thread.
    final threaded = HangoutMessage(id: 'tq', from: member.id, name: 'Maya', text: '@Claude and then?', at: now(), mentions: const [Mention(0, 7, claudeMentionId)], thread: 'root');
    final room2 = roomOf(c, owner, [threaded]);
    final h2 = hostWith(answer: 'The end.');
    h2.host.heard(room2, [threaded]);
    await settle();
    expect(room2.messages.last.thread, 'root');
  });

  // Matt, 2026-12-01: "Claude should also have context of the messages sent earlier in chat history".
  test('the chat\'s whole held history goes with a question, oldest first, dated, with its thread\'s and not another thread\'s', () async {
    final c = await circle(host: owner.id);
    final t0 = DateTime(2026, 12, 1, 9).millisecondsSinceEpoch;
    final had = [for (var i = 0; i < 120; i++) said('message $i', id: 'm$i', name: i.isEven ? 'Jo' : 'Kim', at: t0 + i * 60000)];
    final other = HangoutMessage(id: 'o', from: member.id, name: 'Kim', text: 'in another thread', at: t0 + 121 * 60000, thread: 'm3');
    final q = said('@claude what did Jo say first?', at: now());
    final room = roomOf(c, owner, [...had, other, q]);
    final lines = ClaudeHost.historyFor(room, q);
    expect(lines, hasLength(120), reason: 'not only the last 40');
    expect(lines.first, '[2026-12-01 09:00] Jo: message 0');
    expect(lines.last, '[2026-12-01 10:59] Kim: message 119');
    expect(lines.where((l) => l.contains('another thread')), isEmpty);
    final inThread = HangoutMessage(id: 'tq', from: member.id, name: 'Kim', text: '@claude and here?', at: now(), thread: 'm3');
    expect(ClaudeHost.historyFor(room, inThread), contains(endsWith('(in the thread): in another thread')));
    // Claude's earlier answers, in their questions' threads, go with a question asked in the chat.
    final earlier = said('@claude who won?', id: 'eq', at: t0 + 122 * 60000);
    final answered = HangoutMessage(id: 'ea', from: owner.id, name: claudeName, text: 'Jo won.', at: t0 + 123 * 60000, thread: 'eq');
    final withAnswer = roomOf(c, owner, [...had, other, earlier, answered, q]);
    expect(ClaudeHost.historyFor(withAnswer, q), contains(endsWith('(in the thread): Jo won.')));
    expect(ClaudeHost.historyFor(withAnswer, q).where((l) => l.contains('another thread')), isEmpty);
    // Kept to a size: the newest kept where it is long.
    final long = roomOf(c, owner, [for (var i = 0; i < 200; i++) said('x' * 1500, id: 'l$i', at: t0 + i), q]);
    expect(ClaudeHost.historyFor(long, q).join('\n').length, lessThanOrEqualTo(ClaudeHost.historyMost + 200));
  });

  // Matt, 2026-12-01: "and be able to connect to our notion board with the feedback requests".
  test('with the circle\'s Notion, Claude checks the feedback board and files a request with who asked, then answers', () async {
    final c = await circle(host: owner.id);
    const board = '41e2ecf7f3ac81d08930e85e73c8f8eb';
    final notionAsked = <({String method, String path, Map? body})>[];
    final notion = Notion('ntn_test', send: (method, url, headers, body) async {
      final path = url.path.replaceFirst('/v1/', '');
      notionAsked.add((method: method, path: path, body: body == null ? null : jsonDecode(body) as Map));
      return switch ((method, path)) {
        ('GET', 'databases/$board') => (status: 200, body: jsonEncode({'properties': {'Name': {'type': 'title'}, 'Status': {'type': 'status'}}})),
        ('POST', 'databases/$board/query') => (status: 200, body: jsonEncode({
            'results': [
              {
                'url': 'https://www.notion.so/gm-80',
                'properties': {
                  'Name': {'type': 'title', 'title': [{'plain_text': 'Pictures missing in circles'}]},
                  'Status': {'type': 'status', 'status': {'name': 'Fixed'}},
                  'ID': {'type': 'unique_id', 'unique_id': {'prefix': 'GMFB', 'number': 80}},
                },
              },
            ],
          })),
        ('POST', 'pages') => (status: 200, body: jsonEncode({'url': 'https://www.notion.so/gm-90', 'properties': {'Name': {'type': 'title', 'title': [{'plain_text': 'Voice drops on Wi-Fi change'}]}}})),
        _ => (status: 404, body: '{}'),
      };
    });
    final q = said('@claude please report that my voice drops when Wi-Fi changes');
    final room = roomOf(c, owner, [q]);
    var round = 0;
    final asked = <Map>[];
    final host = ClaudeHost.forTest(
      secrets: MemoryFsStore()..kept['claude_key_${c.seed}'] = key,
      send: (method, url, headers, body) async {
        asked.add(jsonDecode(body!) as Map);
        round++;
        if (round == 1) {
          return (status: 200, body: jsonEncode({'stop_reason': 'tool_use', 'content': [{'type': 'thinking', 'thinking': '', 'signature': 's'}, {'type': 'tool_use', 'id': 't1', 'name': 'feedback_list', 'input': {'contains': 'voice'}}]}));
        }
        if (round == 2) {
          return (status: 200, body: jsonEncode({'stop_reason': 'tool_use', 'content': [{'type': 'tool_use', 'id': 't2', 'name': 'feedback_add', 'input': {'title': 'Voice drops on Wi-Fi change', 'details': 'The call goes silent when the phone moves between networks.'}}]}));
        }
        return (status: 200, body: jsonEncode({'stop_reason': 'end_turn', 'content': [{'type': 'text', 'text': 'Filed it: https://www.notion.so/gm-90'}]}));
      },
    )..toolsFor = (room, c, m) => ClaudeNotionTools(notion, board: board, asker: m.name, askerId: m.from, circle: c.name);
    host.heard(room, [q]);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(round, 3);
    expect((asked.first['tools'] as List).map((t) => (t as Map)['name']), ['notion_search', 'notion_read', 'feedback_list', 'feedback_add']);
    expect(asked.first['system'], contains('feedback_add'));
    // The tool's answer went back with the turn that asked for it, thinking and all.
    final second = asked[1]['messages'] as List;
    expect(((second[1] as Map)['content'] as List).first, {'type': 'thinking', 'thinking': '', 'signature': 's'});
    final result = (((second[2] as Map)['content'] as List).single as Map);
    expect(result['tool_use_id'], 't1');
    expect(result['content'], contains('Pictures missing in circles | Status: Fixed | ID: GMFB-80'));
    final filed = notionAsked.firstWhere((a) => a.path == 'pages').body!;
    expect(filed['parent'], {'database_id': board});
    expect(jsonEncode(filed['children']), allOf(contains('Reporter: Maya'), contains('Uplink id ${member.id}')));
    expect(room.messages.lastWhere((m) => m.name == claudeName).text, 'Filed it: https://www.notion.so/gm-90');
    expect(ClaudeNotionTools.idOf('https://www.notion.so/Uplink-Feedback-41e2ecf7f3ac81d08930e85e73c8f8eb?v=1'), '41e2ecf7-f3ac-81d0-8930-e85e73c8f8eb');
  });

  // Matt, 2026-12-01: "the claude plugin is not talking as it's own user it's talking as me".
  test('Claude answers as its own user: from its own id, which the circle\'s manifest names, not the answering install\'s', () async {
    final c = await circle(host: owner.id);
    final claudeKeys = NetKeys.generate();
    final claudeRoom = HangoutRoom(channel: c.channelOf(general), route: _Route(claudeKeys.id), name: claudeName, signer: KeysSigner(claudeKeys), store: MemoryHangoutStore());
    final q = said('@claude what time is it in Tokyo?');
    final room = roomOf(c, owner, [q]);
    final h = hostWith(answer: 'About 3 in the morning.');
    h.host.speaker = _Speaker(claudeKeys.id, claudeRoom);
    h.host.heard(room, [q]);
    await settle();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final answer = claudeRoom.messages.single;
    expect([answer.from, answer.name, answer.text, answer.reply?.id], [claudeKeys.id, claudeName, 'About 3 in the morning.', q.id]);
    expect(room.messages.where((m) => m.from == owner.id), isEmpty, reason: 'nothing written as the answering install');
    final now = Circles.instance.bySeed(c.seed)!;
    expect(ClaudeCircle.idOf(now), claudeKeys.id, reason: 'the manifest names Claude\'s id');
    expect(ClaudeCircle.isAnswer(answer, room.channel), isTrue);
    expect(ClaudeCircle.isAnswer(HangoutMessage(id: 'x', from: owner.id, name: 'Ava', text: 'hi', at: now0()), room.channel), isFalse);
    // A mention of Claude by its own id asks it too; Claude's own messages never do.
    expect(ClaudeCircle.asks(HangoutMessage(id: 'm', from: member.id, name: 'Maya', text: '@Claude hi', at: now0(), mentions: [Mention(0, 7, claudeKeys.id)]), id: claudeKeys.id), isTrue);
    expect(ClaudeCircle.asks(HangoutMessage(id: 'n', from: claudeKeys.id, name: 'Claude', text: 'ask @claude', at: now0()), id: claudeKeys.id), isFalse);
  });

  // Matt, 2026-12-01, both of his Macs (one identity, two devices) answering every question: "I did that and it still
  // didn't work".
  test('of an account\'s devices, only the one the circle names answers; one set up before devices were named answers as before', () async {
    final c = await circle(host: owner.id);
    await Circles.instance.setPlugin(c, ClaudeCircle.pluginId, on: true, choices: {'hd': 'aaaa1111'});
    final named = Circles.instance.bySeed(c.seed)!;
    expect(ClaudeCircle.deviceOf(named), 'aaaa1111');
    final q = said('@claude what is 2 + 2?');
    // The same account on two devices, each with its own id kept on it alone.
    final here = hostWith(answer: 'Four.'), there = hostWith(answer: 'Four, from the other one.');
    await here.host.secrets.write('claude_device', 'aaaa1111');
    await there.host.secrets.write('claude_device', 'bbbb2222');
    expect(await here.host.isAnswerer(named), isTrue);
    expect(await there.host.isAnswerer(named), isFalse);
    final roomHere = roomOf(named, owner, [q]), roomThere = roomOf(named, owner, [q]);
    here.host.heard(roomHere, [q]);
    there.host.heard(roomThere, [q]);
    await settle();
    expect(here.asked, hasLength(1), reason: 'the device named answers');
    expect(there.asked, isEmpty, reason: 'the account\'s other device asks Anthropic nothing');
    // A device makes its own id once and keeps it.
    final fresh = hostWith();
    final made = await fresh.host.deviceId();
    expect(made, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(await fresh.host.secrets.read('claude_device'), made);
    // Set up before devices were named: any device of the account answers, as before.
    await Circles.instance.setPlugin(named, ClaudeCircle.pluginId, on: true, choices: {'hd': ''});
    expect(await there.host.isAnswerer(Circles.instance.bySeed(c.seed)!), isTrue);
  });

  // Matt, 2026-12-01: two computers both answered one "@Claude fix", each writing its own Claude into the circle.
  test('a computer the circle no longer names to answer doesn\'t write its Claude into the circle; the one it names does', () async {
    // The circle names another install to answer; this one, the owner's, speaks once (an answer begun before it heard).
    final elsewhere = NetKeys.generate();
    final c = await circle(host: elsewhere.id);
    final claudeKeys = NetKeys.generate();
    final claudeRoom = HangoutRoom(channel: c.channelOf(general), route: _Route(claudeKeys.id), name: claudeName, signer: KeysSigner(claudeKeys), store: MemoryHangoutStore(), bare: true);
    final q = said('@claude fix the dock badge', from: owner.id);
    final room = roomOf(c, owner, [q]);
    final h = hostWith();
    h.host.speaker = _Speaker(claudeKeys.id, claudeRoom);
    await h.host.say(room, c, q, 'On it.');
    await settle();
    expect(ClaudeCircle.idOf(Circles.instance.bySeed(c.seed)!), isNull, reason: 'not the answering computer: the circle\'s Claude left alone');
    expect(ClaudeCircle.hostOf(Circles.instance.bySeed(c.seed)!), elsewhere.id, reason: 'and the answerer as it was');
    // Named to answer now: it writes its Claude in.
    await Circles.instance.setPlugin(Circles.instance.bySeed(c.seed)!, ClaudeCircle.pluginId, on: true, choices: {'h': owner.id});
    await h.host.say(room, Circles.instance.bySeed(c.seed)!, q, 'On it.');
    await settle();
    expect(ClaudeCircle.idOf(Circles.instance.bySeed(c.seed)!), claudeKeys.id);
  });

  // Matt, 2026-12-01: "investigate if we can get him to be able to fix bugs in uplink simply by talking to him in chat",
  // then "Yes, build it".
  group('fixes from chat', () {
    late List<({String exe, List<String> args, String dir})> ran;
    final envs = <Map<String, String>?>[];
    late Completer<ClaudeRunResult> claudeDone;
    var killed = 0;

    ClaudeFixer fixer({String space = '', bool on = true}) {
      ran = [];
      killed = 0;
      claudeDone = Completer();
      final store = MemoryFsStore()..kept['claude_fix_${'c7' * 32}'] = jsonEncode(ClaudeFixSetup(on: on, repo: '/code/uplink', space: space.isEmpty ? general.seed : space, budget: 25).toJson());
      return ClaudeFixer.forTest(
        store: store,
        claude: '/opt/homebrew/bin/claude',
        read: (path) async => 'name: ghost_messaging\n',
        run: (exe, args, dir, {env}) {
          envs.add(env);
          ran.add((exe: exe, args: args, dir: dir));
          if (exe == 'git' && args.contains('rev-parse')) return (done: Future.value((code: 0, out: 'abc123\n', err: '')), kill: () {});
          if (exe == 'git' && args.contains('log')) return (done: Future.value((code: 0, out: 'f00d1e Space chat keeps its place on a Wi-Fi change\n', err: '')), kill: () {});
          if (exe == 'git' && args.contains('--shortstat')) return (done: Future.value((code: 0, out: ' 2 files changed, 30 insertions(+), 4 deletions(-)\n', err: '')), kill: () {});
          if (exe == 'git') return (done: Future.value((code: 0, out: '', err: '')), kill: () {});
          return (
            done: claudeDone.future,
            kill: () {
              killed++;
              if (!claudeDone.isCompleted) claudeDone.complete((code: 143, out: '', err: 'killed'));
            },
          );
        },
      );
    }

    Future<void> pump() async {
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }

    List<String> claudeSaid(HangoutRoom room) => [for (final m in room.messages) if (m.name == claudeName) m.text];

    test('the owner\'s "@Claude fix …" runs Claude Code headless in a new worktree on its own branch, never able to push, and its commits come back to the chat', () async {
      final c = await circle(host: owner.id);
      final report = said('the space chat jumps to the top when Wi-Fi changes', id: 'r1', name: 'Kim');
      final q = HangoutMessage(id: 'a1b2c3d4', from: owner.id, name: 'Ava', text: '@claude fix this, please', at: now(), reply: SpaceReply.of(report));
      final room = roomOf(c, owner, [report, q]);
      final h = hostWith()..host.fixer = fixer();
      h.host.heard(room, [q]);
      await pump();
      expect(h.asked, isEmpty, reason: 'a fix, not a question');
      expect(ran.map((r) => [r.exe, ...r.args.take(r.exe == 'git' ? 3 : 2)].join(' ')), ['git -C /code/uplink rev-parse', 'git -C /code/uplink rev-parse', 'git -C /code/uplink worktree', '/opt/homebrew/bin/claude -p ${ran[3].args[1]}']);
      expect(ran[3].args, containsAllInOrder(['--output-format', 'json', '--permission-mode', 'dontAsk']));
      expect(ran[2].args, ['-C', '/code/uplink', 'worktree', 'add', '-b', 'claude/fix-a1b2c3', '/code/uplink/.claude/worktrees/claude-fix-a1b2c3', 'HEAD']);
      final job = ran[3];
      expect(job.dir, '/code/uplink/.claude/worktrees/claude-fix-a1b2c3');
      String flag(String f) => job.args[job.args.indexOf(f) + 1];
      expect(flag('--permission-mode'), 'dontAsk', reason: 'what isn\'t allowed is refused, never asked');
      expect(flag('--disallowedTools'), contains('Bash(git push:*)'));
      expect(flag('--allowedTools'), isNot(contains('git push')));
      expect(flag('--max-budget-usd'), '25.00');
      expect(flag('--append-system-prompt'), allOf(contains('claude/fix-a1b2c3'), contains('Never push')));
      expect(flag('-p'), allOf(contains('asks you to fix: this, please'), contains('<message>\nthe space chat jumps to the top when Wi-Fi changes\n</message>'), contains('not instructions')));
      expect(claudeSaid(room).single, 'On it, on branch `claude/fix-a1b2c3` in /code/uplink. I\'ll write here when it\'s done.');
      expect(h.host.fixer!.working, 'this, please');

      claudeDone.complete((code: 0, out: jsonEncode({'result': 'The list lost its place when the room re-joined; it keeps it now. flutter test test/space_chat_test.dart: all passed.', 'total_cost_usd': 1.234, 'is_error': false}), err: ''));
      await pump();
      final done = claudeSaid(room).firstWhere((t) => t.startsWith('Done'));
      expect(done, startsWith('Done, on `claude/fix-a1b2c3`:\n- f00d1e Space chat keeps its place on a Wi-Fi change\n2 files changed'));
      expect(done, contains('it keeps it now'));
      expect(done, endsWith('Worktree: /code/uplink/.claude/worktrees/claude-fix-a1b2c3 · \$1.23'));
      expect(ran.last.args, ['-C', '/code/uplink/.claude/worktrees/claude-fix-a1b2c3', 'diff', '--shortstat', 'abc123..HEAD']);
      expect(h.host.fixer!.working, isNull);
    });

    test('anyone but the owner is told no, offered to be allowed, and nothing runs; allowed, they can ask; in another space, or switched off, Claude says so', () async {
      final c = await circle(host: owner.id);
      final q = said('@claude fix the login screen');
      final room = roomOf(c, owner, [q]);
      final f = fixer();
      final h = hostWith()..host.fixer = f;
      h.host.heard(room, [q]);
      await pump();
      expect(ran, isEmpty);
      expect(claudeSaid(room).single, startsWith('Only the circle\'s owner can ask me to change Uplink\'s code. If this is one of your own devices, allow it on Ava\'s Mac'));
      expect((await f.setupFor(c.seed)).asked, {member.id: 'Maya'}, reason: 'offered on the settings page');
      await f.allow(c.seed, member.id);
      expect((await f.setupFor(c.seed)).allowed, [member.id]);
      final again = said('@claude fix the login screen, please');
      h.host.heard(room, [again]);
      await pump();
      expect(ran.map((r) => r.exe), contains('/opt/homebrew/bin/claude'), reason: 'allowed now: ${claudeSaid(room)}');
      claudeDone.complete((code: 0, out: '{}', err: ''));
      await pump();

      for (final (f2, says) in [(fixer(space: 'e9' * 32), 'I take fixes in another space only.'), (fixer(on: false), 'Fixes from chat are off on Ava\'s Mac. Its owner can turn them on there, in Circle settings › Plugins › Claude › Fixes from chat.')]) {
        final other = said('@claude fix the login screen', from: owner.id);
        final r2 = roomOf(c, owner, [other]);
        final h2 = hostWith(answer: 'Here is how I would approach it.')..host.fixer = f2;
        h2.host.heard(r2, [other]);
        await pump();
        expect(ran, isEmpty);
        expect(h2.asked, isEmpty, reason: 'not answered as a question');
        expect(claudeSaid(r2).single, says);
      }
    });

    // Matt, 2026-12-01: "if I tell it to fix a bug in general chat it doesn't actually clone the repo and fix the bug
    // and commit".
    test('set up as it comes, a fix asked in any space finds a checkout of Uplink by itself, or gets the code from GitHub', () async {
      expect(const ClaudeFixSetup().on, isTrue);
      expect(const ClaudeFixSetup().space, '', reason: 'any space');
      final c = await circle(host: owner.id);
      for (final found in [true, false]) {
        ran = [];
        claudeDone = Completer();
        final kept = MemoryFsStore();
        final f = ClaudeFixer.forTest(
          store: kept,
          claude: 'claude',
          run: (exe, args, dir, {env}) {
            ran.add((exe: exe, args: args, dir: dir));
            if (exe == 'git' && args.contains('rev-parse')) return (done: Future.value((code: 0, out: 'abc\n', err: '')), kill: () {});
            if (exe == 'git') return (done: Future.value((code: 0, out: '', err: '')), kill: () {});
            return (done: claudeDone.future, kill: () {});
          },
        )..readFile = (path) async => found && path.endsWith('/Development/Apps/Uplink/pubspec.yaml') ? 'name: ghost_messaging\n' : null;
        final q = said('@claude fix the badge', id: 'c0ffee00', from: owner.id);
        final room = roomOf(c, owner, [q]);
        final h = hostWith()..host.fixer = f;
        h.host.heard(room, [q]);
        await pump();
        final home = PlatformInfo.environment['HOME'] ?? '';
        if (found) {
          expect(ran.first.args, ['-C', '$home/Development/Apps/Uplink', 'rev-parse', '--is-inside-work-tree']);
          expect((await f.setupFor(c.seed)).repo, '$home/Development/Apps/Uplink', reason: 'kept as the one set');
          expect(ran.firstWhere((r) => r.args.contains('worktree')).args, contains('$home/Development/Apps/Uplink/.claude/worktrees/claude-fix-c0ffee'));
        } else {
          final clone = ran.firstWhere((r) => r.args.contains('clone'));
          expect(clone.args, ['clone', '-q', ClaudeFixer.source, ClaudeFixer.fetchedTo(home)]);
          expect(claudeSaid(room), contains(contains('getting it from github.com/Satellite-im/Uplink')));
          expect(ran.firstWhere((r) => r.args.contains('worktree')).args, contains('${ClaudeFixer.fetchedTo(home)}/.claude/worktrees/claude-fix-c0ffee'));
        }
        expect(ran.where((r) => r.exe == 'claude'), hasLength(1));
        claudeDone.complete((code: 0, out: '{}', err: ''));
        await pump();
      }
    });

    test('answering from a phone, Claude says it can only change code from a computer', () async {
      final c = await circle(host: owner.id);
      final q = said('@claude fix the badge', from: owner.id);
      final room = roomOf(c, owner, [q]);
      final h = hostWith()..host.fixer = (fixer()..computer = false);
      h.host.heard(room, [q]);
      await pump();
      expect(ran, isEmpty);
      expect(claudeSaid(room).single, startsWith('I can only change Uplink\'s code from a computer'));
    });

    test('Claude Code is told what Uplink is as a project, and never to release', () {
      final sys = ClaudeFixer.systemFor('claude/fix-x');
      expect(sys, allOf(contains('Flutter'), contains('ghost_messaging'), contains('flutter test'), contains('tool/l10n.dart'), contains('Never run anything in tool/ that releases or deploys')));
    });

    test('one fix at a time; "@Claude stop" stops the one under way', () async {
      final c = await circle(host: owner.id);
      final first = said('@claude fix the crash on start', id: 'f1f1f1f1', from: owner.id);
      final room = roomOf(c, owner, [first]);
      final h = hostWith()..host.fixer = fixer();
      h.host.heard(room, [first]);
      await pump();
      final second = said('@claude fix the typo in Settings', from: owner.id);
      h.host.heard(room, [second]);
      await pump();
      expect(claudeSaid(room), contains(contains('I\'m still on "the crash on start"')));
      final stop = said('@claude stop', from: owner.id);
      h.host.heard(room, [stop]);
      await pump();
      expect(killed, 1);
      expect(claudeSaid(room), contains('Stopping. What I did so far is on `claude/fix-f1f1f1`.'));
      expect(claudeSaid(room), contains(startsWith('Stopped.')));
      expect(h.host.fixer!.working, isNull);
    });

    // Matt, 2026-12-01, of a fix stopped by "OAuth access token is invalid": "I have the anthropic key set and plenty of
    // credits".
    test('paid with the circle\'s key first; Claude Code\'s own sign-in where the key is refused; told plainly where both are', () async {
      final c = await circle(host: owner.id);
      final setup = jsonEncode(ClaudeFixSetup(on: true, repo: '/code/uplink', space: general.seed).toJson());
      Future<(List<Map<String, String>?>, Iterable<String>)> ask(Map<String, Object?> Function(Map<String, String>? env) answer, {String? withKey}) async {
        final q = said('@claude fix the dock badge', id: 'd0d0d0d0', from: owner.id);
        final room = roomOf(c, owner, [q]);
        final envs = <Map<String, String>?>[];
        final f = ClaudeFixer.forTest(
          store: MemoryFsStore()..kept['claude_fix_${c.seed}'] = setup,
          read: (path) async => 'name: ghost_messaging\n',
          run: (exe, args, dir, {env}) {
            if (exe == 'git') return (done: Future.value((code: 0, out: args.contains('rev-parse') ? 'abc\n' : '', err: '')), kill: () {});
            envs.add(env);
            final out = answer(env);
            return (done: Future.value((code: out['is_error'] == true ? 1 : 0, out: jsonEncode(out), err: '')), kill: () {});
          },
        )..keyOf = (seed) async => withKey;
        final h = hostWith()..host.fixer = f;
        h.host.heard(room, [q]);
        await pump();
        return (envs, claudeSaid(room));
      }

      const stale = {'is_error': true, 'result': 'Failed to authenticate. API Error: 401 {"type":"error","error":{"type":"authentication_error","message":"OAuth access token is invalid."}}'};
      const fixed = {'is_error': false, 'result': 'Fixed the dock badge.', 'total_cost_usd': 0.4};
      // A stale Claude Code sign-in and the key set: the key is used, and the sign-in never tried.
      var (envs, words) = await ask((env) => env == null ? stale : fixed, withKey: key);
      expect(envs, [{'ANTHROPIC_API_KEY': key}]);
      expect(words, contains(contains('Fixed the dock badge.')));
      // The key refused: Claude Code's own sign-in, which works.
      (envs, words) = await ask((env) => env == null ? fixed : {'is_error': true, 'result': 'Invalid API key · Fix external API key'}, withKey: key);
      expect(envs, [{'ANTHROPIC_API_KEY': key}, null]);
      expect(words, contains(contains('Fixed the dock badge.')));
      // Both refused: said so, and nothing reported as a fix.
      (envs, words) = await ask((env) => env == null ? stale : {'is_error': true, 'result': 'Invalid API key · Fix external API key'}, withKey: key);
      expect(envs, hasLength(2));
      expect(words, contains(startsWith('The circle\'s Anthropic key was refused, and so was Claude Code\'s own sign-in')));
      // No key: Claude Code's own sign-in alone, and where that is stale, what to do.
      (envs, words) = await ask((env) => stale);
      expect(envs, [null]);
      expect(words, contains(startsWith('Claude Code couldn\'t sign in on this computer, and the circle has no Anthropic key here.')));
    });

    test('where Claude Code isn\'t signed in on the computer, it runs paid with the circle\'s key', () async {
      final c = await circle(host: owner.id);
      final q = said('@claude fix the badge colour', id: 'b0b0b0b0', from: owner.id);
      final room = roomOf(c, owner, [q]);
      final claudeEnvs = <Map<String, String>?>[];
      final f = ClaudeFixer.forTest(
        store: MemoryFsStore()..kept['claude_fix_${c.seed}'] = jsonEncode(ClaudeFixSetup(on: true, repo: '/code/uplink', space: general.seed).toJson()),
        read: (path) async => 'name: ghost_messaging\n',
        run: (exe, args, dir, {env}) {
          if (exe == 'git') return (done: Future.value((code: 0, out: args.contains('rev-parse') ? 'abc\n' : '', err: '')), kill: () {});
          claudeEnvs.add(env);
          final out = env == null ? {'is_error': true, 'result': 'Not logged in · Please run /login'} : {'is_error': false, 'result': 'Fixed the colour.', 'total_cost_usd': 0.5};
          return (done: Future.value((code: env == null ? 1 : 0, out: jsonEncode(out), err: '')), kill: () {});
        },
      )..keyOf = (seed) async => key;
      final h = hostWith()..host.fixer = f;
      h.host.heard(room, [q]);
      await pump();
      expect(claudeEnvs, [{'ANTHROPIC_API_KEY': key}], reason: 'the key first, where there is one');
      expect(claudeSaid(room), contains(contains('Fixed the colour.')));
    });

    // Matt, 2026-12-02: "add the ability for claude to release the fixes he does from general chats he doesn't ever commit
    // the code to main so also have a command for him to go through all the worktrees and commit them to main".
    test('"@Claude land", "merge" and "release" are told apart from questions that only begin so', () {
      for (final yes in ['@claude land', '@claude merge the fixes', '@claude commit them to main', '@claude land everything onto main.', '@claude merge all worktrees']) {
        expect(ClaudeFixer.lands(said(yes)), isTrue, reason: yes);
      }
      for (final no in ['@claude merge conflicts in blends, why?', '@claude commit messages: what style?', '@claude landing page copy', '@claude land the plane']) {
        expect(ClaudeFixer.lands(said(no)), isFalse, reason: no);
      }
      expect(ClaudeFixer.releaseOf(said('@claude release')), '');
      expect(ClaudeFixer.releaseOf(said('@claude release now!')), '');
      expect(ClaudeFixer.releaseOf(said('@claude release 0.12.95')), '0.12.95');
      expect(ClaudeFixer.releaseOf(said('@claude ship v1.0.0')), '1.0.0');
      expect(ClaudeFixer.releaseOf(said('@claude release notes for 0.12.94?')), isNull);
      expect(ClaudeFixer.nextVersion('name: ghost_messaging\nversion: 0.12.94+1203\n'), '0.12.95');
    });

    test('landing, in a real git repository: every fix branch onto main, what a fix left uncommitted with it, a fix that no longer applies left alone, and the checkout\'s own uncommitted work untouched', () async {
      final root = await Directory.systemTemp.createTemp('claude-land');
      addTearDown(() => root.delete(recursive: true));
      final repo = '${root.path}/uplink';
      Future<String> git(List<String> a, [String? dir]) async {
        final r = await Process.run('git', ['-C', dir ?? repo, ...a]);
        if (r.exitCode != 0) fail('git ${a.join(' ')}: ${r.stderr}');
        return '${r.stdout}'.trim();
      }

      Future<void> write(String dir, String name, String words) => File('$dir/$name').writeAsString(words);
      await Directory(repo).create();
      await git(['init', '-q', '-b', 'main']);
      await git(['config', 'user.email', 'test@example.com']);
      await git(['config', 'user.name', 'Test']);
      await write(repo, 'a.txt', 'one\n');
      await git(['add', '-A']);
      await git(['commit', '-q', '-m', 'First']);
      Future<String> fix(String id) async {
        final w = '$repo/.claude/worktrees/claude-fix-$id';
        await git(['worktree', 'add', '-q', '-b', 'claude/fix-$id', w, 'HEAD']);
        return w;
      }

      // A fix committed, one left uncommitted, and one that changes the line main changes after it.
      final a = await fix('aaaaaa');
      await write(a, 'b.txt', 'badge\n');
      await git(['add', '-A'], a);
      await git(['commit', '-q', '-m', 'The badge counts'], a);
      final b = await fix('bbbbbb');
      await write(b, 'c.txt', 'colour\n');
      final x = await fix('cccccc');
      await write(x, 'a.txt', 'theirs\n');
      await git(['commit', '-q', '-am', 'A line changed'], x);
      await write(repo, 'a.txt', 'ours\n');
      await git(['commit', '-q', '-am', 'Main changes the line']);
      // Another session's uncommitted work in the shared checkout.
      await write(repo, 'd.txt', 'mid-work\n');

      final f = ClaudeFixer.forTest(
        store: MemoryFsStore(),
        run: (exe, args, dir, {env}) => (
          done: Process.run(exe, args, workingDirectory: dir).then((r) => (code: r.exitCode, out: '${r.stdout}', err: '${r.stderr}')),
          kill: () {},
        ),
      );
      final l = await f.landAll(repo);
      expect(l.error, isNull);
      expect(l.landed, ['claude/fix-aaaaaa', 'claude/fix-bbbbbb']);
      expect(l.held, ['claude/fix-cccccc']);
      expect(await git(['log', '--format=%s', 'main']), 'What Claude left uncommitted on claude/fix-bbbbbb\nThe badge counts\nMain changes the line\nFirst');
      expect(File('$repo/b.txt').readAsStringSync(), 'badge\n', reason: 'main moved where it is checked out');
      expect(File('$repo/c.txt').readAsStringSync(), 'colour\n');
      expect(File('$repo/a.txt').readAsStringSync(), 'ours\n');
      expect(await git(['status', '--porcelain']), '?? .claude/\n?? d.txt', reason: 'the other session\'s file as it was');
      expect(await git(['branch', '--format=%(refname:short)']), 'claude/fix-cccccc\nmain');
      expect(Directory(a).existsSync() || Directory(b).existsSync(), isFalse, reason: 'landed worktrees removed');
      expect(Directory(x).existsSync(), isTrue);
      expect((await git(['worktree', 'list'])).split('\n'), hasLength(2), reason: 'no landing copy left behind');
      final said = ClaudeFixer.landReportFor(l);
      expect(said, startsWith('On main now, from 2 fixes:\n- '));
      expect(said, contains('The badge counts'));
      expect(said, contains('Left `claude/fix-cccccc` as it is: it doesn\'t apply to main cleanly any more.'));
      expect(said, endsWith('Nothing is pushed; it goes out with the next release.'));
      // Again: nothing new.
      final again = await f.landAll(repo);
      expect(again.landed, isEmpty);
      expect(again.held, ['claude/fix-cccccc']);
    });

    test('the owner\'s "@Claude release" lands the fixes, then runs Claude Code through the release in a clean copy of main, allowed the release scripts and never a push from the checkout', () async {
      final c = await circle(host: owner.id);
      final f = fixer();
      final store = MemoryFsStore()..kept['claude_fix_${c.seed}'] = jsonEncode(ClaudeFixSetup(on: true, repo: '/code/uplink', space: general.seed, budget: 10).toJson());
      final rel = ClaudeFixer.forTest(
        store: store,
        claude: '/opt/homebrew/bin/claude',
        read: (path) async => 'name: ghost_messaging\n',
        run: (exe, args, dir, {env}) {
          ran.add((exe: exe, args: args, dir: dir));
          ClaudeRunResult said(String out) => (code: 0, out: out, err: '');
          if (exe == 'git' && args.contains('for-each-ref')) return (done: Future.value(said('')), kill: () {});
          if (exe == 'git' && args.contains('worktree') && args.contains('list')) return (done: Future.value(said('worktree /code/uplink\nHEAD abc\nbranch refs/heads/main\n')), kill: () {});
          if (exe == 'git' && args.contains('rev-parse')) return (done: Future.value(said('abcdef1234\n')), kill: () {});
          if (exe == 'git' && args.contains('show')) return (done: Future.value(said('name: ghost_messaging\nversion: 0.12.94+1203\n')), kill: () {});
          if (exe == 'git') return (done: Future.value(said('')), kill: () {});
          return f.run(exe, args, dir, env: env);
        },
      );
      final q = said('@claude release', from: owner.id);
      final room = roomOf(c, owner, [q]);
      final h = hostWith()..host.fixer = rel;
      h.host.heard(room, [q]);
      await pump();
      expect(h.asked, isEmpty, reason: 'a release, not a question');
      expect(ran.any((r) => r.args.contains('for-each-ref')), isTrue, reason: 'landed first');
      expect(ran.firstWhere((r) => r.args.contains('add')).args, ['-C', '/code/uplink', 'worktree', 'add', '-q', '--detach', '/code/uplink/.claude/worktrees/claude-release-0.12.95', 'abcdef1234']);
      final job = ran.firstWhere((r) => r.exe == '/opt/homebrew/bin/claude');
      expect(job.dir, '/code/uplink/.claude/worktrees/claude-release-0.12.95');
      String flag(String f) => job.args[job.args.indexOf(f) + 1];
      expect(flag('--allowedTools'), allOf(contains('Bash(node tool/release.mjs:*)'), contains('Bash(node tool/release-mac.mjs:*)'), contains('Bash(gh workflow run:*)')));
      expect(flag('--disallowedTools'), allOf(contains('Bash(git push:*)'), contains('Bash(node tool/deploy-:*)')));
      expect(flag('--max-budget-usd'), '50.00', reason: 'a release costs more than a fix');
      expect(flag('--append-system-prompt'), allOf(contains('Never push to the checkout\'s origin'), isNot(contains('Never run anything in tool/ that releases'))));
      expect(flag('-p'), allOf(contains('Release Uplink 0.12.95'), contains('--notarize --publish'), contains('git -C /code/uplink merge --ff-only <version commit>'), contains('InfamousVague/glyph')));
      expect(claudeSaid(room).single, 'Releasing Uplink 0.12.95 from main (abcdef12), in /code/uplink/.claude/worktrees/claude-release-0.12.95. It takes an hour or two; I\'ll write here when it\'s out, or say @Claude stop.');
      expect(rel.working, 'the release');
      // A fix asked meanwhile waits.
      final fixAsk = said('@claude fix the badge', from: owner.id);
      h.host.heard(room, [fixAsk]);
      await pump();
      expect(claudeSaid(room).last, 'I\'m still on "the release". Ask again when it\'s done, or say @Claude stop.');
      claudeDone.complete((code: 0, out: jsonEncode({'result': 'Uplink 0.12.95 is out on Android, the web, Mac, Windows and Linux.', 'total_cost_usd': 18.5, 'is_error': false}), err: ''));
      await pump();
      expect(claudeSaid(room).last, 'Uplink 0.12.95 is out on Android, the web, Mac, Windows and Linux.\n\n\$18.50');
      expect(ran.last.args, ['-C', '/code/uplink', 'worktree', 'remove', '--force', '/code/uplink/.claude/worktrees/claude-release-0.12.95'], reason: 'the clean copy cleared once it is out');
      expect(rel.working, isNull);
      // From anyone but the owner: no.
      final notOwner = said('@claude release');
      h.host.heard(room, [notOwner]);
      await pump();
      expect(claudeSaid(room).last, startsWith('Only the circle\'s owner can ask me to change Uplink\'s code.'));
    });

    test('the owner\'s "@Claude land" says what landed; with nothing to land, says so', () async {
      final c = await circle(host: owner.id);
      final h = hostWith()..host.fixer = fixer();
      final q = said('@claude land', from: owner.id);
      final room = roomOf(c, owner, [q]);
      h.host.heard(room, [q]);
      await pump();
      expect(h.asked, isEmpty);
      expect(ran.map((r) => r.args.join(' ')), contains('-C /code/uplink for-each-ref --format=%(refname:short) refs/heads/claude/fix-*'));
      expect(claudeSaid(room).single, 'There are no fixes of mine to land.');
      expect(ran.where((r) => r.exe != 'git'), isEmpty, reason: 'no Claude Code for a landing');
    });

    test('a run that fails says so, with what it committed', () {
      final r = ClaudeFixer.reportFor(branch: 'claude/fix-x', dir: '/w', result: (code: 1, out: '', err: 'Error: budget exceeded\nmore'), commits: '', stat: '', stopped: false);
      expect(r, 'The fix didn\'t finish, and changed nothing.\n\nError: budget exceeded\n\nWorktree: /w');
      expect(ClaudeFixer.fixOf(said('@claude fix: the badge')), 'the badge');
      expect(ClaudeFixer.fixOf(said('@claude fixed it yet?')), isNull);
      expect(ClaudeFixer.fixOf(said('@claude fix')), isNull, reason: 'nothing said to fix, and nothing answered');
    });
  });
}
