#!/usr/bin/env bash
# Installs a Simulator build and opens it: still running half a minute later, with nothing uncaught in its log.
#
#     bash tool/ci/builds/open-ios.sh build/ios/iphonesimulator/Runner.app [picture.png]
#
# The newest iPhone of the newest iOS the runner has, so nothing here names one that goes out of date.
set -euo pipefail
app="$1" picture="${2:-}"
id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
read -r device name < <(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
all = json.load(sys.stdin)["devices"]
runtime = lambda r: [int(n) for n in re.findall(r"\d+", r.rsplit("iOS", 1)[-1])]
for r in sorted((r for r in all if "iOS" in r), key=runtime, reverse=True):
    plain = [d for d in all[r] if re.fullmatch(r"iPhone \d+", d["name"])]
    if plain:
        d = max(plain, key=lambda d: int(d["name"].split()[-1]))
        print(d["udid"], d["name"], "on", r.rsplit(".", 1)[-1])
        break')
[ -n "${device:-}" ] || { echo "x no iPhone in the Simulator"; exit 1; }
echo "On $name"
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl install "$device" "$app"
log="$RUNNER_TEMP/open-ios.log"
# A debug build's own words go to the standard output the launch is given.
started=$(xcrun simctl launch --stdout="$log" --stderr="$log" "$device" "$id")
pid=${started##*: }
echo "$started"
sleep 30
said() { echo "What it said:"; tail -60 "$log" 2>/dev/null || true; }
[ -z "$picture" ] || xcrun simctl io "$device" screenshot "$picture" > /dev/null 2>&1 || true
# A Simulator's programs are this Mac's own processes.
kill -0 "$pid" 2>/dev/null || { echo "x it closed by itself"; said; exit 1; }
if grep -E 'Unhandled Exception|EXCEPTION CAUGHT' "$log"; then echo "x it opened with an error"; said; exit 1; fi
echo "running half a minute on"
xcrun simctl shutdown "$device"
