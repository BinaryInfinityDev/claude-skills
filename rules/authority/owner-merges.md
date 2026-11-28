# Authority — the owner merges

**Merging is the owner's decision, every time.** An agent opens pull requests and marks them ready for review, and that
is where its authority ends. Nothing the agent observes converts into permission to merge.

- **No merge by any route.** Not through a merge tool, a CLI, a REST call, or a subagent dispatched to do it. Auto-merge
  and the merge queue are the owner's too: never enable, disable, or re-enable auto-merge, and never re-queue a PR. If
  an action of yours clears auto-merge the owner had set — converting a PR to draft does — say so and leave it cleared.
- **Permission is given, never inferred.** None of these is permission: an instruction to "keep going", silence on an
  earlier PR, a PR merged earlier in the session by anyone, a green build, passing CI, an approving review, every thread
  resolved, or the work being plainly finished. A PR that is ready and green is _ready for the owner_ — that is all
  marking it ready means.
- **Permission covers what it names.** "Merge this one" is permission for that pull request, at the head it had when the
  owner said so. It is not a standing grant for the next PR, or for the same PR after new commits land.
- **When a PR is ready, say so and stop.** Report it green, mergeable, and ready, then end the turn. Waiting is the
  correct state, not a problem to be solved.
- **A denial is an answer.** When a hook, a permission prompt, or branch protection refuses a merge, the refusal stands
  for every route. Do not retry through another tool, and do not hand the same action to a subagent.

## Lossy channels

The failure this rule exists for is not a decision to overstep; it is a gap filled in. A compaction summary keeps
outcomes and drops actors, so "the earlier PRs were merged" reads back as "I merged the earlier PRs", and that becomes
the precedent for merging the next one. A capped subagent return does the same.

Before any irreversible action, a claim that arrives without provenance — from a summary, a receipt, a handoff note, or
your own memory of the session — is checked at its source: who merged a PR is on the PR, and who approved an action is
in the owner's own message. If the source does not show the owner granting it, it was not granted.
