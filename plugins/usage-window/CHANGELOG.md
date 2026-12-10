# usage-window — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- A hook that warns the model to wind down at a threshold was proposed with this plugin and is not built: a warning
  injected into context costs tokens on every turn, so it waits until the estimate has been compared against a real
  limit.
- The transcript fields read (`type`, `requestId`, `timestamp`, `message.id`, `message.usage`) are Claude Code's
  undocumented local format. The selftest pins the shape assumed; a format change shows up as zero responses counted.

## 1.0.1 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.0.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Added:** the plugin (#45). `usage_window.py` sums weighted usage over a rolling window from local transcripts,
  de-duplicated on `(requestId, message.id)`, tolerating partial lines, skipping offset-less timestamps, and labelling
  every result an estimate.
