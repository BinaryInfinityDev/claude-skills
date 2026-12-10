---
name: stacked-prs
description:
  Build, test, rebase, and merge a stack of GitHub pull requests while keeping semi-linear history — one merge commit
  per PR, merged one at a time from the bottom, with GitHub's server-side cascading rebase doing the restacking. Use
  when the user says "stack these changes", "split this into stacked PRs", "rebase the stack", "merge the stack", or
  invokes /stacked-prs.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/stacked-prs/skills/stacked-prs/SKILL.md
---

# Stacked pull requests on semi-linear history

A stack is a chain of PRs in one repository where each PR targets the branch of the PR below it, and the bottom one
targets the trunk (usually `main`). GitHub's stacked PRs know the chain: they evaluate every PR's rules and checks
against the trunk, rebase the rest of the stack server-side when a lower PR merges, and expose each PR's position to
Actions.

Semi-linear history (see the semi-linear-history rule) wants one merge commit per PR, with each PR's own commits beneath
it. GitHub's stack merge works against that in one place: merging **several** PRs of a stack at once with the
merge-commit method lands the whole group under **one** merge commit. So this skill merges one PR at a time, and lets
GitHub's cascading rebase put the next PR on top of each new merge commit.

Pair with the `stacked-ci` skill, which keeps those rebases from re-running tests on unchanged trees. GitHub also ships
its own `gh-stack` agent skill (`gh skill install github/gh-stack`) for the CLI's commands and conflict recovery; this
skill decides **which** of those operations to use under semi-linear history.

---

## Repository settings

| Setting                                    | Value                                                       |
| ------------------------------------------ | ----------------------------------------------------------- |
| Allow merge commits                        | on                                                          |
| Allow squash merging, Allow rebase merging | off                                                         |
| Automatically delete head branches         | on                                                          |
| Ruleset on the trunk                       | require the `verdict` check (from `stacked-ci`), up to date |
| Branch protection → Require linear history | **off** — it forbids merge commits                          |
| Merge queue (if used)                      | merge method: merge commit                                  |

The `stacked-doctor` skill checks these settings through the API and can apply them.

Stacked PRs require every branch in the same repository; forks cannot stack.

---

## 1. Plan the stack

Each layer is one reviewable change that **passes the full test suite on its own tree** — the tree it will put on the
trunk when it merges. Order layers by dependency: a layer may use what is below it, never what is above. Three to five
layers is typical; a layer that only makes sense together with the next one is the same layer.

## 2. Write the tests with the layer

A layer's tests ship **in that layer**:

- The tests for a change go in the PR that makes the change, so the lowest PR that introduces behavior is the one that
  proves it.
- Never fix a lower layer's failing test in a higher layer. The lower PR would merge red-on-its-own-tree, and the fix
  would merge later or never.
- A review finding on layer _k_ is fixed on layer _k_, with the test that catches it, then restacked (step 4).
- When a later layer changes behavior an earlier layer tested, update that test in the later layer — it is that layer's
  change.
- Classify each suite for `stacked-ci`: fast suites run at every position (`every`); slow ones run at the bottom and the
  top of the stack (`edges`).

## 3. Create the stack

With the `gh stack` CLI extension (`gh extension install github/gh-stack`):

```bash
gh stack init --base main layer-a   # first branch
# ...commit...
gh stack add layer-b                # next branch on top
# ...commit...
gh stack submit --auto              # push, open PRs with chained bases, link the stack
```

Without the extension, push the branches, open each PR with `base` = the branch below, then link them, bottom first:

```bash
gh api repos/OWNER/REPO/stacks -F 'pull_requests[]=101' -F 'pull_requests[]=102' -F 'pull_requests[]=103'
```

Link the stack **before** CI matters. A PR opened before it joins a stack runs its first CI without stack metadata, so
`edges` suites run at every position on that first pass.

## 4. Change a lower layer

Commit to that layer's branch, then restack everything above it. Do not merge the trunk or the lower branch into a
higher one — that is the lattice semi-linear history exists to prevent.

- Server-side: the **Rebase stack** button in any PR's merge box rebases the whole stack onto the trunk and each branch
  onto the one below, and force-pushes.
- Local: `gh stack rebase --upstack` then `gh stack push` (per-branch `--force-with-lease`).

The changed layer and every layer above it get a new tree, so their CI runs; the layers below are untouched. A rebase
with no diff change keeps existing approvals even with "dismiss stale approvals" on.

## 5. Merge — one PR at a time, bottom first

Only ever merge the **lowest unmerged** PR, alone, with the merge-commit method. GitHub then retargets the next PR to
the trunk and cascade-rebases the rest of the stack onto the new merge commit, server-side. If the trunk received
nothing else, every rebased branch keeps its tree, and `stacked-ci` reuses its results instead of re-running them.

Merging a higher PR always merges every unmerged PR below it too, in one step, and with the merge-commit method that is
one merge commit for the group. Do not do it.

To merge several layers without watching, run this skill's `references/merge-stack.sh`:

```bash
references/merge-stack.sh OWNER/REPO 103   # merge up to and including PR #103
```

For each PR from the lowest unmerged one up to the target it waits until the PR sits on the trunk (the cascade has
landed) and its `verdict` check has passed, merges it alone through the async merge API with `merge_method=merge`, and
waits for the merge. It stops on a failed check or a refused merge; it forces nothing.

The individual calls, if driving it by hand — the legacy `PUT /pulls/{n}/merge` endpoint cannot merge a stacked PR:

```bash
gh api -X PUT repos/OWNER/REPO/pulls/101/merge-async -f merge_method=merge -f merge_action=direct_merge
# -> {"status":"pending","details":{"uuid":"…"}}
gh api repos/OWNER/REPO/pulls/101/merge-async/UUID   # until "merged" (or "enqueued" with a merge queue)
```

`gh stack merge 101 --merge --yes` does the same when 101 is the lowest unmerged PR. With a merge queue the queue picks
the method; set the queue's merge method to merge commit.

The result, one spine commit per PR:

```
*   Merge pull request #103 from OWNER/layer-c
|\
| * Add layer c
|/
*   Merge pull request #102 from OWNER/layer-b
|\
| * Revise layer b after review
| * Add layer b
|/
*   Merge pull request #101 from OWNER/layer-a
```

## 6. When the trunk moves

When the trunk gains commits from elsewhere, the stack is no longer linear and cannot merge. Restack with **Rebase
stack**, or `gh stack sync`. Every layer's tree changes, so every layer's CI runs — correctly; that is new content.

---

## Never

- Merge a PR that is not the lowest unmerged one — it drags the PRs below into one merge commit.
- Squash or rebase-merge a stacked PR.
- Merge the trunk, or a lower branch, into a stack branch.
- Fake a check result to unblock a merge. If `verdict` is red, the tree failed or the stack needs a rebase.

---

## Trigger phrases

- "stack these changes" / "split into stacked PRs"
- "rebase the stack" / "restack"
- "merge the stack" / "land the bottom PR"
- `/stacked-prs`
