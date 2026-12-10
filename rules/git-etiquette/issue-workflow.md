# Git etiquette — issue workflow

An issue says where its work stands, and a pull request closes exactly the issues it finishes. Both are read by people
who were not in the session, so both have to be right without explanation.

## Status

GitHub issues carry a **status** next to open/closed. Use it to show whether an issue is being handled.

| Status      | Issue is | Use                                         |
| ----------- | -------- | ------------------------------------------- |
| Backlog     | open     | Not picked up. The default for a new issue  |
| Todo        | open     | Groomed and ready, or assigned; not started |
| In progress | open     | Someone is working on it now                |
| In review   | open     | A pull request for it is ready for review   |
| Done        | closed   | Completed                                   |
| Not planned | closed   | Will not be done                            |
| Duplicate   | closed   | Tracked in another issue, which it names    |

- **Starting work, set In progress** — before the first commit, not when the pull request opens. Until then the issue
  reads as free to pick up.
- **GitHub moves some of it for you.** Linking a draft pull request moves the issue to In progress; a ready one, or
  marking the draft ready, moves it to In review; assigning a person moves Backlog to Todo. After opening or changing a
  pull request, read the status rather than assume it — the automation runs only for a linked pull request, and never
  closes an issue.
- **Stopping without finishing, put it back** to Todo or Backlog and say in a comment what was done and what is left. An
  issue left In progress by a session that ended blocks whoever would have taken it.
- **A closing status closes the issue**, and an open status reopens a closed one. Done arrives by the merge of the pull
  request that closes the issue. Not planned and Duplicate are the owner's call: recommend one in a comment, and set it
  only when told to.
- Through the REST API the status is the `status` field of the issue, set by name when creating or updating it. Where a
  repository has no statuses, say that work has started in a comment instead.

## Closing an issue from a pull request

- **A pull request that finishes an issue says so with a closing keyword** in its description: `Closes #12`. The merge
  then closes the issue. The keywords are `close`, `fix`, and `resolve`, with their `-s` and `-d` forms.
- **One keyword per issue.** `Closes #12, closes #15` closes both; `Closes #12, #15` closes only the first.
- **A keyword works only when the pull request targets the default branch.** On any other base it is ignored, so close
  the issue by hand after that work reaches the default branch.
- **The same keywords work in commit messages**, and keep working wherever the commit travels. Put them in the pull
  request description, not in commits.

## Not closing an issue by accident

GitHub does not read the sentence. Any closing keyword directly followed by an issue reference links the issue and
closes it on merge, whatever the words around it say. Each of these closes #99:

- `One day we would like to close #99, if we could ever work out what is wrong.`
- `This does not fix #99.`
- `Partly resolves #99.`

To mention an issue without closing it, keep every keyword away from the number:

- `Refs #99`, `Part of #99`, `Related to #99`, `Follow-up to #99`.
- Turn the sentence around: `#99 stays open`, `the fix for #99 is not in this change`.

A pull request that does part of an issue uses no keyword for it. After opening or editing a pull request, read its list
of linked issues and confirm it names exactly the issues the merge should close — no more, and none missing.
