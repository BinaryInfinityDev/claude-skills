# Documentation — keeping documents in sync with the work

Documents that describe a project's state go stale when the work moves and they do not. Each one has a trigger, and the
change that fires the trigger updates the document in the same commit.

## Which document updates when

Keep a table like this in the repository's contributor guide, with the project's own documents in it:

| Trigger                                           | Documents that change                                  |
| ------------------------------------------------- | ------------------------------------------------------ |
| A user-visible behaviour changes                  | The reference page for it; the changelog               |
| A decision is made or reversed                    | The decision record; the index of decisions            |
| A task changes status                             | The task tracker; the milestone's checklist            |
| A milestone is done                               | Its status mark, the changelog entry, the version bump |
| A configuration key is added, renamed, or removed | The configuration reference; any example config        |
| A question is answered                            | The open-questions list, in place                      |

## Rules

- **Documents commit with the code.** A change and the documents it makes stale land in the same commit, or at least the
  same pull request. "Docs to follow" is a debt that is rarely paid.
- **"Milestone done" is three things together**: the status mark, the changelog entry, and the version bump. One without
  the others is not done.
- **Open questions are resolved in place, never deleted.** Mark the question answered, state the answer, and link where
  it was decided. A deleted question gets asked again.
- **Human-only configuration gets a checklist.** Settings no commit can make — repository settings, branch protection,
  secrets, third-party dashboards — are listed as a checklist in the repository, with who does each and how to verify
  it. The agent reports which items it cannot check; it never marks one done on inference.
