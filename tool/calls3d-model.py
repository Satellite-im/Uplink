#!/usr/bin/env python3
"""Packs a model the landing page's 3D pictures show (the calls section's, and the computer section's) into one file
for the web: site/model/laptop.bin, mic.bin or phone.bin.

    python3 tool/calls3d-model.py laptop "<the model's folder, or its .obj>" [out.bin]
    python3 tool/calls3d-model.py mic "<the model's folder, or its .obj>" [out.bin]
    python3 tool/calls3d-model.py phone "<the model's folder, or its .obj>" [out.bin]

None of the models is in this repository: they are Matt's to have (2026-11-28: "there is a "thin laptop" 3d model for
you to use", "the microphone 3d model is also on the desktop now", and "I put a model of "nothing phone 2" on the
desktop for you to use on the QR scanning section"), each downloaded with no licence beside it, so until their terms
are known they are treated as the hero's phone is (tool/hero3d-model.py): read from outside the repository, written
where git ignores it (site/model/), and laid over the site as it ships from
~/.config/mattssoftware/uplink-site-private/. Without the laptop's file a section draws a plain laptop of our own
(site-src/calls3d/laptop.js); without the microphone's or the phone's, a plain one of each (mic.js, handset.js).
That is what anyone building the site from the source gets.

THE LAPTOP's folder holds `source/thin_laptop.obj`: two objects, the deck (`Plane`) and the lid (`Plane.001`),
standing upright at the deck's back edge, each in a few materials (the lid's display is `wallpeper`, as the model
spells it), with `thin_laptop.fbx` beside it and its pictures in `textures/`. The OBJ came without its .mtl, so what
each material is (its colour, how rough, how much metal, which picture it wears) is read from the FBX, where the
model's maker left it. The keys wear their picture (a photograph of a keyboard, written into the file as WebP); the
display's wallpaper is left out, since the display shows the app's own page, laid over it by the script. It is
written as site-src/calls3d/thin.js reads it, in the stage's own lengths and directions: 780 across, the hinge's middle at the
origin, the deck toward the camera, the lid up.

THE MICROPHONE's folder holds `Shure.obj`: a singer's microphone standing on its handle, the middle of its ball at
the origin. Two things of it are left out. Its grille is 303,360 faces of wire (`steel_lines`), a hundred times the
rest of it together and far more than a page should fetch: only how large the ball is is written, and
site-src/calls3d/mic.js draws the grille as a pattern on a ball of that size. And its label carries its maker's
name as a picture, which is their mark and not ours to show: the label is written as plain metal. It is written
400 high.

THE PHONE's folder holds `source/NothingPhone2.obj` (its .mtl and .fbx beside it) and `texture/`: a phone lying
along its own x (its glass facing down that axis), 7.8 of its lengths tall, in seven materials, its back wearing a
photograph of that phone's back. It is written standing: across is x, up is y, the glass faces z (toward the
camera), its middle at the origin, 400 high. With it: where the glass is and how round its corners are, where the
little camera in the glass is, and where the two lenses on its back are (the picture's phone looks through the
upper one). Three things of it are not its maker's. The glass is dark and bare, for the app's page to lie on, and
the pictures of another system's screen that came in `texture/Screen` are not read at all. The back's photograph
is cut to the part the model uses. And the name of the phone's maker, printed on that photograph twice (a wordmark
by the left edge, and a line of small print by the right), is smoothed out of it: it is their mark and not ours to
show, as the microphone's label is not.

Each file is gzipped JSON holding the model's parts by material: the corners (16-bit whole numbers), their normals
(8-bit) and the triangles. Faces of more than four corners are cut into triangles here (the laptop's deck top is
one face with the keys' well cut out of it).
"""
import base64
import gzip
import json
import struct
import sys
from pathlib import Path

if len(sys.argv) < 3 or sys.argv[1] not in ('laptop', 'mic', 'phone'):
    sys.exit(__doc__)
KIND = sys.argv[1]
SRC = Path(sys.argv[2]).expanduser()
OBJ = SRC if SRC.suffix == '.obj' else SRC / {'laptop': 'source/thin_laptop.obj', 'mic': 'Shure.obj', 'phone': 'source/NothingPhone2.obj'}[KIND]
OUT = Path(sys.argv[3]).expanduser() if len(sys.argv) > 3 else Path(__file__).resolve().parent.parent / 'site' / 'model' / f'{KIND}.bin'

WIDTH = 780.0  # the laptop: across, in the stage's lengths (site-src/calls3d/laptop.js has the same)
LID = 'Plane.001'
DISPLAY = 'wallpeper'
TALL = 400.0  # the microphone: from the foot of its handle to the top of its ball
GRILLE = 'steel_lines'  # its ball's wires, which are not written
HANDSET = 400.0  # the phone: from its foot to its top
GLASS = 'screen'  # the phone's display
BACK = 'back_color'  # its back, which wears the photograph
# Where the maker's name is printed on the back's photograph, in the photograph's own dots (it is 2048 by 1152):
# the wordmark by the left edge, and the line of small print by the right. Each is smoothed out of it.
NAMED = [(832, 888, 34, 92), (1176, 768, 44, 134)]


def parse(path):
    v, vn, vt, faces = [], [], [], {}
    obj, mat = '', ''
    with open(path, errors='replace') as f:
        for line in f:
            if line.startswith('v '):
                p = line.split()
                v.append((float(p[1]), float(p[2]), float(p[3])))
            elif line.startswith('vt '):
                p = line.split()
                vt.append((float(p[1]), float(p[2])))
            elif line.startswith('vn '):
                p = line.split()
                vn.append((float(p[1]), float(p[2]), float(p[3])))
            elif line.startswith('o '):
                obj = line[2:].strip()
            elif line.startswith('usemtl '):
                mat = line[7:].strip()
            elif line.startswith('f '):
                corners = []
                for tok in line.split()[1:]:
                    p = tok.split('/')
                    vi = int(p[0])
                    ni = int(p[2]) if len(p) > 2 and p[2] else 0
                    ti = int(p[1]) if len(p) > 1 and p[1] else 0
                    corners.append((vi - 1 if vi > 0 else len(v) + vi, (ni - 1 if ni > 0 else len(vn) + ni) if ni else -1, (ti - 1 if ti > 0 else len(vt) + ti) if ti else -1))
                faces.setdefault((obj, mat), []).append(corners)
    return v, vn, vt, faces


def normal_of(pts):
    """Newell's: the normal of a face that need not be flat or convex."""
    nx = ny = nz = 0.0
    for i, a in enumerate(pts):
        b = pts[(i + 1) % len(pts)]
        nx += (a[1] - b[1]) * (a[2] + b[2])
        ny += (a[2] - b[2]) * (a[0] + b[0])
        nz += (a[0] - b[0]) * (a[1] + b[1])
    return nx, ny, nz


def ears(pts):
    """Triangles of a face of any outline (it may turn inward, and run back along itself to cut a hole out of its
    middle, as the laptop's deck does round its keys): cut by three.js's own earcut, the one the page's shapes are
    cut with, which is in build/hero3d/ once either 3D build has run. A first go cut ears here by hand, and filled
    such holes in: the deck's top lay over its own keys and pad."""
    import subprocess
    n = normal_of(pts)
    drop = max(range(3), key=lambda k: abs(n[k]))
    a, b = [k for k in range(3) if k != drop]
    flat = [c for p in pts for c in (p[a], p[b])]
    three = Path(__file__).resolve().parent.parent / 'build' / 'hero3d' / 'node_modules' / 'three' / 'src' / 'extras' / 'Earcut.js'
    if not three.exists():
        sys.exit(f'{three} is not there: run node tool/build-calls3d.mjs once, which fetches three.js')
    script = f"import {{ Earcut }} from {json.dumps(three.as_uri())}; process.stdout.write(JSON.stringify(Earcut.triangulate({json.dumps(flat)}, null, 2)));"
    got = json.loads(subprocess.run(['node', '--input-type=module', '-e', script], check=True, capture_output=True, text=True).stdout)
    out = []
    for i in range(0, len(got), 3):
        i0, i1, i2 = got[i], got[i + 1], got[i + 2]
        # Wound as the face is: a triangle that faces the other way from the face is turned over.
        t = normal_of([pts[i0], pts[i1], pts[i2]])
        if t[0] * n[0] + t[1] * n[1] + t[2] * n[2] < 0:
            i1, i2 = i2, i1
        out.append((i0, i1, i2))
    return out


def materials(fbx):
    """What each of the model's materials is, as its maker set it: read from the FBX beside the OBJ (the OBJ came with
    no .mtl). Blender wrote that file, and wrote a material's base colour as DiffuseColor, its metal as
    ReflectionFactor and its roughness as a shininess of ((1 - roughness) * 10) squared; and tied each picture to the
    material that wears it. Answers {material: {color, roughness, metallic, picture (a file's name, where it wears one)}}."""
    import zlib
    data = fbx.read_bytes()
    if data[:20] != b'Kaydara FBX Binary  ':
        sys.exit(f'{fbx}: not a binary FBX')
    wide = struct.unpack_from('<I', data, 23)[0] >= 7500

    def node(at):
        if wide:
            end, count, _ = struct.unpack_from('<QQQ', data, at); at += 24
        else:
            end, count, _ = struct.unpack_from('<III', data, at); at += 12
        n = data[at]; at += 1
        name = data[at:at + n].decode('latin1'); at += n
        if end == 0:
            return None, at
        props = []
        for _ in range(count):
            kind = chr(data[at]); at += 1
            if kind in 'YCIFDL':
                fmt = {'Y': '<h', 'C': '<?', 'I': '<i', 'F': '<f', 'D': '<d', 'L': '<q'}[kind]
                props.append(struct.unpack_from(fmt, data, at)[0]); at += struct.calcsize(fmt)
            elif kind in 'fdlib':
                count2, packed, size = struct.unpack_from('<III', data, at); at += 12
                raw = data[at:at + size]; at += size
                props.append(None)  # the lists (corners, faces) are not wanted here
            else:
                size = struct.unpack_from('<I', data, at)[0]; at += 4
                props.append(data[at:at + size].decode('latin1')); at += size
        kids = []
        while at < end:
            kid, at = node(at)
            if kid is None:
                break
            kids.append(kid)
        return {'name': name, 'props': props, 'kids': kids}, end

    top, at = [], 27
    while at < len(data) - 160:
        n, at = node(at)
        if n is None:
            break
        top.append(n)
    mats, pics = {}, {}
    for n in next(n for n in top if n['name'] == 'Objects')['kids']:
        ident, label = n['props'][0], n['props'][1].split('\x00')[0]
        if n['name'] == 'Material':
            p = {}
            for block in (k for k in n['kids'] if k['name'] == 'Properties70'):
                for e in (k for k in block['kids'] if k['name'] == 'P'):
                    p[e['props'][0]] = e['props'][4:]
            mats[ident] = (label.replace('Material::', '').replace(' ', '_'), p)
        if n['name'] == 'Texture':
            f = [k['props'][0] for k in n['kids'] if k['name'] in ('FileName', 'RelativeFilename')]
            pics[ident] = f[-1].replace('\\', '/').split('/')[-1]
    out = {}
    for name, p in mats.values():
        shine = (p.get('Shininess') or p.get('ShininessExponent') or [0])[0]
        out[name] = {'color': [round(c, 5) for c in p.get('DiffuseColor', [0.8, 0.8, 0.8])], 'roughness': round(1 - shine ** 0.5 / 10, 3), 'metallic': round((p.get('ReflectionFactor') or [0])[0], 3)}
    for c in next(n for n in top if n['name'] == 'Connections')['kids']:
        if c['props'][0] == 'OP' and c['props'][1] in pics and c['props'][2] in mats and c['props'][3] == 'DiffuseColor':
            out[mats[c['props'][2]][0]]['picture'] = pics[c['props'][1]]
    return out


def picture(path, crop=None, smooth=(), keep=None):
    """A material's picture as the page gets it: WebP, no larger than it is seen, written into the file itself.
    `crop` (x, y, w, h, in its own dots) keeps only that part of it; each of `smooth` (x, y, w, h) is a part whose
    fine marks are taken out, by giving each dot the middle value of those round it (which leaves the larger shapes
    as they are); `keep` is where to leave a copy of what was written, to look at."""
    import shutil
    import subprocess
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        src, out = Path(path), Path(d) / 'p.webp'
        if crop or smooth:
            if not shutil.which('magick'):
                sys.exit('magick (ImageMagick) is needed to cut and smooth a picture')
            cmd = ['magick', str(src)]
            for x, y, w, h in smooth:
                cmd += ['(', '+clone', '-crop', f'{w}x{h}+{x}+{y}', '+repage', '-statistic', 'Median', '13x13', ')', '-geometry', f'+{x}+{y}', '-composite']
            if crop:
                cmd += ['-crop', f'{crop[2]}x{crop[3]}+{crop[0]}+{crop[1]}', '+repage']
            src = Path(d) / 'p.png'
            subprocess.run(cmd + [str(src)], check=True)
        subprocess.run(['cwebp', '-quiet', '-q', '84', '-resize', '1024', '0', str(src), '-o', str(out)] if not crop else ['cwebp', '-quiet', '-q', '86', str(src), '-o', str(out)], check=True)
        if keep:
            shutil.copy(out, keep)
        return 'data:image/webp;base64,' + base64.b64encode(out.read_bytes()).decode('ascii')


v, vn, vt, faces = parse(OBJ)


def outward(fs):
    """True where a closed shape's faces are wound to face out of it: the room it takes, counted from its faces, is
    more than nothing."""
    six = 0.0
    for corners in fs:
        p0 = v[corners[0][0]]
        for i in range(1, len(corners) - 1):
            p1, p2 = v[corners[i][0]], v[corners[i + 1][0]]
            six += p0[0] * (p1[1] * p2[2] - p1[2] * p2[1]) + p0[1] * (p1[2] * p2[0] - p1[0] * p2[2]) + p0[2] * (p1[0] * p2[1] - p1[1] * p2[0])
    return six > 0


# An object written inside out (every face of it, and every normal, looking into it: what a model's program writes
# for a thing it holds mirrored) is turned the right way round. The laptop's deck is one: drawn as it was written,
# the page showed its insides (Matt, 2026-11-28: "the keys are inverted").
turned = []
for name in sorted({o for o, _ in faces}):
    mine = [(o, m) for (o, m) in faces if o == name]
    if not outward([f for key in mine for f in faces[key]]):
        turned.append(name)
        for key in mine:
            faces[key] = [list(reversed(f)) for f in faces[key]]
INSIDE_OUT = set(turned)


def pack(pieces, place, turn, pictured=()):
    """The parts as they are written: for each (node, material, faces), its corners and normals placed and turned."""
    parts, most = [], 0.0
    for node, mat, fs, flipped in pieces:
        index, pos, nor, uvs, tri = {}, [], [], [], []
        wears = mat in pictured
        for corners in fs:
            pts = [v[i] for i, _, _ in corners]
            flatn = normal_of(pts)
            length = (flatn[0] ** 2 + flatn[1] ** 2 + flatn[2] ** 2) ** 0.5 or 1.0
            flatn = (flatn[0] / length, flatn[1] / length, flatn[2] / length)
            ids = []
            for vi, ni, ti in corners:
                key = ((vi, ni) if ni >= 0 else (vi, flatn)) + ((ti,) if wears else ())
                if key not in index:
                    index[key] = len(pos)
                    pos.append(place(v[vi]))
                    nrm = vn[ni] if ni >= 0 else flatn
                    nor.append(turn((-nrm[0], -nrm[1], -nrm[2]) if flipped and ni >= 0 else nrm))
                    if wears:
                        uvs.append(vt[ti] if ti >= 0 else (0.0, 0.0))
                ids.append(index[key])
            if len(ids) == 3:
                tri.append(tuple(ids))
            elif len(ids) == 4:
                tri += [(ids[0], ids[1], ids[2]), (ids[0], ids[2], ids[3])]
            elif len(ids) > 4:
                tri += [(ids[a], ids[b], ids[c]) for a, b, c in ears(pts)]
        if not pos:
            continue
        most = max(most, max(abs(c) for p in pos for c in p))
        parts.append({'node': node, 'mat': mat, 'pos': pos, 'nor': nor, 'uv': uvs if wears else None, 'tri': tri})
    q = most / 32767.0
    b64 = lambda raw: base64.b64encode(raw).decode('ascii')
    written = []
    for p in parts:
        flat_pos = [int(round(c / q)) for xyz in p['pos'] for c in xyz]
        flat_nor = [max(-127, min(127, int(round(c * 127)))) for xyz in p['nor'] for c in xyz]
        flat_tri = [i for t3 in p['tri'] for i in t3]
        wide = len(p['pos']) > 65535
        flat_uv = [max(0, min(65535, int(round(c * 65535)))) for uv in (p['uv'] or []) for c in uv]
        written.append({
            'node': p['node'], 'mat': p['mat'], 'corners': len(p['pos']), 'wide': wide,
            **({'uv': b64(struct.pack(f'<{len(flat_uv)}H', *flat_uv))} if p['uv'] else {}),
            'pos': b64(struct.pack(f'<{len(flat_pos)}h', *flat_pos)),
            'nor': b64(struct.pack(f'<{len(flat_nor)}b', *flat_nor)),
            'tri': b64(struct.pack(f'<{len(flat_tri)}{"I" if wide else "H"}', *flat_tri)),
        })
    return parts, written, q


def write(doc, parts):
    OUT.parent.mkdir(parents=True, exist_ok=True)
    raw = json.dumps(doc, separators=(',', ':')).encode()
    OUT.write_bytes(gzip.compress(raw, 9, mtime=0))
    if INSIDE_OUT:
        print(f'turned the right way round (written inside out): {sorted(INSIDE_OUT)}')
    print(f'{OUT}: {OUT.stat().st_size} bytes ({len(raw)} unpacked), {len(parts)} parts, {sum(len(p["tri"]) for p in parts)} triangles, {sum(len(p["pos"]) for p in parts)} corners')
    for p in parts:
        print(f'  {p["node"]:5} {p["mat"]:14} {len(p["tri"]):6} triangles')


if KIND == 'laptop':
    deck = [c for (o, _), fs in faces.items() if o != LID for f in fs for c in f]
    lid = [c for (o, _), fs in faces.items() if o == LID for f in fs for c in f]
    if not deck or not lid:
        sys.exit(f'{OBJ}: no deck or no lid (looked for the object {LID})')
    dz = [v[i][2] for i, _, _ in deck]
    zc, scale = (min(dz) + max(dz)) / 2, WIDTH / (max(dz) - min(dz))
    hx = min(v[i][0] for i, _, _ in deck)  # the deck's back edge, where the lid stands
    hy = (min(v[i][1] for i, _, _ in lid) + max(v[i][1] for i, _, _ in deck)) / 2  # between the deck's top and the lid's foot
    # The model's own directions (across is z, toward the hand is x) as the stage's (across x, toward the camera z).
    place = lambda p: (-(p[2] - zc) * scale, (p[1] - hy) * scale, (p[0] - hx) * scale)
    turn = lambda n: (-n[2], n[1], n[0])
    look = materials(OBJ.with_suffix('.fbx'))
    keys = {m: e['picture'] for m, e in look.items() if e.get('picture') and m != DISPLAY}
    parts, written, q = pack([('lid' if o == LID else 'deck', m, fs, o in INSIDE_OUT) for (o, m), fs in faces.items()], place, turn, pictured=set(keys))
    for m, name in keys.items():
        look[m]['picture'] = picture(OBJ.parent.parent / 'textures' / name)
    look.get(DISPLAY, {}).pop('picture', None)  # the display shows the app's page, not the model's wallpaper
    glass = [place(v[i]) for (o, m), fs in faces.items() if m == DISPLAY for f in fs for i, _, _ in f]
    if not glass:
        sys.exit(f'{OBJ}: no display (looked for the material {DISPLAY})')
    gx, gy, gz = [p[0] for p in glass], [p[1] for p in glass], [p[2] for p in glass]
    allp = [xyz for p in parts for xyz in p['pos']]
    doc = {
        'what': 'uplink calls laptop', 'version': 2, 'q': q, 'parts': written, 'look': look,
        # The display's glass as the lid stands upright: its middle, the face of it that is looked at, and its size.
        'screen': {'x': (min(gx) + max(gx)) / 2, 'y': (min(gy) + max(gy)) / 2, 'z': max(gz), 'w': max(gx) - min(gx), 'h': max(gy) - min(gy)},
        'size': {'W': WIDTH, 'D': max(p[2] for p in allp), 'H': max(p[1] for p in allp)},
    }
    write(doc, parts)
    s = doc['screen']
    for m, e in look.items():
        print(f'  {m:14} colour {e["color"]} rough {e["roughness"]} metal {e["metallic"]}' + (' + its picture' if e.get('picture') else ''))
    print(f'  {doc["size"]["W"]:.0f} across, the deck {doc["size"]["D"]:.0f} deep, the lid {doc["size"]["H"]:.0f} high; the display {s["w"]:.1f} by {s["h"]:.1f} (1 to {s["w"] / s["h"]:.3f}) at z {s["z"]:.2f}')
elif KIND == 'phone':
    body = [v[i] for (_, m), fs in faces.items() if m in (GLASS, BACK) for f in fs for i, _, _ in f]
    glass = [v[i] for (_, m), fs in faces.items() if m == GLASS for f in fs for i, _, _ in f]
    if not glass or not body:
        sys.exit(f'{OBJ}: no display (looked for the material {GLASS})')
    ys = [p[1] for p in body]
    scale = HANDSET / (max(ys) - min(ys))
    yc, zc = (min(ys) + max(ys)) / 2, (min(p[2] for p in body) + max(p[2] for p in body)) / 2
    front = min(p[0] for p in glass)  # the glass is the face furthest down the model's x
    back = max(p[0] for (_, m), fs in faces.items() if m == BACK and _.startswith('Cylinder.003') for f in fs for i, _, _ in f for p in [v[i]])
    xc = (front + back) / 2
    # The model's own directions (through it is x, up is y, across is z) as the stage's: across x, up y, the glass
    # toward the camera. A turn, not a mirror: what is at the model's right stays at the phone's right.
    place = lambda p: ((p[2] - zc) * scale, (p[1] - yc) * scale, -(p[0] - xc) * scale)
    turn = lambda n: (n[2], n[1], -n[0])
    fbx = OBJ.with_suffix('.fbx')
    look = materials(fbx) if fbx.exists() else {}
    # The back's photograph: only the part of it the back's faces are mapped to, their places in it written to match.
    bt = [vt[t] for (_, m), fs in faces.items() if m == BACK for f in fs for _, _, t in f if t >= 0]
    u0, u1, v0, v1 = min(u for u, _ in bt), max(u for u, _ in bt), min(w for _, w in bt), max(w for _, w in bt)
    wide, high = 2048, 1152
    pad = 4
    cx0, cx1 = max(0, int(u0 * wide) - pad), min(wide, int(u1 * wide + 0.999) + pad)
    cy0, cy1 = max(0, int((1 - v1) * high) - pad), min(high, int((1 - v0) * high + 0.999) + pad)
    crop = (cx0, cy0, cx1 - cx0, cy1 - cy0)
    for t in {t for (_, m), fs in faces.items() if m == BACK for f in fs for _, _, t in f if t >= 0}:
        u, w = vt[t]
        vt[t] = ((u * wide - cx0) / crop[2], 1 - ((1 - w) * high - cy0) / crop[3])
    parts, written, q = pack([('body', m, fs, o in INSIDE_OUT) for (o, m), fs in faces.items()], place, turn, pictured={BACK})
    photo = OBJ.parent.parent / 'texture' / 'nothing-phone-2-black.png'
    look.setdefault(BACK, {'color': [0.8, 0.8, 0.8], 'roughness': 0.06, 'metallic': 0.0})
    # (A copy of the photograph as it is written is left in build/, which git ignores, to be looked at.)
    seen = Path(__file__).resolve().parent.parent / 'build' / 'calls3d-previews'
    seen.mkdir(parents=True, exist_ok=True)
    look[BACK]['picture'] = picture(photo, crop=crop, smooth=NAMED, keep=seen / 'phone-back.webp')
    look.get(GLASS, {}).pop('picture', None)  # the display shows the app's page, not another system's screen
    g = [place(p) for p in glass]
    gx, gy = [p[0] for p in g], [p[1] for p in g]
    top = max(gy)
    # How round the glass's corners are: how far in from its side its top edge begins.
    edge = [p[0] for p in g if abs(p[1] - top) < 0.02 * scale]
    round_ = (max(gx) - max(edge)) if edge else 0.0
    hole = [place(v[i]) for (_, m), fs in faces.items() if m == 'camera' for f in fs for i, _, _ in f]
    lenses = []
    for name in sorted({o for o, m in faces if o.startswith('Cylinder.004') or o.startswith('Cylinder.005')}):
        pts = [place(v[i]) for (o, _), fs in faces.items() if o == name for f in fs for i, _, _ in f]
        lenses.append({'x': (min(p[0] for p in pts) + max(p[0] for p in pts)) / 2, 'y': (min(p[1] for p in pts) + max(p[1] for p in pts)) / 2, 'z': min(p[2] for p in pts), 'r': (max(p[0] for p in pts) - min(p[0] for p in pts)) / 2})
    lenses.sort(key=lambda l: -l['y'])
    allp = [xyz for p in parts for xyz in p['pos']]
    doc = {
        'what': 'uplink pair phone', 'version': 1, 'q': q, 'parts': written, 'look': look,
        # The glass: its middle, the face of it that is looked at, its size, and how round its corners are.
        'screen': {'x': (min(gx) + max(gx)) / 2, 'y': (min(gy) + max(gy)) / 2, 'z': max(p[2] for p in g), 'w': max(gx) - min(gx), 'h': max(gy) - min(gy), 'r': round_},
        # The little camera in the glass, and the lenses on the back (the upper one first).
        **({'hole': {'x': (min(p[0] for p in hole) + max(p[0] for p in hole)) / 2, 'y': (min(p[1] for p in hole) + max(p[1] for p in hole)) / 2, 'r': (max(p[0] for p in hole) - min(p[0] for p in hole)) / 2}} if hole else {}),
        'lens': lenses,
        'size': {'W': max(p[0] for p in allp) - min(p[0] for p in allp), 'H': HANDSET, 'T': max(p[2] for p in allp) - min(p[2] for p in allp), 'back': min(p[2] for p in allp)},
    }
    write(doc, parts)
    s = doc['screen']
    for m, e in look.items():
        print(f'  {m:14} colour {e["color"]} rough {e["roughness"]} metal {e["metallic"]}' + (' + its picture' if e.get('picture') else ''))
    print(f'  {doc["size"]["W"]:.1f} across, {HANDSET:.0f} high, {doc["size"]["T"]:.1f} through; the glass {s["w"]:.1f} by {s["h"]:.1f} (1 to {s["h"] / s["w"]:.3f}), its corners {s["r"]:.1f} round; the back\'s photograph cut to {crop}')
    print(f'  lenses {[(round(l["x"], 1), round(l["y"], 1), round(l["z"], 1), round(l["r"], 1)) for l in lenses]}; the camera in the glass {doc.get("hole")}')
else:
    every = [v[i] for fs in faces.values() for f in fs for i, _, _ in f]
    ys = [p[1] for p in every]
    scale = TALL / (max(ys) - min(ys))
    wires = [v[i] for (_, m), fs in faces.items() if m == GRILLE for f in fs for i, _, _ in f]
    if not wires:
        sys.exit(f'{OBJ}: no grille (looked for the material {GRILLE})')
    # The ball's middle is the origin already; how far its wires reach from it is how large it is.
    reach = max((p[0] ** 2 + p[1] ** 2 + p[2] ** 2) ** 0.5 for p in wires)
    place = lambda p: (p[0] * scale, p[1] * scale, p[2] * scale)
    turn = lambda n: n
    parts, written, q = pack([('body', m, fs, o in INSIDE_OUT) for (o, m), fs in faces.items() if m != GRILLE], place, turn)
    doc = {
        'what': 'uplink calls mic', 'version': 1, 'q': q, 'parts': written,
        'ball': reach * scale,  # the grille's radius
        'size': {'H': TALL, 'top': max(ys) * scale, 'foot': min(ys) * scale},
    }
    write(doc, parts)
    print(f'  {TALL:.0f} high: the ball {doc["ball"]:.1f} round its middle, the handle down to {doc["size"]["foot"]:.1f}; {sum(len(fs) for (_, m), fs in faces.items() if m == GRILLE)} faces of grille left out')
