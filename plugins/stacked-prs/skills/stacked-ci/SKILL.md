---
name: stacked-ci
description:
  Configure GitHub Actions for stacked pull requests on semi-linear history so a suite never runs twice on the same tree
  — a gate reuses an identical tree's green result after a rebase or merge, and uses the stack position to decide where
  expensive suites run. Use when the user says "set up CI for stacked PRs", "stop duplicate CI runs", "dedupe checks
  after rebase", or invokes /stacked-ci.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/stacked-prs/skills/stacked-ci/SKILL.md
---

# Stacked CI without duplicate runs

On semi-linear history every PR is up to date with its base when it merges, so the merge commit has the **same tree** as
the PR head. In a stack, GitHub's cascading rebase after a lower merge moves each remaining branch onto that merge
commit — new commit SHAs, same tree, unless the base gained something else. A test result depends on the tree, not on
the SHA. This skill installs a workflow that runs a suite only when no identical tree has already passed it.

It does **not** report success for tests it did not run. A suite job either runs, or is skipped by the gate because a
named earlier commit with the identical tree passed that suite — and the verdict job says which. The skip is a decision
about whether the test runs, made before it runs.

Pair with the `stacked-prs` skill, which covers building, rebasing, and merging the stack.

---

## Files

Copy from this skill's `references/` into the target repo:

| From                    | To                                      | Role                                                     |
| ----------------------- | --------------------------------------- | -------------------------------------------------------- |
| `ci.yml`                | `.github/workflows/ci.yml`              | Workflow: `gate` → suite jobs → `verdict`                |
| `stacked-ci-gate.sh`    | `.github/scripts/stacked-ci-gate.sh`    | Decides, per suite, run or reuse — and why               |
| `stacked-ci-verdict.sh` | `.github/scripts/stacked-ci-verdict.sh` | The required check; records each pass as a commit status |

Merge an existing workflow into `ci.yml` rather than keeping two: replace the placeholder `run:` lines with the real
suites, and keep each suite's job id equal to its name in `SUITES`.

---

## How the gate decides

### The evidence: a ledger of commit statuses

When a suite passes — by running, or by reuse — the verdict job posts a commit status `ci-pass/<suite>` (state
`success`) on the head commit. The status names the tree, and for a reuse, the commit it was reused from; its link is
the run. A later run on an identical tree reads that status. A chain of reuses always ends at a real green run of the
same tree.

### The candidates

The gate compares the tree under test with **one** earlier commit — the one a rebase or merge just replaced:

| Event                       | Candidate                                                       |
| --------------------------- | --------------------------------------------------------------- |
| `pull_request: synchronize` | `github.event.before` — the PR's previous head                  |
| `push` to `main`            | the merge commit's second parent — the PR head that just merged |
| `opened`, `reopened`        | none: the suite runs                                            |
| `merge_group`               | none: a merge queue's group commit always runs                  |

If the candidate's tree equals the head's tree **and** the candidate carries `ci-pass/<suite>` = `success`, the suite is
skipped and the reuse is recorded. Anything else runs the suite. The trees are read through the API (`git/commits/{sha}`
→ `tree.sha`), so the gate job needs no checkout of the code under test and finishes in seconds.

### The stack position

GitHub adds `github.event.pull_request.stack` to the event when the PR is in a stack: `number`, `size`, `position` (1 =
bottom), and `base.ref` / `base.sha` (the trunk the whole stack lands on). The gate derives a role:

| Role              | Test                                      | Meaning                                 |
| ----------------- | ----------------------------------------- | --------------------------------------- |
| `lowest-unmerged` | `pull_request.base.ref == stack.base.ref` | Merges next; its tree is the next trunk |
| `top`             | `stack.position == stack.size`            | Holds every change in the stack         |
| `middle`          | neither                                   | Covered from below and from above       |
| `unstacked`       | no `stack` object                         | An ordinary PR                          |

Use `base.ref`, not `position == 1`, for "lowest unmerged": merged PRs stay in the stack, so after the bottom PR merges
the next one is still `position 2` — observed in testing — while its base has been retargeted to the trunk.

Each suite carries a policy in `SUITES`:

- `every` — runs (or is reused) at every position. Use for fast suites.
- `edges` — runs only for `lowest-unmerged`, `top`, and `unstacked`. Use for slow suites. A middle PR's tree is a prefix
  of the top's, and the suite runs on it anyway when it becomes the lowest unmerged PR, before it can merge.
- `always` — runs at every position and is never reused. Use for suites that read inputs outside the tree.

A middle PR that becomes the lowest unmerged has no `edges` ledger entry for its tree, so that suite runs then — once —
and its `every` suites are reused.

### Position gating in plain workflow expressions

The gate exists because reuse needs a lookup. A job that only needs to know **where** it is in the stack can test the
event directly, with no script — these are the expressions from GitHub's own guide. The `stack` object exists only when
the PR is in a stack, so test for it first.

```yaml
# only in a stack
if: github.event.pull_request.stack != null

# only on the lowest unmerged PR — the one that merges next
if: >-
  github.event.pull_request.stack != null &&
  github.event.pull_request.stack.base.ref == github.event.pull_request.base.ref

# only on the top PR — the one that holds every change
if: >-
  github.event.pull_request.stack != null &&
  github.event.pull_request.stack.position == github.event.pull_request.stack.size

# only for stacks that land on a release branch
if: >-
  github.event.pull_request.stack != null &&
  startsWith(github.event.pull_request.stack.base.ref, 'release/')
```

`stack.position == 1` selects the original bottom PR, and any other number selects that layer — but positions do not
renumber as PRs merge, so use the `base.ref` test for "merges next".

A job gated this way and not listed in `SUITES` is outside the verdict: it is neither reused nor required. That suits an
optional job, such as a preview deploy on the top PR. A suite that must pass before merge belongs in `SUITES` with a
policy instead — do not add a position condition to a suite job, because the verdict fails a wanted suite that did not
run. The gate also exposes `role`, `position`, `size`, and `stack_base` as job outputs for jobs that run after it.

### Stacks on another trunk

A stack can land on any branch, not only the default one. The gate reads the trunk from the event, so it needs no
change; `stack_base` reports it (for an unstacked PR, the PR's base; for a push, the branch). List every trunk under
`on.push.branches` in the workflow so its merge commits are recorded too, and put the required-check ruleset on each
(the `stacked-doctor` skill takes `BASE_BRANCH`).

### Non-linear branches

With `DEFER_NONLINEAR=true` (the default), when the head does not contain its base head or the stack base head, the gate
runs nothing and the verdict fails with "rebase the stack to test it". GitHub will not merge a non-linear stack anyway,
and the rebase changes the tree, so a run now would be thrown away.

---

## The scenarios from the design, as observed

Tested on a four-PR stack (unit = `every`, integration = `edges`), merging with merge commits one PR at a time:

| Scenario                                                    | What ran                                                                                                                                                              |
| ----------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Bottom PR merges; nothing else changed on the trunk         | Push to `main`: nothing (reused). PRs 2–4 rebased onto the merge commit: unit reused everywhere; integration ran once on PR 2, now lowest unmerged; reused on the top |
| Review adds a commit to PR 2; PRs 3–4 rebased onto it       | PR 1: nothing (no event). PRs 2–4: unit ran; integration ran on PR 4 (top), skipped on PR 3 (middle)                                                                  |
| PRs 1 and 2 merged one at a time, trunk otherwise unchanged | After each merge: push to `main` reused; every remaining PR reused unit; the new lowest unmerged ran integration once                                                 |

The last two layers then merged through `merge-stack.sh` (see `stacked-prs`) with zero suite runs: each was waiting on a
reused verdict.

---

## Repository settings

| Setting                                                   | Value                                                                                 |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| Ruleset on the trunk → Require status checks              | `verdict` only                                                                        |
| Ruleset → Require branches to be up to date               | on                                                                                    |
| Do **not** require the suite jobs (`unit`, `integration`) | they are skipped when reused                                                          |
| Workflow permissions                                      | the workflow sets its own: `contents: read`, `pull-requests: read`, `statuses: write` |

The `stacked-doctor` skill checks these settings through the API and can apply them.

Required checks for stacked PRs are evaluated against the stack base, so the one ruleset on the trunk covers every PR in
the stack. The semi-linear merge settings themselves are in the `stacked-prs` skill and the semi-linear-history rule.

---

## What a reuse does not cover

The tree is the whole repository content, workflow files included, so a change to the workflow or a lockfile reruns
everything. It does not cover inputs from outside the tree: runner image updates, secrets, external services, the date.
Give a suite that depends on one of those the policy `always`: it runs at every position and is never reused, and the
verdict still requires it to pass.

Only the immediately replaced commit is a candidate. If two pushes land while a run is in flight, the cancelled run
leaves no ledger entry and the next run tests for real. That costs a run; it never skips one.

The suite jobs check out `needs.gate.outputs.head` — the PR head — not the default `refs/pull/N/merge`. On semi-linear
history the head tree is what merges, and in a stack the merge ref of an upper PR is relative to the branch below.

Stacks are same-repository only, so a stacked PR's token can always write the ledger. An ordinary PR from a fork runs
with a read-only token: its suites run and count, the verdict warns that it could not record them, and nothing from it
is ever reused.

---

## Trigger phrases

- "set up CI for stacked PRs" / "stacked CI"
- "stop duplicate CI runs after rebase"
- "dedupe checks" / "don't rerun tests on the same tree"
- `/stacked-ci`
