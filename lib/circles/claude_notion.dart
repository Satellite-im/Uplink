/// Claude's Notion tools in a circle (Matt, 2026-12-01, of Claude in circles: "and be able to connect to our notion
/// board with the feedback requests").
///
/// Where the circle has Notion on with a token (lib/plugins/notion.dart), the answering device gives Claude tools that
/// read Notion with that token: search what the integration was shared, read a page, and, where the circle's admins
/// named a feedback board (Circle settings › Plugins › Claude › Feedback board), list its requests and file a new one.
/// Claude reads only what the integration was shared in Notion, as every member's device already can; a request it
/// files says who asked, by name and Uplink id, as the Reporter line the board's bounties are paid by.
library;

import 'dart:convert';

import '../notion/notion.dart';

/// Claude's tools over one Notion integration, for one question.
class ClaudeNotionTools {
  ClaudeNotionTools(this.notion, {this.board, required this.asker, required this.askerId, required this.circle});
  final Notion notion;

  /// The feedback board's database id; null where the circle named none.
  final String? board;

  /// Who asked the question, and their id on the hub: what a filed request says of its reporter.
  final String asker, askerId;
  final String circle;

  /// The most a tool's answer says.
  static const most = 12000;

  static Map<String, Object?> _tool(String name, String description, Map<String, Object?> props, List<String> required) => {
        'name': name,
        'description': description,
        'strict': true,
        'input_schema': {'type': 'object', 'properties': props, 'required': required, 'additionalProperties': false},
      };

  /// The tools, as the Messages API takes them.
  List<Map<String, Object?>> get definitions => [
        _tool('notion_search', 'Search the Notion pages and databases this circle\'s Notion integration can see, by words in their titles. Returns up to 10 matches with their ids.',
            {'query': {'type': 'string', 'description': 'Words to look for'}}, ['query']),
        _tool('notion_read', 'Read one Notion page: its properties and what it says. Takes a page id or a Notion link.',
            {'page': {'type': 'string', 'description': 'A page id or a Notion link'}}, ['page']),
        if (board != null) ...[
          _tool(
            'feedback_list',
            'List requests on the circle\'s feedback board (bugs and feature ideas), newest first, with their ID, title, status and other properties. Optionally only those whose title contains some words.',
            {'contains': {'type': 'string', 'description': 'Words the title must contain; empty for all'}},
            ['contains'],
          ),
          _tool(
            'feedback_add',
            'File a new request on the circle\'s feedback board, for the person who asked. Only when they ask for something to be filed or reported, and only once you have a clear title and details.',
            {
              'title': {'type': 'string', 'description': 'A short title: what is wrong, or what is wanted'},
              'details': {'type': 'string', 'description': 'What happens, what was expected, and steps to see it, as the person said'},
            },
            ['title', 'details'],
          ),
        ],
      ];

  /// The system prompt's words on these tools.
  String get guide => board == null
      ? 'You can read this circle\'s Notion with the notion_search and notion_read tools.'
      : 'You can read this circle\'s Notion with notion_search and notion_read, and its feedback board (bugs and feature requests) with feedback_list. '
          'When someone asks you to report a bug or suggest a feature, check feedback_list for one like it first; if there is none, file it with feedback_add and say its link.';

  /// What tool [name] says for [input]; a line saying what went wrong where it couldn't.
  Future<String> run(String name, Map<String, dynamic> input) async {
    try {
      final out = switch (name) {
        'notion_search' => await _search('${input['query'] ?? ''}'),
        'notion_read' => await _read('${input['page'] ?? ''}'),
        'feedback_list' when board != null => await _list('${input['contains'] ?? ''}'),
        'feedback_add' when board != null => await _add('${input['title'] ?? ''}', '${input['details'] ?? ''}'),
        _ => 'No such tool.',
      };
      return out.length > most ? '${out.substring(0, most)}…' : out;
    } on NotionError catch (e) {
      return 'Notion: ${e.words}';
    }
  }

  Future<String> _search(String query) async {
    final j = await notion.request('POST', 'search', body: {'query': query, 'page_size': 10});
    final results = j['results'] is List ? j['results'] as List : const [];
    if (results.isEmpty) return 'Nothing found.';
    return [
      for (final r in results)
        if (r is Map) '- ${r['object']} ${r['id']}: ${r['object'] == 'database' ? plain(r['title']) : titleOf(r)} (${r['url'] ?? ''})',
    ].join('\n');
  }

  static String? idOf(String s) {
    final t = s.trim();
    final link = NotionLink.of(t);
    if (link != null) return link.id;
    final hex = t.toLowerCase().replaceAll('-', '');
    return RegExp(r'^[0-9a-f]{32}$').hasMatch(hex) ? hex : null;
  }

  Future<String> _read(String page) async {
    final id = idOf(page);
    if (id == null) return 'That is not a Notion page id or link.';
    final p = await notion.request('GET', 'pages/$id');
    final blocks = await notion.request('GET', 'blocks/$id/children?page_size=100');
    final lines = <String>[
      'Title: ${titleOf(p)}',
      'Link: ${p['url'] ?? ''}',
      ...propertiesOf(p).entries.map((e) => '${e.key}: ${e.value}'),
      '',
      for (final b in (blocks['results'] is List ? blocks['results'] as List : const []))
        if (b is Map) ?blockText(b),
    ];
    return lines.join('\n');
  }

  Future<String> _list(String contains) async {
    final db = await notion.request('GET', 'databases/$board');
    final title = titleProperty(db);
    final j = await notion.request('POST', 'databases/$board/query', body: {
      'page_size': 25,
      'sorts': [
        {'timestamp': 'created_time', 'direction': 'descending'},
      ],
      if (contains.trim().isNotEmpty && title != null) 'filter': {'property': title, 'title': {'contains': contains.trim()}},
    });
    final rows = j['results'] is List ? j['results'] as List : const [];
    if (rows.isEmpty) return 'No requests found.';
    return [
      for (final r in rows)
        if (r is Map) '- ${titleOf(r)} | ${propertiesOf(r).entries.where((e) => e.key != title).map((e) => '${e.key}: ${e.value}').join(' | ')} | ${r['url'] ?? ''}',
    ].join('\n');
  }

  Future<String> _add(String title, String details) async {
    final t = title.trim(), d = details.trim();
    if (t.isEmpty) return 'A request needs a title.';
    final db = await notion.request('GET', 'databases/$board');
    final prop = titleProperty(db);
    if (prop == null) return 'The board has no title property.';
    List<Map<String, Object?>> rich(String s) => [
          for (var i = 0; i < s.length && i < 6000; i += 1900) {'type': 'text', 'text': {'content': s.substring(i, (i + 1900).clamp(0, s.length))}},
        ];
    final page = await notion.request('POST', 'pages', body: {
      'parent': {'database_id': board},
      'properties': {
        prop: {'title': rich(t.length > 200 ? t.substring(0, 200) : t)},
      },
      'children': [
        {
          'object': 'block',
          'type': 'callout',
          'callout': {'rich_text': rich('Reporter: $asker · Uplink id $askerId · filed by Claude from $circle'), 'icon': {'type': 'emoji', 'emoji': '🙋'}},
        },
        if (d.isNotEmpty) {'object': 'block', 'type': 'paragraph', 'paragraph': {'rich_text': rich(d)}},
      ],
    });
    return 'Filed: ${titleOf(page)} (${page['url'] ?? ''})';
  }

  // --- what Notion's answers say, as words ---------------------------------------------------------------------

  static String plain(Object? rich) => rich is List ? [for (final x in rich) if (x is Map && x['plain_text'] is String) x['plain_text'] as String].join().trim() : '';

  /// The name of [db]'s title property.
  static String? titleProperty(Map<String, Object?> db) {
    final props = db['properties'];
    if (props is! Map) return null;
    for (final e in props.entries) {
      if (e.value is Map && (e.value as Map)['type'] == 'title') return '${e.key}';
    }
    return null;
  }

  static String titleOf(Map page) {
    final props = page['properties'];
    if (props is Map) {
      for (final p in props.values) {
        if (p is Map && p['type'] == 'title') {
          final t = plain(p['title']);
          if (t.isNotEmpty) return t;
        }
      }
    }
    return 'Untitled';
  }

  /// [page]'s properties other than its title, as words, those that say something.
  static Map<String, String> propertiesOf(Map page) {
    final props = page['properties'];
    if (props is! Map) return const {};
    final out = <String, String>{};
    for (final e in props.entries) {
      final p = e.value;
      if (p is! Map || p['type'] == 'title') continue;
      final v = valueOf(p);
      if (v.isNotEmpty) out['${e.key}'] = v;
    }
    return out;
  }

  static String valueOf(Map p) {
    final v = p[p['type']];
    String names(Object? l) => l is List ? [for (final x in l) if (x is Map) '${x['name'] ?? x['plain_text'] ?? ''}'].where((s) => s.isNotEmpty).join(', ') : '';
    return switch (p['type']) {
      'rich_text' => plain(v),
      'status' || 'select' => v is Map ? '${v['name'] ?? ''}' : '',
      'multi_select' || 'people' => names(v),
      'date' => v is Map ? '${v['start'] ?? ''}${v['end'] != null ? ' to ${v['end']}' : ''}' : '',
      'checkbox' => v == true ? 'Yes' : '',
      'number' => v is num ? '$v' : '',
      'url' || 'email' || 'phone_number' => v is String ? v : '',
      'unique_id' => v is Map && v['number'] != null ? '${v['prefix'] != null ? '${v['prefix']}-' : ''}${v['number']}' : '',
      'created_time' || 'last_edited_time' => v is String ? v : '',
      'formula' => v is Map ? '${v[v['type']] ?? ''}' : '',
      _ => '',
    };
  }

  /// What block [b] says, in a line; null for one with no words.
  static String? blockText(Map b) {
    final type = b['type'];
    final body = b[type];
    if (body is! Map) return null;
    final words = plain(body['rich_text']);
    if (words.isEmpty) return null;
    return switch (type) {
      'heading_1' => '# $words',
      'heading_2' => '## $words',
      'heading_3' => '### $words',
      'bulleted_list_item' => '- $words',
      'numbered_list_item' => '1. $words',
      'to_do' => '[${body['checked'] == true ? 'x' : ' '}] $words',
      'quote' => '> $words',
      'code' => '```\n$words\n```',
      _ => words,
    };
  }

  /// [input] as a map, whatever came.
  static Map<String, dynamic> inputOf(Object? input) {
    if (input is Map) return input.cast<String, dynamic>();
    if (input is String) {
      try {
        final j = jsonDecode(input);
        if (j is Map) return j.cast<String, dynamic>();
      } catch (_) {}
    }
    return const {};
  }
}
