#!/usr/bin/env bash
# What came of the release's own Windows or Linux build of this version (glyph's messaging-windows.yml and
# messaging-linux.yml, which build, install and open what they make), and how big what it made is: the download, and what
# it puts on a computer. Each on its own kind of runner, since only Windows can run a Windows installer.
#
#     bash tool/ci/builds/released.sh windows|linux          needs GH_TOKEN (actions: read)
#
# A build of another version is not this one's: it is said as not tried, and nothing is measured.
set -euo pipefail
key="${1:?windows or linux}"
here=tool/ci/builds
python=$(command -v python3 || command -v python)
temp="$RUNNER_TEMP"
native() { printf '%s' "$1"; }
if [ "$key" = windows ]; then temp=$(cygpath -u "$RUNNER_TEMP") python=python; native() { cygpath -w "$1"; }; fi
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
commit=$(git rev-parse HEAD)
record() { "$python" "$here/record.py" "$key" "$@"; }

# The last run on main that wasn't cancelled; waited for (20 minutes) where it is still going.
run=
for _ in $(seq 40); do
  run=$(gh run list -R "$GITHUB_REPOSITORY" -w "messaging-$key.yml" -b main -L 5 --json databaseId,status,conclusion,headSha,url --jq '[.[] | select(.conclusion != "cancelled")][0] // empty | [.databaseId, .status, (.conclusion | if . == "" then "none" else . end), .headSha, .url] | @tsv')
  [ -n "$run" ] && [ "$(cut -f2 <<< "$run")" != completed ] || break
  sleep 30
done
IFS=$'\t' read -r id status conclusion sha url <<< "$run" || true
echo "$key: run ${id:-none} ${status:-} ${conclusion:-}"
if [ "${conclusion:-}" = failure ] && [ "$sha" = "$commit" ]; then record --built failure --say "[The release's own build]($url)."; exit 0; fi
if [ "${conclusion:-}" != success ]; then record --built skipped --say "The release's own build has not ended well for this version."; exit 0; fi

into="$temp/released-$key"
mkdir -p "$into"
gh run download "$id" -R "$GITHUB_REPOSITORY" -D "$(native "$into")" -p "ghost-messaging-$key" -p "ghost-messaging-$key-$version" || true
if [ "$key" = windows ]; then
  file=$(find "$into" -name ghost-messaging-setup.exe | head -1)
else
  file=$(find "$into" -name "ghost-messaging_${version}_amd64.deb" | head -1)
fi
if [ -z "$file" ]; then record --built skipped --say "The [last one]($url) was of another version."; exit 0; fi

if [ "$key" = windows ]; then
  pwsh -NoProfile -Command "\$p = Start-Process -FilePath '$(native "$file")' -ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' -PassThru; \$p.WaitForExit(); exit \$p.ExitCode"
  folder="$(cygpath -u "$LOCALAPPDATA")/Programs/Ghost Messaging"
else
  dpkg-deb -x "$file" "$into/unpacked"
  folder="$into/unpacked/opt/ghost-messaging"
fi
size="$temp/released-$key.json"
"$python" "$here/measure.py" "$(native "$size")" --download "$(native "$file")" --folder "$(native "$folder")"
record --built success --opened success --size "$(native "$size")" --say "[The release's own build]($url)."
