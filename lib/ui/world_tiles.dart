/// The world under the relay maps as real map tiles (Matt, 2026-12-06: "the map on the website is very low poly and
/// looks terrible, in the app and on the website use something like mapbox tiles", choosing tiles served from our own
/// box, then "I want them on a flat map, not a globe"): OpenStreetMap cut to zoom 5 (Protomaps' build, made by
/// tool/map-tiles.mjs), one file at satellite.im/map/world.pmtiles, read a piece at a time and drawn flat by flutter_map.
/// Nobody else is asked for the map: the file is ours, and its pieces come through the app's own HTTP (so through Tor or
/// the relay hop where those are on, as every request is).
///
/// [WorldMap] lays out a part of the world and says where each longitude and latitude falls in it, by the same camera
/// the tiles are drawn with, so what is drawn over it lands on its place. Until the tiles come (or where they can't: no
/// network, the tests) the coasts of lib/ui/world_land.dart stand in, by the same camera.
library;

import 'dart:io' show Directory;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as vtr;

import '../platform_info.dart';
import '../site.dart';
import 'world_land.dart';

/// Where the world's tiles are.
const worldTilesUrl = '$siteUrl/map/world.pmtiles';

/// The deepest the file goes; nearer than this, its pieces are drawn larger.
const _maxZoom = 5.0;

Future<PmTilesVectorTileProvider>? _provider;

/// Where a test reads the tiles from (a file on this computer, site/map/world.pmtiles) and keeps their pieces; under the
/// tests there are none unless one says where.
@visibleForTesting
String? worldTilesForTests;
@visibleForTesting
Future<Directory> Function()? worldTilesCacheForTests;

/// The tiles, opened once and kept; asked again next time where opening them failed (no network). None under the tests,
/// and none in a browser, where vector_map_tiles can't keep its pieces (it keeps them in files): the coasts stand in.
Future<PmTilesVectorTileProvider>? worldTiles() {
  if (kIsWeb) return null;
  final source = PlatformInfo.environment.containsKey('FLUTTER_TEST') ? worldTilesForTests : worldTilesUrl;
  if (source == null) return null;
  return _provider ??= PmTilesVectorTileProvider.fromSource(source).catchError((Object e) {
    _provider = null;
    throw e;
  });
}

/// A part of the world, west to east and south to north, in degrees.
class WorldBox {
  const WorldBox({required this.west, required this.east, required this.north, required this.south});
  final double west, east, north, south;

  static double _y(double lat) => math.log(math.tan(math.pi / 4 + lat * math.pi / 360));

  /// How wide it is for how tall, flat as the tiles draw it (Mercator), so nothing is stretched.
  double get aspect => (east - west) * math.pi / 180 / (_y(north) - _y(south));

  LatLngBounds get bounds => LatLngBounds(LatLng(south, west), LatLng(north, east));
}

/// Where a longitude and latitude fall in the box the map was laid out in.
typedef WorldAt = Offset Function(double lon, double lat);

/// The world as tiles, [box] of it fitted in the space given (all of it seen; where the space is taller than its
/// shape, more of the north and south), and whatever [over] draws laid over it by where [WorldAt] says.
class WorldMap extends StatelessWidget {
  const WorldMap({super.key, required this.box, required this.land, this.sea, this.border, required this.over});
  final WorldBox box;

  /// The land's colour, and the sea's (none: the sea is what is behind the map, and lakes are not drawn).
  final Color land;
  final Color? sea;

  /// The lines between countries, or none.
  final Color? border;

  final Widget Function(BuildContext context, WorldAt at) over;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
        final camera = CameraFit.bounds(bounds: box.bounds).fit(
          MapCamera.initialCamera(MapOptions(initialCenter: box.bounds.center, initialZoom: 1)).withNonRotatedSize(math.Point(size.width, size.height)),
        );
        Offset at(double lon, double lat) {
          final p = camera.latLngToScreenPoint(LatLng(lat, lon));
          return Offset(p.x, p.y);
        }

        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: ClipRect(
              child: _Tiles(key: ValueKey(size), camera: camera, land: land, sea: sea, border: border, fallback: CustomPaint(painter: _CoastPainter(at: at, land: land, sea: sea))),
            ),
          ),
          Positioned.fill(child: over(context, at)),
        ]);
      });
}

class _Tiles extends StatelessWidget {
  const _Tiles({super.key, required this.camera, required this.land, required this.sea, required this.border, required this.fallback});
  final MapCamera camera;
  final Color land;
  final Color? sea, border;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final tiles = worldTiles();
    if (tiles == null) return fallback;
    return FutureBuilder<PmTilesVectorTileProvider>(
      future: tiles,
      builder: (context, got) {
        final provider = got.data;
        if (provider == null) return fallback;
        return FlutterMap(
          options: MapOptions(
            initialCenter: camera.center,
            initialZoom: camera.zoom,
            backgroundColor: const Color(0x00000000),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            VectorTileLayer(
              tileProviders: TileProviders({'protomaps': provider}),
              theme: _theme(land, sea, border),
              maximumZoom: _maxZoom,
              cacheFolder: worldTilesCacheForTests,
              layerMode: VectorTileLayerMode.vector,
            ),
          ],
        );
      },
    );
  }
}

final _themes = <String, vtr.Theme>{};

/// The map's look in the page's colours: land, the sea and lakes where there is a sea colour, the lines between
/// countries; no roads, no names.
vtr.Theme _theme(Color land, Color? sea, Color? border) {
  String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  final id = '${land.toARGB32()}-${sea?.toARGB32()}-${border?.toARGB32()}';
  return _themes[id] ??= vtr.ThemeReader().read({
    'version': 8,
    'id': 'uplink-world-$id',
    'sources': {
      'protomaps': {'type': 'vector'},
    },
    'layers': [
      if (sea != null) {'id': 'sea', 'type': 'background', 'paint': {'background-color': hex(sea), 'background-opacity': sea.a}},
      {'id': 'land', 'type': 'fill', 'source': 'protomaps', 'source-layer': 'earth', 'paint': {'fill-color': hex(land), 'fill-opacity': land.a}},
      if (sea != null) {'id': 'lakes', 'type': 'fill', 'source': 'protomaps', 'source-layer': 'water', 'paint': {'fill-color': hex(sea), 'fill-opacity': sea.a}},
      if (border != null)
        {
          'id': 'borders',
          'type': 'line',
          'source': 'protomaps',
          'source-layer': 'boundaries',
          'filter': ['==', 'kind', 'country'],
          'paint': {'line-color': hex(border), 'line-opacity': border.a, 'line-width': 0.6},
        },
    ],
  });
}

/// The coasts the app carries (lib/ui/world_land.dart), by the tiles' own camera, while the tiles can't be had.
class _CoastPainter extends CustomPainter {
  _CoastPainter({required this.at, required this.land, required this.sea});
  final WorldAt at;
  final Color land;
  final Color? sea;

  @override
  void paint(Canvas canvas, Size size) {
    if (sea != null) canvas.drawRect(Offset.zero & size, Paint()..color = sea!);
    canvas.drawPath(worldPath(at), Paint()..color = land);
  }

  @override
  bool shouldRepaint(_CoastPainter old) => old.land != land || old.sea != sea;
}
