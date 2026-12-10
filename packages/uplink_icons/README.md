# Uplink's icons

The icons Uplink (github.com/Satellite-im/Uplink) draws, for Flutter:

- `lucide.g.dart`, `lucide_more.dart`: every icon the app uses, named as Lucide names them and drawn from Phosphor's
  duotone set (`PHOSPHOR_LICENSE`; the names are Lucide's, `LUCIDE_LICENSE`).
- `ghost_icons.dart`: Uplink's own marks.
- `pixel_icons.g.dart`: each icon in square pixels, from Pixelarticons where it has one (`PIXELARTICONS_LICENSE`), for
  looks that ask for it (`--app-icons: pixel`).
- `app_icon.dart`: `AppIcon`, the widget that draws any of them in Glacier's colours (`svg_path.dart` reads the
  paths; `icon_wash.dart` tints the duotone layer).

Uplink regenerates the sets with its `tool/phosphor.mjs` and `tool/pixel_icons.py`. Uplink's own code is licensed
under the MIT License (`LICENSE`); the icon sets keep their own licenses.
