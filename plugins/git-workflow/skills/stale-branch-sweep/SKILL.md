---
name: stale-branch-sweep
description:
  Find remote branches whose work is already on the default branch, prove it per branch, and propose deletions for the
  owner to approve — never a pattern sweep. Use when the user says "clean up old branches", "which branches are stale",
  "sweep merged branches", or invokes /stale-branch-sweep.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/git-workflow/skills/stale-branch-sweep/SKILL.md
---

# Stale Branch Sweep

> After a compaction, load this skill again before the next step: the summary keeps the goal, not the procedure.

Classify every remote branch by whether its work already reached the default branch, with evidence per branch, and
propose a deletion list. The owner approves the list; this skill deletes only what was approved, one branch at a time.

A branch name says nothing about its state. `claude/*`, `session/*`, and `feature/*` branches are deleted because each
one was **proven** merged, never because its name matches a pattern.

This skill is **project-agnostic**. It reads `.claude/branches.yaml` if present.

---

## Configuration

| Key              | Default                    | Purpose                                                                 |
| ---------------- | -------------------------- | ----------------------------------------------------------------------- |
| `remote`         | `origin`                   | Remote to sweep                                                         |
| `default_branch` | the remote's `HEAD` branch | Branch that "merged" is measured against                                |
| `protected`      | `[main, master, develop]`  | Never proposed, whatever the evidence; release branches belong here too |
| `min_age_days`   | `14`                       | A branch whose last commit is newer is reported, never proposed         |

---

## Pre-flight

1. **Unshallow.** Ancestry answers are wrong on a shallow clone: a merged commit outside the fetched depth looks
   unmerged, and the sweep keeps everything — or, worse, a missing merge base makes `git cherry` report every commit as
   unique. Run `git rev-parse --is-shallow-repository`; if `true`, run `git fetch --unshallow {remote}` first.
2. **Fetch with prune.** `git fetch --prune {remote}` so deleted branches do not reappear in the list.
3. **Resolve the default branch.** `git symbolic-ref refs/remotes/{remote}/HEAD`, unless configured.

---

## Classify each branch

For every `refs/remotes/{remote}/*` except `HEAD`, the default branch, and `protected`, take the first test that
answers:

| Class           | Test                                                                                                                                                                       | Meaning                                                          |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| `merged`        | `git merge-base --is-ancestor {branch} {remote}/{default}` exits 0                                                                                                         | Every commit is on the default branch                            |
| `patch-merged`  | `git cherry {remote}/{default} {branch}` prints no `+` line                                                                                                                | Every change landed by rebase or cherry-pick                     |
| `squash-merged` | A merged pull request into the default branch has this branch as its head, its head SHA equals the branch tip, and its merge commit is an ancestor of `{remote}/{default}` | Landed as a squash; the PR and its merge commit are the evidence |
| `unmerged`      | Anything else                                                                                                                                                              | Has work the default branch lacks — keep                         |

`git cherry` compares patch IDs, so it catches a branch that was rebased and merged; it cannot see a squash, which is
why the pull-request test exists. All three conditions are required. A pull request merged into another base — a
`develop` or a release branch — proves nothing about the default branch, and protected bases are not themselves
classified, so nothing else would catch it. The ancestor check on the PR's `merge_commit_sha` is the proof that the
squash actually arrived. A pull request whose head SHA differs from the branch tip means commits were pushed after the
merge: classify the branch `unmerged`.

### Families are re-derived, never remembered

Several branches can belong to one piece of work — a stack, a rebased copy, a `-2` retry. Group them by asking the
remote, each run: which branches share commits (`git merge-base`), and which pull requests name them as head or base. Do
not reuse a grouping from an earlier run, a branch-name convention, or a note: a family that was true last week may have
gained a branch since. A branch whose family has any `unmerged` member is reported with that member and not proposed,
because deleting it can strand the stack built on it.

---

## Report and propose

Show one table, oldest first:

| Branch | Class | Evidence | Last commit | Family |
| ------ | ----- | -------- | ----------- | ------ |

The evidence column is the command output that decided the class: the ancestor check, the empty `git cherry`, or the
pull-request number and its head SHA.

Then propose the deletion list: every `merged`, `patch-merged`, or `squash-merged` branch older than `min_age_days`, not
protected, and with no `unmerged` family member. Ask the owner to approve the list. Approval of a list covers that list
only; a branch added on a rerun needs its own approval.

---

## Delete

For each approved branch, re-check its tip against the SHA in the report, then delete it:

```bash
git push {remote} --delete {branch}
```

If the tip moved since the report, skip that branch and say so — someone pushed to it. Delete one branch per command,
never with a glob, and report each result.

---

## Failure modes

- **Shallow clone that cannot be unshallowed** — stop. A sweep on partial history proposes the wrong branches.
- **No GitHub access** — the `squash-merged` test cannot run. Classify those branches `unmerged` and say why.
- **A protected branch is proven merged** — report it; never propose it.

---

## Trigger phrases

- "clean up old branches" / "sweep merged branches"
- "which branches are stale"
- "/stale-branch-sweep"
