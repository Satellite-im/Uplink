#!/usr/bin/env bash
# Whether an Uplink release is out: every feed an installed copy reads says [version] or later.
#
#     bash tool/ci/release-out.sh 0.13.62
#
# Exits 0 where it is, 1 where a feed still says an older one (or doesn't answer), saying which. The release goes out a
# platform at a time, and glyph's main holds it an hour or more before the last of them (the Windows and Linux builds are
# made from there), so tool/ci/messaging-e2e.yml asks this before it runs the live suite.
set -euo pipefail
version="${1:?which version}"
feeds="${FEEDS:-https://deepspaceshipping.co/mac.json https://deepspaceshipping.co/windows.json https://deepspaceshipping.co/linux.json https://deepspaceshipping.co/apk.json https://satellite.im/app/version.json}"
out=0
for feed in $feeds; do
  said=$(curl -fsS --max-time 20 --retry 2 "$feed" 2>/dev/null | jq -r '.version // empty' 2>/dev/null || true)
  if [ -n "$said" ] && [ "$(printf '%s\n%s\n' "$version" "$said" | sort -V | head -1)" = "$version" ]; then
    echo "$feed: $said"
  else
    echo "$feed: ${said:-no answer}, not $version yet"
    out=1
  fi
done
exit "$out"
