import 'dart:convert';
import 'dart:io';

/// Uplink Relay's choices, as RelayHost reads and writes them (synchronously), kept in `choices.json` in its own folder;
/// and its secrets in `secrets.json` beside them.
///
/// The secrets file holds only the relay's pass phrase, in a folder closed to other accounts, where the relay's own
/// key already is in plain text (relay-key.json). It moves to the Keychain and its kin with the release build, where a
/// build signed for this Mac alone no longer loses its Keychain items at each rebuild (as Uplink's DeskStore does).
class RelayPrefs {
  RelayPrefs._(this._dir, this._choices, this._secrets);

  final Directory _dir;
  final Map<String, String> _choices;
  final Map<String, String> _secrets;

  static Future<RelayPrefs> open(Directory dir) async => RelayPrefs._(dir, await _load(_at(dir, 'choices.json')), await _load(_at(dir, 'secrets.json')));

  static File _at(Directory dir, String name) => File('${dir.path}${Platform.pathSeparator}$name');

  static Future<Map<String, String>> _load(File f) async {
    try {
      final j = jsonDecode(await f.readAsString());
      return {if (j is Map) for (final e in j.entries) if (e.key is String && e.value is String) e.key as String: e.value as String};
    } catch (_) {
      return {};
    }
  }

  String read(String key) => _choices[key] ?? '';

  /// Whether [key] was ever written.
  bool has(String key) => _choices.containsKey(key);

  void write(String key, String value) {
    if (_choices[key] == value) return;
    _choices[key] = value;
    _save('choices.json', _choices);
  }

  Future<String?> secretRead(String name) async => _secrets[name];

  Future<void> secretKeep(String name, String value) async {
    if (value.isEmpty) {
      _secrets.remove(name);
    } else {
      _secrets[name] = value;
    }
    await _save('secrets.json', _secrets);
  }

  Future<void> _last = Future.value();
  int _writes = 0;

  /// Written whole beside it and moved into place, one write after another.
  Future<void> _save(String name, Map<String, String> value) {
    final text = jsonEncode(value);
    return _last = _last.catchError((Object _) {}).then((_) async {
      await _dir.create(recursive: true);
      final f = _at(_dir, name);
      final tmp = File('${f.path}.${_writes++}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    });
  }

  /// Every write so far done: before the program ends.
  Future<void> flush() => _last.catchError((Object _) {});
}
