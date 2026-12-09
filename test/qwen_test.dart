import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ai/qwen.dart';
import 'package:ghost_messaging/local_ai.dart';

/// The device's own Qwen (lib/ai/qwen.dart): what it is asked, how its answers are read, and that the app's local AI
/// (lib/local_ai.dart) goes to it once it is here. The model itself is stood in for by [Qwen.debugAsk]; it was tried
/// for real by hand (see lib/ai/qwen.dart).
void main() {
  final asked = <({String system, String user, bool json})>[];
  setUp(() {
    asked.clear();
    LocalAi.instance.debugReset();
  });
  tearDown(() {
    Qwen.debugAsk = null;
    LocalAi.instance.debugReset();
  });

  test('a summary is one sentence about the chat, the person\'s own lines marked as theirs; a preamble is taken off', () async {
    Qwen.debugAsk = (system, user, {json = false}) async {
      asked.add((system: system, user: user, json: json));
      return 'Summary: Maya asks if 7 still works.';
    };
    expect(await Qwen.instance.summarize('You: Dinner?\nMaya: Still on for 7?'), 'Maya asks if 7 still works.');
    expect(asked.single.user, 'Chat:\nYou: Dinner?\nMaya: Still on for 7?');
    expect(asked.single.system, contains('Lines starting "You:" are mine'));
    expect(asked.single.json, isFalse);
  });

  test('replies are asked for as JSON and read from it, three at most, without a "You:" in front', () async {
    Qwen.debugAsk = (system, user, {json = false}) async {
      asked.add((system: system, user: user, json: json));
      return '{"replies": ["You: Yes, 7 works", "See you there", " ", "Running late", "Extra"]}';
    };
    expect(await Qwen.instance.replies('Maya: Still on for 7?'), ['Yes, 7 works', 'See you there', 'Running late']);
    expect(asked.single.json, isTrue);
  });

  test('an answer that isn\'t the JSON asked for gives no replies, not a broken chip', () async {
    Qwen.debugAsk = (system, user, {json = false}) async => 'Sure! Here are some replies';
    expect(await Qwen.instance.replies('Maya: hi'), isNull);
    Qwen.debugAsk = (system, user, {json = false}) async => '   ';
    expect(await Qwen.instance.summarize('Maya: hi'), isNull);
  });

  test('once Qwen is here, the app\'s local AI is Qwen: replies read the chat with the person\'s own lines as "You"', () async {
    Qwen.debugAsk = (system, user, {json = false}) async {
      asked.add((system: system, user: user, json: json));
      return json ? '{"replies": ["On my way", "5 min", "Leaving now"]}' : 'Ana is waiting outside.';
    };
    expect(await LocalAi.instance.status(), 'available');
    final replies = await LocalAi.instance.replies([
      (mine: true, who: 'You', text: 'Almost there?', at: 1),
      (mine: false, who: 'Ana', text: 'I\'m outside', at: 2),
    ]);
    expect(replies, ['On my way', '5 min', 'Leaving now']);
    expect(asked.last.user, 'Chat:\nYou: Almost there?\nAna: I\'m outside');
    expect(await LocalAi.instance.summarize('Ana: I\'m outside'), 'Ana is waiting outside.');
  });

  test('a Mac older than macOS 13.3 is not offered it', () {
    expect(Qwen.macRunsIt('Version 12.7.6 (Build 21H1320)'), isFalse);
    expect(Qwen.macRunsIt('Version 13.2.1 (Build 22D68)'), isFalse);
    expect(Qwen.macRunsIt('Version 13.3 (Build 22E252)'), isTrue);
    expect(Qwen.macRunsIt('Version 26.1 (Build 25B78)'), isTrue);
    expect(Qwen.macRunsIt('unknown'), isFalse);
  });
}
