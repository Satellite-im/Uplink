#!/usr/bin/env python3
"""Sends lines to the Mac app under integration_test/perf_app_test.dart and prints what it answers.

    tool/perf/drive.py <PERF_DIR> "dump" "tap key welcome-continue" ...
    tool/perf/drive.py <PERF_DIR> -f steps.txt

Each line is one of the test's commands. It waits until the app says it is done with them (ten minutes at most).
"""
import os, sys, time

d = sys.argv[1]
lines = open(sys.argv[3]).read().splitlines() if sys.argv[2] == '-f' else sys.argv[2:]
out, done, cmd = os.path.join(d, 'out.log'), os.path.join(d, 'done'), os.path.join(d, 'cmd')
at = os.path.getsize(out) if os.path.exists(out) else 0
if os.path.exists(done):
    os.remove(done)
with open(cmd + '.tmp', 'w') as f:
    f.write('\n'.join(lines) + '\n')
os.rename(cmd + '.tmp', cmd)
end = time.time() + float(os.environ.get('PERF_WAIT', '600'))
while not os.path.exists(done) and time.time() < end:
    time.sleep(0.2)
if os.path.exists(out):
    with open(out) as f:
        f.seek(at)
        sys.stdout.write(f.read())
if not os.path.exists(done):
    print('NOT DONE in time')
    sys.exit(1)
