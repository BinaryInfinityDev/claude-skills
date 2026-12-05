# stacked-prs — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- The gate compares a tree against one candidate, the commit a rebase or merge just replaced. A broader lookup (every
  earlier head of the PR) would also reuse across a run cancelled by a quick second push.
- `merge-stack.sh` polls; a version driven by `pull_request` and `check_run` events would need no waiting process.

## 1.0.0 — 2026-12-05 — [#47](https://github.com/BinaryInfinityDev/claude-skills/issues/47)

- **Added:** `stacked-prs` — plan, test, create, restack, and merge a stack of PRs one at a time with merge commits,
  with `references/merge-stack.sh` to merge up to a PR unattended.
- **Added:** `stacked-ci` — a GitHub Actions workflow whose gate skips a suite only when an identical tree already
  passed it, recorded as `ci-pass/<suite>` commit statuses, with suites placed by stack position.
