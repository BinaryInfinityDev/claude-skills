---
name: diagram-pipeline
description:
  Generate dark-theme diagram sources from light ones through a configured palette map, and render both with the
  repository's own render command — the tooling half of the text-canonical-diagrams rule. Use when the user says "render
  the diagrams", "add a dark version", "set up diagram rendering", or invokes /diagram-pipeline.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/technical-writing/skills/diagram-pipeline/SKILL.md
---

# Diagram Pipeline

Each diagram has one hand-written source, its light variant. The dark variant's source is **generated** from it by
mapping colours through a palette, never edited by hand. Both are rendered with the repository's configured command. The
render tool is not bundled: Mermaid, PlantUML, D2, and Graphviz each have their own, and the repository already chose
one.

`references/diagrams.py` does the work; `references/diagrams-selftest.sh` covers it.

---

## Configuration

`.claude/diagrams.yaml`:

```yaml
source_glob: docs/diagrams/*-light.mmd
render_command: mmdc -i {in} -o {out}
output_ext: svg
palette:
  "#ffffff": "#0d1117"
  "#1f2328": "#e6edf3"
  "#0969da": "#4493f8"
```

| Key              | Meaning                                                                                         |
| ---------------- | ----------------------------------------------------------------------------------------------- |
| `source_glob`    | Light sources, relative to the repository root; each is named `<name>-light.<ext>`              |
| `render_command` | Run once per source from the repository root; `{in}` and `{out}` are replaced with quoted paths |
| `output_ext`     | Extension of the rendered files (default `svg`)                                                 |
| `palette`        | Light colour → dark colour, as `#rgb` or `#rrggbb`, matched case-insensitively                  |

The file is a small YAML subset: top-level `key: value` lines and one `palette:` mapping. Keep it to that.

**Config file headers.** A `.claude/diagrams.yaml` that cites `~/.claude/skills/...` predates plugin installs: the skill
is `/technical-writing:diagram-pipeline`, and its source is the `source:` URL in this file's frontmatter.

---

## Setting it up

1. Copy `references/diagrams.py` to `scripts/diagrams.py` in the repository, and the selftest beside it.
2. Write `.claude/diagrams.yaml`. Map **every** colour the light sources use: an unmapped colour fails the run, because
   the dark render would carry a light-theme colour.
3. Add the dark sources to `.gitignore` (`*-dark.mmd`, or the extension in use), or mark them generated in
   `.gitattributes` if the site build needs them committed. Commit both renders.
4. Add `python3 scripts/diagrams.py check` to CI, beside the generated-artifact drift guard.

## Running it

```bash
python3 scripts/diagrams.py dark     # regenerate dark sources only
python3 scripts/diagrams.py render   # regenerate dark sources, then render light and dark
python3 scripts/diagrams.py check    # fail if a dark source is stale or a colour is unmapped
```

The last line is always one verdict: `diagrams: PASS …` or `diagrams: FAIL …`. Read it; do not infer success from the
absence of an error.

## Changing a diagram

Follow the text-canonical-diagrams rule: change the text representation in the document, then the light source, then run
`render`, and commit the text, the source, and both renders together. Never edit a dark source; the next run overwrites
it.

## Trigger phrases

- "render the diagrams" / "regenerate the dark diagrams"
- "add a dark version of this diagram"
- "set up diagram rendering"
- "/diagram-pipeline"
