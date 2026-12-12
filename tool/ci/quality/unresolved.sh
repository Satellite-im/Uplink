#!/usr/bin/env bash
# `flutter pub get` in every Dart package of ours, for the code quality report (tool/ci/messaging-quality.yml). A package
# whose versions can't be solved goes in $RAW/dart-unresolved.json with the reason pub gives: nothing in it can be
# analyzed, so that is its one warning. Anything else that goes wrong (the network, the app itself) fails the job.
set -euo pipefail
: "${RAW:?RAW names the folder the tools say things into}"
mkdir -p "$RAW"
unresolved='[]'
for pubspec in $(git ls-files '*pubspec.yaml' | grep -vE '(^|/)third_party/|^tool/ci/quality/'); do
  folder=$(dirname "$pubspec")
  echo "== $folder"
  for attempt in 1 2 3; do
    if said=$(cd "$folder" && flutter pub get 2>&1); then
      said=
      break
    fi
    if [ "$folder" != . ] && grep -q 'version solving failed' <<< "$said"; then
      why=$(grep -m1 'version solving failed' <<< "$said" | sed -E 's/^So, b/B/')
      unresolved=$(jq -c --arg folder "$folder" --arg why "$why" '. + [{folder: $folder, why: $why}]' <<< "$unresolved")
      echo "$why"
      said=
      break
    fi
    sleep $((attempt * 5))
  done
  [ -z "$said" ] || { echo "$said" >&2; exit 1; }
done
echo "$unresolved" > "$RAW/dart-unresolved.json"
