// A local model's second look at what the automod held (Matt, 2026-12-11: "it should be able to use non LLM models
// for quick flagging then review them with a local AI running on the admin panel (or on a relay later) but the base
// moderation should be able to be good enough without the AI review").
//
// The automod stands on its own; this only advises. Its answer is one of [AutomodAiCall]'s, with a reason, shown beside
// a held message in the review list. Where a space's rules say `act`, a moderator's device that has a model lets
// through what it calls fine; it never takes anything away, so what the automod blocked stays out of sight unless a
// person says otherwise. The model runs where the moderator is: the app's own Qwen (lib/ai/qwen.dart), or any server
// on this computer that speaks OpenAI's chat completions (Ollama, llama.cpp's llama-server, LM Studio). Nothing leaves
// the computer: a server elsewhere is refused.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../ai/qwen.dart';
import '../voice/hangout.dart';
import 'automod.dart';

/// What the model makes of a held message.
enum AutomodAiCall {
  /// It breaks no rule: the automod took it wrongly (a word quoted, reclaimed, or meaning something else).
  fine,

  /// It does what the automod held it for.
  breaks,

  /// It can't tell.
  unsure,
}

/// A model's answer, and why, in a sentence.
class AutomodAiReview {
  const AutomodAiReview(this.call, this.why);
  final AutomodAiCall call;
  final String why;
}

/// What a category reads as, for the model and for people.
const automodCategoryWords = {
  'slur': 'a slur',
  'hate': 'hate against a group',
  'threat': 'a threat',
  'selfharm': 'urging someone to hurt themselves',
  'harassment': 'abuse aimed at someone',
  'sexual': 'sexual harassment',
  'profanity': 'swearing',
  'spam': 'spam or a scam',
  'custom': "one of the space's own words",
};

/// The question every model is asked: one word first, so the answer is read alike from any of them.
const automodAiQuestion =
    'You check messages from a group chat that a word filter flagged. Decide whether the message really breaks the rules: '
    'slurs or hate against people for who they are, abuse aimed at someone, threats, urging someone to hurt themselves, '
    'sexual harassment, or scams. Quoting or discussing such words, condemning them, words used in another sense, jokes '
    'with no one targeted, and ordinary swearing do not break the rules. '
    'Answer with one word, FINE, BREAKS or UNSURE, then a dash and one short sentence saying why.';

/// The words the model is given: what the filter found, then the message.
String automodAiPrompt(String text, AutomodVerdict v) {
  final found = {for (final r in v.reasons) automodCategoryWords[r.category] ?? r.category}.join(', ');
  return 'The filter flagged it for: $found.\nMessage:\n$text';
}

/// A model's answer, read: its first word, and what follows as why. Null where it gave none of the three.
AutomodAiReview? automodAiRead(String? said) {
  if (said == null) return null;
  final m = RegExp(r'^\W*(fine|breaks|unsure)\b\W*(.*)$', caseSensitive: false, dotAll: true).firstMatch(said.trim());
  if (m == null) return null;
  final call = AutomodAiCall.values.byName(m.group(1)!.toLowerCase());
  final why = m.group(2)!.trim().split('\n').first;
  return AutomodAiReview(call, why.length > 200 ? '${why.substring(0, 199)}…' : why);
}

/// Where a moderator's device asks: the app's model, or a server on this computer.
abstract class AutomodReviewer {
  /// A short name for the review list: "Qwen on this device", "llama3.2 at localhost:11434".
  String get label;

  /// What the model makes of [text], held as [v]; null where it couldn't answer.
  Future<AutomodAiReview?> review(String text, AutomodVerdict v);
}

/// The app's own model, where this device has it downloaded (Settings › AI).
class QwenReviewer implements AutomodReviewer {
  const QwenReviewer();
  @override
  String get label => '${Qwen.name} on this device';
  @override
  Future<AutomodAiReview?> review(String text, AutomodVerdict v) async => automodAiRead(await Qwen.instance.answer(automodAiQuestion, automodAiPrompt(text, v)));
}

/// A server on this computer that speaks OpenAI's chat completions: `http://127.0.0.1:11434/v1` for Ollama,
/// `http://127.0.0.1:8080/v1` for llama-server.
class LocalServerReviewer implements AutomodReviewer {
  LocalServerReviewer(this.base, this.model, {HttpClient? client}) : _client = client ?? HttpClient();
  final Uri base;
  final String model;
  final HttpClient _client;

  /// Whether [u] is on this computer: nothing a moderator reviews is sent anywhere else.
  static bool local(Uri u) => (u.scheme == 'http' || u.scheme == 'https') && const {'localhost', '127.0.0.1', '::1', '[::1]'}.contains(u.host);

  /// The usual servers' addresses, to offer.
  static final ollama = Uri.parse('http://127.0.0.1:11434/v1'), llamaServer = Uri.parse('http://127.0.0.1:8080/v1');

  @override
  String get label => '$model at ${base.host}:${base.port}';

  @override
  Future<AutomodAiReview?> review(String text, AutomodVerdict v) async {
    if (!local(base)) return null;
    try {
      final req = await _client.postUrl(base.replace(path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/chat/completions')).timeout(const Duration(seconds: 5));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'model': model,
        'temperature': 0,
        'max_tokens': 80,
        'messages': [
          {'role': 'system', 'content': automodAiQuestion},
          {'role': 'user', 'content': automodAiPrompt(text, v)},
        ],
      }));
      final res = await req.close().timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      final said = ((body['choices'] as List).first as Map)['message']['content'];
      return automodAiRead(said is String ? said : null);
    } catch (_) {
      return null;
    }
  }

  /// The models the server has, by name; empty where it can't be reached.
  Future<List<String>> models() async {
    if (!local(base)) return const [];
    try {
      final req = await _client.getUrl(base.replace(path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/models')).timeout(const Duration(seconds: 3));
      final res = await req.close().timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return const [];
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      return [for (final m in body['data'] as List) if (m is Map && m['id'] is String) m['id'] as String];
    } catch (_) {
      return const [];
    }
  }
}

/// Which model a moderator's device asks, as they chose it (kept in the app's choices), and each held message's
/// answer once asked. Where a space's rules say `act`, it asks of what is held there as it comes, and lets through
/// what the model calls fine ([watch]).
class AutomodAssistant extends ChangeNotifier {
  AutomodAssistant._();
  static final AutomodAssistant instance = AutomodAssistant._();

  /// Where the choice is kept: `automod_ai` (off, qwen, server), `automod_ai_url`, `automod_ai_model`.
  String Function(String key, String fallback)? _choice;
  void Function(String key, String value)? _set;

  void start({required String Function(String key, String fallback) choice, required void Function(String key, String value) set}) {
    _choice = choice;
    _set = set;
    notifyListeners();
  }

  String get kind => _choice?.call('automod_ai', 'off') ?? 'off';
  Uri get server => Uri.tryParse(_choice?.call('automod_ai_url', '') ?? '') ?? LocalServerReviewer.ollama;
  String get model => _choice?.call('automod_ai_model', '') ?? '';

  /// Asks nothing, the app's own model, or a server on this computer ([url] and [model]); a server elsewhere is refused.
  bool choose(String kind, {Uri? url, String? model}) {
    final set = _set;
    if (set == null || !const {'off', 'qwen', 'server'}.contains(kind)) return false;
    if (kind == 'server' && (url == null || !LocalServerReviewer.local(url) || (model ?? '').isEmpty)) return false;
    set('automod_ai', kind);
    if (url != null) set('automod_ai_url', '$url');
    if (model != null) set('automod_ai_model', model);
    _opinions.clear();
    notifyListeners();
    return true;
  }

  /// The model asked; null where none is chosen, or the one chosen isn't on this device.
  AutomodReviewer? get reviewer => switch (kind) {
        'qwen' when Qwen.deviceRunsIt => const QwenReviewer(),
        'server' when model.isNotEmpty && LocalServerReviewer.local(server) => LocalServerReviewer(server, model),
        _ => null,
      };

  /// For a test: the model asked, whatever is chosen.
  @visibleForTesting
  AutomodReviewer? debugReviewer;

  AutomodReviewer? get _asks => debugReviewer ?? reviewer;

  final Map<String, AutomodAiReview?> _opinions = {};
  final Map<String, Future<AutomodAiReview?>> _asking = {};
  static String _key(HeldMessage h) => '${h.message.id}@${h.message.edited ?? 0}';

  /// What the model made of [h]; null where it hasn't been asked, or couldn't answer.
  AutomodAiReview? opinionOf(HeldMessage h) => _opinions[_key(h)];

  /// Whether [h] is being asked of now.
  bool asking(HeldMessage h) => _asking.containsKey(_key(h));

  /// Asks the model of [h], once for each version of it.
  Future<AutomodAiReview?> ask(HeldMessage h) {
    final k = _key(h), r = _asks;
    if (_opinions.containsKey(k)) return Future.value(_opinions[k]);
    if (r == null) return Future.value();
    return _asking[k] ??= r.review(automodTextOf(h.message), h.verdict).then((a) {
      _asking.remove(k);
      _opinions[k] = a;
      while (_opinions.length > 1000) {
        _opinions.remove(_opinions.keys.first);
      }
      notifyListeners();
      return a;
    });
  }

  /// Where [room]'s rules say `act` and this device may review there: asks of each held message as it comes, and lets
  /// through what the model calls fine. Never takes anything away.
  void watch(HangoutRoom room) => room.addListener(() => _act(room));

  void _act(HangoutRoom room) {
    if (room.automod.ai != AutomodAi.act || _asks == null || !room.mayReview) return;
    for (final h in room.reviewable) {
      if (_opinions.containsKey(_key(h)) || asking(h)) continue;
      unawaited(ask(h).then((a) {
        if (a?.call != AutomodAiCall.fine) return;
        final still = room.reviewable.where((x) => x.message.id == h.message.id && x.message.edited == h.message.edited).firstOrNull;
        if (still != null) unawaited(room.approve(still));
      }));
    }
  }
}
