/// What a developer and the reviewer should look at again in a pack that has no error: warnings only.
library;

import 'manifest.dart';

// Words that are in nearly every text: a phrase of one of these alone tags almost everything.
const Set<String> _commonWords = {'the', 'you', 'your', 'and', 'for', 'are', 'our', 'this', 'that', 'with', 'have', 'will', 'from', 'now', 'get', 'new', 'can', 'any', 'all', 'one', 'out', 'day', 'see', 'use', 'hi', 'hello', 'thanks', 'ok', 'yes', 'no'};
final RegExp _run = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// What a developer and the reviewer should look at again: warnings only (broad_phrase, description_link, unused_tag,
/// opens_links).
List<PackIssue> lintPack(PluginPack pack) {
  final out = <PackIssue>[];
  void warn(String code, String path, String words) => out.add(PackIssue(code, path, '$path: $words', severity: PackSeverity.warning));
  final rules = pack.rules;
  for (var i = 0; i < rules.tags.length; i++) {
    final rule = rules.tags[i];
    for (final (key, phrases) in [('any', rule.any), ('all', rule.all)]) {
      for (var j = 0; j < phrases.length; j++) {
        final p = phrases[j];
        if (p.hasToken) continue;
        final runs = [for (final m in _run.allMatches(p.source)) m[0]!];
        if (runs.length == 1 && (runs.single.length <= 4 || _commonWords.contains(runs.single.toLowerCase()))) {
          warn('broad_phrase', 'rules.tags[$i].$key[$j]', '"${p.source}" is one short or common word: it will match a great many texts.');
        }
      }
    }
  }
  final description = pack.description.toLowerCase();
  if (description.contains('http://') || description.contains('https://') || description.contains('www.')) {
    warn('description_link', 'description', 'holds a web address: put your page in "support", and a page a button opens in "links".');
  }
  final used = <String>{};
  // A tag nothing asks for: [used] gathers every tag a condition or a template names, and each tag rule's is held
  // against it.
  void uses(PackWhen? w) {
    if (w == null) return;
    used
      ..addAll(w.tagged)
      ..addAll(w.untagged);
  }

  void inTemplate(String? t) {
    if (t == null) return;
    for (final m in RegExp(r'\{tag:([a-z][a-z0-9]{0,15})\}').allMatches(t)) {
      used.add(m[1]!);
    }
  }

  for (final r in rules.tags) {
    uses(r.when);
  }
  for (final s in rules.sections) {
    uses(s.takes);
    inTemplate(s.row?.value);
    inTemplate(s.row?.caption);
  }
  for (final a in rules.actions) {
    uses(a.when);
    if (a.verb == 'copy') inTemplate(a.text);
  }
  for (final r in rules.incoming) {
    uses(r.when);
  }
  final told = <String>{};
  for (var i = 0; i < rules.tags.length; i++) {
    final tag = rules.tags[i].tag;
    if (used.contains(tag) || !told.add(tag)) continue;
    warn('unused_tag', 'rules.tags[$i].tag', '"$tag" is given, and nothing asks for it: no section takes it, no row shows it, and no button or rule asks about it.');
  }
  if (pack.links.isNotEmpty && rules.actions.any((a) => a.verb == 'link')) {
    warn('opens_links', 'links[0]', 'Opens ${pack.links.first} when pressed: check it is the developer\'s own page.');
  }
  return out;
}
