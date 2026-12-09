import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/ai/qwen.dart';

/// The real model, through the app's own [Qwen] and llama.cpp, where a copy of its file is given:
///
///   QWEN_GGUF=/path/to/qwen2.5-1.5b-instruct-q4_k_m.gguf flutter test test/qwen_real_test.dart
///
/// Skipped otherwise (the file is 1.1 GB). It checks the plumbing and the shape of the answers, not their wording.
void main() {
  final gguf = Platform.environment['QWEN_GGUF'];
  test('Qwen sums up a chat and suggests three replies, on this machine', () async {
    final dir = await Directory.systemTemp.createTemp('qwen');
    await Directory('${dir.path}/models').create();
    await Link('${dir.path}/models/${Qwen.file}').create(gguf!);
    Qwen.folder = dir.path;
    Qwen.instance.debugReset();
    await Qwen.instance.look();
    expect(Qwen.instance.state, QwenState.ready);
    const chat = 'Mom: Dad\'s birthday dinner is Sunday at 6 at Lucia\'s\nMom: can you pick up the cake on your way? It\'s under our name';
    final sw = Stopwatch()..start();
    final summary = await Qwen.instance.summarize(chat);
    final replies = await Qwen.instance.replies(chat);
    // ignore: avoid_print
    print('${sw.elapsedMilliseconds} ms\n$summary\n$replies');
    expect(summary, isNotNull);
    expect(summary!.split(' ').length, lessThan(45));
    expect(replies, hasLength(3));
    await Qwen.instance.delete().catchError((_) {}); // Only the link goes: the file it points at stays.
    expect(File(gguf).existsSync(), isTrue);
  }, skip: gguf == null ? 'QWEN_GGUF not set' : false, timeout: const Timeout(Duration(minutes: 3)));
}
