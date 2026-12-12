#!/usr/bin/env bash
# Starts a built Mac app as a person would and looks at it twenty seconds later, as the Windows and Linux releases are
# tried: still up, with a window, and nothing of it crashed.
#
#     bash tool/ci/builds/open-mac.sh "build/ci-mac/Uplink.app" [picture.png]
set -euo pipefail
app="$1" picture="${2:-}"
here=$(cd "$(dirname "$0")" && pwd)
program="$app/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")"
log="$RUNNER_TEMP/open-mac.log"
crashes="$HOME/Library/Logs/DiagnosticReports"
before=$(ls "$crashes" 2>/dev/null | wc -l)

"$program" > "$log" 2>&1 &
pid=$!
sleep 20
said() { echo "What it said:"; tail -60 "$log"; }
if ! kill -0 "$pid" 2>/dev/null; then wait "$pid" && code=0 || code=$?; echo "x it closed by itself (exit $code)"; said; exit 1; fi
windows=$(swift "$here/window.swift" "$pid") || { echo "x it is running with no window"; said; kill "$pid"; exit 1; }
echo "running, window $windows"
[ -z "$picture" ] || screencapture -x "$picture" || echo "(no picture: the runner would not take one)"
kill "$pid"; wait "$pid" 2>/dev/null || true
[ "$(ls "$crashes" 2>/dev/null | wc -l)" -le "$before" ] || { echo "x it left a crash report"; ls -t "$crashes" | head -1; said; exit 1; }
# An error nothing caught: Flutter prints these, in a release build too.
if grep -E 'Unhandled Exception|EXCEPTION CAUGHT|Failed to load dynamic library' "$log"; then echo "x it opened with an error"; said; exit 1; fi
