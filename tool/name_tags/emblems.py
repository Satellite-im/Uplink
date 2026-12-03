# The name tags' emblems: small flat illustrations on a 64 grid, as SVG fragments. Only <linearGradient> defs and
# <path> (fill / stroke / opacity) are used, so they convert straight to the app's layered vector art.
import os, sys

UPLINK = open(os.path.join(os.path.dirname(__file__), 'uplink_d.txt')).read().strip()

def lg(id, a, b, x1=0, y1=0, x2=0, y2=1):
    return f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'

E = {}

# 1. Uplink: the logo, white on a gradient disc.
E['uplink'] = lg('a', '#6C7BFF', '#EC4899', 0, 0, 1, 1) + f'''
<path d="M32 4a28 28 0 1 0 0.01 0Z" fill="url(#a)"/>
<path d="M32 8a24 24 0 1 0 0.01 0Z" fill="#000" opacity="0.12"/>
<path transform-shift="13 13" transform-scale="0.15" d="{UPLINK}" fill="#FFFFFF"/>'''

# 2. Rocket: a white rocket climbing, its flame below.
E['rocket'] = lg('f', '#FFE066', '#FF4D1A') + lg('b', '#FFFFFF', '#C9D2E3', 0, 0, 1, 0) + '''
<path d="M24 44c-2 6 0 14 4 16c0-5 2-8 4-9c2 1 4 4 4 9c4-2 6-10 4-16Z" fill="url(#f)"/>
<path d="M32 4c-9 7-13 18-12 34l4 6h16l4-6c1-16-3-27-12-34Z" fill="url(#b)"/>
<path d="M32 4c-4 3-7 7-9 12h18c-2-5-5-9-9-12Z" fill="#FF4D6D"/>
<path d="M20 34l-8 10l1 6l9-6Z" fill="#FF4D6D"/>
<path d="M44 34l8 10l-1 6l-9-6Z" fill="#FF4D6D"/>
<path d="M32 20a6 6 0 1 0 0.01 0Z" fill="#2E3A5C"/>
<path d="M32 22.5a3.5 3.5 0 1 0 0.01 0Z" fill="#6AD3FF"/>
<path d="M29 38h6v8h-6Z" fill="#8A93A8"/>'''

# 3. Crown: gold, with three jewels.
E['crown'] = lg('g', '#FFE89A', '#D9952A') + '''
<path d="M8 22l10 10l14-18l14 18l10-10l-4 28H12Z" fill="url(#g)"/>
<path d="M12 44h40v8H12Z" fill="#B87418"/>
<path d="M8 22a4 4 0 1 0 0.01 0Z M32 14a4 4 0 1 0 0.01 0Z M56 22a4 4 0 1 0 0.01 0Z" fill="#FFF3C4" transform-shift="0 -4"/>
<path d="M32 30a5 5 0 1 0 0.01 0Z" fill="#E0245E"/>
<path d="M19 36a3.5 3.5 0 1 0 0.01 0Z" fill="#2EB8FF"/>
<path d="M45 36a3.5 3.5 0 1 0 0.01 0Z" fill="#33D17A"/>
<path d="M14 46h36v2H14Z" fill="#FFE89A" opacity="0.6"/>'''

# 4. Flame: three tongues of fire.
E['flame'] = lg('o', '#FFD23F', '#FF3D00') + lg('i', '#FFFBE0', '#FFB300') + '''
<path d="M32 2c4 10 16 16 16 32a16 16 0 0 1-32 0c0-8 4-12 6-16c1 5 3 8 6 9c-1-10 1-18 4-25Z" fill="url(#o)"/>
<path d="M32 26c3 6 9 9 9 18a9 9 0 0 1-18 0c0-5 3-7 4-9c1 3 2 4 4 5c-1-6 0-10 1-14Z" fill="url(#i)"/>'''

# 5. Ghost: soft white, a little lost.
E['ghost'] = lg('w', '#FFFFFF', '#CFD8F0') + '''
<path d="M32 6c-12 0-20 9-20 21v29l6-5l5 5l5-5l4 5l4-5l5 5l5-5l6 5V27c0-12-8-21-20-21Z" fill="url(#w)"/>
<path d="M24 24a4 5 0 1 0 0.01 0Z M40 24a4 5 0 1 0 0.01 0Z" fill="#1E2340"/>
<path d="M28 36q4 4 8 0q-4 6-8 0Z" fill="#1E2340"/>
<path d="M17 34a3 2 0 1 0 0.01 0Z M47 34a3 2 0 1 0 0.01 0Z" fill="#FF9AC2" opacity="0.7"/>'''

# 6. Heart: a glossy heart with a shine.
E['heart'] = lg('h', '#FF8FB3', '#E0245E') + '''
<path d="M32 56C16 44 6 35 6 22a13 13 0 0 1 26-4a13 13 0 0 1 26 4c0 13-10 22-26 34Z" fill="url(#h)"/>
<path d="M16 16c-4 2-5 6-5 9c0 2 2 2 3 0c1-3 2-5 4-6c2-1 1-4-2-3Z" fill="#FFFFFF" opacity="0.7"/>'''

# 7. Bolt: a lightning bolt.
E['bolt'] = lg('y', '#FFF27A', '#FFB000') + '''
<path d="M38 2L12 36h16l-6 26l30-38H34Z" fill="url(#y)"/>
<path d="M38 2L12 36h16l-6 26l30-38H34Z" fill="none" stroke="#5A3A00" stroke-width="2.5" stroke-linejoin="round"/>'''

# 8. Moon: a crescent with two stars.
E['moon'] = lg('m', '#FFF6D6', '#F2C94C') + '''
<path d="M40 6a26 26 0 1 0 18 40a20 20 0 1 1-18-40Z" fill="url(#m)"/>
<path d="M50 12l1.6 3.6l3.9.4l-2.9 2.6l.9 3.8l-3.5-2l-3.5 2l.9-3.8l-2.9-2.6l3.9-.4Z" fill="#FFFFFF"/>
<path d="M56 28l1 2.2l2.4.3l-1.8 1.6l.5 2.4l-2.1-1.2l-2.1 1.2l.5-2.4l-1.8-1.6l2.4-.3Z" fill="#FFFFFF" opacity="0.8"/>
<path d="M22 22a3 3 0 1 0 0.01 0Z M18 38a2 2 0 1 0 0.01 0Z M30 44a2.5 2.5 0 1 0 0.01 0Z" fill="#E0B43A" opacity="0.55"/>'''

# 9. Sakura: a five petal blossom.
E['sakura'] = lg('p', '#FFE0EC', '#FF8CB3') + '''
<path d="M32 6c-5 0-7 6-6 11c1 4 4 9 6 13c2-4 5-9 6-13c1-5-1-11-6-11Z" fill="url(#p)"/>
<path d="M32 6c-5 0-7 6-6 11c1 4 4 9 6 13c2-4 5-9 6-13c1-5-1-11-6-11Z" fill="url(#p)" transform-rotate="72 32 32"/>
<path d="M32 6c-5 0-7 6-6 11c1 4 4 9 6 13c2-4 5-9 6-13c1-5-1-11-6-11Z" fill="url(#p)" transform-rotate="144 32 32"/>
<path d="M32 6c-5 0-7 6-6 11c1 4 4 9 6 13c2-4 5-9 6-13c1-5-1-11-6-11Z" fill="url(#p)" transform-rotate="216 32 32"/>
<path d="M32 6c-5 0-7 6-6 11c1 4 4 9 6 13c2-4 5-9 6-13c1-5-1-11-6-11Z" fill="url(#p)" transform-rotate="288 32 32"/>
<path d="M32 26a6 6 0 1 0 0.01 0Z" fill="#FFD23F"/>
<path d="M32 29a3 3 0 1 0 0.01 0Z" fill="#E0245E"/>'''

# 10. Gem: a faceted diamond.
E['gem'] = '''
<path d="M14 8h36l12 16L32 60L2 24Z" fill="#5FD8FF"/>
<path d="M14 8l6 16h24l6-16Z" fill="#A6ECFF"/>
<path d="M2 24h18l12 36Z" fill="#2BA8E0"/>
<path d="M62 24H44L32 60Z" fill="#1E8CC8"/>
<path d="M20 24h24L32 60Z" fill="#4CC6F5"/>
<path d="M14 8L2 24h18Z" fill="#7FE0FF"/>
<path d="M50 8l12 16H44Z" fill="#3BB5EA"/>
<path d="M20 10l4 10l-6-2Z" fill="#FFFFFF" opacity="0.85"/>'''

# 11. Controller: a game pad.
E['controller'] = lg('c', '#5A5F73', '#2B2E3B') + '''
<path d="M18 16h28c9 0 14 8 15 18c1 9-1 18-7 18c-5 0-7-6-10-10H20c-3 4-5 10-10 10c-6 0-8-9-7-18c1-10 6-18 15-18Z" fill="url(#c)"/>
<path d="M16 25h5v5h5v5h-5v5h-5v-5h-5v-5h5Z" fill="#D9DEE6"/>
<path d="M45 26a3 3 0 1 0 0.01 0Z" fill="#33D17A"/>
<path d="M51 32a3 3 0 1 0 0.01 0Z" fill="#E0245E"/>
<path d="M39 32a3 3 0 1 0 0.01 0Z" fill="#2EB8FF"/>
<path d="M45 38a3 3 0 1 0 0.01 0Z" fill="#FFD23F"/>
<path d="M27 22h10v3H27Z" fill="#8A93A8"/>'''

# 12. Planet: a ringed planet.
E['planet'] = lg('s', '#FFB46B', '#C94BFF', 0, 0, 1, 1) + '''
<path d="M8 40c-4-5 8-14 24-18s29-2 30 4c1 4-6 9-16 13" fill="none" stroke="#FFE3B0" stroke-width="3.5" stroke-linecap="round" opacity="0.9"/>
<path d="M32 12a19 19 0 1 0 0.01 0Z" fill="url(#s)"/>
<path d="M18 26c6-2 18-3 28 1M15 36c8 1 22 0 33-4" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.25"/>
<path d="M56 30c4 5-8 14-24 18S3 50 2 44c-.5-2 1-5 4-7" fill="none" stroke="#FFE3B0" stroke-width="3.5" stroke-linecap="round"/>'''

# 13. UFO: a saucer and its beam.
E['ufo'] = lg('beam', '#9DFF7A', '#9DFF7A') + '''
<path d="M24 34h16l10 26H14Z" fill="#9DFF7A" opacity="0.35"/>
<path d="M32 10c-7 0-12 6-12 13h24c0-7-5-13-12-13Z" fill="#A6ECFF" opacity="0.9"/>
<path d="M32 13a4 4.5 0 1 0 0.01 0Z" fill="#33D17A"/>
<path d="M4 30c0-5 13-9 28-9s28 4 28 9s-13 8-28 8S4 35 4 30Z" fill="#B8C2D6"/>
<path d="M4 30c0 4 13 8 28 8s28-4 28-8c-4 2-14 4-28 4S8 32 4 30Z" fill="#7E879C"/>
<path d="M14 29a2.2 2.2 0 1 0 0.01 0Z M26 31a2.2 2.2 0 1 0 0.01 0Z M38 31a2.2 2.2 0 1 0 0.01 0Z M50 29a2.2 2.2 0 1 0 0.01 0Z" fill="#FFE066"/>'''

# 14. Mushroom: a red toadstool with white spots.
E['mushroom'] = '''
<path d="M24 34h16c1 8 2 16 1 22c-4 2-14 2-18 0c-1-6 0-14 1-22Z" fill="#F3E6CF"/>
<path d="M26 42h12" stroke="#D8C7A8" stroke-width="2" fill="none"/>
<path d="M32 6C16 6 4 18 4 32c0 4 3 5 8 5h40c5 0 8-1 8-5C60 18 48 6 32 6Z" fill="#E8392D"/>
<path d="M32 6C16 6 4 18 4 32c0 1 0 2 1 3c3-14 13-24 27-24s24 10 27 24c1-1 1-2 1-3C60 18 48 6 32 6Z" fill="#FF6B57" opacity="0.6"/>
<path d="M22 18a5 4 0 1 0 0.01 0Z M40 14a4 3.5 0 1 0 0.01 0Z M47 27a4.5 4 0 1 0 0.01 0Z M14 30a3.5 3 0 1 0 0.01 0Z M31 27a3 3 0 1 0 0.01 0Z" fill="#FFFFFF"/>'''

# 15. Wave: a curling wave.
E['wave'] = lg('w2', '#5FE3FF', '#1E6CFF') + '''
<path d="M2 50c8-2 10-14 18-24c8-10 22-14 30-8c6 5 4 14-3 15c-5 1-8-4-5-8c-8-1-13 6-15 14c-3 9-1 14 6 15c-14 2-24 0-31-4Z" fill="url(#w2)"/>
<path d="M2 50c8 4 18 6 31 4H62v8H2Z" fill="#1E4FBF"/>
<path d="M40 22c4-2 8-1 10 2" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round"/>
<path d="M44 33a2 2 0 1 0 0.01 0Z M50 30a1.5 1.5 0 1 0 0.01 0Z M54 36a1.5 1.5 0 1 0 0.01 0Z" fill="#FFFFFF"/>'''

# 16. Skull: bone white.
E['skull'] = '''
<path d="M32 4C18 4 8 14 8 28c0 8 4 13 8 16v8c0 3 2 5 5 5h22c3 0 5-2 5-5v-8c4-3 8-8 8-16C56 14 46 4 32 4Z" fill="#F2EEE6"/>
<path d="M22 24a7 7.5 0 1 0 0.01 0Z M42 24a7 7.5 0 1 0 0.01 0Z" fill="#1A1A22"/>
<path d="M32 36l-4 7h8Z" fill="#1A1A22"/>
<path d="M24 48v9M30 48v9M36 48v9M42 48v9" stroke="#1A1A22" stroke-width="2" fill="none"/>
<path d="M14 18c2-6 8-10 14-11" fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round" opacity="0.8"/>'''

# 17. Note: a music note over equaliser bars.
E['note'] = lg('n', '#FF4FD8', '#7A5CFF') + '''
<path d="M6 48h6v12H6Z M15 40h6v20h-6Z M24 52h6v8h-6Z M33 44h6v16h-6Z M42 36h6v24h-6Z M51 46h6v14h-6Z" fill="#2FE3FF" opacity="0.55"/>
<path d="M26 8l26-6v30a8 7 0 1 1-6-6.8V14l-14 3.4V40a8 7 0 1 1-6-6.8Z" fill="url(#n)"/>'''

# 18. Coffee: a steaming mug.
E['coffee'] = '''
<path d="M24 4c-4 4 4 6 0 10M32 2c-4 4 4 6 0 10M40 4c-4 4 4 6 0 10" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" opacity="0.75"/>
<path d="M48 26h4a8 8 0 0 1 0 16h-5v-5h5a3 3 0 0 0 0-6h-4Z" fill="#E8DCC8"/>
<path d="M10 20h40v26c0 7-6 12-13 12H23c-7 0-13-5-13-12Z" fill="#F7F1E6"/>
<path d="M14 24h32v4H14Z" fill="#6B3E1F"/>
<path d="M22 38c4-6 12-6 16 0c-4 4-12 4-16 0Z" fill="#E0245E" opacity="0.85"/>
<path d="M10 20h40v4H10Z" fill="#D8CBB4"/>'''

# 19. Satellite: panels and a dish, Uplink's own.
E['satellite'] = '''
<path d="M4 26l14-14l6 6l-14 14Z" fill="#2E6CFF"/>
<path d="M40 46l14-14l6 6l-14 14Z" fill="#2E6CFF"/>
<path d="M8 26l10-10M12 30l10-10M44 46l10-10M48 50l10-10" stroke="#9EC2FF" stroke-width="1.5" fill="none"/>
<path d="M22 22l6-6l20 20l-6 6Z" fill="#C9D2E3"/>
<path d="M24 34c-6 6-6 14-2 18c4 4 12 4 18-2Z" fill="#E8EDF5"/>
<path d="M24 34l16 16" stroke="#8A93A8" stroke-width="2" fill="none"/>
<path d="M31 43l-9 9" stroke="#8A93A8" stroke-width="2.5" stroke-linecap="round" fill="none"/>
<path d="M20 54a3 3 0 1 0 0.01 0Z" fill="#FF4D6D"/>
<path d="M12 46c-2 2-3 6-2 9M8 44c-3 3-5 9-3 14" stroke="#FF4D6D" stroke-width="2" fill="none" stroke-linecap="round" opacity="0.8"/>'''

# 20. Terminal: a window with a prompt.
E['terminal'] = '''
<path d="M6 10h52a4 4 0 0 1 4 4v36a4 4 0 0 1-4 4H6a4 4 0 0 1-4-4V14a4 4 0 0 1 4-4Z" fill="#11151C"/>
<path d="M6 10h52a4 4 0 0 1 4 4v4H2v-4a4 4 0 0 1 4-4Z" fill="#2B313D"/>
<path d="M8 14a2 2 0 1 0 0.01 0Z" fill="#FF5F56"/>
<path d="M14 14a2 2 0 1 0 0.01 0Z" fill="#FFBD2E"/>
<path d="M20 14a2 2 0 1 0 0.01 0Z" fill="#27C93F"/>
<path d="M12 28l9 7l-9 7" fill="none" stroke="#39FF88" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M26 40h14v3.5H26Z" fill="#39FF88"/>'''

def svg(name, size=256):
    body = E[name]
    # A few shorthands the converter understands, turned into real SVG transforms for the preview.
    import re
    def fix(m):
        attrs = m.group(0)
        t = []
        for kind, val in re.findall(r'transform-(rotate|scale|shift)="([^"]+)"', attrs):
            if kind == 'rotate': t.append(f'rotate({val})')
            if kind == 'scale': t.append(f'scale({val})')
            if kind == 'shift': t.append(f'translate({val.replace(" ", ",")})')
        attrs = re.sub(r'\s*transform-(rotate|scale|shift)="[^"]+"', '', attrs)
        return attrs.replace('<path', f'<path transform="{" ".join(t)}"', 1) if t else attrs
    body = re.sub(r'<path[^>]*>', fix, body)
    defs = ''.join(re.findall(r'<linearGradient.*?</linearGradient>', body, re.S))
    body = re.sub(r'<linearGradient.*?</linearGradient>', '', body, flags=re.S)
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="{size}" height="{size}"><defs>{defs}</defs>{body}</svg>'

if __name__ == '__main__':
    out = sys.argv[1]
    for k in E:
        open(os.path.join(out, f'{k}.svg'), 'w').write(svg(k))
    print(len(E), 'emblems')
