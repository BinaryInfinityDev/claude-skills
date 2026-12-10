# project-management — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- None tracked.

## 1.3.0 — 2026-12-10 — [#65](https://github.com/BinaryInfinityDev/claude-skills/pull/65)

- **Added:** `groom-issue` — set an issue's type and labels from the repository's own lists, restate it as goal, scope,
  and acceptance criteria, and move its status (#55). The description is rewritten only while the issue has no comments;
  after that the groomed text is a new comment. Grooming never sets a closing status.

## 1.2.1 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.
- **Changed:** `ingest-artifact` step 2 points at Storage modes instead of repeating its criteria (#53).

## 1.2.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

From the #45 sweep of consuming repositories.

- **Added:** `write-proposal` — research that is not yet a decision, under a "proposed, pending review" banner, with an
  "if accepted" section that records the decision and turns validation steps into tasks.
- **Added:** `update-tasks` — a status table per phase with exactly four statuses, notes that carry decision links and
  "Blocked on:", and completion mirrored into a human-facing checklist.
- **Added:** `gather-todos` — open items from each repository's `TODO.md` in one digest, with a registry that reports
  new, gone, and changed repositories. The digest uses plain bullets, never checkboxes: nothing syncs it back to the
  sources, so a tick there would be undone by the next run.
- **Added:** `open-tasks` — a transient queue of things awaited from someone else, deleted entry by entry on arrival.
- **Added:** `record-decision` keeps an open-decision register (numbered entries with an options table and a "Waits on"
  line) and a Settled table, and writes process investigations whose findings carry Superseded / Produced / Now.
- **Changed:** the long-procedure skills open with "after a compaction, load this skill again".
- **Changed:** both earlier skills note that a config header citing `~/.claude/skills/...` predates plugin installs.

## 1.1.0 — 2026-11-28 — [#46](https://github.com/BinaryInfinityDev/claude-skills/pull/46)

From a comparison of both skills against the configs and records of a project that uses them
([#45](https://github.com/BinaryInfinityDev/claude-skills/issues/45)).

- **Fixed:** `ingest-artifact`'s description and examples named details of the project the skill was first written for.
  They are replaced with invented ones.
- **Added:** `ingest-artifact` documents `sidebar_file` and `sidebar_section` in its config table — step 5 already read
  them — and shows the shape of a `subdirectories` entry.
- **Added:** `ingest-artifact` gains `ground_truth` (default `true`): whether an artifact outranks authored prose when
  the two disagree. The fact-check step no longer assumes the artifact is a DNS zone or a service config.
- **Added:** `ingest-artifact` records a generator script's path in the catalog's Source when one produced the export.
- **Added:** `record-decision` documents every `index_format` placeholder, including `{summary}` and `{topic_file}`,
  which configs in use already relied on.
- **Added:** `record-decision` states the link base — index links are relative to the index file's directory.
- **Added:** `record-decision` marks a superseded decision in the new entry, the old entry, and the index.

## 1.0.2 — 2026-09-12 — [#35](https://github.com/BinaryInfinityDev/claude-skills/pull/35)

- **Added:** this version history ([#34](https://github.com/BinaryInfinityDev/claude-skills/issues/34)), and the
  README's plugin table now links it. Nothing else changed: the pre-commit hook treats every file under the plugin as
  content, so adding the file took a patch bump, and the review round that reworded it took another — 1.0.1 was consumed
  on the branch.

## 1.0.0 — 2026-08-23 — [#15](https://github.com/BinaryInfinityDev/claude-skills/pull/15)

- **Added:** the plugin form of `ingest-artifact` and `record-decision`, unchanged in content from the unpackaged
  skills.

## Before packaging

- 2026-05-25 — `ingest-artifact` pinned to Haiku as a procedural skill.
- 2026-05-24 — the initial commit: `ingest-artifact` and `record-decision`.
