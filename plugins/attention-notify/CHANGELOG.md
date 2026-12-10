# attention-notify — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- No native Windows desktop channel; a `command` channel covers it.
- The `desktop` channel is not covered by the selftest, which runs headless.

## 1.0.2 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.0.1 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Fixed:** `types` override keys match case-insensitively, and the skill's example uses `stop`. The example's `"Stop"`
  was ignored, so it silenced completion notices it meant to raise. Codex's review of 1.0.0, which was fetchable on the
  branch.

## 1.0.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Added:** the plugin (#45). `Notification` and `Stop` hooks map each event to an urgency — an unknown type maps to
  high — and fan out to desktop, ntfy, webhook, and command channels, each in its own thread with its own timeout. A
  `Stop` with background work or scheduled wakeups pending is a pause and sends nothing. The assistant's text is never
  sent.
