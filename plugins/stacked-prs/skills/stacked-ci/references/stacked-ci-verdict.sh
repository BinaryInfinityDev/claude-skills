#!/usr/bin/env bash
# stacked-ci-verdict — the one required check. Passes when every suite the
# gate wanted either ran green in this run or was reused from an identical
# tree, and records that fact as a `<prefix><suite>` commit status on the
# head commit so a later run on the same tree can reuse it.
#
# Inputs (environment):
#   GH_TOKEN          token with statuses:write
#   GITHUB_REPOSITORY, GITHUB_SERVER_URL, GITHUB_RUN_ID (set by Actions)
#   NEEDS             `${{ toJSON(needs) }}` — the gate job is `gate`, and
#                     each suite's job id is the suite name
#   SUITES            the same list the gate read
#   STATUS_PREFIX     commit-status context prefix (default `ci-pass/`)
set -euo pipefail

STATUS_PREFIX=${STATUS_PREFIX:-ci-pass/}
REPO=$GITHUB_REPOSITORY
run_url="$GITHUB_SERVER_URL/$REPO/actions/runs/$GITHUB_RUN_ID"
g() { jq -r --arg k "$1" '.gate.outputs[$k] // ""' <<<"$NEEDS"; }

head=$(g head)
tree=$(g tree)
[[ $(jq -r .gate.result <<<"$NEEDS") == success && -n $head ]] || {
  echo "::error::the gate job did not succeed"; exit 1; }

fail=0
record() { # record <suite> <description>
  # A fork PR's token is read-only: the suite still counts, it just leaves no
  # ledger entry, so the next run on that tree tests for real.
  gh api -X POST "repos/$REPO/statuses/$head" -f state=success \
    -f context="$STATUS_PREFIX$1" -f target_url="$run_url" \
    -f description="${2:0:140}" >/dev/null 2>&1 ||
    echo "::warning::[$1] passed but could not be recorded (read-only token?); it will not be reused"
}
for spec in $SUITES; do
  suite=${spec%%=*}
  want=$(g "want_$suite")
  run=$(g "run_$suite")
  reuse=$(g "reuse_$suite")
  reason=$(g "reason_$suite")
  result=$(jq -r --arg s "$suite" '.[$s].result // "missing"' <<<"$NEEDS")
  if [[ $want != true ]]; then
    echo "[$suite] not required here: $reason"
  elif [[ $run == true ]]; then
    if [[ $result == success ]]; then
      echo "[$suite] ran and passed on tree $tree"
      record "$suite" "ran green on tree ${tree:0:12}"
    else
      echo "::error::[$suite] ran and ended $result"; fail=1
    fi
  elif [[ -n $reuse ]]; then
    echo "[$suite] reused: $reason"
    record "$suite" "tree ${tree:0:12} passed at ${reuse:0:12}"
  else
    echo "::error::[$suite] did not run: $reason"; fail=1
  fi
done
exit $fail
