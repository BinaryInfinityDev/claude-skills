---
name: gather-todos
description:
  Collect the open items from the top-level TODO.md of every repository in a configured set into one read-only digest,
  grouped by repository and heading, and report which repositories are new, gone, or changed since the last run. Use
  when the user says "gather my todos", "what's open across my repos", or invokes /gather-todos.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/gather-todos/SKILL.md
---

# Gather TODOs

Read the top-level `TODO.md` of each repository in a set, collect the items still open, and write one digest. The digest
is **read-only**: it is a view of the source files, not a second place to do work.

## No checkboxes in the digest

The digest lists items as **plain bullets, never `- [ ]` checkboxes.** Nothing reads the digest back and syncs a change
to the source `TODO.md`, so a checkbox in it would invite someone to tick an item that stays open where it actually
lives — and the next run would silently undo the tick. An item is closed by editing the repository's own `TODO.md`. Each
bullet links there so that is one click away.

---

## Configuration

`.claude/todos.yaml` in the repository that holds the digest:

| Key                | Default                   | Purpose                                                                                                      |
| ------------------ | ------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `sources`          | _(required)_              | How to find the repositories: a list of `owner/name`, or `owner: <login>` for all of an owner's repositories |
| `todo_path`        | `TODO.md`                 | The file read in each repository, at its default branch                                                      |
| `digest_file`      | `TODOS.md`                | Where the digest is written                                                                                  |
| `registry_file`    | `.claude/todo-repos.json` | The registry of repositories seen on the last run                                                            |
| `include_forks`    | `false`                   | Whether forks are read                                                                                       |
| `include_archived` | `false`                   | Whether archived repositories are read                                                                       |

**Config file headers.** A `.claude/todos.yaml` that cites `~/.claude/skills/...` predates plugin installs: the skill is
`/project-management:gather-todos`, and its source is the `source:` URL in this file's frontmatter.

---

## Workflow

### 1. Resolve the repository set

Expand `sources` into a list of repositories, dropping forks and archived repositories unless configured. For each,
record its default branch and the blob SHA of `todo_path` there (`gh api repos/{owner}/{name}/contents/{todo_path}`), or
"none" when the file does not exist.

### 2. Compare against the registry

Read `registry_file` (absent on the first run: every repository is new). Classify each repository:

| Class       | Meaning                                                                |
| ----------- | ---------------------------------------------------------------------- |
| `new`       | In the set now, not in the registry                                    |
| `gone`      | In the registry, not in the set now — deleted, renamed, or access lost |
| `changed`   | In both, and the `TODO.md` blob SHA differs                            |
| `unchanged` | In both, same blob SHA                                                 |

A `gone` repository is reported, never silently dropped: a lost token and a deleted repository look the same from here,
and only the owner can tell them apart.

### 3. Collect open items

From each repository's `TODO.md`, take every line that is an unchecked task item (`- [ ] …` or `* [ ] …`, at any
indent), and the nearest heading above it. Checked items (`- [x]`) and plain bullets are not collected. Keep nested
items under their parent.

### 4. Write the digest

```markdown
# Open TODOs

Generated {date} from {n} repositories. Read-only — close an item in its repository's TODO.md.

## owner/repo-a

### Release

- Tag the first release ([TODO.md](https://github.com/owner/repo-a/blob/main/TODO.md#release))
- Write the upgrade notes
  - Include the config migration

## owner/repo-b

…

## Repository changes since the last run

- New: owner/repo-c (no TODO.md)
- Gone: owner/repo-d
- Changed: owner/repo-a
```

Plain bullets only, as above. Repositories with no open items are listed once at the end, not given an empty section.

### 5. Update the registry

Write `registry_file` with each repository's name, default branch, and `TODO.md` blob SHA as of this run. Do not drop a
`gone` repository from the registry until the owner confirms it is gone for good; until then it is reported on every
run.

### 6. Report

The counts of open items per repository, and the new, gone, and changed lists.

## Trigger phrases

- "gather my todos" / "what's open across my repos"
- "refresh the todo digest"
- "/gather-todos"
