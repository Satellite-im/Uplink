/// The web of Uplink's relays on Settings › Routes › Relay server (Matt, 2026-12-05: "all relays should talk to each
/// other and a network web should be shown under routes"): each official relay where it is in the world
/// (lib/net/official_relays.dart), a line between two wherever they said their link is up (dashed in the danger
/// colour where it is down), the one this device uses ringed, and each relay's ping from here. Pressing a relay moves to it, as the title
/// bar's pill does (lib/ui/relay_pill.dart).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/net.dart';
import '../net/official_relays.dart';
import 'relay_pill.dart' show pickRelay, pingWords, relayHue;
import 'world_land.dart';

/// The part of the world the web draws, in degrees: the whole of it from Alaska east, from the Arctic shores to Cape
/// Horn, so the land reads as the world.
const _world = MapFrame(west: -168, east: 180, north: 74, south: -50);

/// The small map's: the polar seas left off, so it is low enough for the top of Routes with the world's own shape.
const _band = MapFrame(west: -168, east: 180, north: 60, south: -40);

/// A part of the world in degrees, and where a longitude and latitude fall in a box drawn of it.
class MapFrame {
  const MapFrame({required this.west, required this.east, required this.north, required this.south});
  final double west, east, north, south;
  double get aspect => (east - west) / (north - south);
  Offset at(double lon, double lat, Size size) => Offset((lon - west) / (east - west) * size.width, (north - lat) / (north - south) * size.height);
}

/// Whether a relay's name goes under its dot, so near neighbours (Frankfurt and Warsaw) don't cover each other.
const _nameBelow = {'ewr', 'sao', 'fra', 'jnb', 'bom', 'syd'};

/// Where [r] is in a box [size] of the whole map: x from the longitude, y from the latitude.
Offset relayAt(OfficialRelay r, Size size, [MapFrame frame = _world]) => frame.at(r.lon, r.lat, size);

class RelayWeb extends StatelessWidget {
  const RelayWeb({super.key, this.relays, this.net, this.onPick, this.trueShape = false}) : _small = false;

  /// The map behind the summary at the top of Settings › Routes (Matt, 2026-12-06: "show the relay map over a SVG of
  /// the world map and show it on the main routes page at the top"): as large as the space it is given allows, to the
  /// end of it (the right, mirrored the left), each relay a dot with no name, only the links of the one in use, no
  /// grid and nothing to press, so what is drawn over it reads as before.
  const RelayWeb.behind({super.key, this.relays, this.net}) : _small = true, onPick = null, trueShape = true;

  final OfficialRelays? relays;
  final Net? net;

  /// What pressing a relay does where the map stands above the app's pages (the title bar's popunder,
  /// lib/ui/relay_pill.dart), whose own context can't ask; [pickRelay] here where null.
  final void Function(OfficialRelay relay)? onPick;

  /// The world's own proportions however narrow the space (the title bar's popunder); otherwise taller where under 520.
  final bool trueShape;
  final bool _small;
  MapFrame get _frame => _small ? _band : _world;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rs = relays ?? OfficialRelays.instance;
    final n = net ?? Net.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([rs, n]),
      builder: (context, _) {
        final here = officialRelayAt(n.hubUrl);
        final links = rs.links;
        final up = links.where((l) => l.up).length;
        bool tall(double width) => !_small && !trueShape && width < 520;
        final map = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, outer) => Padding(
                // Room under the map for the names below its southernmost relays (Sydney), which hang past its foot.
                padding: EdgeInsets.only(bottom: _small || tall(outer.maxWidth) ? 0 : 28),
                child: AspectRatio(
                // As wide as the world is, so the land isn't stretched (Matt, 2026-12-06: "the relay pill card map is
                // stretched out"); taller only on a phone, where near relays' names need room above and below each other.
                aspectRatio: _small ? _band.aspect : (tall(outer.maxWidth) ? 1.35 : _world.aspect),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = Size(box.maxWidth, box.maxHeight);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            key: const ValueKey('relay-web-lines'),
                            painter: _WebPainter(
                              links: [
                                for (final l in links)
                                  if (!_small || l.a == here?.code || l.b == here?.code) (a: relayAt(_byCode(l.a), size, _frame), b: relayAt(_byCode(l.b), size, _frame), up: l.up),
                              ],
                              line: t.color('app-ink-3'),
                              down: t.danger,
                              grid: _small ? null : t.color('app-rule'),
                              land: t.color('app-ink').withValues(alpha: 0.07),
                              frame: _frame,
                            ),
                          ),
                        ),
                        for (final r in officialRelays)
                          _small ? _dot(context, r, relayAt(r, size, _frame), rs.statusOf(r), r == here) : _node(context, r, relayAt(r, size), rs.statusOf(r), r == here, n),
                      ],
                    );
                  },
                ),
              ),
              ),
            ),
            if (!_small) SizedBox(height: t.space(3)),
            if (!_small)
              Text(
                [
                  if (here != null) 'Using {city}'.tf({'city': here.city}),
                  !rs.asked ? 'Asking each relay how it stands…'.t : '{up} of {all} links between the relays up'.tf({'up': up, 'all': officialRelays.length * (officialRelays.length - 1) ~/ 2}),
                ].join(' · '),
                key: const ValueKey('relay-web-said'),
                style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')),
              ),
          ],
        );
        if (!_small) return map;
        // Behind: the map whole within the space, at its end.
        return ExcludeSemantics(
          child: LayoutBuilder(
            builder: (context, box) {
              final w = math.min(box.maxWidth, box.maxHeight * _band.aspect);
              return Align(
                alignment: AlignmentDirectional.centerEnd,
                child: SizedBox(width: w, height: w / _band.aspect, child: map),
              );
            },
          ),
        );
      },
    );
  }

  static OfficialRelay _byCode(String code) => officialRelays.firstWhere((r) => r.code == code);

  /// A relay on the small map: its dot alone, in the colour of how it stands, the one in use larger and ringed.
  Widget _dot(BuildContext context, OfficialRelay r, Offset at, RelayStatus? s, bool inUse) {
    final t = context.tokens;
    final dot = inUse ? 12.0 : 8.0;
    return Positioned(
      key: ValueKey('relay-web-${r.code}'),
      left: at.dx - dot / 2,
      top: at.dy - dot / 2,
      width: dot,
      height: dot,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: relayHue(t, s),
          border: Border.all(color: inUse ? t.online.withValues(alpha: 0.35) : t.color('app-paper'), width: inUse ? 3 : 1.5),
        ),
      ),
    );
  }

  Widget _node(BuildContext context, OfficialRelay r, Offset at, RelayStatus? s, bool inUse, Net n) {
    final t = context.tokens;
    final hue = relayHue(t, s);
    final below = _nameBelow.contains(r.code);
    final dot = inUse ? 14.0 : 10.0;
    const w = 96.0;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          r.city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: pageText(t, t.fontSize('xs'), weight: inUse ? 'bold' : 'semibold', color: t.color('app-ink')),
        ),
        Text(
          pingWords(s),
          maxLines: 1,
          textAlign: TextAlign.center,
          style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
        ),
      ],
    );
    return Positioned(
      left: at.dx - w / 2,
      top: below ? at.dy - dot / 2 : at.dy - dot / 2 - 34,
      width: w,
      child: GlacierPressable(
        key: ValueKey('relay-web-${r.code}'),
        semanticLabel: '${r.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
        onPressed: inUse ? null : () => onPick != null ? onPick!(r) : unawaited(pickRelay(context, r, net: n)),
        builder: (context, press) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!below)
              SizedBox(
                height: 34,
                child: Align(alignment: Alignment.bottomCenter, child: words),
              ),
            Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hue,
                border: Border.all(color: inUse ? t.online.withValues(alpha: 0.35) : t.color('app-paper'), width: inUse ? 4 : 2),
                boxShadow: press.hovered ? [BoxShadow(color: hue.withValues(alpha: 0.5), blurRadius: 8)] : null,
              ),
            ),
            if (below) words,
          ],
        ),
      ),
    );
  }
}

class _WebPainter extends CustomPainter {
  _WebPainter({required this.links, required this.line, required this.down, required this.grid, required this.land, required this.frame});
  final List<({Offset a, Offset b, bool up})> links;
  final Color line, down, land;
  final Color? grid;
  final MapFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    // The world's land under it all (lib/ui/world_land.dart), so each relay is seen where it stands.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(worldPath((lon, lat) => frame.at(lon, lat, size)), Paint()..color = land);
    canvas.restore();
    // A faint grid of meridians and parallels, every 30 degrees, for a sense of the world.
    if (grid != null) {
      final g = Paint()
        ..color = grid!
        ..strokeWidth = 1;
      for (var lon = -150.0; lon <= frame.east; lon += 30) {
        final x = frame.at(lon, 0, size).dx;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), g);
      }
      for (var lat = -30.0; lat <= frame.north; lat += 30) {
        final y = frame.at(0, lat, size).dy;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
      }
    }
    // Each link as a gentle arc, as a route on a map is drawn: solid while up, dashed in the danger colour while down.
    for (final l in links) {
      final path = _arc(l.a, l.b);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = l.up ? 1.2 : 1
        ..color = l.up ? line.withValues(alpha: 0.55) : down.withValues(alpha: 0.6);
      canvas.drawPath(l.up ? path : _dashed(path), p);
    }
  }

  static Path _arc(Offset a, Offset b) {
    const lift = 0.15;
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final len = (b - a).distance;
    final control = mid - Offset(0, len * lift);
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(control.dx, control.dy, b.dx, b.dy);
  }

  static Path _dashed(Path source) {
    final out = Path();
    for (final m in source.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        out.addPath(m.extractPath(d, math.min(d + 4, m.length)), Offset.zero);
        d += 8;
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_WebPainter old) => true;
}
