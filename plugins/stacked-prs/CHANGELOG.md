# stacked-prs — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- The gate compares a tree against one candidate, the commit a rebase or merge just replaced. A broader lookup (every
  earlier head of the PR) would also reuse across a run cancelled by a quick second push.
- `merge-stack.sh` polls; a version driven by `pull_request` and `check_run` events would need no waiting process.

## 1.3.0 — 2026-12-10 — [#64](https://github.com/BinaryInfinityDev/claude-skills/pull/64)

- **Added:** `stacked-doctor` checks that the `github/gh-stack` CLI extension is installed on the machine it runs on
  (#51). Without it the run reported `PASS` and the first `gh stack` command then failed. A missing extension is a
  `FAIL` that names the install command; `--fix` never installs it. `--api-only` skips the requirement on a machine that
  drives stacks through the Stacks API. No minimum version is required: the line reports the installed one.

## 1.2.2 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.2.1 — 2026-12-10 — [#50](https://github.com/BinaryInfinityDev/claude-skills/pull/50)

- **Fixed:** `merge-stack.sh` re-reads the target every round. When someone else merged or closed the target during a
  wait, the script went on to merge the layers above it; it now stops at the target.

## 1.2.0 — 2026-12-10 — [#50](https://github.com/BinaryInfinityDev/claude-skills/pull/50)

- **Added:** `stacked-ci` documents the plain `if:` position expressions from GitHub's CI guide for jobs that need
  position gating without reuse, and stacks that land on a trunk other than the default branch. The gate reports
  `stack_base`, and the workflow exposes it with `position` and `size` as job outputs.
- **Added:** `stacked-doctor` takes `BASE_BRANCH` to check, and create the ruleset for, another trunk.
- **Changed:** the workflow template uses `actions/checkout@v6`.

## 1.1.0 — 2026-12-10 — [#50](https://github.com/BinaryInfinityDev/claude-skills/pull/50)

- **Added:** `stacked-doctor` — `references/doctor.sh` checks a repository's merge settings, ruleset, stacked-ci files,
  and leftover merged branches, one verdict line per check, and with `--fix` sets the settings and creates the ruleset.
  Its fix mode was tested against a stubbed API only; no session so far had the access to run it on a real repository.

## 1.0.1 — 2026-12-05 — [#50](https://github.com/BinaryInfinityDev/claude-skills/pull/50)

The first release. The pre-commit hook treats every file under the plugin as content, so the review round took a patch
bump and 1.0.0 was consumed on the branch.

- **Added:** `stacked-prs` — plan, test, create, restack, and merge a stack of PRs one at a time with merge commits,
  with `references/merge-stack.sh` to merge up to a PR unattended.
- **Added:** `stacked-ci` — a GitHub Actions workflow whose gate skips a suite only when an identical tree already
  passed it, recorded as `ci-pass/<suite>` commit statuses, with suites placed by stack position (`every`, `edges`) or
  never reused (`always`), and a `merge_group` trigger for merge queues.
