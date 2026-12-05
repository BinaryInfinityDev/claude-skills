#!/usr/bin/env bash
# diagrams-selftest.sh — exercise diagrams.py in a throwaway repository. python3, bash, and git only; a few seconds.
# Each case was watched to fail against a broken diagrams.py before it was kept. The suite never skips.
set -uo pipefail
for v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
  GIT_PREFIX GIT_QUARANTINE_PATH; do unset "$v"; done
here=$(cd "$(dirname "$0")" && pwd)
D="python3 $here/diagrams.py"
sb=$(mktemp -d); trap 'rm -rf "$sb"' EXIT
pass=0; fail=0
check() { if [ "$2" = 0 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "  FAIL $1"; fi; }

git -C "$sb" init -q; mkdir -p "$sb/.claude" "$sb/d"
cat >"$sb/.claude/diagrams.yaml" <<'YAML'
source_glob: d/*-light.mmd
render_command: cp {in} {out}
output_ext: txt
palette:
  "#FFFFFF": "#000000"
  "#000000": "#ffffff"
  "#abc": "#123"
YAML
printf 'fill:#ffffff; stroke:#000000; text:#ABC; id:#abcdef0\n' >"$sb/d/flow-light.mmd"

out=$(cd "$sb" && $D dark); code=$?
check "dark: PASS verdict and exit 0" $([ $code = 0 ] && [[ $(tail -n1 <<<"$out") == "diagrams: PASS dark"* ]]; echo $?)
check "dark: a swap does not chain, case is ignored, #rgb maps" \
  $([ "$(cat "$sb/d/flow-dark.mmd")" = 'fill:#000000; stroke:#ffffff; text:#123; id:#abcdef0' ]; echo $?)
out=$(cd "$sb" && $D check); code=$?
check "check: a fresh dark source passes" $([ $code = 0 ]; echo $?)
echo 'hand edit' >>"$sb/d/flow-dark.mmd"
out=$(cd "$sb" && $D check); code=$?
check "check: a hand-edited dark source is stale" $([ $code = 1 ] && [[ $out == *stale* ]]; echo $?)
out=$(cd "$sb" && $D render); code=$?
check "render: both renders written" $([ $code = 0 ] && [ -f "$sb/d/flow-light.txt" ] && [ -f "$sb/d/flow-dark.txt" ]; echo $?)
check "render: the hand edit was regenerated away" $(! grep -q 'hand edit' "$sb/d/flow-dark.mmd"; echo $?)
printf 'fill:#ff0000\n' >"$sb/d/red-light.mmd"
out=$(cd "$sb" && $D dark); code=$?
check "dark: an unmapped colour fails and is named" $([ $code = 1 ] && [[ $out == *"unmapped colour #ff0000"* ]]; echo $?)
rm "$sb/d/red-light.mmd"
sed -i 's/^render_command: .*/render_command: false/' "$sb/.claude/diagrams.yaml"
out=$(cd "$sb" && $D render); code=$?
check "render: a failing render command fails the run" $([ $code = 1 ] && [[ $out == *"render exited 1"* ]]; echo $?)
out=$(cd "$sb" && $D render --config /nonexistent); code=$?
check "config: a missing config fails" $([ $code = 1 ] && [[ $out == "diagrams: FAIL config"* ]]; echo $?)

total=$((pass + fail))
if [ $fail = 0 ] && [ $total -gt 0 ]; then echo "diagrams-selftest: PASS $total cases"; exit 0; fi
echo "diagrams-selftest: FAIL $fail of $total cases"; exit 1
