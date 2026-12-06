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

/// The part of the world the web draws, in degrees: wide enough for every relay with room for its name.
const _west = -140.0, _east = 170.0, _north = 62.0, _south = -42.0;

/// Whether a relay's name goes under its dot, so near neighbours (Frankfurt and Warsaw) don't cover each other.
const _nameBelow = {'ewr', 'sao', 'fra', 'jnb', 'bom', 'syd'};

/// Where [r] is in a box [size]: x from the longitude, y from the latitude, within [_west].. and [_north]...
Offset relayAt(OfficialRelay r, Size size) => Offset((r.lon - _west) / (_east - _west) * size.width, (_north - r.lat) / (_north - _south) * size.height);

class RelayWeb extends StatelessWidget {
  const RelayWeb({super.key, this.relays, this.net});
  final OfficialRelays? relays;
  final Net? net;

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
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (context, outer) => AspectRatio(
            // Taller on a phone, so near relays' names have room above and below each other.
            aspectRatio: outer.maxWidth < 520 ? 1.35 : 2.2,
            child: LayoutBuilder(builder: (context, box) {
              final size = Size(box.maxWidth, box.maxHeight);
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: const ValueKey('relay-web-lines'),
                    painter: _WebPainter(
                      links: [
                        for (final l in links) (a: relayAt(_byCode(l.a), size), b: relayAt(_byCode(l.b), size), up: l.up),
                      ],
                      line: t.color('app-ink-3'),
                      down: t.danger,
                      grid: t.color('app-rule'),
                    ),
                  ),
                ),
                for (final r in officialRelays) _node(context, r, relayAt(r, size), rs.statusOf(r), r == here, n),
              ]);
            }),
          )),
          SizedBox(height: t.space(3)),
          Text(
            [
              if (here != null) 'Using {city}'.tf({'city': here.city}),
              !rs.asked ? 'Asking each relay how it stands…'.t : '{up} of {all} links between the relays up'.tf({'up': up, 'all': officialRelays.length * (officialRelays.length - 1) ~/ 2}),
            ].join(' · '),
            key: const ValueKey('relay-web-said'),
            style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')),
          ),
        ]);
      },
    );
  }

  static OfficialRelay _byCode(String code) => officialRelays.firstWhere((r) => r.code == code);

  Widget _node(BuildContext context, OfficialRelay r, Offset at, RelayStatus? s, bool inUse, Net n) {
    final t = context.tokens;
    final hue = relayHue(t, s);
    final below = _nameBelow.contains(r.code);
    final dot = inUse ? 14.0 : 10.0;
    const w = 96.0;
    final words = Column(mainAxisSize: MainAxisSize.min, children: [
      Text(r.city, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xs'), weight: inUse ? 'bold' : 'semibold', color: t.color('app-ink'))),
      Text(pingWords(s), maxLines: 1, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
    ]);
    return Positioned(
      left: at.dx - w / 2,
      top: below ? at.dy - dot / 2 : at.dy - dot / 2 - 34,
      width: w,
      child: GlacierPressable(
        key: ValueKey('relay-web-${r.code}'),
        semanticLabel: '${r.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
        onPressed: inUse ? null : () => unawaited(pickRelay(context, r, net: n)),
        builder: (context, press) => Column(mainAxisSize: MainAxisSize.min, children: [
          if (!below) SizedBox(height: 34, child: Align(alignment: Alignment.bottomCenter, child: words)),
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
        ]),
      ),
    );
  }
}

class _WebPainter extends CustomPainter {
  _WebPainter({required this.links, required this.line, required this.down, required this.grid});
  final List<({Offset a, Offset b, bool up})> links;
  final Color line, down, grid;

  @override
  void paint(Canvas canvas, Size size) {
    // A faint grid of meridians and parallels, every 30 degrees, for a sense of the world.
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var lon = -120.0; lon <= _east; lon += 30) {
      final x = (lon - _west) / (_east - _west) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), g);
    }
    for (var lat = -30.0; lat <= _north; lat += 30) {
      final y = (_north - lat) / (_north - _south) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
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
