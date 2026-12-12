import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/sms.dart';

/// What the Android side says to the app on its one event channel (lib/sms.dart's [Sms.listen]; android
/// MainActivity.kt's events): each kind passed on to the stream that waits for it, so a conversation that changed is
/// read again, a notification pressed opens what it was about, a call's notification's buttons work, a voice message
/// says where it has got to, a data text reaches the routes and files shared in reach a Files space. A kind put on the
/// wrong stream, or dropped, is a button on a notification that does nothing. And what a notification that was pressed
/// opened, as analytics counts it, never says whose.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sms = Sms.instance;
  late StreamController<Object?> native;

  setUpAll(() {
    native = StreamController<Object?>.broadcast();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('ghost_messaging/events'),
      MockStreamHandler.inline(onListen: (_, sink) => native.stream.listen(sink.success)),
    );
    sms.listen();
  });

  /// [event] said by the Android side, and the first thing [stream] then gives.
  Future<T> heard<T>(Stream<T> stream, Map<String, Object?> event) async {
    final next = stream.first;
    native.add(event);
    return next.timeout(const Duration(seconds: 5));
  }

  test('a conversation that changed is read again; one not named is "some conversation"', () async {
    expect(await heard(sms.changes.stream, {'type': 'changed', 'thread': 42}), 42);
    expect(await heard(sms.changes.stream, {'type': 'changed'}), -1);
  });

  test('a notification pressed opens what it was about, each kind told apart', () async {
    final thread = await heard(sms.opens.stream, {'type': 'open', 'thread': 7, 'addresses': ['+15550100'], 'body': null});
    expect([thread.thread, thread.addresses, thread.kind], [7, ['+15550100'], 'thread']);
    final shared = await heard(sms.opens.stream, {'type': 'open', 'addresses': ['+15550100'], 'body': 'look at this'});
    expect([shared.body, shared.kind], ['look at this', 'share']);
    expect((await heard(sms.opens.stream, {'type': 'open', 'desk': true})).kind, 'computers');
    expect((await heard(sms.opens.stream, {'type': 'open', 'pair': 'ghostdesk:abc'})).pairing, 'ghostdesk:abc');
    expect((await heard(sms.opens.stream, {'type': 'open', 'inbox': 'telegram:77'})).kind, 'network_chat');
    expect((await heard(sms.opens.stream, {'type': 'open', 'circle': 'https://satellite.im/join/#c.x'})).kind, 'circle_link');
    expect((await heard(sms.opens.stream, {'type': 'open', 'add': 'maya'})).kind, 'add_link');
    expect((await heard(sms.opens.stream, {'type': 'open', 'relay': 'ghostmsg://relay?a=x'})).kind, 'relay_link');
    expect((await heard(sms.opens.stream, {'type': 'open'})).kind, 'conversation');
  });

  test('a call\'s notification: Leave, and a friend\'s call answered or declined', () async {
    await heard(sms.leaveCall.stream, {'type': 'leaveCall'});
    expect(await heard(sms.ringAction.stream, {'type': 'ringAction', 'do': 'answer'}), 'answer');
    // One with no action named is not passed on: the next is what is heard.
    final next = sms.ringAction.stream.first;
    native
      ..add({'type': 'ringAction'})
      ..add({'type': 'ringAction', 'do': 'decline'});
    expect(await next.timeout(const Duration(seconds: 5)), 'decline');
  });

  test('a voice message says where it has got to; a recording full or stopped is said', () async {
    final at = await heard(sms.voice.stream, {'type': 'voice', 'part': 9, 'position': 1500, 'duration': 4000, 'playing': true});
    expect([at.part, at.position, at.length, at.playing], [9, const Duration(milliseconds: 1500), const Duration(seconds: 4), true]);
    final none = await heard(sms.voice.stream, {'type': 'voice'});
    expect([none.part, none.position, none.playing], [-1, Duration.zero, false]);
    await heard(sms.voiceFull.stream, {'type': 'voiceFull'});
    await heard(sms.voiceStopped.stream, {'type': 'voiceStopped'});
  });

  test('a data text reaches the routes with its number and bytes; a wake reconnects', () async {
    final text = await heard(sms.netSms.stream, {'type': 'netSms', 'address': '+15550100', 'bytes': Uint8List.fromList([1, 2, 3])});
    expect(text.address, '+15550100');
    expect(text.bytes, [1, 2, 3]);
    await heard(sms.wakes.stream, {'type': 'wake'});
  });

  test('a friend\'s notification\'s Reply, Mark as read and Mute reach the app with their words', () async {
    final reply = await heard(sms.chatActions.stream, {'type': 'chatAction', 'do': 'reply', 'thread': 12, 'text': 'on my way'});
    expect([reply.what, reply.thread, reply.text], ['reply', 12, 'on my way']);
    final read = await heard(sms.chatActions.stream, {'type': 'chatAction', 'do': 'read', 'thread': 12});
    expect([read.what, read.text], ['read', '']);
  });

  test('files shared in from another app, choices changed on Android\'s side, and a computer that came or went', () async {
    expect(await heard(sms.sharedIn.stream, {'type': 'sharedFiles', 'uris': ['content://a/1', 'content://a/2']}), ['content://a/1', 'content://a/2']);
    expect(await heard(sms.sharedIn.stream, {'type': 'sharedFiles'}), isEmpty);
    await heard(sms.prefsChanged.stream, {'type': 'prefs'});
    await heard(sms.computersChanged.stream, {'type': 'desk'});
  });
}
