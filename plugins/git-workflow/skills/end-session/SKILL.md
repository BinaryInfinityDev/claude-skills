---
name: end-session
description:
  Finalize a git session branch — write a session summary, run project-specific finalization, and either merge to the
  main branch with a structured commit or open a pull request for the owner to merge. Use when the user says "end
  session", "wrap up", "session complete", or invokes /end-session.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/git-workflow/skills/end-session/SKILL.md
---

# End Session

> After a compaction, load this skill again before the next step: the summary keeps the goal, not the procedure.

Finalize the current git session branch by writing a session summary, running optional project-specific finalization,
and landing the branch — a local merge commit, or a pull request that the owner merges.

This skill is **project-agnostic**. Project-specific behavior (where summaries live, what extra files to update) is
supplied by config and a project-scoped follow-up skill.

---

## Configuration

The skill resolves configuration in this order (each layer overrides the previous):

1. **Defaults** — work for any repo
2. **`.claude/session.yaml`** at the repo root — per-project overrides
3. **Skill arguments** at invocation — one-off overrides

### Config keys

| Key                | Default                                                  | Purpose                                                                                    |
| ------------------ | -------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `summary_dir`      | `./sessions/`                                            | Directory where session summary files are written                                          |
| `summary_name`     | `session-{date}-{nn}.md`                                 | Filename pattern; `{date}` = YYYY-MM-DD, `{nn}` = 2-digit session number                   |
| `branch_regex`     | `^session/(\d{4}-\d{2}-\d{2})-(\d{2})$`                  | Current branch must match; capture group 1 = date, group 2 = session number                |
| `main_branch`      | `main`                                                   | Branch to merge into                                                                       |
| `finalize_skill`   | `session-finalize`                                       | Project skill to invoke between summary and merge. Skip silently if not in available list. |
| `co_author`        | `Co-Authored-By: Claude {model} <noreply@anthropic.com>` | Trailer for commits; `{model}` substituted with running-model name (e.g. `Opus 4.7`)       |
| `merge_mode`       | `local`                                                  | `local` merges with `git merge --no-ff`; `pr` pushes the branch and opens a pull request   |
| `summary_template` | _(none — the built-in template)_                         | Repo-relative path to a summary template file; see [Summary template](#summary-template)   |

If `.claude/session.yaml` is missing, run with defaults. If a project's `CLAUDE.md` documents session conventions, honor
those as additional constraints (template format, mandatory sections, etc.).

Choose `merge_mode: pr` when the repository merges through pull requests — branch protection on `main_branch`, a
semi-linear or reviewed history, or an owner who merges. In `pr` mode this skill never merges: it opens the pull request
and stops.

### Where the config header points

A `.claude/session.yaml` written for an earlier, copied install may open with a comment that cites
`~/.claude/skills/end-session/SKILL.md`. With the plugin installed, that path does not exist; the skill is
`/git-workflow:end-session`, and its source is the `source:` URL in this file's frontmatter. Update the comment when you
next edit the file. The keys are unchanged.

```yaml
# Session config for the git-workflow plugin (start-session, end-session).
# Reference: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/git-workflow/skills/end-session/SKILL.md
summary_dir: ./docs/sessions/
merge_mode: pr
summary_template: .claude/session-summary.template.md
```

### Summary template

Without `summary_template`, the skill writes the built-in template shown in step 2. With it, the skill reads that file
and fills these placeholders:

| Placeholder      | Value                                                   |
| ---------------- | ------------------------------------------------------- |
| `{date}`         | Session date, `YYYY-MM-DD`                              |
| `{nn}`           | Two-digit session number                                |
| `{branch}`       | Session branch name                                     |
| `{model}`        | Running model name, as in `co_author`                   |
| `{participants}` | `git config --get user.name`, then `Claude ({model})`   |
| `{tool}`         | Claude Code CLI, desktop app, or other — ask if unclear |
| `{title}`        | A one-line summary of the session, written in step 2    |

Every other part of the template — YAML frontmatter, heading levels, section names, the presence or absence of an H1 —
is reproduced as written, and its sections are filled from the session's commits and diff. A template that opens with a
`---` frontmatter block and has no H1 therefore produces a summary that opens with frontmatter and has no H1, which is
what a static-site generator that takes the title from frontmatter expects:

```markdown
---
title: "Session {nn} — {date}"
date: "{date}"
branch: "{branch}"
participants: "{participants}"
---

## Summary

## Changes

## Follow-ups
```

---

## Pre-flight checks

Run these before any state-changing operation. If any fails, stop and report.

1. **Repo state** — run `git status -sb` and `git log {main_branch}..HEAD --oneline` in parallel. Note any uncommitted
   files for step 4.
2. **Branch** — current branch must match `branch_regex`. Extract `{date}` and `{nn}`. If on `main_branch` or any
   non-matching branch, abort with: _"Not on a session branch matching `{branch_regex}`. Start one with
   `git checkout -b session/YYYY-MM-DD-NN` (or your project's convention)."_
3. **Main is current** — `git fetch --dry-run`. If main is behind origin, ask whether to `git pull --ff-only` before
   merging. Do not pull without asking.
4. **CLAUDE.md scan** — if a `CLAUDE.md` exists, read it for project-specific session conventions (file paths,
   additional artifacts to update, model-name format).

---

## Workflow

### 1. Gather session context

Run in parallel:

- `git log {main_branch}..HEAD --oneline` — commits on this branch
- `git diff {main_branch}...HEAD --stat` — change summary
- `git diff {main_branch}...HEAD --name-only` — file list

Use this material to author the summary in step 2.

### 2. Write or finalize the session summary

Path: `{summary_dir}/{summary_name}` with `{date}` and `{nn}` substituted.

- If the file does not exist, create it.
- If it exists, read it first and edit in place — do not overwrite an existing summary the user has been writing.

With `summary_template` set, fill that file as described under [Summary template](#summary-template). Otherwise use the
default content below (a project's `CLAUDE.md` may specify a stricter template — honor it):

```markdown
# Session {nn} — {date}

**Tool:** {Claude Code CLI | Claude desktop app | other — ask if unclear} **Participants:** {user name from
`git config --get user.name`}, Claude ({model})

## Summary

{One paragraph describing what the session accomplished.}

## Changes

- {Bullets per commit or unit of work, grouped by theme}

## Decisions

{Decisions made and where they're recorded — link to decision files if the project has them. Omit section if none.}

## Follow-ups

{Open items, or "None" if clean.}
```

Show the draft to the user before committing if anything is ambiguous.

### 3. Invoke the project finalize skill

Check the available-skills list (system reminder) for a skill matching `finalize_skill` (default: `session-finalize`).

- **If present:** invoke it via the Skill tool with the four arguments of the contract below.
- **If absent:** continue without comment. Projects without project-specific finalization are valid.

The finalize skill handles things like sidebar entries, index tables, cross-reference files — anything beyond the
session summary itself.

#### The finalize-skill contract

A finalize skill receives exactly these arguments, as `key=value` pairs:

| Argument       | Format                            | Example                                  |
| -------------- | --------------------------------- | ---------------------------------------- |
| `date`         | `YYYY-MM-DD`                      | `2026-01-15`                             |
| `nn`           | Two-digit string                  | `03`                                     |
| `summary_path` | Repo-relative path of the summary | `docs/sessions/session-2026-01-15-03.md` |
| `branch`       | Session branch name               | `session/2026-01-15-03`                  |

A finalize skill must keep these obligations:

- **Idempotent.** A second run for the same `date` and `nn` changes nothing and says so. It detects its own earlier
  entries (by the summary's filename, not by position) and never adds a duplicate.
- **Edits only the working tree.** It does not commit, push, or merge; `end-session` commits its edits with the summary
  in step 4.
- **Shows its diff.** It ends by showing `git diff` of every file it touched.
- **Fails loudly.** When a file it expects is missing or has an unexpected shape, it stops and names the file. It never
  falls back to guessing where an entry goes.
- **Derives its arguments when run directly.** Invoked by hand, it reads `date` and `nn` from the branch name and builds
  `summary_path` from the same config `end-session` uses.

A generic finalize skill ships with this skill as `references/session-finalize.SKILL.md.template`: it prepends an entry
to a navigation array and a row to an index table, both configured. Copy it to
`.claude/skills/session-finalize/SKILL.md` in the project and fill in its configuration block.

### 4. Commit pending changes

If pre-flight found uncommitted changes:

- Show the user the change list.
- Ask: _"Include these in the session before merging? Or stash them?"_
- If including: stage the relevant files by name (never `git add -A`), then commit with a clear imperative-mood
  message + the `co_author` trailer.
- If stashing: `git stash push -m "WIP after session/{date}-{nn}"` so they're recoverable.

The session summary file written in step 2 must be committed before merging.

### 5. Land the branch

Follow the subsection for `merge_mode`.

#### `merge_mode: pr`

1. Rebase onto the current base, so the pull request merges as a semi-linear history without a merge from base:
   `git fetch origin {main_branch}` then `git rebase origin/{main_branch}`. On a conflict, stop and report.
2. Push the branch: `git push -u origin {branch}` (`--force-with-lease` only when the rebase rewrote commits already
   pushed, and only on this session branch).
3. Open a pull request from `{branch}` into `{main_branch}`, ready for review. Title: the one-line summary from step 2.
   Body: the summary's Summary, Changes, and Follow-ups sections, followed by a link to the summary file. Use the
   repository's PR template headings when it has one.
4. Do **not** merge it, enable auto-merge, or approve it. The owner merges. Report the pull request URL in step 6.

#### `merge_mode: local`

State-changing — confirm with the user before executing unless they've pre-authorized in permission settings.

```bash
git checkout {main_branch}
git merge --no-ff session/{date}-{nn} -m "$(cat <<'EOF'
Merge session/{date}-{nn}: {one-line summary from step 2}

{3–6 bullet points summarizing the session, drawn from the summary file.}

{co_author trailer}
EOF
)"
```

If the merge fails (conflict, hook), stop and report; do not auto-resolve.

### 6. Report

Show:

- Session summary file path
- Merge commit SHA (`git rev-parse HEAD`) in `local` mode, or the pull request URL in `pr` mode
- Any follow-ups extracted from the summary
- A note that the session branch can be deleted by the user (do **not** delete automatically — see Failure modes)

---

## Failure modes

- **Merge conflict** — stop, list conflicting files, ask the user how to proceed. Do not auto-resolve.
- **Rebase conflict in `pr` mode** — stop with the rebase in progress, list the conflicting files, and ask. Never
  resolve it by merging the base branch into the session branch.
- **A pull request for the branch already exists** — push to it and report its URL; do not open a second one.
- **Pre-commit hook fails** — fix the underlying issue, re-stage, create a _new_ commit. Never `--amend` to bypass.
- **Detached HEAD** — abort, ask the user to check out a proper session branch first.
- **Branch name doesn't match `branch_regex`** — abort with the expected pattern in the message.
- **Main is behind origin** — ask before pulling. Never pull silently.
- **User asks to delete the session branch** — only after the merge succeeded and was pushed (if applicable). Branch
  deletion is destructive; require explicit confirmation each time, not session-level pre-authorization.

---

## Trigger phrases

Invoke this skill when the user says any of:

- "end session" / "end the session"
- "session complete" / "complete the session"
- "wrap up" / "wrap up the session"
- "/end-session"

Do not invoke for ambiguous phrases like "I'm done for now" — ask first.
