// What a screen paints, written down for Figma (tool/figma/): every box, text, icon, picture and clip, where it
// is on the screen, in paint order, grouped by the app's own widgets. Off unless FIGMA_DUMP names a folder:
//
//   FIGMA_DUMP=build/figma FIGMA_SIZES=all flutter test --update-goldens test/screens_test.dart
//
// writes build/figma/<phone|unfolded|desktop>/<shot>-<light|dark>.json for each picture a test takes, the pictures it holds under
// img/, and tokens.json, every colour and length of the stylesheets in light and in dark (what tool/figma/ binds
// the colours to). The tests' own pictures are left alone: run it without --update-goldens.
//
// How: the screen is painted once more into a PaintingContext of our own, whose canvas records each call rather
// than drawing it. A box with a decoration, a text, an icon is written as what it is (its colour, border, corners
// and shadows; its words and their styles; the icon's paths); anything else drawn is written as shapes and paths,
// and what cannot be read back (a gradient from a painter, a text a painter laid out, a picture) as pixels.
// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member, implementation_imports
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart' show sha1;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/icon_wash.dart' show iconWash;
import 'package:ghost_messaging/looks.dart' show ghostPlatformOverride;
import 'package:glacier/glacier.dart';

/// The folder the dumps go to, or null when nobody asked for them.
String? get figmaDumpDir => Platform.environment['FIGMA_DUMP'];

/// Stands in for the pictures' comparator while FIGMA_DUMP is set (test/flutter_test_config.dart): each picture a
/// test takes (run with --update-goldens, so they take them) writes the screen's dump instead, and test/shots is
/// left as it is. The shot's name and theme are read from its file name, `shots/<name>-<light|dark>.png`.
///
/// Each goes to the folder for the size it was drawn at: phone (under 700 wide), unfolded (a foldable opened, under
/// 1000) or desktop. With FIGMA_SIZES=all, a phone's screen is drawn twice more before the test goes on: opened out
/// on a foldable (750 x 832) and in a computer's window (1280 x 800, the desktop platform's tokens), and put back.
class FigmaDumpComparator extends GoldenFileComparator {
  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    await _dumpFor(golden, imageBytes);
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) => _dumpFor(golden, imageBytes);

  Future<void> _dumpFor(Uri golden, Uint8List imageBytes) async {
    var name = golden.pathSegments.last.replaceAll(RegExp(r'\.png$'), '');
    var dark = false;
    if (name.endsWith('-dark')) {
      dark = true;
      name = name.substring(0, name.length - 5);
    } else if (name.endsWith('-light')) {
      name = name.substring(0, name.length - 6);
    }
    final binding = TestWidgetsFlutterBinding.instance;
    final view = binding.renderViews.first;
    final top = view.child;
    if (top is! RenderBox || !top.hasSize) return;
    final width = top.size.width;
    final bucket = width >= 1000 ? 'desktop' : (width >= 700 ? 'unfolded' : 'phone');
    try {
      // The picture the test took, beside the dump: what the Figma frame is checked against (tool/figma/compare.py).
      final ref = File('${figmaDumpDir!}/$bucket/ref/$name-${dark ? 'dark' : 'light'}.png');
      ref.parent.createSync(recursive: true);
      ref.writeAsBytesSync(imageBytes);
      await figmaDumpScreen(name, dark: dark, bucket: bucket);
    } catch (e, st) {
      stderr.writeln('figma dump of $name failed: $e\n$st');
    }
    final sizeOfItsOwn = RegExp(r'(-wide|-computer|-phone|-docked|-mac)(-|$)|^mac-|^11-frame|^16-accent').hasMatch(name);
    if (Platform.environment['FIGMA_SIZES'] != 'all' || bucket != 'phone' || sizeOfItsOwn) return;
    for (final (other, size, platform) in [('unfolded', const Size(750, 832), 'mobile'), ('desktop', const Size(1280, 800), 'desktop')]) {
      try {
        await _redrawn(binding, size, platform, () => figmaDumpScreen(name, dark: dark, bucket: other));
      } catch (e, st) {
        stderr.writeln('figma dump of $name at $other failed: $e\n$st');
      }
    }
  }

  /// Draws the screen at [size] on [platform], runs [then], and puts it back as the test had it.
  Future<void> _redrawn(TestWidgetsFlutterBinding binding, Size size, String platform, Future<void> Function() then) async {
    final view = binding.platformDispatcher.views.first as TestFlutterView;
    final ratio = view.devicePixelRatio;
    final physical = view.physicalSize;
    final padding = view.padding;
    void frames() {
      final now = Duration(microseconds: binding.clock.now().microsecondsSinceEpoch);
      for (var i = 0; i < 3; i++) {
        binding.handleBeginFrame(now);
        binding.handleDrawFrame();
      }
    }

    void redraw() {
      final root = binding.rootElement;
      if (root != null) binding.buildOwner!.reassemble(root);
      frames();
    }

    view.physicalSize = size * ratio;
    if (platform == 'desktop') view.padding = FakeViewPadding.zero;
    ghostPlatformOverride = platform;
    redraw();
    try {
      await then();
    } finally {
      ghostPlatformOverride = null;
      view.physicalSize = physical;
      view.padding = FakeViewPadding(left: padding.left, top: padding.top, right: padding.right, bottom: padding.bottom);
      redraw();
    }
  }
}

/// Writes what the screen shows now as [name] in light or [dark], into [bucket]'s folder. Called where real time
/// runs (the comparator is), since the pictures it holds are encoded.
Future<void> figmaDumpScreen(String name, {required bool dark, String bucket = 'phone'}) async {
  final base = figmaDumpDir;
  if (base == null) return;
  final dir = '$base/$bucket';
  final binding = TestWidgetsFlutterBinding.instance;
  final view = binding.renderViews.first;
  final top = view.child;
  if (top is! RenderBox || !top.hasSize) return;
  final size = top.size;
  final rec = _Recorder(Offset.zero & size, top);
  final ctx = _Ctx(rec, Offset.zero & size);
  rec.ctx = ctx;
  ctx.paintChild(top, Offset.zero);
  rec.closeAll();
  Directory('$dir/img').createSync(recursive: true);
  final images = await rec.encode(dir);
  final theme = dark ? 'dark' : 'light';
  final out = {
    'name': name,
    'theme': theme,
    'w': size.width,
    'h': size.height,
    'root': rec.root.toJson(),
    'images': images,
    'stats': rec.stats,
  };
  File('$dir/$name-$theme.json').writeAsStringSync(jsonEncode(out));
  final tokens = File('$dir/tokens.json');
  if (!tokens.existsSync()) _writeTokens(binding, tokens);
}

/// Every custom property of the stylesheets the screen is drawn with, read as a colour or a length where it is one,
/// in light and in dark.
void _writeTokens(WidgetsBinding binding, File file) {
  // Read from the theme's own scope, without depending on it: nothing here may change the tree.
  Tokens? at;
  void find(Element e) {
    if (at != null) return;
    if (e.widget.runtimeType.toString() == '_TokensScope') {
      at = (e.widget as dynamic).tokens as Tokens;
      return;
    }
    e.visitChildren(find);
  }

  binding.rootElement?.visitChildren(find);
  final found = at;
  if (found == null) return;
  final root = found.rootTokens;
  final names = <String>{
    for (final rule in root.sheet.rules)
      for (final k in rule.declarations.keys)
        if (k.startsWith('--')) k.substring(2),
  };
  Map<String, Object> read(String theme) {
    final t = Tokens.root(root.sheet, attrs: {...root.attrs, 'theme': theme}, css: root.css, typography: root.typography);
    final colors = <String, String>{}, lengths = <String, double>{}, raw = <String, String>{};
    for (final n in names) {
      final v = t.raw(n);
      if (v == null) continue;
      raw[n] = v;
      try {
        colors[n] = _hex(t.color(n));
        continue;
      } catch (_) {}
      try {
        final l = t.len(n);
        if (l.isFinite) lengths[n] = l;
      } catch (_) {}
    }
    return {'colors': colors, 'lengths': lengths, 'raw': raw};
  }

  file.writeAsStringSync(const JsonEncoder.withIndent(' ').convert({'attrs': root.attrs, 'light': read('light'), 'dark': read('dark')}));
}

String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

double _r(double v) => (v * 100).roundToDouble() / 100;

List<double> _box(Rect r) => [_r(r.left), _r(r.top), _r(r.width), _r(r.height)];

/// One thing on the screen: a group (a widget of the app's, a clip, a see-through layer) or something drawn.
class _N {
  _N(this.t, this.b, [Map<String, Object?>? p]) : p = p ?? {};
  final String t;
  Rect b;
  final Map<String, Object?> p;
  final List<_N> kids = [];

  Map<String, Object?> toJson() => {
    't': t,
    'b': _box(b),
    ...p,
    if (kids.isNotEmpty) 'c': [for (final k in kids) k.toJson()],
  };
}

class _Save {
  _Save(this.m, this.clip, this.depth);
  final Matrix4 m;
  final Rect clip;
  final int depth;
}

/// Widgets of the framework's own, which name nothing a designer would look for: a group is made for a widget of
/// the app's or the kit's, never for these.
const _framework = {
  'Container', 'Padding', 'Align', 'Center', 'SizedBox', 'Builder', 'LayoutBuilder', 'StatefulBuilder', 'ListenableBuilder', //
  'AnimatedBuilder', 'ValueListenableBuilder', 'StreamBuilder', 'FutureBuilder', 'TweenAnimationBuilder', 'Semantics', 'MergeSemantics',
  'ExcludeSemantics', 'BlockSemantics', 'DefaultTextStyle', 'IconTheme', 'Text', 'RichText', 'GestureDetector', 'RawGestureDetector', 'Listener',
  'MouseRegion', 'Focus', 'FocusScope', 'Actions', 'Shortcuts', 'CallbackShortcuts', 'KeyedSubtree', 'RepaintBoundary', 'Expanded', 'Flexible',
  'Positioned', 'PositionedDirectional', 'Stack', 'IndexedStack', 'Row', 'Column', 'Flex', 'Wrap', 'ListView', 'GridView', 'PageView',
  'CustomScrollView', 'SingleChildScrollView', 'Scrollable', 'Scrollbar', 'RawScrollbar', 'NotificationListener', 'Navigator', 'Overlay',
  'WidgetsApp', 'MediaQuery', 'Directionality', 'Localizations', 'Title', 'Opacity', 'AnimatedOpacity', 'FadeTransition', 'SlideTransition',
  'ScaleTransition', 'RotationTransition', 'SizeTransition', 'AnimatedContainer', 'AnimatedSwitcher', 'AnimatedSize', 'AnimatedAlign',
  'AnimatedPadding', 'AnimatedPositioned', 'AnimatedDefaultTextStyle', 'AnimatedCrossFade', 'ClipRRect', 'ClipRect', 'ClipPath', 'ClipOval',
  'ClipRSuperellipse', 'DecoratedBox', 'ConstrainedBox', 'UnconstrainedBox', 'LimitedBox', 'FittedBox', 'AspectRatio', 'IntrinsicHeight',
  'IntrinsicWidth', 'Transform', 'CustomPaint', 'Image', 'RawImage', 'SafeArea', 'SliverSafeArea', 'TickerMode', 'Offstage', 'Visibility',
  'IgnorePointer', 'AbsorbPointer', 'Hero', 'PageStorage', 'PrimaryScrollController', 'ScrollConfiguration', 'GlowingOverscrollIndicator',
  'StretchingOverscrollIndicator', 'Viewport', 'ShrinkWrappingViewport', 'SliverList', 'SliverFixedExtentList', 'SliverToBoxAdapter',
  'SliverPadding', 'SliverFillRemaining', 'SliverGrid', 'Spacer', 'EditableText', 'UnmanagedRestorationScope', 'RestorationScope',
  'HeroControllerScope', 'FocusTraversalGroup', 'Form', 'AutofillGroup', 'OverflowBox', 'SizedOverflowBox', 'FractionallySizedBox',
  'CompositedTransformTarget', 'CompositedTransformFollower', 'OverlayPortal', 'BackdropFilter', 'ShaderMask', 'ColorFiltered',
  'ImageFiltered', 'PhysicalModel', 'PhysicalShape', 'Baseline', 'CustomSingleChildLayout', 'CustomMultiChildLayout', 'LayoutId', 'Flow',
  'ListBody', 'Table', 'ExcludeFocus', 'FocusableActionDetector', 'DefaultSelectionStyle', 'SelectionContainer', 'SelectionArea',
  'Draggable', 'DragTarget', 'LongPressDraggable', 'Dismissible', 'InteractiveViewer', 'ReorderableListView', 'SliverReorderableList',
  'ReorderableDragStartListener', 'ReorderableDelayedDragStartListener', 'NestedScrollView', 'DefaultTextEditingShortcuts', 'Shortcut',
  'View', 'RawView', 'SharedAppData', 'PopScope', 'NavigatorPopHandler', 'ModalBarrier', 'AnimatedModalBarrier', 'Tooltip', 'Placeholder',
  'ErrorWidget', 'SemanticsDebugger', 'PerformanceOverlay', 'CheckedModeBanner', 'Banner', 'AnimatedPhysicalModel', 'AnimatedRotation',
  'AnimatedScale', 'AnimatedSlide', 'AnimatedFractionallySizedBox', 'DecoratedBoxTransition', 'AlignTransition', 'PositionedTransition',
  'RelativePositionedTransition', 'DefaultTransitionDelegate', 'TextFieldTapRegion', 'TapRegion', 'TapRegionSurface', 'KeepAlive',
  'AutomaticKeepAlive', 'IndexedSemantics', 'SliverOverlapAbsorber', 'SliverOverlapInjector', 'SliverPersistentHeader',
  'SliverAppBar', 'SliverFillViewport', 'SliverOpacity', 'SliverIgnorePointer', 'SliverVisibility', 'SliverOffstage', 'DecoratedSliver',
  'SliverMainAxisGroup', 'SliverCrossAxisGroup', 'SliverConstrainedCrossAxis', 'SliverLayoutBuilder', 'SliverPrototypeExtentList',
  'SliverVariedExtentList', 'SliverAnimatedList', 'AnimatedList', 'AnimatedGrid', 'Ink', 'GlacierTheme', 'InkOverrides',
};

/// The widgets the app and its kit define (lib/, packages/glacier/lib/), private ones too: read from their source
/// once, since a widget's type keeps no word of where it was written.
final Set<String> _ours = () {
  final names = <String>{};
  final decl = RegExp(r'^class (\w+)(?:<[^>]*>)? extends (?:StatelessWidget|StatefulWidget|SingleChildRenderObjectWidget|LeafRenderObjectWidget|MultiChildRenderObjectWidget|InheritedWidget|ImplicitlyAnimatedWidget|AnimatedWidget|\w+Widget\b)', multiLine: true);
  for (final root in ['lib', 'packages/glacier/lib']) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in decl.allMatches(f.readAsStringSync())) {
        names.add(m.group(1)!);
      }
    }
  }
  return names;
}();

bool _interesting(String n) => (_ours.contains(n) || !n.startsWith('_')) && !_framework.contains(n) && !n.startsWith('Render');

String _typeName(Widget w) {
  final n = w.runtimeType.toString();
  final lt = n.indexOf('<');
  return lt < 0 ? n : n.substring(0, lt);
}

/// The widget of the app's that made [ro], outermost first, up to the render object above it.
(String?, AppIcon?) _maker(RenderObject ro) {
  final (names, icon) = _makers(ro);
  return (names.isEmpty ? null : names.first, icon);
}

/// Every widget of the app's that made [ro], outermost first, and the icon among them if it is one.
(List<String>, AppIcon?) _makers(RenderObject ro) {
  final creator = ro.debugCreator;
  if (creator is! DebugCreator) return (const [], null);
  final chain = <String>[];
  AppIcon? icon;
  var stopped = false, steps = 0;
  creator.element.visitAncestorElements((a) {
    steps++;
    final w = a.widget;
    if (w is AppIcon) icon = w;
    if (a is RenderObjectElement) stopped = true;
    if (!stopped) {
      final n = _typeName(w);
      if (_interesting(n)) chain.insert(0, n.startsWith('_') ? n.substring(1) : n);
    }
    // An icon's own widget is a few elements up, past the semantics it is wrapped in.
    return !(stopped && (icon != null || steps > 8));
  });
  return (chain, icon);
}

class _Ctx extends PaintingContext {
  _Ctx(this.rec, Rect bounds) : super(ContainerLayer(), bounds);
  final _Recorder rec;

  @override
  Canvas get canvas => rec;

  @override
  void paintChild(RenderObject child, Offset offset) => rec.paintObject(child, offset);

  @override
  // ignore: must_call_super
  void stopRecordingIfNeeded() {}

  @override
  void addLayer(Layer layer) => rec.note('layer:${layer.runtimeType}');

  @override
  void pushLayer(ContainerLayer childLayer, PaintingContextCallback painter, Offset offset, {Rect? childPaintBounds}) {
    rec.save();
    if (childLayer is BackdropFilterLayer) {
      rec.openGroup('blur', null, {'bg': _sigma(childLayer.filter?.toString())});
    } else if (childLayer is ImageFilterLayer) {
      rec.openGroup('filter', null, {'blur': _sigma(childLayer.imageFilter?.toString())});
    } else if (childLayer is ColorFilterLayer) {
      rec.note('colorFilter');
    } else if (childLayer is ShaderMaskLayer) {
      rec.note('shaderMask');
    }
    painter(this, offset);
    rec.restore();
  }

  @override
  ClipRectLayer? pushClipRect(bool needsCompositing, Offset offset, Rect clipRect, PaintingContextCallback painter, {Clip clipBehavior = Clip.hardEdge, ClipRectLayer? oldLayer}) {
    if (clipBehavior == Clip.none) {
      painter(this, offset);
      return oldLayer;
    }
    rec.save();
    rec.clipRect(clipRect.shift(offset));
    painter(this, offset);
    rec.restore();
    return oldLayer;
  }

  @override
  ClipRRectLayer? pushClipRRect(bool needsCompositing, Offset offset, Rect bounds, RRect clipRRect, PaintingContextCallback painter, {Clip clipBehavior = Clip.antiAlias, ClipRRectLayer? oldLayer}) {
    if (clipBehavior == Clip.none) {
      painter(this, offset);
      return oldLayer;
    }
    rec.save();
    rec.clipRRect(clipRRect.shift(offset));
    painter(this, offset);
    rec.restore();
    return oldLayer;
  }

  @override
  ClipRSuperellipseLayer? pushClipRSuperellipse(bool needsCompositing, Offset offset, Rect bounds, RSuperellipse clipRSuperellipse, PaintingContextCallback painter, {Clip clipBehavior = Clip.antiAlias, ClipRSuperellipseLayer? oldLayer}) {
    if (clipBehavior == Clip.none) {
      painter(this, offset);
      return oldLayer;
    }
    rec.save();
    rec.clipRSuperellipse(clipRSuperellipse.shift(offset));
    painter(this, offset);
    rec.restore();
    return oldLayer;
  }

  @override
  ClipPathLayer? pushClipPath(bool needsCompositing, Offset offset, Rect bounds, Path clipPath, PaintingContextCallback painter, {Clip clipBehavior = Clip.antiAlias, ClipPathLayer? oldLayer}) {
    if (clipBehavior == Clip.none) {
      painter(this, offset);
      return oldLayer;
    }
    rec.save();
    rec.clipPathShaped(clipPath.shift(offset), oval: rec.current is RenderClipOval);
    painter(this, offset);
    rec.restore();
    return oldLayer;
  }

  @override
  ColorFilterLayer pushColorFilter(Offset offset, ColorFilter colorFilter, PaintingContextCallback painter, {ColorFilterLayer? oldLayer}) {
    rec.note('colorFilter');
    painter(this, offset);
    return oldLayer ?? ColorFilterLayer();
  }

  @override
  TransformLayer? pushTransform(bool needsCompositing, Offset offset, Matrix4 transform, PaintingContextCallback painter, {TransformLayer? oldLayer}) {
    rec.save();
    rec.translate(offset.dx, offset.dy);
    rec.transform(transform.storage);
    rec.translate(-offset.dx, -offset.dy);
    painter(this, offset);
    rec.restore();
    return oldLayer;
  }

  @override
  OpacityLayer pushOpacity(Offset offset, int alpha, PaintingContextCallback painter, {OpacityLayer? oldLayer}) {
    if (alpha == 0) return oldLayer ?? OpacityLayer();
    rec.save();
    final own = rec.current is RenderOpacity || rec.current is RenderAnimatedOpacity || rec.current is RenderSliverOpacity || rec.current is RenderSliverAnimatedOpacity;
    if (alpha < 255 && !own) rec.openGroup('opacity', null, {'o': _r(alpha / 255)});
    painter(this, offset);
    rec.restore();
    return oldLayer ?? OpacityLayer();
  }
}

double? _sigma(String? s) {
  if (s == null) return null;
  final m = RegExp(r'blur\(([\d.]+)').firstMatch(s);
  return m == null ? null : double.tryParse(m.group(1)!);
}

class _Pending {
  _Pending(this.node, this.picture, this.w, this.h);
  final _N node;
  final ui.Picture picture;
  final int w, h;
}

class _Recorder implements Canvas {
  _Recorder(this.screen, this.top) : clip = screen {
    root = _N('g', screen, {'n': 'screen', 'clip': true});
    open.add(root);
  }

  final Rect screen;
  final RenderBox top;
  late final _N root;
  late _Ctx ctx;
  final List<_N> open = [];
  final List<_Save> saves = [];
  Matrix4 m = Matrix4.identity();
  Rect clip;
  RenderObject? current;
  final List<_Pending> pending = [];
  final Map<String, int> stats = {};

  void note(String what) => stats[what] = (stats[what] ?? 0) + 1;

  // ---- groups ----

  _N openGroup(String name, Rect? bounds, [Map<String, Object?>? p]) {
    final g = _N('g', bounds ?? Rect.zero, {'n': name, ...?p});
    if (bounds == null) g.p['auto'] = true;
    open.last.kids.add(g);
    open.add(g);
    return g;
  }

  void closeTo(int depth) {
    while (open.length > depth) {
      open.removeLast();
    }
  }

  void closeAll() => closeTo(1);

  void add(_N n) {
    if (!n.b.overlaps(clip) && n.b.width > 0 && n.b.height > 0) return;
    if (n.b.width <= 0 && n.b.height <= 0) return;
    open.last.kids.add(n);
  }

  // ---- render objects ----

  void paintObject(RenderObject child, Offset offset) {
    if (child is RenderBox && !child.hasSize) return;
    final savedM = m.clone();
    final savedClip = clip;
    final depth = open.length;
    final saveDepth = saves.length;
    try {
      final abs = child.getTransformTo(top);
      m = abs..multiply(Matrix4.translationValues(-offset.dx, -offset.dy, 0));
    } catch (_) {}
    final (names, icon) = _makers(child);
    final box = child is RenderBox ? MatrixUtils.transformRect(m, offset & child.size) : null;
    if (names.isNotEmpty && box != null && box.overlaps(clip)) openGroup(names.first, box, {if (names.length > 1) 'ns': names});
    final before = current;
    current = child;
    // A see-through widget: Flutter fades it on its own layer as the frame is composited, not as it paints, so the
    // fade is read from the render object itself. Wholly see-through, it is not drawn at all.
    final double? fade = switch (child) {
      RenderOpacity o => o.opacity,
      RenderAnimatedOpacity o => o.opacity.value,
      RenderSliverOpacity o => o.opacity,
      RenderSliverAnimatedOpacity o => o.opacity.value,
      _ => null,
    };
    if (fade != null && fade <= 0.004) {
      current = before;
      closeTo(depth);
      m = savedM;
      clip = savedClip;
      return;
    }
    if (fade != null && fade < 0.996) openGroup('opacity', null, {'o': _r(fade)});
    try {
      if (child is RenderDecoratedBox && box != null && _decorated(child, box, offset)) {
        // drawn as what it is
      } else if (child is RenderExactLines && box != null && child.child is RenderParagraph && !_emojiOnly((child.child! as RenderParagraph).text)) {
        // Glacier's exact line heights paint the text once a line, each through a window of its own; Figma keeps a
        // fractional line height itself, so the text is written once, in the box the lines make.
        _paragraph(child.child! as RenderParagraph, at: box, lineHeight: child.lineHeight);
      } else if (child is RenderCustomPaint && box != null && (child.painter is DrawnIconPainter || child.foregroundPainter is DrawnIconPainter)) {
        _icon(child, box, icon, offset);
      } else {
        child.paint(ctx, offset);
      }
    } finally {
      current = before;
      while (saves.length > saveDepth) {
        saves.removeLast();
      }
      closeTo(depth);
      m = savedM;
      clip = savedClip;
    }
  }

  bool _decorated(RenderDecoratedBox b, Rect box, Offset offset) {
    final node = _decoration(b.decoration, box);
    if (node == null) return false;
    if (b.position == DecorationPosition.background) add(node);
    final kid = b.child;
    if (kid != null) ctx.paintChild(kid, offset);
    if (b.position == DecorationPosition.foreground) add(node);
    return true;
  }

  double get _scale => math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);

  _N? _decoration(Decoration d, Rect box) {
    final s = _scale;
    if (d is BoxDecoration) {
      if (d.image != null) return null;
      final p = <String, Object?>{};
      if (d.color != null) p['fill'] = _hex(d.color!);
      if (d.gradient != null) {
        final g = _gradient(d.gradient!);
        if (g == null) return null;
        p['grad'] = g;
      }
      if (d.shape == BoxShape.circle) p['oval'] = true;
      final radius = d.borderRadius?.resolve(TextDirection.ltr);
      if (radius != null && d.shape != BoxShape.circle) p['r'] = [for (final c in [radius.topLeft, radius.topRight, radius.bottomRight, radius.bottomLeft]) _r(c.x * s)];
      final border = d.border is BorderDirectional ? (d.border! as BorderDirectional) : d.border;
      if (border is Border) {
        _border(p, [border.top, border.right, border.bottom, border.left], s);
      } else if (border is BorderDirectional) {
        _border(p, [border.top, border.end, border.bottom, border.start], s);
      }
      if (d.boxShadow != null && d.boxShadow!.isNotEmpty) p['fx'] = [for (final sh in d.boxShadow!) _shadow(sh, s)];
      if (p.isEmpty) return _N('none', box);
      return _N('r', box, p);
    }
    if (d is ShapeDecoration) {
      if (d.image != null) return null;
      final p = <String, Object?>{};
      if (d.color != null) p['fill'] = _hex(d.color!);
      if (d.gradient != null) {
        final g = _gradient(d.gradient!);
        if (g == null) return null;
        p['grad'] = g;
      }
      final shape = d.shape;
      BorderSide? side;
      if (shape is RoundedRectangleBorder) {
        final r = shape.borderRadius.resolve(TextDirection.ltr);
        p['r'] = [for (final c in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]) _r(c.x * s)];
        side = shape.side;
      } else if (shape is RoundedSuperellipseBorder) {
        final r = shape.borderRadius.resolve(TextDirection.ltr);
        p['r'] = [for (final c in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]) _r(c.x * s)];
        p['smooth'] = 0.6;
        side = shape.side;
      } else if (shape is ContinuousRectangleBorder) {
        final r = shape.borderRadius.resolve(TextDirection.ltr);
        p['r'] = [for (final c in [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]) _r(c.x * s * 0.5)];
        p['smooth'] = 0.6;
        side = shape.side;
      } else if (shape is StadiumBorder) {
        p['r'] = [for (var i = 0; i < 4; i++) _r(math.min(box.width, box.height) / 2)];
        side = shape.side;
      } else if (shape is CircleBorder) {
        p['oval'] = true;
        side = shape.side;
      } else {
        return null;
      }
      if (side != null) _border(p, [side, side, side, side], s);
      if (d.shadows != null && d.shadows!.isNotEmpty) p['fx'] = [for (final sh in d.shadows!) _shadow(sh, s)];
      if (p.isEmpty) return _N('none', box);
      return _N('r', box, p);
    }
    return null;
  }

  void _border(Map<String, Object?> p, List<BorderSide> sides, double s) {
    final live = sides.where((x) => x.style != BorderStyle.none && x.width > 0).toList();
    if (live.isEmpty) return;
    p['stroke'] = _hex(live.first.color);
    p['align'] = live.first.strokeAlign <= -1 ? 'in' : (live.first.strokeAlign >= 1 ? 'out' : 'center');
    final w = [for (final x in sides) x.style == BorderStyle.none ? 0.0 : _r(x.width * s)];
    p['sw'] = w.every((x) => x == w.first) ? w.first : w;
  }

  Map<String, Object?> _shadow(BoxShadow sh, double s) => {
    'c': _hex(sh.color),
    'x': _r(sh.offset.dx * s),
    'y': _r(sh.offset.dy * s),
    'blur': _r(sh.blurRadius * s),
    'spread': _r(sh.spreadRadius * s),
  };

  Map<String, Object?>? _gradient(Gradient g) {
    List<double> stops() => g.stops ?? [for (var i = 0; i < g.colors.length; i++) g.colors.length == 1 ? 0 : i / (g.colors.length - 1)];
    final colors = [for (final c in g.colors) _hex(c)];
    if (g is LinearGradient) {
      final a = g.begin.resolve(TextDirection.ltr), e = g.end.resolve(TextDirection.ltr);
      return {'k': 'linear', 'from': [a.x, a.y], 'to': [e.x, e.y], 'colors': colors, 'stops': stops()};
    }
    if (g is RadialGradient) {
      final c = g.center.resolve(TextDirection.ltr);
      return {'k': 'radial', 'center': [c.x, c.y], 'radius': g.radius, 'colors': colors, 'stops': stops()};
    }
    if (g is SweepGradient) {
      final c = g.center.resolve(TextDirection.ltr);
      return {'k': 'sweep', 'center': [c.x, c.y], 'start': g.startAngle, 'colors': colors, 'stops': stops()};
    }
    return null;
  }

  void _icon(RenderCustomPaint ro, Rect box, AppIcon? icon, Offset offset) {
    for (final painter in [ro.painter, ro.foregroundPainter]) {
      if (painter is! DrawnIconPainter) {
        if (painter != null) {
          // A painter that is not an icon: painted as anything else.
          ro.paint(ctx, offset);
          return;
        }
        continue;
      }
      add(_N('icon', box, {
        if (icon != null) 'name': icon.icon.name,
        'color': _hex(painter.color),
        'sw': painter.strokeWidth,
        'vb': painter.viewBox,
        'strokes': painter.strokes,
        if (painter.washed.isNotEmpty) 'washed': painter.washed,
        if (painter.fills.isNotEmpty) 'fills': painter.fills,
        if (painter.cut.isNotEmpty) 'cut': painter.cut,
        'washA': painter.filled ? 1.0 : (painter.washAlpha ?? iconWash),
        if (painter.evenOdd) 'evenOdd': true,
        if (_mirrored()) 'flip': true,
      }));
    }
    final kid = ro.child;
    if (kid != null) ctx.paintChild(kid, offset);
  }

  bool _mirrored() => m.storage[0] < 0;

  // ---- text ----

  Map<String, Object?> _text(InlineSpan span, TextScaler scaler, {String? obscure}) {
    final buffer = StringBuffer();
    final styles = <String>[];
    final styleIndex = <String, int>{};
    final runs = <List<int>>[];
    void addRun(String text, TextStyle? style) {
      if (text.isEmpty) return;
      final st = style ?? const TextStyle();
      final size = scaler.scale(st.fontSize ?? 14);
      final wght = st.fontVariations?.where((v) => v.axis == 'wght').firstOrNull?.value;
      final color = st.color ?? st.foreground?.color ?? const Color(0xFF000000);
      final key = jsonEncode({
        'f': st.fontFamily ?? '',
        'w': (wght ?? st.fontWeight?.value ?? 400).round(),
        'z': _r(size),
        'c': _hex(color),
        if (st.letterSpacing != null && st.letterSpacing != 0) 'ls': _r(st.letterSpacing!),
        if (st.height != null) 'lh': _r(st.height! * size),
        if (st.fontStyle == FontStyle.italic) 'i': true,
        if (st.decoration != null && st.decoration != TextDecoration.none)
          'd': st.decoration!.contains(TextDecoration.lineThrough) ? 's' : 'u',
        if (st.background != null) 'bg': _hex(st.background!.color),
        if (st.backgroundColor != null) 'bg': _hex(st.backgroundColor!),
      });
      final i = styleIndex.putIfAbsent(key, () {
        styles.add(key);
        return styles.length - 1;
      });
      final start = buffer.length;
      buffer.write(obscure != null ? obscure * text.length : text);
      if (runs.isNotEmpty && runs.last[2] == i && runs.last[1] == start) {
        runs.last[1] = buffer.length;
      } else {
        runs.add([start, buffer.length, i]);
      }
    }

    void walk(InlineSpan s, TextStyle? parent) {
      final style = parent == null ? s.style : (s.style == null ? parent : parent.merge(s.style));
      if (s is TextSpan) {
        if (s.text != null) addRun(s.text!, style);
        for (final c in s.children ?? const <InlineSpan>[]) {
          walk(c, style);
        }
      } else if (s is PlaceholderSpan) {
        addRun('￼', style);
      }
    }

    walk(span, null);
    return {'s': buffer.toString(), 'runs': runs, 'st': [for (final s in styles) jsonDecode(s)]};
  }

  String _align(TextAlign a, TextDirection d) => switch (a) {
    TextAlign.center => 'c',
    TextAlign.right => 'r',
    TextAlign.justify => 'j',
    TextAlign.end => d == TextDirection.ltr ? 'r' : 'l',
    TextAlign.start => d == TextDirection.ltr ? 'l' : 'r',
    TextAlign.left => 'l',
  };

  void _paragraph(RenderParagraph p, {Rect? at, double? lineHeight}) {
    // The box is the paragraph's own place on the screen (or the exact lines' round it), not where the canvas was.
    final abs = at ?? MatrixUtils.transformRect(p.getTransformTo(top), Offset.zero & p.size);
    final text = _text(p.text, p.textScaler);
    if (lineHeight != null) {
      for (final st in text['st']! as List) {
        (st as Map)['lh'] = _r(lineHeight);
      }
    }
    final laid = _lines(p.text, p.textAlign, p.textDirection, p.maxLines, p.overflow == TextOverflow.ellipsis ? '\u2026' : null, p.textScaler,
        !p.softWrap && p.overflow != TextOverflow.ellipsis ? double.infinity : p.constraints.maxWidth, p.strutStyle, p.textWidthBasis, p.textHeightBehavior);
    // A highlight behind some of the words (a mention): Figma's text has none, so it is a box under the text, where
    // the paragraph says those words are.
    final styles = text['st']! as List;
    for (final run in text['runs']! as List) {
      final bg = (styles[(run as List)[2] as int] as Map)['bg'];
      if (bg == null) continue;
      try {
        for (final box in p.getBoxesForSelection(TextSelection(baseOffset: run[0] as int, extentOffset: run[1] as int))) {
          add(_N('r', box.toRect().shift(abs.topLeft), {'fill': bg, 'n': 'highlight'}));
        }
      } catch (_) {}
    }
    add(_N('x', abs, {
      ...text,
      ...?laid,
      'al': _align(p.textAlign, p.textDirection),
      if (p.maxLines != null) 'ml': p.maxLines,
      if (p.overflow == TextOverflow.ellipsis) 'el': true,
      if (!p.softWrap) 'nowrap': true,
    }));
  }

  /// Where the app broke [text] into lines, laid out again as its paragraph lays it out: each line's start and end in
  /// the text, the visible ones only, and whether the last was cut short. Null for a text with widgets in it, which
  /// a painter of our own cannot lay out without their sizes.
  Map<String, Object?>? _lines(InlineSpan text, TextAlign align, TextDirection dir, int? maxLines, String? ellipsis, TextScaler scaler, double maxWidth,
      StrutStyle? strut, TextWidthBasis basis, TextHeightBehavior? heights) {
    final plain = text.toPlainText(includeSemanticsLabels: false);
    if (plain.contains('\uFFFC') || plain.isEmpty) return null;
    final tp = TextPainter(text: text, textAlign: align, textDirection: dir, maxLines: maxLines, ellipsis: ellipsis, textScaler: scaler,
        strutStyle: strut, textWidthBasis: basis, textHeightBehavior: heights);
    try {
      tp.layout(maxWidth: maxWidth.isFinite ? maxWidth : double.infinity);
      final lines = <List<int>>[];
      var i = 0;
      while (i < plain.length && lines.length < 2000) {
        final r = tp.getLineBoundary(TextPosition(offset: i));
        if (r.start < 0 || r.end < r.start) break;
        lines.add([r.start, r.end]);
        if (maxLines != null && lines.length >= maxLines) break;
        var next = math.max(r.end, i + 1);
        if (next < plain.length && plain[next] == '\n') next++;
        while (next < plain.length && tp.getLineBoundary(TextPosition(offset: next)).start == r.start) {
          next++;
        }
        i = next;
      }
      return {'lines': lines, if (tp.didExceedMaxLines && ellipsis != null) 'trunc': true};
    } catch (_) {
      return null;
    } finally {
      tp.dispose();
    }
  }

  bool _emojiOnly(InlineSpan span) {
    final text = span.toPlainText(includeSemanticsLabels: false);
    if (text.isEmpty) return false;
    var any = false;
    for (final r in text.runes) {
      if (r == 0x20 || r == 0xFE0F || r == 0x200D || r == 0x20E3 || r == 0x0A) continue;
      final emoji = r >= 0x1F000 || (r >= 0x2600 && r <= 0x27BF) || (r >= 0x2B00 && r <= 0x2BFF) || (r >= 0x2190 && r <= 0x21FF && false) || r == 0x203C || r == 0x2049 || (r >= 0x2300 && r <= 0x23FF);
      if (!emoji) return false;
      any = true;
    }
    return any;
  }

  void _editable(RenderEditable e) {
    final abs = MatrixUtils.transformRect(e.getTransformTo(top), Offset.zero & e.size);
    final span = e.text;
    if (span == null) return;
    add(_N('x', abs, {
      ..._text(span, e.textScaler, obscure: e.obscureText ? e.obscuringCharacter : null),
      'al': _align(e.textAlign, e.textDirection),
      if (e.maxLines != null) 'ml': e.maxLines,
      'field': true,
    }));
  }

  // ---- what cannot be read back: drawn into a picture of its own ----

  void _raster(Rect local, void Function(Canvas c) draw, String why, {bool trim = false}) {
    note('raster:$why:${current.runtimeType}');
    final g = MatrixUtils.transformRect(m, local).intersect(clip).intersect(screen);
    if (g.isEmpty || g.width < 0.5 || g.height < 0.5) return;
    const ratio = 2.0;
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    c.scale(ratio);
    c.translate(-g.left, -g.top);
    c.transform(m.storage);
    draw(c);
    final node = _N('img', g, {'raster': why});
    add(node);
    pending.add(_Pending(node, r.endRecording(), (g.width * ratio).ceil(), (g.height * ratio).ceil()));
  }

  Future<Map<String, String>> encode(String dir) async {
    final files = <String, String>{};
    for (final p in pending) {
      final image = await p.picture.toImage(math.max(1, p.w), math.max(1, p.h));
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      image.dispose();
      p.picture.dispose();
      final hash = sha1.convert(bytes).toString().substring(0, 16);
      final file = File('$dir/img/$hash.png');
      if (!file.existsSync()) file.writeAsBytesSync(bytes);
      p.node.p['img'] = hash;
      files[hash] = 'img/$hash.png';
    }
    return files;
  }

  // ---- shapes ----

  bool get _quiet => current is RenderParagraph || current is RenderEditable;

  bool _plain(Paint p) => p.shader == null && p.imageFilter == null && p.colorFilter == null && (p.blendMode == BlendMode.srcOver || p.blendMode == BlendMode.src);

  Map<String, Object?> _paintProps(Paint p) {
    final out = <String, Object?>{};
    if (p.style == PaintingStyle.stroke) {
      out['stroke'] = _hex(p.color);
      out['sw'] = _r(p.strokeWidth * _scale);
      out['align'] = 'center';
      if (p.strokeCap != StrokeCap.butt) out['cap'] = p.strokeCap.name;
      if (p.strokeJoin != StrokeJoin.miter) out['join'] = p.strokeJoin.name;
    } else {
      out['fill'] = _hex(p.color);
    }
    final blur = _sigma(p.maskFilter?.toString());
    if (blur != null) out['blur'] = _r(blur * _scale);
    return out;
  }

  bool get _axisAligned => m.storage[1].abs() < 1e-6 && m.storage[4].abs() < 1e-6 && m.storage[0] > 0 && m.storage[5] > 0;

  void _shape(String t, Rect local, Paint paint, [Map<String, Object?>? more]) {
    if (_quiet) return;
    if (!_plain(paint)) {
      _raster(local.inflate(paint.style == PaintingStyle.stroke ? paint.strokeWidth : 0), (c) {
        switch (t) {
          case 'oval':
            c.drawOval(local, paint);
          default:
            c.drawRect(local, paint);
        }
      }, 'shader');
      return;
    }
    if (paint.color.a == 0) return;
    add(_N('r', MatrixUtils.transformRect(m, local), {..._paintProps(paint), if (t == 'oval') 'oval': true, ...?more}));
  }

  @override
  void drawRect(Rect rect, Paint paint) => _shape('rect', rect, paint);

  @override
  void drawRRect(RRect rrect, Paint paint) {
    if (_quiet) return;
    if (!_plain(paint)) {
      _raster(rrect.outerRect.inflate(paint.strokeWidth), (c) => c.drawRRect(rrect, paint), 'shader');
      return;
    }
    final s = _scale;
    _shape('rect', rrect.outerRect, paint, {
      'r': [for (final c in [rrect.tlRadius, rrect.trRadius, rrect.brRadius, rrect.blRadius]) _r(c.x * s)],
    });
  }

  @override
  void drawRSuperellipse(RSuperellipse r, Paint paint) {
    if (_quiet) return;
    final s = _scale;
    _shape('rect', r.outerRect, paint, {
      'r': [for (final c in [r.tlRadius, r.trRadius, r.brRadius, r.blRadius]) _r(c.x * s)],
      'smooth': 0.6,
    });
  }

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) {
    if (_quiet) return;
    final w = (outer.width - inner.width) / 2, h = (outer.height - inner.height) / 2;
    final top = inner.top - outer.top, left = inner.left - outer.left;
    if (_plain(paint) && paint.style == PaintingStyle.fill && (w - left).abs() < 0.01 && (h - top).abs() < 0.01 && (w - h).abs() < 0.01) {
      final s = _scale;
      add(_N('r', MatrixUtils.transformRect(m, outer.outerRect), {
        'stroke': _hex(paint.color),
        'sw': _r(w * s),
        'align': 'in',
        'r': [for (final c in [outer.tlRadius, outer.trRadius, outer.brRadius, outer.blRadius]) _r(c.x * s)],
      }));
      return;
    }
    _raster(outer.outerRect, (c) => c.drawDRRect(outer, inner, paint), 'drrect');
  }

  @override
  void drawOval(Rect rect, Paint paint) => _shape('oval', rect, paint);

  @override
  void drawCircle(Offset c, double radius, Paint paint) => _shape('oval', Rect.fromCircle(center: c, radius: radius), paint);

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    if (_quiet) return;
    final path = Path()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy);
    final stroke = Paint()
      ..color = paint.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = paint.strokeWidth == 0 ? 1 : paint.strokeWidth
      ..strokeCap = paint.strokeCap
      ..shader = paint.shader;
    drawPath(path, stroke);
  }

  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter, Paint paint) {
    final path = Path();
    if (useCenter) path.moveTo(rect.center.dx, rect.center.dy);
    path.arcTo(rect, startAngle, sweepAngle, !useCenter);
    if (useCenter) path.close();
    drawPath(path, paint);
  }

  @override
  void drawPath(Path path, Paint paint) {
    if (_quiet) return;
    final bounds = path.getBounds();
    if (!_plain(paint)) {
      _raster(bounds.inflate(paint.strokeWidth + 2), (c) => c.drawPath(path, paint), 'shader');
      return;
    }
    if (paint.color.a == 0) return;
    final d = _pathData(path);
    if (d == null) return;
    final g = MatrixUtils.transformRect(m, bounds);
    add(_N('p', g, {
      'd': d,
      ..._paintProps(paint),
      if (path.fillType == PathFillType.evenOdd) 'evenOdd': true,
    }));
  }

  /// [path] as an SVG path in screen units, read back by walking along it: the canvas keeps no list of its
  /// curves, so they come back as short lines, half a unit apart.
  String? _pathData(Path path) {
    final b = StringBuffer();
    var points = 0;
    for (final metric in path.computeMetrics()) {
      final len = metric.length;
      if (len <= 0) continue;
      final steps = math.max(2, math.min(1200, (len / 0.5).ceil()));
      for (var i = 0; i <= steps; i++) {
        final t = metric.getTangentForOffset(len * i / steps);
        if (t == null) continue;
        final p = MatrixUtils.transformPoint(m, t.position);
        b.write(i == 0 ? 'M' : 'L');
        b.write('${_r(p.dx)} ${_r(p.dy)}');
        points++;
      }
      if (metric.isClosed) b.write('Z');
    }
    return points < 2 ? null : b.toString();
  }

  @override
  void drawShadow(Path path, Color color, double elevation, bool transparentOccluder) {
    if (_quiet || elevation <= 0) return;
    add(_N('shadow', MatrixUtils.transformRect(m, path.getBounds()), {'c': _hex(color), 'elev': _r(elevation)}));
  }

  @override
  void drawPaint(Paint paint) {
    if (_quiet) return;
    final local = getLocalClipBounds();
    _shape('rect', local, paint);
  }

  @override
  void drawColor(Color color, BlendMode blendMode) => drawPaint(Paint()..color = color..blendMode = blendMode);

  @override
  void drawImage(ui.Image image, Offset offset, Paint paint) {
    if (_quiet) return;
    _raster(offset & Size(image.width.toDouble(), image.height.toDouble()), (c) => c.drawImage(image, offset, paint), 'image');
  }

  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) {
    if (_quiet) return;
    _raster(dst, (c) => c.drawImageRect(image, src, dst, paint), 'image');
  }

  @override
  void drawImageNine(ui.Image image, Rect center, Rect dst, Paint paint) {
    if (_quiet) return;
    _raster(dst, (c) => c.drawImageNine(image, center, dst, paint), 'image');
  }

  @override
  void drawPicture(ui.Picture picture) => _raster(getLocalClipBounds(), (c) => c.drawPicture(picture), 'picture');

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    final cur = current;
    if (cur is RenderParagraph && _emojiOnly(cur.text)) {
      // Emoji alone (a reaction, a big emoji): Figma draws its own emoji, not the app's, and some not in colour at
      // all, so these are kept as the app's own picture of them.
      _raster(offset & Size(paragraph.width.isFinite ? math.max(paragraph.width, paragraph.longestLine) : paragraph.longestLine, paragraph.height), (c) => c.drawParagraph(paragraph, offset), 'emoji', trim: true);
      return;
    }
    if (cur is RenderParagraph) {
      _paragraph(cur);
      return;
    }
    if (cur is RenderEditable) {
      _editable(cur);
      return;
    }
    _raster((offset & Size(math.max(paragraph.width, paragraph.longestLine), paragraph.height)).inflate(2), (c) => c.drawParagraph(paragraph, offset), 'text');
  }

  @override
  void drawPoints(ui.PointMode pointMode, List<Offset> points, Paint paint) {
    if (_quiet || points.isEmpty) return;
    var r = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    _raster(r.inflate(paint.strokeWidth + 1), (c) => c.drawPoints(pointMode, points, paint), 'points');
  }

  @override
  void drawRawPoints(ui.PointMode pointMode, Float32List points, Paint paint) {
    if (_quiet) return;
    _raster(getLocalClipBounds(), (c) => c.drawRawPoints(pointMode, points, paint), 'points');
  }

  @override
  void drawVertices(ui.Vertices vertices, BlendMode blendMode, Paint paint) {
    if (_quiet) return;
    _raster(getLocalClipBounds(), (c) => c.drawVertices(vertices, blendMode, paint), 'vertices');
  }

  @override
  void drawAtlas(ui.Image atlas, List<RSTransform> transforms, List<Rect> rects, List<Color>? colors, BlendMode? blendMode, Rect? cullRect, Paint paint) {
    if (_quiet) return;
    _raster(cullRect ?? getLocalClipBounds(), (c) => c.drawAtlas(atlas, transforms, rects, colors, blendMode, cullRect, paint), 'atlas');
  }

  @override
  void drawRawAtlas(ui.Image atlas, Float32List rstTransforms, Float32List rects, Int32List? colors, BlendMode? blendMode, Rect? cullRect, Paint paint) {
    if (_quiet) return;
    _raster(cullRect ?? getLocalClipBounds(), (c) => c.drawRawAtlas(atlas, rstTransforms, rects, colors, blendMode, cullRect, paint), 'atlas');
  }

  // ---- state ----

  @override
  void save() => saves.add(_Save(m.clone(), clip, open.length));

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    save();
    if (paint.color.a < 1) {
      openGroup('opacity', null, {'o': _r(paint.color.a)});
    }
    if (paint.blendMode != BlendMode.srcOver || paint.imageFilter != null || paint.colorFilter != null) note('saveLayer:effect:${current.runtimeType}');
  }

  @override
  void restore() {
    if (saves.isEmpty) return;
    final s = saves.removeLast();
    m = s.m;
    clip = s.clip;
    closeTo(math.max(s.depth, 1));
  }

  @override
  void restoreToCount(int count) {
    while (saves.length >= count && saves.isNotEmpty) {
      restore();
    }
  }

  @override
  int getSaveCount() => saves.length + 1;

  @override
  void translate(double dx, double dy) => m.multiply(Matrix4.translationValues(dx, dy, 0));

  @override
  void scale(double sx, [double? sy]) => m.multiply(Matrix4.diagonal3Values(sx, sy ?? sx, 1));

  @override
  void rotate(double radians) => m.multiply(Matrix4.rotationZ(radians));

  @override
  void skew(double sx, double sy) => m.multiply(Matrix4.skew(sx, sy));

  @override
  void transform(Float64List matrix4) => m.multiply(Matrix4.fromFloat64List(matrix4));

  @override
  Float64List getTransform() => Float64List.fromList(m.storage);

  void _clipTo(Rect global, Map<String, Object?> p) {
    final r = global.intersect(clip);
    clip = r.isEmpty ? Rect.zero : r;
    openGroup('clip', global, {'clip': true, ...p});
  }

  @override
  void clipRect(Rect rect, {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true}) {
    if (clipOp == ui.ClipOp.difference) return note('clip:difference');
    _clipTo(MatrixUtils.transformRect(m, rect), const {});
  }

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) {
    final s = _scale;
    _clipTo(MatrixUtils.transformRect(m, rrect.outerRect), {
      'r': [for (final c in [rrect.tlRadius, rrect.trRadius, rrect.brRadius, rrect.blRadius]) _r(c.x * s)],
    });
  }

  @override
  void clipRSuperellipse(RSuperellipse r, {bool doAntiAlias = true}) {
    final s = _scale;
    _clipTo(MatrixUtils.transformRect(m, r.outerRect), {
      'r': [for (final c in [r.tlRadius, r.trRadius, r.brRadius, r.blRadius]) _r(c.x * s)],
      'smooth': 0.6,
    });
  }

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) => clipPathShaped(path);

  void clipPathShaped(Path path, {bool oval = false}) {
    final b = MatrixUtils.transformRect(m, path.getBounds());
    if (!oval) note('clip:path:${current.runtimeType}');
    _clipTo(b, oval ? {'oval': true} : {'path': true});
  }

  @override
  Rect getLocalClipBounds() {
    final inv = Matrix4.tryInvert(m);
    return inv == null ? clip : MatrixUtils.transformRect(inv, clip);
  }

  @override
  Rect getDestinationClipBounds() => clip;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    note('canvas:${invocation.memberName}');
    return null;
  }

  // Paragraphs are recognised by the render object painting them.
  void paragraphOf(RenderParagraph p) => _paragraph(p);
  bool get axisAligned => _axisAligned;
}
