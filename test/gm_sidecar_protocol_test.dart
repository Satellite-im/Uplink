import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/gm_web.dart';

/// The computer's own Google Messages helper as a process (lib/desktop/gm_web.dart; sidecar/gmessages): found where
/// it is named, started with its folder, asked one JSON line at a time and answered by the id each ask went under, and
/// what it says of itself (a QR code, paired, another session taking over, the phone not answering) shown. When it
/// stops, whatever waited on it fails rather than waiting forever. test/gm_web_test.dart has the conversations folded
/// into the list, with the helper stood in for by a function; here it is a real process, a shell script that speaks
/// the helper's lines, so nothing reaches Google.
void main() {
  final gm = GmWeb.instance;
  late Directory dir;
  late File helper;

  /// The helper's lines: each ask answered as sidecar/gmessages does, and "die" makes it stop as a crash would.
  const script = r'''#!/bin/sh
printf '%s' "$*" > "$HERE/args"
__START__
while IFS= read -r line; do
  id=$(printf '%s' "$line" | sed -n 's/.*"id":\([0-9]*\).*/\1/p')
  op=$(printf '%s' "$line" | sed -n 's/.*"op":"\([a-z_]*\)".*/\1/p')
  printf '%s\n' "$line" >> "$HERE/asked"
  case "$op" in
    status) echo "{\"id\":$id,\"ok\":{\"paired\":true,\"connected\":true,\"phone\":\"+15550100199\"}}" ;;
    conversations) echo "{\"id\":$id,\"ok\":{\"items\":[{\"id\":\"c1\",\"name\":\"Maya\"},{\"id\":\"c2\",\"name\":\"Trip\"}]}}" ;;
    pair) echo "{\"id\":$id,\"ok\":{}}"; echo '{"ev":"qr","url":"https://support.google.com/messages/?p=web_computer#?c=abc"}' ;;
    pair_google) echo "{\"id\":$id,\"error\":\"those cookies are not signed in\"}" ;;
    unpair) echo "{\"id\":$id,\"ok\":{}}" ;;
    hold) ;;
    die) exit 3 ;;
    *) echo "not json"; echo "{\"id\":$id,\"ok\":null}" ;;
  esac
done
''';

  /// The helper as a file, starting with [start]: what it says first.
  void write({String start = """echo '{"ev":"ready"}'"""}) => helper.writeAsStringSync(script.replaceAll(r'$HERE', dir.path).replaceFirst('__START__', start));

  /// What the helper was asked, a line each.
  List<String> asked() {
    final f = File('${dir.path}/asked');
    return f.existsSync() ? f.readAsLinesSync() : const [];
  }

  /// Waits for [ok], as the helper's lines come in their own time: a condition, never a time, decides.
  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 4000 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(ok(), isTrue);
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('gm-sidecar-');
    helper = File('${dir.path}/gmsidecar');
    write();
    await Process.run('chmod', ['755', helper.path]);
    gm
      ..standIn = null
      ..paired = false
      ..connected = false
      ..inactive = false
      ..qr = null
      ..problem = null
      ..conversations.clear();
  });

  tearDown(() async {
    await gm.stop();
    dir.deleteSync(recursive: true);
  });

  test('found where GHOST_GMSIDECAR names one that is there; not where it names nothing', () {
    expect(GmWeb.find({'GHOST_GMSIDECAR': helper.path}), helper.path);
    expect(GmWeb.find({'GHOST_GMSIDECAR': '${dir.path}/missing'}), isNot('${dir.path}/missing'));
  });

  test('started, it says it is ready, and how it stands and its conversations are read at once', () async {
    final changes = <int>[];
    final sub = gm.changed.stream.listen(changes.add);
    addTearDown(sub.cancel);
    await gm.start(dir, env: {'GHOST_GMSIDECAR': helper.path});
    expect(gm.available, isTrue);
    await until(() => gm.conversations.length == 2);
    expect(File('${dir.path}/args').readAsStringSync(), '--dir ${dir.path}/gmessages', reason: 'its session kept in the app\'s folder');
    expect([gm.paired, gm.connected, gm.phone], [true, true, '+15550100199']);
    expect(gm.conversations['c2']!['name'], 'Trip');
    expect(changes, contains(-1));
    expect(asked().first, contains('"op":"status"'));
    expect(asked()[1], allOf(contains('"op":"conversations"'), contains('"count":200')));
  });

  test('pairing shows the QR code it gives; a Google sign-in it refuses says why; unpaired, its conversations go', () async {
    await gm.start(dir, env: {'GHOST_GMSIDECAR': helper.path});
    await until(() => gm.paired);
    await gm.pair();
    await until(() => gm.qr != null);
    expect(gm.qr, startsWith('https://support.google.com/messages/'));
    expect(await gm.pairGoogle({'SID': 'x'}), 'those cookies are not signed in');
    expect(asked().last, contains('"cookies":{"SID":"x"}'));
    await gm.unpair();
    expect(gm.paired, isFalse);
    expect(gm.conversations, isEmpty);
  });

  test('an answer it gives as an error is thrown in its words; a line that isn\'t JSON is passed over', () async {
    await gm.start(dir, env: {'GHOST_GMSIDECAR': helper.path});
    expect(await gm.ask('something_else'), isEmpty, reason: 'answered with nothing, after a line that isn\'t JSON');
    await expectLater(gm.ask('pair_google'), throwsA(isA<GmWebError>().having((e) => '$e', 'words', 'those cookies are not signed in')));
  });

  test('when it stops, what waited on it fails at once, and it is not asked again until it is back', () async {
    await gm.start(dir, env: {'GHOST_GMSIDECAR': helper.path});
    await until(() => gm.connected);
    final held = gm.ask('hold');
    unawaited(gm.ask('die').then((_) {}, onError: (_) {}));
    await expectLater(held, throwsA(isA<StateError>().having((e) => e.message, 'message', 'The Google Messages helper stopped')));
    expect(gm.connected, isFalse);
    await expectLater(gm.ask('status'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'The Google Messages helper is not running')));
  });

  test('what it says of itself is shown: the emoji to tap, pairing that failed, another session has it, the phone not answering', () async {
    File('${dir.path}/events').writeAsStringSync([
      '{"ev":"emoji","emoji":"🦊"}',
      '{"ev":"pair_failed","why":"timed out"}',
      '{"ev":"inactive"}',
      '{"ev":"phone","responding":false}',
    ].join('\n'));
    write(start: 'cat "${dir.path}/events"; echo');
    final emojis = <String?>[];
    void heard() => emojis.add(gm.emoji);
    gm.addListener(heard);
    addTearDown(() => gm.removeListener(heard));
    await gm.start(dir, env: {'GHOST_GMSIDECAR': helper.path});
    await until(() => gm.problem == 'Your phone isn\'t answering Google Messages');
    expect(emojis.first, '🦊');
    expect(gm.emoji, isNull, reason: 'pairing that failed puts the emoji away');
    expect(gm.inactive, isTrue);
    expect(asked(), isEmpty, reason: 'nothing asked: it never said it was ready');
  });

  test('a copy without the helper says so when asked, and starts nothing', () async {
    await gm.start(dir, env: {'GHOST_GMSIDECAR': '${dir.path}/missing'});
    if (gm.available) return; // A developer's own build of the helper in the working folder is found instead.
    await expectLater(gm.ask('status'), throwsA(isA<StateError>().having((e) => e.message, 'message', 'This copy has no Google Messages helper')));
  });
}
