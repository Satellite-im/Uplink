#!/usr/bin/env bash
# Publishes a suite's results on the results branch, for Settings › E2E & Unit Tests to fetch (tool/ci/messaging-tests.yml
# and messaging-e2e.yml, run in glyph's messaging/):
#
#     bash tool/ci/publish-test-status.sh unit logs/unit-*.jsonl logs/again-*.jsonl coverage.json
#     bash tool/ci/publish-test-status.sh e2e e2e.jsonl
#
# The logs are read in the order given, and a file that two of them have is as the later one has it: again-*.jsonl, the
# files that failed run a second time, come last. What failed and then passed is named on the run's page, so that a test
# that only sometimes fails is seen. Anything that is not a log (.jsonl) is put beside the results as it is.
#
# The branch's test_status.json is read first and the suite written into it (tool/test_status.dart --from … --out), so
# the other suite's last results stay as they were. The branch ($RESULTS) is made where there is none yet, and a push
# that finds it moved on is tried again on top of it. The checkout's own credentials push it: the run's GITHUB_TOKEN.
#
# For the steps after it, to GITHUB_OUTPUT: passed, failed, skipped and flaky, how many of each.
set -euo pipefail

suite="$1"
shift
: "${RESULTS:?RESULTS names the results branch}"
logs=() first=() beside=()
for given in "$@"; do
  case "$given" in
    */again-*.jsonl) logs+=("$given") ;;
    *.jsonl) logs+=("$given") first+=("$given") ;;
    *) beside+=("$given") ;;
  esac
done
[ "${#first[@]}" -gt 0 ] || { echo "No logs to publish." >&2; exit 1; }

# The app's commit: the one the workflow says ($APP_COMMIT, whole or short), and where it says none, as
# tool/ci/app-commit.sh finds it.
commit="${APP_COMMIT:-}"
[ -n "$commit" ] || commit=$(bash "$(dirname "$0")/app-commit.sh")
if [[ "$commit" =~ ^[0-9a-f]{8,40}$ ]]; then commit="${commit:0:8}"; fi
# A trial of unreleased work says so in its message, and the page says it beside the commit.
dirty=()
case "$(git log -1 --format=%B)" in *'changes not committed'*) dirty=(--dirty) ;; esac

# tool/test_status.dart <suite> over the logs named, its words kept: what failed is a line each.
read_logs() {
  local out="$1" from=()
  shift
  for log in "$@"; do from+=(--from "$log"); done
  dart run tool/test_status.dart "$suite" "${from[@]}" --commit "$commit" ${dirty[@]+"${dirty[@]}"} --out "$out"
}

read_logs "$RUNNER_TEMP/first.json" "${first[@]}" | grep '^  failed: ' | sort -u > "$RUNNER_TEMP/failed-first.txt" || true

out="$RUNNER_TEMP/results"
for attempt in 1 2 3 4 5; do
  rm -rf "$out"
  git worktree prune
  if git fetch --depth 1 origin "+refs/heads/$RESULTS:refs/remotes/origin/$RESULTS" 2>/dev/null; then
    git worktree add --detach "$out" "origin/$RESULTS"
  else
    # The first results this branch has had: a branch of their own, sharing nothing with the code's (and none of its
    # files checked out to start it).
    git branch -qD "$RESULTS" 2>/dev/null || true # a try before this one made it, and its push was refused
    git worktree add --detach --no-checkout "$out"
    git -C "$out" checkout -q --orphan "$RESULTS"
    git -C "$out" rm -rfq --cached --ignore-unmatch .
  fi
  read_logs "$out/test_status.json" "${logs[@]}" | tee "$RUNNER_TEMP/said.txt"
  for file in ${beside[@]+"${beside[@]}"}; do
    cp "$file" "$out/"
    git -C "$out" add "$(basename "$file")"
  done
  git -C "$out" add test_status.json
  git -C "$out" -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit --allow-empty -qm "$suite tests of Uplink $commit, run $GITHUB_RUN_ID" # empty: the same logs published again
  if git -C "$out" push origin "HEAD:refs/heads/$RESULTS"; then
    grep '^  failed: ' "$RUNNER_TEMP/said.txt" | sort -u > "$RUNNER_TEMP/failed.txt" || true
    comm -23 "$RUNNER_TEMP/failed-first.txt" "$RUNNER_TEMP/failed.txt" > "$RUNNER_TEMP/flaky.txt"
    jq -r --arg s "$suite" '.[$s] | "passed=\(.passed)\nfailed=\(.failed)\nskipped=\(.skipped)"' "$out/test_status.json" >> "$GITHUB_OUTPUT"
    echo "flaky=$(wc -l < "$RUNNER_TEMP/flaky.txt" | tr -d ' ')" >> "$GITHUB_OUTPUT"
    list() { [ ! -s "$2" ] || { printf '\n**%s**\n\n```\n' "$1"; head -200 "$2" | sed 's/^  failed: //'; echo '```'; }; }
    # Every test skipped and the reason it gave: something a runner hasn't (TDLib), or a check only run when told to.
    for log in "${first[@]}"; do
      jq -rRn 'reduce (inputs | fromjson? | objects) as $e ({names: {}, why: {}, out: []};
        if $e.type == "testStart" then .names[$e.test.id | tostring] = $e.test.name
        elif $e.type == "print" and $e.messageType == "skip" then .why[$e.testID | tostring] = ($e.message | ltrimstr("Skip: "))
        elif $e.type == "testDone" and $e.skipped == true then .out += ["\(.names[$e.testID | tostring]): \(.why[$e.testID | tostring] // "no reason given")"]
        else . end) | .out[]' "$log"
    done | sort -u > "$RUNNER_TEMP/skipped.txt"
    {
      echo "### $suite"
      echo
      head -1 "$RUNNER_TEMP/said.txt" | sed -E 's/; [^ ]+ is [0-9]+ KB//'
      list 'Failed' "$RUNNER_TEMP/failed.txt"
      list 'Failed, then passed when its file was run again' "$RUNNER_TEMP/flaky.txt"
      list 'Skipped, and why' "$RUNNER_TEMP/skipped.txt"
      echo
      echo "Uplink $commit. Published to $RESULTS: https://raw.githubusercontent.com/$GITHUB_REPOSITORY/$RESULTS/test_status.json"
      echo
    } >> "$GITHUB_STEP_SUMMARY"
    exit 0
  fi
  echo "The results branch moved on: trying again on top of it ($attempt)." >&2
  sleep $((attempt * 3 + RANDOM % 5))
done
echo "Not published: the results branch kept moving." >&2
exit 1
