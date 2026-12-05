#!/usr/bin/env bash
# verify.sh — run the repository's bar command and end its log in exactly one verdict line.
#
#   verify.sh [--in-place] [--mode NAME] [--config PATH]
#
# The bar command comes from config (default .claude/verify.conf at the repository root):
#
#   bar_command=make test          # required; run with bash -c from the repository root
#   results_glob=build/test-results/**/*.xml   # optional; JUnit XML files counted for the test total
#   log=.verify/verify.log         # optional; relative to the repository root, and then gitignored. Default: verify.log
#                                  # in the common git dir, outside the tree, so the log never makes the tree dirty
#
# The last line of the log, and of stdout, is always one verdict line:
#
#   VERDICT: PASS|FAIL|REFUSED|KILLED mode=<mode> tests=<n|uncounted> start=<iso8601> wall=<seconds>s [reason=<...>]
#
# Exit status: 0 PASS, 1 FAIL, 2 REFUSED, 3 KILLED. The contract this keeps is the verdict-lines rule's "Writing one".
set -uo pipefail

in_place=0
mode=default
config=""
while [ $# -gt 0 ]; do
  case "$1" in
    --in-place) in_place=1 ;;
    --mode) mode="${2:?--mode needs a value}"; shift ;;
    --config) config="${2:?--config needs a value}"; shift ;;
    *) echo "usage: verify.sh [--in-place] [--mode NAME] [--config PATH]" >&2; exit 2 ;;
  esac
  shift
done

start_iso=$(date -u +%Y-%m-%dT%H:%M:%SZ)
start_s=$(date +%s)
tests=uncounted
log=""
verdict_written=0

# The one function that writes a verdict. Every exit path goes through it, the signal traps included.
verdict() {
  local result=$1 reason=${2:-} code
  [ "$verdict_written" = 1 ] && return
  verdict_written=1
  # Reap the command before the verdict: output it writes while cleaning up must land above the verdict line, and the
  # lock must not be released while it still runs. It gets KILL_GRACE seconds to exit on TERM, then KILL.
  if [ -n "${child:-}" ] && kill -0 "$child" 2>/dev/null; then
    kill -TERM "$child" 2>/dev/null
    local waited=0
    while kill -0 "$child" 2>/dev/null && [ "$waited" -lt "${KILL_GRACE:-10}" ]; do sleep 1; waited=$((waited + 1)); done
    kill -0 "$child" 2>/dev/null && kill -KILL "$child" 2>/dev/null
    wait "$child" 2>/dev/null
  fi
  local line="VERDICT: $result mode=$mode tests=$tests start=$start_iso wall=$(( $(date +%s) - start_s ))s"
  [ -n "$reason" ] && line="$line reason=$reason"
  if [ -n "$log" ] && [ "${lock_held:-0}" = 1 ]; then echo "$line" >>"$log"; fi
  echo "$line"
  case "$result" in PASS) code=0 ;; FAIL) code=1 ;; REFUSED) code=2 ;; *) code=3 ;; esac
  release_lock
  exit "$code"
}

lock_held=0
lockdir=""
release_lock() {
  if [ "$lock_held" = 1 ]; then rm -rf "$lockdir"; lock_held=0; fi
}

trap 'verdict KILLED signal' TERM INT HUP

root=$(git rev-parse --show-toplevel 2>/dev/null) || verdict REFUSED not-a-git-repository
common=$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || verdict REFUSED no-git-common-dir
config=${config:-$root/.claude/verify.conf}
[ -f "$config" ] || verdict REFUSED "no-config:$config"

conf() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$config" | tail -n 1; }
bar_command=$(conf bar_command)
results_glob=$(conf results_glob)
log_rel=$(conf log)
[ -n "$bar_command" ] || verdict REFUSED no-bar_command
if [ -n "$log_rel" ]; then log="$root/$log_rel"; else log="$common/verify.log"; fi

# Lock before the log is touched: a refused second run must not erase the first run's evidence. One lock per clone,
# under the common git dir, shared by every worktree. A dead holder's lock is reclaimed.
lockdir="$common/verify.lock"
if ! mkdir "$lockdir" 2>/dev/null; then
  holder=$(cat "$lockdir/pid" 2>/dev/null || echo "")
  if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
    verdict REFUSED "another-run-holds-the-lock:pid-$holder"
  fi
  # No PID yet is an acquisition in progress: another run made the directory and has not written its PID. Only a
  # PID-less lock older than a minute — a run that died between the two steps — is reclaimed.
  if [ -z "$holder" ] && [ -z "$(find "$lockdir" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
    verdict REFUSED lock-acquisition-in-progress
  fi
  rm -rf "$lockdir"
  mkdir "$lockdir" 2>/dev/null || verdict REFUSED lock-race
fi
echo $$ >"$lockdir/pid"
lock_held=1

mkdir -p "$(dirname "$log")"
: >"$log"
marker="$lockdir/marker"
touch "$marker"
# File times have one-second resolution on some filesystems; step past the marker's second so a result file written
# before the run cannot share it.
sleep 1

tree_state() { git -C "$root" status --porcelain=v1 --untracked-files=all 2>/dev/null; git -C "$root" diff HEAD 2>/dev/null | cksum; }
before=$(tree_state)
if [ "$in_place" = 0 ] && [ -n "$(git -C "$root" status --porcelain=v1 --untracked-files=all)" ]; then
  verdict REFUSED dirty-tree-use---in-place
fi

echo "verify: mode=$mode command: $bar_command" >>"$log"
(cd "$root" && exec bash -c "$bar_command") >>"$log" 2>&1 &
child=$!
wait "$child"
status=$?

# Count tests only from result files newer than the marker stamped after the lock was taken.
if [ -n "$results_glob" ]; then
  tests=0
  while IFS= read -r -d '' file; do
    n=$(grep -o '<testcase[ >]' "$file" | wc -l)
    tests=$(( tests + n ))
  done < <(cd "$root" && shopt -s globstar nullglob && for f in $results_glob; do [ "$f" -nt "$marker" ] && printf '%s\0' "$root/$f"; done)
fi

changed=""
if [ "$in_place" = 1 ] && [ "$(tree_state)" != "$before" ]; then changed=tree-changed-during-run; fi

if [ "$status" -ne 0 ]; then
  verdict FAIL "exit-$status${changed:+,$changed}"
fi
if [ "$tests" = 0 ]; then
  verdict FAIL "no-tests-ran${changed:+,$changed}"
fi
verdict PASS "$changed"
