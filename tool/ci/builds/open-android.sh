#!/usr/bin/env bash
# Installs the phone's APK on the emulator (emulator.sh) and opens it: still running, on the screen, with nothing thrown.
#
#     bash tool/ci/builds/open-android.sh app-release.apk [picture.png]
#
# The APK is for arm64 alone, as released (the phones it is for), and a runner that can run an emulator is x86-64: Google's
# own images of these versions carry a translator for arm64's code, so the very file is what is opened, slowly.
set -euo pipefail
apk="$1" picture="${2:-}"
id=com.infamousvague.ghostmessaging
adb="$ANDROID_HOME/platform-tools/adb"

"$adb" install -r -g "$apk"
"$adb" logcat -c
"$adb" shell monkey -p "$id" -c android.intent.category.LAUNCHER 1 > /dev/null
# What the phone kept of a crash, what became of the app's process, and the app's own last lines.
said() {
  echo "What it said:"
  "$adb" logcat -d -b crash -v brief | tail -90
  "$adb" logcat -d -b system,events -v brief | grep -E "$id" | grep -iE 'died|kill|crash|anr|exit' | tail -12 || true
  [ -z "$pid" ] || "$adb" logcat -d -b main -v brief --pid="$pid" | tail -60
}
up= pid=
for _ in $(seq 24); do
  sleep 5
  pid=$("$adb" shell pidof "$id" | tr -d '\r' || true)
  if [ -n "$pid" ] && "$adb" shell dumpsys window | grep -q "mCurrentFocus.*$id"; then up=1; break; fi
done
sleep 30
[ -z "$picture" ] || "$adb" exec-out screencap -p > "$picture" || true
now=$("$adb" shell pidof "$id" | tr -d '\r' || true)
echo "Its processes, $pid when it came to the screen:"
"$adb" shell ps -A -o PID,PPID,ETIME,ARGS | grep -F "$id" || true
[ -n "$up" ] || { echo "x it never came to the screen: $("$adb" shell dumpsys window | grep mCurrentFocus | head -1)"; said; exit 1; }
# The first is asked after alone: for a while after it opens there may be a child of it too, under the same name.
[[ " $now " == *" $pid "* ]] || { echo "x it closed by itself (it was process $pid, and now ${now:-none})"; said; exit 1; }
if "$adb" logcat -d | grep -E 'FATAL EXCEPTION|Unhandled Exception|ANR in '"$id"; then echo "x it opened with an error"; said; exit 1; fi
# What a release leaves out and a debug build has: a part that can't be made for want of its constructor (R8) says so once
# and is missing from then on, with nothing thrown.
missing=$("$adb" logcat -d --pid="$pid" | grep -oE 'Could not instantiate [A-Za-z0-9_.]+' | sed 's/.*\.//' | sort -u | paste -sd ' ' - || true)
[ -z "$missing" ] || echo "::warning title=Android opens without some of its parts::Left out by the release build's shrinking: $missing"
echo "running, on the screen"
"$adb" emu kill > /dev/null 2>&1 || true
