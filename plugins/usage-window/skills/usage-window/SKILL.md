---
name: usage-window
description:
  Estimate token usage over a rolling window (five hours by default) from Claude Code's local transcripts, against a
  configured cap — always labelled an estimate. Use when the user asks "how much of my usage window is left", "how much
  have I used today", "when does my window free up", or invokes /usage-window.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/usage-window/skills/usage-window/SKILL.md
---

# Usage Window

`references/usage_window.py` sums the token usage recorded in this machine's Claude Code transcripts over a rolling
window and reports it against a cap the user sets. The result is **always an estimate** and is always reported as one.

## Why it is an estimate

- It reads only this machine's transcripts. Usage from other machines, from claude.ai, and from the API is invisible.
- The provider does not publish its limit accounting in this form. The counted fields and their weights are a model of
  it, not the accounting itself.
- A transcript being written while the script runs can end in a partial line; that line is skipped and counted in the
  output.

Never present the number as the remaining allowance. Say "an estimate from local transcripts", give the percentage of
the configured cap, and when the oldest counted response ages out.

## Running it

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/usage-window/references/usage_window.py" --cap 2000000
python3 .../usage_window.py --hours 5 --cap 2000000 --json
```

| Option      | Default                                                  | Meaning                                                     |
| ----------- | -------------------------------------------------------- | ----------------------------------------------------------- |
| `--hours`   | `5`                                                      | Window length                                               |
| `--cap`     | none                                                     | The window's cap in weighted tokens; enables the percentage |
| `--weights` | input, output, cache-write 1; cache-read 0.1             | JSON object of field → weight                               |
| `--root`    | `$CLAUDE_CONFIG_DIR/projects`, else `~/.claude/projects` | Transcripts root                                            |
| `--json`    | off                                                      | Machine-readable result                                     |

The last line is one verdict: `usage-window: ESTIMATE <n> weighted tokens in the last 5h = <p>% of cap <cap>`, or
`usage-window: NO-ESTIMATE <reason>` with exit status 2 when there is nothing to read.

The user's cap and weights belong in `.claude/usage-window.yaml` (`cap:`, `hours:`, `weights:`) so this skill passes
them without asking each time. The cap is the user's own figure — from their plan's documentation or their own
observation — never one this skill supplies.

## How it counts

- **Assistant entries only**, each carrying `message.usage` and a timestamp with an offset. A timestamp with no offset
  is skipped rather than placed in the host's zone by guess.
- **De-duplicated on `(requestId, message.id)`**, across lines and files: streaming writes a response more than once,
  and a resumed session copies earlier lines into a new file. The line with the largest output count wins.
- **Frees-at time**: the oldest counted response's timestamp plus the window length — when the estimate next drops.

## Trigger phrases

- "how much of my usage window is left" / "how much have I used"
- "when does my window free up"
- "/usage-window"
