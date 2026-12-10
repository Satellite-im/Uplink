/// The rail's own order (Matt, 2026-12-10: "Sort circles, slack servers and discord folders. I'd like to be able to tap
/// hold and drag (or click and drag) servers and circles to re organize them in the navigation rail, additionally I'd
/// like to be able to create folders to place them in and out of like discord does"): the circles and the networks'
/// workspaces in the order the person put them, some of them in folders, as Discord's servers are.
///
/// Each thing on the rail has a key: `c:` and a circle's seed, `w:` and a workspace's key ("w:slack:T0123"). The order
/// is kept as a list of those keys and of folders, each a folder's id, name, colour, whether it is open, and its keys.
/// It is kept with the app's choices (`rail_order`), so it stays across launches; it is not shared with the person's
/// other devices.
///
/// What is on the rail is the rail's to say ([arrange]'s `present`): a key kept for something not there now (a
/// workspace whose network is signed out for the moment) keeps its place for when it comes back, and anything new is
/// put at the end. A folder with fewer than two things left in it is no folder: where the person takes one out, the
/// last one left takes the folder's place ([place]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_state.dart';

/// A folder on the rail: its own [id], the [name] the person gave it (none: its things' names stand for it), its
/// [hue] (one of the circles' colours, or none), whether it is [open], and the keys in it, in order.
class RailFolder {
  RailFolder({required this.id, this.name = '', this.hue = '', this.open = false, required this.items});
  final String id;
  String name;
  String hue;
  bool open;
  final List<String> items;

  Map<String, Object> toJson() => {'id': id, 'name': name, 'hue': hue, 'open': open, 'items': items};

  static RailFolder? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], items = j['items'];
    if (id is! String || items is! List) return null;
    return RailFolder(
      id: id,
      name: j['name'] is String ? j['name'] as String : '',
      hue: j['hue'] is String ? j['hue'] as String : '',
      open: j['open'] == true,
      items: [
        for (final i in items)
          if (i is String) i,
      ],
    );
  }
}

/// One place on the rail as it is drawn: a thing alone, or a folder with the things of it that are there now.
sealed class RailSlot {
  const RailSlot();
}

class RailItemSlot extends RailSlot {
  const RailItemSlot(this.key);
  final String key;
}

class RailFolderSlot extends RailSlot {
  const RailFolderSlot(this.folder, this.items);
  final RailFolder folder;
  final List<String> items;
}

/// The rail's order, read from and kept in [AppState]; tells its listeners when it changes.
class RailOrder extends ChangeNotifier {
  RailOrder(this._app) : _entries = decode(_app.choice(pref, ''));

  /// The choice it is kept under.
  static const pref = 'rail_order';

  final AppState _app;

  /// Each a key (a String) or a [RailFolder], in order.
  final List<Object> _entries;

  static final _of = Expando<RailOrder>();

  /// The order kept with [app]'s choices.
  static RailOrder of(AppState app) => _of[app] ??= RailOrder(app);

  /// The key of a circle and of a workspace, as the rail knows them.
  static String circleKey(String seed) => 'c:$seed';
  static String workspaceKey(String key) => 'w:$key';

  /// The order as kept, read back; nothing where it cannot be read.
  static List<Object> decode(String kept) {
    if (kept.isEmpty) return [];
    try {
      final list = jsonDecode(kept);
      if (list is! List) return [];
      return [
        for (final e in list)
          if (e is String) e else ?RailFolder.fromJson(e),
      ];
    } catch (_) {
      return [];
    }
  }

  String encode() => jsonEncode([for (final e in _entries) e is RailFolder ? e.toJson() : e]);

  /// The folders as they are kept (for tests, and the folder's menu).
  List<RailFolder> get folders => [
    for (final e in _entries)
      if (e is RailFolder) e,
  ];

  RailFolder? folder(String id) => folders.where((f) => f.id == id).firstOrNull;

  /// The folder [key] is in, or null where it is on the rail itself.
  RailFolder? folderOf(String key) => folders.where((f) => f.items.contains(key)).firstOrNull;

  /// The rail as it is drawn, of the things in [present] (in the order the app has them, for those never put
  /// anywhere): each in the place it was put, the new ones at the end. A folder with fewer than two of its things there
  /// now is drawn as those things alone.
  List<RailSlot> arrange(List<String> present) {
    final here = present.toSet(), seen = <String>{};
    final slots = <RailSlot>[];
    for (final e in _entries) {
      if (e is String) {
        if (here.contains(e) && seen.add(e)) slots.add(RailItemSlot(e));
      } else if (e is RailFolder) {
        final items = [
          for (final i in e.items)
            if (here.contains(i) && seen.add(i)) i,
        ];
        if (items.length >= 2) {
          slots.add(RailFolderSlot(e, items));
        } else {
          slots.addAll(items.map(RailItemSlot.new));
        }
      }
    }
    for (final k in present) {
      if (seen.add(k)) slots.add(RailItemSlot(k));
    }
    return slots;
  }

  /// Puts what is on the rail and was never put anywhere at the end of the kept order, as it is drawn, so a move
  /// among them keeps the rest where they were seen.
  void _adopt(List<String> present) {
    final kept = {
      for (final e in _entries) ...e is RailFolder ? e.items : [e as String],
    };
    for (final k in present) {
      if (!kept.contains(k)) _entries.add(k);
    }
  }

  /// Takes [id] (a key, or a folder's id) out from wherever it is, and gives back what it was: the key, or the folder.
  Object? _take(String id) {
    for (final (i, e) in _entries.indexed) {
      if (e == id || (e is RailFolder && e.id == id)) return _entries.removeAt(i);
      if (e is RailFolder && e.items.remove(id)) return id;
    }
    return null;
  }

  int _at(String id) => _entries.indexWhere((e) => e == id || (e is RailFolder && e.id == id));

  /// Folders with fewer than two things in them are no folders: the one left, if any, takes the folder's place.
  void _tidy() {
    for (var i = _entries.length - 1; i >= 0; i--) {
      final e = _entries[i];
      if (e is RailFolder && e.items.length < 2) _entries.replaceRange(i, i + 1, e.items);
    }
  }

  void _save() {
    _app.keep(pref, encode());
    notifyListeners();
  }

  /// Puts [id] (a key, or a folder's id) [before] or [after] another on the rail, or at the rail's end; into
  /// [folder] (a folder's id), there, where it is a key. [present] is what is on the rail now.
  void place(List<String> present, String id, {String? folder, String? before, String? after}) {
    if (id == folder || id == before || id == after) return;
    _adopt(present);
    final into = folder == null ? null : this.folder(folder);
    final what = _take(id);
    if (what == null) return;
    if (into != null && what is String) {
      final i = before != null ? into.items.indexOf(before) : (after != null ? into.items.indexOf(after) + (into.items.contains(after) ? 1 : 0) : -1);
      into.items.insert(i < 0 || i > into.items.length ? into.items.length : i, what);
    } else {
      final b = before == null ? -1 : _at(before), a = after == null ? -1 : _at(after);
      final i = b >= 0 ? b : (a >= 0 ? a + 1 : _entries.length);
      _entries.insert(i, what);
    }
    _tidy();
    _save();
  }

  /// [key] dropped onto [onto]: a new folder holding both, in [onto]'s place; or, where [onto] is in a folder already,
  /// [key] into that folder after it. Gives back the folder's id.
  String? combine(List<String> present, String key, String onto) {
    if (key == onto) return null;
    _adopt(present);
    final there = folderOf(onto);
    if (there != null) {
      place(present, key, folder: there.id, after: onto);
      return there.id;
    }
    if (_take(key) == null) return null;
    final i = _at(onto);
    if (i < 0) {
      _entries.add(key);
      _save();
      return null;
    }
    final f = RailFolder(id: 'f${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', items: [onto, key]);
    _entries[i] = f;
    _tidy();
    _save();
    return f.id;
  }

  /// Moves [id] one place up ([by] -1) or down (1) among what is drawn beside it: in its folder, or on the rail.
  void move(List<String> present, String id, int by) {
    _adopt(present);
    final here = present.toSet();
    bool shown(Object e) => e is RailFolder || here.contains(e);
    final inside = folderOf(id);
    final List<Object> line = inside != null ? inside.items : _entries;
    final from = line.indexWhere((e) => e == id || (e is RailFolder && e.id == id));
    if (from < 0) return;
    var to = from + by;
    while (to >= 0 && to < line.length && !shown(line[to])) {
      to += by;
    }
    if (to < 0 || to >= line.length) return;
    line.insert(to, line.removeAt(from));
    _save();
  }

  /// Takes [key] out of its folder, to just after the folder on the rail.
  void takeOut(List<String> present, String key) {
    final f = folderOf(key);
    if (f != null) place(present, key, after: f.id);
  }

  /// Opens or closes the folder.
  void toggle(String id) {
    final f = folder(id);
    if (f == null) return;
    f.open = !f.open;
    _save();
  }

  void rename(String id, String name) {
    final f = folder(id);
    if (f == null || f.name == name.trim()) return;
    f.name = name.trim();
    _save();
  }

  void recolor(String id, String hue) {
    final f = folder(id);
    if (f == null || f.hue == hue) return;
    f.hue = hue;
    _save();
  }

  /// The folder taken away, its things left on the rail in its place, in its order.
  void dissolve(String id) {
    final i = _at(id);
    if (i < 0) return;
    _entries.replaceRange(i, i + 1, (_entries[i] as RailFolder).items);
    _save();
  }

  @visibleForTesting
  List<Object> get debugEntries => _entries;
}
