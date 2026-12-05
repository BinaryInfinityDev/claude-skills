---
name: write-proposal
description:
  Write up research that is not yet a decision — findings, a proposed design, guardrails, a validation plan, and
  alternatives — under a "proposed, pending review" banner, with an "if accepted" section that turns it into a decision
  and tasks. Use when the user says "write a proposal", "draft an RFC", "propose how we would do X", or invokes
  /write-proposal.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/write-proposal/SKILL.md
---

# Write Proposal

> After a compaction, load this skill again before the next step: the summary keeps the goal, not the procedure.

A proposal is research that is **not yet a decision**. It argues for a design and says how to test it, and it is written
so that a reviewer can accept it, reject it, or send it back without a meeting. Once accepted, its decision is recorded
with `record-decision` and its validation steps become tasks.

This skill is **project-agnostic**. It reads `.claude/proposals.yaml` if present.

---

## Configuration

| Key             | Default            | Purpose                                                              |
| --------------- | ------------------ | -------------------------------------------------------------------- |
| `proposals_dir` | `./proposals/`     | Where proposals are written, one file each                           |
| `name`          | `{date}-{slug}.md` | Filename pattern                                                     |
| `tasks_skill`   | `update-tasks`     | Skill that receives the validation steps when a proposal is accepted |

**Config file headers.** A `.claude/proposals.yaml` that cites `~/.claude/skills/...` predates plugin installs: the
skill is `/project-management:write-proposal`, and its source is the `source:` URL in this file's frontmatter.

---

## The document

```markdown
# {Title}

> **Proposed — pending review. This is not a decision.** Nothing here is in effect until it is accepted and recorded.
> Status: proposed · Author: {name} · Date: {date}

## Problem

## Findings

## Proposed design

## Guardrails

## Validation plan

## Alternatives considered

## Open questions

## If accepted
```

### What each section holds

- **Problem** — what is wrong or missing, in terms of its effect, and who has it. No solution words.
- **Findings** — what the research established, each with its evidence: a measurement, a link, a quoted source, a
  command and its output. Separate what was observed from what is inferred, and say which is which.
- **Proposed design** — the design, specific enough to implement. Name the components, the interfaces, and the data.
- **Guardrails** — what the design must not do, and how a violation would be noticed: limits, invariants, rollback.
- **Validation plan** — numbered steps that would show the design works or does not, each with its pass condition. These
  become tasks on acceptance, so each is one unit of work.
- **Alternatives considered** — each with the reason it lost. "Do nothing" is always one of them.
- **Open questions** — what the author could not settle. Each names who or what would settle it.
- **If accepted** — written now, executed on acceptance:
  1. Record the decision with `record-decision`, citing this proposal, with the proposed design as its Decision section
     and the alternatives as its Alternatives.
  2. Hand each validation step to `tasks_skill` as a task.
  3. Change the banner to **Accepted** with the decision's number and date. Do not delete the banner or rewrite the
     body: the proposal is the record of what was argued.

## Workflow

1. Gather the research from the conversation and the repository. Ask for what is missing rather than inventing it — a
   finding without evidence goes under Open questions instead.
2. Write the document with the banner at the top. Show it to the user.
3. On the user's review:
   - **Accepted** — run the If accepted steps.
   - **Rejected** — change the banner to **Rejected** with the reason and date; keep the file. A rejected proposal stops
     the same idea being proposed again without the new evidence that would change the answer.
   - **Revise** — edit in place; the banner stays **Proposed**.

## Rules

- The banner stays until a decision is recorded. A proposal is never cited as if it were in effect.
- A proposal names no person as responsible for a task; tasks are assigned when they are created.

## Trigger phrases

- "write a proposal" / "draft an RFC" / "propose how we would …"
- "the proposal is accepted" / "reject the proposal"
- "/write-proposal"
