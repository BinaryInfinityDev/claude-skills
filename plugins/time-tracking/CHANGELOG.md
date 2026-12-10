# time-tracking — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- None tracked.

## 1.0.6 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.0.5 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Changed:** both skills note that a `.claude/timelog.yaml` header citing `~/.claude/skills/...` predates plugin
  installs and should point at the skill's `source:` URL (#45).

## 1.0.4 — 2026-12-05 — [#46](https://github.com/BinaryInfinityDev/claude-skills/pull/46)

From the review of #46; 1.0.3 was consumed on the branch and never merged as such.

- **Fixed:** `record_timelog.sh` stops when a step inside its worktree fails. The 1.0.3 push-failure fix wrapped the
  worktree subshell in `( ... ) || flag`, and a subshell on the left of `||` runs with `set -e` ignored, so a failed
  copy or a commit rejected by a hook fell through to the push and to "done". The subshell's status is now collected and
  the worktree is still removed on every path.
- **Fixed:** `build_time_report.py` keeps a zero-length block that never crossed midnight. The 1.0.3 midnight fix
  dropped every zero-length block, so `--lead-active 0` over isolated events left no active days and the report failed
  with a division by zero.

## 1.0.3 — 2026-11-28 — [#46](https://github.com/BinaryInfinityDev/claude-skills/pull/46)

Fixes carried back from a consuming repository's copy of the two scripts
([#45](https://github.com/BinaryInfinityDev/claude-skills/issues/45)).

- **Fixed:** `record_timelog.sh` exits 1 with "timeline NOT recorded" when the push fails after every retry. It
  previously fell through and printed "done", so a timeline that never left the machine was reported as recorded.
- **Fixed:** `record_timelog.sh` no longer aborts under `set -e` when the project directory holds no transcript yet.
- **Fixed:** `build_time_report.py` reads a timestamp with no offset as UTC. `astimezone` on a naive datetime assumes
  the host's zone, so the same input produced different reports on different machines.
- **Fixed:** `build_time_report.py` skips a line whose timestamp does not parse instead of aborting the whole report,
  and opens every input as UTF-8 regardless of the host locale.
- **Fixed:** a block that ends exactly at local midnight is credited wholly to the prior day; it previously left a
  zero-length row on the next one.
- **Fixed:** the report's provenance line names the sources the run actually had. A build without `--prs` or `--issues`
  was described as having used GitHub history it never read, and the caveats now say which of the two is missing.

## 1.0.2 — 2026-09-12 — [#35](https://github.com/BinaryInfinityDev/claude-skills/pull/35)

- **Added:** this version history ([#34](https://github.com/BinaryInfinityDev/claude-skills/issues/34)), and the
  README's plugin table now links it. Nothing else changed: the pre-commit hook treats every file under the plugin as
  content, so adding the file took a patch bump, and the review round that reworded it took another — 1.0.1 was consumed
  on the branch.

## 1.0.0 — 2026-08-23 — [#15](https://github.com/BinaryInfinityDev/claude-skills/pull/15)

- **Added:** the plugin form of `session-timelog` and `time-report`, unchanged in content from the unpackaged skills.

## Before packaging

- 2026-08-22 — [#13](https://github.com/BinaryInfinityDev/claude-skills/pull/13): `session-timelog`'s skill file
  re-wrapped to satisfy the formatter; no content change.
- 2026-07-17 — [#2](https://github.com/BinaryInfinityDev/claude-skills/pull/2): `session-timelog` and `time-report` —
  content-free session timelines on a tracking branch, pooled into a time report and a per-day timesheet.
