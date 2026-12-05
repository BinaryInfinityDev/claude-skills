#!/usr/bin/env python3
"""usage_window.py — an ESTIMATE of token usage in a rolling window, read from Claude Code's local transcripts.

    usage_window.py [--hours 5] [--cap N] [--root DIR] [--json] [--now ISO8601]

Reads every *.jsonl under the transcripts root (default: $CLAUDE_CONFIG_DIR/projects, else ~/.claude/projects),
keeps assistant entries timestamped inside the window, and sums their usage.

What makes the number an estimate, always stated in the output:
  * Only this machine's transcripts are read. Usage from other machines, claude.ai, and the API is invisible here.
  * The provider's own accounting is not published in this form; the counted fields and their weights are a model.
  * A transcript being written while this runs may end in a partial line, which is skipped.

Each API response can appear on several transcript lines (streaming writes it more than once, and a resumed session
copies earlier lines into a new file), so entries are de-duplicated on (requestId, message.id), keeping the line with
the largest output count.

The last line of output is one verdict: `usage-window: ESTIMATE ...` — never a bare number.
"""

import argparse
import datetime as dt
import glob
import json
import os
import sys

FIELDS = ("input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens")
# Cache reads are far cheaper than fresh input under most published pricing, so they count for little by default.
# A repository that knows better overrides the weights with --weights.
DEFAULT_WEIGHTS = {"input_tokens": 1.0, "output_tokens": 1.0, "cache_creation_input_tokens": 1.0,
                   "cache_read_input_tokens": 0.1}


def parse_time(value):
    if not value:
        return None
    try:
        t = dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if t.tzinfo is None:
        return None  # an offset-less timestamp cannot be placed in the window without guessing the zone
    return t


def collect(root, start, end):
    entries, skipped, files = {}, 0, 0
    for path in glob.glob(os.path.join(root, "**", "*.jsonl"), recursive=True):
        files += 1
        try:
            fh = open(path, encoding="utf-8", errors="replace")
        except OSError:
            continue
        with fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                try:
                    rec = json.loads(line)
                except ValueError:
                    skipped += 1  # a line mid-write, or damage; never fatal
                    continue
                if not isinstance(rec, dict) or rec.get("type") != "assistant":
                    continue
                msg = rec.get("message") or {}
                usage = msg.get("usage") if isinstance(msg, dict) else None
                when = parse_time(rec.get("timestamp"))
                if not isinstance(usage, dict) or when is None or not (start <= when <= end):
                    continue
                key = (rec.get("requestId") or "", msg.get("id") or "")
                if key == ("", ""):
                    key = ("line", path, line[:200])
                prev = entries.get(key)
                if prev is None or (usage.get("output_tokens") or 0) >= (prev[1].get("output_tokens") or 0):
                    entries[key] = (when, usage, msg.get("model") or "unknown")
    return entries, skipped, files


def main(argv=None):
    ap = argparse.ArgumentParser(description="Estimate token usage in a rolling window from local transcripts.")
    ap.add_argument("--hours", type=float, default=5.0)
    ap.add_argument("--cap", type=float, default=None, help="the window's cap in weighted tokens, for a percentage")
    ap.add_argument("--root", default=None)
    ap.add_argument("--weights", default=None, help="JSON object of field -> weight")
    ap.add_argument("--now", default=None, help="ISO-8601 time to measure back from (tests)")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)

    root = args.root or os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "projects")
    now = parse_time(args.now) if args.now else dt.datetime.now(dt.timezone.utc)
    if now is None:
        print("usage-window: NO-ESTIMATE --now needs an offset, e.g. 2026-01-15T10:00:00Z")
        return 2
    weights = dict(DEFAULT_WEIGHTS)
    if args.weights:
        weights.update(json.loads(args.weights))
    start = now - dt.timedelta(hours=args.hours)

    if not os.path.isdir(root):
        print("usage-window: NO-ESTIMATE no transcripts at %s" % root)
        return 2
    entries, skipped, files = collect(root, start, now)
    totals = {f: 0 for f in FIELDS}
    by_model = {}
    for _, usage, model in entries.values():
        for f in FIELDS:
            n = usage.get(f) or 0
            totals[f] += n
        by_model[model] = by_model.get(model, 0) + 1
    weighted = sum(totals[f] * weights.get(f, 0) for f in FIELDS)
    oldest = min((w for w, _, _ in entries.values()), default=None)
    # The window frees up as its oldest counted response ages out.
    frees_at = (oldest + dt.timedelta(hours=args.hours)).isoformat() if oldest else None
    result = {
        "estimate": True,
        "window_hours": args.hours,
        "window_start": start.isoformat(),
        "responses": len(entries),
        "tokens": totals,
        "weighted": round(weighted),
        "cap": args.cap,
        "percent_of_cap": round(100.0 * weighted / args.cap, 1) if args.cap else None,
        "oldest_counted_frees_at": frees_at,
        "by_model": by_model,
        "skipped_lines": skipped,
        "files_read": files,
        "caveat": "local transcripts only; other machines, claude.ai, and the API are not counted",
    }
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        for f in FIELDS:
            print("  %-28s %12d  (weight %g)" % (f, totals[f], weights.get(f, 0)))
        print("  responses %d, files %d, partial lines skipped %d" % (len(entries), files, skipped))
    pct = (" = %s%% of cap %d" % (result["percent_of_cap"], args.cap)) if args.cap else ""
    print("usage-window: ESTIMATE %d weighted tokens in the last %gh%s (local transcripts only)"
          % (round(weighted), args.hours, pct))
    return 0


if __name__ == "__main__":
    sys.exit(main())
