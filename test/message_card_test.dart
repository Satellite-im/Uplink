import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/net/crypto.dart' show NetKeys, NetCrypto;
import 'package:ghost_messaging/net/hub_carrier.dart' show RoomEvent, KeysSigner;
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/hangout_screen.dart';
import 'package:ghost_messaging/ui/message_card_view.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/message_card.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/voice.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';

/// An app's cards in a space's messages (lib/voice/message_card.dart, lib/ui/message_card_view.dart): read as every SDK
/// library reads them, by the SDK's own vectors (test/vectors/embeds_v1.json), and drawn with only their links pressable.
void main() {
  final v = jsonDecode(File('test/vectors/embeds_v1.json').readAsStringSync()) as Map<String, dynamic>;

  test('cards read as the SDK reads them', () {
    for (final c in v['cases'] as List) {
      final read = [for (final x in MessageCard.listFromJson((c as Map)['em'])) x.toJson()];
      expect(jsonEncode(read), jsonEncode(c['read']));
    }
  });

  test('a message with cards, read and said again as the SDK says it', () {
    for (final c in v['messages'] as List) {
      final j = ((c as Map)['json'] as Map).cast<String, dynamic>();
      final m = HangoutMessage.fromJson(j, 'someone')!;
      expect(m.text, c['text']);
      expect(jsonEncode([for (final x in m.cards) x.toJson()]), jsonEncode(j['em']));
      final again = m.toJson();
      expect(again['x'], j['x'], reason: 'the line a build from before shows');
      expect(again['w'], j['w']);
      expect(jsonEncode(again['em']), jsonEncode(j['em']));
      expect(HangoutMessage.fromJson(jsonDecode(jsonEncode(again)) as Map<String, dynamic>, 'someone')!.cards.length, m.cards.length);
      // A line for a list's preview: the first card's title where there are no words.
      expect(m.summary.contains('\n'), isFalse);
      expect(m.summary, m.text.isEmpty ? m.cards.first.title : '${m.cards.first.title} · ${m.text}');
    }
  });

  test('cards go with words alone, and an empty card is none', () {
    const card = {'k': 'trade', 'ti': 'BTC long', 'u': 'https://trade.example/t/1'};
    expect(HangoutMessage.fromJson({'id': 'a', 'x': 'BTC long', 'at': 1, 'em': [card]}, 'someone')!.cards, hasLength(1), reason: 'no w: no words');
    final poll = HangoutMessage.fromJson({
      'id': 'b',
      'x': 'Q?',
      'at': 1,
      'w': 'Q?',
      'pl': {'o': ['a', 'b']},
      'em': [card],
    }, 'someone');
    expect(poll?.cards ?? const [], isEmpty, reason: 'never with a poll');
    // A card with nothing in it is no card: the message is read as a build from before reads it, by its x.
    final empty = HangoutMessage.fromJson({'id': 'c', 'x': 'trade', 'at': 1, 'w': '', 'em': [{'k': 'trade'}]}, 'someone')!;
    expect(empty.text, 'trade');
    expect(empty.cards, isEmpty);
    final plain = HangoutMessage.fromJson({'id': 'd', 'x': 'hello', 'at': 1}, 'someone')!;
    expect(plain.cards, isEmpty);
    expect(plain.toJson().containsKey('em'), isFalse);
    expect(plain.toJson().containsKey('w'), isFalse);
  });

  test('only https links, and the app\'s data kept as it came', () {
    final c = MessageCard.fromJson({
      'k': 'trade',
      'ti': 'x',
      'u': 'tradeapp://t/1',
      'ac': [
        {'l': 'Open', 'u': 'javascript:alert(1)'},
        {'l': 'Follow', 'id': 'follow:1'},
        {'l': 'Site', 'u': 'https://trade.example/t/1'},
      ],
      'd': {'trade': '1'},
    })!;
    expect(c.link, isNull);
    expect(c.actions.map((a) => a.label), ['Follow', 'Site']);
    expect(c.openable.map((a) => a.link), ['https://trade.example/t/1'], reason: 'an id alone is for the app that made it');
    expect(c.data, {'trade': '1'});
  });

  for (final direction in TextDirection.values) {
    testWidgets('a card drawn: its host, title, facts, buttons with links, and a press opens it (${direction.name})', (tester) async {
      final m = HangoutMessage.fromJson(((v['messages'] as List).first as Map)['json'] as Map<String, dynamic>, 'someone')!;
      final opened = <String>[];
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, Center(child: MessageCardView(card: m.cards.first, open: opened.add)), AppState(), size: const Size(500, 600), direction: direction);
      expect(find.text('trade.example'), findsOneWidget);
      expect(find.text('BTC/USDT long'), findsOneWidget);
      expect(find.text('Swing entry on the 4h retest'), findsOneWidget);
      for (final s in ['Entry', '64,200', 'Stop', '63,100', 'Target', '66,000', 'Pro signals']) {
        expect(find.text(s), findsOneWidget);
      }
      expect(find.text('Open trade'), findsOneWidget);
      expect(find.text('Follow'), findsNothing, reason: 'a button with an id alone is for the app that made the card');
      await tester.tap(find.text('Open trade'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('BTC/USDT long'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(opened, ['https://trade.example/t/123/open', 'https://trade.example/t/123']);
      // The accent down the start edge.
      final card = tester.getRect(find.byKey(const ValueKey('message-card-trade')));
      final accent = tester.getRect(find.byKey(const ValueKey('message-card-accent')));
      expect(direction == TextDirection.ltr ? accent.left : card.right - accent.right, closeTo(direction == TextDirection.ltr ? card.left : 0, 1.5));
      expect(tester.takeException(), isNull);
    });
  }

  // In a circle's channel and in a space's bubbles, as the chat draws them (test/shots/message-cards-*.png).
  for (final circle in [true, false]) {
    testWidgets('a trade card in a ${circle ? 'circle\'s channel' : 'space\'s bubbles'}', (tester) async {
      final h = await SpaceHarness.load(tester);
      final first = ((v['messages'] as List).first as Map)['json'] as Map<String, dynamic>;
      for (final dark in circle ? [false, true] : [false]) {
        await h.shoot(tester, GhostPage(title: circle ? '# signals' : 'Signals', body: HangoutChat(room: _room(circle: circle, card: first))), circle ? 'message-cards-channel' : 'message-cards-bubbles', dark: dark);
        expect(find.text('BTC/USDT long'), findsOneWidget);
        expect(find.text('New signal'), findsOneWidget);
        expect(find.text('Open trade'), findsNWidgets(2));
        expect(find.text('ETH/USDT short'), findsOneWidget, reason: 'cards with no words');
        expect(tester.takeException(), isNull);
      }
    });
  }
}

HangoutRoom _room({required bool circle, required Map<String, dynamic> card}) {
  final keys = NetKeys.generate(), owner = NetKeys.generate();
  final channel = VoiceChannel(seed: NetCrypto.hex(NetCrypto.randomBytes(32)), name: 'signals', owner: NetCrypto.hex(owner.public), kind: SpaceKind.text, circle: circle ? 'c' * 64 : null);
  final store = MemoryHangoutStore();
  store.keepRoster(channel.chatRoom, Roster.first(channel.owner));
  final at = DateTime(2026, 12, 10, 9).millisecondsSinceEpoch;
  const min = 60000;
  final bot = NetCrypto.hex(owner.public);
  store.keepMessages(channel.chatRoom, [
    HangoutMessage(id: '1', from: 'maya', name: 'Maya Chen', text: 'Anything on BTC this morning?', at: at),
    HangoutMessage.fromJson({...card, 'id': '2', 'at': at + 2 * min}, bot)!,
    HangoutMessage(id: '3', from: keys.id, name: 'Me', text: 'In. Stop set.', at: at + 4 * min),
    HangoutMessage.fromJson({
      'id': '4',
      'at': at + 9 * min,
      'n': 'Signals',
      'x': '',
      'w': '',
      'em': [
        {
          'k': 'trade',
          'ti': 'ETH/USDT short',
          'u': 'https://trade.example/t/124',
          'c': '#dc2626',
          'fl': [
            {'n': 'Entry', 'v': '3,410'},
            {'n': 'Stop', 'v': '3,480'},
          ],
          'ac': [
            {'l': 'Open trade', 'u': 'https://trade.example/t/124/open'},
          ],
        },
      ],
    }, bot)!,
  ]);
  return HangoutRoom(channel: channel, route: _NoRoute(keys.id), name: 'Me', signer: KeysSigner(keys), store: store);
}

class _NoRoute implements VoiceRoute {
  _NoRoute(this.me);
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
