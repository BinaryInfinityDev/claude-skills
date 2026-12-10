# Claude Skills

A collection of reusable [Claude Code](https://docs.anthropic.com/en/docs/claude-code) skills for git workflows,
artifact management, and decision recording — published as a **plugin marketplace**, so installs get real updates
instead of copy-and-forget.

## Installing from the marketplace — the recommended path

```
/plugin marketplace add BinaryInfinityDev/claude-skills
/plugin install git-workflow@claude-skills
```

| Plugin               | Version                                          | Contents                                                                                                            |
| -------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------- |
| `model-tier-policy`  | [1.10.1](plugins/model-tier-policy/CHANGELOG.md) | **Deprecated.** The tier-policy skill, eleven pinned-model agents, and the three hooks                              |
| `git-workflow`       | [1.1.2](plugins/git-workflow/CHANGELOG.md)       | `start-session`, `end-session`, `stale-branch-sweep`                                                                |
| `project-management` | [1.3.0](plugins/project-management/CHANGELOG.md) | `ingest-artifact`, `record-decision`, `write-proposal`, `update-tasks`, `gather-todos`, `open-tasks`, `groom-issue` |
| `time-tracking`      | [1.0.6](plugins/time-tracking/CHANGELOG.md)      | `session-timelog`, `time-report`                                                                                    |
| `technical-writing`  | [1.2.1](plugins/technical-writing/CHANGELOG.md)  | `write-in-simplified-technical-english`, `technical-reference-prose`, `diagram-pipeline`                            |
| `verification`       | [1.0.2](plugins/verification/CHANGELOG.md)       | `verify-bar`                                                                                                        |
| `attention-notify`   | [1.0.2](plugins/attention-notify/CHANGELOG.md)   | `Notification` and `Stop` hooks, and the `attention-notify` config skill                                            |
| `usage-window`       | [1.0.1](plugins/usage-window/CHANGELOG.md)       | `usage-window`                                                                                                      |
| `stacked-prs`        | [1.3.0](plugins/stacked-prs/CHANGELOG.md)        | `stacked-prs`, `stacked-ci`, `stacked-doctor`                                                                       |

Each version above links to that plugin's history — what every release added, and what is still outstanding. Installed
plugins are versioned (`plugin.json` semver) and update through the marketplace: third-party marketplaces do not
auto-update by default, so either toggle auto-update for `claude-skills` in `/plugin` → Marketplaces or pull updates
with `claude plugin marketplace update claude-skills`. Plugin skills are invoked as `/plugin-name:skill-name` (e.g.
`/git-workflow:start-session`).

One deliberate exception: **rules** (always-loaded instruction files) have no plugin component, so they still install by
copy or symlink as documented below — and `model-tier-policy`'s per-repo rules file and config are laid down by its
bundled installer, which stamps the plugin version so the skill can flag drift after an update. Run from the installed
plugin, the installer lays down only those pieces and clears any hook or agent copies an earlier hand install left —
local copies shadow the plugin rather than defer to it, so removing them is what keeps updates live. Everything else a
plugin carries — skills, agents, hooks, the hooks' injected wording — then updates with the plugin, nothing to re-run.

Copying files by hand still works everywhere and is documented per section below; it just has no update channel beyond
`git pull` and re-copy.

## Which one, when

The moment that calls for each skill and rule. Rules load on their own once installed; this column says when each one
does its work.

| The moment                                                 | Reach for                                            |
| ---------------------------------------------------------- | ---------------------------------------------------- |
| Starting a focused unit of work                            | `start-session`                                      |
| Wrapping up a session branch                               | `end-session` (`merge_mode: pr` where PRs merge)     |
| Old branches pile up on the remote                         | `stale-branch-sweep`                                 |
| Raw data arrives that the project should keep              | `ingest-artifact`                                    |
| A design choice is made                                    | `record-decision`                                    |
| A question waits on something before it can be decided     | `record-decision` — open-decision register           |
| An incident needs explaining                               | `record-decision` — process investigation            |
| Research is ready for review but is not yet a decision     | `write-proposal`                                     |
| A task changes status                                      | `update-tasks`                                       |
| The work waits on something from someone else              | `open-tasks`                                         |
| Asking what is open across several repositories            | `gather-todos`                                       |
| An issue is too vague to pick up                           | `groom-issue`                                        |
| Asking whether the change is green                         | `verify-bar`; the verdict-lines rule                 |
| Adding or changing a diagram                               | `diagram-pipeline`; the text-canonical-diagrams rule |
| Writing technical reference prose                          | `technical-reference-prose`                          |
| Writing for readers who need unambiguous English           | `write-in-simplified-technical-english`              |
| Stepping away while a session runs                         | `attention-notify`                                   |
| Asking how much of the usage window is left                | `usage-window`                                       |
| Recording time spent                                       | `session-timelog`, then `time-report`                |
| Reading a comment on an issue or pull request              | the quick-reply rule                                 |
| Picking up an issue, or writing a PR that mentions one     | the issue-workflow rule                              |
| About to merge anything                                    | the owner-merges rule                                |
| Changing a device, sync folder, or other store outside git | the sync-safety rule                                 |
| Writing a git hook or its selftest                         | the hook-hygiene rule                                |
| Committing a generated file                                | the generated-artifact-drift rule                    |
| Shipping a change that makes a document stale              | the docs-in-sync rule                                |

After a compaction, load a long-procedure skill again before its next step: the summary keeps the goal, not the
procedure. The long-procedure skills say so in their first line.

## Skills

### Git Workflow

| Skill                                                                         | Description                                                               |
| ----------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| [start-session](plugins/git-workflow/skills/start-session/SKILL.md)           | Start or resume a git session branch                                      |
| [end-session](plugins/git-workflow/skills/end-session/SKILL.md)               | Finalize a session branch — summary, finalize hook, merge                 |
| [stale-branch-sweep](plugins/git-workflow/skills/stale-branch-sweep/SKILL.md) | Prove which remote branches are merged, then delete only an approved list |
| [arda-end-session](skills/arda-end-session/SKILL.md)                          | Project-specific session finalization for Arda Net                        |

### Stacked Pull Requests

| Skill                                                                | Description                                                                       |
| -------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| [stacked-prs](plugins/stacked-prs/skills/stacked-prs/SKILL.md)       | Build, restack, and merge a GitHub PR stack one merge commit per PR, bottom first |
| [stacked-ci](plugins/stacked-prs/skills/stacked-ci/SKILL.md)         | Actions CI that skips a suite when an identical tree already passed it            |
| [stacked-doctor](plugins/stacked-prs/skills/stacked-doctor/SKILL.md) | Check a repository's settings for stacked PRs, and fix what an API call can       |

The two work together: GitHub's server-side cascading rebase moves each remaining branch onto the merge commit of the PR
below, which keeps its tree, and `stacked-ci` reuses that tree's green result instead of re-running it. Merging several
stacked PRs at once with merge commits lands them under one merge commit, so `stacked-prs` merges the lowest unmerged PR
alone, then the next.

### Project Management

| Skill                                                                         | Description                                                                                        |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| [ingest-artifact](plugins/project-management/skills/ingest-artifact/SKILL.md) | Ingest raw data into a project's artifact store                                                    |
| [record-decision](plugins/project-management/skills/record-decision/SKILL.md) | Record a numbered decision; open-decision register; investigations                                 |
| [write-proposal](plugins/project-management/skills/write-proposal/SKILL.md)   | Research that is not yet a decision — banner, findings, design, validation plan, "if accepted"     |
| [update-tasks](plugins/project-management/skills/update-tasks/SKILL.md)       | Status table per phase, blockers and decision links in notes, completion mirrored to a checklist   |
| [gather-todos](plugins/project-management/skills/gather-todos/SKILL.md)       | Open TODO.md items across repositories in a read-only digest, with a repo registry                 |
| [open-tasks](plugins/project-management/skills/open-tasks/SKILL.md)           | A transient queue of things awaited from someone else, deleted on arrival                          |
| [groom-issue](plugins/project-management/skills/groom-issue/SKILL.md)         | Type, labels, goal / scope / acceptance criteria, and status — rewriting only an uncommented issue |

### Time Tracking

| Skill                                                                    | Description                                                               |
| ------------------------------------------------------------------------ | ------------------------------------------------------------------------- |
| [session-timelog](plugins/time-tracking/skills/session-timelog/SKILL.md) | Record a session's own usage as a content-free timeline (tracking branch) |
| [time-report](plugins/time-tracking/skills/time-report/SKILL.md)         | Build a time report + timesheet from timelines, commits, and PRs/issues   |

The two work as a pipeline: sessions drop `{timestamp, type, sessionId}` timelines onto a dedicated tracking branch
(never via a PR, never the raw transcript), and `time-report` pools them with git/GitHub history into a report and a
per-day timesheet — on demand, at sprint review, or on a schedule. Once a report merges, the consumed timelines can be
folded into a consolidated CSV and the tracking branch cleared.

### Model Budget

> **Deprecated.** `model-tier-policy` keeps working for existing installs and gets no new features. Claude projects
> coordinate work across threads natively, and a `model:` line in an agent file pins a role's tier without hooks. The
> rules it relied on stand alone in the rule catalog below, and its agent files can be copied one at a time. The skill's
> Deprecation section says how to remove it.

| Skill                                                                            | Description                                                                                             |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| [model-tier-policy](plugins/model-tier-policy/skills/model-tier-policy/SKILL.md) | An Opus 5 orchestrator coordinates; Fable 5 plans and reviews; Opus 5 / Sonnet 5 do the procedural work |

Eight roles, each pinned to a model (the shipped defaults — a repo overrides them per role in its `models` config):
`orchestrator` (Opus 5) holds the session's main loop in the recommended topology and coordinates — tickets, plans,
dispatch, never implementation; `architect` (Fable 5) frames and decides; `senior-developer` (Fable 5) implements the
rare change too entangled to hand off as a plan; `executor` (Opus 5) implements; `code-reviewer` (Fable 5 for the first
pass per PR, the executor tier for follow-ups) reads the proven diff adversarially before the PR is marked ready and
persists its findings file; `scout` (Opus 5, read-only) investigates and returns findings instead of file contents;
`devils-advocate` (Opus 5, read-only) optionally stress-tests a plan before anyone builds it; and `runner` (Sonnet 5)
handles bulk mechanical work. Three specialists sit beside them: `build-runner` (Sonnet 5) proves a ref in an isolated
git worktree — one build at a time, lock-enforced, timed against a ledger — `build-analyst` (Haiku 4.5) triages
failed-build logs from a path instead of re-running the build, and `git-steward` (Sonnet 5), resident for the session
and messaged directly by every role that writes a tracked artifact, commits and reconciles the plan/tracker/addendum
artifacts and keeps branches tidy, never touching feature work.

Unlike the other skills here, copying the directory is not enough — it ships an installer that writes the rules file,
the agents, and the hooks to the paths Claude Code reads, and enforcement comes from those:

```bash
python3 plugins/model-tier-policy/skills/model-tier-policy/references/install.py --target /path/to/repo
```

The hooks are live immediately; no session restart is needed. Ships an always-loaded rules file, the subagents above,
and three hooks. A `PreToolUse` guard hard-denies edits, shell commands, workflows, and unpinned subagent spawns while
the main loop is on the premium tier, narrows an orchestrator session to the tracker and a two-read budget, and denies
merging to every agent unless the repo's config says otherwise; a `UserPromptSubmit` hook re-injects the policy
periodically — in full every 10th turn, at every compaction and model switch, with a brief marker that varies every turn
in between — so it survives long sessions without becoming furniture; and a receipt hook caps every subagent's return to
a coordinator at a seven-line receipt, filing the rest.

### Technical Writing

| Skill                                                                                                                    | Description                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------- |
| [write-in-simplified-technical-english](plugins/technical-writing/skills/write-in-simplified-technical-english/SKILL.md) | ASD-STE100 responses — short, active-voice, unambiguous; the engineering intact                                                   |
| [technical-reference-prose](plugins/technical-writing/skills/technical-reference-prose/SKILL.md)                         | A prose standard for technical markdown — named subjects, complete sentences, size thresholds, and a lossless-rewrite token check |
| [diagram-pipeline](plugins/technical-writing/skills/diagram-pipeline/SKILL.md)                                           | Dark diagram sources generated through a palette map; both variants rendered with the repo's own command                          |

### Verification

| Skill                                                         | Description                                                                                                    |
| ------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| [verify-bar](plugins/verification/skills/verify-bar/SKILL.md) | A wrapper whose log always ends in one verdict line — lock before truncate, fresh-only test counts, a selftest |

### Attention and Usage

| Skill                                                                         | Description                                                                            |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| [attention-notify](plugins/attention-notify/skills/attention-notify/SKILL.md) | Configure the hooks that notify the owner when a session is blocked, idle, or finished |
| [usage-window](plugins/usage-window/skills/usage-window/SKILL.md)             | A rolling-window token usage estimate from local transcripts, against a configured cap |

## Agents

Agents are reusable subagent definitions — a role, its instructions, and the model it runs on, in one file. Copy one
into `.claude/agents/` (or `~/.claude/agents/`) and Claude Code can delegate to it by name. Every agent here pins its
own `model`, which is the point: a subagent's model otherwise defaults to `inherit`, so an unpinned spawn from a premium
session quietly runs the whole subtask on the premium tier.

Agents live flat inside their plugin: `plugins/{plugin-name}/agents/{agent-name}.md`.

Every agent whose tool list is narrower than its description implies ends that description with a `Boundary:` clause —
what the tools exclude and which role covers it — so the gap is read from the listing instead of discovered by
dispatching into the role. A pre-commit check keeps it that way.

### Model Tier Policy

The roles of the [model-tier-policy](plugins/model-tier-policy/skills/model-tier-policy/SKILL.md) skill, plus the
specialists that ship alongside them. Its installer writes these into a target repo for you; copy them by hand only if
you want the roles without the enforcement.

| Agent                                                                    | Model     | Description                                                                                                                                                                                 |
| ------------------------------------------------------------------------ | --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [orchestrator](plugins/model-tier-policy/agents/orchestrator.md)         | Opus 5    | Coordinates from the main loop — tracker, tickets, dispatch; reads only the tracker and receipts; never works, never merges                                                                 |
| [architect](plugins/model-tier-policy/agents/architect.md)               | Fable 5   | Framing, trade-offs, and decisions — reads the tickets it cites; returns a decision, not code                                                                                               |
| [senior-developer](plugins/model-tier-policy/agents/senior-developer.md) | Fable 5   | Implementation too novel or entangled to hand off as a plan                                                                                                                                 |
| [executor](plugins/model-tier-policy/agents/executor.md)                 | Opus 5    | The default worker: edits, refactors, tests, builds, git, debugging                                                                                                                         |
| [code-reviewer](plugins/model-tier-policy/agents/code-reviewer.md)       | Fable 5   | Adversarial read of the proven diff before the PR is ready; Opus 5 for follow-ups                                                                                                           |
| [scout](plugins/model-tier-policy/agents/scout.md)                       | Opus 5    | Read-only investigation that returns findings instead of file dumps                                                                                                                         |
| [devils-advocate](plugins/model-tier-policy/agents/devils-advocate.md)   | Opus 5    | Read-only adversarial review of a plan — ranked objections + verdict                                                                                                                        |
| [runner](plugins/model-tier-policy/agents/runner.md)                     | Sonnet 5  | Bulk mechanical work — heavy builds go to build-runner                                                                                                                                      |
| [build-runner](plugins/model-tier-policy/agents/build-runner.md)         | Sonnet 5  | Heavy builds in an isolated worktree — one at a time, timed, cleaned up                                                                                                                     |
| [build-analyst](plugins/model-tier-policy/agents/build-analyst.md)       | Haiku 4.5 | Build-log triage from a path: verdict or an honest `undetermined` — never a re-run                                                                                                          |
| [git-steward](plugins/model-tier-policy/agents/git-steward.md)           | Sonnet 5  | Resident git custodian — spawned first, messaged directly by every writer; commits/reconciles coordination artifacts, PR and review-thread disposition, branch hygiene — never feature work |

## Installing an agent

Copy the agent file into `.claude/agents/`. Claude Code reads that directory flat, so the category directory is not
preserved on install:

```bash
mkdir -p /path/to/repo/.claude/agents
cp plugins/model-tier-policy/agents/*.md /path/to/repo/.claude/agents/
```

## Rules

Rules are always-loaded instruction blocks — the modular form of CLAUDE.md. Drop one in `.claude/rules/` and it enters
context at the start of every session, at the same priority as `.claude/CLAUDE.md`. Unlike skills, they need no trigger;
unlike a growing CLAUDE.md, each covers one topic in its own file.

Rules are grouped by category: `rules/{category}/{rule-name}.md`.

### Git Etiquette

| Rule                                                              | Description                                                                                                                                                    |
| ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [semi-linear-history](rules/git-etiquette/semi-linear-history.md) | Branch, rebase onto base, merge with a merge commit — plus commit style and draft-versus-ready ([enforcing it on GitHub](docs/enforcing-history-on-github.md)) |
| [linear-history](rules/git-etiquette/linear-history.md)           | The sibling for repos that squash or rebase only ([ruleset and based-on-tip check](docs/enforcing-history-on-github.md))                                       |
| [quick-reply](rules/git-etiquette/quick-reply.md)                 | Acknowledge a comment with 👀 or 👍 when the answer will take a while; answer in the channel and thread the question came in                                   |
| [issue-workflow](rules/git-etiquette/issue-workflow.md)           | Keep the issue status current; close with a keyword on merge; never put a closing keyword in front of an issue that should stay open                           |

### Build Discipline

| Rule                                                         | Description                                                                                       |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------- |
| [worktree-builds](rules/build-discipline/worktree-builds.md) | Long builds run in a dedicated worktree beside development — one at a time, pushes gated on green |

### Coordination

| Rule                                                                   | Description                                                                                                                                                          |
| ---------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [coordination-artifacts](rules/coordination/coordination-artifacts.md) | Plan / tracker / append-only addendum, each matched to its access pattern; tracker provenance (`ref`/`last`/`auth`); receipts; steward and consolidation             |
| [state-discipline](rules/coordination/state-discipline.md)             | Verify repo state before asserting it; post-compaction memory is unverified; report changes, never observations; drop no-ops by construction; subscribe deliberately |
| [multi-agent-hygiene](rules/coordination/multi-agent-hygiene.md)       | Namespaced agent branches, fetch-before-create, never touch another agent's branch or scratch files                                                                  |

The model-tier-policy installer installs this one automatically alongside the `build-runner` agent, since the agent's
worktree and lock mechanics assume its session-side conventions; other repos can install it by hand as below.

### Authority

| Rule                                            | Description                                                                                                                               |
| ----------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| [owner-merges](rules/authority/owner-merges.md) | The agent never merges — permission is given, never inferred; a denial stands for every route; unprovenanced claims are checked at source |

### Verification

| Rule                                                 | Description                                                                                               |
| ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| [verdict-lines](rules/verification/verdict-lines.md) | A pass is a line you read, never the absence of a failure — plus the contract a verification script keeps |

### Git Hooks

| Rule                                            | Description                                                                                                                 |
| ----------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| [hook-hygiene](rules/git-hooks/hook-hygiene.md) | Clear git's exported environment before child checks; selftests prove they left the clone clean; watch every assertion fail |

### Documentation

| Rule                                                                      | Description                                                                                                                |
| ------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| [citing-evidence](rules/documentation/citing-evidence.md)                 | No line numbers in committed prose — anchors, symbols, or quoted snippets; reference documents name no ticket              |
| [text-canonical-diagrams](rules/documentation/text-canonical-diagrams.md) | Text first, embedded accessibly; the visual adds no facts; light and dark renders, the dark one generated                  |
| [docs-in-sync](rules/documentation/docs-in-sync.md)                       | Which document updates on which trigger; docs commit with code; questions resolved in place; a human-only config checklist |

### External Stores

| Rule                                                | Description                                                                                                                    |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| [sync-safety](rules/external-stores/sync-safety.md) | Changing a device, sync folder, or other store outside git — back up, close the app, archive-verify-remove, hold before delete |

### CI

| Rule                                                             | Description                                                                                           |
| ---------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| [generated-artifact-drift](rules/ci/generated-artifact-drift.md) | Regenerate, then fail on a diff — locally and in CI, with a pinned generator                          |
| [line-endings](rules/ci/line-endings.md)                         | `git add --renormalize .` in CI catches commits made around `.gitattributes`, such as through the API |

## Installing a rule

Copy the rule file into `.claude/rules/`. Claude Code discovers `.md` files there recursively, so keeping the category
directory works and makes the source obvious:

```bash
mkdir -p /path/to/repo/.claude/rules/git-etiquette
cp rules/git-etiquette/semi-linear-history.md /path/to/repo/.claude/rules/git-etiquette/
```

Or symlink it, if you want one shared copy across several repos — `.claude/rules/` resolves symlinks:

```bash
ln -s ~/src/claude-skills/rules/git-etiquette/semi-linear-history.md \
      /path/to/repo/.claude/rules/git-etiquette/semi-linear-history.md
```

For personal rules that apply everywhere, use `~/.claude/rules/` instead. To scope a rule to part of a repo, add a
`paths:` frontmatter block and it loads only when Claude touches matching files:

```markdown
---
paths:
  - "src/api/**/*.ts"
---
```

## Installation

Copy a skill directory into your project or user-level Claude config:

```bash
# Project-level (available only in that repo)
cp -r plugins/git-workflow/skills/start-session /path/to/repo/.claude/skills/

# User-level (available in all repos)
cp -r plugins/git-workflow/skills/start-session ~/.claude/skills/
```

## How skills work

Each skill is a self-contained `SKILL.md` file with YAML frontmatter (`name`, `description`) and detailed instructions
that Claude Code follows when the skill is triggered. Skills are project-agnostic by default — they read per-project
config from `.claude/*.yaml` files rather than hard-coding paths.

See [Claude Code documentation](https://docs.anthropic.com/en/docs/claude-code) for more on custom skills.

## Contributing

For a skill:

1. Create `plugins/{plugin-name}/skills/{skill-name}/SKILL.md` with frontmatter and full instructions — reuse the plugin
   whose theme fits. Project-specific reference implementations go under top-level `skills/` instead, unpackaged.
2. Add reference files (schemas, templates) to the skill's `references/` directory if needed.
3. Bump the plugin's `version`, record the change in its `CHANGELOG.md`, and move the plugin table above to the new
   version — the pre-commit hook checks all three.
4. Add it to the skill catalog above.
5. Keep examples invented. A skill generalized from a real project carries no hostname, domain, path, or name from it.

For a rule:

1. Create `rules/{category}/{rule-name}.md` — the complete block, written to be installed verbatim, with no `name` or
   `description` frontmatter (it would cost context in every session). Reuse an existing category directory, or add one
   when the topic is genuinely new.
2. Add it to the rule catalog above, under its category heading.

Then open a PR. This repo keeps semi-linear history — see
[semi-linear-history](rules/git-etiquette/semi-linear-history.md), which it follows itself.

## License

[MIT](LICENSE)
