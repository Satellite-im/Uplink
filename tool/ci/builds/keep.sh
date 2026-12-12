#!/usr/bin/env bash
# What tool/ci/messaging-builds.yml remembers from one run to the next: each release's sizes and counts, one file on the
# results branch the statuses are on ($CI_STATUS, ci-status unless a trial says otherwise; tool/ci/ci-status.sh), at
# builds/Uplink.json.
#
#     bash tool/ci/builds/keep.sh get <file>     what was kept, or {} where nothing is
#     bash tool/ci/builds/keep.sh put <file>     kept, on top of whatever else is there by then
#
# Nothing is checked out. Only this workflow writes the file, and never two runs of it at once.
set -euo pipefail
what="${1:?get or put}" file="${2:?a file}"
branch="${CI_STATUS:-ci-status}" at=builds/Uplink.json
there() { git fetch -q --depth 1 origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2>/dev/null; }
if [ "$what" = get ]; then
  mkdir -p "$(dirname "$file")"
  { there && git show "refs/remotes/origin/$branch:$at" > "$file" 2>/dev/null; } || echo '{}' > "$file"
  exit 0
fi
GIT_INDEX_FILE="$(mktemp -d)/index"
export GIT_INDEX_FILE
export GIT_AUTHOR_NAME='github-actions[bot]' GIT_AUTHOR_EMAIL='41898282+github-actions[bot]@users.noreply.github.com'
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
for attempt in 1 2 3 4 5 6 7 8; do
  parent=()
  if there; then git read-tree "refs/remotes/origin/$branch"; parent=(-p "refs/remotes/origin/$branch"); else git read-tree --empty; fi
  git update-index --add --cacheinfo "100644,$(git hash-object -w "$file"),$at"
  made=$(git commit-tree "$(git write-tree)" ${parent[@]+"${parent[@]}"} -m "Uplink builds: sizes and counts")
  if git push -q origin "$made:refs/heads/$branch"; then echo "$branch: $at"; exit 0; fi
  sleep $((attempt + RANDOM % 5))
done
echo "Not kept: $branch kept moving." >&2
exit 1
