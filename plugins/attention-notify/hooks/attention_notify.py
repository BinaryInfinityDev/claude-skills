#!/usr/bin/env python3
"""attention-notify — tell the owner when a session needs them: blocked on a prompt, idle, or finished.

Wired to Notification (every type) and Stop. Reads JSON config from ~/.claude/attention-notify.json, then
<project>/.claude/attention-notify.json, the project file's keys overriding the user file's. Maps the event to an
urgency, then fans out to every configured channel whose threshold it meets. Each channel runs in its own thread with
its own timeout, so one failing or slow channel never blocks the others.

Never blocks Claude Code: stdout stays empty, the exit status is always 0, and a failure is one stderr line per
channel. The notification carries the event and the project's directory name — never the assistant's text.
"""

import json
import os
import shlex
import subprocess
import sys
import threading
import urllib.request

LEVELS = {"low": 1, "normal": 2, "high": 3}

# Notification types, as documented by Claude Code. A type not listed here maps to "high": a new kind of prompt that
# over-notifies is a nuisance, one that under-notifies is a session left blocked.
URGENCY = {
    "permission_prompt": "high",
    "elicitation_dialog": "high",
    "elicitation_url_dialog": "high",
    "agent_needs_input": "high",
    "auth_storage_failure": "high",
    "quota_auto_resume_stale": "high",
    "idle_prompt": "normal",
    "quota_auto_resume_disabled": "normal",
    "agent_completed": "normal",
    "quota_auto_resume_fired": "low",
    "auth_success": "low",
    "elicitation_complete": "low",
    "elicitation_response": "low",
    "plugin_notification": "normal",
    "stop": "low",  # a turn ending is routine at the keyboard; idle_prompt covers the owner who walked away
}

TITLES = {
    "permission_prompt": "Claude is waiting for permission",
    "elicitation_dialog": "Claude is waiting for input",
    "elicitation_url_dialog": "Claude is waiting for you to open a link",
    "agent_needs_input": "A background session needs input",
    "idle_prompt": "Claude is idle",
    "stop": "Claude finished",
}

NTFY_PRIORITY = {"low": "2", "normal": "3", "high": "5"}


def load_config(cwd):
    cfg = {"min_urgency": "normal", "channels": [{"type": "desktop"}], "types": {}, "timeout_seconds": 5}
    for path in (os.path.join(os.path.expanduser("~"), ".claude", "attention-notify.json"),
                 os.path.join(cwd, ".claude", "attention-notify.json")):
        try:
            with open(path, encoding="utf-8") as fh:
                cfg.update(json.load(fh))
        except FileNotFoundError:
            continue
        except (OSError, ValueError) as exc:
            print("attention-notify: config %s unreadable: %s" % (path, exc), file=sys.stderr)
    return cfg


def classify(payload):
    """Return (kind, urgency name) or None when nothing should be sent."""
    event = payload.get("hook_event_name")
    if event == "Stop":
        # A stop that a stop hook is continuing, or one with background work or a scheduled wakeup in flight, is a
        # pause, not the end of the session.
        if payload.get("stop_hook_active") or payload.get("background_tasks") or payload.get("session_crons"):
            return None
        return "stop", None
    if event == "Notification":
        return payload.get("notification_type") or "unknown", None
    return None


def send_desktop(title, body, urgency, channel, timeout):
    if sys.platform == "darwin":
        script = "display notification %s with title %s" % (json.dumps(body), json.dumps(title))
        cmd = ["osascript", "-e", script]
    else:
        cmd = ["notify-send", "--urgency", {"low": "low", "normal": "normal", "high": "critical"}[urgency], title, body]
    subprocess.run(cmd, check=True, capture_output=True, timeout=timeout)


def post(url, data, headers, timeout):
    req = urllib.request.Request(url, data=data, headers=headers, method="POST")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status >= 300:
            raise RuntimeError("HTTP %d" % resp.status)


def send_ntfy(title, body, urgency, channel, timeout):
    headers = {"Title": title.encode("ascii", "replace").decode(), "Priority": NTFY_PRIORITY[urgency]}
    if channel.get("token_env"):
        headers["Authorization"] = "Bearer " + os.environ.get(channel["token_env"], "")
    post(channel["url"], body.encode(), headers, timeout)


def send_webhook(title, body, urgency, channel, timeout, record):
    post(channel["url"], json.dumps(record).encode(), {"Content-Type": "application/json"}, timeout)


def send_command(title, body, urgency, channel, timeout, record):
    env = dict(os.environ, NOTIFY_TITLE=title, NOTIFY_BODY=body, NOTIFY_URGENCY=urgency, NOTIFY_TYPE=record["type"])
    subprocess.run(shlex.split(channel["command"]), check=True, capture_output=True, timeout=timeout, env=env)


def main():
    try:
        payload = json.loads(sys.stdin.read() or "{}")
    except ValueError:
        return
    if os.environ.get("ATTENTION_NOTIFY", "").lower() in ("off", "0", "false"):
        return
    found = classify(payload)
    if not found:
        return
    kind = found[0]
    cwd = payload.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
    cfg = load_config(cwd)
    # Override keys match case-insensitively: a config that writes `Stop` after the hook event's name means `stop`.
    overrides = {str(k).lower(): v for k, v in (cfg.get("types") or {}).items()}
    urgency = overrides.get(kind.lower()) or URGENCY.get(kind, "high")
    if urgency == "off" or urgency not in LEVELS:
        return
    project = os.path.basename(os.path.normpath(cwd)) or cwd
    title = TITLES.get(kind, "Claude needs attention")
    body = "%s — %s" % (project, payload.get("message") or title) if kind != "stop" else "%s — the turn ended" % project
    record = {"type": kind, "urgency": urgency, "title": title, "message": body, "project": project,
              "session_id": payload.get("session_id", "")}
    timeout = float(cfg.get("timeout_seconds", 5))

    senders = {"desktop": send_desktop, "ntfy": send_ntfy}
    threads = []
    for channel in cfg.get("channels") or []:
        floor = channel.get("min_urgency", cfg.get("min_urgency", "normal"))
        if LEVELS[urgency] < LEVELS.get(floor, 2):
            continue
        ctype = channel.get("type")

        def run(channel=channel, ctype=ctype):
            try:
                if ctype in senders:
                    senders[ctype](title, body, urgency, channel, timeout)
                elif ctype == "webhook":
                    send_webhook(title, body, urgency, channel, timeout, record)
                elif ctype == "command":
                    send_command(title, body, urgency, channel, timeout, record)
                else:
                    raise ValueError("unknown channel type %r" % ctype)
            except Exception as exc:  # one channel's failure is reported and never reaches another channel
                print("attention-notify: %s channel failed: %s" % (ctype, exc), file=sys.stderr)

        t = threading.Thread(target=run, daemon=True)
        t.start()
        threads.append(t)
    for t in threads:
        t.join(timeout + 1)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print("attention-notify: %s" % exc, file=sys.stderr)
    sys.exit(0)
