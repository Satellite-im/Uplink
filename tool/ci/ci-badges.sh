#!/usr/bin/env bash
# Draws the badges on glyph's results branch from the status files there (tool/ci/badges.mjs), and pushes them.
#
#     bash tool/ci/ci-badges.sh [a folder of <repo>/<check>.json to put in status/ first]
#
# $CI_STATUS names the branch: ci-status, unless a trial says ci-status-trial. It is made where there is none. Several
# workflows write there, so a push refused because the branch moved on is made again from what is there by then. The
# branch is read into a folder of its own and the job's checkout left as it is; the checkout's own credentials push it
# (permissions: contents: write). Run it anywhere inside the checkout. Nothing changed is nothing pushed.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
new="${1:-}"
[ -z "$new" ] || new="$(cd "$new" && pwd)"
branch="${CI_STATUS:-ci-status}"
root="$(git rev-parse --absolute-git-dir)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

export GIT_AUTHOR_NAME='github-actions[bot]' GIT_AUTHOR_EMAIL='41898282+github-actions[bot]@users.noreply.github.com'
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

for attempt in 1 2 3 4 5 6 7 8; do
  out="$work/$attempt"
  mkdir "$out"
  parent=() was=
  if git fetch -q --depth 1 origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2>/dev/null; then
    was="$(git rev-parse "refs/remotes/origin/$branch")"
    parent=(-p "$was")
    git --git-dir="$root" archive "$was" | tar -x -C "$out"
  elif [ -n "$(git ls-remote origin "refs/heads/$branch")" ]; then
    # It is there and couldn't be fetched: never start it over.
    echo "Couldn't fetch $branch ($attempt)." >&2
    sleep $((attempt * 3))
    continue
  fi
  if [ -n "$new" ]; then
    mkdir -p "$out/status"
    cp -R "$new/." "$out/status/"
  fi
  node "$here/badges.mjs" draw "$out"

  # An index of its own, so the job's is left alone; and none of its sparse checkout's rules.
  made="$(
    export GIT_INDEX_FILE="$work/index-$attempt" GIT_DIR="$root" GIT_WORK_TREE="$out"
    cd "$out"
    git -c core.sparseCheckout=false add -A -f .
    git write-tree
  )"
  if [ -n "$was" ] && [ "$made" = "$(git rev-parse "$was^{tree}")" ]; then
    echo "$branch: nothing new."
    exit 0
  fi
  commit="$(git commit-tree "$made" ${parent[@]+"${parent[@]}"} -m "Badges drawn${GITHUB_RUN_ID:+, run $GITHUB_RUN_ID}")"
  if git push -q origin "$commit:refs/heads/$branch"; then
    echo "$branch: $commit"
    exit 0
  fi
  echo "$branch moved on; again on top of it ($attempt)." >&2
  sleep $((attempt + RANDOM % 5))
done
echo "Not drawn: $branch kept moving." >&2
exit 1
