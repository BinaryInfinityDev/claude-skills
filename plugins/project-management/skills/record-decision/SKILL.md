---
name: record-decision
description:
  Record an architecture/design decision with auto-incrementing numbering, structured sections, and index update; keep a
  register of open decisions and a settled table; write process investigations. Use when the user makes or discusses a
  decision worth recording, raises a question that waits on something, writes up an incident, or invokes
  /record-decision.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/record-decision/SKILL.md
---

# Record Decision

> After a compaction, load this skill again before the next step: the summary keeps the goal, not the procedure.

Record a numbered decision with structured sections, write it to the appropriate location, and update the project's
decision index. This skill handles the mechanics — numbering, file placement, cross-references — so the author focuses
on content.

This skill is **project-agnostic**. It reads `.claude/decisions.yaml` for project-specific conventions (topic
categories, file layout, section format). Without config, it defaults to a simple single-file ADR pattern.

---

## Configuration

Read `.claude/decisions.yaml` at the repo root. If absent, use defaults.

### Config keys

| Key                  | Default                             | Purpose                                                                                         |
| -------------------- | ----------------------------------- | ----------------------------------------------------------------------------------------------- |
| `decisions_dir`      | `./decisions/`                      | Directory containing decision files                                                             |
| `index_file`         | `null` (no index)                   | Path to a summary index file; if set, a one-line entry is added                                 |
| `layout`             | `one-per-file`                      | How decisions are stored: `one-per-file`, `single-file`, or `topic-split`                       |
| `prefix`             | `ADR-`                              | Numbering prefix                                                                                |
| `padding`            | `4`                                 | Zero-padding width (e.g., 4 → `ADR-0001`)                                                       |
| `topics`             | `null`                              | Map of topic name → filename (required when `layout: topic-split`)                              |
| `sections`           | `[Context, Decision, Consequences]` | Ordered list of section headings for each full entry                                            |
| `heading_level`      | `##`                                | Markdown heading level for each decision                                                        |
| `title_style`        | `inline`                            | `inline` (title in heading) or `bold-below` (title as bold line after heading)                  |
| `index_format`       | (see below)                         | Template for the index entry                                                                    |
| `anchor_style`       | `default`                           | `default` (rehype-slug from full heading) or `number-only` (heading contains only the number)   |
| `open_file`          | `{decisions_dir}/open.md`           | The open-decision register and its Settled table; see [Open decisions](#open-decisions)         |
| `open_prefix`        | `Q-`                                | Numbering prefix for open entries — a separate sequence from decisions                          |
| `investigations_dir` | `{decisions_dir}/investigations/`   | Where process investigations are written; see [Process investigations](#process-investigations) |

### Layout modes

- **`one-per-file`** — each decision is its own file: `{decisions_dir}/{prefix}{number}.md`. Default for new projects.
- **`single-file`** — all decisions appended to one file: `{decisions_dir}/decisions.md`.
- **`topic-split`** — decisions grouped by topic, one file per topic. Requires `topics` map.

**Config file headers.** A `.claude/decisions.yaml` written for an earlier, copied install may open with a comment that
cites `~/.claude/skills/...`. With the plugin installed that path does not exist: the skill is
`/project-management:record-decision`, and its source is the `source:` URL in this file's frontmatter. Point the comment
there when you next edit the file; the keys are unchanged.

---

## Workflow

### 1. Determine the next number

Scan all decision files in `decisions_dir` for headings matching `{heading_level} {prefix}NNN`. Find the highest number
and increment by 1.

For `topic-split` layout, scan ALL topic files — decisions share a single global sequence.

### 2. Gather inputs

The skill needs:

| Input     | Source                                                                          |
| --------- | ------------------------------------------------------------------------------- |
| **Title** | From the user's message, or ask                                                 |
| **Topic** | Ask the user to pick from `topics` keys (only for `topic-split` layout)         |
| **Date**  | Today's date (YYYY-MM-DD)                                                       |
| **Body**  | Each configured section — synthesize from conversation context, or ask for each |

If the decision has already been discussed in the conversation (user said "let's decide X because Y"), synthesize the
sections from context rather than asking the user to re-state everything. Show the draft and ask for confirmation.

### 3. Write the full entry

**Location** depends on layout mode:

- `one-per-file`: create `{decisions_dir}/{prefix}{number}.md` with frontmatter + sections
- `single-file`: append to the single decisions file
- `topic-split`: append to `{decisions_dir}/{topics[chosen_topic]}`

**Entry format:**

```markdown
{heading_level} {prefix}{number} ← if anchor_style: number-only, heading is ONLY the number if anchor_style: default,
title goes in the heading

{title as bold line} ← only when title_style: bold-below

**{sections[0]}:** ...

**{sections[1]}:**

- ...

**{sections[2]}:**

- ...
```

Separate the new entry from the previous one with a `---` horizontal rule if the file already has entries.

### 4. Update the index (if configured)

If `index_file` is set, add an entry. The entry format is controlled by `index_format`. Default:

```markdown
{heading_level} {prefix}{number}

**{title}** _({date})_

{one-sentence summary}

→ [Full context]({relative_path_to_entry}#{anchor})
```

A custom `index_format` may use these placeholders:

| Placeholder                | Value                                                                              |
| -------------------------- | ---------------------------------------------------------------------------------- |
| `{prefix}`, `{number}`     | The numbering prefix and the zero-padded number                                    |
| `{title}`, `{date}`        | The decision's title and its date (YYYY-MM-DD)                                     |
| `{summary}`                | A one-sentence summary of the decision, written at record time                     |
| `{topic_file}`             | The filename the entry was written to (`topics[chosen_topic]`; `topic-split` only) |
| `{relative_path_to_entry}` | Path from the index file's directory to the file holding the entry                 |
| `{anchor}`                 | The entry's heading anchor, per `anchor_style`                                     |

**Link base.** Every link in the index is relative to the directory that holds `index_file`, not to the repo root and
not to `decisions_dir`. When the index and the entries live in different directories, compute the path between them; do
not reuse the bare filename.

**Placement:** find the correct section in the index. For `topic-split`, the index is organized by topic with section
headers — insert under the matching topic section. New entries go at the END of their section (chronological within a
topic).

### 5. Mark superseded decisions

If the new decision replaces an earlier one — the user says so, or the draft reverses a recorded decision — record the
relationship in both directions:

- In the new entry, add a line under the heading: `**Supersedes:** {prefix}{old_number}` (list several if needed).
- In the old entry, add a line under its heading: `**Superseded by:** {prefix}{new_number} _({date})_`. This is the one
  edit made to an existing decision. Leave the rest of its text as written — the record of what was decided then is the
  point.
- In the index, append `— superseded by {prefix}{new_number}` to the old entry's title line.

If the draft appears to contradict an earlier decision and the user has not said it supersedes it, ask before writing.

### 6. Report

Show:

- Decision number assigned
- File written (with path)
- Index entry added (if applicable)
- The anchor that other pages can reference: `{index_file}#{anchor}`
- Any decision marked superseded

---

## Open decisions

A question that cannot be decided yet — it waits on a measurement, a person, or another decision — goes in the register
at `open_file`, not in the decision log. A decision record says what was decided; an open entry says what is not, and
what would settle it.

### An open entry

```markdown
## Q-007 — Which queue backs the export job?

**Waits on:** the load test in task 4.2 · **Raised:** 2026-01-15

| Option           | For                       | Against                       |
| ---------------- | ------------------------- | ----------------------------- |
| In-process queue | No new service            | Lost on restart               |
| Managed queue    | Durable; retries built in | A new dependency and its cost |

**Leaning:** managed queue, if the load test shows more than one worker is needed.
```

- Number open entries in their own sequence (`open_prefix`), never reused, and never shared with decisions.
- **Waits on** names one concrete thing. "More discussion" is not a thing; name who or what.
- Keep the options table even when there is a leaning — it is what makes reopening the question unnecessary.

### Settling an entry

When the question is decided:

1. Record the decision with this skill's normal workflow, citing the open entry: `**Settles:** Q-007`.
2. Remove the entry from the open list and add a row to the **Settled** table at the bottom of `open_file`:

   ```markdown
   ## Settled

   | Question | Settled by | Date       | Answer in one line         |
   | -------- | ---------- | ---------- | -------------------------- |
   | Q-007    | ADR-0012   | 2026-02-03 | Managed queue, two workers |
   ```

The Settled table exists so a closed question is not reopened by accident. Before adding a new open entry, search the
Settled table for the same question; if it is there, point to its decision instead of reopening it, unless the user says
the circumstances changed — then the new entry cites the old one.

## Process investigations

An investigation explains an incident or a failure of process: what happened, why, and what changed because of it. It is
a record of history, like a decision, and lives in `investigations_dir`, one file per investigation, named
`{date}-{slug}.md`.

### Where it belongs

Ask: **"Does this document stop being true when the release is cut?"** If yes — it describes a bug in a version, a
workaround until a fix ships — it belongs in the issue tracker or the release notes, not here. If no — it explains why a
rule exists, and stays true as long as the rule does — it is an investigation.

### Shape

```markdown
# 2026-01-15 — Fixture commits landed on a feature branch

**Rule it explains:** hook-hygiene

## What happened

## Why

## Findings

### 1. The hook's environment reached the sandbox

- **Superseded:** the selftest assumed `cd` isolated it from the enclosing repository.
- **Produced:** two fixture commits on the branch being committed, and a fake `user.email` in the shared config.
- **Now:** the hook clears git's exported variables before launching checks; the selftest asserts the clone is
  untouched.
```

Each finding carries the three lines: **Superseded** (the belief or practice the incident disproved), **Produced** (the
concrete damage), and **Now** (what is done instead, and where it is enforced).

### Linking

The rule or document each finding produced links back to the investigation — a "Why this rule exists" line with the
link. The investigation is the evidence; the rule is the instruction. A reader of the rule who doubts it follows the
link.

## Synthesizing from conversation

When the user discusses a decision in conversation ("let's go with X because Y, the alternative was Z"), extract:

- **Title** — short imperative or declarative phrase describing the choice
- **Decision section** — what was decided, stated clearly
- **Rationale/Context section** — why this choice was made (the reasons from conversation)
- **Implications/Consequences section** — what follows from this decision
- **Alternatives section** — what was considered and rejected, with brief reasons

Show the synthesized entry to the user before writing. They may want to adjust wording or add detail.

---

## Edge cases

- **Number gap** — if decisions were deleted or skipped, use the next number after the highest existing, not the gap.
  Never reuse a number.
- **Duplicate detection** — if the exact title + number already exists in the target file, abort and report.
- **Missing topic file** — if `layout: topic-split` and the topic file doesn't exist, create it with appropriate
  frontmatter (read sibling files for format).
- **Index section not found** — if the index file doesn't have a section header matching the topic, report and ask where
  to insert.

---

## Trigger phrases

Invoke this skill when:

- User says "record this decision", "let's document this as a decision", "add this to the decision log"
- User says "/record-decision"
- User says "add this as an open question", "what are we still waiting on", or "this is settled now"
- User says "write up what happened", "record an investigation", or "why does this rule exist" about an incident
- A clear architectural choice has been made in conversation and should be preserved

Do not invoke unprompted — decisions are intentional records, not meeting notes. If you think something should be
recorded, suggest it; don't just write it.
