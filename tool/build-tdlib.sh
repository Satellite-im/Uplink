#!/bin/sh
# Builds TDLib's JSON client (libtdjson), Telegram's own client library, into build/tdlib as it always was:
#
#   sh tool/build-tdlib.sh mac        build/tdlib/mac/libtdjson.dylib        (Apple silicon)
#   sh tool/build-tdlib.sh android    build/tdlib/android/arm64-v8a/libtdjson.so
#
# How it is built is with the other networks' helpers since 2026-12-11 (sidecar/telegram/build-tdlib.sh, in
# uplink-bridges), when Telegram became a plugin like them (Matt: "I'd like to move telegram and signal to bridge
# plugins as well instead of baking them in by default"; "make sure the plugins and bridges are all in their own
# respective monorepos"). This runs that one, with this checkout's build folder.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
[ -f "$ROOT/sidecar/telegram/build-tdlib.sh" ] || { echo "x sidecar/telegram is not here: git submodule update --init sidecar" >&2; exit 1; }
TDLIB_WORK="$ROOT/build/tdlib" exec sh "$ROOT/sidecar/telegram/build-tdlib.sh" "$@"
