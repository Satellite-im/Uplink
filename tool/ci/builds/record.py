#!/usr/bin/env python3
"""What came of one build, as a file the last job reads (tool/ci/builds/report.py). Run by every job at its end, whether
or not the build held:

    python3 record.py KEY --built OUTCOME [--opened OUTCOME] [--size FILE …] [--say WORDS]

KEY is one of report.py's BUILDS. An OUTCOME is a step's own (success, failure, skipped, cancelled, or nothing where the
step was never reached). --size may name several files, KEY-of-the-size=path, where one build makes more than one
download. Written to $RUNNER_TEMP/record-<KEY>.json.
"""
import argparse, json, os

a = argparse.ArgumentParser()
a.add_argument('key')
a.add_argument('--built')
a.add_argument('--opened')
a.add_argument('--size', action='append', default=[])
a.add_argument('--say')
o = a.parse_args()

said = {'key': o.key}
for name in ('built', 'opened', 'say'):
    if getattr(o, name):
        said[name] = getattr(o, name)
sizes = {}
for s in o.size:
    key, _, path = s.rpartition('=')
    if os.path.exists(path):
        with open(path) as f:
            sizes[key or o.key] = json.load(f)
if sizes:
    said['sizes'] = sizes
out = os.path.join(os.environ.get('RUNNER_TEMP', '.'), f'record-{o.key}{"-opened" if o.built is None else ""}.json')
with open(out, 'w') as f:
    json.dump(said, f, indent=1)
print(out, {k: v for k, v in said.items() if k != 'sizes'})
