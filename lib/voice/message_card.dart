import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A card in a space's message, put there by an app built on Uplink with the SDK (Matt, 2026-12-10: "custom embeds
/// users click to open a trade in the trading app"): a trade, an order, a match, a listing. A title, a few words, facts
/// in a row, the link it opens and up to three buttons, and the app's own data, which only that app reads.
///
/// It rides in the message's `em` (HangoutMessage.cards), with the words in `w` and a line for each card in `x`, which
/// is what a build from before shows. Read exactly as the SDK reads it (uplink-sdk core/src/embed.rs, its Dart
/// dart/lib/src/embed.dart), held by the SDK's vectors (test/vectors/embeds_v1.json, test/message_card_test.dart):
///
/// - `k`, its kind: the app's word for it, `[a-z0-9][a-z0-9_.-]{0,31}`; anything else reads as `card`.
/// - `ti` title (120 characters at most), `ds` words (1000), `ft` a footer (120): trimmed, cut where longer.
/// - `u`, the link it opens, and a button's `u`: `https://` only, 1024 characters at most, no spaces or control
///   characters. Nothing on a card can start another program on its own: a link is handed to the system, which opens
///   the app that claims it (a universal link, an App Link) or the browser.
/// - `c`, an accent colour, `#rrggbb`.
/// - `fl`, facts: the first 8 with words in `v` (200), each with a name `n` (40).
/// - `ac`, buttons: the first 3 with a label `l` (40) and a link `u` or an id `id` (`[A-Za-z0-9_.:-]{1,64}`) for the
///   app that made it to act on; the app here opens a button's link, and shows one with an id alone not at all.
/// - `d`, the app's own data: a JSON object of 2048 bytes at most. Kept as it came, never shown.
/// - A card with no title, words, facts or link is left off; a message carries [most] at most.
@immutable
class MessageCard {
  const MessageCard(this.kind, {this.title = '', this.description = '', this.link, this.color, this.fields = const [], this.actions = const [], this.footer = '', this.data});

  /// The app's word for what it is: `trade`.
  final String kind;
  final String title;
  final String description;

  /// What pressing it opens: `https://` only.
  final String? link;

  /// Its accent, `#rrggbb` in small letters.
  final String? color;
  final List<({String name, String value})> fields;
  final List<({String label, String? link, String? id})> actions;
  final String footer;

  /// The app's own data, as it came.
  final Map<String, Object?>? data;

  static const most = 4;
  static const titleMost = 120, descriptionMost = 1000, footerMost = 120;
  static const fieldNameMost = 40, fieldValueMost = 200, labelMost = 40, linkMost = 1024;
  static const fieldsMost = 8, actionsMost = 3, dataMost = 2048;

  static final _kind = RegExp(r'^[a-z0-9][a-z0-9_.-]{0,31}$');
  static final _actionId = RegExp(r'^[A-Za-z0-9_.:-]{1,64}$');
  static final _color = RegExp(r'^#[0-9a-fA-F]{6}$');
  static final _badInLink = RegExp(r'[\s\x00-\x1f\x7f-\x9f]');

  /// Trimmed, and cut to [most] characters (counted as the SDK counts them, by code point).
  static String _cut(String s, int most) {
    final t = s.trim();
    final runes = t.runes;
    return runes.length <= most ? t : String.fromCharCodes(runes.take(most));
  }

  static String _text(Object? j, String key, int most) {
    final v = j is Map ? j[key] : null;
    return v is String ? _cut(v, most) : '';
  }

  /// [s] where it may be a card's link: `https://` and something after, short enough, no spaces or control characters.
  static String? linkOf(Object? s) {
    if (s is! String) return null;
    final t = s.trim();
    final ok = t.length > 8 && t.substring(0, 8).toLowerCase() == 'https://' && t.runes.length <= linkMost && !_badInLink.hasMatch(t);
    return ok ? t : null;
  }

  static Map<String, Object?>? _dataOf(Object? v) {
    if (v is! Map || v.keys.any((k) => k is! String)) return null;
    final d = v.cast<String, Object?>();
    try {
      return utf8.encode(jsonEncode(d)).length <= dataMost ? d : null;
    } catch (_) {
      return null;
    }
  }

  /// A card from what came, as much of it as a card may hold; null where it is not one.
  static MessageCard? fromJson(Object? j) {
    if (j is! Map) return null;
    final fields = <({String name, String value})>[];
    final fl = j['fl'];
    for (final f in fl is List ? fl : const []) {
      if (fields.length >= fieldsMost) break;
      final value = _text(f, 'v', fieldValueMost);
      if (value.isNotEmpty) fields.add((name: _text(f, 'n', fieldNameMost), value: value));
    }
    final actions = <({String label, String? link, String? id})>[];
    final ac = j['ac'];
    for (final a in ac is List ? ac : const []) {
      if (actions.length >= actionsMost) break;
      if (a is! Map) continue;
      final label = _text(a, 'l', labelMost);
      final link = linkOf(a['u']);
      final id = a['id'] is String && _actionId.hasMatch(a['id'] as String) ? a['id'] as String : null;
      if (label.isNotEmpty && (link != null || id != null)) actions.add((label: label, link: link, id: id));
    }
    final k = j['k'], c = j['c'];
    final card = MessageCard(
      k is String && _kind.hasMatch(k) ? k : 'card',
      title: _text(j, 'ti', titleMost),
      description: _text(j, 'ds', descriptionMost),
      link: linkOf(j['u']),
      color: c is String && _color.hasMatch(c) ? c.toLowerCase() : null,
      fields: fields,
      actions: actions,
      footer: _text(j, 'ft', footerMost),
      data: _dataOf(j['d']),
    );
    return card.title.isNotEmpty || card.description.isNotEmpty || card.fields.isNotEmpty || card.link != null ? card : null;
  }

  /// The cards in a message's `em`: the first [most] that read as cards.
  static List<MessageCard> listFromJson(Object? em) => [
        for (final j in em is List ? em : const []) fromJson(j),
      ].whereType<MessageCard>().take(most).toList();

  /// The card as said in a message, as the SDK writes it.
  Map<String, Object?> toJson() => {
        'k': kind,
        if (title.isNotEmpty) 'ti': title,
        if (description.isNotEmpty) 'ds': description,
        'u': ?link,
        'c': ?color,
        if (fields.isNotEmpty) 'fl': [for (final f in fields) {'n': f.name, 'v': f.value}],
        if (actions.isNotEmpty) 'ac': [for (final a in actions) {'l': a.label, 'u': ?a.link, 'id': ?a.id}],
        if (footer.isNotEmpty) 'ft': footer,
        'd': ?data,
      };

  /// What it is called in a line: its title, or its kind.
  String get head => title.isEmpty ? kind : title;

  /// Its line for a reader that doesn't know cards: its title (or kind), and its link.
  String get line => link == null ? head : '$head · $link';

  /// A message's `x` where it has cards: a line for each, then its words.
  static String fallback(String text, List<MessageCard> cards) => [for (final c in cards) c.line, if (text.isNotEmpty) text].join('\n');

  /// Its host, as drawn over its title: `trade.example`; null where it has no link.
  String? get host {
    final l = link;
    if (l == null) return null;
    final h = Uri.tryParse(l)?.host ?? '';
    return h.isEmpty ? null : (h.startsWith('www.') ? h.substring(4) : h);
  }

  /// The buttons a press can do something with here: those with a link.
  List<({String label, String link})> get openable => [
        for (final a in actions)
          if (a.link != null) (label: a.label, link: a.link!),
      ];

  /// Its accent as a colour, where it has one.
  int? get argb => color == null ? null : 0xFF000000 | int.parse(color!.substring(1), radix: 16);
}
