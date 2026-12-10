#!/usr/bin/env bash
# stacked-ci-gate — decide, per test suite, whether this workflow run has to
# run the suite or whether an identical tree already passed it.
#
# A suite is skipped only on evidence: a `<prefix><suite>` commit status in
# state `success` on an earlier commit whose tree is byte-identical to the
# tree under test. The verdict job writes that status only after the suite
# ran green on that tree, or after it was itself reused from an identical
# tree, so every skip traces back to a real green run of the same content.
#
# Inputs (environment):
#   GH_TOKEN          token with contents:read, statuses:read, pull-requests:read
#   GITHUB_REPOSITORY owner/repo (set by Actions)
#   GITHUB_EVENT_NAME pull_request | push (set by Actions)
#   GITHUB_EVENT_PATH event payload (set by Actions)
#   GITHUB_OUTPUT     step output file (set by Actions)
#   SUITES            space-separated `name=policy`; policy is
#                       every  — run at every position in a stack
#                       edges  — run on the lowest unmerged PR, the top PR,
#                                and any PR that is not stacked
#                       always — run at every position and never reuse, for
#                                suites that depend on inputs outside the tree
#   STATUS_PREFIX     commit-status context prefix (default `ci-pass/`)
#   DEFER_NONLINEAR   `true` (default): when the PR does not contain its base
#                     and the stack base, run nothing and report why
set -euo pipefail

: "${SUITES:?SUITES is required, e.g. SUITES='unit=every integration=edges'}"
STATUS_PREFIX=${STATUS_PREFIX:-ci-pass/}
DEFER_NONLINEAR=${DEFER_NONLINEAR:-true}
REPO=$GITHUB_REPOSITORY
EV=$GITHUB_EVENT_PATH

out() { echo "$1=$2" >>"$GITHUB_OUTPUT"; echo "  $1=$2"; }
tree_of() { gh api "repos/$REPO/git/commits/$1" --jq .tree.sha 2>/dev/null || true; }
# Succeeds when $1 is an ancestor of (or equal to) $2.
contains() {
  local st
  st=$(gh api "repos/$REPO/compare/$1...$2" --jq .status 2>/dev/null || echo error)
  [[ $st == ahead || $st == identical ]]
}
passed() { # passed <sha> <suite> -> 0 when the ledger status is success
  local state
  state=$(gh api "repos/$REPO/commits/$1/status" \
    --jq ".statuses[] | select(.context == \"$STATUS_PREFIX$2\") | .state" 2>/dev/null | head -n1 || true)
  [[ $state == success ]]
}

candidates=()
# The trunk this run is about: the stack's base, an unstacked PR's base, or
# the branch pushed to. Jobs can gate on it (e.g. release branches only).
stack_base=${GITHUB_REF_NAME:-}
role=unstacked
linear=true
case $GITHUB_EVENT_NAME in
  pull_request | pull_request_target)
    head=$(jq -r .pull_request.head.sha "$EV")
    base_ref=$(jq -r .pull_request.base.ref "$EV")
    stack_base=$base_ref
    base_sha=$(jq -r .pull_request.base.sha "$EV")
    if [[ $(jq -r '.pull_request.stack // empty | .number' "$EV") != "" ]]; then
      position=$(jq -r .pull_request.stack.position "$EV")
      size=$(jq -r .pull_request.stack.size "$EV")
      stack_ref=$(jq -r .pull_request.stack.base.ref "$EV")
      stack_sha=$(jq -r .pull_request.stack.base.sha "$EV")
      stack_base=$stack_ref
      if [[ $base_ref == "$stack_ref" ]]; then role=lowest-unmerged
      elif [[ $position == "$size" ]]; then role=top
      else role=middle; fi
      out position "$position"
      out size "$size"
      contains "$stack_sha" "$head" || linear=false
    fi
    contains "$base_sha" "$head" || linear=false
    # The previous head of this PR: after a rebase that only moved the branch
    # onto a merge commit of the PR below, it carries the same tree.
    before=$(jq -r '.before // empty' "$EV")
    [[ -n $before ]] && candidates+=("$before")
    ;;
  push)
    head=$(jq -r .after "$EV")
    # A semi-linear merge commit has the PR head as its second parent and,
    # because the branch was up to date, the same tree.
    mapfile -t parents < <(gh api "repos/$REPO/commits/$head" --jq '.parents[].sha')
    ((${#parents[@]} == 2)) && candidates+=("${parents[1]}")
    ;;
  *)
    head=$GITHUB_SHA
    ;;
esac

tree=$(tree_of "$head")
echo "head $head tree $tree role $role linear $linear"
out head "$head"
out tree "$tree"
out role "$role"
out stack_base "$stack_base"
out linear "$linear"

match=""
for c in "${candidates[@]}"; do
  [[ -n $tree && $(tree_of "$c") == "$tree" ]] && { match=$c; break; }
done
echo "identical-tree candidate: ${match:-none} (checked: ${candidates[*]:-none})"

for spec in $SUITES; do
  suite=${spec%%=*}
  policy=${spec#*=}
  want=true
  if [[ $policy == edges && $role == middle ]]; then want=false; fi
  run=false
  reuse=""
  reason=""
  if [[ $want == false ]]; then
    reason="not required in the middle of a stack"
  elif [[ $linear == false && $DEFER_NONLINEAR == true ]]; then
    reason="branch does not contain its base; rebase the stack to test it"
  elif [[ $policy == always ]]; then
    run=true
    reason="policy always: never reused"
  elif [[ -n $match ]] && passed "$match" "$suite"; then
    reuse=$match
    reason="tree $tree already passed $suite at $match"
  else
    run=true
    reason="no green run of $suite on tree $tree"
  fi
  echo "[$suite] want=$want run=$run — $reason"
  out "want_$suite" "$want"
  out "run_$suite" "$run"
  out "reuse_$suite" "$reuse"
  {
    echo "reason_$suite<<__EOF__"
    echo "$reason"
    echo "__EOF__"
  } >>"$GITHUB_OUTPUT"
done
