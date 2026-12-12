import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';

import '../platform_info.dart';
import 'qwen_files_io.dart' if (dart.library.js_interop) 'qwen_files_web.dart' as files;

/// The fetch the model's own file is brought in by, for whatever else is fetched whole and believed only by its
/// SHA-256 (the other networks' helpers, lib/inbox/helper_store.dart): into [path]`.part`, going on from what an
/// earlier try left. A browser has no files, and its half refuses.
Future<void> fetchFileInto(String url, String path, {int? most, required void Function(int got, int? whole) got, required bool Function() stop}) =>
    files.fetchInto(url, path, most: most, got: got, stop: stop);

/// Where the device's own model stands (lib/ai/qwen.dart).
enum QwenState {
  /// Not on this device: a browser, or before the app's folder is known.
  unsupported,

  /// Not fetched yet (or deleted): it can be.
  absent,

  /// Being fetched: [Qwen.got] of [Qwen.bytes].
  downloading,

  /// On the device, checked, ready to be asked.
  ready,

  /// The last fetch failed ([Qwen.error]); it can be tried again, and goes on from where it stopped.
  failed,
}

/// The small language model every device runs for itself (Matt, 2026-12-09: "add a small ollama or qwen llm that
/// summarizes messages on device and gives suggested messages this will be used on the TL;DR page"; asked how, he
/// chose llama.cpp in the app and Qwen on every device, in place of Apple Intelligence and Gemini Nano, so the words
/// read the same everywhere).
///
/// - The model is Qwen2.5 1.5B Instruct (Alibaba's, Apache 2.0) at 4 bits, a single 1.1 GB file. Of those tried on
///   the same three chats it was the smallest to keep straight who said what: Qwen2.5 0.5B and Qwen3 0.6B both got
///   facts backwards ("You picked up the cake"). Answers take about half a second on a Mac.
/// - It is fetched once, when the person asks for it (TL;DR's bar, or Settings › Messages › Summaries), from Qwen's
///   own page on Hugging Face, the way every request of the app goes (through the relay where the address is
///   masked); a fetch cut short goes on from where it stopped, and the file is used only once its SHA-256 is the one
///   below. It is kept in the app's folder (`models/`), and can be deleted again.
/// - It is run by llama.cpp (package:llamadart, in a worker isolate of its own), loaded on first use and let go after
///   [idle] without a question, as it holds about 1.3 GB while loaded. One question at a time.
/// - Nothing it reads or says leaves the device. In a browser there is none.
class Qwen extends ChangeNotifier {
  Qwen._();
  static final Qwen instance = Qwen._();

  /// What it is called where the person sees it.
  static const name = 'Qwen2.5 1.5B';

  /// The file, where it comes from, and what it must be.
  static const file = 'qwen2.5-1.5b-instruct-q4_k_m.gguf';
  static const url = 'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/$file';
  static const sha256 = '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e';
  static const bytes = 1117320736;

  /// [error] where the file that came was not the one it should be.
  static const wrongFile = 'The model downloaded wrong';

  /// How long it stays loaded without a question.
  static const idle = Duration(minutes: 3);

  /// The app's folder, set as a computer's app starts (lib/desktop/main.dart; a phone's is its files folder); the
  /// model is kept in its `models/`. Null in a browser.
  static String? folder;

  /// Stands in for the model in tests: answers [system] and [user] (a JSON object where [json]).
  static Future<String?> Function(String system, String user, {bool json})? debugAsk;

  QwenState get state => _state;
  QwenState _state = QwenState.unsupported;

  /// The bytes fetched so far, while [state] is [QwenState.downloading].
  int get got => _got;
  int _got = 0;

  /// Why the last fetch failed, in a few words.
  String? get error => _error;
  String? _error;

  /// It is on the device and can be asked.
  bool get ready => debugAsk != null || _state == QwenState.ready;

  String? get _path {
    final f = folder ?? files.defaultFolder();
    return f == null ? null : '$f/models/$file';
  }

  bool _looked = false;
  bool _stop = false;
  LlamaEngine? _engine;
  Future<LlamaEngine>? _loading;
  Timer? _letGo;
  Future<void> _turn = Future.value();

  /// This device can run llama.cpp as the app carries it: not an iPhone (left out of its build, pubspec.yaml's hooks),
  /// and not a Mac older than macOS 13.3, which the library is built for (the app itself starts on 12, and loads the
  /// library only when the model is first asked).
  static bool get deviceRunsIt {
    if (PlatformInfo.isWeb || PlatformInfo.isIOS) return false;
    return !PlatformInfo.isMacOS || macRunsIt(PlatformInfo.operatingSystemVersion);
  }

  /// A Mac saying [version] of itself ("Version 14.5 (Build 23F79)") is macOS 13.3 or newer.
  @visibleForTesting
  static bool macRunsIt(String version) {
    final m = RegExp(r'(\d+)\.(\d+)').firstMatch(version);
    if (m == null) return false;
    final major = int.parse(m[1]!), minor = int.parse(m[2]!);
    return major > 13 || (major == 13 && minor >= 3);
  }

  /// Looks once for the model on the device.
  Future<void> look() async {
    if (_looked) return;
    _looked = true;
    final path = _path;
    if (path == null || !files.filesHere || !deviceRunsIt) return;
    final size = await files.sizeOf(path);
    _set(size == bytes ? QwenState.ready : QwenState.absent);
  }

  /// Fetches the model, going on from where an earlier fetch stopped; nothing where it is here or being fetched.
  Future<void> download() async {
    await look();
    final path = _path;
    if (path == null || _state == QwenState.ready || _state == QwenState.downloading || _state == QwenState.unsupported) return;
    _stop = false;
    _error = null;
    _got = 0;
    _set(QwenState.downloading);
    var told = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await files.fetchInto(url, path, most: bytes, stop: () => _stop, got: (got, _) {
        _got = got;
        // Told at most a few times a second: the bar has no more to draw.
        final now = DateTime.now();
        if (now.difference(told) > const Duration(milliseconds: 200)) {
          told = now;
          notifyListeners();
        }
      });
      if (_stop) {
        _set(QwenState.absent);
        return;
      }
      if (await files.partSha256(path) != sha256) {
        // Not the file it should be: thrown away, so the next fetch starts again.
        await files.deleteModel(path);
        throw const FormatException(wrongFile);
      }
      await files.keepPart(path);
      _set(QwenState.ready);
    } catch (e) {
      _error = e is FormatException ? e.message : 'Couldn\'t download the model';
      _set(QwenState.failed);
    }
  }

  /// Stops a fetch; what came is kept, to go on from.
  void stop() => _stop = true;

  /// Deletes the model from the device.
  Future<void> delete() async {
    _stop = true;
    await _unload();
    final path = _path;
    if (path != null) await files.deleteModel(path);
    _got = 0;
    _set(path == null ? QwenState.unsupported : QwenState.absent);
  }

  void _set(QwenState s) {
    _state = s;
    notifyListeners();
  }

  /// One sentence on [transcript] (`<name>: <words>` a line, the person's own as `You:`), or one long [message];
  /// null where it can't say.
  Future<String?> summarize(String transcript, {bool message = false}) async {
    final said = await _ask(
      message
          ? 'Summarize the message below for me in one sentence of at most 25 words. Only use facts from the message. No preamble.'
          : 'Summarize the chat below for me in one sentence of at most 25 words. Each line is "name: message". Lines starting "You:" are mine; everyone else is someone else. Say who said what by name, and say plainly if anyone asked me for something. Only use facts from the chat. No preamble.',
      '${message ? 'Message' : 'Chat'}:\n$transcript',
    );
    final s = said?.trim().replaceAll(RegExp(r'^summary:\s*', caseSensitive: false), '');
    return s == null || s.isEmpty ? null : s;
  }

  /// Three short replies the person could send next in [transcript] (as [summarize] reads it); null where it can't.
  Future<List<String>?> replies(String transcript) async {
    final said = await _ask(
      'Suggest three different short replies I could send next in the chat below, each at most 8 words, written casually like a text, in the chat\'s language. Each line is "name: message"; lines starting "You:" are mine. Reply to the newest messages from others. Do not start a reply with a name.',
      'Chat:\n$transcript',
      json: true,
    );
    if (said == null) return null;
    try {
      final list = (jsonDecode(said) as Map)['replies'] as List;
      final out = [
        for (final r in list)
          if (r is String && r.trim().isNotEmpty) r.trim().replaceAll(RegExp(r'^you:\s*', caseSensitive: false), ''),
      ];
      return out.isEmpty ? null : out.take(3).toList();
    } catch (_) {
      return null;
    }
  }

  /// [system]'s question of [user]'s words, answered in a line or two; null where it can't. For the automod's second
  /// look at what it held (lib/automod/automod_ai.dart).
  Future<String?> answer(String system, String user) => _ask(system, user);

  static const _repliesFormat = {
    'type': 'json_schema',
    'json_schema': {
      'schema': {
        'type': 'object',
        'properties': {
          'replies': {
            'type': 'array',
            'items': {'type': 'string', 'maxLength': 60},
            'minItems': 3,
            'maxItems': 3,
          },
        },
        'required': ['replies'],
      },
    },
  };

  /// Asks the model, one question at a time, loading it where it isn't; null where it isn't here or fails.
  Future<String?> _ask(String system, String user, {bool json = false}) {
    final test = debugAsk;
    if (test != null) return test(system, user, json: json);
    final asked = _turn.then((_) async {
      await look();
      if (_state != QwenState.ready) return null;
      _letGo?.cancel();
      try {
        final engine = await (_loading ??= _load());
        return await engine
            .create(
              [
                LlamaChatMessage.fromText(role: LlamaChatRole.system, text: system),
                LlamaChatMessage.fromText(role: LlamaChatRole.user, text: user),
              ],
              params: GenerationParams(maxTokens: json ? 90 : 70, temp: json ? 0.5 : 0.2),
              responseFormat: json ? _repliesFormat : null,
            )
            .text();
      } catch (_) {
        return null;
      } finally {
        _letGo = Timer(idle, () => unawaited(_unload()));
      }
    });
    _turn = asked.then((_) {}, onError: (_) {});
    return asked;
  }

  Future<LlamaEngine> _load() async {
    try {
      // A chat's last forty lines and the question fit in 2,048 tokens; a smaller context holds less in memory.
      final engine = await LlamaEngine.load(LlamaModel(ModelSource.parse(_path!)), params: const ModelParams(contextSize: 2048));
      _engine = engine;
      return engine;
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  Future<void> _unload() async {
    _letGo?.cancel();
    final engine = _engine;
    _engine = null;
    _loading = null;
    if (engine != null) await engine.dispose();
  }

  /// Puts it back as it was before anything was asked, for tests.
  @visibleForTesting
  void debugReset({QwenState state = QwenState.unsupported, int got = 0}) {
    _state = state;
    _looked = state != QwenState.unsupported;
    _got = got;
    _error = null;
    _stop = false;
  }
}
