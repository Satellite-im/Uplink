import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/links.dart';
import 'package:ghost_messaging/desktop/main.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:integration_test/integration_test.dart';

import '../tool/perf/probe.dart';

/// The real Mac app, started here and then driven a line at a time from outside while it is measured
/// (docs/performance-audit-2.md; Matt, 2026-12-11: "performance test the actual flutter app itself to check for
/// duplicate renders, memory leaks etc"). It is a computer of its own in a folder of its own (PERF_DIR/app, kept
/// between runs so the next starts signed in), on whatever relay the build names (GHOST_HUB: a local one, so nothing
/// of a run reaches Uplink's relays).
///
///     flutter test integration_test/perf_app_test.dart -d macos \
///       --dart-define=PERF_DIR=/tmp/perf-app --dart-define=GHOST_HUB=ws://127.0.0.1:8799/hub
///
/// A debug build (as above) counts every widget built and every render object painted, by type, and which elements
/// were built more than once in one frame. A profile build (`flutter drive --profile`) gives frame times and where
/// the processor's time went as a person's build spends it. Both read the heap by class, for what grows.
///
/// It reads PERF_DIR/cmd (lines, run in order; tool/perf/drive.py writes it and waits) and answers in PERF_DIR/out.log:
///   retainers CLASS [N] | dump | shot NAME | tickers | tree | whoframes MS | hover X Y | tap tip T | tap key K | tap text T | tap at X Y | type key K :: TEXT | typef TEXT | keys meta+k
///   repeat N :: A ; B ; C | wait MS | idle MS | begin NAME | end | heap NAME | heapdiff A B [MIN] | link URL | wheel X Y DY TICKS | quit
const _dir = String.fromEnvironment('PERF_DIR');

double _ms(Duration d) => d.inMicroseconds / 1000;
String _pct(List<double> sorted, double p) => sorted.isEmpty ? '-' : sorted[((sorted.length - 1) * p).round()].toStringAsFixed(1);

PerfProbe? _probe;
late IOSink _out;

void _say(String line) {
  // ignore: avoid_print
  print('PERF $line');
  _out.writeln(line);
}

/// Every build and paint since [reset], by the widget's or render object's type. Debug builds only: the framework
/// tells of them inside asserts.
class _Counts {
  static final first = <String, int>{}, again = <String, int>{}, paints = <String, int>{}, twice = <String, int>{};
  static final where = <String, String>{}, roots = <String, int>{};

  /// How many widgets were rebuilt under each place a wave began (itself among them), and this frame's rebuilt
  /// elements by the wave that carried them.
  static final carried = <String, int>{};
  static final _waveOf = <Element, String>{};
  static var _work = false, worked = 0;
  static final _thisFrame = <Element, int>{};
  static final _built = Expando<bool>();
  static var frames = 0, on = false;

  static void install() {
    assert(() {
      on = true;
      debugOnRebuildDirtyWidget = (Element e, bool _) {
        final type = e.widget.runtimeType.toString();
        // The framework's own "built once" is only kept while it prints every build; this is ours.
        final builtOnce = _built[e] ?? false;
        _built[e] = true;
        if (!builtOnce) {
          _work = true;
          first[type] = (first[type] ?? 0) + 1;
          return;
        }
        again[type] = (again[type] ?? 0) + 1;
        where[type] ??= _path(e);
        _work = true;
        // Dirty in its own right (a setState, a listenable, something it depends on), not rebuilt because what
        // holds it was: where a wave of rebuilding starts.
        String? wave;
        if (e.dirty) {
          final at = wave = '$type in ${_path(e, 4)}';
          roots[at] = (roots[at] ?? 0) + 1;
        } else {
          e.visitAncestorElements((a) {
            wave = _waveOf[a];
            return wave == null;
          });
        }
        if (wave != null) {
          _waveOf[e] = wave!;
          carried[wave!] = (carried[wave!] ?? 0) + 1;
        }
        final n = _thisFrame[e] = (_thisFrame[e] ?? 0) + 1;
        if (n == 2) twice[type] = (twice[type] ?? 0) + 1;
      };
      debugOnProfilePaint = (RenderObject o) {
        final type = o.runtimeType.toString();
        paints[type] = (paints[type] ?? 0) + 1;
        _work = true;
      };
      return true;
    }());
    // After the frame's own build and paint (the binding's callback is the first of these).
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      frames++;
      if (_work) worked++;
      _work = false;
      _thisFrame.clear();
      _waveOf.clear();
    });
  }

  static void reset() {
    first.clear();
    again.clear();
    paints.clear();
    twice.clear();
    where.clear();
    roots.clear();
    carried.clear();
    frames = 0;
    worked = 0;
  }

  static String top(Map<String, int> m, [int n = 25]) {
    final sorted = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final sum = m.values.fold<int>(0, (a, b) => a + b);
    return '$sum in all: ${sorted.take(n).map((e) => '${e.key} ${e.value}').join(', ')}';
  }
}

const _plain = {
  'Padding', 'Align', 'Center', 'SizedBox', 'Stack', 'Positioned', 'Column', 'Row', 'Expanded', 'Flexible', 'Container', 'DecoratedBox', 'ClipRRect', 'ClipRect',
  'Builder', 'KeyedSubtree', 'Semantics', 'RepaintBoundary', 'IgnorePointer', 'Opacity', 'Transform', 'ConstrainedBox', 'ColoredBox', 'MouseRegion', 'Listener',
  'GestureDetector', 'RawGestureDetector', 'AnimatedBuilder', 'ListenableBuilder', 'Focus', 'Actions', 'Shortcuts', 'LayoutBuilder', 'Material', 'DefaultTextStyle',
  'AnimatedDefaultTextStyle', 'MediaQuery', 'Directionality', 'ExcludeSemantics', 'FocusScope', 'FocusTraversalGroup', 'CustomPaint', 'SizedOverflowBox', 'Offstage',
  'TickerMode', 'PhysicalModel', 'AnimatedPhysicalModel', 'NotificationListener<LayoutChangedNotification>', 'LimitedBox', 'Flex', 'FractionallySizedBox', 'AbsorbPointer',
};

/// The widgets [e] sits in, nearest first: those with a name of their own, six of them.
String _path(Element e, [int most = 6]) {
  final out = <String>[];
  e.visitAncestorElements((a) {
    final t = a.widget.runtimeType.toString();
    if (!t.startsWith('_') && !_plain.contains(t) && (out.isEmpty || out.last != t)) out.add(t);
    return out.length < most;
  });
  return out.join(' < ');
}

/// Every ticker a widget's state holds that is running now, by the widget and where it sits.
void _tickers() {
  final ticking = <String, int>{};
  var held = 0, muted = 0;
  void visit(Element e) {
    if (e is StatefulElement) {
      try {
        for (final p in e.state.toDiagnosticsNode().getProperties()) {
          if (p is! DiagnosticsProperty) continue;
          final v = p.value;
          final ts = v is Ticker ? [v] : (v is Set<Ticker> ? v.toList() : const <Ticker>[]);
          for (final t in ts) {
            held++;
            if (t.isActive && t.muted) muted++;
            if (t.isTicking) {
              final k = '${e.widget.runtimeType} < ${_path(e)}';
              ticking[k] = (ticking[k] ?? 0) + 1;
            }
          }
        }
      } catch (_) {}
    }
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(visit);
  _say('TICKERS $held held by widgets, ${ticking.values.fold<int>(0, (a, b) => a + b)} ticking, $muted running but muted; transient callbacks ${SchedulerBinding.instance.transientCallbackCount}');
  for (final e in ticking.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) {
    _say('  ${e.value} x ${e.key}');
  }
}

/// How many elements and render objects the tree holds now, and its commonest widgets.
void _tree() {
  var elements = 0, renders = 0, states = 0;
  final types = <String, int>{};
  void visit(Element e) {
    elements++;
    if (e is RenderObjectElement) renders++;
    if (e is StatefulElement) states++;
    final t = e.widget.runtimeType.toString();
    types[t] = (types[t] ?? 0) + 1;
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(visit);
  _say('TREE $elements elements, $renders render objects, $states states; ${_Counts.top(types, 18)}');
}

/// Who asks for each frame over [ms] with nothing asked of the app: the framework's own stack at every
/// scheduleFrame() that starts one, by the nearest lines of the app's (or the first lines, where none is).
Future<void> _whoFrames(WidgetTester tester, int ms) async {
  final by = <String, int>{};
  final old = debugPrint;
  var next = false, asked = 0;
  debugPrint = (String? message, {int? wrapWidth}) {
    final m = message ?? '';
    if (m.startsWith('scheduleFrame() called')) {
      next = true;
      asked++;
      return;
    }
    if (!next) return;
    next = false;
    final lines = [for (final l in m.split('\n')) l.replaceFirst(RegExp(r'^#\d+\s+'), '').trim()];
    final ours = [for (final l in lines) if (l.contains('ghost_messaging') || l.contains('glacier') || l.contains('uplink_')) l];
    final key = (ours.isNotEmpty ? ours.take(3) : lines.take(5)).join(' <- ');
    by[key] = (by[key] ?? 0) + 1;
  };
  debugPrintScheduleFrameStacks = true;
  final before = _Counts.frames;
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  debugPrintScheduleFrameStacks = false;
  debugPrint = old;
  _say('WHOFRAMES over ${ms / 1000} s: ${_Counts.frames - before} frames, $asked asked for:');
  for (final e in (by.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(12)) {
    _say('  ${e.value} x ${e.key.length > 520 ? e.key.substring(0, 520) : e.key}');
  }
}

void _dump() {
  final words = <String>[], keys = <String>{};
  for (final e in find.byType(Text).evaluate()) {
    final t = e.widget as Text;
    final s = (t.data ?? t.textSpan?.toPlainText() ?? '').trim();
    if (s.isEmpty) continue;
    final box = e.renderObject;
    var at = '';
    if (box is RenderBox && box.hasSize && box.attached) {
      final c = box.localToGlobal(box.size.center(Offset.zero));
      at = '@${c.dx.round()},${c.dy.round()}';
    }
    words.add('${s.length > 50 ? '${s.substring(0, 50)}…' : s}$at');
  }
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate()) {
    keys.add((e.widget.key! as ValueKey<String>).value);
  }
  final view = ui.PlatformDispatcher.instance.views.first;
  _say('SCREEN ${(view.physicalSize / view.devicePixelRatio)} words: ${words.take(220).join(' | ')}');
  _say('SCREEN keys: ${keys.take(260).join(' ')}');
}

Future<void> _shot(WidgetTester tester, String name) async {
  try {
    final view = tester.binding.renderViews.first;
    // ignore: invalid_use_of_protected_member
    final layer = view.layer! as OffsetLayer;
    final dpr = view.flutterView.devicePixelRatio;
    final image = await layer.toImage(Offset.zero & (view.size * dpr), pixelRatio: 1 / dpr);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('$_dir/shots/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
    _say('SHOT ${file.path}');
  } catch (e) {
    _say('SHOT failed: $e');
  }
}

const _keyNames = {
  'meta': LogicalKeyboardKey.metaLeft,
  'control': LogicalKeyboardKey.controlLeft,
  'shift': LogicalKeyboardKey.shiftLeft,
  'alt': LogicalKeyboardKey.altLeft,
  'escape': LogicalKeyboardKey.escape,
  'enter': LogicalKeyboardKey.enter,
  'tab': LogicalKeyboardKey.tab,
  'up': LogicalKeyboardKey.arrowUp,
  'down': LogicalKeyboardKey.arrowDown,
  'backspace': LogicalKeyboardKey.backspace,
  'comma': LogicalKeyboardKey.comma,
};

Future<void> _keys(WidgetTester tester, String chord) async {
  final keys = [
    for (final k in chord.split('+')) _keyNames[k] ?? LogicalKeyboardKey.findKeyByKeyId(LogicalKeyboardKey.keyA.keyId + (k.codeUnitAt(0) - 97))!,
  ];
  for (final k in keys) {
    await tester.sendKeyDownEvent(k);
  }
  for (final k in keys.reversed) {
    await tester.sendKeyUpEvent(k);
  }
  await tester.pump(const Duration(milliseconds: 50));
}

final _heaps = <String, Map<String, (int, int)>>{};

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the Mac app, driven and measured', timeout: Timeout.none, (tester) async {
    expect(_dir, isNotEmpty, reason: '--dart-define=PERF_DIR=<a folder kept between runs>');
    final dir = Directory(_dir)..createSync(recursive: true);
    _out = File('${dir.path}/out.log').openWrite(mode: FileMode.append);
    final report = File('${dir.path}/report.txt').openWrite(mode: FileMode.append);
    report.writeln('\n\n################ run at ${DateTime.now().toIso8601String()} (${kDebugMode ? 'debug' : kProfileMode ? 'profile' : 'release'})');
    _probe = await PerfProbe.start();
    _Counts.install();
    _say('START ${kDebugMode ? 'debug' : 'profile'} build; probe ${_probe == null ? 'none' : 'on'}; counts ${_Counts.on ? 'on' : 'off'}');
    final app = Directory('${dir.path}/app')..createSync();
    final fresh = app.listSync().isEmpty;

    // Starting: from the call to the frame being up (signed in) or the welcome showing (a new folder).
    final boot = Stopwatch()..start();
    await _probe?.mark();
    unawaited(desktopMain(peers: const [], folder: app.path, bonjour: false, updates: false));
    final end = DateTime.now().add(const Duration(seconds: 90));
    bool up() => AppShellState.live != null || find.byKey(const ValueKey('welcome-username')).evaluate().isNotEmpty;
    while (!up() && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    boot.stop();
    _say('BOOT (${fresh ? 'new folder' : 'kept folder'}): ${boot.elapsedMilliseconds} ms to ${AppShellState.live != null ? 'the frame' : up() ? 'the welcome' : 'NOTHING'}; '
        'rss ${(ProcessInfo.currentRss / 1048576).toStringAsFixed(0)} MB; built ${_Counts.top(_Counts.first, 0)} rebuilt ${_Counts.top(_Counts.again, 12)}');
    if (_probe != null) report.writeln(await _probe!.report('boot', wall: boot.elapsed));
    await _out.flush();

    // Then whatever PERF_DIR/cmd asks, until it says quit.
    final timings = <ui.FrameTiming>[];
    void take(List<ui.FrameTiming> t) => timings.addAll(t);
    String? step;
    final clock = Stopwatch();
    final cmd = File('${dir.path}/cmd');
    var quit = false;
    Finder target(List<String> w) => switch (w[1]) {
          'key' => find.byKey(ValueKey(w.sublist(2).join(' '))),
          _ => find.text(w.sublist(2).join(' ')),
        };
    while (!quit) {
      if (!cmd.existsSync()) {
        await tester.pump(const Duration(milliseconds: 100));
        continue;
      }
      final lines = <String>[];
      for (final l in cmd.readAsLinesSync()) {
        // `repeat N :: a ; b ; c` is a, b, c, N times over.
        final m = RegExp(r'^repeat (\d+) :: (.*)$').firstMatch(l.trim());
        if (m == null) {
          lines.add(l);
        } else {
          for (var i = 0; i < int.parse(m.group(1)!); i++) {
            lines.addAll(m.group(2)!.split(' ; '));
          }
        }
      }
      cmd.deleteSync();
      for (final line in lines) {
        final w = line.trim().split(' ');
        if (line.trim().isEmpty) continue;
        try {
          switch (w.first) {
            case 'dump':
              _dump();
            case 'shot':
              await _shot(tester, w[1]);
            case 'tap' when w[1] == 'at':
              await tester.tapAt(Offset(double.parse(w[2]), double.parse(w[3])), kind: ui.PointerDeviceKind.mouse);
              await tester.pump(const Duration(milliseconds: 100));
            case 'tap' when w[1] != 'tip':
              final f = target(w);
              final n = f.evaluate().length;
              if (n == 0) {
                _say('TAP none: $line');
              } else {
                await tester.tap(f.first, warnIfMissed: false, kind: ui.PointerDeviceKind.mouse);
                await tester.pump(const Duration(milliseconds: 100));
              }
            case 'type':
              final at = line.indexOf(' :: ');
              final f = find.descendant(of: find.byKey(ValueKey(line.substring(9, at))), matching: find.byType(EditableText));
              await tester.enterText(f.first, line.substring(at + 4));
              await tester.pump(const Duration(milliseconds: 100));
            case 'typef':
              // A letter at a time into whatever has the keyboard, a frame after each, as typing is.
              final text = line.substring(6);
              final field = find.byWidgetPredicate((x) => x is EditableText && x.focusNode.hasFocus);
              if (field.evaluate().isEmpty) {
                _say('TYPEF nothing has the keyboard');
              } else {
                await tester.showKeyboard(field.first);
                final had = (field.evaluate().first.widget as EditableText).controller.text;
                for (var i = 1; i <= text.length; i++) {
                  tester.testTextInput.enterText(had + text.substring(0, i));
                  await tester.pump(const Duration(milliseconds: 40));
                }
              }
            case 'retainers':
              _say('RETAINERS ${await _probe?.retainers(w[1], of: w.length > 2 ? int.parse(w[2]) : 3)}');
            case 'tickers':
              _tickers();
            case 'tree':
              _tree();
            case 'whoframes':
              await _whoFrames(tester, int.parse(w[1]));
            case 'hover':
              final at = Offset(double.parse(w[1]), double.parse(w[2]));
              try {
                await tester.sendEventToBinding(PointerHoverEvent(position: at, kind: ui.PointerDeviceKind.mouse));
              } catch (_) {
                await tester.sendEventToBinding(PointerAddedEvent(position: at, kind: ui.PointerDeviceKind.mouse));
                await tester.sendEventToBinding(PointerHoverEvent(position: at, kind: ui.PointerDeviceKind.mouse));
              }
              await tester.pump(const Duration(milliseconds: 100));
            case 'tap' when w[1] == 'tip':
              final f = find.byTooltip(w.sublist(2).join(' '));
              if (f.evaluate().isEmpty) {
                _say('TAP none: $line');
              } else {
                await tester.tap(f.first, warnIfMissed: false, kind: ui.PointerDeviceKind.mouse);
                await tester.pump(const Duration(milliseconds: 100));
              }
            case 'keys':
              await _keys(tester, w[1]);
            case 'wait':
              await tester.pump(Duration(milliseconds: int.parse(w[1])));
            case 'idle':
              // Nothing asked of the app, not even a frame.
              await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: int.parse(w[1]))));
            case 'link':
              await DeskLinks.opened(w[1]);
              await tester.pump(const Duration(milliseconds: 300));
            case 'wheel':
              final pointer = TestPointer(7, ui.PointerDeviceKind.mouse)..hover(Offset(double.parse(w[1]), double.parse(w[2])));
              for (var i = 0; i < int.parse(w[4]); i++) {
                await tester.sendEventToBinding(pointer.scroll(Offset(0, double.parse(w[3]))));
                await tester.pump(const Duration(milliseconds: 16));
              }
            case 'begin':
              step = w.sublist(1).join(' ');
              timings.clear();
              SchedulerBinding.instance.addTimingsCallback(take);
              _Counts.reset();
              await _probe?.mark();
              clock
                ..reset()
                ..start();
            case 'end':
              clock.stop();
              final frames = _Counts.frames, worked = _Counts.worked;
              final roots = (_Counts.roots.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(30).toList();
              final built = _Counts.top(_Counts.first, 14), rebuilt = _Counts.top(_Counts.again, 40), twice = _Counts.top(_Counts.twice, 25), painted = _Counts.top(_Counts.paints, 25);
              final paths = [
                for (final e in (_Counts.again.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(14))
                  if (!e.key.startsWith('_') && !_plain.contains(e.key)) '    ${e.key} (${e.value}) in ${_Counts.where[e.key]}',
              ];
              await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
              SchedulerBinding.instance.removeTimingsCallback(take);
              final build = [for (final t in timings) _ms(t.buildDuration)]..sort();
              final raster = [for (final t in timings) _ms(t.rasterDuration)]..sort();
              final seconds = clock.elapsedMilliseconds / 1000;
              _say('STEP $step: ${seconds.toStringAsFixed(1)} s; $worked frames with building or painting (${(worked / seconds).toStringAsFixed(1)}/s; $frames begun, which under this binding says nothing); '
                  'build p50 ${_pct(build, .5)} p90 ${_pct(build, .9)} max ${_pct(build, 1)} ms; raster p50 ${_pct(raster, .5)} p90 ${_pct(raster, .9)} max ${_pct(raster, 1)} ms; '
                  'heap ${(await _probe?.heapMb())?.toStringAsFixed(1)} MB; rss ${(ProcessInfo.currentRss / 1048576).toStringAsFixed(0)} MB');
              if (_Counts.on) {
                _say('  first builds: $built');
                _say('  rebuilds: $rebuilt');
                paths.forEach(_say);
                _say('  rebuilds that began a wave (dirty themselves), ${_Counts.roots.values.fold<int>(0, (a, b) => a + b)} in all:');
                for (final r in roots) {
                  _say('    ${r.value} x ${r.key}  [${_Counts.carried[r.key] ?? 0} rebuilt under them]');
                }
                _say('  built twice or more in one frame: $twice');
                _say('  paints: $painted');
              }
              if (_probe != null) report.writeln(await _probe!.report(step ?? '', wall: clock.elapsed));
              await report.flush();
            case 'heap':
              _heaps[w[1]] = await _probe?.instances() ?? {};
              final all = _heaps[w[1]]!.values.fold<int>(0, (a, b) => a + b.$2);
              _say('HEAP ${w[1]}: ${(all / 1048576).toStringAsFixed(1)} MB in ${_heaps[w[1]]!.length} classes; rss ${(ProcessInfo.currentRss / 1048576).toStringAsFixed(0)} MB');
            case 'heapdiff':
              final a = _heaps[w[1]] ?? {}, b = _heaps[w[2]] ?? {};
              final least = w.length > 3 ? int.parse(w[3]) : 1;
              final grown = [
                for (final e in b.entries)
                  if (e.value.$1 - (a[e.key]?.$1 ?? 0) >= least) (e.key, e.value.$1 - (a[e.key]?.$1 ?? 0), e.value.$2 - (a[e.key]?.$2 ?? 0), e.value.$1),
              ]..sort((x, y) => y.$3.compareTo(x.$3));
              final bytes = b.values.fold<int>(0, (s, v) => s + v.$2) - a.values.fold<int>(0, (s, v) => s + v.$2);
              _say('HEAPDIFF ${w[1]} -> ${w[2]}: ${(bytes / 1024).toStringAsFixed(0)} KB more; classes with $least+ more instances (name +instances +KB now):');
              for (final g in grown.take(70)) {
                _say('  ${g.$1} +${g.$2} +${(g.$3 / 1024).toStringAsFixed(1)}KB now ${g.$4}');
              }
            case 'quit':
              quit = true;
            default:
              _say('UNKNOWN $line');
          }
        } catch (e) {
          _say('FAILED $line: ${'$e'.split('\n').first}');
        }
      }
      await _out.flush();
      File('${dir.path}/done').writeAsStringSync('${DateTime.now().millisecondsSinceEpoch}');
    }
    await report.close();
    await _out.close();
  });
}
