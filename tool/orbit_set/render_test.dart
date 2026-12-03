// Draws the Orbit set for its page (tool/orbit_set/site): the Orbit avatar frames, the nameplates made to match them
// (orbitPlates, lib/ui/name_tag_profile_frames.dart) and both pieces at the five levels they would be sold at:
//
//   flutter test tool/orbit_set/render_test.dart
//
// A frame is drawn round a face as the app draws one with no picture; a plate round a name, on the page's dark ground
// and on its light one. A frame's whole loop
// (plateLoop) is drawn in frames 125 ms apart and kept as an animated WebP that repeats without a jump, every frame a
// key frame (tool/nameplates/render_test.dart says why). Written to build/orbit_set/img/<id>.<dark|light>.<hash>.webp (1.5x), with
// build/orbit_set/frames.json listing them. AVATAR_FRAMES=id,id draws only those.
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
import 'package:ghost_messaging/ui/text_scale.dart';
import 'package:glacier/glacier.dart';

const _out = 'build/orbit_set';
const _face = 120.0;
const _plateW = 250.0, _plateH = 54.0;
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

/// One thing on the page: a frame round a face or a plate round a name.
class _Piece {
  _Piece(this.id, this.name, this.approach, this.group, {this.frame, this.plate, this.wings = 'Prismatic', this.matches});
  final String id, name, approach, group, wings;
  final AvatarFrame? frame;
  final ProfileFrame? plate;
  final String? matches;
}

class _Drawn extends StatelessWidget {
  const _Drawn(this.p, this.t, this.shader);
  final _Piece p;
  final double? t;
  final ui.FragmentShader? shader;

  @override
  Widget build(BuildContext context) {
    final f = p.frame;
    if (f != null) {
      final side = _face * AvatarFramePainter.box;
      return SizedBox.square(
        dimension: side,
        child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CustomPaint(painter: AvatarFramePainter(f, behind: true, t: t, shader: shader))),
          const ProfileFace(name: 'Maya Chen', size: _face),
          Positioned.fill(child: CustomPaint(painter: AvatarFramePainter(f, behind: false, t: t, shader: shader))),
        ]),
      );
    }
    final m = _plateW * ProfileFramePainter.reach;
    return SizedBox(
      width: _plateW + 2 * m,
      height: _plateH + 2 * m,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: ProfileFramePainter(p.plate!, behind: true, t: t, shader: shader))),
        Positioned.fill(child: CustomPaint(painter: ProfileFramePainter(p.plate!, behind: false, t: t, shader: shader))),
        Positioned(
          left: m,
          top: m,
          width: _plateW,
          height: _plateH,
          child: const Center(
            child: Text('MAYA CHEN', style: TextStyle(fontFamily: 'Inter Variable', fontSize: 19, fontWeight: FontWeight.w800, fontStyle: FontStyle.italic, letterSpacing: 1.2, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xB3120A1E), blurRadius: 3, offset: Offset(0, 1))])),
          ),
        ),
      ]),
    );
  }
}

List<_Piece> _pieces() {
  final byId = {for (final f in avatarFrames) f.id: f};
  return [
    for (final (id, plate) in orbitPlates) ...[
      _Piece(id, byId[id]!.name, byId[id]!.approach, 'frame', frame: byId[id]),
      _Piece(plate.id, plate.name, plate.approach, 'plate', plate: plate, matches: byId[id]!.name),
    ],
    for (final f in orbitFrameLadder()) _Piece(f.id, f.name, f.approach, 'listing', frame: f, wings: f.moonfae ? 'Moonfae' : 'Prismatic'),
    for (final p in orbitPlateLadder()) _Piece(p.id, p.name, p.approach, 'listing', plate: p, wings: p.moonfae ? 'Moonfae' : 'Prismatic'),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  testWidgets('draw the orbit set', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    final accents = (await tester.runAsync(AccentSheets.load))!;
    installSettingsStyles(accents.base);
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final program = (await tester.runAsync(() => ui.FragmentProgram.fromAsset('shaders/plates/plate.frag')))!;
    const shot = ValueKey('shot');
    final only = Platform.environment['AVATAR_FRAMES']?.split(',').toSet();
    final grounds = {'dark': (const Color(0xFF0E0D13), AppState()..setTheme('dark')), 'light': (const Color(0xFFF4F3F8), AppState()..setTheme('light'))};

    Future<void> pump(_Piece p, double? t, ui.FragmentShader sh, Color ground, AppState state) async {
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
                  child: InkOverrides(child: AppTextScale(child: _Drawn(p, t, sh))),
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
    final lines = <String>[];
    final sh = program.fragmentShader();
    final last = <String, dynamic>{
      for (final e in (File('$_out/frames.json').existsSync() ? jsonDecode(File('$_out/frames.json').readAsStringSync()) as List : const []))
        (e as Map<String, dynamic>)['id'] as String: e,
    };
    final seen = <String>{};
    for (final p in _pieces()) {
      expect(seen.add(p.id), isTrue, reason: '${p.id} is there twice');
      final entry = <String, dynamic>{'id': p.id, 'name': p.name, 'approach': p.approach, 'group': p.group, 'wings': p.wings, 'shape': p.plate != null ? 'plate' : 'face', if (p.matches != null) 'matches': p.matches};
      if (only != null && !only.contains(p.id) && last[p.id] != null) {
        lines.add(jsonEncode({...last[p.id] as Map<String, dynamic>, ...entry}));
        continue;
      }
      for (final x in dir.listSync().whereType<File>()) {
        if (x.uri.pathSegments.last.startsWith('${p.id}.')) x.deleteSync();
      }
      for (final MapEntry(key: name, value: (ground, state)) in grounds.entries) {
        await pump(p, null, sh, ground, state);
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull, reason: p.id);
        final still = await png();
        final frames = Directory.systemTemp.createTempSync('orbit-${p.id}-');
        String frame(int i) => '${frames.path}/${i.toString().padLeft(3, '0')}.png';
        for (var i = 0; i < _frames; i++) {
          await pump(p, i * plateLoop / _frames, sh, ground, state);
          await tester.pump(const Duration(milliseconds: 16));
          File(frame(i)).writeAsBytesSync(await png());
        }
        expect(tester.takeException(), isNull, reason: '${p.id} moving');
        final webp = '${frames.path}/out.webp';
        final made = await tester.runAsync(() => Process.run('img2webp', ['-loop', '0', '-lossy', '-q', '80', '-kmax', '1', '-m', '4', '-d', '${(plateLoop * 1000 / _frames).round()}', ...List.generate(_frames, frame), '-o', webp]));
        expect(made!.exitCode, 0, reason: '${p.id}: ${made.stderr}');
        final bytes = File(webp).readAsBytesSync();
        frames.deleteSync(recursive: true);
        final stillName = '${p.id}.$name.${_hash(still)}.png', movingName = '${p.id}.$name.${_hash(bytes)}.webp';
        File('${dir.path}/$stillName').writeAsBytesSync(still);
        File('${dir.path}/$movingName').writeAsBytesSync(bytes);
        print('${p.id} $name: ${(bytes.length / 1024).round()} KB');
        entry['still_$name'] = 'img/$stillName';
        entry['img_$name'] = 'img/$movingName';
      }
      lines.add(jsonEncode(entry));
    }
    File('$_out/frames.json').writeAsStringSync('[\n${lines.join(',\n')}\n]\n');
    print('$_out/frames.json: ${lines.length} pieces');
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(minutes: 60)));
}
