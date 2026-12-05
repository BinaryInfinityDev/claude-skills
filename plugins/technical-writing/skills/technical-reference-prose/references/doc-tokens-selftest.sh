#!/usr/bin/env bash
# doc-tokens-selftest.sh — exercise doc-tokens.sh against fixtures.
#
#   ./doc-tokens-selftest.sh          # a few seconds, bash and awk and git only, no network
#
# A throwaway sandbox, one case per behaviour the token check is relied on for, and every case watched to fail
# before the case was kept. Run this suite whenever `doc-tokens.sh`, this suite or `thresholds.conf` changes.
#
# What the suite pins, and why each case is here rather than assumed:
#
#   * Every token class is extracted, and each class's edges hold: an identifier inside a code span still counts
#     as an identifier, a link inside a code span is no link, a `#` after a word character, `&` or `/` is no issue
#     reference, a number inside a word is no number, a list marker is no number, a number inside a fenced block
#     counts only as part of the block's line, and a bold span or a code span that a line break splits is one
#     token. A class that silently stopped matching would make every compare report "no token fell".
#   * `compare` reports a dropped token and exits 1, reports nothing and exits 0 when every count rose or held,
#     and lists the risen tokens only under `--all`. A compare that exited 0 on a drop would pass every rewrite. An
#     original with no token at all compares like any other, so a rewrite that adds tokens to it reports no fall.
#   * Whitespace is a fact inside code only. A fenced block moved into a list item and a code span that a rewrap
#     splits change no token, while a line re-indented inside a fenced block, a code span's collapsed inner spaces
#     and a tab turned into a space each drop a token. A check that ignored whitespace in code would pass a
#     rewrite that changed the nesting of a YAML block.
#   * A fenced block closes only on its own delimiter, as CommonMark reads it: a run of the block's character, at
#     least as long as the opening run, with nothing after the run. A shorter run inside a longer fence, a run of
#     the other character and a run with text after it stay lines of the block, and a line whose opening backticks
#     are followed by another backtick is inline code rather than a fence. The token extractor and the advisory
#     check read fences alike. A check that closed a block on any fence line would read a nested example's code as
#     prose and pass a rewrite that changed it.
#   * A fenced block inside a container is code: a block inside a block quote, nested block quotes included, and a
#     block that opens on a list item's first line. A changed line inside each block is reported, and the advisory
#     check skips each block. A block moved to the margin keeps every token, since each line loses the opening
#     line's block-quote markers, a marker's optional space and the fence's indentation, while a deeper `>` inside
#     the block stays text. A quoted block that the block quote ends before any closing fence ends with the block
#     quote, so the text after the block quote is prose. A line of block-quote markers alone is a blank line inside
#     the block quote, so the token extractor and the advisory check both end a quoted paragraph there. A check that
#     looked for a fence only at the margin would read quoted code as prose and pass a rewrite that changed the code.
#   * A closing fence is indented less than four columns past the opening fence, a tab advancing to the next
#     multiple of four. A fence run indented further stays a line of the block, at the margin, on a list item and
#     after a tab, and a run indented less closes the block. A check that closed the block on any fence run would
#     read the rest of the block as prose and pass a rewrite that changed it.
#   * A link target is one token in every form that GitHub links: an inline link with or without a title, a destination
#     in angle brackets or holding a balanced pair of parentheses, a reference definition, an autolink and a bare URL. A
#     bare URL loses the trailing marks and the unbalanced closing parenthesis that GitHub leaves out of the link, and
#     links only at the start of a paragraph or after whitespace, `*`, `_`, `~` or `(`. A target moved between the forms
#     keeps its token. A footnote's definition, a line that only looks like a definition and a definition inside a
#     paragraph are prose, and a bare issue URL counts as a link and as an issue. A check that missed a form would pass
#     a rewrite that changed a target written in that form, and report a fall when a rewrite changed only the form.
#   * `compare --base` reads the document at the revision and in the working tree with the document's part
#     directory on both sides, so a lossless split into a summary plus parts reports no fall, and a split that
#     dropped a sentence reports the sentence's tokens.
#   * `advise` reports each kind of candidate against a fixture threshold file, exempts what the standard exempts
#     (a fenced block, the front matter, a line that cannot wrap, a name written earlier in the sentence), and
#     refuses a threshold file with a missing key or a value that is not a positive whole number rather than
#     moving a threshold to zero.
#   * A heading-form requirement keeps a heading below its own, such as a scenario heading, inside its word count,
#     and ends at the next heading at its own level. A count that stopped at the scenario heading would never report
#     a requirement whose scenarios run long, which is the layout the requirement division writes.
#   * `advise` reads the real `thresholds.conf` by default, so the real file parses with all five keys.
set -uo pipefail

# THIS SUITE MUST NOT BE ABLE TO REACH THE REPOSITORY IT IS RUN FROM. Git exports GIT_DIR and friends into every
# hook it runs, and they outrank the working directory, so the suite defends itself rather than trusting a hook to
# have cleared them.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_PREFIX GIT_QUARANTINE_PATH
export GIT_AUTHOR_NAME=selftest GIT_AUTHOR_EMAIL=selftest@example.invalid
export GIT_COMMITTER_NAME=selftest GIT_COMMITTER_EMAIL=selftest@example.invalid

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOKENS="$SCRIPT_DIR/doc-tokens.sh"
REAL_THRESHOLDS="$SCRIPT_DIR/thresholds.conf"
unset DOC_TOKENS_THRESHOLDS
[[ -x "$TOKENS" ]] || { echo "selftest: $TOKENS missing or not executable" >&2; exit 2; }

SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/doc-tokens-selftest.XXXXXX")
trap 'rm -rf "$SANDBOX"' EXIT

failures=0
pass() { printf '  ok   %s\n' "$1"; }
skip() { printf '  skip %s\n' "$1"; }
fail() { printf '  FAIL %s\n       %s\n' "$1" "$2" >&2; failures=$((failures + 1)); }

# ----- the enclosing clone must come out of this untouched -----
#
# The compare cases below build a git sandbox, so this suite carries a three-field invariant: HEAD's sha and symref, the shared config minus `branch.*`, and
# the `refs/heads/selftest-*` names.
ENCLOSING=$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null) || ENCLOSING=""
ENCLOSING_COMMON=""
if [[ -n "$ENCLOSING" ]]; then
    ENCLOSING_COMMON=$(CDPATH= cd -- "$ENCLOSING" 2>/dev/null \
        && CDPATH= cd -- "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P) \
        || ENCLOSING_COMMON=""
fi
enclosing_state() {
    [[ -n "$ENCLOSING_COMMON" ]] || return 0
    git -C "$ENCLOSING" rev-parse HEAD 2>/dev/null || echo "head-unreadable"
    git -C "$ENCLOSING" symbolic-ref -q HEAD 2>/dev/null || echo "head-detached"
    { git config --file "$ENCLOSING_COMMON/config" --list 2>/dev/null || echo "config-unreadable"; } \
        | grep -v '^branch\.'
    git -C "$ENCLOSING" for-each-ref --format='%(refname)' 'refs/heads/selftest-*' 2>/dev/null
}
enclosing_before=$(enclosing_state)

TAB=$(printf '\t')

# has_token <counts-file> <count> <class> <token>: the counts file holds exactly that line.
has_token() {
    grep -qxF "$2$TAB$3$TAB$4" "$1"
}

# lacks_class_token <counts-file> <class> <token>: no count of that class and token appears.
lacks_class_token() {
    ! grep -qE "^[0-9]+$TAB$2$TAB$(printf '%s' "$3" | sed 's/[][\.*^$/]/\\&/g')\$" "$1"
}

echo "selftest: token extraction"

cat >"$SANDBOX/classes.md" <<'MD'
# Heading with `HeadingCode` and REQ-HD-1

A paragraph naming `ReportBuilder.Entry` twice: `ReportBuilder.Entry`, and ``a `nested` span``.
The id `REQ-GO-2.4` sits in a code span, REQ-CF-10 does not, and [a link](docs/guide.md#anchor) points away.
A code span [`not/a/link`](real/target.md) is link text; `[x](inside/code.md)` is no link at all.
Issue #478 counts, and so does [the pull](https://github.com/o/r/pull/837); &#39; and page/#8 and a#5 do not.
The marker 118 <!-- count:docs/definedItems --> is a count marker.
A **bold span split
across a line break** is one token, and **Bold** is another.
Numbers: 7.5 and 2,500 and 60 count; M0 and v4 do not.
Every rule must hold; it never fails, only always. Everyone, nevertheless, mustard, only_once and every2 are not
modal words.

1. A numbered step is no number.
2. Neither is the second.

```json
{"scheduled": 511, "eligible": 532}
```
MD
"$TOKENS" tokens "$SANDBOX/classes.md" >"$SANDBOX/classes.counts" 2>"$SANDBOX/classes.err"
C="$SANDBOX/classes.counts"
check_extraction() { # check_extraction <name> <command...>
    local name=$1
    shift
    if "$@"; then pass "$name"; else fail "$name" "counts: $(tr '\n' ';' <"$C")"; fi
}
check_extraction "a code span is counted, twice when written twice" has_token "$C" 2 code 'ReportBuilder.Entry'
check_extraction "a double-backtick span keeps its inner backticks" has_token "$C" 1 code 'a `nested` span'
check_extraction "a code span in a heading is counted" has_token "$C" 1 code 'HeadingCode'
check_extraction "an identifier in a code span is still an identifier" has_token "$C" 1 req 'REQ-GO-2.4'
check_extraction "an identifier outside a code span is counted" has_token "$C" 1 req 'REQ-CF-10'
check_extraction "an identifier in a heading is counted" has_token "$C" 1 req 'REQ-HD-1'
check_extraction "a link target is counted with its anchor" has_token "$C" 1 link 'docs/guide.md#anchor'
check_extraction "a link whose text is a code span is a link" has_token "$C" 1 link 'real/target.md'
check_extraction "a link inside a code span is no link" lacks_class_token "$C" link 'inside/code.md'
check_extraction "an issue reference is counted" has_token "$C" 1 issue '#478'
check_extraction "a pull URL is an issue reference" has_token "$C" 1 issue 'github.com/o/r/pull/837'
check_extraction "a pull URL is also a link" has_token "$C" 1 link 'https://github.com/o/r/pull/837'
check_extraction "an HTML entity is no issue reference" lacks_class_token "$C" issue '#39'
check_extraction "a fragment after a slash is no issue reference" lacks_class_token "$C" issue '#8'
check_extraction "a hash after a letter is no issue reference" lacks_class_token "$C" issue '#5'
check_extraction "a count marker is counted" has_token "$C" 1 count '<!-- count:docs/definedItems -->'
check_extraction "a bold span split by a line break is one token" has_token "$C" 1 bold 'bold span split across a line break'

# The underscore form of bold is bold too, and an underscore run inside a word opens no span.
printf 'The service __rejects expired credentials__, and snake__case__name and ____ are not bold.\n' >"$SANDBOX/under.md"
"$TOKENS" tokens "$SANDBOX/under.md" >"$SANDBOX/under.counts"
check_extraction "an underscore-delimited bold span is counted" has_token "$SANDBOX/under.counts" 1 bold 'rejects expired credentials'
if [[ $(grep -c "$TAB"bold"$TAB" "$SANDBOX/under.counts") -eq 1 ]]; then
    pass "an underscore run inside a word opens no bold span"
else
    fail "an underscore run inside a word opens no bold span" "$(grep "$TAB"bold"$TAB" "$SANDBOX/under.counts")"
fi
check_extraction "a decimal is one number" has_token "$C" 1 number '7.5'
check_extraction "a grouped number is one number" has_token "$C" 1 number '2,500'
check_extraction "a number inside a word is no number" lacks_class_token "$C" number '0'
check_extraction "an identifier's digits are not numbers" lacks_class_token "$C" number '10'
check_extraction "a list marker is no number" lacks_class_token "$C" number '1'
check_extraction "a second list marker is no number" lacks_class_token "$C" number '2'
check_extraction "a number in a fenced block is no number" lacks_class_token "$C" number '511'
check_extraction "a fenced line is counted whole" has_token "$C" 1 fence '{"scheduled": 511, "eligible": 532}'
# "Everyone", "nevertheless", "mustard", "only_once" and "every2" each start with a modal word, so a word boundary
# that stopped holding, at a letter or at a digit or underscore, would raise one of these counts to 2.
check_extraction "a capitalized modal word is counted, and a longer word is not" has_token "$C" 1 modal 'every'
check_extraction "each modal word is counted, and a longer word is not" has_token "$C" 1 modal 'never'
check_extraction "a modal word is counted once, and a longer word is not" has_token "$C" 1 modal 'must'
check_extraction "the remaining modal words are counted" has_token "$C" 1 modal 'only'

echo "selftest: compare over explicit sources"

cat >"$SANDBOX/before.md" <<'MD'
# Guide

The `runner` script must run 3 times, and REQ-AB-1 says so (#12).
MD
cat >"$SANDBOX/held.md" <<'MD'
# Guide

The `runner` script must run 3 times, and REQ-AB-1 says so (#12). The `runner` script names itself again.
MD
cat >"$SANDBOX/dropped.md" <<'MD'
# Guide

The `runner` script should run 3 times, and REQ-AB-1 says so.
MD
out=$("$TOKENS" compare --before "$SANDBOX/before.md" --after "$SANDBOX/held.md" 2>&1)
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'no token fell' <<<"$out" && ! grep -q '^rose' <<<"$out"; then
    pass "a rewrite that raises or holds every count reports no fall and exits 0"
else
    fail "a rewrite that raises or holds every count reports no fall and exits 0" "rc=$rc; $out"
fi
out=$("$TOKENS" compare --all --before "$SANDBOX/before.md" --after "$SANDBOX/held.md" 2>&1)
if grep -qE "^rose +code +1 +2 +runner$" <<<"$out"; then
    pass "--all lists a risen token"
else
    fail "--all lists a risen token" "$out"
fi
out=$("$TOKENS" compare --before "$SANDBOX/before.md" --after "$SANDBOX/dropped.md" 2>&1)
rc=$?
if [[ $rc -eq 1 ]] && grep -qE "^fell +modal +1 +0 +must$" <<<"$out" && grep -qE "^fell +issue +1 +0 +#12$" <<<"$out" \
    && grep -q '2 token(s) fell' <<<"$out"; then
    pass "a weakened modal and a dropped reference are reported, and compare exits 1"
else
    fail "a weakened modal and a dropped reference are reported, and compare exits 1" "rc=$rc; $out"
fi
printf '# Plain\n\nA plain line with no token at all.\n' >"$SANDBOX/plain-before.md"
printf '# Plain\n\nA plain line with no token at all. The `x` flag must stay.\n' >"$SANDBOX/plain-after.md"
out=$("$TOKENS" compare --all --before "$SANDBOX/plain-before.md" --after "$SANDBOX/plain-after.md" 2>&1)
rc=$?
name="an original with no token reports no fall, and --all lists what the rewrite added as risen"
if [[ $rc -eq 0 ]] && grep -q 'no token fell' <<<"$out" && grep -qE '^rose +code +0 +1 +x$' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi
out=$("$TOKENS" compare --before "$SANDBOX/no-such.md" --after "$SANDBOX/held.md" 2>&1)
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'no such file' <<<"$out"; then
    pass "a missing source is refused with exit 2"
else
    fail "a missing source is refused with exit 2" "rc=$rc; $out"
fi

echo "selftest: whitespace is a fact inside code only"

# ws_fixture <file> <variant>: one document in three versions. `moved` puts the paragraph and the YAML block in a
# list item, which indents the fence and every line of the block alike, and splits a code span at a line break;
# `changed` re-indents one YAML line, collapses a code span's two spaces and turns a tab into a space.
ws_fixture() {
    case "$2" in
        before)
            printf '# Whitespace\n\nThe flag `--pad  two` keeps two spaces, and `./build.sh check` runs the bar.\n\n'
            printf '```yaml\nroot:\n  enabled: true\n```\n\n```text\na\tb\n```\n'
            ;;
        moved)
            printf '# Whitespace\n\n- The flag `--pad  two` keeps two spaces, and `./build.sh\n'
            printf '  check` runs the bar.\n\n'
            printf '  ```yaml\n  root:\n    enabled: true\n  ```\n\n```text\na\tb\n```\n'
            ;;
        changed)
            printf '# Whitespace\n\nThe flag `--pad two` keeps two spaces, and `./build.sh check` runs the bar.\n\n'
            printf '```yaml\nroot:\nenabled: true\n```\n\n```text\na b\n```\n'
            ;;
    esac >"$1"
}
ws_fixture "$SANDBOX/ws-before.md" before
ws_fixture "$SANDBOX/ws-moved.md" moved
ws_fixture "$SANDBOX/ws-changed.md" changed
out=$("$TOKENS" compare --before "$SANDBOX/ws-before.md" --after "$SANDBOX/ws-moved.md" 2>&1)
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'no token fell' <<<"$out"; then
    pass "a fenced block moved into a list item and a code span split by a rewrap change no token"
else
    fail "a fenced block moved into a list item and a code span split by a rewrap change no token" "rc=$rc; $out"
fi
out=$("$TOKENS" compare --before "$SANDBOX/ws-before.md" --after "$SANDBOX/ws-changed.md" 2>&1)
rc=$?
name="a re-indented fenced line, a code span's collapsed spaces and a tab turned to a space are reported"
if [[ $rc -eq 1 ]] && grep -qE '^fell +code +1 +0 +--pad  two$' <<<"$out" \
    && grep -qE '^fell +fence +1 +0 +  enabled: true$' <<<"$out" && grep -qE '^fell +fence +1 +0 +a<TAB>b$' <<<"$out" \
    && grep -q '3 token(s) fell' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi

echo "selftest: a fenced block closes only on its own delimiter"

# fence_fixture <file> <word>: one document whose four probes each hold a line that changes with <word>. A
# three-backtick block inside a four-backtick fence, a backtick run inside a tilde fence, a backtick run with text
# after it inside a backtick fence, and a prose line that opens on a triple-backtick code span.
fence_fixture() {
    {
        printf '# Fences\n\n````markdown\n```sh\necho %s\n```\n````\n\n' "$2"
        printf '~~~text\n```\ntilde %s\n~~~\n\n' "$2"
        printf '```text\n```sh is a line of the block\nplain %s\n```\n\n' "$2"
        printf '```x``` is inline code, and `code %s` is a span.\n' "$2"
    } >"$1"
}
fence_fixture "$SANDBOX/fence-before.md" alpha
fence_fixture "$SANDBOX/fence-changed.md" beta
out=$("$TOKENS" compare --before "$SANDBOX/fence-before.md" --after "$SANDBOX/fence-changed.md" 2>&1)
rc=$?
name="a changed line under a shorter, a different and a trailing-text fence run, and in a code span, is reported"
if [[ $rc -eq 1 ]] && grep -qE '^fell +fence +1 +0 +echo alpha$' <<<"$out" \
    && grep -qE '^fell +fence +1 +0 +tilde alpha$' <<<"$out" && grep -qE '^fell +fence +1 +0 +plain alpha$' <<<"$out" \
    && grep -qE '^fell +code +1 +0 +code alpha$' <<<"$out" && grep -q '4 token(s) fell' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi

# indent_fixture <file> <word>: three probes, each holding a line that changes with <word>. A block at the margin
# whose first line is a backtick run indented four columns; a block on a list item's first line whose first line is
# a run indented four columns past the item's fence, closed by a fence indented three columns past it; and a block
# at the margin whose first line is a tab-indented run, closed by a fence indented three spaces. A bold span after
# each of the last two blocks shows where the block closed.
indent_fixture() {
    {
        printf '# Indented fences\n\n```sh\n    ```\nindent %s\n```\n\n' "$2"
        printf -- '- ```sh\n      ```\n  item %s\n     ```\n\n' "$2"
        printf '  After the item block, **item %s** is bold.\n\n' "$2"
        printf '```text\n\t```\ntab %s\n   ```\n\nAfter the tab block, **tab %s** is bold.\n' "$2" "$2"
    } >"$1"
}
indent_fixture "$SANDBOX/indent-before.md" alpha
indent_fixture "$SANDBOX/indent-changed.md" beta
out=$("$TOKENS" compare --before "$SANDBOX/indent-before.md" --after "$SANDBOX/indent-changed.md" 2>&1)
rc=$?
name="a run indented four columns past the opening fence is a line of the block, and a run indented three closes it"
if [[ $rc -eq 1 ]] && grep -qE '^fell +fence +1 +0 +indent alpha$' <<<"$out" \
    && grep -qE '^fell +fence +1 +0 +item alpha$' <<<"$out" && grep -qE '^fell +bold +1 +0 +item alpha$' <<<"$out" \
    && grep -qE '^fell +fence +1 +0 +tab alpha$' <<<"$out" && grep -qE '^fell +bold +1 +0 +tab alpha$' <<<"$out" \
    && grep -q '5 token(s) fell' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi

echo "selftest: a fenced block inside a container is code"

# container_fixture <file> <word>: four probes, each holding a token that changes with <word>. A tilde block in a
# block quote, with an indented line and a deeper `>` inside the block; a block in a nested block quote, whose fence
# lines leave out the optional space after the inner `>` while the block's line keeps the space; a block on a list
# item's first line, with an indented line; and a quoted block that the block quote ends before any closing fence,
# followed by a bold span after the block quote. Between the third probe and the fourth, two quoted
# paragraphs that a line of `>` alone divides hold a `**` each, which a reader joining the paragraphs would count as
# one bold span.
container_fixture() {
    {
        printf '# Containers\n\n> ~~~sh\n> echo %s\n>   quote indent\n> > kept marker\n> ~~~\n\n' "$2"
        printf '> >```sh\n> > nested %s\n> >```\n\n' "$2"
        printf -- '- ```sh\n  item %s\n    item indent\n  ```\n\n' "$2"
        printf '> Quoted **one\n>\n> two** apart.\n\n'
        printf '> ```sh\n> unclosed\n\nAfter the quote, **%s** is bold.\n' "$2"
    } >"$1"
}
# margin_fixture <file>: the probes of container_fixture with <word> alpha, every block and paragraph at the margin.
margin_fixture() {
    {
        printf '# Containers\n\n~~~sh\necho alpha\n  quote indent\n> kept marker\n~~~\n\n'
        printf '```sh\nnested alpha\n```\n\n```sh\nitem alpha\n  item indent\n```\n\n'
        printf 'Quoted **one\n\ntwo** apart.\n\n'
        printf '```sh\nunclosed\n```\n\nAfter the quote, **alpha** is bold.\n'
    } >"$1"
}
container_fixture "$SANDBOX/container-before.md" alpha
container_fixture "$SANDBOX/container-changed.md" beta
margin_fixture "$SANDBOX/container-margin.md"
out=$("$TOKENS" compare --before "$SANDBOX/container-before.md" --after "$SANDBOX/container-changed.md" 2>&1)
rc=$?
name="a changed line in a quoted, a nested quoted and a list item's block, and prose after a quote's end, are reported"
if [[ $rc -eq 1 ]] && grep -qE '^fell +fence +1 +0 +echo alpha$' <<<"$out" \
    && grep -qE '^fell +fence +1 +0 +nested alpha$' <<<"$out" && grep -qE '^fell +fence +1 +0 +item alpha$' <<<"$out" \
    && grep -qE '^fell +bold +1 +0 +alpha$' <<<"$out" && grep -q '4 token(s) fell' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi
C="$SANDBOX/container.counts"
"$TOKENS" tokens "$SANDBOX/container-before.md" >"$C" 2>&1
check_extraction "a quoted block's line loses one block-quote marker and keeps a deeper one as text" \
    has_token "$C" 1 fence '> kept marker'
check_extraction "a quoted block's line keeps the line's indentation inside the block" \
    has_token "$C" 1 fence '  quote indent'
out=$("$TOKENS" compare --all --before "$SANDBOX/container-margin.md" --after "$SANDBOX/container-before.md" 2>&1)
rc=$?
name="blocks and paragraphs moved from the margin into block quotes or onto a list item's first line keep every token"
if [[ $rc -eq 0 ]] && grep -q 'no token fell' <<<"$out" && ! grep -q '^rose' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi

echo "selftest: a link target counts in every form that GitHub links"

# link_fixture <file> <word>: one link target per form, each changing with <word>. Inline links with a title in
# double quotes, single quotes and parentheses; an inline link with a destination in angle brackets; an inline link
# with spaces inside its parentheses; an inline link whose destination holds a balanced pair of parentheses; an
# autolink; a bare URL before a full stop; a bare URL in parentheses; a bare `www.` URL; and reference definitions
# with a plain destination and a title, and with an angle-bracket destination.
link_fixture() {
    local w=$2
    cat >"$1" <<MD
# Links

See [one]($w-double.md "Title"), [two]($w-single.md 'Title'), [three]($w-paren.md (Title)) and [four](<$w angle.md>).
Then [five]( $w-space.md ) and [six](https://example.invalid/$w-(wiki)) as well.

An autolink, <https://example.invalid/$w-auto>, a bare URL, https://example.invalid/$w-bare. A bare URL in
parentheses (https://example.invalid/$w-wrapped), and www.example.invalid/$w-www as well.

[ref]: $w-ref.md "Title"
[angle]: <https://example.invalid/$w angle-ref>
MD
}
link_fixture "$SANDBOX/link-before.md" alpha
link_fixture "$SANDBOX/link-changed.md" beta
out=$("$TOKENS" compare --before "$SANDBOX/link-before.md" --after "$SANDBOX/link-changed.md" 2>&1)
rc=$?
name="a changed target in each form of link is reported, less the punctuation that GitHub leaves out of a bare URL"
links=$(sed -nE 's/^fell +link +1 +0 +//p' <<<"$out")
missing=""
for target in alpha-double.md alpha-single.md alpha-paren.md 'alpha angle.md' alpha-space.md \
    'https://example.invalid/alpha-(wiki)' https://example.invalid/alpha-auto https://example.invalid/alpha-bare \
    https://example.invalid/alpha-wrapped www.example.invalid/alpha-www alpha-ref.md \
    'https://example.invalid/alpha angle-ref'; do
    grep -qxF -- "$target" <<<"$links" || missing="$missing [$target]"
done
if [[ $rc -eq 1 && -z "$missing" ]] && grep -q '12 token(s) fell' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; missing:$missing; $out"
fi

# One target written as an inline link four times, then as an inline link, an autolink, a bare URL and a reference
# definition that a reference link uses; and a target holding a balanced pair of parentheses, written as an inline link
# twice, then as a bare URL and a reference definition.
printf '# Forms\n\n' >"$SANDBOX/forms-before.md"
printf 'See [a](https://example.invalid/same), [b](https://example.invalid/same), ' >>"$SANDBOX/forms-before.md"
printf '[c](https://example.invalid/same) and [d](https://example.invalid/same).\n\n' >>"$SANDBOX/forms-before.md"
printf 'Also [e](https://example.invalid/w_(x)) and [f](https://example.invalid/w_(x)).\n' >>"$SANDBOX/forms-before.md"
printf '# Forms\n\n' >"$SANDBOX/forms-after.md"
printf 'See [a](https://example.invalid/same), <https://example.invalid/same>, ' >>"$SANDBOX/forms-after.md"
printf 'https://example.invalid/same and [d][same].\n\n' >>"$SANDBOX/forms-after.md"
printf '[same]: https://example.invalid/same\n\n' >>"$SANDBOX/forms-after.md"
printf 'Also https://example.invalid/w_(x) and [f][wiki].\n\n' >>"$SANDBOX/forms-after.md"
printf '[wiki]: https://example.invalid/w_(x)\n' >>"$SANDBOX/forms-after.md"
out=$("$TOKENS" compare --all --before "$SANDBOX/forms-before.md" --after "$SANDBOX/forms-after.md" 2>&1)
rc=$?
name="a target moved between an inline link, an autolink, a bare URL and a reference definition keeps its token"
if [[ $rc -eq 0 ]] && grep -q 'no token fell' <<<"$out" && ! grep -q '^rose' <<<"$out"; then
    pass "$name"
else
    fail "$name" "rc=$rc; $out"
fi

cat >"$SANDBOX/not-links.md" <<'MD'
# Not links

A word runs into xhttps://example.invalid/glued and `see https://example.invalid/code here` is code.

[^note]: Footnote.

[Note]: see the **guide
here** today.

[open]: unbalanced(paren.md
[next]: next.md

A paragraph runs on with **one
[label]: https://example.invalid/mid
two** in it, and https://github.com/o/r/issues/12 is an issue.
MD
C="$SANDBOX/not-links.counts"
"$TOKENS" tokens "$SANDBOX/not-links.md" >"$C" 2>&1
check_extraction "a bare URL after a word character is no link" \
    lacks_class_token "$C" link 'https://example.invalid/glued'
check_extraction "a bare URL inside a code span is no link" lacks_class_token "$C" link 'https://example.invalid/code'
check_extraction "a footnote's definition is no reference definition" lacks_class_token "$C" link 'Footnote.'
check_extraction "a line that only looks like a definition stays in its paragraph" has_token "$C" 1 bold 'guide here'
check_extraction "a definition cannot interrupt a paragraph" has_token "$C" 1 bold 'one [label]: two'
check_extraction "a destination with an unbalanced parenthesis is no definition, so the next line is prose" \
    lacks_class_token "$C" link 'next.md'
check_extraction "a bare issue URL counts as a link" has_token "$C" 1 link 'https://github.com/o/r/issues/12'
check_extraction "a bare issue URL counts as an issue" has_token "$C" 1 issue 'github.com/o/r/issues/12'

# has_links <counts-file> <target...>: each target is a link token, counted once.
has_links() {
    local counts=$1 target
    shift
    for target in "$@"; do has_token "$counts" 1 link "$target" || return 1; done
}
cat >"$SANDBOX/bare-urls.md" <<'MD'
# Bare URLs

https://example.invalid/start opens the paragraph.

Marks: https://example.invalid/t1? https://example.invalid/t2! https://example.invalid/t3. https://example.invalid/t4,
https://example.invalid/t5: https://example.invalid/t6* https://example.invalid/t7_ https://example.invalid/t8~ end.

Wrapped: **https://example.invalid/w1** _https://example.invalid/w2_ ~https://example.invalid/w3~ and
https://example.invalid/w4(x) and https://example.invalid/w5(x)).
MD
C="$SANDBOX/bare-urls.counts"
"$TOKENS" tokens "$SANDBOX/bare-urls.md" >"$C" 2>&1
check_extraction "a bare URL at the start of a paragraph is a link" \
    has_token "$C" 1 link 'https://example.invalid/start'
check_extraction "a bare URL loses each trailing mark that GitHub leaves out of the link" has_links "$C" \
    https://example.invalid/t{1..8}
check_extraction "a bare URL after *, _ or ~ is a link, less the closing marks" has_links "$C" \
    https://example.invalid/w{1..3}
check_extraction "a bare URL keeps a closing parenthesis that it opens and loses one that it does not" has_links "$C" \
    'https://example.invalid/w4(x)' 'https://example.invalid/w5(x)'

echo "selftest: compare --base over a split into a summary plus parts"

# The script resolves the repository from the current directory, so each compare below runs from inside the
# sandbox repository.
REPO="$SANDBOX/repo"
mkdir -p "$REPO"
git -c init.defaultBranch=selftest-main init -q "$REPO"
cat >"$REPO/guide.md" <<'MD'
# Guide

## Part one

The `alpha` setting must stay at 4, as REQ-AB-1 states.

## Part two

The `beta` setting never exceeds 9, as [the spec](spec.md#beta) states.
MD
git -C "$REPO" add -A
git -C "$REPO" commit -qm base
BASE=$(git -C "$REPO" rev-parse HEAD)
mkdir -p "$REPO/guide"
cat >"$REPO/guide.md" <<'MD'
# Guide

| part | sections |
| --- | --- |
| [Part one](guide/one.md) | the alpha setting |
| [Part two](guide/two.md) | the beta setting |
MD
cat >"$REPO/guide/one.md" <<'MD'
# Guide, part one

## Part one

The `alpha` setting must stay at 4, as REQ-AB-1 states.
MD
cat >"$REPO/guide/two.md" <<'MD'
# Guide, part two

## Part two

The `beta` setting never exceeds 9, as [the spec](../spec.md#beta) states.
MD
out=$(cd "$REPO" && "$TOKENS" compare --base "$BASE" guide.md 2>&1)
rc=$?
if [[ $rc -eq 1 ]] && grep -qE "^fell +link +1 +0 +spec.md#beta$" <<<"$out" && grep -q '1 token(s) fell' <<<"$out" \
    && grep -q 'after   guide/one.md' <<<"$out" && grep -q 'after   guide/two.md' <<<"$out"; then
    pass "a split reads the part directory, and only the repointed link falls"
else
    fail "a split reads the part directory, and only the repointed link falls" "rc=$rc; $out"
fi
git -C "$REPO" add -A
git -C "$REPO" commit -qm split
SPLIT=$(git -C "$REPO" rev-parse HEAD)
sed -i 's/ never exceeds 9,/ stays small,/' "$REPO/guide/two.md"
out=$(cd "$REPO" && "$TOKENS" compare --base "$BASE" guide.md 2>&1)
if grep -qE "^fell +modal +1 +0 +never$" <<<"$out" && grep -qE "^fell +number +1 +0 +9$" <<<"$out"; then
    pass "a split that dropped a clause reports the clause's tokens"
else
    fail "a split that dropped a clause reports the clause's tokens" "$out"
fi
# The base revision of this compare already holds the part directory, so a base side that skipped the directory
# would hold no "never" to fall from.
out=$(cd "$REPO" && "$TOKENS" compare --base "$SPLIT" guide.md 2>&1)
rc=$?
if [[ $rc -eq 1 ]] && grep -qE "^fell +modal +1 +0 +never$" <<<"$out" && grep -q "before  $SPLIT:guide/two.md" <<<"$out"; then
    pass "a base revision's part directory is read, so a part edited after the split reports its fall"
else
    fail "a base revision's part directory is read, so a part edited after the split reports its fall" "rc=$rc; $out"
fi
out=$(cd "$REPO" && "$TOKENS" compare --before "$BASE:guide.md" --after guide.md guide/one.md 2>&1)
if grep -qE "^fell +code +1 +0 +beta$" <<<"$out"; then
    pass "a <rev>:<path> source reads the file at the revision"
else
    fail "a <rev>:<path> source reads the file at the revision" "$out"
fi

echo "selftest: advise"

cat >"$SANDBOX/small.conf" <<'CONF'
# fixture thresholds, small enough that one short fixture crosses each
file_split_kb=1
table_row_chars=40
paragraph_words=12
requirement_words=20
line_columns=60
CONF
{
    printf -- '---\nname: fixture\ndescription: It is front matter and is never checked by any rule at all here.\n---\n\n'
    printf '# Advise fixture\n\n'
    printf 'One two three four five six seven eight nine ten eleven twelve thirteen fourteen.\n\n'
    printf '| a | b |\n| --- | --- |\n| a row that is long enough to pass forty | x |\n\n'
    printf -- '- **REQ-AB-1** — The requirement runs on and on with words, many words, more words than twenty, as\n'
    printf '  this continuation adds still more words to the count.\n'
    printf -- '- **REQ-AB-2** — Short.\n\n'
    printf 'It runs. The `x` script runs, and it stops.\n\n'
    printf -- '- a list item with no end\n\n'
    printf 'A line that is longer than sixty columns because it keeps going on.\n\n'
    printf 'See https://example.invalid/a/very/long/url/that/cannot/wrap/anywhere/at/all/because/it/has/no/spaces.\n\n'
    printf '```\nIt runs in a fence, and a fence is never checked by the advisory scan at all whatever it says.\n```\n'
    printf '\n````markdown\n```\nIt runs in a nested fence, which the advisory scan never checks however it reads.\n'
    printf '```\n````\n\n'
    printf '> ```\n> It runs in a quoted fence, and the advisory scan never checks a quoted fence at all.\n> ```\n\n'
    printf -- '- ```\n  It runs in a list fence, and the advisory scan never checks a list fence at all here.\n'
    printf '  ```\n\n'
    printf '> First quoted paragraph holds exactly eight words here.\n>\n'
    printf '> Second quoted paragraph holds eight words as well.\n\n'
    printf '## REQ-AC-1 A heading requirement\n\nShort obligation.\n\n#### Scenario: a long scenario\n\n'
    printf 'Given one two three four five six seven eight nine ten eleven twelve thirteen.\n\n'
    printf '## REQ-AC-2 A second heading requirement\n\nShort.\n\n## Notes on the heading form\n\n'
    printf 'One two three four five six seven eight nine ten eleven twelve thirteen fourteen.\n\n'
    head -c 1200 /dev/zero | tr '\0' 'x'
    printf '.\n'
} >"$SANDBOX/advise.md"
out=$("$TOKENS" advise --thresholds "$SANDBOX/small.conf" "$SANDBOX/advise.md" 2>&1)
rc=$?
expect_advice() { # expect_advice <name> <extended regex the output must match>
    if grep -qE "$2" <<<"$out"; then pass "$1"; else fail "$1" "$out"; fi
}
refute_advice() { # refute_advice <name> <extended regex the output must not match>
    if grep -qE "$2" <<<"$out"; then fail "$1" "$out"; else pass "$1"; fi
}
if [[ $rc -eq 0 ]]; then pass "advise exits 0 with candidates to report"; else fail "advise exits 0 with candidates to report" "rc=$rc; $out"; fi
expect_advice "a file over file_split_kb is reported" 'advise\.md:0: file: [0-9]+ bytes exceed file_split_kb=1'
expect_advice "a paragraph over paragraph_words is reported" 'advise\.md:[0-9]+: paragraph: paragraph of 14 words'
expect_advice "a table with a row over table_row_chars is reported" 'advise\.md:[0-9]+: table: 1 of 3 rows exceed table_row_chars=40'
expect_advice "a requirement over requirement_words is reported" 'requirement: REQ-AB-1 has [0-9]+ words'
refute_advice "a requirement ends where its list item ends, so a short one is not reported" 'REQ-AB-2 has'
expect_advice "a sentence that opens with a bare pronoun is reported" "pronoun: 'It' opens: It runs\\."
refute_advice "a pronoun after a name in the same sentence is not reported" "'it' before any name in: The"
expect_advice "a list item that ends no sentence is reported" 'fragment: list item does not end a sentence: a list item with no end'
expect_advice "a line over line_columns is reported" 'line: [0-9]+ columns exceed line_columns=60'
url_line=$(grep -n 'example\.invalid' "$SANDBOX/advise.md" | cut -d: -f1)
long_line=$(grep -n 'longer than sixty' "$SANDBOX/advise.md" | cut -d: -f1)
expect_advice "the line over line_columns is the one reported" "advise\\.md:$long_line: line: "
refute_advice "a line that cannot wrap is not reported" "advise\\.md:$url_line: line: "
refute_advice "the front matter is not checked" 'front matter'
refute_advice "a fenced block is not checked" 'in a fence'
refute_advice "a line under a shorter fence run inside a longer fence is not checked" 'nested fence'
quoted_fence=$(grep -n 'quoted fence' "$SANDBOX/advise.md" | cut -d: -f1)
list_fence=$(grep -n 'list fence' "$SANDBOX/advise.md" | cut -d: -f1)
refute_advice "a fenced block inside a block quote is not checked" \
    "advise\\.md:($((quoted_fence - 1))|$quoted_fence|$((quoted_fence + 1))): "
refute_advice "a fenced block on a list item's first line is not checked" \
    "advise\\.md:($((list_fence - 1))|$list_fence|$((list_fence + 1))): "
quoted_para=$(grep -n 'First quoted paragraph' "$SANDBOX/advise.md" | cut -d: -f1)
refute_advice "a line of block-quote markers alone ends a quoted paragraph" "advise\\.md:$quoted_para: paragraph: "
expect_advice "a scenario heading below a heading requirement counts toward the requirement" 'requirement: REQ-AC-1 has'
refute_advice "a heading at a heading requirement's own level ends the requirement" 'REQ-AC-2 has'

printf 'file_split_kb=60\ntable_row_chars=300\nparagraph_words=150\nline_columns=120\n' >"$SANDBOX/missing.conf"
out=$("$TOKENS" advise --thresholds "$SANDBOX/missing.conf" "$SANDBOX/advise.md" 2>&1)
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'sets no requirement_words' <<<"$out"; then
    pass "a thresholds file missing a key is refused, naming the key"
else
    fail "a thresholds file missing a key is refused, naming the key" "rc=$rc; $out"
fi
printf 'file_split_kb=60\ntable_row_chars=0\nparagraph_words=150\nrequirement_words=400\nline_columns=120\n' \
    >"$SANDBOX/zero.conf"
out=$("$TOKENS" advise --thresholds "$SANDBOX/zero.conf" "$SANDBOX/advise.md" 2>&1)
rc=$?
if [[ $rc -eq 2 ]] && grep -q "table_row_chars to '0'" <<<"$out"; then
    pass "a threshold of zero is refused"
else
    fail "a threshold of zero is refused" "rc=$rc; $out"
fi
printf 'file_split_kb=sixty\ntable_row_chars=300\nparagraph_words=150\nrequirement_words=400\nline_columns=120\n' \
    >"$SANDBOX/word.conf"
out=$("$TOKENS" advise --thresholds "$SANDBOX/word.conf" "$SANDBOX/advise.md" 2>&1)
rc=$?
if [[ $rc -eq 2 ]] && grep -q "file_split_kb to 'sixty'" <<<"$out"; then
    pass "a threshold that is not a number is refused"
else
    fail "a threshold that is not a number is refused" "rc=$rc; $out"
fi

printf '# Short\n\nA short document.\n' >"$SANDBOX/short.md"
out=$("$TOKENS" advise "$SANDBOX/short.md" 2>&1)
rc=$?
if [[ $rc -eq 0 ]] && grep -qE 'thresholds from (.*/)?thresholds\.conf$' <<<"$out" \
    && grep -q '0 candidate(s)' <<<"$out"; then
    pass "advise reads the real thresholds file by default, and the real file parses"
else
    fail "advise reads the real thresholds file by default, and the real file parses" "rc=$rc; $out"
fi

out=$("$TOKENS" frobnicate 2>&1)
rc=$?
if [[ $rc -eq 2 ]] && grep -q "unknown command 'frobnicate'" <<<"$out"; then
    pass "an unknown command is refused with exit 2"
else
    fail "an unknown command is refused with exit 2" "rc=$rc; $out"
fi

echo "selftest: the enclosing clone comes out untouched"

if [[ -z "$ENCLOSING_COMMON" ]]; then
    skip "the enclosing repository is unchanged (not run from inside a git checkout)"
else
    enclosing_after=$(enclosing_state)
    if [[ "$enclosing_before" == "$enclosing_after" ]]; then
        pass "the enclosing repository's HEAD, shared config and selftest-* branches are unchanged"
    else
        fail "the enclosing repository's HEAD, shared config and selftest-* branches are unchanged" \
            "$(diff <(printf '%s\n' "$enclosing_before") <(printf '%s\n' "$enclosing_after") | head -20)"
    fi
fi

echo
if [[ $failures -eq 0 ]]; then
    echo "selftest: all checks passed"
    exit 0
fi
echo "selftest: $failures check(s) failed" >&2
exit 1
