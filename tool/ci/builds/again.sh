#!/usr/bin/env bash
# Runs a build, and runs it again where what stopped it was someone else's server: Maven Central turns a runner away for
# a while ("429 Too Many Requests"; runners share their addresses with everyone), and what was fetched by then is kept,
# so the next try goes on from there. A build that fails of itself is not tried twice.
#
#     bash tool/ci/builds/again.sh flutter build apk --release
set -uo pipefail
log=$(mktemp)
for wait in 60 150 300 0; do
  "$@" 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  [ "$code" = 0 ] && exit 0
  if [ "$wait" = 0 ] || ! grep -qE 'status code (429|5[0-9][0-9])|Too Many Requests|Connection reset|Connection timed out|Read timed out|while downloading artifacts from the network|CDN: trunk .*(429|5[0-9][0-9])' "$log"; then exit "$code"; fi
  echo "::notice::Stopped by a server that would not answer; again in $wait seconds."
  sleep "$wait"
done
