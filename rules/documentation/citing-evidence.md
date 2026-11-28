# Documentation — citing evidence

How committed prose points at code, at other documents, and at history.

## A line number is an address, not an identity

A line number goes stale the moment the source moves, and silently — no check can make one trustworthy. **Line numbers
do not appear in committed prose.** They are fine in throwaway analysis, a chat reply, or a PR comment: read once, never
re-verified.

Three forms replace a line number:

| Reference                    | Form                                                                          | What keeps it true                            |
| ---------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------- |
| A section of a document      | A link to the heading's anchor                                                | The anchor exists among the target's headings |
| A code symbol                | The symbol's qualified name in backticks as the link text, linked to its file | The name appears in that file                 |
| An expression with no symbol | Quote the distinctive snippet — "the `rows.get(0)` fallback"                  | It is re-findable by search                   |

Each form survives the target moving within its file, and each fails loudly — a dead anchor, a missing name — when the
target is removed.

## Headings are anchors

- **No heading repeats within a document.** A repeated heading gets a positional suffix on its anchor (`-1`, `-2`), so
  the link changes meaning when a section is inserted above it. Where two sections share a subject, each heading adds
  what distinguishes it.
- **A heading keeps its text when its section moves**, and the change that moves a section repoints every link into it.

## Reference documents describe the present

A reference document, and a doc comment in source, says what is true now. It names no issue or pull request: a ticket
number is a pointer into history, and a reader of a reference should not need the history to understand the rule. State
the rule a change carries, not the ticket that brought it.

Records of history — changelogs, decision records, plans, reviews, investigations — cite issue and PR numbers freely;
that is what they are for.

## Claims that age

A claim about a tool's behaviour, a hosted service, or anything else outside the repository carries the date it was
observed. Such claims are true as of a version, and an undated one cannot be told from a current one.

## Checking references mechanically

A check that walks the documentation tree skips any directory that holds a `.git` entry. A nested worktree or vendored
clone otherwise contributes a full second copy of every document, and every finding in it is false.
