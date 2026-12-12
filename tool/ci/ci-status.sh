#!/usr/bin/env bash
# Says what a check came to, for the README's badges: one small file on glyph's results branch, ci-status.
#
#     bash tool/ci/ci-status.sh <repo> <check> <state> <says> [commit]
#     bash tool/ci/ci-status.sh Uplink e2e passed '121 passed' 99908a2a
#
# writes status/<repo>/<check>.json: {"repo","check","state","says","commit","at","run"}. <repo> is the name on GitHub
# (Uplink, uplink-relay…); <state> is passed, failed or unknown; <commit> is the app's, or the part's, never glyph's.
# `at` is now, in UTC, and `run` is this run's page.
#
# $CI_STATUS names another branch (a trial's: ci-status-trial). Several workflows write there, so a push refused because
# the branch moved on is made again on top of it. Nothing is checked out, so it runs beside anything the job has open;
# the checkout's own credentials push it (permissions: contents: write). Run it anywhere inside the checkout.
set -euo pipefail

[ "$#" -ge 4 ] || { echo "Usage: ci-status.sh <repo> <check> <state> <says> [commit]" >&2; exit 64; }
repo="$1" check="$2" state="$3" says="$4" commit="${5:-}"
branch="${CI_STATUS:-ci-status}"
case "$state" in passed | failed | unknown) ;; *) echo "The state is passed, failed or unknown, not '$state'." >&2; exit 64 ;; esac
case "$repo/$check" in *[!A-Za-z0-9._/-]* | *..*) echo "A name this can't keep: $repo/$check" >&2; exit 64 ;; esac

run="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/actions/runs/${GITHUB_RUN_ID:-}"
kept=$(jq -cn --arg repo "$repo" --arg check "$check" --arg state "$state" --arg says "$says" --arg commit "$commit" \
  --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg run "$run" '{repo: $repo, check: $check, state: $state, says: $says, commit: $commit, at: $at, run: $run}')

# An index of its own: the job's checkout and its index are left as they are.
GIT_INDEX_FILE="$(mktemp -d)/index"
export GIT_INDEX_FILE
export GIT_AUTHOR_NAME='github-actions[bot]' GIT_AUTHOR_EMAIL='41898282+github-actions[bot]@users.noreply.github.com'
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

for attempt in 1 2 3 4 5 6 7 8; do
  parent=()
  if git fetch -q --depth 1 origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2>/dev/null; then
    git read-tree "refs/remotes/origin/$branch"
    parent=(-p "refs/remotes/origin/$branch")
  else
    git read-tree --empty
  fi
  git update-index --add --cacheinfo "100644,$(printf '%s\n' "$kept" | git hash-object -w --stdin),status/$repo/$check.json"
  made=$(git commit-tree "$(git write-tree)" ${parent[@]+"${parent[@]}"} -m "$repo $check: $state, $says")
  if git push -q origin "$made:refs/heads/$branch"; then
    echo "$branch: status/$repo/$check.json: $kept"
    exit 0
  fi
  echo "$branch moved on; again on top of it ($attempt)." >&2
  sleep $((attempt + RANDOM % 5))
done
echo "Not said: $branch kept moving." >&2
exit 1
