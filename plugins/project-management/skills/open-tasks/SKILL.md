---
name: open-tasks
description:
  Keep a transient OPEN-TASKS.md queue of things awaited from someone else — what is needed, who produces it, where it
  lands — and delete each entry when it arrives. A queue, not an archive. Use when the user says "we're waiting on X for
  Y", "what are we waiting on", "X arrived", or invokes /open-tasks.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/open-tasks/SKILL.md
---

# Open Tasks

`OPEN-TASKS.md` at the repository root lists what the work is waiting on **from someone else**: a file from a vendor, a
decision from an owner, credentials from an administrator, a measurement from another team. It is a queue. An entry is
deleted the moment its thing arrives, and the file is deleted when the queue is empty.

It is not the task tracker (which holds the project's own work) and not a log (the commit history is the log).

---

## An entry

```markdown
## Staging database credentials

- **Needed:** read-only credentials for the staging database, to run the load test
- **From:** the platform administrator
- **Lands in:** the CI secret `STAGING_DB_URL`
- **Asked:** 2026-01-15, in the infrastructure request queue
- **Unblocks:** task 2.3
```

All five lines, every time. **Lands in** says exactly where the thing will appear, so its arrival can be checked rather
than remembered. **Unblocks** names the task or decision that waits on it.

## Workflow

- **Add** — when the user says the work is waiting on something from someone. Ask for any of the five lines that is
  missing; an entry without **From** or **Lands in** cannot be checked.
- **Check** — on "what are we waiting on", look in each entry's **Lands in** location when it is something the session
  can read (a file, a branch, a secret's presence). Report which have arrived and which are still awaited, with how long
  each has waited.
- **Arrive** — when a thing has arrived, delete its entry, and update what it unblocks (with `update-tasks`, if that is
  where the task lives). When the last entry goes, delete the file.

## Rules

- **Delete on arrival.** Do not mark an entry done, strike it through, or move it to an "arrived" section. The queue
  holds only what is still awaited.
- Only things awaited from someone else. Work the project can do itself belongs in the tracker.
- No checkboxes: an entry is either present (awaited) or gone (arrived).

## Trigger phrases

- "we're waiting on … from …" / "add an open task"
- "what are we waiting on"
- "… arrived" / "we got …"
- "/open-tasks"
