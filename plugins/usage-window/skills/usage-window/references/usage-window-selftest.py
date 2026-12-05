#!/usr/bin/env python3
"""Selftest for usage_window.py — python3 only, fixture transcripts, no network. Each case was watched to fail
against a broken script before it was kept. The suite never skips."""

import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "usage_window.py")
root = tempfile.mkdtemp(prefix="usage-window-")
os.makedirs(os.path.join(root, "proj-a"))
os.makedirs(os.path.join(root, "proj-b"))


def entry(req, mid, ts, out, inp=100, cread=0):
    return json.dumps({"type": "assistant", "requestId": req, "timestamp": ts,
                       "message": {"id": mid, "model": "m", "usage": {"input_tokens": inp, "output_tokens": out,
                                                                      "cache_read_input_tokens": cread}}})


a = [
    entry("r1", "m1", "2026-01-15T09:00:01Z", 50),
    entry("r1", "m1", "2026-01-15T09:00:00Z", 10),  # the same response on another line: keep the larger output
    entry("r2", "m2", "2026-01-15T08:00:00+01:00", 20),  # 07:00Z — inside a 5h window ending 10:00Z
    entry("r3", "m3", "2026-01-15T04:00:00Z", 999),  # outside the window
    entry("r4", "m4", "2026-01-15T09:30:00", 999),  # no offset: cannot be placed, never counted
    json.dumps({"type": "user", "timestamp": "2026-01-15T09:00:00Z", "message": {"content": "hi"}}),
    entry("r5", "m5", "2026-01-15T09:45:00Z", 0, inp=0, cread=1000),
]
with open(os.path.join(root, "proj-a", "s1.jsonl"), "w") as fh:
    fh.write("\n".join(a) + "\n")
with open(os.path.join(root, "proj-b", "s2.jsonl"), "w") as fh:
    fh.write(entry("r1", "m1", "2026-01-15T09:00:01Z", 30) + "\n")  # copied into a resumed session's file
    fh.write('{"type": "assistant", "requestId": "r9", "timest')  # a line mid-write

failures, count = [], [0]


def check(name, ok):
    count[0] += 1
    if not ok:
        failures.append(name)


def run(*extra):
    return subprocess.run([sys.executable, SCRIPT, "--root", root, "--now", "2026-01-15T10:00:00Z"] + list(extra),
                          capture_output=True, text=True)


p = run("--json")
r = json.loads(p.stdout[: p.stdout.rindex("}") + 1])
check("exit 0", p.returncode == 0)
check("dedup on (requestId, message.id) across lines and files, keeping the larger output", r["tokens"]["output_tokens"] == 70)
check("an offset timestamp is placed in UTC; offset-less and out-of-window entries are not counted", r["responses"] == 3)
check("a partial last line is skipped, not fatal", r["skipped_lines"] == 1)
check("cache reads are weighted 0.1 by default", r["weighted"] == 200 + 70 + 100)
check("always labelled an estimate", r["estimate"] is True and p.stdout.strip().splitlines()[-1].startswith("usage-window: ESTIMATE"))
p = run("--cap", "740")
check("percent of cap is reported", "= 50.0% of cap 740" in p.stdout)
p = run("--weights", '{"cache_read_input_tokens": 0}')
check("weights are configurable", "ESTIMATE 270 " in p.stdout)
p = subprocess.run([sys.executable, SCRIPT, "--root", os.path.join(root, "missing")], capture_output=True, text=True)
check("no transcripts: NO-ESTIMATE, exit 2", p.returncode == 2 and "NO-ESTIMATE" in p.stdout)

print("usage-window-selftest: %s %d cases%s" % ("PASS" if not failures else "FAIL", count[0],
      "" if not failures else ", %d failed" % len(failures)))
for name in failures:
    print("  FAIL " + name)
sys.exit(1 if failures or not count[0] else 0)
