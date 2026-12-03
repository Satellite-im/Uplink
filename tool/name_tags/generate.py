#!/usr/bin/env python3
"""Writes lib/ui/name_tag_emblems.g.dart from the emblems in tool/name_tags/emblems.py (the name tags' art: small flat
illustrations on a 64 grid, drawn as SVG). Each <path> becomes one layer: its path, its fill (a colour or a two-stop
linear gradient over the path's bounds), its stroke, its opacity and its transform as a matrix.

    python3 tool/name_tags/generate.py           write the Dart
    python3 tool/name_tags/generate.py --html F  also write an HTML sheet of every emblem, to look at them
"""
import math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import emblems  # noqa: E402

ROOT = os.path.join(HERE, '..', '..')
OUT = os.path.join(ROOT, 'lib', 'ui', 'name_tag_emblems.g.dart')


def colour(hex_):
    h = hex_.lstrip('#')
    if len(h) == 3:
        h = ''.join(c * 2 for c in h)
    return f'Color(0xFF{h.upper()})'


def mul(a, b):
    # Affine [a b c d e f] (x' = a x + c y + e, y' = b x + d y + f): a after b.
    return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
            a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]]


def matrix(attrs):
    # The shorthands in the order written, as SVG reads a transform list: the last one written acts first.
    m = [1, 0, 0, 1, 0, 0]
    for kind, val in re.findall(r'transform-(rotate|scale|shift)="([^"]+)"', attrs):
        v = [float(x) for x in val.split()]
        if kind == 'shift':
            t = [1, 0, 0, 1, v[0], v[1]]
        elif kind == 'scale':
            t = [v[0], 0, 0, v[0], 0, 0]
        else:
            r = math.radians(v[0])
            cx, cy = (v[1], v[2]) if len(v) == 3 else (0, 0)
            c, s = math.cos(r), math.sin(r)
            t = mul([1, 0, 0, 1, cx, cy], mul([c, s, -s, c, 0, 0], [1, 0, 0, 1, -cx, -cy]))
        m = mul(m, t)
    return None if m == [1, 0, 0, 1, 0, 0] else m


def attr(attrs, name):
    m = re.search(rf'\s{name}="([^"]+)"', attrs)
    return m.group(1) if m else None


def layers(body):
    grads = {}
    for g in re.finditer(r'<linearGradient id="([^"]+)" x1="([^"]+)" y1="([^"]+)" x2="([^"]+)" y2="([^"]+)">(.*?)</linearGradient>', body, re.S):
        stops = re.findall(r'stop-color="([^"]+)"', g.group(6))
        grads[g.group(1)] = (stops[0], stops[-1], [float(g.group(i)) for i in range(2, 6)])
    out = []
    for p in re.finditer(r'<path([^>]*)/>', body):
        a = p.group(1)
        d = attr(a, 'd')
        parts = [f"r'{d}'"]
        fill = attr(a, 'fill')
        if fill and fill.startswith('url('):
            c1, c2, (x1, y1, x2, y2) = grads[fill[5:-1]]
            parts.append(f'fill: {colour(c1)}, fill2: {colour(c2)}')
            if (x1, y1, x2, y2) != (0, 0, 0, 1):
                parts.append(f'begin: Alignment({x1 * 2 - 1:g}, {y1 * 2 - 1:g}), end: Alignment({x2 * 2 - 1:g}, {y2 * 2 - 1:g})')
        elif fill and fill != 'none':
            parts.append(f'fill: {colour(fill)}')
        stroke = attr(a, 'stroke')
        if stroke:
            parts.append(f'stroke: {colour(stroke)}, width: {float(attr(a, "stroke-width") or 1):g}')
            if attr(a, 'stroke-linecap') == 'round' or attr(a, 'stroke-linejoin') == 'round':
                parts.append('round: true')
        op = attr(a, 'opacity')
        if op:
            parts.append(f'opacity: {float(op):g}')
        m = matrix(a)
        if m:
            parts.append('matrix: [' + ', '.join(f'{x:.4f}'.rstrip('0').rstrip('.') for x in m) + ']')
        out.append('TagLayer(' + ', '.join(parts) + ')')
    return out


def main():
    lines = ['// Made by tool/name_tags/generate.py from tool/name_tags/emblems.py: do not edit by hand.', '// ignore_for_file: prefer_single_quotes', '',
             "part of 'name_tags.dart';", '', '/// Each name tag\'s emblem, by id: its layers on a 64 grid, the first drawn first.', 'const nameTagEmblems = <String, List<TagLayer>>{']
    for k, body in emblems.E.items():
        lines.append(f"  '{k}': [")
        for l in layers(body):
            lines.append(f'    {l},')
        lines.append('  ],')
    lines.append('};')
    open(OUT, 'w').write('\n'.join(lines) + '\n')
    print(f'wrote {OUT}: {len(emblems.E)} emblems')
    if '--html' in sys.argv:
        f = sys.argv[sys.argv.index('--html') + 1]
        cells = ''.join(f'<figure><div>{emblems.svg(k, 120)}</div><figcaption>{k}</figcaption></figure>' for k in emblems.E)
        open(f, 'w').write('<!doctype html><meta charset=utf-8><style>body{background:#22252e;color:#ccd;font:13px system-ui;display:flex;flex-wrap:wrap;gap:10px;padding:16px}figure{margin:0;text-align:center}figure div{background:#2d313c;border-radius:12px;padding:8px}</style>' + cells)


if __name__ == '__main__':
    main()
