# verification — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- `verify.sh` signals the command it started, not that command's own children. A process-group kill needs `setsid`,
  which is not on every platform the script runs on.

## 1.0.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Added:** `verify-bar` — `verify.sh`, the reference implementation of the verdict-lines rule's wrapper contract, and
  `verify-selftest.sh`, whose cases were each watched to fail against a broken script before they were kept (#45).
