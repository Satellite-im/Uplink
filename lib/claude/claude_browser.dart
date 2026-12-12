/// A browser for the Claude chat's tasks (Matt, 2026-12-10: "… in addition to being able to run headless browsers for
/// taking screenshots (dont roll out a custom feature for the last just use claudes existing functionality through
/// anthropics API)"): Anthropic's browser use tool (`browser_toolset_20260801`), whose member tools (navigate,
/// screenshot, zoom, clicks, typing, read_page, find, tabs …) Claude calls by the API's own contract, and this runs, in
/// a Chrome (or Chromium, Edge, Brave) started headless on this computer and driven over its DevTools protocol.
///
/// - **One browser a task**, started at its first call with a fresh profile of its own (no cookies, no sign-ins of the
///   person's), and ended with the task's turn; its viewport always 1280×800, so every screenshot is that size and
///   Claude's coordinates are its pixels.
/// - **Element references** (`ref_N`) are given by read_page and find, kept in a world of the page's own that its
///   scripts can't see, the same for one element until the tab navigates.
/// - **Tabs** are `tab-1`, `tab-2` …, never used twice; one a page opens (a link to a new window) is reported to
///   Claude on the call that opened it, as the contract's `tab_opened`.
/// - **Only http and https** are opened; downloads are refused; a page's alert, confirm or prompt is accepted and said.
/// - Screenshots are kept in the task's own folder too, so Claude can send one to the thread (send_files).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../platform_info.dart';

/// What one member call came to: the result's content blocks (text, image, browser_state), and whether it failed.
typedef BrowserResult = ({List<Map<String, Object?>> content, bool error});

/// What runs the browser toolset's member calls.
abstract class ClaudeBrowsing {
  /// Runs the member [name] with [input].
  Future<BrowserResult> call(String name, Map<String, Object?> input);

  /// Ends the browser, where one was started.
  Future<void> close();
}

/// A failed call, its words for Claude.
class _Fail implements Exception {
  const _Fail(this.message);
  final String message;
  @override
  String toString() => message;
}

/// HttpClient with nothing between it and the browser: the app's tunnel (Tor, the VPN) carries its own connections,
/// never one to this computer's own browser.
class _Direct extends HttpOverrides {}

class _Tab {
  _Tab(this.id, this.target, this.session);
  final String id, target;
  String session;
  String title = '', url = 'about:blank';
  bool loading = false;

  /// The isolated world its scripts run in; null until made, and again after a navigation.
  int? world;
  final Set<String> seen = {};
  final Map<String, List<Completer<void>>> waiting = {};

  void saw(String what) {
    seen.add(what);
    for (final c in waiting.remove(what) ?? const <Completer<void>>[]) {
      if (!c.isCompleted) c.complete();
    }
  }

  /// Whether [what] (`<loader>:DOMContentLoaded`) happens within [wait].
  Future<bool> until(String what, Duration wait) async {
    if (seen.contains(what)) return true;
    final c = Completer<void>();
    (waiting[what] ??= []).add(c);
    try {
      await c.future.timeout(wait);
      return true;
    } on TimeoutException {
      return false;
    }
  }
}

/// Anthropic's browser toolset run in a headless Chrome on this computer.
class ClaudeBrowser implements ClaudeBrowsing {
  ClaudeBrowser(this.saveDir, {this.executable});

  /// Where screenshots are kept: the task's own folder.
  final Directory saveDir;

  /// The browser to start; found where null ([find]).
  final String? executable;

  static const width = 1280, height = 800;

  /// The members this runs; the four optional ones stay off.
  static const members = {
    'navigate', 'screenshot', 'zoom', 'left_click', 'right_click', 'middle_click', 'double_click', 'triple_click', 'hover', //
    'left_click_drag', 'left_mouse_down', 'left_mouse_up', 'mouse_move', 'scroll', 'scroll_to', 'type', 'key', 'hold_key',
    'wait', 'read_page', 'find', 'get_page_text', 'form_input', 'new_tab', 'list_tabs', 'switch_tab', 'close_tab',
  };
  static const tabMembers = {'new_tab', 'list_tabs', 'switch_tab', 'close_tab'};

  /// A Chrome, Chromium, Edge or Brave on this computer: CHROME_PATH where it is set, else the usual places; null where
  /// there is none.
  static String? find([Map<String, String>? environment]) {
    final env = environment ?? PlatformInfo.environment;
    final given = env['CHROME_PATH'];
    if (given != null && given.isNotEmpty && File(given).existsSync()) return given;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
    final places = <String>[];
    if (PlatformInfo.isMacOS) {
      for (final apps in ['/Applications', '$home/Applications']) {
        places.addAll([
          '$apps/Google Chrome.app/Contents/MacOS/Google Chrome',
          '$apps/Chromium.app/Contents/MacOS/Chromium',
          '$apps/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
          '$apps/Brave Browser.app/Contents/MacOS/Brave Browser',
          '$apps/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary',
        ]);
      }
      // Playwright's, where it was installed for tests.
      try {
        final pw = Directory('$home/Library/Caches/ms-playwright');
        if (pw.existsSync()) {
          final dirs = pw.listSync().whereType<Directory>().where((d) => d.path.split('/').last.startsWith('chromium-')).toList()..sort((a, b) => b.path.compareTo(a.path));
          for (final d in dirs) {
            for (final sub in ['chrome-mac-arm64', 'chrome-mac', 'chrome-mac-x64']) {
              places.add('${d.path}/$sub/Chromium.app/Contents/MacOS/Chromium');
              places.add('${d.path}/$sub/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing');
            }
          }
        }
      } catch (_) {}
    } else if (PlatformInfo.isWindows) {
      for (final base in [env['PROGRAMFILES'], env['PROGRAMFILES(X86)'], env['LOCALAPPDATA']]) {
        if (base == null) continue;
        places.addAll([
          '$base\\Google\\Chrome\\Application\\chrome.exe',
          '$base\\Microsoft\\Edge\\Application\\msedge.exe',
          '$base\\BraveSoftware\\Brave-Browser\\Application\\brave.exe',
          '$base\\Chromium\\Application\\chrome.exe',
        ]);
      }
    } else {
      for (final dir in (env['PATH'] ?? '/usr/bin:/usr/local/bin').split(':')) {
        for (final name in ['google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser', 'microsoft-edge', 'brave-browser']) {
          places.add('$dir/$name');
        }
      }
      places.add('/snap/bin/chromium');
    }
    for (final p in places) {
      if (File(p).existsSync()) return p;
    }
    return null;
  }

  Process? _process;
  Directory? _profile;
  WebSocket? _ws;
  int _id = 0;
  final _pending = <int, Completer<Map<String, Object?>>>{};
  final _tabs = <_Tab>[];
  _Tab? _active;
  int _tabCount = 0;
  int _shots = 0;
  Future<void>? _starting;
  bool _closed = false;

  /// Tabs a page opened since the last result that said so.
  final _opened = <String>[];

  /// What happened that Claude should hear on the next result: a dialog accepted.
  final _notes = <String>[];

  @override
  Future<BrowserResult> call(String name, Map<String, Object?> input) async {
    if (!members.contains(name)) return _error('Error: $name is not enabled in this environment.');
    if (_closed) return _error('Error: The browser was closed.');
    try {
      await (_starting ??= _start());
      if (_closed) return _error('Error: The browser was closed.');
      await _sync();
      final tab = await _tabOf(input);
      return await _run(name, input, tab);
    } on _Fail catch (e) {
      return _error(e.message.startsWith('Error') ? e.message : 'Error: ${e.message}');
    } catch (e) {
      return _error('Error: $e');
    }
  }

  @override
  Future<void> close() {
    _closed = true;
    return _end();
  }

  /// The browser ended and its profile taken away, whatever there is of either.
  Future<void> _end() async {
    final ws = _ws;
    if (ws != null) {
      try {
        await _cdp('Browser.close', const {}, null, const Duration(seconds: 3));
      } catch (_) {}
      try {
        await ws.close();
      } catch (_) {}
    }
    _ws = null;
    _process?.kill(ProcessSignal.sigkill);
    _process = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(const _Fail('The browser was closed.'));
    }
    final p = _profile;
    _profile = null;
    if (p != null) {
      // The browser lets go of its files as it ends.
      for (var i = 0; i < 10; i++) {
        try {
          await p.delete(recursive: true);
          break;
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    }
  }

  BrowserResult _error(String text) => (content: [{'type': 'text', 'text': text}], error: true);

  /// Starts the browser. One that won't start is ended, nothing of it left behind, and the next call starts it again:
  /// kept as it was, one slow start (a computer waking, Chrome updating itself) was every later answer of the task's
  /// too (seen in CI, 2026-12-11: nine calls refused in 10 ms each after one start past [startWait]).
  Future<void> _start() async {
    try {
      await _launch();
    } catch (_) {
      await _end();
      _tabs.clear();
      _active = null;
      _starting = null;
      rethrow;
    }
  }

  /// How long a browser has to say it listens.
  @visibleForTesting
  static Duration startWait = const Duration(seconds: 20);

  Future<void> _launch() async {
    final exe = executable ?? find();
    if (exe == null) {
      throw const _Fail('Error: There is no Chrome, Chromium, Edge or Brave on this computer for the browser. Install Google Chrome (or set CHROME_PATH), then try again.');
    }
    final profile = _profile = await Directory.systemTemp.createTemp('uplink-claude-browser');
    final args = [
      '--headless=new',
      '--remote-debugging-port=0',
      '--user-data-dir=${profile.path}',
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-background-networking',
      '--disable-extensions',
      '--disable-sync',
      '--disable-component-update',
      '--disable-default-apps',
      '--mute-audio',
      '--hide-scrollbars',
      '--window-size=$width,$height',
      '--force-device-scale-factor=1',
      if (PlatformInfo.isLinux && PlatformInfo.environment['USER'] == 'root') '--no-sandbox',
      'about:blank',
    ];
    final p = _process = await Process.start(exe, args);
    // Closed while it started: ended now ([_start]), not left running.
    if (_closed) throw const _Fail('Error: The browser was closed.');
    p.stdout.listen((_) {});
    p.stderr.listen((_) {});
    // Its port, written in the profile once it listens.
    final portFile = File('${profile.path}/DevToolsActivePort');
    final until = DateTime.now().add(startWait);
    List<String>? lines;
    while (!_closed && DateTime.now().isBefore(until)) {
      if (await portFile.exists()) {
        final l = (await portFile.readAsString()).split('\n');
        if (l.length >= 2 && int.tryParse(l[0].trim()) != null && l[1].trim().isNotEmpty) {
          lines = l;
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_closed) throw const _Fail('Error: The browser was closed.');
    if (lines == null) throw _Fail('Error: The browser ($exe) did not start within ${startWait.inSeconds} seconds.');
    final url = 'ws://127.0.0.1:${lines[0].trim()}${lines[1].trim()}';
    final ws = _ws = await WebSocket.connect(url, customClient: HttpOverrides.runWithHttpOverrides(() => HttpClient(), _Direct())).timeout(const Duration(seconds: 10));
    if (_closed) throw const _Fail('Error: The browser was closed.');
    ws.listen(_heard, onDone: () {
      _ws = null;
      for (final c in _pending.values) {
        if (!c.isCompleted) c.completeError(const _Fail('The browser ended.'));
      }
    }, onError: (_) {});
    try {
      await _cdp('Browser.setDownloadBehavior', {'behavior': 'deny'});
    } catch (_) {}
    await _sync(adoptAsOpened: false);
    if (_tabs.isEmpty) await _newTab();
    _opened.clear();
  }

  Future<Map<String, Object?>> _cdp(String method, [Map<String, Object?> params = const {}, String? session, Duration timeout = const Duration(seconds: 30)]) async {
    final ws = _ws;
    if (ws == null) throw const _Fail('The browser is not running.');
    final id = ++_id;
    final c = Completer<Map<String, Object?>>();
    _pending[id] = c;
    ws.add(jsonEncode({'id': id, 'method': method, 'params': params, 'sessionId': ?session}));
    try {
      return await c.future.timeout(timeout);
    } on TimeoutException {
      throw _Fail('The browser did not answer ($method) within ${timeout.inSeconds} seconds.');
    } finally {
      _pending.remove(id);
    }
  }

  void _heard(dynamic data) {
    final Map j;
    try {
      j = jsonDecode(data as String) as Map;
    } catch (_) {
      return;
    }
    final id = j['id'];
    if (id is int) {
      final c = _pending[id];
      if (c == null || c.isCompleted) return;
      if (j['error'] is Map) {
        c.completeError(_Fail('${(j['error'] as Map)['message']}'));
      } else {
        c.complete(((j['result'] as Map?) ?? const {}).cast<String, Object?>());
      }
      return;
    }
    final params = (j['params'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
    final session = j['sessionId'];
    final tab = session is String ? _tabs.where((t) => t.session == session).firstOrNull : null;
    switch (j['method']) {
      case 'Page.lifecycleEvent' when tab != null && params['frameId'] == tab.target:
        tab.saw('${params['loaderId']}:${params['name']}');
      case 'Page.frameStartedLoading' when tab != null && params['frameId'] == tab.target:
        tab.loading = true;
      case 'Page.frameStoppedLoading' when tab != null && params['frameId'] == tab.target:
        tab.loading = false;
      case 'Page.frameNavigated' when tab != null:
        final f = params['frame'];
        if (f is Map && f['parentId'] == null) {
          tab.world = null;
          if (f['url'] is String) tab.url = f['url'] as String;
        }
      case 'Page.javascriptDialogOpening' when tab != null:
        final type = '${params['type'] ?? 'alert'}';
        _notes.add('The page in ${tab.id} showed ${type == 'alert' ? 'an alert' : 'a $type'} ("${_clip('${params['message'] ?? ''}', 200)}"), which was accepted.');
        unawaited(_cdp('Page.handleJavaScriptDialog', {'accept': true, 'promptText': '${params['defaultPrompt'] ?? ''}'}, tab.session).then((_) {}, onError: (_) {}));
      case 'Target.detachedFromTarget':
        _tabs.removeWhere((t) => t.session == params['sessionId']);
        if (_active != null && !_tabs.contains(_active)) _active = _tabs.lastOrNull;
    }
  }

  static String _clip(String s, int most) {
    final t = s.replaceAll(RegExp(r'[\u0000-\u001f\u007f\u2028\u2029]+'), ' ').trim();
    return t.length > most ? '${t.substring(0, most - 1)}…' : t;
  }

  /// The tabs as the browser has them: one a page opened adopted (and said, where [adoptAsOpened]), one closed let go.
  Future<void> _sync({bool adoptAsOpened = true}) async {
    if (_ws == null) return;
    final r = await _cdp('Target.getTargets');
    final pages = [
      for (final t in (r['targetInfos'] as List? ?? const []))
        if (t is Map && t['type'] == 'page' && !'${t['url']}'.startsWith('devtools://') && !'${t['url']}'.startsWith('chrome-extension://')) t,
    ];
    final ids = {for (final t in pages) t['targetId']};
    _tabs.removeWhere((t) => !ids.contains(t.target));
    for (final t in pages) {
      final had = _tabs.where((x) => x.target == t['targetId']).firstOrNull;
      if (had != null) {
        had.title = '${t['title'] ?? ''}';
        had.url = '${t['url'] ?? ''}';
        continue;
      }
      final tab = await _adopt('${t['targetId']}');
      tab.title = '${t['title'] ?? ''}';
      tab.url = '${t['url'] ?? ''}';
      if (adoptAsOpened) {
        _opened.add(tab.id);
        // As a browser does: what a page opens comes to the front.
        _active = tab;
      }
    }
    if (_active == null || !_tabs.contains(_active)) _active = _tabs.lastOrNull;
  }

  Future<_Tab> _adopt(String target) async {
    final a = await _cdp('Target.attachToTarget', {'targetId': target, 'flatten': true});
    final session = '${a['sessionId']}';
    final tab = _Tab('tab-${++_tabCount}', target, session);
    _tabs.add(tab);
    for (final (m, p) in [
      ('Page.enable', const <String, Object?>{}),
      ('Page.setLifecycleEventsEnabled', {'enabled': true}),
      ('Emulation.setDeviceMetricsOverride', {'width': width, 'height': height, 'deviceScaleFactor': 1, 'mobile': false}),
      ('Emulation.setFocusEmulationEnabled', {'enabled': true}),
    ]) {
      try {
        await _cdp(m, p, session);
      } catch (_) {}
    }
    return tab;
  }

  Future<_Tab> _newTab() async {
    final r = await _cdp('Target.createTarget', {'url': 'about:blank'});
    final tab = await _adopt('${r['targetId']}');
    _active = tab;
    return tab;
  }

  Future<_Tab> _tabOf(Map<String, Object?> input) async {
    final id = input['tab_id'];
    if (id == null) {
      final a = _active;
      if (a != null) return a;
      return _newTab();
    }
    final tab = _tabs.where((t) => t.id == id).firstOrNull;
    if (tab == null) throw _Fail('Error: There is no tab $id. ${_tabs.isEmpty ? 'No tabs are open.' : 'Open tabs: ${_tabs.map((t) => t.id).join(', ')}.'}');
    return tab;
  }

  /// The browser_state block: every tab, the active one marked, and the tabs pages opened since it was last said.
  ///
  /// A new_tab result says only the tab it opened ([opened]); list, switch and close say none ([changes] false), the
  /// next result saying any a page opened meanwhile.
  Map<String, Object?> _state({String? opened, bool changes = true}) {
    final said = opened != null ? [opened] : (changes ? List.of(_opened) : const <String>[]);
    _opened.removeWhere(said.contains);
    final opens = [
      for (final id in said)
        if (_tabs.any((t) => t.id == id)) {'type': 'tab_opened', 'tab_id': id},
    ];
    return {
      'type': 'browser_state',
      'tabs': [
        for (final t in _tabs.take(100)) {'tab_id': t.id, 'title': _clip(t.title, 300), 'url': _clip(t.url, 2000), if (identical(t, _active)) 'active': true},
      ],
      if (opens.isNotEmpty) 'state_changes': opens,
    };
  }

  /// A successful result: [blocks] (text, or an image and text), with what happened meanwhile and the tabs.
  Future<BrowserResult> _ok(List<Map<String, Object?>> blocks) async {
    try {
      await _sync();
    } catch (_) {}
    final notes = List<String>.of(_notes);
    _notes.clear();
    return (
      content: [
        ...blocks,
        if (notes.isNotEmpty) {'type': 'text', 'text': notes.join('\n')},
        _state(),
      ],
      error: false,
    );
  }

  Future<BrowserResult> _text(String text) => _ok([{'type': 'text', 'text': text}]);

  Future<BrowserResult> _run(String name, Map<String, Object?> input, _Tab tab) async {
    switch (name) {
      case 'new_tab':
        final t = await _newTab();
        try {
          await _sync(adoptAsOpened: true);
        } catch (_) {}
        _active = t;
        return (content: [_state(opened: t.id)], error: false);
      case 'list_tabs':
        return (content: [_state(changes: false)], error: false);
      case 'switch_tab':
        if (input['tab_id'] == null) throw const _Fail('Error: switch_tab needs a tab_id.');
        _active = tab;
        try {
          await _cdp('Page.bringToFront', const {}, tab.session);
        } catch (_) {}
        return (content: [_state(changes: false)], error: false);
      case 'close_tab':
        if (input['tab_id'] == null) throw const _Fail('Error: close_tab needs a tab_id.');
        await _cdp('Target.closeTarget', {'targetId': tab.target});
        _tabs.remove(tab);
        if (identical(_active, tab)) _active = _tabs.lastOrNull;
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await _sync();
        return (content: [_state(changes: false)], error: false);
      case 'navigate':
        return _navigate(tab, input);
      case 'screenshot':
        return _screenshot(tab);
      case 'zoom':
        return _zoom(tab, input);
      case 'left_click' || 'right_click' || 'middle_click' || 'double_click' || 'triple_click':
        final p = await _point(tab, input['target']);
        final button = switch (name) { 'right_click' => 'right', 'middle_click' => 'middle', _ => 'left' };
        final count = switch (name) { 'double_click' => 2, 'triple_click' => 3, _ => 1 };
        final mods = _modifiers(input['modifiers']);
        await _move(tab, p.x, p.y, mods);
        for (var c = 1; c <= count; c++) {
          await _button(tab, 'mousePressed', p.x, p.y, button, c, mods);
          await _button(tab, 'mouseReleased', p.x, p.y, button, c, mods);
        }
        await _settle(tab);
        final verb = switch (name) { 'right_click' => 'Right-clicked', 'middle_click' => 'Middle-clicked', 'double_click' => 'Double-clicked', 'triple_click' => 'Triple-clicked', _ => 'Clicked' };
        return _text('$verb ${p.what}.${p.over == null ? '' : ' Something else lies over its middle (${p.over}), so that is what got the click.'}');
      case 'hover':
        final p = await _point(tab, input['target']);
        await _move(tab, p.x, p.y, 0);
        await _settle(tab);
        return _text('Hovered over ${p.what}.${p.over == null ? '' : ' Something else lies over its middle (${p.over}), so the pointer is over that.'}');
      case 'mouse_move':
        final p = await _point(tab, input['target'], refs: false);
        await _move(tab, p.x, p.y, 0);
        return _text('Moved the pointer to ${p.what}.');
      case 'left_mouse_down' || 'left_mouse_up':
        final p = await _point(tab, input['target'], refs: false);
        await _move(tab, p.x, p.y, 0, buttons: name == 'left_mouse_up' ? 1 : 0);
        await _button(tab, name == 'left_mouse_down' ? 'mousePressed' : 'mouseReleased', p.x, p.y, 'left', 1, 0);
        if (name == 'left_mouse_up') await _settle(tab);
        return _text('${name == 'left_mouse_down' ? 'Pressed' : 'Released'} the left button at ${p.what}.');
      case 'left_click_drag':
        final from = await _point(tab, input['from'], refs: false);
        final to = await _point(tab, input['target'], refs: false);
        await _move(tab, from.x, from.y, 0);
        await _button(tab, 'mousePressed', from.x, from.y, 'left', 1, 0);
        for (var i = 1; i <= 10; i++) {
          await _move(tab, from.x + (to.x - from.x) * i / 10, from.y + (to.y - from.y) * i / 10, 0, buttons: 1);
        }
        await _button(tab, 'mouseReleased', to.x, to.y, 'left', 1, 0);
        await _settle(tab);
        return _text('Dragged from ${from.what} to ${to.what}.');
      case 'scroll':
        final p = await _point(tab, input['target'], refs: false);
        final n = (input['scroll_amount'] is num ? (input['scroll_amount'] as num).toInt() : 3).clamp(1, 10);
        final dir = '${input['scroll_direction'] ?? 'down'}';
        final (dx, dy) = switch (dir) { 'up' => (0, -100 * n), 'left' => (-100 * n, 0), 'right' => (100 * n, 0), 'down' => (0, 100 * n), _ => throw _Fail('Error: scroll_direction must be up, down, left or right, not "$dir".') };
        await _move(tab, p.x, p.y, 0);
        await _cdp('Input.dispatchMouseEvent', {'type': 'mouseWheel', 'x': p.x, 'y': p.y, 'deltaX': dx, 'deltaY': dy, 'modifiers': 0}, tab.session);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final at = await _js(tab, '({x: Math.round(scrollX), y: Math.round(scrollY)})');
        return _text('Scrolled $dir by $n at ${p.what}; the page is now scrolled to (${(at as Map?)?['x']}, ${at?['y']}).');
      case 'scroll_to':
        final ref = _refOf(input['target']);
        final r = await _js(tab, 'U.get(${jsonEncode(ref)}) ? (U.get(${jsonEncode(ref)}).scrollIntoView({block: "center", inline: "nearest"}), true) : false');
        if (r != true) throw _Fail(_stale(ref));
        await _settle(tab);
        return _text('Scrolled $ref into view.');
      case 'type':
        final text = '${input['text'] ?? ''}';
        if (text.isEmpty) throw const _Fail('Error: No text was given to type.');
        final parts = text.split('\n');
        for (final (i, part) in parts.indexed) {
          if (part.isNotEmpty) await _cdp('Input.insertText', {'text': part}, tab.session);
          if (i < parts.length - 1) await _press(tab, 'Enter');
        }
        await _settle(tab);
        return _text('Typed ${text.length} characters.');
      case 'key':
        final text = '${input['text'] ?? ''}'.trim();
        if (text.isEmpty) throw const _Fail('Error: No key was given.');
        final repeat = (input['repeat'] is num ? (input['repeat'] as num).toInt() : 1).clamp(1, 100);
        for (var i = 0; i < repeat; i++) {
          for (final chord in text.split(RegExp(r'\s+'))) {
            await _press(tab, chord);
          }
        }
        await _settle(tab);
        return _text('Pressed $text${repeat > 1 ? ' $repeat times' : ''}.');
      case 'hold_key':
        final text = '${input['text'] ?? ''}'.trim();
        final secs = (input['duration'] is num ? (input['duration'] as num).toDouble() : 1.0).clamp(0.0, 30.0);
        await _press(tab, text, holdFor: Duration(milliseconds: (secs * 1000).round()));
        await _settle(tab);
        return _text('Held $text for ${secs.toStringAsFixed(secs % 1 == 0 ? 0 : 1)} seconds.');
      case 'wait':
        final secs = (input['duration'] is num ? (input['duration'] as num).toDouble() : 1.0).clamp(0.0, 30.0);
        await Future<void>.delayed(Duration(milliseconds: (secs * 1000).round()));
        return _text('Waited ${secs.toStringAsFixed(secs % 1 == 0 ? 0 : 1)} seconds.');
      case 'read_page' || 'find':
        final find = name == 'find';
        final query = '${input['query'] ?? ''}'.trim();
        if (find && query.isEmpty) throw const _Fail('Error: find needs a query.');
        final filter = find ? 'all' : input['filter'];
        final depth = find ? 1000 : (input['depth'] is num ? (input['depth'] as num).toInt() : 15).clamp(1, 1000);
        final ref = find ? null : input['ref'];
        final r = await _js(tab, '($_readJs)(${jsonEncode({'filter': filter, 'depth': depth, 'ref': ref, 'query': find ? query : null, 'most': 50000})})');
        if (r is! Map) throw const _Fail('Error: The page could not be read.');
        if (r['stale'] == true) throw _Fail(_stale('$ref'));
        return _text('${r['text']}');
      case 'get_page_text':
        final r = await _js(tab, r'''(() => { const m = document.querySelector('main, [role=main], article'); const el = m && (m.innerText || '').trim().length > 200 ? m : document.body; return el ? el.innerText : ''; })()''');
        var text = '$r'.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
        if (text.length > 50000) text = '${text.substring(0, 50000)}\n\n(The text was cut at 50,000 characters.)';
        return _text(text.isEmpty ? '(The page has no text.)' : text);
      case 'form_input':
        final ref = _refOf(input['target']);
        final value = input['value'];
        if (value is! String && value is! num && value is! bool) throw const _Fail('Error: value must be a string, a number or a boolean.');
        final r = await _js(tab, '($_formJs)(${jsonEncode(ref)}, ${jsonEncode(value)})');
        if (r is! Map) throw const _Fail('Error: The element could not be set.');
        if (r['error'] == 'stale') throw _Fail(_stale(ref));
        if (r['error'] != null) throw _Fail('Error: ${r['error']}');
        await _settle(tab);
        return _text('${r['ok']}');
    }
    throw _Fail('Error: $name is not enabled in this environment.');
  }

  static String _stale(String ref) => 'Error: $ref is stale or not found on the current page. Re-read the page to get fresh references.';

  String _refOf(Object? target) {
    if (target is Map && target['type'] == 'ref' && target['ref'] is String) return target['ref'] as String;
    throw const _Fail('Error: This needs a target of {"type": "ref", "ref": "ref_N"} from read_page or find.');
  }

  /// Where [target] is, in viewport pixels: a coordinate as given, or the middle of a referenced element, scrolled
  /// into view first.
  ///
  /// For a referenced element, [over] is what lies over its middle where something else does (a banner, a dialog),
  /// which a click there reaches instead.
  Future<({double x, double y, String what, String? over})> _point(_Tab tab, Object? target, {bool refs = true}) async {
    if (target is Map && target['type'] == 'coordinate') {
      final x = target['x'], y = target['y'];
      if (x is! num || y is! num) throw const _Fail('Error: A coordinate target needs numbers x and y.');
      if (x < 0 || y < 0 || x >= width || y >= height) throw _Fail('Error: ($x, $y) is outside the viewport, which is $width×$height pixels.');
      return (x: x.toDouble(), y: y.toDouble(), what: '($x, $y)', over: null);
    }
    if (refs && target is Map && target['type'] == 'ref') {
      final ref = _refOf(target);
      final r = await _js(tab, '''(() => { const el = U.get(${jsonEncode(ref)}); if (!el) return null;
        el.scrollIntoView({block: "center", inline: "center", behavior: "instant"});
        const rs = Array.from(el.getClientRects()).filter(r => r.width > 0 && r.height > 0); const r = rs[0] || el.getBoundingClientRect();
        const x = r.left + r.width / 2, y = r.top + r.height / 2, hit = document.elementFromPoint(x, y);
        let over = null;
        if (hit && hit !== el && !el.contains(hit) && !hit.contains(el) && hit.control !== el) {
          const t = String(hit.getAttribute('aria-label') || hit.innerText || hit.value || '').replace(/\\s+/g, ' ').trim().slice(0, 60);
          over = hit.tagName.toLowerCase() + (t ? ' "' + t + '"' : '');
        }
        return {x, y, w: r.width, h: r.height, over}; })()''');
      if (r is! Map) throw _Fail(_stale(ref));
      if (r['w'] == 0 && r['h'] == 0) throw _Fail('Error: $ref has no size on the page (it is hidden). Read the page again, or use a coordinate.');
      final x = (r['x'] as num).toDouble().clamp(0.0, width - 1.0), y = (r['y'] as num).toDouble().clamp(0.0, height - 1.0);
      return (x: x, y: y, what: 'element $ref', over: r['over'] is String ? r['over'] as String : null);
    }
    throw _Fail(refs
        ? 'Error: target must be {"type": "coordinate", "x": …, "y": …} or {"type": "ref", "ref": "ref_N"}.'
        : 'Error: target must be {"type": "coordinate", "x": …, "y": …} here.');
  }

  static int _modifiers(Object? m) {
    final names = m is List ? m.map((x) => '$x') : '${m ?? ''}'.split(RegExp(r'[+\s,]+'));
    var bits = 0;
    for (final n in names) {
      bits |= _modifierBit(n.toLowerCase().trim()) ?? 0;
    }
    return bits;
  }

  static int? _modifierBit(String n) => switch (n) {
        'alt' || 'option' || 'opt' => 1,
        'ctrl' || 'control' => 2,
        'meta' || 'cmd' || 'command' || 'super' || 'win' || 'windows' => 4,
        'shift' => 8,
        _ => null,
      };

  Future<void> _move(_Tab tab, double x, double y, int mods, {int buttons = 0}) async {
    await _cdp('Input.dispatchMouseEvent', {'type': 'mouseMoved', 'x': x, 'y': y, 'modifiers': mods, 'buttons': buttons, if (buttons == 1) 'button': 'left'}, tab.session);
  }

  Future<void> _button(_Tab tab, String type, double x, double y, String button, int count, int mods) => _cdp(
      'Input.dispatchMouseEvent',
      {'type': type, 'x': x, 'y': y, 'button': button, 'buttons': type == 'mousePressed' ? switch (button) { 'right' => 2, 'middle' => 4, _ => 1 } : 0, 'clickCount': count, 'modifiers': mods},
      tab.session);

  /// After an action: a moment for the page to answer, and its loading done where it began to (10 seconds at most).
  Future<void> _settle(_Tab tab) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (tab.loading && DateTime.now().isBefore(end) && _ws != null) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<BrowserResult> _navigate(_Tab tab, Map<String, Object?> input) async {
    final raw = '${input['url'] ?? ''}'.trim();
    if (raw.isEmpty) throw const _Fail('Error: navigate needs a url.');
    final word = raw.toLowerCase();
    if (word == 'back' || word == 'forward') {
      final h = await _cdp('Page.getNavigationHistory', const {}, tab.session);
      final entries = h['entries'] as List? ?? const [];
      final i = (h['currentIndex'] as num?)?.toInt() ?? 0;
      final j = word == 'back' ? i - 1 : i + 1;
      if (j < 0 || j >= entries.length) throw _Fail('Error: There is no page to go $word to in ${tab.id}.');
      await _cdp('Page.navigateToHistoryEntry', {'entryId': (entries[j] as Map)['id']}, tab.session);
      await _settle(tab);
      await _sync();
      return _text('Went $word to ${_clip(tab.url, 2000)}.');
    }
    if (word == 'reload') {
      await _cdp('Page.reload', const {}, tab.session);
      await _settle(tab);
      return _text('Reloaded ${_clip(tab.url, 2000)}.');
    }
    final uri = urlOf(raw);
    if (uri == null) throw const _Fail('Error: Navigation refused. Only http and https URLs are allowed.');
    final r = await _cdp('Page.navigate', {'url': '$uri'}, tab.session);
    final err = r['errorText'];
    if (err is String && err.isNotEmpty) {
      if (err.contains('ERR_ABORTED')) throw _Fail('Error: Navigation to $uri was stopped (it may be a download, which this browser does not keep).');
      throw _Fail('Error: Navigation to $uri failed: $err.');
    }
    final loader = r['loaderId'];
    if (loader is String) {
      if (!await tab.until('$loader:DOMContentLoaded', const Duration(seconds: 30))) {
        throw _Fail('Error: Navigation to $uri timed out after 30 seconds. The page may be unavailable.');
      }
      await tab.until('$loader:load', const Duration(seconds: 5));
    }
    await _settle(tab);
    return _text('Navigated to $uri.');
  }

  /// [raw] as a URL to open: https where it says no scheme (http for this computer's own addresses, a dev server's);
  /// null for any scheme but http and https.
  static Uri? urlOf(String raw) {
    var s = raw.trim();
    final scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):').firstMatch(s);
    final hostPort = RegExp(r'^[\w.-]+:\d+(/|$|\?|#)').hasMatch(s);
    if (scheme == null || hostPort) {
      final host = s.split(RegExp(r'[:/?#]')).first.toLowerCase();
      final local = host == 'localhost' || host == '127.0.0.1' || host == '0.0.0.0' || host.endsWith('.localhost') || s.startsWith('[::1]');
      s = '${local ? 'http' : 'https'}://$s';
    }
    final u = Uri.tryParse(s);
    if (u == null || (u.scheme != 'http' && u.scheme != 'https') || u.host.isEmpty) return null;
    return u;
  }

  Future<BrowserResult> _screenshot(_Tab tab) async {
    var r = await _cdp('Page.captureScreenshot', {'format': 'png'}, tab.session);
    var data = '${r['data']}';
    var png = true;
    if (data.length > 1000000) {
      // A page of photographs: as a JPEG, so the conversation stays small.
      r = await _cdp('Page.captureScreenshot', {'format': 'jpeg', 'quality': 80}, tab.session);
      data = '${r['data']}';
      png = false;
    }
    final path = await _keep(base64Decode(data), png ? 'png' : 'jpg');
    return _ok([
      {'type': 'image', 'source': {'type': 'base64', 'media_type': png ? 'image/png' : 'image/jpeg', 'data': data}},
      {'type': 'text', 'text': 'Screenshot of ${tab.id} ($width×$height).${path == null ? '' : ' Saved at $path (send_files can show it to the person).'}'},
    ]);
  }

  Future<BrowserResult> _zoom(_Tab tab, Map<String, Object?> input) async {
    final region = input['region'];
    if (region is! List || region.length != 4 || region.any((v) => v is! num)) throw const _Fail('Error: region must be [x0, y0, x1, y1] in viewport pixels.');
    final v = [for (final n in region) (n as num).toDouble()];
    final x0 = v[0].clamp(0.0, width.toDouble()), y0 = v[1].clamp(0.0, height.toDouble()), x1 = v[2].clamp(0.0, width.toDouble()), y1 = v[3].clamp(0.0, height.toDouble());
    if (x1 - x0 < 1 || y1 - y0 < 1) throw _Fail('Error: The region [${region.join(', ')}] is empty within the $width×$height viewport.');
    final w = x1 - x0, h = y1 - y0;
    final scale = math.min(8.0, math.min(width / w, height / h));
    // The clip is in the page's own coordinates: where the viewport is scrolled to, added.
    final m = await _cdp('Page.getLayoutMetrics', const {}, tab.session);
    final vp = (m['cssVisualViewport'] ?? m['visualViewport']) as Map? ?? const {};
    final px = (vp['pageX'] as num?)?.toDouble() ?? 0, py = (vp['pageY'] as num?)?.toDouble() ?? 0;
    final clip = {'x': x0 + px, 'y': y0 + py, 'width': w, 'height': h, 'scale': scale};
    var r = await _cdp('Page.captureScreenshot', {'format': 'png', 'clip': clip}, tab.session);
    var png = true;
    if ('${r['data']}'.length > 1000000) {
      r = await _cdp('Page.captureScreenshot', {'format': 'jpeg', 'quality': 85, 'clip': clip}, tab.session);
      png = false;
    }
    return _ok([
      {'type': 'image', 'source': {'type': 'base64', 'media_type': png ? 'image/png' : 'image/jpeg', 'data': '${r['data']}'}},
      {'type': 'text', 'text': 'Zoomed into [${x0.round()}, ${y0.round()}, ${x1.round()}, ${y1.round()}] of ${tab.id}, ${scale.toStringAsFixed(1)}× larger.'},
    ]);
  }

  /// [bytes] kept in the task's folder; its path, or null where it can't be written. Only the newest 40 are kept.
  Future<String?> _keep(List<int> bytes, String ext) async {
    try {
      await saveDir.create(recursive: true);
      final f = File('${saveDir.path}${PlatformInfo.pathSeparator}screenshot-${DateTime.now().millisecondsSinceEpoch}-${++_shots}.$ext');
      await f.writeAsBytes(bytes);
      final shots = saveDir.listSync().whereType<File>().where((x) => x.path.split(PlatformInfo.pathSeparator).last.startsWith('screenshot-')).toList()
        ..sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
      for (final old in shots.take(math.max(0, shots.length - 40))) {
        old.deleteSync();
      }
      return f.path;
    } catch (_) {
      return null;
    }
  }

  /// [expression] run in the tab's own isolated world, where the page's scripts neither see nor change what it does,
  /// with `U`, the tab's element references, in scope; its value.
  Future<Object?> _js(_Tab tab, String expression) async {
    for (var attempt = 0;; attempt++) {
      final Map<String, Object?> r;
      try {
        final world = tab.world ??= await _world(tab);
        r = await _cdp('Runtime.evaluate', {
          'expression': '(() => { $_prelude\nreturn ($expression); })()',
          'contextId': world,
          'returnByValue': true,
          'awaitPromise': true,
        }, tab.session);
      } on _Fail catch (e) {
        // Its world went with a navigation: once more, in a new one.
        if (attempt == 0 && e.message.toLowerCase().contains('context')) {
          tab.world = null;
          continue;
        }
        rethrow;
      }
      final ex = r['exceptionDetails'];
      if (ex is Map) {
        final d = (ex['exception'] as Map?)?['description'] ?? ex['text'];
        throw _Fail('Error: The page could not be read: ${_clip('$d', 300)}');
      }
      return (r['result'] as Map?)?['value'];
    }
  }

  Future<int> _world(_Tab tab) async {
    final tree = await _cdp('Page.getFrameTree', const {}, tab.session);
    final frame = ((tree['frameTree'] as Map?)?['frame'] as Map?)?['id'];
    final r = await _cdp('Page.createIsolatedWorld', {'frameId': frame, 'worldName': 'uplink'}, tab.session);
    final id = r['executionContextId'];
    if (id is! num) throw const _Fail('Error: The page could not be read.');
    return id.toInt();
  }

  /// The tab's element references, kept in its isolated world: one element's the same until the tab navigates.
  static const _prelude = r'''const U = window.__u || (window.__u = (() => {
  let n = 0; const ids = new WeakMap(), els = new Map();
  return {
    ref(el) { let r = ids.get(el); if (!r) { r = 'ref_' + (++n); ids.set(el, r); els.set(r, new WeakRef(el)); } return r; },
    get(r) { const w = els.get(r); const el = w && w.deref(); return el && el.isConnected ? el : null; },
  };
})());''';

  /// Presses [chord] ("Enter", "ctrl+a", "shift+Tab", "a"), held for [holdFor] where given.
  Future<void> _press(_Tab tab, String chord, {Duration? holdFor}) async {
    final c = chord.trim();
    if (c.isEmpty) return;
    final parts = c == '+'
        ? ['+']
        : c.endsWith('++')
            ? [...c.substring(0, c.length - 2).split('+'), '+']
            : c.split('+');
    final keyName = parts.last.trim();
    var mods = 0;
    final held = <({String key, String code, int keyCode, String? text, int bit})>[];
    for (final m in parts.take(parts.length - 1)) {
      final bit = _modifierBit(m.trim().toLowerCase());
      final k = _keyOf(m.trim());
      if (bit == null || k == null) throw _Fail('Error: "$m" in "$chord" is not a modifier; use ctrl, shift, alt or meta.');
      mods |= bit;
      held.add((key: k.key, code: k.code, keyCode: k.keyCode, text: null, bit: bit));
    }
    final k = _keyOf(keyName);
    if (k == null) {
      throw _Fail('Error: "$keyName" is not a key this browser knows. Use names such as Enter, Tab, Escape, Backspace, Delete, ArrowDown, PageDown, Home, F5 or a single character.');
    }
    var key = k.key;
    String? text = k.text;
    if (mods & 8 != 0 && text != null && RegExp(r'^[a-z]$').hasMatch(text)) key = text = text.toUpperCase();
    // A shortcut: on a Mac the editing ones are commands to the page (as Chrome's own keyboard does), and elsewhere
    // the Mac's command key is control.
    final commands = <String>[];
    if (mods & (2 | 4) != 0 && k.code.startsWith('Key')) {
      if (PlatformInfo.isMacOS) {
        final command = switch (k.code) {
          'KeyA' => 'selectAll',
          'KeyC' => 'copy',
          'KeyX' => 'cut',
          'KeyV' => 'paste',
          'KeyZ' => mods & 8 != 0 ? 'redo' : 'undo',
          'KeyY' => 'redo',
          _ => null,
        };
        if (command != null) commands.add(command);
      } else if (mods & 4 != 0) {
        mods = (mods & ~4) | 2;
      }
    }
    if (mods & (1 | 2 | 4) != 0) text = null;
    var down = 0;
    for (final h in held) {
      down |= h.bit;
      await _cdp('Input.dispatchKeyEvent', {'type': 'rawKeyDown', 'key': h.key, 'code': h.code, 'windowsVirtualKeyCode': h.keyCode, 'modifiers': down}, tab.session);
    }
    await _cdp('Input.dispatchKeyEvent', {
      'type': text != null ? 'keyDown' : 'rawKeyDown',
      'key': key,
      'code': k.code,
      'windowsVirtualKeyCode': k.keyCode,
      'modifiers': mods,
      'text': ?text,
      'unmodifiedText': ?text,
      if (commands.isNotEmpty) 'commands': commands,
    }, tab.session);
    if (holdFor != null && holdFor > Duration.zero) {
      // As a held key does: it repeats, about thirty times a second after the first half second.
      final end = DateTime.now().add(holdFor);
      await Future<void>.delayed(holdFor < const Duration(milliseconds: 500) ? holdFor : const Duration(milliseconds: 500));
      while (DateTime.now().isBefore(end) && _ws != null) {
        await _cdp('Input.dispatchKeyEvent', {
          'type': text != null ? 'keyDown' : 'rawKeyDown',
          'key': key,
          'code': k.code,
          'windowsVirtualKeyCode': k.keyCode,
          'modifiers': mods,
          'autoRepeat': true,
          'text': ?text,
          'unmodifiedText': ?text,
        }, tab.session);
        await Future<void>.delayed(const Duration(milliseconds: 33));
      }
    }
    await _cdp('Input.dispatchKeyEvent', {'type': 'keyUp', 'key': key, 'code': k.code, 'windowsVirtualKeyCode': k.keyCode, 'modifiers': mods}, tab.session);
    for (final h in held.reversed) {
      down &= ~h.bit;
      await _cdp('Input.dispatchKeyEvent', {'type': 'keyUp', 'key': h.key, 'code': h.code, 'windowsVirtualKeyCode': h.keyCode, 'modifiers': down}, tab.session);
    }
  }

  /// A key by its name ("Enter", "ArrowDown", "F5", "space") or its character; null where there is none.
  static ({String key, String code, int keyCode, String? text})? _keyOf(String name) {
    if (name.isEmpty) return null;
    final n = name.toLowerCase();
    final named = switch (n) {
      'enter' || 'return' => ('Enter', 'Enter', 13, '\r'),
      'tab' => ('Tab', 'Tab', 9, null),
      'escape' || 'esc' => ('Escape', 'Escape', 27, null),
      'backspace' => ('Backspace', 'Backspace', 8, null),
      'delete' || 'del' => ('Delete', 'Delete', 46, null),
      'arrowup' || 'up' => ('ArrowUp', 'ArrowUp', 38, null),
      'arrowdown' || 'down' => ('ArrowDown', 'ArrowDown', 40, null),
      'arrowleft' || 'left' => ('ArrowLeft', 'ArrowLeft', 37, null),
      'arrowright' || 'right' => ('ArrowRight', 'ArrowRight', 39, null),
      'home' => ('Home', 'Home', 36, null),
      'end' => ('End', 'End', 35, null),
      'pageup' || 'page_up' => ('PageUp', 'PageUp', 33, null),
      'pagedown' || 'page_down' => ('PageDown', 'PageDown', 34, null),
      'insert' => ('Insert', 'Insert', 45, null),
      'space' || 'spacebar' => (' ', 'Space', 32, ' '),
      'capslock' => ('CapsLock', 'CapsLock', 20, null),
      'shift' => ('Shift', 'ShiftLeft', 16, null),
      'ctrl' || 'control' => ('Control', 'ControlLeft', 17, null),
      'alt' || 'option' || 'opt' => ('Alt', 'AltLeft', 18, null),
      'meta' || 'cmd' || 'command' || 'super' || 'win' || 'windows' => ('Meta', 'MetaLeft', 91, null),
      _ => null,
    };
    if (named != null) return (key: named.$1, code: named.$2, keyCode: named.$3, text: named.$4);
    final f = RegExp(r'^f([1-9]|1[0-2])$').firstMatch(n);
    if (f != null) {
      final i = int.parse(f.group(1)!);
      return (key: 'F$i', code: 'F$i', keyCode: 111 + i, text: null);
    }
    if (name.runes.length != 1) return null;
    if (RegExp(r'^[a-zA-Z]$').hasMatch(name)) {
      return (key: name, code: 'Key${name.toUpperCase()}', keyCode: name.toUpperCase().codeUnitAt(0), text: name);
    }
    if (RegExp(r'^[0-9]$').hasMatch(name)) return (key: name, code: 'Digit$name', keyCode: name.codeUnitAt(0), text: name);
    final p = switch (name) {
      '-' => ('Minus', 189),
      '=' => ('Equal', 187),
      '[' => ('BracketLeft', 219),
      ']' => ('BracketRight', 221),
      r'\' => ('Backslash', 220),
      ';' => ('Semicolon', 186),
      "'" => ('Quote', 222),
      ',' => ('Comma', 188),
      '.' => ('Period', 190),
      '/' => ('Slash', 191),
      '`' => ('Backquote', 192),
      ' ' => ('Space', 32),
      _ => ('', 0),
    };
    return (key: name, code: p.$1, keyCode: p.$2, text: name);
  }

  /// The page as read_page and find give it: the elements it shows, each with its role, name and reference, nested as
  /// they are; its loose words as text lines. Hidden elements, and what's hidden from screen readers, are left out.
  static const _readJs = r'''(o) => {
  const W = innerWidth, H = innerHeight, most = o.most || 50000;
  const SKIP = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'HEAD', 'META', 'LINK', 'TITLE', 'BASE', 'DATALIST']);
  const INTERACTIVE = new Set(['link', 'button', 'textbox', 'searchbox', 'checkbox', 'radio', 'combobox', 'listbox', 'option',
    'slider', 'spinbutton', 'switch', 'tab', 'menuitem', 'menuitemcheckbox', 'menuitemradio', 'treeitem', 'clickable']);
  const FROM_CONTENT = new Set(['link', 'button', 'heading', 'tab', 'menuitem', 'menuitemcheckbox', 'menuitemradio', 'option',
    'cell', 'columnheader', 'rowheader', 'treeitem', 'switch', 'checkbox', 'radio', 'tooltip', 'clickable', 'paragraph',
    'label', 'legend', 'caption', 'code', 'blockquote', 'term', 'definition', 'status', 'alert']);
  const clean = (s, n) => { s = String(s || '').replace(/\s+/g, ' ').trim(); return s.length > n ? s.slice(0, n - 1) + '…' : s; };
  const q = (s) => JSON.stringify(s);
  const textOf = (el) => clean(el.innerText !== undefined ? el.innerText : el.textContent, 300);
  const byIds = (ids) => clean(ids.split(/\s+/).map((id) => { const e = document.getElementById(id); return e ? (e.innerText || e.textContent || '') : ''; }).join(' '), 300);
  const landmark = (el) => !el.closest('article, aside, main, nav, section');
  const tagRole = (el) => {
    const t = el.localName;
    switch (t) {
      case 'a': case 'area': return el.hasAttribute('href') ? 'link' : null;
      case 'button': case 'summary': return 'button';
      case 'input': {
        const ty = (el.getAttribute('type') || 'text').toLowerCase();
        if (ty === 'hidden') return null;
        return ({button: 'button', submit: 'button', reset: 'button', image: 'button', file: 'button', color: 'button',
          checkbox: 'checkbox', radio: 'radio', range: 'slider', number: 'spinbutton', search: 'searchbox'})[ty] || (el.list ? 'combobox' : 'textbox');
      }
      case 'textarea': return 'textbox';
      case 'select': return el.multiple || el.size > 1 ? 'listbox' : 'combobox';
      case 'option': return 'option';
      case 'img': return el.getAttribute('alt') === '' ? null : 'img';
      case 'h1': case 'h2': case 'h3': case 'h4': case 'h5': case 'h6': return 'heading';
      case 'nav': return 'navigation';
      case 'main': return 'main';
      case 'header': return landmark(el) ? 'banner' : null;
      case 'footer': return landmark(el) ? 'contentinfo' : null;
      case 'aside': return 'complementary';
      case 'form': return 'form';
      case 'section': return el.hasAttribute('aria-label') || el.hasAttribute('aria-labelledby') ? 'region' : null;
      case 'article': return 'article';
      case 'ul': case 'ol': case 'menu': return 'list';
      case 'li': return 'listitem';
      case 'dl': return 'list';
      case 'dt': return 'term';
      case 'dd': return 'definition';
      case 'table': return 'table';
      case 'caption': return 'caption';
      case 'tr': return 'row';
      case 'th': return el.closest('thead') || el.getAttribute('scope') === 'col' ? 'columnheader' : 'rowheader';
      case 'td': return 'cell';
      case 'dialog': return 'dialog';
      case 'p': return 'paragraph';
      case 'label': return 'label';
      case 'legend': return 'legend';
      case 'details': case 'fieldset': return 'group';
      case 'figure': return 'figure';
      case 'iframe': case 'frame': return 'iframe';
      case 'video': return 'video';
      case 'audio': return 'audio';
      case 'canvas': return 'canvas';
      case 'hr': return 'separator';
      case 'blockquote': return 'blockquote';
      case 'pre': return 'code';
      case 'progress': return 'progressbar';
      case 'meter': return 'meter';
      case 'output': return 'status';
      case 'svg': return el.getAttribute('aria-label') || el.querySelector(':scope > title') ? 'img' : null;
    }
    if (el.isContentEditable && !(el.parentElement && el.parentElement.isContentEditable)) return 'textbox';
    return null;
  };
  const roleOf = (el) => {
    const r = (el.getAttribute('role') || '').trim().split(/\s+/)[0].toLowerCase();
    if (r === 'presentation' || r === 'none') return null;
    if (r && r !== 'generic') return r;
    return tagRole(el);
  };
  const nameOf = (el, role) => {
    const al = el.getAttribute('aria-label');
    if (al && al.trim()) return clean(al, 300);
    const lb = el.getAttribute('aria-labelledby');
    if (lb) { const n = byIds(lb); if (n) return n; }
    const t = el.localName;
    if (t === 'input' || t === 'textarea' || t === 'select') {
      if (el.labels && el.labels.length) { const n = clean(Array.from(el.labels).map((l) => l.innerText).join(' '), 300); if (n) return n; }
      const ty = (el.type || '').toLowerCase();
      if (ty === 'submit' || ty === 'reset' || ty === 'button') return clean(el.value || (ty === 'submit' ? 'Submit' : ty === 'reset' ? 'Reset' : ''), 300);
      if (ty === 'image') return clean(el.alt || el.value || 'Submit', 300);
      const ph = el.getAttribute('placeholder');
      if (ph && ph.trim()) return clean(ph, 300);
    }
    if ((t === 'img' || t === 'area') && el.alt) return clean(el.alt, 300);
    if (t === 'svg') { const ti = el.querySelector(':scope > title'); if (ti) return clean(ti.textContent, 300); }
    if (t === 'figure') { const c = el.querySelector(':scope > figcaption'); if (c) return textOf(c); }
    if (t === 'table') { const c = el.querySelector(':scope > caption'); if (c) return textOf(c); }
    if (t === 'fieldset') { const c = el.querySelector(':scope > legend'); if (c) return textOf(c); }
    if (role && FROM_CONTENT.has(role)) { const n = textOf(el); if (n) return n; }
    const ti = el.getAttribute('title');
    if (ti && ti.trim()) return clean(ti, 300);
    if (t === 'iframe' || t === 'frame') return clean(el.getAttribute('src') || '', 150);
    return '';
  };
  const attrsOf = (el, role) => {
    const a = [];
    const t = el.localName;
    if (role === 'heading') { const m = /^h([1-6])$/.exec(t); a.push('level=' + (m ? m[1] : (el.getAttribute('aria-level') || 2))); }
    if (role === 'link' && el.href) a.push('href=' + q(clean(el.href, 200)));
    if (t === 'input' || t === 'textarea') {
      const ty = (el.type || '').toLowerCase();
      if (ty === 'checkbox' || ty === 'radio') { if (el.checked) a.push('checked'); }
      else if (ty === 'password') { if (el.value) a.push('value="••••"'); }
      else if (!['submit', 'reset', 'button', 'image', 'file', 'color'].includes(ty)) {
        if (el.value) a.push('value=' + q(clean(el.value, 200)));
        // The placeholder, where it isn't the name already.
        const ph = el.getAttribute('placeholder');
        const named = (el.labels && el.labels.length) || el.getAttribute('aria-label') || el.getAttribute('aria-labelledby');
        if (ph && ph.trim() && named) a.push('placeholder=' + q(clean(ph, 100)));
      }
      if (ty && ty !== 'text' && ty !== 'textarea' && role === 'textbox') a.push('type=' + ty);
    }
    if (t === 'select') {
      const s = Array.from(el.selectedOptions || []).map((o) => clean(o.text, 100));
      if (s.length) a.push('value=' + q(s.join(', ')));
    }
    if (t === 'option' && el.selected) a.push('selected');
    if (role === 'textbox' && el.isContentEditable && t !== 'input' && t !== 'textarea') { const v = textOf(el); if (v) a.push('value=' + q(clean(v, 200))); }
    const ac = el.getAttribute('aria-checked');
    if (ac === 'true') a.push('checked'); else if (ac === 'mixed') a.push('mixed');
    const ap = el.getAttribute('aria-pressed');
    if (ap === 'true') a.push('pressed');
    const as = el.getAttribute('aria-selected');
    if (as === 'true') a.push('selected');
    const ae = el.getAttribute('aria-expanded');
    if (ae === 'true') a.push('expanded'); else if (ae === 'false') a.push('collapsed');
    if (t === 'details') a.push(el.open ? 'expanded' : 'collapsed');
    const vn = el.getAttribute('aria-valuenow');
    if (vn !== null) a.push('value=' + q(clean(el.getAttribute('aria-valuetext') || vn, 50)));
    else if (t === 'progress' || t === 'meter' || (t === 'input' && el.type === 'range')) a.push('value=' + q(String(el.value)));
    if (el.disabled || el.getAttribute('aria-disabled') === 'true') a.push('disabled');
    if (el.required || el.getAttribute('aria-required') === 'true') a.push('required');
    if (el.readOnly && (t === 'input' || t === 'textarea')) a.push('readonly');
    if (el.getAttribute('aria-invalid') === 'true') a.push('invalid');
    if (el === (document.activeElement && (document.activeElement.shadowRoot ? document.activeElement.shadowRoot.activeElement || document.activeElement : document.activeElement))) a.push('focused');
    return a;
  };
  const inView = (el) => {
    for (const r of el.getClientRects()) {
      if (r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < W && r.top < H) return true;
    }
    return false;
  };
  const hasBox = (el) => { for (const r of el.getClientRects()) if (r.width > 0 && r.height > 0) return true; return false; };
  const childrenOf = (n) => {
    if (n.shadowRoot) return Array.from(n.shadowRoot.childNodes);
    if (n.localName === 'slot') { const a = n.assignedNodes({flatten: true}); return a.length ? a : Array.from(n.childNodes); }
    if (n.localName === 'iframe' || n.localName === 'frame' || n.localName === 'select' || n.localName === 'svg') return [];
    return Array.from(n.childNodes);
  };
  const all = o.filter === 'all' || (o.ref && !o.filter);
  const onlyInteractive = o.filter === 'interactive';
  const entries = [];
  // Each entry: {el, role, name, attrs, level, text}; text entries are loose words.
  const walk = (n, level, quiet, parentPointer) => {
    if (entries.length > 20000) return;
    if (n.nodeType === 3) {
      if (onlyInteractive || quiet || level >= o.depth) return;
      const s = clean(n.textContent, 300);
      if (!s) return;
      const p = n.parentElement;
      if (p && getComputedStyle(p).visibility !== 'visible') return;
      const range = document.createRange();
      range.selectNodeContents(n);
      const rs = Array.from(range.getClientRects()).filter((r) => r.width > 0 && r.height > 0);
      if (!rs.length) return;
      if (!all && !rs.some((r) => r.right > 0 && r.bottom > 0 && r.left < W && r.top < H)) return;
      entries.push({text: s, level});
      return;
    }
    if (n.nodeType !== 1 && n.nodeType !== 11) return;
    if (n.nodeType === 11) { for (const c of n.childNodes) walk(c, level, quiet, parentPointer); return; }
    const el = n;
    if (SKIP.has(el.tagName)) return;
    if (el.getAttribute('aria-hidden') === 'true' || el.inert) return;
    const cs = getComputedStyle(el);
    if (cs.display === 'none') return;
    if (el.localName === 'input' && (el.type || '').toLowerCase() === 'hidden') return;
    const shown = cs.visibility !== 'hidden' && cs.visibility !== 'collapse' && cs.display !== 'contents' && hasBox(el);
    let role = roleOf(el);
    const pointer = cs.cursor === 'pointer';
    if (!role && pointer && !parentPointer && el.localName !== 'label' && el.localName !== 'html' && el.localName !== 'body') role = 'clickable';
    if (!role && (el.hasAttribute('onclick') || (el.hasAttribute('tabindex') && el.tabIndex >= 0 && el.localName !== 'body'))) role = 'clickable';
    const interactive = !!role && (INTERACTIVE.has(role) || (pointer && !parentPointer));
    const emit = shown && role && (!onlyInteractive || interactive) && (all || inView(el)) && level < o.depth;
    let next = level;
    let nextQuiet = quiet;
    if (emit) {
      const name = nameOf(el, role);
      entries.push({el, role, name, attrs: attrsOf(el, role), level, interactive});
      next = level + 1;
      nextQuiet = !!name && FROM_CONTENT.has(role) && !el.getAttribute('aria-label') && !el.getAttribute('aria-labelledby');
    }
    if (next >= o.depth) return;
    for (const c of childrenOf(el)) walk(c, next, nextQuiet, pointer);
  };
  let root = document.body || document.documentElement;
  if (o.ref) { root = U.get(o.ref); if (!root) return {stale: true}; }
  walk(root, 0, false, false);
  const lineOf = (e, indent) => {
    if (e.text !== undefined) return indent + 'text ' + q(e.text);
    return indent + e.role + (e.name ? ' ' + q(e.name) : '') + ' [' + U.ref(e.el) + ']' + (e.attrs.length ? ' ' + e.attrs.join(' ') : '');
  };
  const se = document.scrollingElement || document.documentElement;
  const head = 'Viewport ' + W + '×' + H + ', scrolled to (' + Math.round(scrollX) + ', ' + Math.round(scrollY) + ') of a page ' + se.scrollWidth + '×' + se.scrollHeight + '.';
  if (o.query) {
    const STOP = new Set(['the', 'a', 'an', 'of', 'to', 'for', 'in', 'on', 'with', 'and', 'or', 'at', 'by', 'that', 'this', 'its', 'it', 'is', 'element', 'one']);
    const ROLE_WORDS = {
      button: ['button', 'clickable'], btn: ['button', 'clickable'], link: ['link'], links: ['link'],
      field: ['textbox', 'searchbox', 'combobox', 'spinbutton'], input: ['textbox', 'searchbox', 'combobox', 'spinbutton', 'checkbox', 'radio'],
      box: ['textbox', 'searchbox', 'combobox', 'checkbox'], textbox: ['textbox', 'searchbox'], search: ['searchbox'],
      checkbox: ['checkbox', 'switch'], check: ['checkbox'], toggle: ['switch', 'checkbox', 'button'], switch: ['switch'],
      dropdown: ['combobox', 'listbox', 'button'], select: ['combobox', 'listbox'], menu: ['menu', 'menuitem', 'combobox', 'button'],
      tab: ['tab'], tabs: ['tab'], heading: ['heading'], title: ['heading'], header: ['heading', 'banner'],
      image: ['img'], picture: ['img'], photo: ['img'], logo: ['img', 'link'], icon: ['img', 'button'],
      radio: ['radio'], option: ['option', 'radio'], slider: ['slider'], navigation: ['navigation'], nav: ['navigation'],
      table: ['table'], row: ['row'], list: ['list'], item: ['listitem', 'menuitem', 'option'], dialog: ['dialog'], form: ['form'],
      textarea: ['textbox'], paragraph: ['paragraph'], text: ['paragraph', 'textbox'],
    };
    const words = o.query.toLowerCase().split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 1 && !STOP.has(w));
    const scored = [];
    for (const e of entries) {
      if (e.text !== undefined) continue;
      const name = (e.name || '').toLowerCase();
      const el = e.el;
      const hay = [el.id, el.getAttribute('name'), typeof el.className === 'string' ? el.className : '', el.getAttribute('placeholder'),
        el.getAttribute('title'), el.getAttribute('href'), el.getAttribute('data-testid'), el.getAttribute('type'), e.attrs.join(' ')].join(' ').toLowerCase();
      let score = 0, hits = 0;
      for (const w of words) {
        let hit = false;
        if (name.includes(w)) { score += name.split(/[^\p{L}\p{N}]+/u).includes(w) ? 4 : 2; hit = true; }
        else if (hay.includes(w)) { score += 1.5; hit = true; }
        const roles = ROLE_WORDS[w];
        if (roles && roles.includes(e.role)) { score += 2; hit = true; }
        if (hit) hits++;
      }
      if (!hits) continue;
      score += hits / Math.max(1, words.length) * 3;
      if (e.interactive) score += 1;
      if (inView(el)) score += 0.5;
      scored.push({e, score});
    }
    scored.sort((a, b) => b.score - a.score);
    const top = scored.slice(0, 20);
    if (!top.length) return {text: 'No element matched ' + q(o.query) + '. Read the page (read_page) to see what it holds, or try other words.'};
    return {text: top.map((s) => lineOf(s.e, '')).join('\n')};
  }
  let out = head + (onlyInteractive ? ' Interactive elements' : ' Elements') + (all ? (o.ref ? ' of ' + o.ref + ', in view or not:' : ' of the whole page, in view or not:') : ' in view:');
  let cut = false;
  for (const e of entries) {
    const line = lineOf(e, '  '.repeat(e.level));
    if (out.length + line.length + 1 > most - 200) { cut = true; break; }
    out += '\n' + line;
  }
  if (!entries.length) out += '\n(Nothing' + (onlyInteractive ? ' interactive' : '') + ' here' + (all ? '' : ' in view; try filter "all", or scroll') + '.)';
  if (cut) out += '\n(Cut at ' + most.toLocaleString('en-US') + ' characters: read a part with ref, a smaller depth, or filter "interactive".)';
  return {text: out};
}''';

  /// Sets a form field (form_input): a select's option by value or words, a checkbox or radio, a text field.
  static const _formJs = r'''(ref, value) => {
  const el = U.get(ref);
  if (!el) return {error: 'stale'};
  const fire = () => { el.dispatchEvent(new Event('input', {bubbles: true})); el.dispatchEvent(new Event('change', {bubbles: true})); };
  const t = el.localName;
  const truth = (v) => typeof v === 'boolean' ? v : !/^(false|0|no|off|unchecked)?$/i.test(String(v).trim());
  if (t === 'select') {
    const want = String(value).trim(), low = want.toLowerCase();
    const opts = Array.from(el.options);
    const o = opts.find((o) => o.value === want) || opts.find((o) => o.text.trim() === want)
      || opts.find((o) => o.text.trim().toLowerCase() === low) || opts.find((o) => low && o.text.toLowerCase().includes(low));
    if (!o) return {error: ref + ' has no option ' + JSON.stringify(want) + '. Its options: ' + opts.slice(0, 30).map((o) => JSON.stringify(o.text.trim())).join(', ') + '.'};
    if (el.multiple) o.selected = true; else el.value = o.value;
    fire();
    return {ok: 'Selected ' + JSON.stringify(o.text.trim()) + ' in ' + ref + '.'};
  }
  if (t === 'input' && (el.type === 'checkbox' || el.type === 'radio')) {
    const want = truth(value);
    if (el.checked !== want) { el.click(); if (el.checked !== want) { el.checked = want; fire(); } }
    return {ok: (want ? 'Checked ' : 'Unchecked ') + ref + '.'};
  }
  if (t === 'input' && el.type === 'file') return {error: ref + ' is a file field, which form_input can\'t fill.'};
  if (t === 'input' || t === 'textarea') {
    if (el.disabled) return {error: ref + ' is disabled.'};
    const set = Object.getOwnPropertyDescriptor(t === 'input' ? HTMLInputElement.prototype : HTMLTextAreaElement.prototype, 'value').set;
    el.focus();
    set.call(el, String(value));
    fire();
    return {ok: 'Set ' + ref + ' to ' + JSON.stringify(String(el.value).slice(0, 200)) + '.'};
  }
  const role = (el.getAttribute('role') || '').toLowerCase();
  if (role === 'checkbox' || role === 'switch' || role === 'radio') {
    const want = truth(value);
    if ((el.getAttribute('aria-checked') === 'true') !== want) el.click();
    return {ok: (want ? 'Checked ' : 'Unchecked ') + ref + '.'};
  }
  if (el.isContentEditable) {
    el.focus();
    el.textContent = String(value);
    el.dispatchEvent(new InputEvent('input', {bubbles: true, inputType: 'insertText', data: String(value)}));
    return {ok: 'Set ' + ref + ' to ' + JSON.stringify(String(value).slice(0, 200)) + '.'};
  }
  return {error: ref + ' is not a form field (it is a ' + t + '); click it, or type into it, instead.'};
}''';
}
