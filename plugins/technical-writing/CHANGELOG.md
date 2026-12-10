# technical-writing — version history

Newest first. Each release entry names the pull request that merged it. **Outstanding** collects what is known and not
yet done.

## Outstanding

- `doc-tokens.sh` hard-codes two project-shaped token classes, `REQ-<AREA>-<n>` identifiers and `<!-- count:... -->`
  markers. They are inert where unused; making the identifier pattern configurable is not done (#45).
- `doc-tokens-selftest.sh` is not run by this repository's pre-commit hook; it is run by hand when the script changes.
- The skill's `source:` names this repository. The attribution of the original text it was contributed from was left to
  be recorded when #19 landed and has not been (#21).

## 1.2.1 — 2026-12-10 — [#54](https://github.com/BinaryInfinityDev/claude-skills/pull/54)

- **Changed:** the Trigger phrases section is removed from each skill body, and any phrase or caution it alone carried
  is folded into the skill's `description` (#53). A body loads only after the skill is chosen, so phrases there could
  not help choose it.

## 1.2.0 — 2026-12-05 — [#49](https://github.com/BinaryInfinityDev/claude-skills/pull/49)

- **Added:** `diagram-pipeline` — `diagrams.py` generates each `<name>-dark` source from its `<name>-light` source
  through a configured palette map (one pass, so swaps do not chain; an unmapped colour fails), renders both with the
  repository's configured command, and has a `check` mode for CI. The render tool is configured, never bundled (#45).

## 1.1.1 — 2026-12-05 — [#46](https://github.com/BinaryInfinityDev/claude-skills/pull/46)

From the review of #46; 1.1.0 was consumed on the branch and never merged as such.

- **Fixed:** `doc-tokens.sh` counts a bold span written with `__` as well as with `**`. A rewrite that removed an
  underscore-delimited bold claim previously compared as "no token fell". An underscore run inside a word opens no span.

## 1.1.0 — 2026-11-28 — [#46](https://github.com/BinaryInfinityDev/claude-skills/pull/46)

- **Added:** `technical-reference-prose` — a writing standard for authored markdown: three style rules (no ambiguous
  pronoun for a technical entity, every section and step names its subject, complete sentences), six structural
  thresholds with the four conversions that apply them, and a lossless method for rewriting existing text. Carried over
  from a repository that wrote and used it ([#45](https://github.com/BinaryInfinityDev/claude-skills/issues/45)).
- **Added:** `references/doc-tokens.sh`, the standard's token check and advisory check, with its selftest. `compare`
  exits 1 when any code span, link target, number, identifier, bold span, fenced line or modal word became rarer in a
  rewrite. Changed from the original in one respect: the script resolves the repository from the current directory and
  the thresholds from its own directory, because an installed plugin does not live inside the repository it checks.

## 1.0.2 — 2026-09-12 — [#35](https://github.com/BinaryInfinityDev/claude-skills/pull/35)

- **Added:** this version history ([#34](https://github.com/BinaryInfinityDev/claude-skills/issues/34)), and the
  README's plugin table now links it. Nothing else changed: the pre-commit hook treats every file under the plugin as
  content, so adding the file took a patch bump, and the review round that reworded it took another — 1.0.1 was consumed
  on the branch.

## 1.0.0 — 2026-09-02 — [#21](https://github.com/BinaryInfinityDev/claude-skills/pull/21)

- **Added:** `write-in-simplified-technical-english` — ASD-STE100 Simplified Technical English for responses and
  documentation, as contributed in #19. Its description ships as a folded block scalar: the text carries a mid-sentence
  `: `, which in a plain multi-line YAML scalar silently drops the whole frontmatter.
