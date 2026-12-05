#!/usr/bin/env bash
# verify-selftest.sh — exercise verify.sh in throwaway repositories. bash and git only, no network, ~20 seconds.
#
# Each case below was watched to fail against a deliberately broken verify.sh before it was kept. The suite never
# skips: a case that cannot run fails. It clears git's exported environment itself (it may be launched from a hook)
# and ends by asserting that the enclosing clone, if any, is untouched.
set -uo pipefail
for v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
  GIT_PREFIX GIT_QUARANTINE_PATH; do unset "$v"; done
export GIT_AUTHOR_NAME=selftest GIT_AUTHOR_EMAIL=selftest@example.com
export GIT_COMMITTER_NAME=selftest GIT_COMMITTER_EMAIL=selftest@example.com

here=$(cd "$(dirname "$0")" && pwd)
VERIFY="$here/verify.sh"
enclosing=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null || echo "")
snapshot() {
  [ -n "$enclosing" ] || return 0
  git -C "$enclosing" rev-parse HEAD
  git -C "$enclosing" config --local --list | grep -v '^branch\.'
  git -C "$enclosing" for-each-ref --format='%(refname)' refs/heads
}
before=$(snapshot)

sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
pass=0
fail=0
check() { # name, condition-result (0 = ok)
  if [ "$2" = 0 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "  FAIL $1"; fi
}

repo() { # name, bar_command, [results_glob]
  local d="$sandbox/$1"
  mkdir -p "$d/.claude"
  git -C "$d" init -q
  printf 'bar_command=%s\n' "$2" >"$d/.claude/verify.conf"
  [ -n "${3:-}" ] && printf 'results_glob=%s\n' "$3" >>"$d/.claude/verify.conf"
  git -C "$d" add -A && git -C "$d" commit -q -m init
  echo "$d"
}
run() { (cd "$1" && shift && "$VERIFY" "$@"); }
last() { tail -n 1 "$1"; }
common() { git -C "$1" rev-parse --path-format=absolute --git-common-dir; }

# 1. A passing command: PASS, exit 0, and the log's last line is the verdict.
r=$(repo pass "true")
out=$(run "$r"); code=$?
check "pass: exit 0" $([ $code = 0 ]; echo $?)
check "pass: stdout verdict is PASS" $([[ $out == "VERDICT: PASS "* ]]; echo $?)
check "pass: log ends in the same verdict" $([ "$(last "$(common "$r")/verify.log")" = "$out" ]; echo $?)
check "pass: exactly one verdict line in the log" $([ "$(grep -c '^VERDICT:' "$(common "$r")/verify.log")" = 1 ]; echo $?)
check "pass: uncounted without a results glob" $([[ $out == *"tests=uncounted"* ]]; echo $?)

# 2. A failing command: FAIL with its exit status, exit 1 — even when piped output looks clean.
r=$(repo fail "echo all good | cat; exit 7")
out=$(run "$r"); code=$?
check "fail: exit 1" $([ $code = 1 ]; echo $?)
check "fail: reason names the exit status" $([[ $out == "VERDICT: FAIL "*"reason=exit-7"* ]]; echo $?)

# 3. A dirty tree is refused unless --in-place, and an in-place run reports a tree that changed under it.
r=$(repo dirty "true")
echo x >"$r/untracked.txt"
out=$(run "$r"); code=$?
check "dirty: refused with exit 2" $([ $code = 2 ] && [[ $out == "VERDICT: REFUSED "*dirty-tree* ]]; echo $?)
out=$(run "$r" --in-place); code=$?
check "dirty: --in-place runs" $([ $code = 0 ]; echo $?)
r=$(repo mutate "echo y >> changed.txt")
out=$(run "$r" --in-place)
check "in-place: a tree changed during the run is reported" $([[ $out == *tree-changed-during-run* ]]; echo $?)

# 4. A second run while the first holds the lock is refused, and does not erase the first run's log.
r=$(repo lock "sleep 3")
run "$r" >/dev/null &
first=$!
sleep 1.5
out=$(run "$r"); code=$?
check "lock: concurrent run refused with exit 2" $([ $code = 2 ] && [[ $out == *another-run-holds-the-lock* ]]; echo $?)
check "lock: the first run's log was not truncated" $(grep -q '^verify: mode=' "$(common "$r")/verify.log"; echo $?)
wait $first
check "lock: the first run still ends in PASS" $([[ "$(last "$(common "$r")/verify.log")" == "VERDICT: PASS "* ]]; echo $?)

# 5. A dead holder's lock is reclaimed.
r=$(repo stale "true")
mkdir -p "$(common "$r")/verify.lock"
sh -c 'exit 0' & dead=$!; wait $dead
echo "$dead" >"$(common "$r")/verify.lock/pid"
out=$(run "$r"); code=$?
check "stale lock: reclaimed, run passes" $([ $code = 0 ]; echo $?)

# 5b. A lock directory with no PID yet is an acquisition in progress, not a dead holder.
r=$(repo racing "true")
mkdir -p "$(common "$r")/verify.lock"
out=$(run "$r"); code=$?
check "racing lock: a PID-less fresh lock is refused, not reclaimed" $([ $code = 2 ] && [[ $out == *lock-acquisition-in-progress* ]] && [ -d "$(common "$r")/verify.lock" ]; echo $?)
touch -d '2 minutes ago' "$(common "$r")/verify.lock"
out=$(run "$r"); code=$?
check "racing lock: a PID-less lock older than a minute is reclaimed" $([ $code = 0 ]; echo $?)

# 6. A killed run still writes its verdict line.
r=$(repo kill "sleep 30")
(cd "$r" && exec "$VERIFY") >"$sandbox/kill.out" &
victim=$!
sleep 2
kill -TERM $victim
wait $victim; code=$?
check "killed: exit 3" $([ $code = 3 ]; echo $?)
check "killed: log ends in KILLED" $([[ "$(last "$(common "$r")/verify.log")" == "VERDICT: KILLED "* ]]; echo $?)
check "killed: the lock is released" $([ ! -d "$(common "$r")/verify.lock" ]; echo $?)

# 6b. A command that cleans up on TERM is reaped first: its cleanup output lands above the verdict.
r=$(repo cleanup "trap 'sleep 1; echo cleaned-up; exit 0' TERM; sleep 30 & wait")
(cd "$r" && exec "$VERIFY") >/dev/null &
victim=$!
sleep 2
kill -TERM $victim
wait $victim
sleep 2 # a command still running after the verdict would write its cleanup line here
check "killed: the command's cleanup output precedes the verdict" \
  $(grep -q cleaned-up "$(common "$r")/verify.log" && [[ "$(last "$(common "$r")/verify.log")" == "VERDICT: KILLED "* ]]; echo $?)

# 7. Tests are counted only from fresh result files, and zero tests is a FAIL.
r=$(repo zero "true" "results/*.xml")
mkdir -p "$r/results"
printf '<testsuite><testcase name="old"/></testsuite>\n' >"$r/results/old.xml"
git -C "$r" add -A && git -C "$r" commit -q -m old
out=$(run "$r"); code=$?
check "zero: a stale result file is not counted, and zero tests fails" $([ $code = 1 ] && [[ $out == *"tests=0"*no-tests-ran* ]]; echo $?)
r=$(repo count "mkdir -p out && printf '<testsuite><testcase name=\"a\"/><testcase name=\"b\"></testcase></testsuite>' > out/r.xml" "out/*.xml")
printf 'out/\n' >"$r/.gitignore"; git -C "$r" add -A && git -C "$r" commit -q -m ignore
out=$(run "$r"); code=$?
check "count: fresh results counted" $([ $code = 0 ] && [[ $out == *"tests=2"* ]]; echo $?)

# 8. No config or no bar_command: REFUSED, never a pass.
d="$sandbox/noconf"; mkdir -p "$d"; git -C "$d" init -q
out=$(run "$d"); code=$?
check "config: missing config refused" $([ $code = 2 ] && [[ $out == *no-config* ]]; echo $?)

after=$(snapshot)
check "hygiene: the enclosing clone is untouched" $([ "$before" = "$after" ]; echo $?)

total=$((pass + fail))
if [ "$fail" = 0 ] && [ "$total" -gt 0 ]; then
  echo "verify-selftest: PASS $total cases"
  exit 0
fi
echo "verify-selftest: FAIL $fail of $total cases"
exit 1
