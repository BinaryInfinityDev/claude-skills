# Git hooks — hooks and their test suites

Rules for writing a git hook, the checks it runs, and the selftests that cover those checks.

## Git's environment outranks `cd`

Git exports `GIT_DIR`, `GIT_INDEX_FILE`, and related variables to a hook, and they take precedence over the working
directory. A script launched from a hook that changes into a sandbox and runs `git init`, `git commit`, or `git config`
there operates on the **real** repository: fixture commits land on the branch being committed, and fixture settings — a
fake `user.email`, `core.bare=true` — are written into the clone's shared config.

- **A hook launches every child check with git's variables cleared**:

  ```bash
  run_gate() {
    env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY \
      -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_PREFIX -u GIT_QUARANTINE_PATH bash "$@"
  }
  ```

- **A selftest clears them itself as well**, because it is also run by hand and by CI. It addresses its sandbox with
  `git -C <dir>`, and sets identity through `GIT_AUTHOR_*` and `GIT_COMMITTER_*` in the environment, never through
  `git config`.
- **A selftest ends by asserting it left the enclosing clone untouched**, over the state it could have changed: the
  invoking worktree's `HEAD`, the shared config (ignoring `branch.*`), and the branch names its fixtures use. A suite
  that pollutes the real repository must fail, not pass quietly.

## Reading the staged change

- Read the staged paths once and pass the list to pure predicates — functions over a newline-separated path list that
  touch no git state. The same predicates can then be sourced by CI, which passes a merge-base diff instead, so the hook
  and CI cannot disagree about what counts as a documentation-only change.
- Read deletions too: `--no-renames` and no `--diff-filter`. A deleted or renamed file is a change to the thing a check
  guards.
- A fast path asks "is every changed path harmless?", never "did I spot a harmful one?" — and an empty or undeterminable
  list answers no. No failure must never answer yes.
- A missing optional suite warns. A missing classifier or required check fails.
- Under `pipefail`, test a list with a here-string (`grep -q … <<<"$list"`), not `printf … | grep -q`: `grep -q` exits
  at the first match and the writer dies of `SIGPIPE` once the list outgrows the pipe buffer, which flips the answer for
  large commits only.

## Testing a hook

- Test the hook through real `git commit` runs in a sandbox repository with the expensive checks stubbed — not by
  calling its functions. The wiring is where hooks break.
- **Watch every new assertion fail.** Before keeping a case, break the behaviour it covers and see the case go red. An
  assertion that cannot fail is not a test.
- A suite never skips. A case that cannot run fails, because a pass with cases omitted answers a different question than
  it appears to.

## After committing

Confirm the commit landed — `git log -1`. A hook killed by a tool timeout produces no commit and no error, and the next
command then runs against a tree that still has everything staged.
