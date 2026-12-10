# verification — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- `verify.sh` signals the command it started, not that command's own children. A process-group kill needs `setsid`,
  which is not on every platform the script runs on.

## 1.0.2 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.0.1 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Fixed:** a lock directory with no PID yet is an acquisition in progress and is refused, not reclaimed; only a
  PID-less lock older than a minute is. Two runs starting together could both proceed.
- **Fixed:** on a signal, the wrapper waits for its command to exit (TERM, then KILL after `KILL_GRACE` seconds,
  default 10) before writing the verdict and releasing the lock, so cleanup output never follows the verdict line.
  Codex's review of 1.0.0, which was fetchable on the branch.

## 1.0.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Added:** `verify-bar` — `verify.sh`, the reference implementation of the verdict-lines rule's wrapper contract, and
  `verify-selftest.sh`, whose cases were each watched to fail against a broken script before they were kept (#45).
