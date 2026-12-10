# git-workflow — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- None tracked. `arda-end-session`, the project-specific finalizer that `end-session` generalizes, stays unpackaged
  under the repo's top-level `skills/` as a reference implementation.

## 1.1.2 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.1.1 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Fixed:** `stale-branch-sweep` counts a branch `squash-merged` only when its PR merged into the default branch and
  the PR's merge commit is an ancestor of it. A squash into another base proved nothing about the default branch.
  Codex's review of 1.1.0, which was fetchable on the branch.

## 1.1.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

From the #45 sweep of consuming repositories.

- **Added:** `end-session` takes `merge_mode: local | pr`. In `pr` mode it rebases onto the base, pushes, and opens a
  pull request ready for review — and never merges, because the consumers that merge through pull requests leave that to
  the owner.
- **Added:** `end-session` takes `summary_template`, a repo file filled with `{date}`, `{nn}`, `{branch}`, `{model}`,
  `{participants}`, `{tool}`, and `{title}`. A template that opens with frontmatter and has no H1 produces a summary of
  the same shape.
- **Added:** the finalize-skill contract is stated — four arguments, idempotent, working tree only, shows its diff,
  fails loudly — and a generic `session-finalize` template ships in `end-session/references/`: prepend a navigation
  entry and an index row, calibrate the row from prior rows, show the diff.
- **Added:** `stale-branch-sweep` — classifies remote branches by ancestry on an unshallowed clone, `git cherry` patch
  identity, and merged-PR head SHA; re-derives branch families from the remote each run; deletes only an approved list.
- **Changed:** the long-procedure skills open with "after a compaction, load this skill again".
- **Changed:** both session skills note that a config header citing `~/.claude/skills/...` predates plugin installs.

## 1.0.2 — 2026-09-12 — [#35](https://github.com/BinaryInfinityDev/claude-skills/pull/35)

- **Added:** this version history ([#34](https://github.com/BinaryInfinityDev/claude-skills/issues/34)), and the
  README's plugin table now links it. Nothing else changed: the pre-commit hook treats every file under the plugin as
  content, so adding the file took a patch bump, and the review round that reworded it took another — 1.0.1 was consumed
  on the branch.

## 1.0.0 — 2026-08-23 — [#15](https://github.com/BinaryInfinityDev/claude-skills/pull/15)

- **Added:** the plugin form of `start-session` and `end-session`, unchanged in content from the unpackaged skills.

## Before packaging

- 2026-05-25 — `start-session` pinned to Haiku as a procedural skill.
- 2026-05-24 — the initial commit: `start-session` and `end-session`.
