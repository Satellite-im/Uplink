#!/usr/bin/env bash
# Makes an Ubuntu runner look enough like the Mac the phone's app is released from that the release's own scripts run
# on it as they are (tool/build-p2p.sh, tool/build-*sidecar.sh, sidecar/telegram/build-tdlib.sh), so what is tried is
# what a release runs:
#
#   - the Android SDK at ~/Library/Android/sdk, with the one NDK a release uses (the scripts that take "the newest" would
#     take the runner's, which is newer);
#   - the NDK's tools under the name they have on a Mac (darwin-x86_64), which TDLib's script asks for;
#   - `brew --prefix openssl@3`, which it asks too, answered with the system's own OpenSSL (libssl-dev).
#
# And room: what a runner carries and this has no use for goes, since the builds need some 15 GB.
set -euo pipefail
NDK=28.2.13676358
sdk="${ANDROID_HOME:?the runner has an Android SDK}"

sudo rm -rf /usr/share/dotnet /usr/local/.ghcup /opt/ghc /opt/hostedtoolcache/CodeQL /usr/local/share/boost "$sdk"/ndk/* &
yes | "$sdk/cmdline-tools/latest/bin/sdkmanager" --licenses > /dev/null 2>&1 || true
wait
"$sdk/cmdline-tools/latest/bin/sdkmanager" --install "ndk;$NDK" > /dev/null
[ "$(ls "$sdk/ndk")" = "$NDK" ] || { echo "x more than one NDK: $(ls "$sdk/ndk")" >&2; exit 1; }

mkdir -p "$HOME/Library/Android"
ln -sfn "$sdk" "$HOME/Library/Android/sdk"
ln -sfn linux-x86_64 "$sdk/ndk/$NDK/toolchains/llvm/prebuilt/darwin-x86_64"

sudo apt-get update -q > /dev/null
sudo apt-get install -yq gperf libssl-dev zlib1g-dev protobuf-compiler > /dev/null
mkdir -p "$RUNNER_TEMP/as-a-mac"
cat > "$RUNNER_TEMP/as-a-mac/brew" <<'BREW'
#!/bin/sh
[ "$*" = "--prefix openssl@3" ] && { echo /usr; exit 0; }
echo "brew $* is not answered here (tool/ci/builds/like-the-mac.sh)" >&2
exit 1
BREW
chmod +x "$RUNNER_TEMP/as-a-mac/brew"
echo "$RUNNER_TEMP/as-a-mac" >> "$GITHUB_PATH"

# The runner's own idea of an NDK is one of those taken away.
for name in ANDROID_NDK ANDROID_NDK_HOME ANDROID_NDK_ROOT ANDROID_NDK_LATEST_HOME; do echo "$name=$sdk/ndk/$NDK" >> "$GITHUB_ENV"; done
df -h / | tail -1
