#!/usr/bin/env python3
"""Selftest for hooks/attention_notify.py — python3 only, a local HTTP server, no network, a few seconds.

Each case was watched to fail against a broken hook before it was kept. The suite never skips.
"""

import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading

HERE = os.path.dirname(os.path.abspath(__file__))
HOOK = os.path.normpath(os.path.join(HERE, "..", "..", "..", "hooks", "attention_notify.py"))

received = []


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        received.append((self.path, dict(self.headers), body))
        self.send_response(500 if self.path == "/broken" else 200)
        self.end_headers()

    def log_message(self, *args):
        pass


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = "http://127.0.0.1:%d" % server.server_port

failures, count = [], [0]


def check(name, ok):
    count[0] += 1
    if not ok:
        failures.append(name)


def run(payload, config, env_extra=None):
    received.clear()
    project = tempfile.mkdtemp(prefix="notify-proj-")
    home = tempfile.mkdtemp(prefix="notify-home-")
    os.makedirs(os.path.join(project, ".claude"))
    with open(os.path.join(project, ".claude", "attention-notify.json"), "w") as fh:
        json.dump(config, fh)
    payload = dict({"session_id": "s1", "cwd": project}, **payload)
    env = dict(os.environ, HOME=home)
    env.pop("ATTENTION_NOTIFY", None)
    env.update(env_extra or {})
    proc = subprocess.run([sys.executable, HOOK], input=json.dumps(payload), capture_output=True, text=True, env=env,
                          timeout=30)
    return proc, os.path.basename(project)


marker = tempfile.mktemp(prefix="notify-cmd-")
channels = [
    {"type": "ntfy", "url": base + "/topic"},
    {"type": "webhook", "url": base + "/hook"},
    {"type": "webhook", "url": base + "/broken"},
    {"type": "webhook", "url": "http://127.0.0.1:9/refused"},
    {"type": "command", "command": "sh -c 'printf %%s \"$NOTIFY_URGENCY\" > %s'" % marker},
]
cfg = {"channels": channels, "min_urgency": "normal", "timeout_seconds": 3}

proc, project = run({"hook_event_name": "Notification", "notification_type": "permission_prompt",
                     "message": "Claude needs your permission"}, cfg)
paths = sorted(p for p, _, _ in received)
check("permission prompt: exit 0 and empty stdout", proc.returncode == 0 and proc.stdout == "")
check("permission prompt: ntfy and both reachable webhooks were called", paths == ["/broken", "/hook", "/topic"])
ntfy = [r for r in received if r[0] == "/topic"]
check("permission prompt: ntfy priority 5 for high", bool(ntfy) and ntfy[0][1].get("Priority") == "5")
hook = [json.loads(b) for p, _, b in received if p == "/hook"]
check("permission prompt: webhook record names type, urgency, and project",
      bool(hook) and hook[0]["type"] == "permission_prompt" and hook[0]["urgency"] == "high" and hook[0]["project"] == project)
check("failing channels: each reported on stderr, none blocks the others",
      proc.stderr.count("webhook channel failed") == 2 and os.path.exists(marker) and open(marker).read() == "high")

proc, _ = run({"hook_event_name": "Notification", "notification_type": "brand_new_type", "message": "x"}, cfg)
check("unknown type: over-notifies as high", any(json.loads(b)["urgency"] == "high" for p, _, b in received if p == "/hook"))

proc, _ = run({"hook_event_name": "Stop", "stop_hook_active": False, "last_assistant_message": "SECRET TEXT"},
              dict(cfg, min_urgency="low"))
bodies = " ".join(b for _, _, b in received)
check("stop: notifies when the floor allows low", any(p == "/hook" for p, _, _ in received))
check("stop: the assistant's text is never sent", "SECRET TEXT" not in bodies)
proc, _ = run({"hook_event_name": "Stop", "stop_hook_active": False}, cfg)
check("stop: below the default floor, nothing is sent", received == [])
proc, _ = run({"hook_event_name": "Stop", "stop_hook_active": False}, dict(cfg, types={"Stop": "normal"}))
check("types override: keys match case-insensitively, so Stop raises a turn ending", any(p == "/hook" for p, _, _ in received))
proc, _ = run({"hook_event_name": "Stop", "background_tasks": [{"id": "t1"}]}, dict(cfg, min_urgency="low"))
check("stop: background work in flight means a pause, not a finish", received == [])
proc, _ = run({"hook_event_name": "Stop", "stop_hook_active": True}, dict(cfg, min_urgency="low"))
check("stop: a stop-hook continuation is not a finish", received == [])

proc, _ = run({"hook_event_name": "Notification", "notification_type": "idle_prompt", "message": "idle"},
              dict(cfg, types={"idle_prompt": "off"}))
check("types override: off silences a type", received == [])
proc, _ = run({"hook_event_name": "Notification", "notification_type": "permission_prompt", "message": "x"}, cfg,
              {"ATTENTION_NOTIFY": "off"})
check("ATTENTION_NOTIFY=off: nothing is sent", received == [])
proc = subprocess.run([sys.executable, HOOK], input="not json", capture_output=True, text=True)
check("malformed input: exit 0, empty stdout", proc.returncode == 0 and proc.stdout == "")

if os.path.exists(marker):
    os.remove(marker)
print("attention-notify-selftest: %s %d cases%s" % ("PASS" if not failures else "FAIL", count[0],
      "" if not failures else ", %d failed" % len(failures)))
for name in failures:
    print("  FAIL " + name)
sys.exit(1 if failures or not count[0] else 0)
