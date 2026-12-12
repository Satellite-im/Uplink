// The browser Claude uses through the Anthropic API's browser use tool, run in a real headless Chrome on pages served
// here. Skipped where this computer has no Chrome (or Chromium, Edge, Brave).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:ghost_messaging/claude/claude_browser.dart';

const _home = '''<!doctype html><html><head><title>Home</title></head><body style="margin:0">
<h1>Hello</h1>
<button id="b" style="position:absolute;left:900px;top:100px;width:200px;height:40px"
  onclick="document.getElementById('out').textContent = 'clicked ' + (++window.n || (window.n = 1))">Press me</button>
<div id="out">not yet</div>
<label for="name">Name</label><input id="name" type="text">
<select id="pick" aria-label="Fruit"><option>Apple</option><option>Pear</option></select>
<a href="/two">Second</a>
<a href="/pop" target="_blank">Pop out</a>
<div style="position:absolute;left:0;top:300px;width:640px;height:200px;background:#ff0000"></div>
<a href="/two" style="position:absolute;left:900px;top:200px;width:100px;height:20px">Under</a>
<div style="position:absolute;left:880px;top:190px;width:200px;height:50px;background:#0000ff">Cookies   choice</div>
<script>window.__u = {ref: () => 'ref_x', get: () => null};</script>
</body></html>''';

const _two = '<!doctype html><html><head><title>Two</title></head><body><p>Second page</p></body></html>';
const _pop = '<!doctype html><html><head><title>Pop</title></head><body><p>Popped</p></body></html>';

void main() {
  group('urlOf', () {
    test('an address with no scheme is https, this computer\'s own http; only http and https open', () {
      expect('${ClaudeBrowser.urlOf('example.com/a?b=1')}', 'https://example.com/a?b=1');
      expect('${ClaudeBrowser.urlOf('localhost:3000/x')}', 'http://localhost:3000/x');
      expect('${ClaudeBrowser.urlOf('127.0.0.1:8080')}', 'http://127.0.0.1:8080');
      expect('${ClaudeBrowser.urlOf('http://example.com')}', 'http://example.com');
      expect('${ClaudeBrowser.urlOf(' https://example.com/ ')}', 'https://example.com/');
      expect(ClaudeBrowser.urlOf('file:///etc/passwd'), isNull);
      expect(ClaudeBrowser.urlOf('javascript:alert(1)'), isNull);
      expect(ClaudeBrowser.urlOf('chrome://settings'), isNull);
      expect(ClaudeBrowser.urlOf('data:text/html,hi'), isNull);
    });
  });

  final chrome = ClaudeBrowser.find();
  group('in a real Chrome', skip: chrome == null ? 'no Chrome on this computer' : null, () {
    late HttpServer server;
    late String base;
    late Directory saves;
    late ClaudeBrowser browser;

    setUpAll(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = 'http://127.0.0.1:${server.port}';
      server.listen((r) {
        final page = switch (r.uri.path) { '/' => _home, '/two' => _two, '/pop' => _pop, _ => null };
        r.response
          ..statusCode = page == null ? 404 : 200
          ..headers.contentType = ContentType.html
          ..write(page ?? 'Not found')
          ..close();
      });
      saves = await Directory.systemTemp.createTemp('claude-browser');
      browser = ClaudeBrowser(saves);
      // The first Chrome a fresh machine starts can take longer than the app waits for one (a runner of CI's,
      // 2026-12-11: more than its 20 seconds). Started here, where a slow one fails no test; the next call starts it
      // again if it must.
      await browser('list_tabs', {});
    });

    tearDownAll(() async {
      await browser.close();
      await server.close(force: true);
      await saves.delete(recursive: true);
    });

    String textOf(BrowserResult r) => r.content.where((b) => b['type'] == 'text').map((b) => b['text']).join('\n');
    Map stateOf(BrowserResult r) => r.content.lastWhere((b) => b['type'] == 'browser_state');
    String refOf(String page, String line) => RegExp('${RegExp.escape(line)} \\[(ref_\\d+)\\]').firstMatch(page)!.group(1)!;

    test('opens a page and says the tabs', () async {
      final r = await browser('navigate', {'url': '$base/'});
      expect(r.error, isFalse, reason: textOf(r));
      expect(textOf(r), 'Navigated to $base/.');
      final tabs = stateOf(r)['tabs'] as List;
      expect(tabs, hasLength(1));
      expect(tabs.single, {'tab_id': (tabs.single as Map)['tab_id'], 'title': 'Home', 'url': '$base/', 'active': true});
    });

    test('reads the page as a tree with references, and clicks, types and sets by them', () async {
      final page = textOf(await browser('read_page', {}));
      expect(page, contains('heading "Hello" ['));
      expect(page, contains('button "Press me" ['));
      expect(page, contains('link "Second" ['));
      expect(page, contains('href="$base/two"'));
      final button = refOf(page, 'button "Press me"');
      final c = await browser('left_click', {'target': {'type': 'ref', 'ref': button}});
      expect(c.error, isFalse, reason: textOf(c));
      expect(textOf(await browser('get_page_text', {})), contains('clicked 1'));
      // By where it is on the screen, too.
      final at = await browser('left_click', {'target': {'type': 'coordinate', 'x': 1000, 'y': 120}});
      expect(at.error, isFalse, reason: textOf(at));
      expect(textOf(await browser('get_page_text', {})), contains('clicked 2'));

      final box = refOf(page, 'textbox "Name"');
      await browser('left_click', {'target': {'type': 'ref', 'ref': box}});
      final t = await browser('type', {'text': 'Ada'});
      expect(textOf(t), 'Typed 3 characters.');
      expect(textOf(await browser('read_page', {'filter': 'interactive'})), contains('textbox "Name" [$box] value="Ada"'));

      final pick = refOf(page, 'combobox "Fruit"');
      final f = await browser('form_input', {'target': {'type': 'ref', 'ref': pick}, 'value': 'Pear'});
      expect(f.error, isFalse, reason: textOf(f));
      expect(textOf(await browser('find', {'query': 'Fruit'})), contains('value="Pear"'));

      // A reference the page no longer has.
      final gone = await browser('left_click', {'target': {'type': 'ref', 'ref': 'ref_9999'}});
      expect(gone.error, isTrue);
      expect(textOf(gone), contains('ref_9999 is stale or not found'));
    });

    test('the page\'s own scripts neither see nor change what the browser does', () async {
      final r = await browser('read_page', {});
      expect(r.error, isFalse, reason: textOf(r));
      expect(textOf(r), isNot(contains('ref_x')));
      expect(textOf(r), contains('link "Under" [ref_'));
    });

    test('a click on an element something lies over says what got it', () async {
      final page = textOf(await browser('read_page', {}));
      final r = await browser('left_click', {'target': {'type': 'ref', 'ref': refOf(page, 'link "Under"')}});
      expect(r.error, isFalse, reason: textOf(r));
      expect(textOf(r), contains('Something else lies over its middle (div "Cookies choice"), so that is what got the click.'));
      expect((stateOf(r)['tabs'] as List).single['title'], 'Home', reason: 'the link underneath was not followed');
      final b = await browser('left_click', {'target': {'type': 'ref', 'ref': refOf(page, 'button "Press me"')}});
      expect(textOf(b), isNot(contains('lies over')));
    });

    test('a screenshot is the viewport as a PNG, kept in the task\'s folder; zoom looks closer', () async {
      final r = await browser('screenshot', {});
      expect(r.error, isFalse, reason: textOf(r));
      final image = r.content.first;
      expect(image['type'], 'image');
      final source = image['source'] as Map;
      expect(source['media_type'], 'image/png');
      final png = img.decodePng(base64Decode('${source['data']}'))!;
      expect((png.width, png.height), (ClaudeBrowser.width, ClaudeBrowser.height));
      // The red block at (0, 300)–(640, 500).
      final p = png.getPixel(320, 400);
      expect((p.r, p.g, p.b), (255, 0, 0));
      final saved = RegExp(r'Saved at (\S+) \(').firstMatch(textOf(r))!.group(1)!;
      expect(saved, startsWith(saves.path));
      expect(File(saved).readAsBytesSync(), base64Decode('${source['data']}'));

      final z = await browser('zoom', {'region': [0, 300, 640, 700]});
      expect(z.error, isFalse, reason: textOf(z));
      expect(textOf(z), contains('2.0× larger'));
      final zoomed = img.decodePng(base64Decode('${(z.content.first['source'] as Map)['data']}'))!;
      expect(zoomed.width, 1280);
      final e = await browser('zoom', {'region': [10, 10, 10, 50]});
      expect(e.error, isTrue);
    });

    test('goes to another page, back, forward and reloads', () async {
      final page = textOf(await browser('read_page', {}));
      await browser('left_click', {'target': {'type': 'ref', 'ref': refOf(page, 'link "Second"')}});
      await browser('wait', {'duration': 0.5});
      expect((stateOf(await browser('list_tabs', {}))['tabs'] as List).single['title'], 'Two');
      expect(textOf(await browser('navigate', {'url': 'back'})), 'Went back to $base/.');
      expect(textOf(await browser('navigate', {'url': 'forward'})), 'Went forward to $base/two.');
      expect(textOf(await browser('navigate', {'url': 'reload'})), 'Reloaded $base/two.');
      expect(textOf(await browser('get_page_text', {})), 'Second page');
    });

    test('opens, lists, switches and closes tabs; a tab a page opens is said', () async {
      await browser('navigate', {'url': '$base/'});
      final first = ((stateOf(await browser('list_tabs', {}))['tabs'] as List).single as Map)['tab_id'];
      final n = await browser('new_tab', {});
      final opened = (stateOf(n)['state_changes'] as List).single as Map;
      expect(opened['type'], 'tab_opened');
      final second = opened['tab_id'];
      expect(second, isNot(first));
      var tabs = stateOf(await browser('list_tabs', {}))['tabs'] as List;
      expect(tabs.map((t) => (t as Map)['tab_id']), [first, second]);
      expect((tabs[1] as Map)['active'], isTrue);
      await browser('navigate', {'url': '$base/two'});
      final s = await browser('switch_tab', {'tab_id': first});
      expect(((stateOf(s)['tabs'] as List)[0] as Map)['active'], isTrue);
      expect(textOf(await browser('get_page_text', {})), contains('Hello'));
      // Into a tab by its id without switching to it.
      expect(textOf(await browser('get_page_text', {'tab_id': second})), 'Second page');
      final c = await browser('close_tab', {'tab_id': second});
      expect((stateOf(c)['tabs'] as List).map((t) => (t as Map)['tab_id']), [first]);
      final none = await browser('get_page_text', {'tab_id': second});
      expect(none.error, isTrue);
      expect(textOf(none), contains('There is no tab $second'));

      // The page's own link opens one.
      final page = textOf(await browser('read_page', {}));
      final p = await browser('left_click', {'target': {'type': 'ref', 'ref': refOf(page, 'link "Pop out"')}});
      var changes = stateOf(p)['state_changes'] as List?;
      if (changes == null) {
        await browser('wait', {'duration': 1});
        changes = stateOf(await browser('get_page_text', {}))['state_changes'] as List?;
      }
      expect(changes, isNotNull);
      expect((changes!.single as Map)['type'], 'tab_opened');
      tabs = stateOf(await browser('list_tabs', {}))['tabs'] as List;
      expect(tabs.map((t) => (t as Map)['title']), contains('Pop'));
    });

    test('keys and scrolling', () async {
      await browser('navigate', {'url': '$base/'});
      final page = textOf(await browser('read_page', {}));
      await browser('left_click', {'target': {'type': 'ref', 'ref': refOf(page, 'textbox "Name"')}});
      await browser('type', {'text': 'abc'});
      final k = await browser('key', {'text': 'BackSpace', 'repeat': 2});
      expect(k.error, isFalse, reason: textOf(k));
      expect(textOf(await browser('find', {'query': 'Name'})), contains('value="a"'));
      final s = await browser('scroll', {'target': {'type': 'coordinate', 'x': 640, 'y': 400}, 'direction': 'down', 'amount': 3});
      expect(s.error, isFalse, reason: textOf(s));
    });

    test('opens only http and https; members it doesn\'t have are said so', () async {
      for (final url in ['file:///etc/passwd', 'javascript:alert(1)', 'chrome://settings']) {
        final r = await browser('navigate', {'url': url});
        expect(r.error, isTrue, reason: url);
        expect(textOf(r), 'Error: Navigation refused. Only http and https URLs are allowed.');
      }
      final r = await browser('computer', {});
      expect(r.error, isTrue);
      expect(textOf(r), 'Error: computer is not enabled in this environment.');
    });

    test('a browser that won\'t start is started again on the next call', () async {
      // A Chrome that ends at its first start and is the real one after that.
      final flag = File('${saves.path}/started');
      final once = File('${saves.path}/chrome-once')..writeAsStringSync('#!/bin/sh\nif [ ! -e "${flag.path}" ]; then touch "${flag.path}"; exit 1; fi\nexec "$chrome" "\$@"\n');
      await Process.run('chmod', ['+x', once.path]);
      final slow = ClaudeBrowser(saves, executable: once.path);
      addTearDown(slow.close);
      final most = ClaudeBrowser.startWait;
      ClaudeBrowser.startWait = const Duration(seconds: 1);
      addTearDown(() => ClaudeBrowser.startWait = most);
      final first = await slow('navigate', {'url': '$base/'});
      expect(first.error, isTrue);
      expect(textOf(first), 'Error: The browser (${once.path}) did not start within 1 seconds.');
      ClaudeBrowser.startWait = most;
      final second = await slow('navigate', {'url': '$base/'});
      expect(second.error, isFalse, reason: textOf(second));
      expect(textOf(second), 'Navigated to $base/.');
      expect(stateOf(second)['tabs'], hasLength(1));
    }, testOn: '!windows');

    test('closed, it says so and leaves no Chrome behind', () async {
      final other = ClaudeBrowser(saves);
      expect((await other('navigate', {'url': '$base/two'})).error, isFalse);
      await other.close();
      final r = await other('get_page_text', {});
      expect(r.error, isTrue);
      expect(textOf(r), 'Error: The browser was closed.');
      // Closing while it starts.
      final starting = ClaudeBrowser(saves);
      final call = starting('navigate', {'url': '$base/two'});
      await starting.close();
      expect((await call).error, isTrue);
    });
  });
}
