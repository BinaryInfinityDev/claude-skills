#!/usr/bin/env python3
"""diagrams.py — generate dark diagram sources from light ones, and render both, from .claude/diagrams.yaml.

    diagrams.py dark   [--config PATH]   # write every <name>-dark.<ext> source from its <name>-light.<ext>
    diagrams.py render [--config PATH]   # regenerate the dark sources, then render light and dark with render_command
    diagrams.py check  [--config PATH]   # exit 1 if a dark source is stale or a light source uses an unmapped colour

The config is a small YAML subset — top-level `key: value` lines and one `palette:` mapping of quoted colours:

    source_glob: docs/diagrams/*-light.mmd
    render_command: mmdc -i {in} -o {out}
    output_ext: svg
    palette:
      "#ffffff": "#0d1117"
      "#1f2328": "#e6edf3"

Colours are matched case-insensitively as #rgb or #rrggbb, and replaced in one pass, so a palette that swaps two
colours does not chain. A colour in a light source that the palette does not map is an error: the dark render would
carry a light-theme colour.

The last line of output is always one verdict: `diagrams: PASS ...` or `diagrams: FAIL ...`.
"""

import glob
import os
import re
import shlex
import subprocess
import sys

COLOUR = re.compile(r"#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{3})(?![0-9a-zA-Z])")


def load_config(path):
    cfg, palette, in_palette = {}, {}, False
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            if in_palette and line.startswith((" ", "\t")):
                m = re.match(r'\s+["\']?(#[0-9a-fA-F]{3,6})["\']?\s*:\s*["\']?(#[0-9a-fA-F]{3,6})["\']?\s*$', line)
                if not m:
                    raise ValueError("palette line not understood: %r" % line)
                palette[m.group(1).lower()] = m.group(2)
                continue
            in_palette = False
            key, _, value = line.partition(":")
            key, value = key.strip(), value.strip()
            if key == "palette" and not value:
                in_palette = True
                continue
            cfg[key] = value.strip("'\"")
    cfg["palette"] = palette
    for required in ("source_glob", "render_command"):
        if not cfg.get(required):
            raise ValueError("config has no %s" % required)
    if "-light." not in cfg["source_glob"] and "*" not in cfg["source_glob"]:
        raise ValueError("source_glob must match <name>-light.<ext> files")
    return cfg


def dark_path(light):
    head, tail = os.path.split(light)
    if "-light." not in tail:
        return None
    return os.path.join(head, tail.replace("-light.", "-dark.", 1))


def darken(text, palette):
    unmapped = sorted({c.lower() for c in COLOUR.findall(text)} - set(palette))
    return COLOUR.sub(lambda m: palette.get(m.group(0).lower(), m.group(0)), text), unmapped


def sources(root, cfg):
    return sorted(p for p in glob.glob(os.path.join(root, cfg["source_glob"]), recursive=True) if dark_path(p))


def main(argv):
    if not argv or argv[0] not in ("dark", "render", "check"):
        print(__doc__)
        return 2
    command, args = argv[0], argv[1:]
    root = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or os.getcwd()
    config = os.path.join(root, ".claude", "diagrams.yaml")
    if "--config" in args:
        config = args[args.index("--config") + 1]
    try:
        cfg = load_config(config)
    except (OSError, ValueError) as exc:
        print("diagrams: FAIL config: %s" % exc)
        return 1
    files = sources(root, cfg)
    if not files:
        print("diagrams: FAIL no light sources match %s" % cfg["source_glob"])
        return 1
    problems, written = [], 0
    for light in files:
        with open(light, encoding="utf-8") as fh:
            dark_text, unmapped = darken(fh.read(), cfg["palette"])
        rel = os.path.relpath(light, root)
        if unmapped:
            problems.append("%s: unmapped colour%s %s" % (rel, "" if len(unmapped) == 1 else "s", ", ".join(unmapped)))
            continue
        target = dark_path(light)
        current = open(target, encoding="utf-8").read() if os.path.exists(target) else None
        if command == "check":
            if current != dark_text:
                problems.append("%s: dark source is stale — run diagrams.py dark" % os.path.relpath(target, root))
            continue
        if current != dark_text:
            with open(target, "w", encoding="utf-8") as fh:
                fh.write(dark_text)
            written += 1
        if command == "render":
            ext = cfg.get("output_ext", "svg")
            for src in (light, target):
                out = os.path.splitext(src)[0] + "." + ext
                cmd = cfg["render_command"].replace("{in}", shlex.quote(src)).replace("{out}", shlex.quote(out))
                proc = subprocess.run(cmd, shell=True, cwd=root, capture_output=True, text=True)
                if proc.returncode != 0:
                    problems.append("%s: render exited %d: %s" % (os.path.relpath(src, root), proc.returncode,
                                                                   (proc.stderr or proc.stdout).strip()[-200:]))
    for line in problems:
        print("  " + line)
    if problems:
        print("diagrams: FAIL %s — %d problem%s over %d source%s" % (command, len(problems), "" if len(problems) == 1 else "s",
                                                                   len(files), "" if len(files) == 1 else "s"))
        return 1
    print("diagrams: PASS %s — %d source%s, %d dark source%s written" % (command, len(files), "" if len(files) == 1 else "s",
                                                                         written, "" if written == 1 else "s"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
