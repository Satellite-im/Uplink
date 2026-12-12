#!/usr/bin/env python3
"""Puts a run of tool/ci/messaging-builds.yml together: whether Uplink builds and opens everywhere, how big it is, and how
much work it does, each against the release before.

    python3 report.py RECORDS/ [--speed SPEED1.json SPEED2.json] --was KEPT/ --out KEPT/ --version 0.13.62

Reads what each job left (record-*.json: record.py, measure.py), and what the last run kept (KEPT/builds.json, from the
results branch). Writes KEPT/builds.json again with this version in it, KEPT/status.tsv (check, state, a few words: what
the README's badges say, which cut at 34 letters) and the run's summary, which says it in full. Ends with 1 where an app
doesn't build or open, or the phone's app is over the size it is to stay under: those alone turn a run red.

AGAINST WHAT. The last release measured, not the last run: a second run of the same version would otherwise compare it
with itself, and a growth said once would be gone.

HOW MUCH IS TOO MUCH. A download 2 MB bigger than the last release's (over the thirteen releases before 0.13.62 the
Windows installer never grew by more than 0.4 MB at once, nor Linux's two files together by more than 0.8), or 10 MB
bigger than twenty releases ago, however slowly. The web's first visit, 150 KB: someone waits for it. A count, more
than a tenth and more than 25 above the last release's, where this run counted the same twice.
"""
import argparse, glob, json, os, sys, time

# Every build there is, in the order they are said, and who makes it: this workflow, or the release's own (theirs).
BUILDS = {
    'android': 'Android',
    'mac': 'Mac',
    'ios': 'iPhone and iPad',
    'web': 'Web',
    'windows': 'Windows',
    'linux': 'Linux',
    'admin-web': 'Uplink Admin, web',
    'admin-mac': 'Uplink Admin, Mac',
    'admin-windows': 'Uplink Admin, Windows',
    'admin-linux': 'Uplink Admin, Linux',
    'relay-mac': 'Uplink Relay, Mac',
}
DOWNLOADS = {
    'android': 'Android',
    'mac-arm64': 'Mac, Apple silicon',
    'mac-x64': 'Mac, Intel',
    'mac': 'Mac, both in one',
    'ios': 'iPhone and iPad',
    'web': 'Web, a first visit',
    'windows': 'Windows',
    'linux': 'Linux (.deb)',
}
MB = 1048576
GREW, CREPT, CREPT_OVER = 2 * MB, 10 * MB, 20
GREW_WEB = 150 * 1024
# "it's okay as long as our app bundle stays under 200mb" (Matt, 2026-11-16); tool/release.mjs sends nothing over it.
MOST = {'android': 200 * MB}
MORE, MORE_LEAST = 0.10, 25


def size(n, sign=False):
    s = '+' if sign and n > 0 else ('-' if n < 0 else '')
    n = abs(n)
    return f'{s}{n / MB:.1f} MB' if n >= MB / 10 else f'{s}{n / 1024:.0f} KB'


def load(path, fallback):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return fallback


def builds(records):
    """Each build's line, how many hold, and the ones that don't in words."""
    rows, bad, unknown = [], [], []
    for key, name in BUILDS.items():
        mine = [r for r in records if r['key'] == key]
        built = next((r['built'] for r in mine if r.get('built')), None)
        opened = next((r['opened'] for r in mine if r.get('opened')), None)
        say = ' '.join(r['say'] for r in mine if r.get('say'))
        if built != 'success':
            (bad if built == 'failure' else unknown).append(f"{name} {'does not build' if built == 'failure' else 'was not built'}")
        elif opened == 'failure':
            bad.append(f'{name} does not open')
        elif opened != 'success':
            unknown.append(f'{name} was not opened')
        mark = lambda o: {'success': 'yes', 'failure': '**no**'}.get(o, 'not tried')
        rows.append(f'| {name} | {mark(built)} | {mark(opened) if built == "success" else ""} | {say} |')
    held = len(BUILDS) - len(bad) - len(unknown)
    short = f'{held} of {len(BUILDS)}'
    words = f'{short} build and open'
    if bad or unknown:
        words += ': ' + ', '.join(bad + unknown)
    return rows, ('failed' if bad else 'unknown' if unknown else 'passed'), words, short, bad


def sizes(now, history, version):
    """Each download's line, and what is too big."""
    before = [h for h in history if h['version'] != version and h.get('sizes')]
    rows, grew, over, badge = [], [], [], []
    for key, name in DOWNLOADS.items():
        if key not in now or 'download' not in now[key]:
            continue
        n = now[key]['download']
        past = [h for h in before if key in h['sizes']]
        last = past[-1] if past else None
        long_ago = past[-CREPT_OVER] if len(past) >= CREPT_OVER else None
        by = n - last['sizes'][key] if last else None
        most = GREW_WEB if key == 'web' else GREW
        if by is not None and by > most:
            grew.append(f"{name} {size(by, True)} since {last['version']}")
            badge.append(f"{name.split(',')[0]} {size(by, True)}")
        elif long_ago and n - long_ago['sizes'][key] > CREPT:
            grew.append(f"{name} {size(n - long_ago['sizes'][key], True)} since {long_ago['version']}")
            badge.append(f"{name.split(',')[0]} {size(n - long_ago['sizes'][key], True)}")
        if key in MOST and n > MOST[key]:
            over.append(f'{name} is {size(n)}, over the {size(MOST[key])} it is to stay under')
            badge.insert(0, f'{name} over {size(MOST[key])}')
        parts = [f"{p['name']} {size(p['bytes'])}" for p in now[key].get('parts', []) if p['name'] != 'the rest'][:6]
        inside = now[key].get('installed')
        twice = now[key].get('copies', {}).get('bytes', 0)
        if twice > MB:
            parts.append(f'**{size(twice)} is second copies of the same files**')
        rows.append(f"| {name} | {size(n)} | {size(by, True) if by else 'same' if by == 0 else 'first'} | {size(inside) if inside else ''} | {'; '.join(parts)} |")
    if not rows:
        return rows, 'unknown', 'nothing measured', 'not measured', over
    if over or grew:
        return rows, 'failed', '; '.join(over + grew), badge[0] + (f', {len(badge) - 1} more' if len(badge) > 1 else ''), over
    sizes = [f'{DOWNLOADS[k].split(",")[0]} {now[k]["download"] / MB:.0f} MB' for k in ('android', 'mac-arm64', 'windows', 'ios') if k in now]
    return rows, 'passed', f"nothing grew: {', '.join(sizes)}" if before else ', '.join(sizes), ', '.join(sizes[:2]), over


def speed(runs, history, version):
    """Each count's line, and what is more work than it was."""
    runs = [load(r, {}).get('steps') for r in runs]
    runs = [r for r in runs if r]
    if not runs:
        return [], 'unknown', 'not counted', 'not counted', None
    now, again = runs[0], runs[-1]
    before = next((h for h in reversed(history) if h['version'] != version and h.get('speed')), None)
    rows, more, unsteady = [], [], []
    for step, counts in now.items():
        for what, n in counts.items():
            if not isinstance(n, int):
                continue
            m = again.get(step, {}).get(what)
            steady = m == n
            if not steady:
                unsteady.append(f'{step}: {what} {n}, then {m}')
            was = (before or {}).get('speed', {}).get(step, {}).get(what)
            by = n - was if isinstance(was, int) else None
            # At rest nothing moves: one animation left running is a rise, where one widget more is not.
            rose = by is not None and (by > 0 if what == 'animations running' else by > MORE_LEAST and by > abs(was) * MORE)
            if steady and rose:
                names = {k: v - (before['speed'][step].get('most rebuilt') or {}).get(k, 0) for k, v in (counts.get('most rebuilt') or {}).items()} if what == 'rebuilt' else {}
                top = max(names, key=names.get) if names and max(names.values()) > 0 else None
                more.append(f'{step}: {what} {was} to {n}' + (f' (most of it {top})' if top else ''))
            rows.append(f"| {step} | {what} | {n}{'' if steady else ' (' + str(m) + ' the second time)'} | {'first' if by is None else 'same' if by == 0 else f'{by:+d}'} |")
    if more:
        return rows, 'failed', '; '.join(more), f"{len(more)} count{'s' if len(more) > 1 else ''} up", now
    steady_words = f'{len(rows)} counts' + (f', {len(unsteady)} unsteady' if unsteady else '')
    return rows, 'passed', (f"none above {before['version']}'s: {steady_words}" if before else f'first run: {steady_words}'), ('no more work' if before else f'{len(rows)} counts'), now


def main():
    a = argparse.ArgumentParser()
    a.add_argument('records')
    a.add_argument('--speed', nargs='*', default=[])
    a.add_argument('--was', required=True)
    a.add_argument('--out', required=True)
    a.add_argument('--version', required=True)
    a.add_argument('--commit', default='')
    o = a.parse_args()
    records = [load(p, None) for p in sorted(glob.glob(os.path.join(o.records, '**', 'record-*.json'), recursive=True))]
    records = [r for r in records if r]
    kept = load(os.path.join(o.was, 'builds.json'), {})
    history = kept.get('releases', [])

    build_rows, build_state, build_words, build_short, bad = builds(records)
    now = {}
    for r in records:
        now.update(r.get('sizes', {}))
    size_rows, size_state, size_words, size_short, over = sizes(now, history, o.version)
    speed_rows, speed_state, speed_words, speed_short, counted = speed(o.speed, history, o.version)

    this = {
        'version': o.version, 'commit': o.commit, 'at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
        'run': f"{os.environ.get('GITHUB_SERVER_URL', '')}/{os.environ.get('GITHUB_REPOSITORY', '')}/actions/runs/{os.environ.get('GITHUB_RUN_ID', '')}",
        'sizes': {k: v['download'] for k, v in now.items() if 'download' in v},
        **({'speed': counted} if counted else {}),
    }
    # A second run of a version takes the first's place, keeping what only the first had.
    earlier = next((h for h in history if h['version'] == o.version), {})
    this = {**earlier, **this, 'sizes': {**earlier.get('sizes', {}), **this['sizes']}}
    releases = [h for h in history if h['version'] != o.version] + [this]
    os.makedirs(o.out, exist_ok=True)
    with open(os.path.join(o.out, 'builds.json'), 'w') as f:
        json.dump({'releases': releases[-200:], 'parts': {**kept.get('parts', {}), **{k: v for k, v in now.items() if 'parts' in v}}}, f, indent=1)
    with open(os.path.join(o.out, 'status.tsv'), 'w') as f:
        for check, state, words in (('builds', build_state, build_short), ('size', size_state, size_short), ('speed', speed_state, speed_short)):
            f.write(f'{check}\t{state}\t{words[:34]}\n')

    summary = '\n'.join([
        f'## Uplink {o.version}', '',
        f'**Builds: {build_words}**', '', '| App | Builds | Opens | |', '|---|---|---|---|', *build_rows, '',
        f'**Size: {size_words}**', '', '| Download | Size | Since the last release | Installed | Largest parts |', '|---|---|---|---|---|', *size_rows, '',
        f'**Speed: {speed_words}**', '', '| Step | Count | Now | Since the last release |', '|---|---|---|---|', *speed_rows, '',
    ])
    print(summary)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as f:
            f.write(summary + '\n')
    for state, title, words in ((size_state, 'Size', size_words), (speed_state, 'Speed', speed_words)):
        if state == 'failed':
            print(f'::warning title={title}::{words}')
    if bad or over:
        print(f"::error title=Uplink {o.version}::{'; '.join(bad + over)}")
        sys.exit(1)


if __name__ == '__main__':
    main()
