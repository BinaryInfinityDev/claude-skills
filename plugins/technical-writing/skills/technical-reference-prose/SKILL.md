---
name: technical-reference-prose
description: >-
  The writing standard for technical reference markdown — three style rules, five structural thresholds and a part-size
  target, the conversions that apply the thresholds, and a lossless method for rewriting existing text. Use when
  writing, rewriting or reviewing a markdown document (a plan, a requirements file, a guide, a README, an AGENTS.md or
  CLAUDE.md, a skill or a rule), and when splitting a long document, turning a wide table into sections or dividing a
  long requirement without losing information.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/technical-writing/skills/technical-reference-prose/SKILL.md
---

# Technical reference prose

The `technical-reference-prose` skill is one standard for technical markdown: three style rules, five structural
thresholds and a part-size target, four conversions that apply the thresholds, and a lossless method for bringing
existing text to the standard. A repository that adopts the skill writes every new markdown document to the standard,
and rewrites an existing document to the standard only by the lossless method.

## Where the standard applies

- **Authored markdown is in scope.** The standard governs every markdown document a writer authors: plans, requirements,
  specifications, guides, decision records, investigations, a `README.md`, an `AGENTS.md` or `CLAUDE.md`, a skill's
  `SKILL.md`, and a rule file.
- **Generated text is out of scope.** A file that a program writes in full is changed by changing the program, never by
  editing the file. In a file that a program updates in part, such as a ledger with an authored preface and a generated
  table, the authored prose is in scope and the generated block is not.
- **Frozen records are out of scope.** A released entry of a release-notes file, a frozen release tree and a record kept
  verbatim by a stated rule keep the words they were frozen with.
- **Source comments are out of scope** until the adopting repository extends the standard to them.

## The style rules

### Rule 1: no ambiguous pronoun

A sentence names a technical entity, such as a file, a class, a method, a variable, a setting, a script or a document
section, by the entity's exact name in backticks. A sentence never refers to a technical entity with "it", "its",
"this", "that", "these", "those", "they", "the function", "the class", "the variable" or a similar stand-in, unless the
exact name was written earlier in the same sentence.

- **The scope is technical entities.** A pronoun whose referent is a person, an idea or an event, rather than a
  technical entity, is unaffected by rule 1.
- **The same sentence is the limit.** A name written in the previous sentence does not license a pronoun in the next
  sentence, because a reader who arrives from a link may start at either sentence.
- **Repetition is the cost, and repetition is accepted.** Rule 1 makes a text longer; a summary file and part files
  absorb the growth.

Before: "It reads the doc tree, so a doc-only change re-runs it."

After: "The `linkCheck` task reads the doc tree, so a doc-only change re-runs the `linkCheck` task."

### Rule 2: every section and step names its subject

A heading, a list item and a numbered step each names the component, file or class that the heading, item or step
concerns. A list item never depends on the item above it for context, and a section never depends on the section above
it: a reader who arrives at any section from a link learns the section's subject from the section itself.

Before: "3. Run it again with the flag."

After: "3. Run `scripts/build.sh` again with the `--clean` flag."

### Rule 3: complete sentences

A writer writes full, structurally complete sentences. A step reads "Update the database connection string in the
`config.json` file", never "Update config". Arrow chains, telegraphic notes and sentence fragments do not replace a
sentence.

- **A heading, a lookup-table cell and a code block are not sentences**, and rule 3 does not apply to them.
- **A bold lead-in is a label or a sentence, and the lead-in's punctuation says which.** A paragraph or a list item may
  open with a bold lead-in. A label, a lead-in with no finite verb, ends with a colon after the closing `**`, and the
  text after the colon starts in lowercase unless a name or a code span starts the text: "**The problem**: the cache is
  rebuilt on every read." A sentence lead-in keeps the sentence's own period inside the bold: "**The cache is rebuilt on
  every read.** The rebuild costs one scan of the table." A label never ends with a period, and the text after either
  lead-in is complete sentences.

## The structural thresholds

The file `references/thresholds.conf` beside this `SKILL.md` is the authority for the six numbers, and the table below
quotes the file. A threshold changes with one edit to [`thresholds.conf`](references/thresholds.conf) and the matching
cell of the table, in the same commit, with the reason for the change in the commit message.

| key                 | value | the text that crosses the threshold                         | the conversion                                                           |
| ------------------- | ----- | ----------------------------------------------------------- | ------------------------------------------------------------------------ |
| `file_split_kb`     | 60    | a markdown file larger than 60 KB (1 KB is 1,000 bytes)     | [split the file](#split-a-file-into-a-summary-and-parts)                 |
| `part_target_kb`    | 30    | a part file larger than 30 KB when a split creates the part | [split the file](#split-a-file-into-a-summary-and-parts) into more parts |
| `table_row_chars`   | 300   | a table whose longest row exceeds about 300 characters      | [turn the table into sections](#turn-a-wide-table-into-sections)         |
| `paragraph_words`   | 150   | a paragraph or a list item longer than about 150 words      | [split the paragraph](#split-a-long-paragraph)                           |
| `requirement_words` | 400   | a requirement longer than 400 words                         | [divide the requirement](#divide-a-long-requirement)                     |
| `line_columns`      | 120   | a prose line longer than 120 columns                        | wrap the line                                                            |

Four exceptions apply to the thresholds.

- **A parsed table stays a table.** A table that a program or a documentation gate parses stays a table whatever the
  length of the table's rows, and a short lookup table stays a table.
- **A searched history document may stay whole.** A history document that readers search by date or by term, such as a
  timeline or a glossary of retired terms, may stay whole above `file_split_kb`, because a split would put the term
  being searched in a part file the reader has to guess.
- **A line that cannot wrap is exempt from `line_columns`.** A table row, a code block line, a heading and a long URL
  keep their length.
- **"About" leaves room for judgement.** The table-row and paragraph thresholds are approximate: a writer converts the
  text that clearly crosses the threshold and may leave a borderline case whose conversion would make the text harder to
  read.

## The conversions

### Split a file into a summary and parts

A file over `file_split_kb` becomes a summary file at the original path plus a directory of part files with the same
base name beside the summary, as `guide.md` beside the directory `guide/`.

- **The summary file keeps the original path,** so every existing link to the file still resolves. The summary holds a
  short summary of the whole document and a table that maps each part file to the sections the part file holds.
- **A part file is a complete document.** A part file opens with a level-one heading that names the part and the
  document the part belongs to, and holds the moved sections verbatim.
- **A part file's name summarizes the part's contents,** never a number or a letter: `configuration-diagnostics.md`, not
  `configuration-2b.md`. The part's level-one heading names the same contents in words, followed by the range of
  identifiers the part holds where the part holds a range, as "Test plan: diagnostics, `REQ-AB-6` to `REQ-AB-7`".
- **A split aims each part at `part_target_kb` or less,** so that a part has room for a style pass, which grows a file
  by 12 to 20 percent, and for a review's additions before the part reaches `file_split_kb`. A split falls at a section
  boundary, so a part may exceed the target where one section alone does.
- **A heading keeps its text when the heading moves,** so an anchor to the heading changes only in the file part of the
  link. The commit that moves a section repoints every link into the section.
- **An index of documents gains one line per part directory,** so a reader of the index can find each part.

### Turn a wide table into sections

A table over `table_row_chars` becomes one heading per row.

- **The heading names the row's subject,** usually the content of the table's first cell.
- **Each remaining cell becomes a paragraph** led by the column's name in bold. The text after the bold label is
  complete sentences under rule 3, so a cell that reads "string" in the row for the field `run` becomes "**Type**: the
  `run` field is a string."
- **A heading never repeats in one document.** Where several rows share a subject, each heading adds the row's claim, as
  "`REQ-AB-3`: retry count visible in the summary", because a repeated heading makes an anchor depend on the heading's
  position.
- **A cell that holds a list keeps the list**, and a cell that holds a placeholder such as "—" states the placeholder's
  meaning in words.

### Split a long paragraph

A paragraph or a list item over `paragraph_words` is split at the paragraph's topic boundaries, so that each new
paragraph holds one claim and the claim's support.

- **Each new paragraph names the paragraph's subject** under rule 2, so a split usually replaces a pronoun with a name.
- **A bold lead-in stays with the first paragraph** of the split.

### Divide a long requirement

A requirement over `requirement_words` is divided at the requirement's obligations. An obligation is one statement that
the system or the system's host either meets or violates.

1. **Inventory the obligations before cutting.** List every normative sentence of the parent requirement, in the
   parent's order, before moving any text.
2. **Give each obligation one sub-requirement.** Each inventoried obligation becomes a sub-requirement whose identifier
   appends `.k` to the parent's identifier in the parent's order, as `REQ-AB-3.1` and `REQ-AB-3.2`. The sentences that
   explain, motivate or exemplify an obligation move under the obligation. A sentence that explains two obligations goes
   under the first obligation, and the second sub-requirement names the first by identifier.
3. **Keep the parent defined.** The parent keeps the parent's identifier and title, keeps the sentences that state the
   parent's subject, and gains one sentence naming the parent's sub-requirements, so every existing reference to the
   parent still lands on a definition. An existing identifier never changes.
4. **Write each requirement as a heading.** A requirement is a heading that carries the requirement's identifier and
   title, and the requirement's obligation is the first paragraph under the heading.
5. **Check the inventory.** A reviewer confirms that every inventoried obligation appears in exactly one sub-requirement
   and that no sub-requirement holds two obligations.

## The lossless method

A rewrite of existing text removes no information. A rewrite is accepted only when all five checks below hold.

1. **A structural commit moves text and changes no wording.** A structural commit splits files, turns tables into
   sections, divides requirements and repoints links. A reviewer confirms by diff that every sentence of the original
   appears in the result.
2. **A style commit rewords one section at a time and moves nothing.** A reviewer reads each original section beside the
   section's rewrite.
3. **A token check reports every facts-bearing token that became rarer.** The token check counts, in the original and in
   the rewrite, every code span, link target, number, requirement identifier, issue reference, count marker, bold span,
   fenced code line and modal word ("must", "never", "only", "every", "always"). The style rules repeat names, so a
   faithful rewrite raises or holds every count; a count that falls means that text was dropped or that a rule was
   weakened. The pull request lists every token that fell as restored or as justified.
4. **An independent reviewer reads every rewritten section.** A second agent, never the writer, compares each rewritten
   section with the original and lists every claim that was dropped, weakened or changed. The writer fixes every finding
   before the pull request opens, and the pull request records the review.
5. **The documentation gates pass** on every commit.

Three rules keep the meaning of a rewritten sentence.

- **A rewrite keeps the force of every rule**: "must" stays "must", "never" stays "never" and "only" stays "only".
- **A rewrite never summarizes.** A rewrite may repeat a name, split a sentence or reorder clauses; a rewrite never
  drops a qualifier, a number, a condition, an exception or an example.
- **A rewrite adds no fact.** A clarification that adds a claim the original did not make is a change of content, and a
  change of content belongs in a separate commit that says so.

## Reviewing a rewrite

The independent reviewer receives the original text and the rewrite of each section and answers five questions for each
section.

1. Does the rewrite keep every claim, number, identifier, condition, exception and example of the original?
2. Does every rule keep the rule's force, with each "must", "never", "only", "every" and "always" in place?
3. Does the rewrite add any claim that the original did not make?
4. Does every sentence follow the three style rules?
5. Does the section stay within the five thresholds, or carry a stated exception?

The reviewer lists each finding with the original sentence, the rewritten sentence and the question the finding answers,
and the writer fixes every finding or records why the finding is not a defect.

## The tooling

The token check and the advisory check ship beside this `SKILL.md`, in `references/`. Both are bash and POSIX awk, need
no network, and read the repository that holds the current directory, so run each command from inside the repository
whose documents are being checked. `$SKILL_DIR` below is the directory that holds this `SKILL.md`.

- **The token check** is [`doc-tokens.sh`](references/doc-tokens.sh). The command
  `"$SKILL_DIR"/references/doc-tokens.sh compare --base <rev> <path>...` compares each document at the base revision
  with the document in the working tree, the document's part directory included, and the command
  `"$SKILL_DIR"/references/doc-tokens.sh compare --before <rev>:<path>... --after <path>...` compares any two sets of
  files. Both `compare` forms exit 1 when a token fell. The base revision defaults to the merge base of `HEAD` and
  `origin/main`.
- **The advisory check** is `"$SKILL_DIR"/references/doc-tokens.sh advise <path>...`. The advisory check reads
  `references/thresholds.conf` and lists candidate violations for a reviewer: files, table rows, paragraphs,
  requirements and lines over the thresholds, pronouns that may be ambiguous, and list items or paragraphs that may be
  fragments. The advisory check always exits 0, because the advisory check cannot tell a pronoun that names a technical
  entity from a pronoun that names anything else.
- **A repository's own thresholds** replace the shipped ones when the `advise` command is given `--thresholds <file>`,
  or when the environment variable `DOC_TOKENS_THRESHOLDS` names the file. A repository that changes a threshold keeps a
  copy of `thresholds.conf` under the repository's own `.claude/` directory, because an installed plugin's files are
  replaced on update.
- **The selftest** is [`doc-tokens-selftest.sh`](references/doc-tokens-selftest.sh), which runs `doc-tokens.sh` against
  fixtures in a throwaway sandbox. Run the selftest after any change to `doc-tokens.sh` or to `thresholds.conf`.
- **The requirement identifier and count-marker token classes** match the forms `REQ-<AREA>-<n>` and
  `<!-- count:... -->`. A repository that uses neither form loses nothing: the two classes count zero tokens on both
  sides of every comparison.
- **The documentation gates** of check 5 are the adopting repository's own: a link checker, an anchor checker, or
  whatever the repository runs over its documents. The skill ships none.

## Trigger phrases

Invoke the `technical-reference-prose` skill when:

- the user asks to write, rewrite or review a markdown document "to the prose standard" or "as technical reference";
- the user asks to split a long document, turn a wide table into sections, or divide a long requirement;
- the user asks whether a rewrite of a document lost anything;
- the user says "/technical-reference-prose".

Do not invoke the skill for generated files, frozen records or source comments, which the standard leaves out of scope.
