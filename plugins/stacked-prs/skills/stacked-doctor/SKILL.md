---
name: stacked-doctor
description:
  Check that a GitHub repository is configured for stacked pull requests on semi-linear history with stacked-ci — merge
  settings, the required verdict check, the workflow files, leftover merged branches, the local gh-stack CLI extension —
  and fix what an API call can fix. Use when the user says "check the stacked PR setup", "is this repo ready for
  stacks", "fix the repo settings", or invokes /stacked-doctor.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/stacked-prs/skills/stacked-doctor/SKILL.md
---

# Stacked doctor

The `stacked-prs` and `stacked-ci` skills depend on repository configuration that nothing in a clone shows: merge
methods, a ruleset, files on the default branch. This skill's `references/doctor.sh` reads that configuration through
the GitHub API and reports one line per check. One check is of the machine it runs on: the `gh stack` commands in
`stacked-prs` need the `github/gh-stack` CLI extension.

```bash
references/doctor.sh OWNER/REPO                                  # check only; changes nothing
references/doctor.sh OWNER/REPO --fix                            # apply the fixable items
references/doctor.sh OWNER/REPO --fix --delete-merged-branches   # also delete proven-merged branches
references/doctor.sh OWNER/REPO --api-only                       # this machine uses the Stacks API, not gh stack
```

Run the check first and show the user the result. Run `--fix` only when the user asks for the fix: it changes repository
settings and creates a ruleset, which affects everyone who merges there. It needs `gh` signed in with admin access to
the repository; with less, settings show as `NOCHECK` and fixes are refused.

---

## What it checks

| Check                                                                | `--fix` does                                                          |
| -------------------------------------------------------------------- | --------------------------------------------------------------------- |
| The `github/gh-stack` CLI extension is installed on this machine     | Nothing — it changes the repository only; see below                   |
| Merge commits allowed; squash and rebase merging off                 | Sets the three repository settings                                    |
| Head branches deleted automatically                                  | Sets the repository setting                                           |
| Default branch requires the `verdict` check, up to date, merge only  | Creates the `stacked-semi-linear` ruleset (`references/ruleset.json`) |
| No ruleset or classic protection requires linear history             | Nothing — it never removes a protection; says where to do it          |
| A merge queue, if present, uses merge commits and gets `merge_group` | Nothing — reports it                                                  |
| The stacked-ci workflow and both scripts are on the default branch   | Nothing — a file change needs a pull request; see below               |
| The two scripts match this plugin's copies                           | Nothing — same                                                        |
| The Stacks API answers for the repository                            | Nothing — stacked PRs must be available to the repo                   |
| No branch is left over from a merged pull request                    | Deletes them, only with `--delete-merged-branches`                    |

A branch counts as left over only when a pull request from it **merged at the branch's current tip**. A branch with
commits pushed after its merge is not touched.

The extension check reads `gh extension list` and passes with the installed version, whatever it is. When it fails,
install the extension with `gh extension install github/gh-stack`. Pass `--api-only` only when the machine cannot or
should not have the extension and stacks are driven through the Stacks API path that `stacked-prs` documents; the line
then reads `PASS     gh-stack extension is not required (--api-only)`.

When a file check fails, copy the files from the `stacked-ci` skill's `references/` into the repository (see that
skill's Files table), and open a pull request. The script compares the two scripts byte for byte and the workflow only
for calling both scripts, because the workflow carries the repository's own suites.

The required check is named `verdict`; set `VERDICT_CHECK` when the workflow's verdict job has another name. The checks
read the repository's default branch; set `BASE_BRANCH` to check another trunk, such as a release branch, and `--fix`
then creates the ruleset for that branch.

---

## Reading the result

Each line starts with one word:

- `PASS` — checked, and correct.
- `FAIL` — checked, and wrong. The line says whether `--fix` covers it and where to change it by hand.
- `FIXED` — was wrong, and `--fix` changed it.
- `NOCHECK` — could not be checked, usually for lack of access. It is not a pass.

The last line is the verdict: `doctor: PASS`, `doctor: FAIL`, or `doctor: INCOMPLETE` (nothing failed, but something was
not checked), with the counts. The exit status is 0 only for `PASS`. Report the verdict line and every line that is not
`PASS`; do not summarize an `INCOMPLETE` run as healthy. After a `--fix`, run the check once more — the second run's
verdict is the state of the repository.
