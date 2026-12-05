---
name: attention-notify
description:
  Configure the attention-notify hooks, which tell the owner when a session is blocked on a permission prompt, idle, or
  finished — by desktop notification, ntfy, a webhook, or a command, with an urgency per event type. Use when the user
  says "notify me when Claude needs me", "set up ntfy", "stop the notifications", or invokes /attention-notify.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/attention-notify/skills/attention-notify/SKILL.md
---

# Attention Notify

The plugin's hooks run on every `Notification` event and on `Stop`. Each event maps to an urgency, and every configured
channel whose threshold the urgency meets is sent a short notice. The hooks are live once the plugin is installed; this
skill only helps write the config.

## What is sent

A title ("Claude is waiting for permission") and one line: the project's directory name and Claude Code's own
notification text. **Never the assistant's reply** — `Stop` sends "the turn ended", not `last_assistant_message`,
because channels such as ntfy topics are often readable by anyone who knows the name.

## Urgency by event

| Event                                                                                     | Default urgency |
| ----------------------------------------------------------------------------------------- | --------------- |
| `permission_prompt`, `elicitation_dialog`, `elicitation_url_dialog`, `agent_needs_input`  | high            |
| `auth_storage_failure`, `quota_auto_resume_stale`                                         | high            |
| `idle_prompt`, `agent_completed`, `quota_auto_resume_disabled`, `plugin_notification`     | normal          |
| `Stop` (the turn ended with no background work or scheduled wakeup in flight)             | low             |
| `auth_success`, `elicitation_complete`, `elicitation_response`, `quota_auto_resume_fired` | low             |
| **Any type not listed**                                                                   | high            |

An unknown type over-notifies on purpose: a new kind of prompt that pings needlessly is a nuisance, and one that stays
silent leaves a session blocked. A `Stop` that a stop hook is continuing, or that has background tasks or scheduled
wakeups pending, is a pause and sends nothing.

## Configuration

JSON, because the hook parses it with no dependencies: `~/.claude/attention-notify.json` for every project, and
`.claude/attention-notify.json` in a project to override it key by key.

```json
{
  "min_urgency": "normal",
  "timeout_seconds": 5,
  "channels": [
    { "type": "desktop" },
    { "type": "ntfy", "url": "https://ntfy.example.com/my-topic", "min_urgency": "high", "token_env": "NTFY_TOKEN" },
    { "type": "webhook", "url": "https://hooks.example.com/claude" },
    { "type": "command", "command": "/usr/local/bin/my-notifier" }
  ],
  "types": { "idle_prompt": "off", "stop": "normal" }
}
```

| Key               | Meaning                                                                                                                   |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `min_urgency`     | `low`, `normal` (default), or `high` — the floor for channels that set none                                               |
| `timeout_seconds` | Per channel. Each channel runs in its own thread; a slow or failing one never blocks another                              |
| `channels`        | Default: one `desktop` channel                                                                                            |
| `types`           | Per-type urgency override (`low`, `normal`, `high`, or `off`); keys match case-insensitively, and a turn ending is `stop` |

### Channels

| Type      | Sends                                                                                                      |
| --------- | ---------------------------------------------------------------------------------------------------------- |
| `desktop` | `osascript` on macOS, `notify-send` elsewhere. Not on Windows; use `command` there                         |
| `ntfy`    | A POST to `url` with `Title` and `Priority` (2, 3, 5); `token_env` names an env var holding a bearer token |
| `webhook` | A POST of `{type, urgency, title, message, project, session_id}` as JSON                                   |
| `command` | Runs `command` with `NOTIFY_TITLE`, `NOTIFY_BODY`, `NOTIFY_URGENCY`, and `NOTIFY_TYPE` in its environment  |

Keep secrets out of the config file: a token goes in an environment variable named by `token_env`.

## Turning it off

`ATTENTION_NOTIFY=off` in the environment silences every channel for that session. To stop one kind of notice, set its
type to `off` under `types`.

## Testing a config

`references/attention-notify-selftest.py` covers the hook against a local HTTP server. To test a real config, trigger a
`permission_prompt`: ask for a command that needs approval and wait about six seconds without typing.

## Trigger phrases

- "notify me when Claude needs me" / "set up ntfy notifications"
- "stop the idle notifications"
- "/attention-notify"
