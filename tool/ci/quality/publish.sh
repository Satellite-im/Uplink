#!/usr/bin/env bash
# Puts the files in a folder on glyph's results branch, all in one commit (tool/ci/messaging-quality.yml):
#
#     bash publish.sh out "Uplink's code quality: 0.13.62"
#
# $RESULTS names the branch (ci-status, a trial's ci-status-trial), made where there is none yet. Files of the same name
# are replaced and everything else on it is left alone. Several workflows write there, so a push refused because the
# branch moved on is made again on top of it. Nothing is checked out: the commit is made from an index of its own, and the
# checkout's own credentials push it (permissions: contents: write). tool/ci/ci-status.sh does the same for one file.
set -euo pipefail

[ "$#" -eq 2 ] || { echo "Usage: publish.sh <folder> <what the commit says>" >&2; exit 64; }
: "${RESULTS:?RESULTS names the results branch}"
folder="$(cd "$1" && pwd)" says="$2"
# The branch holds paths from its top; `git update-index` in a folder of the checkout would put them under that.
cd "$(git rev-parse --show-toplevel)"

GIT_INDEX_FILE="$(mktemp -d)/index"
export GIT_INDEX_FILE
export GIT_AUTHOR_NAME='github-actions[bot]' GIT_AUTHOR_EMAIL='41898282+github-actions[bot]@users.noreply.github.com'
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

for attempt in 1 2 3 4 5 6 7 8; do
  parent=()
  if git fetch -q --depth 1 origin "+refs/heads/$RESULTS:refs/remotes/origin/$RESULTS" 2>/dev/null; then
    git read-tree "refs/remotes/origin/$RESULTS"
    parent=(-p "refs/remotes/origin/$RESULTS")
  else
    git read-tree --empty
  fi
  (cd "$folder" && find . -type f) | sed 's#^\./##' | while read -r file; do
    git update-index --add --cacheinfo "100644,$(git hash-object -w "$folder/$file"),$file"
  done
  made=$(git commit-tree "$(git write-tree)" ${parent[@]+"${parent[@]}"} -m "$says")
  if git push -q origin "$made:refs/heads/$RESULTS"; then
    echo "$RESULTS: $says"
    exit 0
  fi
  echo "$RESULTS moved on; again on top of it ($attempt)." >&2
  sleep $((attempt + RANDOM % 5))
done
echo "Not published: $RESULTS kept moving." >&2
exit 1
