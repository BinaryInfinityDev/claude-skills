#!/usr/bin/env bash
# merge-stack — merge a stack up to and including one PR, one PR at a time,
# each with its own merge commit, so the base branch keeps semi-linear
# history. GitHub's own multi-PR stack merge with the merge-commit method
# lands the whole group under a single merge commit; this does not.
#
# Usage: merge-stack.sh <owner/repo> <pr-number>
#
# For each PR from the lowest unmerged one up to <pr-number>:
#   1. wait until the PR contains the stack base (GitHub's cascading rebase
#      after the previous merge has landed) and its required check passes;
#   2. merge it alone through the async merge API with merge_method=merge;
#   3. poll until GitHub reports it merged.
# Nothing is forced: a failed check or a refused merge stops the run.
#
# Environment:
#   VERDICT_CHECK  check-run name that must pass first (default `verdict`)
#   WAIT_SECONDS   how long to wait for a rebase or a check (default 1800)
#   POLL_SECONDS   poll interval (default 15)
set -euo pipefail

repo=${1:?usage: merge-stack.sh <owner/repo> <pr-number>}
target=${2:?usage: merge-stack.sh <owner/repo> <pr-number>}
VERDICT_CHECK=${VERDICT_CHECK:-verdict}
WAIT_SECONDS=${WAIT_SECONDS:-1800}
POLL_SECONDS=${POLL_SECONDS:-15}

die() { echo "merge-stack: $*" >&2; exit 1; }
log() { echo "merge-stack: $*"; }

stack=$(gh api "repos/$repo/pulls/$target" --jq '.stack.number // empty')
[[ -n $stack ]] || die "PR #$target is not in a stack; merge it the ordinary way"
[[ $(gh api "repos/$repo/pulls/$target" --jq .state) == open ]] || die "PR #$target is not open"

wait_until() { # wait_until <description> <command...>
  local what=$1; shift
  local deadline=$((SECONDS + WAIT_SECONDS))
  until "$@"; do
    ((SECONDS < deadline)) || die "timed out waiting for $what"
    sleep "$POLL_SECONDS"
  done
}

contains_base() { # the PR head contains the stack base head
  local pr=$1 base head st
  base=$(gh api "repos/$repo/stacks/$stack" --jq .base.ref)
  [[ $(gh api "repos/$repo/pulls/$pr" --jq .base.ref) == "$base" ]] || return 1
  head=$(gh api "repos/$repo/pulls/$pr" --jq .head.sha)
  st=$(gh api "repos/$repo/compare/$base...$head" --jq .status)
  [[ $st == ahead || $st == identical ]]
}

verdict_done() { # 0 = passed, 1 = pending, exits on failure
  local pr=$1 head c
  head=$(gh api "repos/$repo/pulls/$pr" --jq .head.sha)
  c=$(gh api "repos/$repo/commits/$head/check-runs?check_name=$VERDICT_CHECK&filter=latest" \
    --jq '[.check_runs[] | select(.status == "completed") | .conclusion] | first // "pending"')
  case $c in
    success) return 0 ;;
    pending) return 1 ;;
    *) die "PR #$pr: $VERDICT_CHECK ended $c on ${head:0:12}" ;;
  esac
}

while :; do
  # The target can change under a long wait: someone else may merge or close
  # it. Re-read it every round, and never merge anything above it.
  prs=$(gh api "repos/$repo/stacks/$stack" \
    --jq '.pull_requests[] | "\(.number) \(if .merged_at != null then "merged" else .state end)"')
  next=""
  while read -r number state; do
    if [[ $state == open ]]; then
      next=$number
      break
    fi
    if [[ $number == "$target" ]]; then
      [[ $state == merged ]] || die "PR #$target was closed without merging; nothing above it will be merged"
      log "PR #$target was merged by someone else; stopping there"
      break 2
    fi
    [[ $state == merged ]] || die "PR #$number, below the target, is closed without merging; the stack cannot merge past it"
  done <<<"$prs"
  [[ -n $next ]] || die "PR #$target is not an open PR of stack $stack"

  log "PR #$next: waiting for it to sit on the stack base"
  wait_until "PR #$next to be rebased onto the stack base" contains_base "$next"
  log "PR #$next: waiting for $VERDICT_CHECK"
  wait_until "PR #$next $VERDICT_CHECK" verdict_done "$next"

  log "PR #$next: merging alone with a merge commit"
  uuid=$(gh api -X PUT "repos/$repo/pulls/$next/merge-async" \
    -f merge_method=merge -f merge_action=direct_merge --jq .details.uuid)
  merged() {
    local s
    s=$(gh api "repos/$repo/pulls/$next/merge-async/$uuid" --jq .status)
    case $s in
      merged | enqueued) return 0 ;;
      pending) return 1 ;;
      *) die "PR #$next: merge $s: $(gh api "repos/$repo/pulls/$next/merge-async/$uuid" --jq .details.message)" ;;
    esac
  }
  wait_until "PR #$next merge request" merged
  # A merge queue reports `enqueued`; the PR is done only once it has merged.
  pr_merged() { [[ $(gh api "repos/$repo/pulls/$next" --jq .merged) == true ]]; }
  wait_until "PR #$next to merge" pr_merged
  log "PR #$next: merged"

  [[ $next == "$target" ]] && break
done
log "done: merged up to and including PR #$target"
