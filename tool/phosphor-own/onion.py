"""Tor's onion, drawn the way Phosphor draws its duotone icons, since Phosphor has none (Matt, 2026-12-05: "add the Tor
bubble to the titlebar on mac through an icon find a tor icon that fits our pack"): 16-unit strokes with round ends and
joins on the 256 grid, the outline filled (traced from the strokes with potrace, as Phosphor's outlines are filled), and
the bulb at 20% underneath. Writes onion-duotone.svg beside itself, in Phosphor's own format, which tool/phosphor.mjs
draws as Lucide.onion ("onion": "own:onion" in tool/phosphor-map.json).

    python3 tool/phosphor-own/onion.py && node tool/phosphor.mjs

Needs Pillow and potrace (brew install potrace). Its working files (and a preview PNG) go to a temporary folder."""
import os, re, subprocess, sys, tempfile
from PIL import Image, ImageDraw

out_dir = os.path.dirname(os.path.abspath(__file__))
here = tempfile.mkdtemp()
S = 8                      # pixels per unit while drawing
W = 16                     # Phosphor's regular stroke
N = 256 * S


def cubic(p0, p1, p2, p3, n=80):
    pts = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def chain(start, curves):
    """A run of cubics from [start]: each (c1, c2, end)."""
    pts, at = [start], start
    for c1, c2, end in curves:
        pts += cubic(at, c1, c2, end)[1:]
        at = end
    return pts


# The bulb: a point at the top, full at the bottom.
BULB = ((128, 68), [((146, 100), (208, 116), (208, 160)), ((208, 202), (172, 224), (128, 224)),
                    ((84, 224), (48, 202), (48, 160)), ((48, 116), (110, 100), (128, 68))])
# One layer inside it.
LAYER = ((128, 68), [((138, 108), (172, 130), (172, 164)), ((172, 186), (152, 196), (128, 196)),
                      ((104, 196), (84, 186), (84, 164)), ((84, 130), (118, 108), (128, 68))])
# The sprout: a stem up from the point, and a leaf off it.
STEM = [(128, 68), (128, 40)]
LEAF = ((128, 52), [((132, 38), (146, 28), (164, 26))])
LEAF2 = ((128, 58), [((122, 44), (110, 36), (94, 36))])

strokes = [chain(*BULB), chain(*LAYER), STEM, chain(*LEAF), chain(*LEAF2)]

img = Image.new('L', (N, N), 255)
dr = ImageDraw.Draw(img)
r = W * S / 2
for line in strokes:
    px = [(x * S, y * S) for x, y in line]
    dr.line(px, fill=0, width=int(W * S))
    for x, y in px:
        dr.ellipse((x - r, y - r, x + r, y + r), fill=0)
pbm = os.path.join(here, 'onion.pbm')
img.convert('1').save(pbm)
img.resize((256, 256), Image.LANCZOS).save(os.path.join(here, 'onion-preview.png'))

svg = os.path.join(here, 'onion-trace.svg')
subprocess.run(['potrace', '-s', '--flat', '-a', '1.2', '-O', '1.0', '-t', '4', pbm, '-o', svg], check=True)
text = open(svg).read()
d = re.search(r'<path d="([^"]+)"', text).group(1)
m = re.search(r'translate\(([\d.]+),([\d.]+)\) scale\(([\d.]+),(-?[\d.]+)\)', text)
tx, ty, sx, sy = map(float, m.groups())


def place(x, y):
    return ((tx + sx * x) / S, (ty + sy * y) / S)


tokens = re.findall(r'[MmCcLlZz]|-?\d+(?:\.\d+)?', d)
outp, i, cmd = [], 0, None
cur = start = (0.0, 0.0)  # in potrace's own units
fmt = lambda v: ('%.1f' % v).rstrip('0').rstrip('.')
while i < len(tokens):
    tk = tokens[i]
    if re.match(r'[A-Za-z]', tk):
        cmd = tk
        i += 1
        if cmd in 'Zz':
            outp.append('Z')
            cur = start
            continue
    nums = lambda k: [float(tokens[i + j]) for j in range(k)]
    if cmd in 'Mm':
        x, y = nums(2)
        i += 2
        cur = (x, y) if cmd == 'M' or not outp else (cur[0] + x, cur[1] + y)
        start = cur
        X, Y = place(*cur)
        outp.append(f'M{fmt(X)},{fmt(Y)}')
        cmd = 'L' if cmd == 'M' else 'l'
    elif cmd in 'Ll':
        x, y = nums(2)
        i += 2
        cur = (x, y) if cmd == 'L' else (cur[0] + x, cur[1] + y)
        X, Y = place(*cur)
        outp.append(f'L{fmt(X)},{fmt(Y)}')
    elif cmd in 'Cc':
        v = nums(6)
        i += 6
        pts = [(v[0], v[1]), (v[2], v[3]), (v[4], v[5])]
        if cmd == 'c':
            pts = [(cur[0] + a, cur[1] + b) for a, b in pts]
        cur = pts[2]
        outp.append('C' + ','.join(f'{fmt(a)},{fmt(b)}' for a, b in (place(*p) for p in pts)))
    else:
        raise SystemExit(f'unexpected {cmd}')
outline = ''.join(outp)


def path_of(start, curves):
    s = f'M{start[0]},{start[1]}'
    for c1, c2, end in curves:
        s += f'C{c1[0]},{c1[1]},{c2[0]},{c2[1]},{end[0]},{end[1]}'
    return s + 'Z'


body = path_of(*BULB)
os.makedirs(out_dir, exist_ok=True)
open(os.path.join(out_dir, 'onion-duotone.svg'), 'w').write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="{body}" opacity="0.2"/><path d="{outline}"/></svg>\n')
print(len(outline), 'chars of outline;', outline.count('M'), 'subpaths')
