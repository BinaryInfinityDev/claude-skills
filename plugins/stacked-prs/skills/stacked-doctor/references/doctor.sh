#!/usr/bin/env bash
# stacked-doctor — check that a GitHub repository is configured for stacked
# pull requests on semi-linear history with stacked-ci, and optionally fix
# what an API call can fix.
#
# Usage: doctor.sh <owner/repo> [--fix] [--delete-merged-branches] [--api-only]
#
#   (no flag)                  check only; change nothing
#   --fix                      apply the fixes marked "fixable" below
#   --delete-merged-branches   with --fix, also delete branches whose pull
#                              request merged at the branch's current tip
#   --api-only                 this machine drives stacks through the Stacks
#                              API; do not require the gh-stack extension
#
# Checks (fixable ones marked *):
#     the gh-stack CLI extension is installed on this machine (a check of
#       the machine, not the repository; --fix never installs it)
#   * merge settings: merge commits on, squash and rebase merging off
#   * automatically delete head branches on
#   * the default branch requires the verdict check, up to date
#   * the default branch allows only the merge-commit method
#     "require linear history" is off (ruleset and classic protection)
#     a merge queue, if any, uses the merge-commit method
#     the stacked-ci workflow and its two scripts are on the default branch,
#       and the scripts match this plugin's copies
#     the Stacks API answers for the repository
#   * no branch is left over from a merged pull request (needs the extra flag)
#
# Every check prints one line: PASS, FAIL, FIXED, or NOCHECK (could not be
# checked — never counted as a pass). The log ends in exactly one verdict
# line. Exit 0 only when nothing failed and everything was checked.
#
# Environment:
#   VERDICT_CHECK  required check name (default `verdict`)
#   BASE_BRANCH    the trunk stacks land on (default: the default branch)
set -uo pipefail

usage() { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
repo=""
fix=false
delete_branches=false
api_only=false
for a in "$@"; do
  case $a in
    --fix) fix=true ;;
    --delete-merged-branches) delete_branches=true ;;
    --api-only) api_only=true ;;
    -h | --help) usage ;;
    -*) echo "doctor: unknown option $a" >&2; usage ;;
    *) [[ -z $repo ]] && repo=$a || usage ;;
  esac
done
[[ $repo == */* ]] || usage
VERDICT_CHECK=${VERDICT_CHECK:-verdict}
here=$(cd "$(dirname "$0")" && pwd)

pass=0 fail=0 fixed=0 nocheck=0
PASS() { echo "PASS     $*"; pass=$((pass + 1)); }
FAIL() { echo "FAIL     $*"; fail=$((fail + 1)); }
FIXED() { echo "FIXED    $*"; fixed=$((fixed + 1)); }
NOCHECK() { echo "NOCHECK  $*"; nocheck=$((nocheck + 1)); }
verdict() {
  local word=PASS
  ((nocheck > 0)) && word=INCOMPLETE
  ((fail > 0)) && word=FAIL
  echo "doctor: $word — $pass passed, $fixed fixed, $fail failed, $nocheck not checked ($repo)"
  [[ $word == PASS ]]
  exit $?
}

# try_fix <what> <how-to-fix-by-hand> <command...>
# Runs the fix under --fix and reports FIXED or FAIL; without --fix, FAIL.
try_fix() {
  local what=$1 hand=$2 err
  shift 2
  if [[ $fix != true ]]; then
    FAIL "$what — fixable with --fix, or: $hand"
  elif err=$("$@" 2>&1 >/dev/null); then
    FIXED "$what"
  else
    FAIL "$what — the fix was refused: ${err##*$'\n'} — by hand: $hand"
  fi
}

# ---- this machine: the gh-stack extension ----------------------------------
# Before the repository is read, so the line prints even when it cannot be.
# `gh extension list` prints name, source repository, version, tab-separated.
if [[ $api_only == true ]]; then
  PASS "gh-stack extension is not required (--api-only)"
elif ! exts=$(gh extension list 2>/dev/null); then
  NOCHECK "gh extensions could not be listed, so the gh-stack extension is unknown"
elif ext=$(awk -F'\t' '$2 == "github/gh-stack" { print ($3 == "" ? "version unknown" : $3); found = 1; exit } END { exit !found }' <<<"$exts"); then
  PASS "gh-stack extension is installed ($ext)"
else
  other=$(awk -F'\t' '$1 == "gh stack" { print ($2 == "" ? "a local directory" : $2); exit }' <<<"$exts")
  how="gh extension install github/gh-stack, or pass --api-only to use the Stacks API path (--fix does not install it)"
  if [[ -n $other ]]; then
    FAIL "'gh stack' on this machine comes from $other, not github/gh-stack — $how"
  else
    FAIL "gh-stack extension is not installed on this machine — $how"
  fi
fi

# ---- repository ----------------------------------------------------------
if ! info=$(gh api "repos/$repo" 2>/dev/null); then
  NOCHECK "repository $repo could not be read (name, token, or network)"
  verdict
fi
repo_default=$(jq -r .default_branch <<<"$info")
default=${BASE_BRANCH:-$repo_default}
q() { jq -r "$1" <<<"$info"; }

# ---- merge settings ------------------------------------------------------
setting() { # setting <field> <wanted> <label>
  local got
  got=$(q ".$1")
  if [[ $got == "$2" ]]; then
    PASS "$3"
  elif [[ $got == null ]]; then
    NOCHECK "$3 — the token cannot see this setting (needs admin or maintain access)"
  else
    try_fix "$3" "Settings → General → Pull Requests" \
      gh api -X PATCH "repos/$repo" -F "$1=$2"
  fi
}
# Merge commits first: GitHub refuses to switch off the last allowed method.
setting allow_merge_commit true "merge commits are allowed"
setting allow_squash_merge false "squash merging is off"
setting allow_rebase_merge false "rebase merging is off"
setting delete_branch_on_merge true "head branches are deleted automatically"

# ---- rules on the default branch -----------------------------------------
if rules=$(gh api "repos/$repo/rules/branches/$default" 2>/dev/null); then
  r() { jq -r "$1" <<<"$rules"; }
  has_check=$(jq -r --arg c "$VERDICT_CHECK" \
    '[.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[]?.context] | index($c) != null' <<<"$rules")
  strict=$(r '[.[] | select(.type == "required_status_checks") | .parameters.strict_required_status_checks_policy] | any')
  only_merge=$(r '[.[] | select(.type == "pull_request") | .parameters.allowed_merge_methods // empty] | length > 0 and all(. == ["merge"])')
  linear=$(r '[.[] | select(.type == "required_linear_history")] | length > 0')
  queue_method=$(r '[.[] | select(.type == "merge_queue") | .parameters.merge_method] | first // empty')

  make_ruleset() {
    local target="~DEFAULT_BRANCH"
    [[ $default == "$repo_default" ]] || target="refs/heads/$default"
    jq --arg c "$VERDICT_CHECK" --arg t "$target" --arg n "stacked-semi-linear${BASE_BRANCH:+-$default}" \
      '(.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks) = [{context: $c}]
       | .conditions.ref_name.include = [$t] | .name = $n' \
      "$here/ruleset.json" | gh api -X POST "repos/$repo/rulesets" --input -
  }
  if [[ $has_check == true && $strict == true && $only_merge == true ]]; then
    PASS "$default requires '$VERDICT_CHECK', up to date, merge commits only"
  else
    missing=()
    [[ $has_check == true ]] || missing+=("'$VERDICT_CHECK' is not a required check")
    [[ $strict == true ]] || missing+=("branches need not be up to date")
    [[ $only_merge == true ]] || missing+=("merge methods are not restricted to merge commits")
    what="$default ruleset: $(printf '%s; ' "${missing[@]}" | sed 's/; $//')"
    if [[ ! -f $here/ruleset.json ]]; then
      FAIL "$what — by hand: Settings → Rules → Rulesets"
    else
      try_fix "$what" "Settings → Rules → Rulesets → Import references/ruleset.json" make_ruleset
    fi
  fi
  if [[ $linear == true ]]; then
    FAIL "a ruleset requires linear history on $default, which forbids merge commits — remove that rule by hand (doctor never removes a protection)"
  else
    PASS "no ruleset requires linear history on $default"
  fi
  if [[ -z $queue_method ]]; then
    PASS "no merge queue on $default (nothing to check)"
  elif [[ $queue_method == MERGE ]]; then
    PASS "the merge queue uses merge commits"
  else
    FAIL "the merge queue uses $queue_method — set its merge method to merge commit by hand"
  fi
else
  NOCHECK "rules on $default could not be read"
fi

# Classic branch protection is separate from rulesets.
prot=$(gh api "repos/$repo/branches/$default/protection" 2>&1)
if [[ $prot == *"Branch not protected"* ]]; then
  PASS "no classic branch protection requires linear history"
elif jq -e . >/dev/null 2>&1 <<<"$prot" && [[ $(jq -r 'has("url")' <<<"$prot") == true ]]; then
  if [[ $(jq -r '.required_linear_history.enabled // false' <<<"$prot") == true ]]; then
    FAIL "classic branch protection requires linear history on $default — switch it off by hand"
  else
    PASS "classic branch protection does not require linear history"
  fi
else
  NOCHECK "classic branch protection on $default could not be read (needs admin access)"
fi

# ---- stacked-ci files on the default branch --------------------------------
blob() { gh api "repos/$repo/contents/$1?ref=$default" --jq .sha 2>/dev/null; }
ci_refs=$here/../../stacked-ci/references
for f in stacked-ci-gate.sh stacked-ci-verdict.sh; do
  remote=$(blob ".github/scripts/$f")
  if [[ -z $remote ]]; then
    FAIL ".github/scripts/$f is missing on $default — copy it from the stacked-ci skill and open a pull request"
  elif [[ ! -f $ci_refs/$f ]]; then
    NOCHECK ".github/scripts/$f is present, but this install has no stacked-ci copy to compare it with"
  elif [[ $(git hash-object "$ci_refs/$f") == "$remote" ]]; then
    PASS ".github/scripts/$f matches the plugin's copy"
  else
    FAIL ".github/scripts/$f differs from the plugin's copy — re-copy it from the stacked-ci skill and open a pull request"
  fi
done
if wf=$(gh api "repos/$repo/contents/.github/workflows?ref=$default" --jq '.[].path' 2>/dev/null) && [[ -n $wf ]]; then
  found=""
  while read -r p; do
    body=$(gh api "repos/$repo/contents/$p?ref=$default" --jq .content 2>/dev/null | base64 -d 2>/dev/null)
    if grep -q "stacked-ci-gate.sh" <<<"$body" && grep -q "stacked-ci-verdict.sh" <<<"$body"; then
      found=$p
      break
    fi
  done <<<"$wf"
  if [[ -n $found ]]; then
    PASS "$found runs the gate and the verdict"
    if [[ -n ${queue_method:-} ]]; then
      if grep -q "merge_group" <<<"$body"; then
        PASS "$found triggers on merge_group for the merge queue"
      else
        FAIL "$found has no merge_group trigger, so the merge queue never gets '$VERDICT_CHECK'"
      fi
    fi
  else
    FAIL "no workflow on $default runs stacked-ci-gate.sh and stacked-ci-verdict.sh — install the stacked-ci workflow"
  fi
else
  FAIL "no workflows on $default — install the stacked-ci workflow"
fi

# ---- stacks ---------------------------------------------------------------
if gh api "repos/$repo/stacks?per_page=1" >/dev/null 2>&1; then
  PASS "the Stacks API answers for this repository"
else
  FAIL "the Stacks API does not answer — stacked pull requests are not available to this repository or token"
fi

# ---- branches left over from merged pull requests -------------------------
leftovers=()
unreadable=false
page=1
while :; do
  batch=$(gh api "repos/$repo/branches?per_page=100&page=$page" --jq '.[] | "\(.name) \(.commit.sha)"' 2>/dev/null) || { unreadable=true; break; }
  [[ -n $batch ]] || break
  while read -r name sha; do
    [[ $name == "$default" ]] && continue
    merged_at_tip=$(gh api -X GET "repos/$repo/pulls" -f state=closed -f head="${repo%%/*}:$name" -f per_page=100 \
      --jq "[.[] | select(.merged_at != null and .head.sha == \"$sha\")] | length" 2>/dev/null) || { unreadable=true; continue; }
    [[ $merged_at_tip -gt 0 ]] && leftovers+=("$name")
  done <<<"$batch"
  page=$((page + 1))
done
if [[ $unreadable == true ]]; then
  NOCHECK "branches could not all be read"
elif ((${#leftovers[@]} == 0)); then
  PASS "no branch is left over from a merged pull request"
else
  for b in "${leftovers[@]}"; do
    if [[ $fix == true && $delete_branches == true ]]; then
      try_fix "deleted merged branch $b" "delete it on the Branches page" \
        gh api -X DELETE "repos/$repo/git/refs/heads/$b"
    else
      FAIL "branch $b is left over from a merged pull request — delete it, or run with --fix --delete-merged-branches"
    fi
  done
fi

verdict
