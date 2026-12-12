#!/usr/bin/env python3
"""How big a built app is, and what it is made of, as one JSON file tool/ci/builds/report.py reads.

    python3 measure.py OUT.json --download FILE            an installer or archive: its bytes; and, where it is a zip
                                                           (an APK, an .ipa), what each part takes up packed in it
    python3 measure.py OUT.json --download FILE --folder DIR
                                                           the same file, and what it installs, part by part
    python3 measure.py OUT.json --bytes N --folder DIR     a download whose size was measured elsewhere (a first visit)

A part is a library or program by its own name, or one of the app's folders of assets; the ones under 1% go together
as "the rest". In a folder, files that are there more than once, byte for byte, are said too (`copies`: what the second
ones take up). Standard library alone.
"""
import argparse, hashlib, json, os, re, sys, zipfile

LIBRARY = re.compile(r'([^/]+)\.(so|dylib|dll|exe)(\.[0-9.]+)?$', re.I)
BUNDLE = re.compile(r'(?:^|/)([^/]+)\.(framework|appex|systemextension|bundle)/')


def part_of(path):
    """The part the file at [path] (with /s, from the top of the app) belongs to."""
    p = path.replace('\\', '/')
    at = re.search(r'flutter_assets/(.*)$', p) or re.match(r'assets/(.*)$', p)
    if at:
        inside = at.group(1).split('/')
        if inside[0] == 'assets' and len(inside) > 2:
            return f'assets/{inside[1]}'
        if inside[0] == 'packages' and len(inside) > 2:
            return f"{inside[1]}'s assets"
        return 'assets, other'
    b = BUNDLE.search(p)
    if b and b.group(1) not in ('App',):
        return b.group(1)
    if b:
        return "the app's Dart code"
    lib = LIBRARY.search(p)
    if lib:
        name = p.rsplit('/', 1)[-1]
        # Flutter's own name for the app's compiled Dart, on Android and Linux (libapp.so) and Windows (app.so).
        return "the app's Dart code" if name in ('libapp.so', 'app.so') else name
    if re.search(r'classes\d*\.dex$', p):
        return 'Java and Kotlin code'
    if 'canvaskit/' in p:
        return "Flutter's engine (CanvasKit)"
    if re.search(r'main\.dart(\.[0-9a-f]+)?\.js', p):
        return "the app's Dart code"
    top = p.split('/')
    if 'MacOS' in top:
        return "the app's own program"
    if 'Helpers' in top:
        return f'helper {top[-1]}'
    return 'resources' if top[0] in ('res', 'Contents', 'META-INF', 'lib', 'data') or len(top) == 1 else top[0]


def files_of(folder):
    """Every file under [folder] once (a link is not followed, nor counted), as (path from the top, bytes)."""
    for at, dirs, names in os.walk(folder):
        dirs[:] = [d for d in dirs if not os.path.islink(os.path.join(at, d))]
        for n in names:
            full = os.path.join(at, n)
            if not os.path.islink(full):
                yield os.path.relpath(full, folder).replace(os.sep, '/'), os.path.getsize(full)


def copies_in(folder):
    """What the second and later copies of the same file take up in all, and the names of the biggest."""
    sizes = {}
    for path, size in files_of(folder):
        if size >= 64 * 1024:
            sizes.setdefault(size, []).append(path)
    total, names = 0, []
    for size, paths in sorted(sizes.items(), reverse=True):
        seen = set()
        for p in sorted(paths) if len(paths) > 1 else []:
            with open(os.path.join(folder, p), 'rb') as f:
                digest = hashlib.sha256(f.read()).digest()
            if digest in seen:
                total += size
                names.append(p.rsplit('/', 1)[-1])
            seen.add(digest)
    return total, names


def grouped(files):
    parts, total = {}, 0
    for path, size in files:
        total += size
        parts[part_of(path)] = parts.get(part_of(path), 0) + size
    big = sorted(((n, s) for n, s in parts.items() if s >= total / 100), key=lambda x: -x[1])
    rest = total - sum(s for _, s in big)
    return total, [{'name': n, 'bytes': s} for n, s in big] + ([{'name': 'the rest', 'bytes': rest}] if rest else [])


def main():
    a = argparse.ArgumentParser()
    a.add_argument('out')
    a.add_argument('--download')
    a.add_argument('--bytes', type=int)
    a.add_argument('--folder')
    o = a.parse_args()
    said = {}
    if o.download:
        said['download'] = os.path.getsize(o.download)
    elif o.bytes:
        said['download'] = o.bytes
    if o.folder:
        said['installed'], said['parts'] = grouped(files_of(o.folder))
        said['partsOf'] = 'installed'
        total, names = copies_in(o.folder)
        if total:
            said['copies'] = {'bytes': total, 'files': names[:12]}
    elif o.download and zipfile.is_zipfile(o.download):
        with zipfile.ZipFile(o.download) as z:
            inside = [i for i in z.infolist() if not i.is_dir()]
            said['installed'] = sum(i.file_size for i in inside)
            said['parts'] = grouped((i.filename, i.compress_size) for i in inside)[1]
            said['partsOf'] = 'download'
    if not said or not any(said.values()):
        sys.exit(f'nothing measured: {o}')
    with open(o.out, 'w') as f:
        json.dump(said, f, indent=1)
    mb = lambda n: f'{n / 1048576:.1f} MB'
    print(', '.join(f'{k} {mb(said[k])}' for k in ('download', 'installed') if k in said))
    if 'copies' in said:
        print(f"  {mb(said['copies']['bytes'])} of it second copies of the same files: {', '.join(said['copies']['files'])}")
    for p in said.get('parts', []):
        print(f"  {mb(p['bytes']):>9}  {p['name']}")


if __name__ == '__main__':
    main()
