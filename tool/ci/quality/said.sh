#!/usr/bin/env bash
# Runs a tool for the code quality report and keeps what it says (tool/ci/messaging-quality.yml):
#
#     bash said.sh oxlint.json 1 oxlint -f json …
#
# keeps what oxlint prints as $RAW/oxlint.json. The number is the highest exit code that is still an answer: most of
# these end with 1 when they found something. A tool that ends with more leaves $RAW/oxlint.json.failed beside it, and
# the report says it was not measured rather than that it found nothing. The job goes on to the next tool either way, and
# its last step, `said.sh --all`, fails it if any of them didn't run.
set -uo pipefail
: "${RAW:?RAW names the folder the tools say things into}"

if [ "${1:-}" = --all ]; then
  shopt -s nullglob
  failed=("$RAW"/*.failed)
  [ "${#failed[@]}" -eq 0 ] && { echo "Every tool ran."; exit 0; }
  for f in "${failed[@]}"; do echo "::error::$(basename "$f" .failed): $(cat "$f")"; done
  exit 1
fi

[ "$#" -ge 3 ] || { echo "Usage: said.sh <file> <highest exit code that is an answer> <command…>" >&2; exit 64; }
file="$1" most="$2"
shift 2
mkdir -p "$RAW"
began=$SECONDS
"$@" > "$RAW/$file"
code=$?
if [ "$code" -gt "$most" ]; then
  echo "$(basename "$1") ended with $code" | tee "$RAW/$file.failed"
else
  echo "$file: $(wc -c < "$RAW/$file" | tr -d ' ') bytes, $((SECONDS - began)) s, ended with $code"
fi
