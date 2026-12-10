#!/usr/bin/env python3
"""Install the model tier policy into a repository.

Copies the rules file, pinned-model agents, hooks, and default config into <target>/.claude/, then merges the hook
wiring into <target>/.claude/settings.json without disturbing existing settings.

Idempotent: re-running updates the installer-owned files (the policy rule, hooks, agents) that actually changed and
reports `keep` for the rest, seeds the discipline rules and the operating-rules file only when absent — a repo copy that
differs is kept and the shipped version written beside it as .new — and leaves your config and any other hooks alone.
The config it seeds is minimal: the keys a repo is expected to set. Every other key takes the guard's built-in default,
so an upstream default change reaches the repo without an edit, and re-runs report the keys a config merely restates.

    python3 install.py --target /path/to/repo [--user] [--force] [--dry-run]

    --user   install agents and hooks under ~/.claude instead (applies to every repo)
    --force  reset .claude/model-tier-policy.json to shipped defaults (a .bak is written first); plain re-runs
             only add newly shipped keys and never touch values you set
"""

import argparse
import datetime
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# The plugin root carries the components that are not skill-private: agents and hooks sit beside the skill so the
# plugin loads them natively, and this installer sources them from there for repos that install by hand instead.
PLUGIN_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
AGENTS_SRC = os.path.join(PLUGIN_ROOT, "agents")
HOOKS_SRC = os.path.join(PLUGIN_ROOT, "hooks")

# (source relative to references/, destination relative to .claude/)
# Installer-owned: always brought up to the shipped version. The policy rule IS the policy, not a repo convention.
FILES = [
    ("rules/model-tier-policy.md", "rules/model-tier-policy.md"),
]
# Seeded: created when absent, then the repo's. A repo that re-homed a discipline rule — its own bar, its own branch
# scheme — must not have the edit silently reverted by a re-run; the shipped version lands beside it as <name>.md.new
# (not a .md, so Claude Code never loads it) and the plan output reports the drift. For each, the canonical copy lives
# in the repo-level rules/ catalog; these ship with the plugin so an installed plugin is self-contained. Keep each pair
# in sync (see CLAUDE.md).
SEEDED_RULES = [
    ("rules/build-discipline/worktree-builds.md", "rules/build-discipline/worktree-builds.md"),
    ("rules/coordination/coordination-artifacts.md", "rules/coordination/coordination-artifacts.md"),
    ("rules/coordination/state-discipline.md", "rules/coordination/state-discipline.md"),
    ("rules/coordination/multi-agent-hygiene.md", "rules/coordination/multi-agent-hygiene.md"),
]
# Seed for the operating-rules file — created only when the configured path has nothing, never updated: the file is the
# repo's own once it exists. Shipping a skeleton matters because an absent designated home is what invites briefs to
# restate their constants inline.
OPERATING_RULES_TEMPLATE = "agent-operating-rules.md"
# (source relative to HOOKS_SRC, destination relative to .claude/)
HOOK_FILES = [
    ("model_tier_guard.py", "hooks/model_tier_guard.py"),
    ("model_tier_context.py", "hooks/model_tier_context.py"),
    ("model_tier_receipt.py", "hooks/model_tier_receipt.py"),
    # The reminder hook is a loader; these fragments are the text it injects, resolved beside the script.
    ("context/premium.md", "hooks/context/premium.md"),
    ("context/premium-brief.md", "hooks/context/premium-brief.md"),
    ("context/orchestrator.md", "hooks/context/orchestrator.md"),
    ("context/orchestrator-brief.md", "hooks/context/orchestrator-brief.md"),
    ("context/worker.md", "hooks/context/worker.md"),
    ("context/worker-brief.md", "hooks/context/worker-brief.md"),
    ("context/disabled.md", "hooks/context/disabled.md"),
    ("context/pending.md", "hooks/context/pending.md"),
    ("context/compact.md", "hooks/context/compact.md"),
    ("context/compact-worker.md", "hooks/context/compact-worker.md"),
    ("context/clauses-orchestrator.md", "hooks/context/clauses-orchestrator.md"),
    ("context/clauses-premium.md", "hooks/context/clauses-premium.md"),
]
# The scripts whose presence in a settings.json hook command marks the entry as this policy's.
HOOK_SCRIPTS = ("model_tier_guard.py", "model_tier_context.py", "model_tier_receipt.py")
# (source relative to AGENTS_SRC, destination relative to .claude/)
AGENT_FILES = [
    ("build-analyst.md", "agents/build-analyst.md"),
    ("build-runner.md", "agents/build-runner.md"),
    ("code-reviewer.md", "agents/code-reviewer.md"),
    ("executor.md", "agents/executor.md"),
    ("orchestrator.md", "agents/orchestrator.md"),
    ("runner.md", "agents/runner.md"),
    ("scout.md", "agents/scout.md"),
    ("architect.md", "agents/architect.md"),
    ("senior-developer.md", "agents/senior-developer.md"),
    ("devils-advocate.md", "agents/devils-advocate.md"),
    ("git-steward.md", "agents/git-steward.md"),
]
CONFIG = ("model-tier-policy.json", "model-tier-policy.json")
# The keys the shipped config seeds. Everything else is read from the guard's DEFAULTS at run time, so a value that is
# not in the repo's file follows upstream. A config that copies every default pins each one at the version it was
# copied from — that is what the "restates a default" note below exists to surface.
SEEDED_CONFIG_KEYS = ("orchestrator_mode", "bar_command", "paths")
# Provenance stamp: which plugin version these installed files came from, so the skill can flag drift after a plugin
# update and offer a re-run. Deliberately a text file, not part of the user-owned config.
STAMP = "model-tier-policy.version"


def plugin_version():
    """The version from the plugin manifest this installer ships inside, or 'unversioned' for a bare checkout."""
    try:
        with open(os.path.join(PLUGIN_ROOT, ".claude-plugin", "plugin.json"), encoding="utf-8") as fh:
            return json.load(fh).get("version") or "unversioned"
    except Exception:
        return "unversioned"


def content_hash(root=None):
    """A short hash over the plugin's tracked content, so drift is detectable when the version number is not moving.

    A branch-pinned install makes every push a de facto release, but the version in the manifest only changes when
    someone bumps it — so two different contents can share a version, and a version compare reports "current" over a
    stale cache. Hashing relative path + bytes for every file under the plugin root gives the comparison the version
    number cannot: run with --print-hash in a plugin cache directory and in the source checkout, and different hashes
    mean different content, whatever the versions claim.
    """
    import hashlib

    root = root or PLUGIN_ROOT
    digest = hashlib.sha256()
    entries = []
    # The walk must stay lazy for the dirs mutation to prune traversal — sorted(os.walk(...)) would materialize
    # every directory before the loop runs, turning the prune into dead code. Determinism comes from sorting the
    # collected paths instead.
    for base, dirs, files in os.walk(root):
        # Prune what is not plugin content: bytecode caches, and the hidden directories the harness writes into an
        # installed cache — Claude Code marks a plugin in use with `.in_use/<pid>`, which differs per session. Hashing
        # that made the stamp's hash unreproducible against any live cache, so every comparison reported drift. The
        # manifest directory `.claude-plugin/` is content and stays in.
        dirs[:] = [d for d in dirs if d != "__pycache__" and (d == ".claude-plugin" or not d.startswith("."))]
        for name in files:
            if not name.endswith(".pyc"):
                entries.append(os.path.join(base, name))
    for path in sorted(entries):
        rel = os.path.relpath(path, root)
        digest.update(rel.encode("utf-8"))
        digest.update(b"\0")
        try:
            with open(path, "rb") as fh:
                digest.update(fh.read())
        except OSError:
            digest.update(b"<unreadable>")
        digest.update(b"\0")
    return digest.hexdigest()[:12]


def stamp_source():
    """Where this install came from, in terms a reader of the committed stamp can act on.

    Never a filesystem path: the stamp is meant to be committed, and an absolute path under one person's home is
    meaningless to everyone else and churns on every re-install. The marketplace name is derived from the plugin
    cache layout (~/.claude/plugins/cache/{marketplace}/{plugin}/{version}); anything else is a checkout.
    """
    parts = PLUGIN_ROOT.split(os.sep)
    try:
        cache_index = len(parts) - 1 - parts[::-1].index("cache")
        if parts[cache_index - 1] == "plugins" and cache_index + 1 < len(parts):
            return "%s marketplace" % parts[cache_index + 1]
    except ValueError:
        pass
    return "checkout"
# Pre-rename paths (relative to .claude/) still found in repos installed before the policy was named consistently.
LEGACY_CONFIG = "model-tiers.json"
LEGACY_RULE = "rules/model-tiers.md"


def read_stamp(path):
    """The stamp's identity lines — version, content hash, source — or None when there is no readable stamp."""
    try:
        with open(path, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    except Exception:
        return None
    stamp = {"version": None, "content": None, "source": None}
    for line in lines[:4]:
        if line.startswith("model-tier-policy "):
            stamp["version"] = line.split(None, 1)[1].strip()
        elif line.startswith("content:"):
            stamp["content"] = line.split(":", 1)[1].strip()
        elif line.startswith("source:"):
            stamp["source"] = line.split(":", 1)[1].strip()
    return stamp if stamp["version"] else None


def version_key(version):
    """Dotted versions compare numerically per segment; anything non-numeric sorts as 0 in its slot."""
    key = []
    for part in str(version or "").split("."):
        digits = "".join(ch for ch in part if ch.isdigit())
        key.append(int(digits) if digits else 0)
    return tuple(key)


def cache_complete(directory):
    """A cached version directory that can serve the policy: every hook script and the agent catalog present.

    Completeness, not existence — a killed upgrade leaves a half-written `<new>/` beside a complete `<old>/`, and a
    copy that predates a hook cannot serve the policy that names it: the receipt hook is as required as the guard.
    """
    try:
        agents = [n for n in os.listdir(os.path.join(directory, "agents")) if n.endswith(".md")]
    except OSError:
        agents = []
    return all(os.path.isfile(os.path.join(directory, "hooks", script)) for script in HOOK_SCRIPTS) and len(agents) >= 10


def install_records(config_dir, newest):
    """Every install record that points at a cached model-tier-policy version, with whether it lags the newest.

    Claude Code keeps one record per scope in installed_plugins.json, and updating one scope does not move another
    (#31): a cache can hold the current version while a project-scope record still pins the old one. The file's
    layout is not this installer's to know, so the walk is structural — any string value naming a version directory
    under `/model-tier-policy/` is a record, reported with the key path it sits at.
    """
    path = os.path.join(config_dir, "plugins", "installed_plugins.json")
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
    except Exception:
        data = {}  # absent or corrupt: no records to report, never a "stale" verdict from a parse error
    found = []

    def walk(node, trail):
        if isinstance(node, dict):
            for key, value in node.items():
                walk(value, trail + [str(key)])
        elif isinstance(node, list):
            for index, value in enumerate(node):
                walk(value, trail + [str(index)])
        elif isinstance(node, str) and "/model-tier-policy/" in node.replace(os.sep, "/"):
            after = node.replace(os.sep, "/").split("/model-tier-policy/", 1)[1]
            version = after.split("/", 1)[0]
            if version:
                found.append((".".join(trail), version))

    walk(data, [])
    return [(where, version, bool(newest) and version_key(version) < version_key(newest)) for where, version in found]


def cache_status(target):
    """Compare the repo's stamp against the plugin cache and report what a session-start hook needs to decide.

    Exit codes: 0 current (a complete cached copy at the stamp's version with the stamp's content, or newer);
    1 stale (the newest complete copy is older than the stamp, or the same version with different content — the
    branch-pinned failure); 2 missing (no complete copy at all); 3 unknown (no readable stamp to compare against —
    the cache state is still printed). Completeness is what is checked, never mere presence, and an install record
    that lags the newest complete copy is named: `claude plugin install` reports "already installed" over a record
    and cannot upgrade, `claude plugin update` can, and it moves one scope at a time.
    """
    stamp = read_stamp(os.path.join(target, ".claude", STAMP))
    source = (stamp or {}).get("source") or ""
    marketplace = source.split()[0] if source.endswith(" marketplace") else "claude-skills"
    config_dir = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    cache = os.path.join(config_dir, "plugins", "cache", marketplace, "model-tier-policy")

    if stamp:
        print("stamp: %s content %s (%s)" % (stamp["version"], stamp["content"] or "-", stamp["source"] or "-"))
    else:
        print("stamp: none readable at %s" % os.path.join(target, ".claude", STAMP))
    print("cache: %s" % cache)
    entries = []
    try:
        names = sorted(os.listdir(cache), key=version_key)
    except OSError:
        names = []
    for name in names:
        directory = os.path.join(cache, name)
        if not os.path.isdir(directory):
            continue
        complete = cache_complete(directory)
        digest = content_hash(directory) if complete else None
        entries.append((name, complete, digest))
        print("  %-10s %-10s %s" % (name, "complete" if complete else "INCOMPLETE", ("content %s" % digest) if digest else ""))
    complete_entries = [e for e in entries if e[1]]
    newest = max(complete_entries, key=lambda e: version_key(e[0])) if complete_entries else None
    print("newest complete: %s" % (newest[0] if newest else "none"))
    for where, version, lagging in install_records(config_dir, newest[0] if newest else None):
        print("record %s: %s%s" % (where, version, " — BEHIND the newest complete copy" if lagging else ""))

    if stamp is None:
        status, code = "unknown (no stamp to compare against)", 3
    elif newest is None:
        status, code = "missing (no complete cached copy)", 2
    elif version_key(newest[0]) > version_key(stamp["version"]):
        status, code = "current (cache ahead of the stamp — re-run the installer to move the stamp)", 0
    elif version_key(newest[0]) < version_key(stamp["version"]):
        status, code = "stale (newest complete copy %s is older than the stamp)" % newest[0], 1
    elif stamp["content"] and newest[2] != stamp["content"]:
        status, code = "stale (same version, different content — a branch-pinned cache behind the stamp)", 1
    else:
        status, code = "current", 0
    print("status: %s" % status)
    return code


def same_content(a, b):
    """True when two files have identical bytes; handles closed promptly rather than left to the collector."""
    with open(a, "rb") as fa, open(b, "rb") as fb:
        return fa.read() == fb.read()


def load_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except FileNotFoundError:
        return {}
    except ValueError as exc:
        sys.exit("error: %s is not valid JSON (%s) — fix or move it, then re-run." % (path, exc))


def hook_command(entry):
    return tuple(sorted(h.get("command", "") for h in entry.get("hooks", []) if isinstance(h, dict)))


def merge_hooks(settings, snippet):
    """Add snippet hook entries that aren't already present. Returns the number added."""
    added = 0
    hooks = settings.setdefault("hooks", {})
    for event, entries in snippet.get("hooks", {}).items():
        existing = hooks.setdefault(event, [])
        present = {hook_command(e) for e in existing if isinstance(e, dict)}
        for entry in entries:
            if hook_command(entry) not in present:
                existing.append(entry)
                added += 1
    return added


def strip_policy_hooks(settings):
    """Remove this policy's hook entries from settings, leaving everyone else's alone. Returns how many dropped."""
    removed = 0
    hooks = settings.get("hooks") or {}
    for event in list(hooks.keys()):
        entries = hooks[event]
        if not isinstance(entries, list):
            continue
        kept = []
        for entry in entries:
            commands = hook_command(entry if isinstance(entry, dict) else {})
            if any(script in c for c in commands for script in HOOK_SCRIPTS):
                removed += 1
            else:
                kept.append(entry)
        if kept:
            hooks[event] = kept
        else:
            del hooks[event]
    if not hooks and "hooks" in settings:
        del settings["hooks"]
    return removed


def policy_installed(root):
    """True when a settings.json under root already wires up any of our hooks."""
    settings = load_json(os.path.join(root, ".claude", "settings.json"))
    for entries in (settings.get("hooks") or {}).values():
        if not isinstance(entries, list):
            continue
        for entry in entries:
            for command in hook_command(entry if isinstance(entry, dict) else {}):
                if any(script in command for script in HOOK_SCRIPTS):
                    return True
    return False


def main():
    parser = argparse.ArgumentParser(description="Install the model tier policy.")
    parser.add_argument("--target", default=os.getcwd(), help="repository root (default: cwd)")
    parser.add_argument("--user", action="store_true", help="install into ~/.claude instead of the repo")
    parser.add_argument(
        "--force",
        action="store_true",
        help="reset model-tier-policy.json to shipped defaults, backing the old file up first — without this, "
        "re-runs only add newly shipped keys and never touch values you set",
    )
    parser.add_argument("--dry-run", action="store_true", help="report what would change without writing")
    parser.add_argument(
        "--print-hash",
        action="store_true",
        help="print this plugin directory's version and content hash, then exit — run it in an installed cache and "
        "in a checkout to tell whether a branch-pinned install drifted at an unchanged version",
    )
    parser.add_argument(
        "--files-only",
        action="store_true",
        help="install only the pieces the plugin cannot serve (rules, config, stamp) and remove any hook/agent "
        "copies from an earlier full install — the default when running from an installed plugin",
    )
    parser.add_argument("--full", action="store_true", help="copy hooks and agents even when running from a plugin")
    parser.add_argument(
        "--cache-status",
        action="store_true",
        help="compare the target's stamp against every cached plugin version and the install records, then exit "
        "0 current / 1 stale / 2 missing / 3 no stamp — what a session-start hook gates on",
    )
    args = parser.parse_args()

    if args.print_hash:
        print("model-tier-policy %s content %s" % (plugin_version(), content_hash()))
        return

    if args.cache_status:
        sys.exit(cache_status(os.path.abspath(args.target)))

    # Local copies do not defer to the plugin: a project-scope agent file shadows the plugin's on a name collision,
    # and a doubled reminder hook injects whichever copy fires first. So when this installer runs from inside an
    # installed plugin, the plugin is serving the hooks and agents already, and the right install is files-only —
    # plus removing any copies an earlier hand-install left to go stale.
    in_plugin_cache = (os.sep + os.path.join("plugins", "cache") + os.sep) in PLUGIN_ROOT
    files_only = args.files_only or (in_plugin_cache and not args.full)

    root = os.path.expanduser("~") if args.user else os.path.abspath(args.target)
    if not os.path.isdir(root):
        sys.exit("error: %s is not a directory" % root)
    claude = os.path.join(root, ".claude")
    # Deprecation lines carry no indent: an indented line is a file-action line in this installer's report.
    print("note: model-tier-policy is deprecated (1.10.0) and receives no further features.")
    print("note: Claude projects coordinate work across threads natively, and subagent model pinning covers the")
    print("note: tier split without hooks. This install still works; the skill's Deprecation section lists what")
    print("note: to use instead.\n")

    other = os.path.abspath(args.target) if args.user else os.path.expanduser("~")
    if os.path.normpath(other) != os.path.normpath(root) and policy_installed(other):
        print(
            "warning: the policy is already installed at %s.\n"
            "         Installing at both scopes runs two copies of each hook per event. The hooks de-duplicate, so\n"
            "         the read budget and reminder cadence stay correct, but the second copy is wasted work — and\n"
            "         two configs means edits to one silently do nothing. Pick one scope and remove the other.\n"
            % os.path.join(other, ".claude")
        )

    if not os.path.isdir(AGENTS_SRC) or not os.path.isdir(HOOKS_SRC):
        sys.exit(
            "error: agent or hook sources not found under %s — run install.py from a full model-tier-policy "
            "plugin directory (the skill directory alone does not carry the agents and hooks)" % PLUGIN_ROOT
        )
    # The guard's DEFAULTS are the one source for every config value the shipped file does not seed: the notes below
    # compare the repo's config against them, never against a second copy that could drift.
    sys.path.insert(0, HOOKS_SRC)
    from model_tier_guard import DEFAULTS as GUARD_DEFAULTS

    # Migrate installs that predate the consistent model-tier-policy naming: the config is renamed so its contents
    # survive, and the superseded rules file is removed so both copies don't load into every session.
    migrations = []
    legacy_config = os.path.join(claude, LEGACY_CONFIG)
    if os.path.exists(legacy_config) and not os.path.exists(os.path.join(claude, CONFIG[1])):
        migrations.append(("rename", legacy_config, os.path.join(claude, CONFIG[1])))
    legacy_rule = os.path.join(claude, LEGACY_RULE)
    if os.path.exists(legacy_rule):
        migrations.append(("remove", legacy_rule, "superseded by the model-tier-policy name"))

    # The config's location decides which models block applies, and the models block decides what an agent copy's
    # content will be — so both are resolved before the plan compares sources against what is installed.
    config_src = os.path.join(HERE, CONFIG[0])
    config_dest = os.path.join(claude, CONFIG[1])
    shipped_cfg = load_json(config_src)
    rename_pending = any(v == "rename" and n == config_dest for v, _o, n in migrations)
    existing_cfg_path = config_dest if os.path.exists(config_dest) else (legacy_config if rename_pending else None)
    # Hand-installed agent copies get the configured model baked into their frontmatter pin: a local copy shadows
    # the plugin's, so this is the one place a repo's override reaches an agent that is spawned without a model.
    models_cfg = dict(GUARD_DEFAULTS["models"])
    if existing_cfg_path is not None and not args.force:
        user_models = load_json(existing_cfg_path).get("models")
        if isinstance(user_models, dict):
            models_cfg.update({k: v for k, v in user_models.items() if isinstance(v, str) and v})

    def rendered(src_path, dest_path):
        """The bytes the installer would write at dest_path: the source, with an agent copy's model pin swapped for the
        configured one. Comparing against this — not the raw source — is what lets a copy carrying a configured model
        report `keep`; against the source it could only ever read `update`."""
        role = os.path.splitext(os.path.basename(dest_path))[0]
        configured = models_cfg.get(role) if os.path.basename(os.path.dirname(dest_path)) == "agents" else None
        # A configured value goes into YAML frontmatter verbatim, so it must be a plain token — anything else would
        # break the definition's frontmatter silently (Claude Code drops all fields on a parse error).
        if configured and not re.match(r"^[A-Za-z0-9._-]+$", configured):
            print("warning: models.%s = %r is not a plain model id; the shipped pin is kept" % (role, configured))
            configured = None
        with open(src_path, "rb") as fh:
            data = fh.read()
        if configured:
            data = re.sub(rb"^(model:\s*).*$", (r"\g<1>%s" % configured).encode("utf-8"), data, count=1, flags=re.MULTILINE)
        return data

    plan = []
    sources = [(os.path.join(HERE, src), dest) for src, dest in FILES]
    if files_only:
        # The plugin serves hooks and agents; copies left from an earlier full install would shadow it, so they go.
        for _src, dest in HOOK_FILES + AGENT_FILES:
            stale = os.path.join(claude, dest)
            if os.path.exists(stale):
                migrations.append(("remove", stale, "the plugin serves this now"))
    else:
        sources += [(os.path.join(HOOKS_SRC, src), dest) for src, dest in HOOK_FILES]
        sources += [(os.path.join(AGENTS_SRC, src), dest) for src, dest in AGENT_FILES]
    for src_path, dest in sources:
        dest_path = os.path.join(claude, dest)
        if not os.path.exists(src_path):
            sys.exit("error: missing source file %s" % src_path)
        if not os.path.exists(dest_path):
            verb = "create"
        else:
            with open(dest_path, "rb") as fh:
                installed = fh.read()
            # Byte-identical to what would be written, so the plan line reports no drift instead of a rewrite.
            verb = "keep" if installed == rendered(src_path, dest_path) else "update"
        plan.append((verb, dest_path, src_path))
    for src, dest in SEEDED_RULES:
        src_path = os.path.join(HERE, src)
        dest_path = os.path.join(claude, dest)
        if not os.path.exists(src_path):
            sys.exit("error: missing source file %s" % src_path)
        if not os.path.exists(dest_path):
            plan.append(("create", dest_path, src_path))
        elif same_content(src_path, dest_path):
            plan.append(("keep", dest_path, src_path))
            if os.path.exists(dest_path + ".new"):
                migrations.append(("remove", dest_path + ".new", "repo copy matches shipped again"))
        else:
            plan.append(("drift", dest_path, src_path))

    # The config is the user's file, not ours: re-runs only ADD newly shipped keys (so a repo picks up e.g. a new
    # bar_command default without losing the values it set), and --force — the full reset — backs the file up and
    # says which local values it is discarding. A silent reset of repo-specific config is how a trial site lost its
    # bar command to a habitual --force.
    stale_members = {}
    restated = []
    restated_models = []
    if existing_cfg_path is None:
        config_action = "create"
        config_note = ""
    elif args.force:
        user_cfg = load_json(existing_cfg_path)
        overridden = sorted(k for k in user_cfg if user_cfg[k] != shipped_cfg.get(k, object()))
        config_action = "reset"
        config_note = " (backup: %s.bak%s)" % (
            os.path.basename(config_dest),
            "; discarding local: " + ", ".join(overridden) if overridden else "",
        )
    else:
        user_cfg = load_json(existing_cfg_path)
        new_keys = [k for k in shipped_cfg if k not in user_cfg]
        config_action = "merge" if new_keys else "keep"
        config_note = " (new key%s: %s)" % ("" if len(new_keys) == 1 else "s", ", ".join(new_keys)) if new_keys else ""
        # List values are the user's whole and entire once set: silently re-adding a member they removed would be the
        # --force lesson again. But a shipped member they simply never received (added after their install) looks
        # identical, so the skipped members are reported — the user decides which case each one is.
        for key in GUARD_DEFAULTS:
            if isinstance(GUARD_DEFAULTS[key], list) and isinstance(user_cfg.get(key), list):
                missing = [m for m in GUARD_DEFAULTS[key] if m not in user_cfg[key]]
                if missing:
                    stale_members[key] = missing
        # A key whose value is exactly the guard's default is not a setting, it is a pin: the guard would read the same
        # value with the key absent, and with the key present an upstream change to that default never reaches this
        # repo. Reported, never removed — the file is the user's — so the repo can decide to inherit.
        restated = sorted(
            key
            for key in user_cfg
            if key not in SEEDED_CONFIG_KEYS and key in GUARD_DEFAULTS and user_cfg[key] == GUARD_DEFAULTS[key]
        )
        if "models" not in restated and isinstance(user_cfg.get("models"), dict):
            restated_models = sorted(
                role for role, pin in user_cfg["models"].items() if GUARD_DEFAULTS["models"].get(role) == pin
            )

    settings_path = os.path.join(claude, "settings.json")
    settings = load_json(settings_path)
    settings_changed = 0
    if files_only:
        settings_changed = strip_policy_hooks(settings)
        settings_note = "%d hook entr%s removed — the plugin wires its own" % (
            settings_changed,
            "y" if settings_changed == 1 else "ies",
        )
    else:
        snippet = load_json(os.path.join(HERE, "settings-snippet.json"))
        if args.user:
            # A user-level install lives outside any one project, so $CLAUDE_PROJECT_DIR would point at the wrong tree.
            snippet = json.loads(json.dumps(snippet).replace("$CLAUDE_PROJECT_DIR", "$HOME"))
        settings_changed = merge_hooks(settings, snippet)
        settings_note = "%d hook entr%s added" % (settings_changed, "y" if settings_changed == 1 else "ies")

    if files_only:
        print(
            "files-only install%s: the plugin serves the skill, agents, and hooks; laying down rules, config, "
            "and the version stamp." % (" (running from an installed plugin)" if in_plugin_cache else "")
        )
    for verb, old, new in migrations:
        if verb == "rename":
            print("  %-6s %s -> %s" % (verb, old, os.path.basename(new)))
        else:
            print("  %-6s %s (%s)" % (verb, old, new))
    # The operating-rules seed goes wherever the repo's config points paths.operating_rules; a config the installer is
    # about to create or reset means the shipped default applies.
    paths_cfg = dict(GUARD_DEFAULTS["paths"])
    if existing_cfg_path is not None and not args.force:
        user_paths = load_json(existing_cfg_path).get("paths")
        if isinstance(user_paths, dict):
            paths_cfg.update({k: v for k, v in user_paths.items() if isinstance(v, str) and v})
    op_rules_src = os.path.join(HERE, OPERATING_RULES_TEMPLATE)
    op_rules_dest = os.path.join(root, paths_cfg.get("operating_rules") or ".claude/agent-operating-rules.md")
    op_rules_create = os.path.exists(op_rules_src) and not os.path.exists(op_rules_dest)

    # A configured path that does not exist is the guard's quietest failure: writes to the configured location are
    # allowed and writes to where the files actually live are denied, which reads as a broken hook. Only customized
    # values are checked — a default .claude/plans that does not exist yet is the normal state before the first plan.
    shipped_paths = GUARD_DEFAULTS["paths"]
    path_warnings = []
    for key, value in sorted(paths_cfg.items()):
        if not isinstance(value, str) or value == shipped_paths.get(key):
            continue
        located = os.path.join(root, value)
        probe = located if key in ("plans", "decisions", "reviews") else os.path.dirname(located)
        if not os.path.isdir(probe):
            path_warnings.append(
                "warning: paths.%s = %s names a directory that does not exist under %s.\n"
                "         The guard will allow writes there and deny them wherever the files actually live — which\n"
                "         reads as a broken hook. Create the directory or fix the path." % (key, value, root)
            )

    for warning in path_warnings:
        print(warning)
    for verb, dest_path, _src in plan:
        note = ""
        if verb == "drift":
            note = " (repo copy differs from shipped and is kept; shipped version written to %s.new)" % os.path.basename(
                dest_path
            )
        elif verb == "keep":
            seeded = any(dest_path == os.path.join(claude, dest) for _src, dest in SEEDED_RULES)
            note = " (seeded rule, matches shipped)" if seeded else " (matches shipped)"
        print("  %-6s %s%s" % (verb, dest_path, note))
    print("  %-6s %s%s" % (config_action, config_dest, config_note))
    for key, members in sorted(stale_members.items()):
        print(
            "  note   %s: shipped member%s not in your list (left alone — add if wanted): %s"
            % (key, "" if len(members) == 1 else "s", ", ".join(str(m) for m in members))
        )
    if restated:
        print(
            "  note   restates the shipped default%s (drop to inherit upstream changes): %s"
            % ("" if len(restated) == 1 else "s", ", ".join(restated))
        )
    if restated_models:
        print(
            "  note   models: shipped pin%s restated (drop to inherit upstream changes): %s"
            % ("" if len(restated_models) == 1 else "s", ", ".join(restated_models))
        )
    print("  %-6s %s (operating-rules seed%s)" % ("create" if op_rules_create else "keep", op_rules_dest,
                                                  "" if op_rules_create else " — yours once it exists"))
    stamp_path = os.path.join(claude, STAMP)
    # The stamp's first three lines are its identity; `installed:` is only the installing clock. Rewriting an unchanged
    # stamp churned that line on every re-run, which made a no-op install look like a change in the diff.
    stamp_identity = "model-tier-policy %s\ncontent: %s\nsource: %s\n" % (plugin_version(), content_hash(), stamp_source())
    try:
        with open(stamp_path, encoding="utf-8") as fh:
            stamp_action = "keep" if "".join(fh.readlines()[:3]) == stamp_identity else "update"
    except OSError:
        stamp_action = "create"
    print("  %-6s %s (%s)" % (stamp_action, stamp_path, plugin_version()))
    print("  %-6s %s (%s)" % ("merge", settings_path, settings_note))

    if args.dry_run:
        print("\ndry run — nothing written")
        return

    for verb, old, new in migrations:
        if verb == "rename":
            os.replace(old, new)
        else:
            os.remove(old)
    if files_only:
        for leftover in ("hooks/context", "hooks", "agents"):
            try:
                os.rmdir(os.path.join(claude, leftover))  # only if empty — a dir with anyone else's files stays
            except OSError:
                pass

    for verb, dest_path, src_path in plan:
        if verb == "drift":
            shutil.copyfile(src_path, dest_path + ".new")
            continue
        if verb != "keep":
            os.makedirs(os.path.dirname(dest_path), exist_ok=True)
            with open(dest_path, "wb") as fh:
                fh.write(rendered(src_path, dest_path))
        # A kept hook is still made executable: `keep` skips the write, not the mode, or a copy that lost its exec
        # bit would stay broken for as long as its content matched.
        if dest_path.endswith(".py"):
            os.chmod(dest_path, 0o755)

    os.makedirs(claude, exist_ok=True)
    if config_action == "create":
        shutil.copyfile(config_src, config_dest)
    elif config_action == "merge":
        merged = load_json(config_dest)  # the migration has run, so the user's file is at its current path now
        for key, value in shipped_cfg.items():
            if key not in merged:
                merged[key] = value
        with open(config_dest, "w", encoding="utf-8") as fh:
            json.dump(merged, fh, indent=2)
            fh.write("\n")
    elif config_action == "reset":
        shutil.copyfile(config_dest, config_dest + ".bak")
        shutil.copyfile(config_src, config_dest)

    if op_rules_create:
        os.makedirs(os.path.dirname(op_rules_dest) or ".", exist_ok=True)
        shutil.copyfile(op_rules_src, op_rules_dest)

    os.makedirs(claude, exist_ok=True)
    if stamp_action != "keep":
        with open(stamp_path, "w", encoding="utf-8") as fh:
            fh.write(
                stamp_identity
                + "installed: %s\n" % datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
            )

    if settings_changed:
        os.makedirs(claude, exist_ok=True)
        with open(settings_path, "w", encoding="utf-8") as fh:
            json.dump(settings, fh, indent=2)
            fh.write("\n")

    if files_only:
        print(
            "\nInstalled the file-shaped pieces; the plugin serves the skill, agents, and hooks live, so those never\n"
            "drift. Re-run this after a plugin update to bring the rules file and config up to the new version.\n"
            "Disable at any time with MODEL_TIER_POLICY=off or \"enabled\": false in .claude/model-tier-policy.json."
        )
    else:
        print(
            "\nInstalled. No session restart needed — the hooks are live on the next tool call, so a premium session "
            "will\nbe denied its next edit or build immediately. Accept the workspace trust prompt if asked.\n"
            "The rules file loads at your next session start; until then the reminder hook carries the same policy, "
            "so\nnothing is unenforced in the meantime.\n"
            "Verify: ask the premium tier to run a build — it should be denied with the delegation to use instead.\n"
            "Disable at any time with MODEL_TIER_POLICY=off or \"enabled\": false in .claude/model-tier-policy.json."
        )


if __name__ == "__main__":
    main()
