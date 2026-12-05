---
name: verify-bar
description:
  Set up and run a repository's verification bar through a wrapper whose log always ends in exactly one verdict line —
  PASS, FAIL, REFUSED, or KILLED — with a per-clone lock, fresh-only test counts, and a selftest. Use when the user says
  "set up a verify script", "run the bar", "is it green", or invokes /verify-bar.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/verification/skills/verify-bar/SKILL.md
---

# Verify Bar

The reference implementation of the verdict-lines rule's "Writing one" contract. `references/verify.sh` runs the
repository's own bar command — whatever "the whole check passes" means there — and makes the usual misreadings
impossible: its log ends in one verdict line on every path, a killed run included, and it never reports a pass that did
not happen.

## Setting it up in a repository

1. Copy `references/verify.sh` to `scripts/verify.sh` in the repository, and `references/verify-selftest.sh` beside it.
2. Write `.claude/verify.conf`:

   ```ini
   bar_command=make test
   results_glob=build/test-results/**/*.xml
   ```

   | Key            | Required | Meaning                                                                                        |
   | -------------- | -------- | ---------------------------------------------------------------------------------------------- |
   | `bar_command`  | yes      | The repository's full check, run with `bash -c` from the repository root                       |
   | `results_glob` | no       | JUnit XML result files to count tests from. Without it, the verdict says `tests=uncounted`     |
   | `log`          | no       | Log path relative to the root; gitignore it. Default: `verify.log` in the common git directory |

3. Run `scripts/verify-selftest.sh` once on the machine. It must end in `verify-selftest: PASS`.
4. Say in the repository's agent instructions that `scripts/verify.sh` is the verification command, so sessions run it
   rather than composing the build command themselves.

## Running it

```bash
scripts/verify.sh                 # refuses a dirty tree
scripts/verify.sh --in-place      # runs on the dirty tree and reports if the tree changed during the run
scripts/verify.sh --mode quick    # labels the verdict; use a second config with --config for a different command
```

Read the result from the verdict line and nothing else:

```text
VERDICT: PASS mode=default tests=412 start=2026-01-15T10:02:11Z wall=184s
VERDICT: FAIL mode=default tests=412 start=2026-01-15T10:02:11Z wall=190s reason=exit-1
VERDICT: REFUSED mode=default tests=uncounted start=2026-01-15T10:02:11Z wall=0s reason=another-run-holds-the-lock:pid-4242
VERDICT: KILLED mode=default tests=uncounted start=2026-01-15T10:02:11Z wall=60s reason=signal
```

| Verdict   | Exit | Meaning                                                                      |
| --------- | ---- | ---------------------------------------------------------------------------- |
| `PASS`    | 0    | The bar command exited 0 and, when counted, at least one test ran            |
| `FAIL`    | 1    | The command failed, or no test ran (`reason=no-tests-ran`)                   |
| `REFUSED` | 2    | Nothing was run: dirty tree, another run holds the lock, or no usable config |
| `KILLED`  | 3    | Interrupted by a signal; the run proves nothing                              |

A log with **no** verdict line means the wrapper itself was killed with `SIGKILL` or the machine went away: no result.
Re-run it.

## What it guarantees

- **One verdict line**, written by one function, on every exit path; `TERM`, `INT`, and `HUP` are trapped.
- **Lock before truncate.** The lock is a directory under `git rev-parse --git-common-dir` — one per clone, across every
  worktree — holding the holder's PID. A live holder makes a second run `REFUSED` without touching the log; a dead
  holder's lock is reclaimed.
- **Fresh counts.** Tests are counted only from result files newer than a marker stamped after the lock was taken, so a
  previous run's results never count.
- **Zero tests is a failure** when results are counted.
- **Dirty trees are refused** unless `--in-place`, and an in-place run reports `tree-changed-during-run`.

What it does not do: kill the bar command's own grandchildren on a signal (it signals the command it started), or bound
the wait — give the caller's wait a ceiling past the slowest recorded run, and treat a missing verdict at the ceiling as
no result.

## Trigger phrases

- "set up a verify script" / "add a verification bar"
- "run the bar" / "is it green" / "verify before pushing"
- "/verify-bar"
