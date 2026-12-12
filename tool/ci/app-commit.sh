#!/usr/bin/env bash
# The app's commit that glyph's messaging/ holds, as a run should name it: glyph's own commit means nothing in the app.
#
#     commit=$(bash tool/ci/app-commit.sh)
#
#   1. The one glyph's commit names, as a release's push does: "Uplink 0.13.61 (UplinkMessenger/Uplink 99908a2a…)",
#      "Uplink 0.13.60 (c29b4509)". Only after "Uplink": a push of workflows can name another repository's commit.
#   2. On main, the release's tag in the public repository (v0.13.62, from pubspec.yaml). Where the release isn't out
#      yet there is none.
#   3. glyph's, marked so: "glyph:ae401fb3".
set -euo pipefail

named=$(git log -1 --format=%B | grep -oE 'Uplink( [0-9][0-9.]*)? \(?[0-9a-f]{8,40}\b' | head -1 | grep -oE '[0-9a-f]{8,40}$' || true)
if [ -z "$named" ] && [ "${GITHUB_REF_NAME:-}" = main ]; then
  version=$(sed -nE 's/^version: *([^ +]+).*/\1/p' pubspec.yaml)
  named=$(git ls-remote https://github.com/UplinkMessenger/Uplink "refs/tags/v$version" "refs/tags/v$version^{}" 2>/dev/null | tail -1 | cut -f1 || true)
fi
if [ -n "$named" ]; then
  printf '%s\n' "${named:0:8}"
else
  echo "glyph:$(git rev-parse --short=8 HEAD)"
fi
