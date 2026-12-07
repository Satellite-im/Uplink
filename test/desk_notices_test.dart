import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/notices.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/standalone/chat_notice.dart';

/// A Mac's own notifications (lib/desktop/notices.dart; Matt, 2026-12-07: "I don't see stuff like "new message from
/// tintin" with a message preview or anything"): who wrote over what they wrote, one per conversation, the words kept
/// back where previews are off or the app is locked, taken away once read, and its conversation opened when pressed.
void main() {
  late List<(String key, String title, String body)> shown;
  late List<String> cleared;
  late List<int> opened;
  late int sounds;
  late bool words;
  late DateTime clock;

  DeskNotices notices() => DeskNotices(
        show: (key, {required title, required body}) async {
          shown.add((key, title, body));
          return true;
        },
        clear: (key) async => cleared.add(key),
        words: () => words,
        sound: () => sounds++,
        open: opened.add,
        now: () => clock,
      );

  setUp(() {
    shown = [];
    cleared = [];
    opened = [];
    sounds = 0;
    words = true;
    clock = DateTime(2026, 12, 7, 9);
  });
  tearDown(() => DeskNotices.use(null));

  Map<String, Object?> from(String who, List<String> lines, {int thread = 9000001}) => {
        'thread': thread,
        'who': who,
        'body': lines.last,
        'lines': [for (final (i, l) in lines.indexed) {'body': l, 'at': 1000 + i}],
        'unread': lines.length,
      };

  test('a friend\'s message is their name over what they wrote, with the app\'s own sound', () {
    notices().friend(from('tintin', ['Are you close?']));
    expect(shown, [('chat:9000001', 'tintin', 'Are you close?')]);
    expect(sounds, 1);
  });

  test('every line still unread is said, the newest few, without the marks it was written with', () {
    final n = notices();
    n.friend(from('tintin', ['one', 'two', '**three**', '> four', 'five', '[six](https://example.com)']));
    expect(shown.single.$3.split('\n'), ['three', 'four', 'five', 'six']);
    expect(DeskNotices.mostLines, 4);
    // A map with no lines (nothing unread by the time it is said): what has just come.
    shown.clear();
    n.friend({'thread': 5, 'who': 'bee', 'body': 'hello'});
    expect(shown, [('chat:5', 'bee', 'hello')]);
  });

  test('previews off, or the app locked: that there is a message and who from, not its words', () {
    words = false;
    final n = notices();
    n.friend(from('tintin', ['The gate code is 4471']));
    n.text(Conversation.from({'id': 7, 'date': 5, 'people': [{'address': '+15550001', 'name': 'Mom'}], 'snippet': 'Call me', 'unread': true}));
    expect(shown, [('chat:9000001', 'tintin', 'New message'), ('chat:7', 'Mom', 'New message')]);
  });

  test('a text on the paired phone is the conversation\'s name over its newest line; a picture alone is a new message', () {
    final n = notices();
    n.text(Conversation.from({'id': 7, 'date': 5, 'people': [{'address': '+15550001', 'name': 'Mom'}], 'snippet': 'Call me when you land', 'unread': true}));
    n.text(Conversation.from({'id': 8, 'date': 6, 'name': 'Family', 'people': [{'address': '+15550001', 'name': 'Mom'}, {'address': '+15550002', 'name': 'Dad'}], 'snippet': '', 'unread': true}));
    expect(shown, [('chat:7', 'Mom', 'Call me when you land'), ('chat:8', 'Family', 'New message')]);
    expect(sounds, 0, reason: 'a text\'s sound is played where the phone tells of it (lib/desktop/remote.dart)');
  });

  test('friends who all wrote while the app was closed ring once as it opens, and again later', () {
    final n = notices();
    n.friend(from('tintin', ['one'], thread: 1));
    n.friend(from('bee', ['two'], thread: 2));
    n.friend(from('kevin', ['three'], thread: 3));
    expect(shown, hasLength(3), reason: 'each conversation has its own notification');
    expect(sounds, 1);
    clock = clock.add(DeskNotices.soundEvery);
    n.friend(from('tintin', ['one', 'four'], thread: 1));
    expect(sounds, 2);
  });

  test('read, its notification goes; pressed, its conversation opens', () {
    final n = notices();
    n.read(9000001);
    expect(cleared, ['chat:9000001']);
    n.pressed('chat:9000001');
    n.pressed('chat:nobody');
    n.pressed('something else');
    expect(opened, [9000001]);
    expect(DeskNotices.threadOf(DeskNotices.keyOf(42)), 42);
  });

  test('a computer that can show nothing loses no message to it', () async {
    final n = DeskNotices(
      show: (key, {required title, required body}) async => throw StateError('no notifications here'),
      clear: (key) async => throw StateError('no notifications here'),
      words: () => true,
    );
    n.friend(from('tintin', ['hi']));
    n.text(Conversation.from({'id': 7, 'date': 5, 'people': [{'address': '+15550001', 'name': 'Mom'}], 'snippet': 'hi', 'unread': true}));
    n.read(7);
    await Future<void>.delayed(Duration.zero);
  });

  test('a computer with notifications is told of its friends\' messages, and one without is not', () {
    expect(ChatNotice.onComputer, isNull);
    expect(ChatNotice.offComputer, isNull);
    DeskNotices.use(notices());
    ChatNotice.onComputer!(from('tintin', ['hi']));
    ChatNotice.offComputer!(9000001);
    expect(shown, [('chat:9000001', 'tintin', 'hi')]);
    expect(cleared, ['chat:9000001']);
    DeskNotices.use(null);
    expect(DeskNotices.instance, isNull);
    expect(ChatNotice.onComputer, isNull);
    expect(ChatNotice.offComputer, isNull);
  });
}
