// Draws each candidate profile frame (profileFrames, lib/ui/name_tag_profile_frames.dart) for the picker page
// (tool/profile_frames/site):
//
//   flutter test tool/profile_frames/render_test.dart
//
// Each picture is a profile card (a face as the app draws one with no picture, a name and lines for its words), the
// frame's back behind it and its front over it, on the page's dark ground and on its light one. A frame's whole loop
// (plateLoop) is drawn in frames 125 ms apart and kept as an animated WebP that repeats without a jump, every frame a
// key frame (tool/nameplates/render_test.dart says why). Written to build/profile_frames/img/<id>.<dark|light>.<hash>.webp (1.5x), with
// build/profile_frames/frames.json listing them. AVATAR_FRAMES=id,id draws only those.
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/accent.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/kit/settings_css.dart';
import 'package:ghost_messaging/looks.dart';
import 'package:ghost_messaging/main.dart' show InkOverrides, ghostTypography;
import 'package:ghost_messaging/ui/name_tags.dart';
import 'package:ghost_messaging/ui/profile_card.dart' show ProfileFace;
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/text_scale.dart';
import 'package:glacier/glacier.dart';

const _out = 'build/profile_frames';
const _cardW = 220.0, _cardH = 300.0;
final _frames = int.parse(Platform.environment['AVATAR_COUNT'] ?? '80');
final _ratio = double.parse(Platform.environment['AVATAR_RATIO'] ?? '1.5');

Future<void> _fonts() async {
  Future<void> family(String name, String file) async {
    final loader = FontLoader(name)..addFont(File(file).readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
    await loader.load();
  }

  await family('Inter Variable', 'assets/fonts/InterVariable-latin.ttf');
  await family('Arimo', 'assets/fonts/ArimoVariable.ttf');
}

String _hash(List<int> bytes) {
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

/// A profile card in [frame] at the moment [t].
class _Framed extends StatelessWidget {
  const _Framed(this.frame, this.t, this.shader);
  final ProfileFrame frame;
  final double? t;
  final ui.FragmentShader? shader;

  static Size get size => const Size(_cardW * (1 + 2 * ProfileFramePainter.reach), _cardH + _cardW * 2 * ProfileFramePainter.reach);

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final m = _cardW * ProfileFramePainter.reach;
    return SizedBox.fromSize(
      size: size,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: ProfileFramePainter(frame, behind: true, t: t, shader: shader))),
        Positioned(
          left: m,
          top: m,
          width: _cardW,
          height: _cardH,
          child: Container(
            decoration: BoxDecoration(color: tk.color('app-paper'), borderRadius: BorderRadius.circular(_cardW * 0.07), border: Border.all(color: tk.color('app-rule'))),
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const ProfileFace(name: 'Maya Chen', size: 64),
              const SizedBox(height: 12),
              Text('Maya Chen', style: pageText(tk, 17, weight: 'bold', color: tk.color('app-ink'))),
              Text('@maya', style: pageText(tk, 13, color: tk.color('app-ink-3'))),
              const SizedBox(height: 14),
              for (final w in [0.9, 0.7, 0.8])
                Container(margin: const EdgeInsets.only(bottom: 8), width: (_cardW - 36) * w, height: 9, decoration: BoxDecoration(color: tk.color('app-paper-3'), borderRadius: BorderRadius.circular(5))),
            ]),
          ),
        ),
        Positioned.fill(child: CustomPaint(painter: ProfileFramePainter(frame, behind: false, t: t, shader: shader))),
      ]),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  // AVATAR_SHEET=1: every frame still on one dark sheet (build/profile_frames/sheet.png), to look over them quickly.
  testWidgets('a sheet of them all', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    final accents = (await tester.runAsync(AccentSheets.load))!;
    installSettingsStyles(accents.base);
    final pick = Platform.environment['AVATAR_FRAMES']?.split(',').toSet();
    final list = [for (final f in profileFrames) if (pick == null || pick.contains(f.id)) f];
    final scale = double.tryParse(Platform.environment['AVATAR_SCALE'] ?? '') ?? 1;
    final cols = math.min(6, list.length);
    final side = _Framed.size.width, tall = _Framed.size.height;
    final rows = (list.length / cols).ceil();
    tester.view.physicalSize = Size(cols * (side + 20) * scale, rows * (tall + 40) * scale);
    tester.view.devicePixelRatio = scale;
    addTearDown(tester.view.reset);
    final state = AppState()..setTheme('dark');
    final program = (await tester.runAsync(() => ui.FragmentProgram.fromAsset('shaders/plates/plate.frag')))!;
    final at = double.tryParse(Platform.environment['AVATAR_T'] ?? '');
    final shaders = [for (final _ in list) program.fragmentShader()];
    await tester.pumpWidget(WidgetsApp(
      color: const Color(0xFF4F5BD5),
      debugShowCheckedModeBanner: false,
      pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
      home: RepaintBoundary(
        key: const ValueKey('sheet'),
        child: AppScope(
          state: state,
          child: GlacierTheme(
            sheet: accents.of(state),
            attrs: ghostAttrs(state, 'mobile'),
            typography: ghostTypography('noto'),
            child: InkOverrides(
              child: Container(
                color: const Color(0xFF15131C),
                child: Wrap(children: [
                  for (final (i, f) in list.indexed)
                    SizedBox(
                      width: side + 20,
                      height: tall + 40,
                      child: Column(children: [
                        _Framed(f, at, shaders[i]),
                        Text('${profileFrames.indexOf(f) + 1} ${f.id}', style: const TextStyle(fontFamily: 'Inter Variable', fontSize: 13, color: Color(0xFFDDDDDD))),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    final bytes = (await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('sheet'))).toImage(pixelRatio: scale);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    }))!;
    Directory(_out).createSync(recursive: true);
    File('$_out/sheet.png').writeAsBytesSync(bytes);
  }, skip: Platform.environment['AVATAR_SHEET'] == null);

  testWidgets('draw the profile frames', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    final accents = (await tester.runAsync(AccentSheets.load))!;
    installSettingsStyles(accents.base);
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final program = (await tester.runAsync(() => ui.FragmentProgram.fromAsset('shaders/plates/plate.frag')))!;
    const shot = ValueKey('shot');
    final only = Platform.environment['AVATAR_FRAMES']?.split(',').toSet();

    // Two grounds, the page's dark and light, each with the face as that theme draws it. On a solid ground every frame
    // encodes lossily; a clear one keeps its edges exact and is three times the size.
    final grounds = {'dark': (const Color(0xFF0E0D13), AppState()..setTheme('dark')), 'light': (const Color(0xFFF4F3F8), AppState()..setTheme('light'))};

    Future<void> pump(ProfileFrame f, double? t, ui.FragmentShader sh, Color ground, AppState state) async {
      await tester.pumpWidget(WidgetsApp(
        color: const Color(0xFF4F5BD5),
        debugShowCheckedModeBanner: false,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) => PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        home: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: shot,
            child: ColoredBox(
              color: ground,
              child: AppScope(
                state: state,
                child: GlacierTheme(
                  sheet: accents.of(state),
                  attrs: ghostAttrs(state, 'mobile'),
                  typography: ghostTypography('noto'),
                  child: InkOverrides(child: AppTextScale(child: _Framed(f, t, sh))),
                ),
              ),
            ),
          ),
        ),
      ));
    }

    Future<Uint8List> png() async => (await tester.runAsync(() async {
          final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage(pixelRatio: _ratio);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return data!.buffer.asUint8List();
        }))!;

    final dir = Directory('$_out/img')..createSync(recursive: true);
    final seen = <String>{};
    final lines = <String>[];
    final sh = program.fragmentShader();
    final last = <String, dynamic>{
      for (final e in (File('$_out/frames.json').existsSync() ? jsonDecode(File('$_out/frames.json').readAsStringSync()) as List : const []))
        (e as Map<String, dynamic>)['id'] as String: e,
    };
    for (final f in profileFrames) {
      expect(seen.add(f.id), isTrue, reason: '${f.id} is there twice');
      final entry = <String, dynamic>{'id': f.id, 'name': f.name, 'approach': f.approach, 'wings': f.moonfae ? 'Moonfae' : 'Prismatic'};
      if (only != null && !only.contains(f.id) && last[f.id] != null) {
        // Kept as it was drawn last.
        lines.add(jsonEncode({...last[f.id] as Map<String, dynamic>, ...entry}));
        continue;
      }
      for (final x in dir.listSync().whereType<File>()) {
        if (x.uri.pathSegments.last.startsWith('${f.id}.')) x.deleteSync();
      }
      for (final MapEntry(key: name, value: (ground, state)) in grounds.entries) {
        await pump(f, null, sh, ground, state);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: f.id);
        final still = await png();
        final frames = Directory.systemTemp.createTempSync('profile-${f.id}-');
        String frame(int i) => '${frames.path}/${i.toString().padLeft(3, '0')}.png';
        for (var i = 0; i < _frames; i++) {
          await pump(f, i * plateLoop / _frames, sh, ground, state);
          await tester.pump(const Duration(milliseconds: 16));
          File(frame(i)).writeAsBytesSync(await png());
        }
        expect(tester.takeException(), isNull, reason: '${f.id} moving');
        final webp = '${frames.path}/out.webp';
        final made = await tester.runAsync(() => Process.run('img2webp', ['-loop', '0', '-lossy', '-q', Platform.environment['AVATAR_Q'] ?? '80', '-kmax', Platform.environment['AVATAR_KMAX'] ?? '1', '-m', '4', '-d', '${(plateLoop * 1000 / _frames).round()}', ...List.generate(_frames, frame), '-o', webp]));
        expect(made!.exitCode, 0, reason: '${f.id}: ${made.stderr}');
        final bytes = File(webp).readAsBytesSync();
        frames.deleteSync(recursive: true);
        final stillName = '${f.id}.$name.${_hash(still)}.png', movingName = '${f.id}.$name.${_hash(bytes)}.webp';
        File('${dir.path}/$stillName').writeAsBytesSync(still);
        File('${dir.path}/$movingName').writeAsBytesSync(bytes);
        print('${f.id} $name: ${(bytes.length / 1024).round()} KB');
        entry['still_$name'] = 'img/$stillName';
        entry['img_$name'] = 'img/$movingName';
      }
      lines.add(jsonEncode(entry));
    }
    for (final x in dir.listSync().whereType<File>()) {
      if (!seen.contains(x.uri.pathSegments.last.split('.').first)) x.deleteSync();
    }
    File('$_out/frames.json').writeAsStringSync('[\n${lines.join(',\n')}\n]\n');
    print('$_out/frames.json: ${lines.length} frames');
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 60)), skip: Platform.environment['AVATAR_SHEET'] != null);
}
