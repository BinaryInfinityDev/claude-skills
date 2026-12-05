#!/usr/bin/env bash
# doc-tokens.sh — the token check and the advisory check of the technical-reference-prose standard.
#
#   doc-tokens.sh compare [--base <rev>] [--all] <path>...
#   doc-tokens.sh compare [--all] --before <src>... --after <src>...
#   doc-tokens.sh tokens <src>...
#   doc-tokens.sh advise [--thresholds <file>] <path>...
#
# A <src> is a file in the working tree, or `<rev>:<path>` for the file as the file stood at a git revision, the
# path written from the repository root. A <path> is a markdown file in the working tree.
#
# Run it from inside the repository whose documents it reads: the repository is the git work tree that holds the
# current directory, not the directory this script is installed in.
#
# WHAT THE TOKEN CHECK IS FOR. A rewrite of an existing document to the standard of the `technical-reference-prose`
# skill (the `SKILL.md` one directory above this script) must be lossless. A diff of a reworded section cannot prove that nothing was dropped, so the token
# check counts the facts-bearing tokens of the original and of the rewrite and reports every token whose count
# fell. The style rules repeat names, so a faithful rewrite raises or holds every count; a fall means that text was
# dropped or that a rule was weakened, and the pull request lists each fall as restored or as justified.
#
# THE TOKEN CLASSES, each counted per distinct token:
#   code    the content of an inline code span, its inner whitespace kept
#   link    a link target, in any of the forms that GitHub links: an inline link's destination, with or without a
#           title; a reference definition's destination; an autolink; or a bare URL
#   req     a requirement identifier, `REQ-<AREA>-<n>` or `REQ-<AREA>-<n>.<k>`
#   issue   an issue or pull request reference, `#<n>` or a GitHub issue or pull URL
#   count   a `count:` marker
#   bold    the content of a bold span, written with `**` or with `__`
#   number  a number outside the classes above
#   modal   one of the words must, never, only, every, always
#   fence   a non-blank line of a fenced code block, its indentation inside the block kept
#
# `compare --base <rev> <path>...` reads each <path> at <rev> and in the working tree, and on each side adds the
# files of the path's part directory (`guide.md` beside `guide/`), so a split into a summary plus parts compares the
# whole document with the whole document. <rev> defaults to the merge base of HEAD and `origin/main`. The compare
# exits 1 when a token fell and 0 when none fell; `--all` lists the tokens that rose as well.
#
# THE ADVISORY CHECK, `advise`, reads the five thresholds from the `thresholds.conf` beside this script (or the file
# named by `--thresholds`, or by the environment variable DOC_TOKENS_THRESHOLDS for a repository's own copy) and lists
# candidate violations for a reviewer: a file, a table, a paragraph or list item, a requirement or a line over a
# threshold, a pronoun that may stand for a technical entity, and a paragraph or list item that may be a fragment.
# The advisory check always exits 0 once the thresholds parse: a script cannot tell a pronoun that names a
# technical entity from a pronoun that names anything else, so no style rule is a gate.
#
# PORTABILITY. Bash and POSIX awk only, run under `LC_ALL=C` so that mawk and gawk read the same bytes; a character
# count strips UTF-8 continuation bytes first. No interval expressions, which older mawk releases lack.
#
# Selftest: `doc-tokens-selftest.sh`, beside this script. Run it after any change to this script or to
# `thresholds.conf`.
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || REPO_ROOT=$PWD
DEFAULT_THRESHOLDS="${DOC_TOKENS_THRESHOLDS:-$SCRIPT_DIR/thresholds.conf}"
THRESHOLD_KEYS="file_split_kb table_row_chars paragraph_words requirement_words line_columns"

die() {
    echo "doc-tokens: $*" >&2
    exit 2
}

usage() {
    sed -n '4,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

# ---------------------------------------------------------------------------- the fence reader

# Code fences, read as CommonMark reads them, for the token extractor and the advisory check alike; each awk program
# below runs with these functions prepended. A fence opens on a run of three or more backticks or tildes, except
# that the info string after a backtick run holds no backtick: a line that opens on ```x``` opens an inline code
# span, not a block. A block closes only on a run of the block's own character, at least as long as the opening
# run, with nothing after the run. Any other line inside the block, a shorter run or a run of the other character
# included, is a line of the block, so a fenced example shown inside a longer fence stays code.
#
# A fence also opens inside a container: after block-quote markers, and after a list item's marker on the item's
# first line. The reader removes the containers before it looks for the fence, so a block inside a block quote, or
# on a list item's first line, is code as surely as a block at the margin. Each line of a quoted block loses as many
# block-quote markers as the opening line held, and a line holding fewer ends the block quote and the block inside
# the quote, as CommonMark ends them. A block that a list item holds closes only on the block's own closing fence.
# A closing fence is indented less than four columns past the opening fence, a tab advancing to the next multiple of
# four; a run indented further is a line of the block, as CommonMark reads it whenever the opening fence sits at the
# margin of the fence's container. The reader does not model an indented code block or an HTML block: the lines of
# either read as prose.
read -r -d '' FENCE_AWK <<'AWK' || true
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
# Removes up to n leading spaces from s: the indentation of the fence that opened the block.
function dedent(s, n) { while (n-- > 0 && substr(s, 1, 1) == " ") s = substr(s, 2); return s }
# Returns the leading whitespace of s.
function lead(s) { return match(s, /[^ \t]/) ? substr(s, 1, RSTART - 1) : s }
# Returns the width of s in columns, a tab advancing to the next multiple of four.
function width(s,    w, i) {
    w = 0
    for (i = 1; i <= length(s); i++) w += (substr(s, i, 1) == "\t") ? 4 - w % 4 : 1
    return w
}
# Removes up to limit block-quote markers from the front of s, every marker when limit is negative, and sets
# quote_depth to the number removed. A marker is `>` after any indentation, and one space or tab after the `>` when
# one follows.
function unquote(s, limit) {
    quote_depth = 0
    while ((limit < 0 || quote_depth < limit) && match(s, /^[ \t]*>[ \t]?/)) {
        s = substr(s, RLENGTH + 1)
        quote_depth++
    }
    return s
}
# Returns 1 when t, a line trimmed of its leading and trailing whitespace, opens a fenced block, and records the
# fence's character and length for fence_closes.
function fence_opens(t) {
    if (!match(t, /^(```+|~~~+)/)) return 0
    if (substr(t, 1, 1) == "`" && index(substr(t, RLENGTH + 1), "`") > 0) return 0
    fence_char = substr(t, 1, 1)
    fence_len = RLENGTH
    return 1
}
# Returns 1 when t, a trimmed line, closes the open block: a run of the block's character, at least as long, and
# nothing after the run.
function fence_closes(t) {
    if (fence_char == "`") match(t, /^`+/)
    else match(t, /^~+/)
    return RSTART == 1 && RLENGTH >= fence_len && substr(t, RLENGTH + 1) == ""
}
# Returns 1 when line opens a fenced block after any block-quote markers and any list item marker, and records the
# block's quote depth, the block's indentation, which is the number of characters before the fence once the quote
# markers are removed, and the block's margin, which is the column of the fence.
function code_opens(line,    body, col, mark) {
    body = unquote(line, -1)
    col = 0
    mark = ""
    if (match(body, /^[ \t]*([-*+]|[0-9]+[.)])[ \t]+/)) {
        col = RLENGTH
        mark = substr(body, 1, RLENGTH)
        body = substr(body, RLENGTH + 1)
    }
    if (!fence_opens(trim(body))) return 0
    code_depth = quote_depth
    code_indent = col + match(body, /[^ ]/) - 1
    code_margin = width(mark lead(body))
    return 1
}
# Reads one line of the open block, and returns "line", with code_text set to the line's text inside the block and
# the line's indentation inside the block kept; "close" for the block's closing fence, indented less than four
# columns past the opening fence; or "left" for a line with fewer block-quote markers than the opening line, which
# ends the block quote and the block inside the quote.
function code_line(line,    body) {
    body = unquote(line, code_depth)
    if (quote_depth < code_depth) return "left"
    if (width(lead(body)) < code_margin + 4 && fence_closes(trim(body))) return "close"
    code_text = dedent(body, code_indent)
    return "line"
}
AWK

# ---------------------------------------------------------------------------- the token extractor

# Reads one markdown document on stdin and prints one `class<TAB>token` line per facts-bearing token.
#
# A paragraph is a run of non-blank lines outside a fenced block. Each line loses its block-quote markers, its list
# marker and its leading and trailing whitespace, and the lines of a paragraph are joined with one space before
# extraction, so a code span or a bold span that a line break splits is one token, a rewrap changes no token, and a
# list renumbered or turned into sections moves no `number` token. A heading is a paragraph of its own, and a line
# that holds only block-quote markers is a blank line inside the block quote, which ends a paragraph.
#
# Whitespace is a fact only inside code. A prose token's whitespace runs collapse to one space, as they render. A
# code span keeps its inner whitespace, which renders as written. A fenced line keeps its indentation inside the
# block: the block-quote markers and the indentation of the block's opening fence are removed from each line, as
# CommonMark removes them, so a block moved into or out of a list item or a block quote keeps every token while a
# line re-indented inside the block is reported. A tab inside a code token is written `<TAB>`, which keeps the token
# one field of the tab-separated output.
#
# Within a paragraph the order is load-bearing. The `count` markers are taken and blanked first. The code spans are
# taken next and blanked to spaces of equal width in a second copy, so every later position still lines up; the
# `req` and `issue` tokens are read from the copy that keeps the code spans, because an identifier in backticks is
# still an identifier; the link targets, the bold spans, the numbers and the modal words are read from the blanked
# copy, because a link or a bold span inside a code span is literal text. A link target is the same token in each of
# its forms, so a rewrite that turns an inline link into an autolink or a bare URL keeps the target.
read -r -d '' TOKENS_AWK <<'AWK' || true
function squeeze(s) { gsub(/[ \t]+/, " ", s); return trim(s) }
function emit(cls, tok) {
    if (cls == "fence") sub(/[ \t]+$/, "", tok)
    else if (cls == "code") tok = trim(tok)
    else tok = squeeze(tok)
    gsub(/\t/, "<TAB>", tok)
    if (tok != "") printf "%s\t%s\n", cls, tok
}
function spaces(n,    s) { s = ""; while (n-- > 0) s = s " "; return s }
function blank(s, from, len) { return substr(s, 1, from - 1) spaces(len) substr(s, from + len) }
function isword(c) { return c ~ /[A-Za-z0-9_]/ }

# Blanks every code span of s to spaces of equal width, emitting each span's content as a `code` token. A run of
# N backticks opens a span that closes at the next run of exactly N backticks (CommonMark); an unclosed run is a
# stray backtick and stays.
function codespans(s,    n, i, open, w, j, k, shut) {
    n = length(s); i = 1
    while (i <= n) {
        if (substr(s, i, 1) != "`") { i++; continue }
        open = i
        while (i <= n && substr(s, i, 1) == "`") i++
        w = i - open
        shut = 0; j = i
        while (j <= n) {
            if (substr(s, j, 1) != "`") { j++; continue }
            k = j
            while (k <= n && substr(s, k, 1) == "`") k++
            if (k - j == w) { shut = j; break }
            j = k
        }
        if (!shut) continue
        emit("code", substr(s, i, shut - i))
        s = blank(s, open, shut + w - open)
        i = shut + w
    }
    return s
}

# Takes the link target at [start, start + len) of the paragraph being read: emits the target, and blanks the target
# in both of the paragraph's copies, `keep` and `flat`, except that an issue or pull URL stays in `keep`, so that the
# issue scan counts the URL as the gates do.
function take_link(start, len,    target) {
    target = substr(flat, start, len)
    emit("link", target)
    flat = blank(flat, start, len)
    if (target !~ /github\.com\/[^\/]+\/[^\/]+\/(issues|pull)\/[0-9]/) keep = blank(keep, start, len)
}

# Returns the bare URL u less what GitHub leaves out of the link: trailing ? ! . , : * _ ~ characters, and a trailing
# closing parenthesis that the URL does not open.
function trim_url(u) {
    while (u != "") {
        if (u ~ /[?!.,:*_~]$/) { u = substr(u, 1, length(u) - 1); continue }
        if (u ~ /\)$/ && gsub(/\)/, ")", u) > gsub(/\(/, "(", u)) { u = substr(u, 1, length(u) - 1); continue }
        break
    }
    return u
}

# Reads one paragraph. `keep` and `flat`, the paragraph's two copies, are global so that take_link can blank them.
function paragraph(raw,    rest, at, tok, start, len, c, prev, lower, word, ms, ml, url) {
    # count markers, first: an HTML comment is no other token.
    rest = raw; keep = raw; at = 0
    while (match(rest, /<!--[ \t]*count:[^>]*-->/)) {
        emit("count", substr(rest, RSTART, RLENGTH))
        keep = blank(keep, at + RSTART, RLENGTH)
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }
    flat = codespans(keep)

    # link targets, read from the blanked copy in three forms, each form's targets blanked before the next form is
    # read. An inline link: `](`, a destination, an optional title, and `)`, as INLINE_LINK spells them.
    rest = flat; at = 0
    while (match(rest, INLINE_LINK)) {
        ms = RSTART; ml = RLENGTH
        start = at + ms + 2
        while (substr(flat, start, 1) == " " || substr(flat, start, 1) == "\t") start++
        if (substr(flat, start, 1) == "<") { start++; len = index(substr(flat, start), ">") - 1 }
        else { match(substr(flat, start), "^" BARE_DEST); len = RLENGTH }
        if (len > 0) take_link(start, len)
        at += ms + ml - 1
        rest = substr(rest, ms + ml)
    }
    # An autolink: `<`, a scheme, `:`, a run with no whitespace and no angle bracket, and `>`.
    rest = flat; at = 0
    while (match(rest, /<[A-Za-z][A-Za-z0-9.+-]+:[^ \t<>]*>/)) {
        take_link(at + RSTART + 1, RLENGTH - 2)
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }
    # A bare URL, which GitHub links: `http://`, `https://` or `www.` at the start or after whitespace, `*`, `_`, `~`
    # or `(`, running to whitespace or `<`, less what trim_url removes.
    rest = flat; at = 0
    while (match(rest, /(https?:\/\/|www\.)[^ \t<]+/)) {
        ms = RSTART; ml = RLENGTH
        prev = (at + ms > 1) ? substr(flat, at + ms - 1, 1) : ""
        url = trim_url(substr(rest, ms, ml))
        if ((prev == "" || prev ~ /[ \t*_~(]/) && url ~ /^(https?:\/\/|www\.)[^ \t<]/) take_link(at + ms, length(url))
        at += ms + ml - 1
        rest = substr(rest, ms + ml)
    }

    # requirement identifiers, from the copy that keeps the code spans; blanked in the flat copy so that the
    # number scan does not count an identifier's digits twice.
    rest = keep; at = 0
    while (match(rest, /REQ-[A-Z]+-[0-9]+(\.[0-9]+)?/)) {
        emit("req", substr(rest, RSTART, RLENGTH))
        flat = blank(flat, at + RSTART, RLENGTH)
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }

    # issue references: `#<n>` not after a word character, `&` or `/`, and GitHub issue or pull URLs.
    rest = keep; at = 0
    while (match(rest, /#[0-9]+[a-z]*/)) {
        prev = (at + RSTART > 1) ? substr(keep, at + RSTART - 1, 1) : ""
        c = substr(keep, at + RSTART + RLENGTH, 1)
        if (!(prev != "" && (isword(prev) || prev == "&" || prev == "/")) && !isword(c)) {
            emit("issue", substr(rest, RSTART, RLENGTH))
            flat = blank(flat, at + RSTART, RLENGTH)
        }
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }
    rest = keep; at = 0
    while (match(rest, /github\.com\/[^\/ \t)]+\/[^\/ \t)]+\/(issues|pull)\/[0-9]+/)) {
        emit("issue", substr(rest, RSTART, RLENGTH))
        flat = blank(flat, at + RSTART, RLENGTH)
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }

    # bold spans, from the flat copy.
    rest = flat
    while ((start = index(rest, "**")) > 0) {
        rest = substr(rest, start + 2)
        len = index(rest, "**")
        if (len == 0) break
        emit("bold", substr(rest, 1, len - 1))
        rest = substr(rest, len + 2)
    }
    # the underscore form of a bold span. An opening `__` that continues a word, as in `snake__case`, opens nothing.
    rest = flat
    while ((start = index(rest, "__")) > 0) {
        before = (start > 1) ? substr(rest, start - 1, 1) : " "
        rest = substr(rest, start + 2)
        if (before ~ /[A-Za-z0-9_]/) continue
        len = index(rest, "__")
        if (len == 0) break
        if (len == 1 || substr(rest, 1, 1) ~ /[ \t_]/) continue
        emit("bold", substr(rest, 1, len - 1))
        rest = substr(rest, len + 2)
    }
    gsub(/\*\*/, "  ", flat)

    # numbers: digits, with any `.` or `,` groups, not continuing a word.
    rest = flat; at = 0
    while (match(rest, /[0-9]+([.,][0-9]+)*/)) {
        prev = (at + RSTART > 1) ? substr(flat, at + RSTART - 1, 1) : ""
        if (prev == "" || !isword(prev)) emit("number", substr(rest, RSTART, RLENGTH))
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }

    # modal words, case-folded, as whole words.
    lower = tolower(flat)
    rest = lower; at = 0
    while (match(rest, /[a-z]+/)) {
        word = substr(rest, RSTART, RLENGTH)
        if (word == "must" || word == "never" || word == "only" || word == "every" || word == "always") {
            prev = (at + RSTART > 1) ? substr(lower, at + RSTART - 1, 1) : ""
            c = substr(lower, at + RSTART + RLENGTH, 1)
            if (!(prev != "" && isword(prev)) && !isword(c)) emit("modal", word)
        }
        at += RSTART + RLENGTH - 1
        rest = substr(rest, RSTART + RLENGTH)
    }
}

function flush() { if (para != "") paragraph(para); para = "" }

BEGIN {
    fenced = 0; para = ""
    # A link destination is a run in angle brackets with no angle bracket inside, or a run with no whitespace in which
    # each parenthesis belongs to a balanced pair, one pair deep. A link title sits in double quotes, single quotes or
    # parentheses.
    BARE_DEST = "([^() \t<]|\\([^() \t]*\\))([^() \t]|\\([^() \t]*\\))*"
    TITLE = "(\"[^\"]*\"|'[^']*'|\\([^()]*\\))"
    INLINE_LINK = "\\]\\([ \t]*(<[^<>]*>|" BARE_DEST ")([ \t]+" TITLE ")?[ \t]*\\)"
    DEFINITION = "^\\[[^]^][^]]*\\]:[ \t]*(<[^<>]*>|" BARE_DEST ")([ \t]+" TITLE ")?$"
}
{
    line = $0
    sub(/\r$/, "", line)
    # A line that leaves the block quote holding the open block ends the block, and is read below as any line is.
    if (fenced) {
        state = code_line(line)
        if (state == "line") { if (trim(code_text) != "") emit("fence", code_text); next }
        fenced = 0
        if (state == "close") next
    }
    if (code_opens(line)) { flush(); fenced = 1; next }
    line = unquote(line, -1)
    t = trim(line)
    if (t == "") { flush(); next }
    sub(/^[ \t]*([-*+]|[0-9]+[.)])[ \t]+/, "", line)
    line = trim(line)
    # A reference definition, `[label]: destination "title"` on a line of its own, is read as the inline link
    # `[label](destination "title")` and opens no paragraph. A definition cannot interrupt a paragraph, so a line of
    # that shape inside one is prose, and so is a footnote's definition, `[^label]:`.
    if (para == "" && line ~ DEFINITION) {
        match(line, /\]:[ \t]*/)
        paragraph(substr(line, 1, RSTART - 1) "](" substr(line, RSTART + RLENGTH) ")")
        next
    }
    if (t ~ /^#+[ \t]/) { flush(); sub(/^#+[ \t]+/, "", line); paragraph(line); next }
    para = (para == "") ? line : para " " line
}
END { flush() }
AWK

# Prints `count<TAB>class<TAB>token` for every token in the given sources, aggregated and sorted.
count_tokens() {
    local src
    for src in "$@"; do
        read_source "$src" | LC_ALL=C awk "$FENCE_AWK"$'\n'"$TOKENS_AWK"
    done | LC_ALL=C awk -F'\t' '{ n[$1 "\t" $2]++ } END { for (k in n) printf "%d\t%s\n", n[k], k }' \
        | LC_ALL=C sort -t "$(printf '\t')" -k2,2 -k3,3
}

# Prints one source's text: a working-tree file, or `<rev>:<path>` through git.
read_source() {
    local src=$1
    if [[ -f "$src" ]]; then
        cat -- "$src"
    elif [[ "$src" == *:* ]]; then
        git -C "$REPO_ROOT" show "$src" 2>/dev/null || die "cannot read $src from git"
    else
        die "no such file: $src"
    fi
}

# ---------------------------------------------------------------------------- compare

# Prints the repository-relative form of a working-tree path, existing or not.
repo_relative() {
    local path=$1 dir
    dir=$(dirname -- "$path")
    if [[ -d "$dir" ]]; then
        dir=$(cd "$dir" && pwd)
        path="$dir/$(basename -- "$path")"
    fi
    case "$path" in
        "$REPO_ROOT"/*) printf '%s\n' "${path#"$REPO_ROOT"/}" ;;
        /*) die "$path is outside the repository" ;;
        *) printf '%s\n' "$path" ;;
    esac
}

# Prints the sources of one document at a revision: the file itself and every markdown file in its part directory.
sources_at() {
    local rev=$1 rel=$2 part
    if git -C "$REPO_ROOT" cat-file -e "$rev:$rel" 2>/dev/null; then
        printf '%s:%s\n' "$rev" "$rel"
    fi
    part=${rel%.md}
    if [[ "$part" != "$rel" ]]; then
        git -C "$REPO_ROOT" ls-tree -r --name-only "$rev" -- "$part/" 2>/dev/null \
            | LC_ALL=C sort | while IFS= read -r file; do
                case "$file" in *.md) printf '%s:%s\n' "$rev" "$file" ;; esac
            done
    fi
}

# Prints the sources of one document in the working tree, its part directory included.
sources_now() {
    local rel=$1 part
    [[ -f "$REPO_ROOT/$rel" ]] && printf '%s\n' "$REPO_ROOT/$rel"
    part=${rel%.md}
    if [[ "$part" != "$rel" && -d "$REPO_ROOT/$part" ]]; then
        find "$REPO_ROOT/$part" -type f -name '*.md' | LC_ALL=C sort
    fi
    return 0
}

compare() {
    local base="" all=0 mode=paths
    local -a paths=() before=() after=()
    while (($#)); do
        case "$1" in
            --base) [[ $# -ge 2 ]] || die "--base needs a revision"; base=$2; shift 2 ;;
            --all) all=1; shift ;;
            --before) mode=before; shift ;;
            --after) mode=after; shift ;;
            -*) die "unknown option $1" ;;
            *)
                case "$mode" in
                    paths) paths+=("$1") ;;
                    before) before+=("$1") ;;
                    after) after+=("$1") ;;
                esac
                shift
                ;;
        esac
    done
    if ((${#paths[@]})); then
        ((${#before[@]} + ${#after[@]} == 0)) || die "name paths, or --before and --after sources, not both"
        if [[ -z "$base" ]]; then
            base=$(git -C "$REPO_ROOT" merge-base HEAD origin/main 2>/dev/null \
                || git -C "$REPO_ROOT" merge-base HEAD main 2>/dev/null) \
                || die "no merge base with origin/main or main; name one with --base"
        fi
        git -C "$REPO_ROOT" rev-parse -q --verify "$base^{commit}" >/dev/null || die "no such revision: $base"
        local path rel
        for path in "${paths[@]}"; do
            rel=$(repo_relative "$path")
            while IFS= read -r src; do before+=("$src"); done < <(sources_at "$base" "$rel")
            while IFS= read -r src; do after+=("$src"); done < <(sources_now "$rel")
        done
    else
        [[ -z "$base" ]] || die "--base applies to paths, not to --before and --after sources"
    fi
    ((${#before[@]})) || die "nothing to compare: no source on the before side"
    ((${#after[@]})) || die "nothing to compare: no source on the after side"

    WORK=$(mktemp -d "${TMPDIR:-/tmp}/doc-tokens.XXXXXX")
    trap 'rm -rf "$WORK"' EXIT
    count_tokens "${before[@]}" >"$WORK/before"
    count_tokens "${after[@]}" >"$WORK/after"

    echo "doc-tokens: before: ${#before[@]} source(s); after: ${#after[@]} source(s)"
    local src
    for src in "${before[@]}"; do echo "  before  ${src#"$REPO_ROOT"/}"; done
    for src in "${after[@]}"; do echo "  after   ${src#"$REPO_ROOT"/}"; done

    local fell
    fell=$(LC_ALL=C awk -F'\t' -v all="$all" '
        # The first file is the before side; FILENAME rather than FNR == NR, which an empty first file would turn
        # into every after line read as a before line.
        FILENAME == ARGV[1] { before[$2 "\t" $3] = $1; next }
        { after[$2 "\t" $3] = $1 }
        END {
            for (k in before) {
                a = (k in after) ? after[k] : 0
                if (a < before[k]) { split(k, p, "\t"); printf "fell\t%s\t%d\t%d\t%s\n", p[1], before[k], a, p[2] }
            }
            if (all) for (k in after) {
                b = (k in before) ? before[k] : 0
                if (after[k] > b) { split(k, p, "\t"); printf "rose\t%s\t%d\t%d\t%s\n", p[1], b, after[k], p[2] }
            }
        }' "$WORK/before" "$WORK/after" | LC_ALL=C sort -t "$(printf '\t')" -k1,1 -k2,2 -k5,5)

    local falls
    falls=$(grep -c '^fell' <<<"$fell" || true)
    if [[ -n "$fell" ]]; then
        printf '%s\n' "$fell" | LC_ALL=C awk -F'\t' '
            BEGIN { printf "%-5s  %-6s  %6s  %6s  %s\n", "", "class", "before", "after", "token" }
            { printf "%-5s  %-6s  %6d  %6d  %s\n", $1, $2, $3, $4, $5 }'
    fi
    if [[ "$falls" -eq 0 ]]; then
        echo "doc-tokens: no token fell"
        return 0
    fi
    echo "doc-tokens: $falls token(s) fell; restore each one, or justify it in the pull request"
    return 1
}

# ---------------------------------------------------------------------------- advise

# Reads the five thresholds from a `key=value` file into THRESHOLD_<key> variables, refusing a missing key or a
# value that is not a positive whole number, so that a broken file stops the check rather than silently moving a
# threshold to zero.
load_thresholds() {
    local file=$1 key value line
    [[ -f "$file" ]] || die "no thresholds file at $file"
    for key in $THRESHOLD_KEYS; do
        line=$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$file" | tail -n 1 || true)
        [[ -n "$line" ]] || die "$file sets no $key"
        value=${line#*=}
        value=${value//[[:space:]]/}
        [[ "$value" =~ ^[1-9][0-9]*$ ]] || die "$file sets $key to '$value', not a positive whole number"
        printf -v "THRESHOLD_$key" '%s' "$value"
    done
}

# Reads one markdown document on stdin and prints `<line>: <kind>: <message>` for every candidate violation.
read -r -d '' ADVISE_AWK <<'AWK' || true
function chars(s) { gsub(/[\200-\277]/, "", s); return length(s) }
function words(s,    n, a) { n = split(s, a, /[ \t]+/); if (n > 0 && a[1] == "") n--; if (n > 0 && a[n] == "") n--; return n }
function longest_run(s,    n, a, i, m, l) { n = split(s, a, /[ \t]+/); m = 0; for (i = 1; i <= n; i++) { l = chars(a[i]); if (l > m) m = l }; return m }
function excerpt(s) { s = trim(s); gsub(/[ \t]+/, " ", s); return (chars(s) > 70) ? substr(s, 1, 70) "..." : s }

# Replaces each code span with the byte \037, so the pronoun scan can tell that a name was written.
function names(s,    n, i, open, w, j, k, shut, out) {
    out = ""; n = length(s); i = 1
    while (i <= n) {
        if (substr(s, i, 1) != "`") { out = out substr(s, i, 1); i++; continue }
        open = i
        while (i <= n && substr(s, i, 1) == "`") i++
        w = i - open
        shut = 0; j = i
        while (j <= n) {
            if (substr(s, j, 1) != "`") { j++; continue }
            k = j
            while (k <= n && substr(s, k, 1) == "`") k++
            if (k - j == w) { shut = j; break }
            j = k
        }
        if (!shut) { out = out substr(s, open, w); continue }
        out = out "\037"
        i = shut + w
    }
    return out
}

function pronouns(text, line,    s, n, sent, i, a, m, j, w, next_w, named, lw) {
    s = names(text)
    gsub(/[.!?][")]*[ \t]+/, "&\036", s)
    n = split(s, sent, "\036")
    for (i = 1; i <= n; i++) {
        m = split(sent[i], a, /[ \t]+/)
        named = 0
        for (j = 1; j <= m; j++) {
            w = a[j]
            if (index(w, "\037")) { named = 1; continue }
            gsub(/^[(*_"]+/, "", w)
            next_w = (j < m) ? a[j + 1] : ""
            lw = tolower(w)
            sub(/[,.;:!?)*_"]+$/, "", lw)
            if (j == 1 || (j == 2 && a[1] == "")) {
                if (w ~ /^(It|Its|They|Their|Them)[,.;:]?$/) { report(line, "pronoun", "'" w "' opens: " excerpt(sent[i])); continue }
                if (w ~ /^(This|That|These|Those)$/ && (next_w ~ /^(is|was|are|were|has|have|had|does|did|can|could|will|would|should|must|may|might|means|makes|keeps|reads|runs|holds|says|lets|gives|leaves|needs|covers|changes|matters)[,.;:]?$/)) {
                    report(line, "pronoun", "'" w " " next_w "' opens: " excerpt(sent[i])); continue
                }
                if (w ~ /^(This|That|These|Those)[,.;:]$/) { report(line, "pronoun", "'" w "' opens: " excerpt(sent[i])); continue }
            }
            if (!named && (lw == "it" || lw == "its") && w !~ /^[A-Z]/) {
                report(line, "pronoun", "'" lw "' before any name in: " excerpt(sent[i])); continue
            }
            if (!named && (lw == "function" || lw == "class" || lw == "variable" || lw == "method") && j > 1 && tolower(a[j - 1]) == "the") {
                report(line, "pronoun", "'the " lw "' with no name in: " excerpt(sent[i]))
            }
        }
    }
}

function report(line, kind, message) { printf "%d: %s: %s\n", line, kind, message }

function close_block(    t, end) {
    if (block == "") return
    if (words(block) > paragraph_words) report(block_line, "paragraph", block_kind " of " words(block) " words exceeds paragraph_words=" paragraph_words)
    pronouns(block, block_line)
    t = trim(block)
    end = t
    sub(/[)*_"'`]+$/, "", end)
    if (t !~ /^<!--/ && t !~ /^Decision history through / && t !~ /^-+$/ && end !~ /[.!?:]$/) {
        report(block_line, "fragment", block_kind " does not end a sentence: " excerpt(t))
    }
    block = ""
}

function close_table() {
    if (table_rows == 0) return
    if (table_over > 0) report(table_line, "table", table_over " of " table_rows " rows exceed table_row_chars=" table_row_chars " (longest " table_longest ")")
    table_rows = 0; table_over = 0; table_longest = 0
}

function close_requirement() {
    if (req_id == "") return
    if (req_words > requirement_words) report(req_line, "requirement", req_id " has " req_words " words, over requirement_words=" requirement_words)
    req_id = ""
}

BEGIN { fenced = 0; front = 0; block = ""; table_rows = 0; req_id = ""; prev_blank = 0 }
NR == 1 && $0 ~ /^---[ \t]*$/ { front = 1; next }
front { if ($0 ~ /^---[ \t]*$/) front = 0; next }
{
    line = $0
    sub(/\r$/, "", line)
    t = trim(unquote(line, -1))
    was_blank = prev_blank
    prev_blank = (t == "")
    # A line that leaves the block quote holding the open block ends the block, and is read below as any line is.
    if (fenced) {
        state = code_line(line)
        if (state == "line") { if (req_id != "") req_words += words(code_text); next }
        fenced = 0
        if (state == "close") next
    }

    # requirements: a definition is a bullet whose bold lead-in opens with the identifier, or a heading that opens
    # with it. A requirement runs to the next definition. A bullet definition also ends at any heading, and where its
    # list item ends: at an unindented line after a blank line. A heading definition also ends at the next heading at
    # its own level or above, so a heading below the requirement's own, such as a `#### Scenario:` heading under a
    # level-two requirement, stays inside the requirement and counts toward the requirement's words.
    level = match(t, /^#+[ \t]/) ? RLENGTH - 1 : 0
    if (t ~ /^[-*][ \t]+\*\*REQ-[A-Z]+-[0-9]/ || t ~ /^#+[ \t]+`?REQ-[A-Z]+-[0-9]/) close_requirement()
    else if (level > 0 && (req_kind != "heading" || level <= req_level)) close_requirement()
    else if (req_kind == "bullet" && was_blank && line ~ /^[^ \t]/) close_requirement()
    if (match(t, /^[-*][ \t]+\*\*REQ-[A-Z]+-[0-9]+(\.[0-9]+)?/)) req_kind = "bullet"
    else if (match(t, /^#+[ \t]+`?REQ-[A-Z]+-[0-9]+(\.[0-9]+)?/)) { req_kind = "heading"; req_level = level }
    else RSTART = 0
    if (RSTART) { req_id = substr(t, RSTART, RLENGTH); sub(/^[^R]*/, "", req_id); req_line = NR; req_words = 0 }

    if (code_opens(line)) { close_block(); close_table(); fenced = 1; next }
    if (req_id != "") req_words += words(t)

    if (t == "") { close_block(); close_table(); next }
    if (t ~ /^\|/) {
        close_block()
        if (table_rows == 0) table_line = NR
        table_rows++
        if (chars(t) > table_row_chars) { table_over++; if (chars(t) > table_longest) table_longest = chars(t) }
        next
    }
    close_table()
    if (t ~ /^#+[ \t]/) { close_block(); next }
    if (chars(line) > line_columns && longest_run(line) <= 60) report(NR, "line", chars(line) " columns exceed line_columns=" line_columns)

    if (t ~ /^([-*+]|[0-9]+[.)])[ \t]+/) {
        close_block()
        block_kind = "list item"; block_line = NR
        sub(/^([-*+]|[0-9]+[.)])[ \t]+/, "", t)
        block = t
        next
    }
    if (block == "") { block_kind = "paragraph"; block_line = NR; block = t } else block = block " " t
}
END {
    close_block(); close_table(); close_requirement()
}
AWK

advise() {
    local thresholds=$DEFAULT_THRESHOLDS
    local -a paths=()
    while (($#)); do
        case "$1" in
            --thresholds) [[ $# -ge 2 ]] || die "--thresholds needs a file"; thresholds=$2; shift 2 ;;
            -*) die "unknown option $1" ;;
            *) paths+=("$1"); shift ;;
        esac
    done
    ((${#paths[@]})) || die "advise needs at least one markdown file"
    load_thresholds "$thresholds"

    local path bytes limit total=0 findings
    for path in "${paths[@]}"; do
        [[ -f "$path" ]] || die "no such file: $path"
        bytes=$(wc -c <"$path" | tr -d ' ')
        limit=$((THRESHOLD_file_split_kb * 1000))
        findings=$(LC_ALL=C awk \
            -v table_row_chars="$THRESHOLD_table_row_chars" \
            -v paragraph_words="$THRESHOLD_paragraph_words" \
            -v requirement_words="$THRESHOLD_requirement_words" \
            -v line_columns="$THRESHOLD_line_columns" \
            "$FENCE_AWK"$'\n'"$ADVISE_AWK" "$path")
        if ((bytes > limit)); then
            findings="0: file: $bytes bytes exceed file_split_kb=$THRESHOLD_file_split_kb${findings:+$'\n'$findings}"
        fi
        if [[ -n "$findings" ]]; then
            printf '%s\n' "$findings" | awk -v path="$path" '{ print path ":" $0 }'
            total=$((total + $(grep -c . <<<"$findings")))
        fi
    done
    echo "doc-tokens: $total candidate(s) in ${#paths[@]} file(s), thresholds from ${thresholds#"$REPO_ROOT"/}"
    return 0
}

# ---------------------------------------------------------------------------- dispatch

(($#)) || usage
command=$1
shift
case "$command" in
    compare) compare "$@" ;;
    tokens)
        (($#)) || die "tokens needs at least one source"
        count_tokens "$@"
        ;;
    advise) advise "$@" ;;
    -h | --help | help) usage ;;
    *) die "unknown command '$command' (expected compare, tokens or advise)" ;;
esac
