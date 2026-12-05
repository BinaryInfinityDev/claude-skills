# Verification — a verdict is a line you read

Every verification mistake has the same shape: **the absence of a failure signal is treated as a pass.** A pipeline
reports the exit status of its last stage, so `build | grep ERROR; echo $?` prints the status of `echo`. A run killed by
a timeout leaves a log with no error in it. A check that skipped half its cases prints a green summary. In each, no line
says "fail", and that is read as success.

## Reading a result

- **A pass is a positive statement, read from the run's own final output** — the test runner's summary line, the build
  tool's result line, or the verdict line of the repo's verification script. An empty grep, a zero from a pipeline, and
  "no errors scrolled past" are not verdicts.
- **No verdict means no result.** A run that ended without its verdict line was killed, timed out, or never started.
  Re-run it; infer nothing from the partial log. Silence is information, not a verdict.
- **Never read exit status through a pipe.** Redirect output to a file and read the command's own status, or set
  `pipefail`. Under `pipefail`, do not test a long list with `printf '%s' "$list" | grep -q …`: `grep -q` exits at the
  first match, the writer is killed by `SIGPIPE` once the list outgrows the pipe buffer, and the pipeline reports
  failure for a match. Use a here-string (`grep -q … <<<"$list"`).
- **Zero tests is not a pass.** A verdict states how many tests ran, and "none ran" is reported differently from "ran,
  and zero failed".
- **A skip is not a pass.** A check that could not run its cases reports that it did not check, in words that cannot be
  mistaken for a pass, and exits non-zero. Keep "cannot run here" and "ran, and cannot certify" apart: they call for
  different responses.
- **A verdict covers the tree it ran against.** Edits made while the run was in flight are not covered. Commit or stash
  first, or re-run.
- **One run at a time per clone.** Two concurrent runs share build outputs and corrupt each other's verdict. A second
  run is refused — never queued, never raced.
- **A wait is bounded and stated.** Wait for the verdict line, not for the process to disappear, and give the wait a
  ceiling comfortably past the slowest recorded run. When the ceiling passes with no verdict, that is a "no result".

## When the repo has a verification script

Run it verbatim and read its verdict line. Do not compose the underlying build command beside it, and do not read a
build-tool line in place of its verdict.

## Writing one

A verification wrapper earns the name when it makes the misreadings above impossible:

- Its log always ends in exactly one verdict line — `PASS`, `FAIL`, `REFUSED`, or `KILLED` — emitted from one function,
  with the same fields every time: mode, tests counted, start time, wall time. Trap `TERM` and `INT` so a killed run
  still writes its line.
- It takes a lock before it truncates the log, so a refused second run cannot erase the first run's evidence. The lock
  lives under `git rev-parse --git-common-dir`, so it is one lock per clone across every worktree, and it records a PID
  that is checked for liveness so a crashed run does not hold it forever.
- The caller deletes the previous log before starting, so a stale verdict is never read as the new one.
- It refuses a dirty tree unless told to run in place, and an in-place run reports whether the tree changed while it
  ran.
- It counts tests from result files newer than a marker stamped when the lock was taken — never from files a previous
  run left behind.
- When it cannot determine what changed, it runs the optional checks rather than skipping them. Undetermined is not
  "nothing changed".
