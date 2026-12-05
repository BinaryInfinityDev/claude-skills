---
name: update-tasks
description:
  Keep a project's task tracker current — a status table per phase (todo, in-progress, blocked, done) with notes that
  carry decision links and what a task is blocked on, and completion mirrored into a human-facing checklist. Use when
  the user says "update the tasks", "mark task X done", "what's blocked", or invokes /update-tasks.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/update-tasks/SKILL.md
---

# Update Tasks

Keep one tracker file that says, for every task, where it stands and why. The tracker is for the people and sessions
doing the work; a second, human-facing checklist (a milestone list, a README section) mirrors only completion.

This skill is **project-agnostic**. It reads `.claude/tasks.yaml` if present.

---

## Configuration

| Key               | Default      | Purpose                                                              |
| ----------------- | ------------ | -------------------------------------------------------------------- |
| `tracker_file`    | `./TASKS.md` | The tracker                                                          |
| `checklist_file`  | `null`       | A human-facing checklist that mirrors completion; skipped when unset |
| `decision_prefix` | `ADR-`       | How decision numbers look, so notes can link them                    |
| `decisions_index` | `null`       | Index file to link decision numbers to; plain text when unset        |

**Config file headers.** A `.claude/tasks.yaml` that cites `~/.claude/skills/...` predates plugin installs: the skill is
`/project-management:update-tasks`, and its source is the `source:` URL in this file's frontmatter.

---

## The tracker

One section per phase, one table per section:

```markdown
## Phase 2 — Export

| #   | Task                       | Status      | Notes                                       |
| --- | -------------------------- | ----------- | ------------------------------------------- |
| 2.1 | Define the export schema   | done        | [ADR-0012](decisions/index.md#adr-0012)     |
| 2.2 | Write the exporter         | in-progress | Branch `feature/exporter`                   |
| 2.3 | Load test with two workers | blocked     | Blocked on: staging quota (requested 01-15) |
| 2.4 | Document the export format | todo        |                                             |
```

### Statuses

Exactly four: `todo`, `in-progress`, `blocked`, `done`. No others — "almost done", "review", and "parked" are a status
plus a note.

### Notes

- **A `blocked` task names what it is blocked on**, as `Blocked on: {thing}`, and when that was requested if it was. A
  blocked task with no named blocker is `todo`.
- **A task that a decision settled links the decision**, by its number.
- A note is one line. History goes in the commit log, not the cell.

## Workflow

1. Read `tracker_file`. Find the task by number or by name; if the name matches several, ask.
2. Apply the change: status, note, or a new task. A new task takes the next number in its phase; numbers are never
   reused.
3. **Mirror completion.** When a task becomes `done` and `checklist_file` is set, check its line in the checklist (the
   line that names the task's number or title). When a task leaves `done`, uncheck it. The checklist mirrors only
   done-ness: it carries no other status.
4. Show the diff of both files.

## Reporting

Asked "what's blocked" or "where are we", answer from the tracker: blocked tasks with their blockers first, then
in-progress, then counts per phase. Quote the tracker's own words; do not infer a status the tracker does not state.

## Trigger phrases

- "update the tasks" / "mark task 2.3 done" / "task 2.2 is blocked on …"
- "what's blocked" / "where are we on phase 2"
- "/update-tasks"
