#!/usr/bin/env bash
# An Android phone to open the app on, started and left running for the next step (open-android.sh). A step of its own, so
# a runner whose emulator won't start is said as "not tried", not as an app that doesn't open.
#
#     bash tool/ci/builds/emulator.sh
set -euo pipefail
IMAGE="system-images;android-34;google_apis;x86_64"
sdk="$ANDROID_HOME"
bin="$sdk/cmdline-tools/latest/bin"
log="$RUNNER_TEMP/emulator.log"
# Where the phone is kept, said to both: on a runner avdmanager writes it under ~/.config and the emulator looks in ~/.android.
export ANDROID_AVD_HOME="$RUNNER_TEMP/phones"
mkdir -p "$ANDROID_AVD_HOME"

# The emulator uses the runner's own virtualisation where this account may open it.
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm.rules > /dev/null
sudo udevadm control --reload-rules && sudo udevadm trigger --name-match=kvm
yes | "$bin/sdkmanager" --licenses > /dev/null 2>&1 || true
"$bin/sdkmanager" --install emulator platform-tools "$IMAGE" > /dev/null
echo no | "$bin/avdmanager" create avd -n phone -k "$IMAGE" -d pixel_7 --force > /dev/null
"$sdk/emulator/emulator" -avd phone -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -memory 4096 -cores 4 > "$log" 2>&1 &
pid=$!
adb="$sdk/platform-tools/adb"
booted=
for _ in $(seq 100); do
  kill -0 $pid 2>/dev/null || break
  [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && { booted=1; break; }
  sleep 3
done
[ -n "$booted" ] || { echo "x the emulator did not start"; tail -40 "$log"; exit 1; }
echo "Android $("$adb" shell getprop ro.build.version.release | tr -d '\r'), runs $("$adb" shell getprop ro.product.cpu.abilist | tr -d '\r')"
