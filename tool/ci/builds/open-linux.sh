#!/usr/bin/env bash
# Starts a built Linux app on a screen of its own and looks at it twenty seconds later, as the Linux release is tried:
# still up, and nothing uncaught in what it said. xvfb and imagemagick are needed.
#
#     bash tool/ci/builds/open-linux.sh <bundle>/uplink-admin [picture.png]
set -euo pipefail
program="$1" picture="${2:-$RUNNER_TEMP/open-linux.png}"
log="$RUNNER_TEMP/open-linux.log"
if ldd "$program" | grep 'not found'; then echo "x it asks for a library that isn't here"; exit 1; fi
code=0
xvfb-run -a -s '-screen 0 1280x800x24' bash -c '
  "$0" > "$1" 2>&1 & pid=$!
  sleep 20
  kill -0 $pid 2>/dev/null || exit 1
  import -window root "$2" || true
  kill $pid' "$program" "$log" "$picture" || code=$?
[ "$code" = 0 ] || { echo "x it closed by itself"; tail -60 "$log"; exit 1; }
if grep -E 'Unhandled Exception|EXCEPTION CAUGHT' "$log"; then echo "x it opened with an error"; tail -60 "$log"; exit 1; fi
echo "running"
