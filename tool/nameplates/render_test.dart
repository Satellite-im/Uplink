// Draws each candidate nameplate (tool/nameplates/candidates.dart) for the picker page (tool/nameplates/site):
//
//   flutter test tool/nameplates/render_test.dart
//
// Each picture is the app's own drawing, dark over light: a chat's first line as lib/ui/flat_line.dart lays it out
// (a face, the name on its plate, the time, the words under it), then a short name and a long one. Written to
// build/nameplates/img/<id>.<hash>.png (2x), with build/nameplates/plates.json listing them: each plate's name, its
// tier, how much wider and taller the name's row is than with a plain name, and its picture.
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/kit/settings_type.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/name_tags.dart';
import 'package:ghost_messaging/ui/text_scale.dart';
import 'package:glacier/glacier.dart';

import 'candidates.dart';

const _out = 'build/nameplates';
const _width = 340.0;

/// The close-up's width: wider than the chat's, so a plate that leaves room for a trail still shows the whole name.
const _bigWidth = 440.0;

Future<void> _fonts() async {
  Future<void> family(String name, String file) async {
    final loader = FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await loader.load();
  }

  await family('Inter Variable', 'assets/fonts/InterVariable-latin.ttf');
  await family('JetBrains Mono Variable', 'assets/fonts/JetBrainsMonoVariable-latin.ttf');
  await family('Arimo', 'assets/fonts/ArimoVariable.ttf');
  await family('Ghost Emoji Noto', 'assets/emoji/NotoColor.ttf');
}

/// A short stable name for [bytes] (FNV-1a), so a picture that changed has a new address.
String _hash(List<int> bytes) {
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// One theme's half of the picture: a chat's first line, then a short name and a long one. [plate] null draws the
/// name plain, to measure against.
class _Specimen extends StatelessWidget {
  const _Specimen(this.plate);
  final NameplateStyle? plate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final nameStyle = pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'));
    Widget name(String who, {Key? key}) => plate == null ? Text(who, key: key, maxLines: 1, overflow: TextOverflow.ellipsis, style: nameStyle) : NameTag(who, key: key, plate: plate, style: nameStyle);
    return Container(
      width: _width,
      color: t.color('app-paper'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: t.color('app-paper-3'), shape: BoxShape.circle),
            child: Text('M', style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink-2'))),
          ),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(key: const ValueKey('name-row'), crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Flexible(child: name('Maya Chen', key: const ValueKey('name'))),
                  SizedBox(width: t.space(2)),
                  Text('12:41', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                ]),
              ),
              Text('Anyone up for a round tonight?', style: pageText(t, t.fontSize('md'), color: t.color('app-ink'))),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          name('Jo'),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: _width - 28), child: name('xX_GalacticWanderer_Xx')),
        ]),
      ]),
    );
  }
}

/// A plate drawn large on the dark page, to see its piece's detail: the name short, so the piece is much of it.
class _CloseUp extends StatelessWidget {
  const _CloseUp(this.plate);
  final NameplateStyle plate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: _bigWidth,
      color: t.color('app-paper'),
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 40),
      child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: NameTag('Nova', plate: plate, style: pageText(t, 40, weight: 'semibold', color: t.color('app-ink')))),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  testWidgets('draw the candidates', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    final accents = (await tester.runAsync(AccentSheets.load))!;
    installSettingsStyles(accents.base);
    tester.view.physicalSize = const Size(_bigWidth * 2, 1200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final themes = [AppState()..setTheme('dark'), AppState()..setTheme('light')];
    const shot = ValueKey('shot');

    Widget themed(AppState state, Widget child) => AppScope(
          state: state,
          child: GlacierTheme(
            sheet: accents.of(state),
            attrs: ghostAttrs(state, 'mobile'),
            typography: ghostTypography('noto'),
            child: InkOverrides(child: AppTextScale(child: child)),
          ),
        );

    Future<void> pump(NameplateStyle? plate, Object key, {bool big = false}) async {
      await tester.pumpWidget(WidgetsApp(
        key: ValueKey(key),
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        home: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(key: shot, child: big ? themed(themes.first, _CloseUp(plate!)) : Column(mainAxisSize: MainAxisSize.min, children: [for (final s in themes) themed(s, _Specimen(plate))])),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 60));
    }

    // The plates' shader, loaded before the first picture of a moving plate.
    NameTag.debugTime = 0;
    addTearDown(() => NameTag.debugTime = null);
    await pump(candidates.firstWhere((c) => c.plate.shader != null, orElse: () => candidates.first).plate, 'warm');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    // A plain name first: what each plate's row is measured against.
    await pump(null, 'plain');
    final plain = tester.getSize(find.byKey(const ValueKey('name')).first);
    final plainRow = tester.getSize(find.byKey(const ValueKey('name-row')).first);

    final dir = Directory('$_out/img')..createSync(recursive: true);
    final seen = <String>{};
    final lines = <String>[];
    for (final c in candidates) {
      expect(seen.add(c.plate.id), isTrue, reason: '${c.plate.id} is there twice');
      await pump(c.plate, c.plate.id);
      expect(tester.takeException(), isNull, reason: c.plate.id);
      final size = tester.getSize(find.byKey(const ValueKey('name')).first);
      final row = tester.getSize(find.byKey(const ValueKey('name-row')).first);
      Future<({int w, int h, Uint8List bytes})> grab() async => (await tester.runAsync(() async {
            final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final out = (w: image.width, h: image.height, bytes: data!.buffer.asUint8List());
            image.dispose();
            return out;
          }))!;
      // The plate's pixels as they are drawn, to tell two moments of a moving plate apart.
      Future<Uint8List> raw() async => (await tester.runAsync(() async {
            final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
            image.dispose();
            return data!.buffer.asUint8List();
          }))!;
      // A still plate's picture; a moving plate's whole loop (plateLoop) in frames 80 ms apart, as an animated WebP
      // that repeats without a jump.
      Future<({int w, int h, Uint8List bytes, String ext})> shoot(String what) async {
        final png = await grab();
        if (!c.plate.moves || c.still) return (w: png.w, h: png.h, bytes: png.bytes, ext: 'png');
        final count = (plateLoop / 0.08).round();
        final frames = Directory.systemTemp.createTempSync('plate-${c.plate.id}-$what-');
        String frame(int i) => '${frames.path}/${i.toString().padLeft(3, '0')}.png';
        late Uint8List first;
        for (var i = 0; i < count; i++) {
          NameTag.debugTime = i * plateLoop / count;
          await tester.pump(const Duration(milliseconds: 16));
          if (i == 0) first = await raw();
          File(frame(i)).writeAsBytesSync((await grab()).bytes);
        }
        // Whatever moves on it has come round by plateLoop: the plate then is the plate at its start, so the loop
        // repeats without a jump (a channel may be a step or two off where the shader's sums round differently).
        NameTag.debugTime = plateLoop;
        await tester.pump(const Duration(milliseconds: 16));
        final round = await raw();
        var off = 0, most = 0;
        for (var i = 0; i < first.length; i++) {
          final d = (first[i] - round[i]).abs();
          if (d > 2) off++;
          if (d > most) most = d;
        }
        print('${c.plate.id} $what: after one loop, ${off} channels more than 2 off (most $most)');
        expect(off, lessThan(first.length ~/ 10000), reason: '${c.plate.id} is not where it began after plateLoop');
        NameTag.debugTime = 0;
        await tester.pump(const Duration(milliseconds: 16));
        final webp = '${frames.path}/out.webp';
        // Every frame a key frame (-kmax 1), drawn whole from its own picture: frames encoded as changes from the one
        // before drift from the plate a little more each frame, so the first frame, drawn whole, jumped from the last
        // (twice the pixels visibly changed of any other step). Whole frames make the step back to the first like any
        // other.
        final made = await tester.runAsync(() => Process.run('img2webp', ['-loop', '0', '-lossy', '-q', what == 'big' ? '97' : '88', '-kmax', '1', '-m', '4', '-d', '80', ...List.generate(count, frame), '-o', webp]));
        expect(made!.exitCode, 0, reason: '${c.plate.id}: ${made.stderr}');
        final bytes = File(webp).readAsBytesSync();
        final keep = Platform.environment['NAMEPLATE_FRAMES'];
        if (keep != null) {
          frames.renameSync('$keep/${c.plate.id}-$what');
        } else {
          frames.deleteSync(recursive: true);
        }
        return (w: png.w, h: png.h, bytes: bytes, ext: 'webp');
      }

      final png = await shoot('chat');
      final bytes = png.bytes, ext = png.ext;
      final file = '${c.plate.id}.${_hash(bytes)}.$ext';
      // An older picture of this plate gives way to the new one.
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith('${c.plate.id}.') && name != file && name.split('.').length == 3) f.deleteSync();
      }
      final target = File('${dir.path}/$file');
      if (!target.existsSync()) target.writeAsBytesSync(bytes);
      // The plate large, to see its piece's detail.
      await pump(c.plate, '${c.plate.id}-big', big: true);
      expect(tester.takeException(), isNull, reason: '${c.plate.id} large');
      final big = await shoot('big');
      final bigFile = '${c.plate.id}.big.${_hash(big.bytes)}.${big.ext}';
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (name.startsWith('${c.plate.id}.big.') && name != bigFile) f.deleteSync();
      }
      final bigTarget = File('${dir.path}/$bigFile');
      if (!bigTarget.existsSync()) bigTarget.writeAsBytesSync(big.bytes);
      lines.add(jsonEncode({
        'id': c.plate.id,
        'name': c.name,
        'tier': c.tier,
        if (c.group.isNotEmpty) 'group': c.group,
        if (c.parts.isNotEmpty) 'parts': c.parts,
        if (c.plate.moves && !c.still) 'moving': true,
        'dw': (size.width - plain.width).round(),
        'dh': (row.height - plainRow.height).round(),
        'img': 'img/$file',
        'w': png.w ~/ 2,
        'h': png.h ~/ 2,
        'big': 'img/$bigFile',
        'bw': big.w ~/ 2,
        'bh': big.h ~/ 2,
      }));
    }
    // Pictures of plates no longer offered go.
    for (final f in dir.listSync().whereType<File>()) {
      if (!seen.contains(f.uri.pathSegments.last.split('.').first)) f.deleteSync();
    }
    File('$_out/plates.json').writeAsStringSync('[\n${lines.join(',\n')}\n]\n');
    print('$_out/plates.json: ${lines.length} plates');
    await tester.pumpWidget(const SizedBox());
    // A moving plate's whole loop takes a while to draw and encode; many of them more than the usual ten minutes.
  }, timeout: const Timeout(Duration(minutes: 45)));
}
