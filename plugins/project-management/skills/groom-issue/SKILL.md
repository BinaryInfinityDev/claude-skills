---
name: groom-issue
description:
  Groom a GitHub issue so it can be picked up — set its type and labels, restate it as goal, scope, and acceptance
  criteria (rewriting the description only while the issue has no comments), and update its status. Use when the user
  says "groom issue 12", "groom the backlog", "triage this issue", "is this issue ready to work", or invokes
  /groom-issue.
source: https://github.com/BinaryInfinityDev/claude-skills/blob/main/plugins/project-management/skills/groom-issue/SKILL.md
---

# Groom Issue

Grooming turns an issue as it was filed into one that someone else could pick up and finish: the right type and labels,
a description that says what done looks like, and a status that says it is ready. Grooming does not start the work, and
it does not close anything.

This skill is **project-agnostic**. It reads the repository's own issue types, labels, and statuses, and never brings
its own list.

---

## Procedure

Groom one issue at a time. For "groom the backlog", list the open issues with status Backlog (or with no status) and
take them in order, oldest first.

### 1. Read

Read the issue, every comment on it, and whatever it links: the parent issue, sub-issues, and pull requests that mention
it. Check the code or documents it talks about, so that the scope you write is about the repository as it is now.

Search the open and closed issues for the same request before going further. A duplicate is reported, not groomed (see
step 5).

### 2. Type

Read the issue types the owner has defined (`orgs/{org}/issue-types`), and set the one that fits when the issue has none
or the wrong one. Common ones are Bug, Feature, and Task; use the definitions the list itself gives. A repository whose
owner has no issue types skips this step.

### 3. Labels

Read the repository's labels and their descriptions. Add each one that applies and remove one that plainly does not.

- Use existing labels only. A label the repository lacks is a suggestion to the owner, not something to create.
- Do not label what the type already says. An issue of type Bug does not also need `bug` unless the repository's own
  practice is to carry both.

### 4. Description

Restate the issue so it stands on its own:

```markdown
## Goal

One or two sentences: what is wanted, and why.

## Scope

What is to be built or changed, one item per deliverable.

## Out of scope

What a reader might expect here and will not get.

## Acceptance criteria

- [ ] A statement someone can check, per deliverable

## Decisions taken in grooming

Each reading of the original that could have gone another way.
```

Acceptance criteria are checkable: "the export includes the header row", not "the export works well". Everything you
decided on the author's behalf goes under **Decisions taken in grooming**, so they can correct a reading without hunting
for it. A question you could not settle goes there too, as a question.

Where the text goes depends on whether anyone has answered the issue:

- **No comments — rewrite the description**, keep the original text at the bottom in a collapsed `<details>` block, and
  add a comment that says the description was rewritten and what changed.
- **One or more comments — leave the description as it is**, and post the groomed text as a new comment. Existing
  comments were written against the original; rewriting it under them changes what they appear to say.

Keep the author's meaning. Grooming may sharpen and structure a request; it may not widen it, narrow it, or settle a
question the author left open without listing that under the decisions.

### 5. Status

| The issue is now                           | Status                                      |
| ------------------------------------------ | ------------------------------------------- |
| Clear enough to start, nobody on it        | Todo                                        |
| Waiting on an answer from its author       | Backlog — and ask the question in a comment |
| Already being worked                       | Leave it                                    |
| A duplicate, or something that should stop | Leave it, and recommend closing             |

Done, Not planned, and Duplicate close the issue. Grooming never sets them: recommend one in the comment, name the
duplicate, and let the owner close it. A repository with no statuses skips this step.

### 6. Report

Tell the user, per issue: type, labels, and status before and after; whether the description was rewritten or a comment
added; and the decisions taken, which are the part they need to check.
