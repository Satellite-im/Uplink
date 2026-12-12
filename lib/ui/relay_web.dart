/// The web of Uplink's relays on Settings › Routes › Relay server (Matt, 2026-12-05: "all relays should talk to each
/// other and a network web should be shown under routes"): each official relay where it is in the world
/// (lib/net/official_relays.dart), a line between two wherever they said their link is up (dashed in the danger
/// colour where it is down), the one this device uses ringed, and each relay's ping from here. Pressing a relay moves to it, as the title
/// bar's pill does (lib/ui/relay_pill.dart). The world under it is real map tiles, flat (lib/ui/world_tiles.dart; Matt,
/// 2026-12-06: "the map ... is very low poly and looks terrible, in the app and on the website use something like
/// mapbox tiles", then "I want them on a flat map, not a globe"), with the old coasts standing in until they come.
///
/// Relays added by hand (Settings › Routes › Relay server › Your relays) are on it too where they say where they are
/// (relay/lib/place.dart; Matt, 2026-12-07: "Add our custom relays to the relay map but show them up as a different icon
/// than a dot"): each a diamond, not a dot, in the colour of how it answers, ringed while in use, pressed to move to it.
/// So are the relays the person's circles have taken in (lib/net/circle_relay_places.dart), named by their circle and not
/// pressed: the app goes onto those only by falling back (lib/net/circle_fallback.dart).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/added_relays.dart';
import '../net/circle_relay_places.dart';
import '../net/net.dart';
import '../net/official_relays.dart';
import '../net/relay_choice.dart' show RelayPlace, tidyRelayAddress;
import 'added_relays_section.dart' show useAddedRelay;
import 'relay_pill.dart' show addedStatus, pickRelay, pingWords, relayHue;
import 'world_tiles.dart';

/// The part of the world the web draws, in degrees: the whole of it from Alaska east, from the Arctic shores to Cape
/// Horn, so the land reads as the world.
const _world = WorldBox(west: -168, east: 180, north: 74, south: -50);

/// The small map's: the polar seas left off, so it is low enough for the top of Routes with the world's own shape.
const _band = WorldBox(west: -168, east: 180, north: 60, south: -40);

/// Whether a relay's name goes under its dot, so near neighbours (Frankfurt and Warsaw) don't cover each other.
const _nameBelow = {'sao', 'fra', 'jnb', 'bom', 'sgp', 'nrt', 'syd'};

/// Names beside their dots, where the relays are too close for above and below alone (Matt, 2026-12-06, adding
/// Toronto, London, Amsterdam, Stockholm, Tel Aviv, Mexico City, Seoul and Singapore): London left of Amsterdam and
/// Warsaw right of it, Seoul left of Tokyo (whose name goes under it), New Jersey right of Toronto; Santiago left of its dot,
/// clear of São Paulo's name (added with Madrid and Paris). The map is the world's, so these stay where
/// they are in the mirrored languages too.
const _nameLeft = {'lhr', 'icn', 'scl'};
const _nameRight = {'ewr', 'waw'};

class RelayWeb extends StatelessWidget {
  const RelayWeb({super.key, this.relays, this.net, this.onPick, this.trueShape = false, this.added, this.onPickAdded, this.circles}) : _small = false;

  /// The map behind the summary at the top of Settings › Routes (Matt, 2026-12-06: "show the relay map over a SVG of
  /// the world map and show it on the main routes page at the top"): as large as the space it is given allows, to the
  /// end of it (the right, mirrored the left), each relay a dot with no name, only the links of the one in use, no
  /// grid and nothing to press, so what is drawn over it reads as before.
  const RelayWeb.behind({super.key, this.relays, this.net, this.added, this.circles}) : _small = true, onPick = null, trueShape = true, onPickAdded = null;

  final OfficialRelays? relays;
  final Net? net;

  /// What pressing a relay does where the map stands above the app's pages (the title bar's popunder,
  /// lib/ui/relay_pill.dart), whose own context can't ask; [pickRelay] here where null.
  final void Function(OfficialRelay relay)? onPick;

  /// The relays added by hand; the app's own where null.
  final AddedRelays? added;

  /// What pressing one of them does, as [onPick]; [useAddedRelay] here where null.
  final void Function(String url)? onPickAdded;

  /// The relays the person's circles have taken in; the app's own where null.
  final CircleRelayPlaces? circles;

  /// The world's own proportions however narrow the space (the title bar's popunder); otherwise taller where under 520.
  final bool trueShape;
  final bool _small;
  WorldBox get _frame => _small ? _band : _world;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rs = relays ?? OfficialRelays.instance;
    final n = net ?? Net.instance;
    final mine = added ?? AddedRelays.instance;
    final theirs = circles ?? CircleRelayPlaces.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([rs.closely, n, mine, theirs]),
      builder: (context, _) {
        final here = officialRelayAt(n.hubUrl);
        final placed = mine.placed;
        final circled = theirs.placed;
        final hub = tidyRelayAddress(n.hubUrl) ?? n.hubUrl;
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
                child: WorldMap(
                  box: _frame,
                  // Zoomed and moved on the map you look at (Matt, 2026-12-08); still behind Routes' summary.
                  moves: !_small,
                  land: t.color('app-ink').withValues(alpha: 0.1),
                  // The lines between countries on the map you look at; none behind Routes' summary, kept quiet there.
                  border: _small ? null : t.color('app-ink').withValues(alpha: 0.12),
                  over: (context, at) {
                    Offset of(OfficialRelay r) => at(r.lon, r.lat);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            key: const ValueKey('relay-web-lines'),
                            painter: _WebPainter(
                              links: [
                                for (final l in links)
                                  if (!_small || l.a == here?.code || l.b == here?.code) (a: of(_byCode(l.a)), b: of(_byCode(l.b)), up: l.up),
                              ],
                              line: t.color('app-ink-3'),
                              down: t.danger,
                            ),
                          ),
                        ),
                        if (_small)
                          for (final r in officialRelays) _dot(context, r, of(r), rs.statusOf(r), r == here)
                        else ...() {
                          final named = _named(context, of, here, rs);
                          return [for (final r in officialRelays) _node(context, r, of(r), rs.statusOf(r), r == here, n, named: named.contains(r.code))];
                        }(),
                        // The relays added by hand that say where they are: diamonds, over Uplink's own.
                        ...() {
                          final taken = [for (final r in officialRelays) Rect.fromCenter(center: of(r), width: 12, height: 12)];
                          // Clear of Uplink's relays' names as well as their dots.
                          if (!_small) _named(context, of, here, rs, rects: taken);
                          return [
                            for (final a in placed)
                              _diamond(context, a.url, a.place, at(a.place.lon, a.place.lat), addedStatus(mine.statusOf(a.url)), a.url == hub, n, taken: taken),
                            for (final c in circled)
                              _diamond(context, 'circle-${c.name}', c.place, at(c.place.lon, c.place.lat), RelayStatus(up: c.up, ms: c.ms, at: c.at), false, n, taken: taken, circle: c.circle),
                          ];
                        }(),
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

  /// The relays whose names fit: each name measured where it goes (above, below or beside its dot), and left off where
  /// it would cover a name already placed or another relay's dot, the one in use placed first. In Europe on a phone
  /// six relays sit within a finger's width; those left unnamed keep their dot, are pressed as before and are read by
  /// a screen reader with their names.
  Set<String> _named(BuildContext context, Offset Function(OfficialRelay) of, OfficialRelay? here, OfficialRelays rs, {List<Rect>? rects}) {
    final t = context.tokens;
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String s, TextStyle style) =>
        (TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout()).width;
    Rect dotRect(OfficialRelay r) {
      final d = r == here ? 14.0 : 10.0;
      return Rect.fromCenter(center: of(r), width: d, height: d).inflate(1);
    }

    Rect nameRect(OfficialRelay r) {
      final inUse = r == here;
      final d = inUse ? 14.0 : 10.0;
      final w = math.min(
        _nameWidth,
        math.max(
          widthOf(r.city, pageText(t, t.fontSize('xs'), weight: inUse ? 'bold' : 'semibold')),
          widthOf(pingWords(rs.statusOf(r)), pageText(t, t.fontSize('xs'))),
        ),
      );
      final at = of(r);
      if (_nameLeft.contains(r.code)) return Rect.fromLTWH(at.dx - d / 2 - 4 - w, at.dy - _nameTall / 2, w, _nameTall);
      if (_nameRight.contains(r.code)) return Rect.fromLTWH(at.dx + d / 2 + 4, at.dy - _nameTall / 2, w, _nameTall);
      final top = _nameBelow.contains(r.code) ? at.dy + d / 2 : at.dy - d / 2 - _nameTall;
      return Rect.fromLTWH(at.dx - w / 2, top, w, _nameTall);
    }

    final placed = <Rect>[];
    final named = <String>{};
    for (final r in [?here, ...officialRelays.where((o) => o != here)]) {
      // The lines' boxes are a little taller than their letters, so a near miss of a couple of points still reads.
      final rect = nameRect(r).deflate(2);
      final covers = placed.any(rect.overlaps) || officialRelays.any((o) => o != r && rect.overlaps(dotRect(o)));
      if (covers) continue;
      placed.add(rect);
      named.add(r.code);
    }
    rects?.addAll(placed);
    return named;
  }

  static const _nameWidth = 96.0, _nameTall = 34.0;

  Widget _node(BuildContext context, OfficialRelay r, Offset at, RelayStatus? s, bool inUse, Net n, {bool named = true}) {
    final t = context.tokens;
    final hue = relayHue(t, s);
    final below = _nameBelow.contains(r.code);
    final left = _nameLeft.contains(r.code), right = _nameRight.contains(r.code);
    final dot = inUse ? 14.0 : 10.0;
    const w = _nameWidth;
    final align = left ? TextAlign.right : (right ? TextAlign.left : TextAlign.center);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      crossAxisAlignment: left ? CrossAxisAlignment.end : (right ? CrossAxisAlignment.start : CrossAxisAlignment.center),
      children: [
        Text(
          r.city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: pageText(t, t.fontSize('xs'), weight: inUse ? 'bold' : 'semibold', color: t.color('app-ink')),
        ),
        Text(
          pingWords(s),
          maxLines: 1,
          textAlign: align,
          style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
        ),
      ],
    );
    Widget dotOf(PressState press) => Container(
          width: dot,
          height: dot,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hue,
            border: Border.all(color: inUse ? t.online.withValues(alpha: 0.35) : t.color('app-paper'), width: inUse ? 4 : 2),
            boxShadow: press.hovered ? [BoxShadow(color: hue.withValues(alpha: 0.5), blurRadius: 8)] : null,
          ),
        );
    if (!named) {
      // No room for its name: the dot alone, a little larger to press, its name still said to a screen reader.
      final hit = dot + 8;
      return Positioned(
        left: at.dx - hit / 2,
        top: at.dy - hit / 2,
        width: hit,
        height: hit,
        child: GlacierPressable(
          key: ValueKey('relay-web-${r.code}'),
          semanticLabel: '${r.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
          onPressed: inUse ? null : () => onPick != null ? onPick!(r) : unawaited(pickRelay(context, r, net: n)),
          builder: (context, press) => Center(child: dotOf(press)),
        ),
      );
    }
    if (left || right) {
      // Beside the dot: the dot at the row's near end, on the relay's place, the words reaching away from it.
      const tall = _nameTall;
      return Positioned(
        left: left ? at.dx + dot / 2 - w : at.dx - dot / 2,
        top: at.dy - tall / 2,
        width: w,
        height: tall,
        child: GlacierPressable(
          key: ValueKey('relay-web-${r.code}'),
          semanticLabel: '${r.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
          onPressed: inUse ? null : () => onPick != null ? onPick!(r) : unawaited(pickRelay(context, r, net: n)),
          builder: (context, press) => Row(
            textDirection: TextDirection.ltr,
            mainAxisAlignment: left ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: [
              if (right) dotOf(press),
              if (right) const SizedBox(width: 4),
              Flexible(child: words),
              if (left) const SizedBox(width: 4),
              if (left) dotOf(press),
            ],
          ),
        ),
      );
    }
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
            dotOf(press),
            if (below) words,
          ],
        ),
      ),
    );
  }
}

/// A relay added by hand, where it says it is: a diamond, so it reads apart from Uplink's own dots, its city and ping
/// under it where they cover no relay and no other added relay's (each placed name is added to [taken]). On the small
/// map behind Routes, the diamond alone.
extension on RelayWeb {
  Widget _diamond(BuildContext context, String url, RelayPlace place, Offset at, RelayStatus? s, bool inUse, Net n, {required List<Rect> taken, String? circle}) {
    final t = context.tokens;
    final hue = relayHue(t, s);
    final side = _small ? (inUse ? 9.0 : 7.0) : (inUse ? 12.0 : 9.0);
    Widget mark(bool hovered) => Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            key: ValueKey('relay-web-added-mark-$url'),
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: hue,
              borderRadius: BorderRadius.circular(1.5),
              border: Border.all(color: inUse ? t.online.withValues(alpha: 0.35) : t.color('app-paper'), width: inUse ? 3 : 1.5),
              boxShadow: hovered ? [BoxShadow(color: hue.withValues(alpha: 0.5), blurRadius: 8)] : null,
            ),
          ),
        );
    if (_small) {
      final box = side * 1.5;
      return Positioned(key: ValueKey('relay-web-added-$url'), left: at.dx - box / 2, top: at.dy - box / 2, width: box, height: box, child: Center(child: mark(false)));
    }
    const w = RelayWeb._nameWidth, tall = RelayWeb._nameTall;
    final box = side * 1.5 + 8;
    // Its city and ping under it, else over it, to its right or its left: wherever they cover nothing already there.
    final spots = [
      Rect.fromLTWH(at.dx - w / 2, at.dy + box / 2, w, tall),
      Rect.fromLTWH(at.dx - w / 2, at.dy - box / 2 - tall, w, tall),
      Rect.fromLTWH(at.dx + box / 2, at.dy - tall / 2, w, tall),
      Rect.fromLTWH(at.dx - box / 2 - w, at.dy - tall / 2, w, tall),
    ];
    final spot = spots.where((r) => !taken.any(r.deflate(2).overlaps)).firstOrNull;
    taken.add(Rect.fromCenter(center: at, width: box, height: box));
    if (spot != null) taken.add(spot);
    final label = '${place.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}${circle != null ? ', ${'{host}\'s relay'.tf({'host': circle})}' : ''}';
    void pick() => onPickAdded != null ? onPickAdded!(url) : unawaited(useAddedRelay(context, url, net: n));
    final left = spot == null || spot.center.dx == at.dx ? TextAlign.center : (spot.center.dx > at.dx ? TextAlign.left : TextAlign.right);
    return Positioned.fill(
      child: Stack(clipBehavior: Clip.none, children: [
        if (spot != null)
          Positioned.fromRect(
            rect: spot,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(place.city, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: left, style: pageText(t, t.fontSize('xs'), weight: inUse ? 'bold' : 'semibold', color: t.color('app-ink'))),
                  Text(pingWords(s), maxLines: 1, textAlign: left, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                ]),
              ),
            ),
          ),
        Positioned(
          left: at.dx - box / 2,
          top: at.dy - box / 2,
          width: box,
          height: box,
          child: GlacierPressable(
            key: ValueKey('relay-web-added-$url'),
            semanticLabel: label,
            onPressed: inUse || circle != null ? null : pick,
            builder: (context, press) => Center(child: mark(press.hovered)),
          ),
        ),
      ]),
    );
  }
}

/// The links between the relays, over the map (the world itself is lib/ui/world_tiles.dart's, under it).
class _WebPainter extends CustomPainter {
  _WebPainter({required this.links, required this.line, required this.down});
  final List<({Offset a, Offset b, bool up})> links;
  final Color line, down;

  @override
  void paint(Canvas canvas, Size size) {
    // Each link as a gentle arc, as a route on a map is drawn: solid while up, dashed in the danger colour while down.
    // Very faint (Matt, 2026-12-06, with seventeen relays and 136 links: "make the connection lines between relays very
    // faint, they are overwhelming right now"), so the relays and their names read first; a link down stays plainer.
    for (final l in links) {
      final path = _arc(l.a, l.b);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = l.up ? 0.8 : 1
        ..color = l.up ? line.withValues(alpha: 0.14) : down.withValues(alpha: 0.5);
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
