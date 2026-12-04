import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/sms.dart' show Person;
import 'package:ghost_messaging/dm_reply.dart';
import 'package:ghost_messaging/ui/flat_line.dart' show FlatQuote;
import 'package:ghost_messaging/ui/thread.dart';

import 'support/list_harness.dart';

// GMFB-93, @tintin, Windows 0.13.7: "When you right click the message you can't reply to users message in DM like you
// can in servers/circles". A reply is written into the words, as people quote in a text (lib/dm_reply.dart).

List<String> _phone(List<Map<String, Object?>> messages) {
  final sent = <String>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
    final a = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'status':
        return const {'isDefault': true, 'contacts': true, 'notifications': true, 'phone': true};
      case 'messages':
        return messages;
      case 'send':
        sent.add('${a['body']}');
        return 9;
      case 'e2e':
        return {'address': a['address'], 'state': 'none', 'verified': false, 'changed': false};
      case 'prefs':
        return <String, String>{};
      case 'ghostPeers':
      case 'netSmsAvailable':
        return false;
      default:
        return null;
    }
  });
  return sent;
}

void main() {
  group('the words', () {
    test('a reply quotes the first line of what it answers, cut short, and reads back', () {
      expect(dmReplyBody('See you at eight', 'Yes!'), '> See you at eight\nYes!');
      expect(dmReplyOf('> See you at eight\nYes!'), (quote: 'See you at eight', text: 'Yes!'));
      final long = 'a' * 200;
      expect(dmReplyQuote(long).length, dmReplyMost);
      expect(dmReplyQuote('first\nsecond'), 'first');
      expect(dmReplyQuote(''), 'A picture or a file');
      expect(dmReplyQuote('> older\nthe answer'), 'the answer', reason: 'a reply answered quotes its answer');
      expect(dmReplyOf('> just a quote'), isNull);
      expect(dmReplyOf('plain words'), isNull);
      expect(dmReplyOf('>no space\nx'), isNull);
    });
  });

  const maya = Person(address: '+15551230042', name: 'Maya Chen');

  testWidgets('Reply on a message quotes it over the box and in what is sent; a reply shows its quote over the bubble', (tester) async {
    final sent = _phone([
      {'id': 1, 'kind': 'sms', 'address': maya.address, 'body': 'See you at eight', 'date': 1000, 'outgoing': false, 'state': 'received', 'read': true, 'thread': 9},
      {'id': 2, 'kind': 'sms', 'address': maya.address, 'body': '> Dinner first?\nAlways', 'date': 2000, 'outgoing': false, 'state': 'received', 'read': true, 'thread': 9},
    ]);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
    await settle(tester);

    // A reply that came in: its quote over it, the answer alone in the bubble.
    expect(find.widgetWithText(FlatQuote, 'Dinner first?'), findsOneWidget);
    expect(find.text('Always'), findsOneWidget);
    expect(find.textContaining('> Dinner'), findsNothing);

    await tester.longPress(find.text('See you at eight'));
    await settle(tester);
    await tester.tap(find.text('Reply'));
    await settle(tester);
    expect(find.byKey(const ValueKey('thread-replying')), findsOneWidget);
    expect(find.text('Replying to Maya Chen'), findsOneWidget);

    await tester.showKeyboard(find.byType(EditableText));
    tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'On my way', selection: TextSelection.collapsed(offset: 9)));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await settle(tester);
    expect(sent, ['> See you at eight\nOn my way']);
    expect(find.byKey(const ValueKey('thread-replying')), findsNothing, reason: 'gone once sent');
  });

  // GMFB-137 (tintin: "edit message feature?"; Matt: "Pencil on hover + Up arrow").
  testWidgets('Up in an empty box puts my last message in it to change, past a newer one of theirs; not with words in it', (tester) async {
    _phone([
      {'id': 1, 'kind': 'sms', 'address': maya.address, 'body': 'Old words of mine', 'date': 1000, 'outgoing': true, 'state': 'sent', 'read': true, 'thread': 9},
      {'id': 2, 'kind': 'sms', 'address': maya.address, 'body': 'See you at eight', 'date': 2000, 'outgoing': true, 'state': 'sent', 'read': true, 'thread': 9},
      {'id': 3, 'kind': 'sms', 'address': maya.address, 'body': 'Great', 'date': 3000, 'outgoing': false, 'state': 'received', 'read': true, 'thread': 9},
    ]);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
    await settle(tester);
    await tester.showKeyboard(find.byType(EditableText));
    String box() => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'half', selection: TextSelection.collapsed(offset: 4)));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(box(), 'half', reason: 'Up moves through words being written');

    tester.testTextInput.updateEditingValue(const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0)));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settle(tester);
    expect(box(), 'See you at eight', reason: 'my newest, not her newer one');
  });

  // GMFB-138, Matt: "Missing hairline border below the chat header when talking in a conversation".
  testWidgets('a hairline across the conversation under its header', (tester) async {
    _phone([
      {'id': 1, 'kind': 'sms', 'address': maya.address, 'body': 'See you at eight', 'date': 1000, 'outgoing': false, 'state': 'received', 'read': true, 'thread': 9},
    ]);
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, const ThreadScreen(thread: 9, people: [maya]), AppState());
    await settle(tester);
    final rule = find.byKey(const ValueKey('page-rule'));
    expect(rule, findsOneWidget);
    final page = tester.getRect(find.byType(ThreadScreen));
    expect(tester.getRect(rule).width, page.width, reason: 'across the whole page');
    expect(tester.getRect(rule).top, lessThan(tester.getRect(find.text('See you at eight')).top), reason: 'over the messages');
    if (autoUpdateGoldenFiles) await expectLater(find.byType(ThreadScreen), matchesGoldenFile('../build/rule/thread.png'));
  });
}
