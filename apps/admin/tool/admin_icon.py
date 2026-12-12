#!/usr/bin/env python3
"""
Uplink Admin's icon from one square picture (art/app-icon.png), as the app's tool/app_icon.py makes Uplink's, and
with its Mac outline (mac_icon: macOS's superellipse, a soft shadow, a touch of blue so the catalog keeps it as
colour).

Matt, 2026-12-11: "I placed a new icon for Uplink Admin on the desktop" (~/Desktop/Uplink Admin Icon — Larger
Pill.png: the Uplink bubble with an "admin" pill, on a blueprint sheet).

    python3 tool/admin_icon.py <picture>      copies it to art/app-icon.png (1024 across), then writes every icon
    python3 tool/admin_icon.py                writes every icon from art/app-icon.png

The Mac's in macos/Runner, Windows' in windows/runner/resources, and the browser's (web/): its tab's, the two sizes
its manifest names, and those two again for a home screen that cuts icons to a shape of its own, the picture at 80%
over the sheet's own blue.
"""

import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(HERE, '..', '..', 'tool'))
from app_icon import LANCZOS, has_colour, mac_icon  # noqa: E402

ART = os.path.join(HERE, 'art', 'app-icon.png')
MAC = os.path.join(HERE, 'macos', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
WEB = os.path.join(HERE, 'web')
WINDOWS = os.path.join(HERE, 'windows', 'runner', 'resources', 'app_icon.ico')


def main():
    if len(sys.argv) > 1:
        Image.open(sys.argv[1]).convert('RGB').resize((1024, 1024), LANCZOS).save(ART, optimize=True)
    picture = Image.open(ART).convert('RGB')
    for size in (16, 32, 64, 128, 256, 512, 1024):
        icon = mac_icon(picture, size)
        if not has_colour(icon):
            sys.exit(f'x the {size} Mac icon is all grey: macOS would put it on a plate')
        icon.save(os.path.join(MAC, f'app_icon_{size}.png'), optimize=True)
    os.makedirs(os.path.join(WEB, 'icons'), exist_ok=True)
    picture.resize((32, 32), LANCZOS).save(os.path.join(WEB, 'favicon.png'), optimize=True)
    # The sheet's own colour, from the picture's corner, under the maskable icons.
    ground = picture.getpixel((4, 4))
    for size in (192, 512):
        picture.resize((size, size), LANCZOS).save(os.path.join(WEB, 'icons', f'Icon-{size}.png'), optimize=True)
        inner = round(size * 0.8)
        cut = Image.new('RGB', (size, size), ground)
        cut.paste(picture.resize((inner, inner), LANCZOS), ((size - inner) // 2, (size - inner) // 2))
        cut.save(os.path.join(WEB, 'icons', f'Icon-maskable-{size}.png'), optimize=True)
    picture.save(WINDOWS, sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    print('ok the Mac\'s, Windows\' and the browser\'s icons from', os.path.relpath(ART, HERE))


if __name__ == '__main__':
    main()
