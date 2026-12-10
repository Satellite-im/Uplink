import 'dart:math';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../kept_lists.dart';

/// Chats marked as one person's (Matt, 2026-12-09: "I talk to Kevin on Discord, Telegram, Uplink DMs and Instagram ... I
/// want to mark all of those as the same person, so they show as one DM in the chat list"): which chats are linked, and
/// which of them the person last chose to write on. What is drawn from it is lib/inbox/merged_chats.dart.
///
/// A chat is named by its address: `<network>:<chat>` for a chat on another network (Telegram's `telegram:123`), and
/// `text:<address>` for a conversation with one person kept with the phone's messages, an Uplink friend's (by their
/// username) or a number's texts. Both stay the same on every device of the account, where a thread's number would not.
///
/// **Kept and synced.** Every change is one entry, `<when>␞<what>␞<value>`, in the choice [key], whose items are joined
/// by U+001F as Uplink's other lists of the networks' chats are. It starts with `inbox_`, so the account keeps it with
/// those lists (lib/kept_lists.dart), and another device joins it in by adding the entries it lacks. A list joined that
/// way can only grow, so an unlink is an entry too: what a chat or a person stands at is its newest entry's value, on
/// whichever device that was written. An entry another one outdates is dropped here as the list is next written.
///
/// What is kept:
/// - `m:<chat address>` → the person's id, or '' once unlinked.
/// - `v:<person>` → the chat address the person last chose to write on (the dropdown by the composer), '' for none.
class ChatLinks extends ChangeNotifier {
  ChatLinks._();
  static ChatLinks instance = ChatLinks._();

  /// A fresh one for a test.
  @visibleForTesting
  static void reset([AppState? app]) => instance = ChatLinks._()..app = app;

  /// Where it is kept: the app's choices. The app's own (KeptLists') where none was given.
  AppState? app;
  AppState? get _app => app ?? KeptLists.instance.app;

  static const key = 'inbox_links';
  static const _items = '\u001f', _parts = '\u001e';

  /// The address of a chat on another network, and of a conversation with one person kept with the phone's messages.
  static String chat(String network, String id) => '$network:$id';
  static String text(String address) => 'text:$address';

  // What the entries come to, worked out again only when the kept string changes (a pull from another device writes it).
  String? _raw;
  Map<String, ({int at, String value})> _state = const {};

  Map<String, ({int at, String value})> get _now {
    final raw = _app?.choice(key, '') ?? '';
    if (raw == _raw) return _state;
    final s = <String, ({int at, String value})>{};
    for (final item in raw.split(_items)) {
      final p = item.split(_parts);
      if (p.length != 3) continue;
      final at = int.tryParse(p[0]);
      if (at == null) continue;
      final had = s[p[1]];
      // The newest wins; two written in the same microsecond, the larger value, so every device settles the same way.
      if (had == null || at > had.at || (at == had.at && p[2].compareTo(had.value) > 0)) s[p[1]] = (at: at, value: p[2]);
    }
    _raw = raw;
    return _state = s;
  }

  /// The person [address] is linked to; null where it is linked to no one.
  String? personOf(String address) {
    final v = _now['m:$address']?.value;
    return v == null || v.isEmpty ? null : v;
  }

  /// The chats linked as [person], in the order they were linked.
  List<String> membersOf(String person) {
    final s = _now;
    final list = [for (final e in s.entries) if (e.key.startsWith('m:') && e.value.value == person) (e.key.substring(2), e.value.at)];
    list.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final m in list) m.$1];
  }

  /// Every person with any chat linked, by their chats.
  Map<String, List<String>> get people {
    final out = <String, List<String>>{};
    final s = _now;
    final order = [for (final e in s.entries) if (e.key.startsWith('m:') && e.value.value.isNotEmpty) (e.key.substring(2), e.value)]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
    for (final (address, v) in order) {
      (out[v.value] ??= []).add(address);
    }
    return out;
  }

  /// The chat [person] last chose to write on, and when; null where they never chose.
  ({String address, DateTime at})? chosen(String person) {
    final v = _now['v:$person'];
    if (v == null || v.value.isEmpty) return null;
    return (address: v.value, at: DateTime.fromMicrosecondsSinceEpoch(v.at));
  }

  /// Links [other] to [address]: both become one person's, with everyone either was linked to already.
  /// Answers the person's id.
  String link(String address, String other) {
    final a = personOf(address), b = personOf(other);
    final person = a ?? b ?? _newId();
    final moving = <String>{address, other, if (a != null && a != person) ...membersOf(a), if (b != null && b != person) ...membersOf(b)};
    _write({for (final m in moving) 'm:$m': person});
    return person;
  }

  /// Takes [address] out of whoever it was linked to. A person left with one chat has no one else to be: that one is
  /// let go too, and the chat stands on its own again.
  void unlink(String address) {
    final person = personOf(address);
    if (person == null) return;
    final rest = membersOf(person).where((m) => m != address).toList();
    _write({'m:$address': '', if (rest.length < 2) ...{for (final m in rest) 'm:$m': '', 'v:$person': ''}});
  }

  /// Every chat of [person] apart again.
  void separate(String person) => _write({for (final m in membersOf(person)) 'm:$m': '', 'v:$person': ''});

  /// [person] chose to write on [address] from now on. Written again with its new time even where it was the last
  /// choice too: a newer message in another chat outdoes a choice made before it, and choosing the same again must win
  /// it back (a ticket: "Can't switch to 'message on uplink' ... I have to click something else then click uplink again").
  void choose(String person, String address) => _write({'v:$person': address});

  /// The last time stamp written here: each entry is later than the one before, however the clock reads.
  int _last = 0;

  void _write(Map<String, String> changes) {
    final app = _app;
    if (app == null || changes.isEmpty) return;
    var at = DateTime.now().microsecondsSinceEpoch;
    for (final v in _now.values) {
      if (v.at >= at) at = v.at + 1;
    }
    if (at <= _last) at = _last + 1;
    _last = at;
    final s = {..._now, for (final e in changes.entries) e.key: (at: at, value: e.value)};
    // Only each one's newest entry is written: what an older device brings back is outdone again by these.
    app.set(key, [for (final e in s.entries) '${e.value.at}$_parts${e.key}$_parts${e.value.value}'].join(_items));
    KeptLists.instance.changed();
    notifyListeners();
  }

  static final _random = Random.secure();
  static String _newId() => List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join();
}
