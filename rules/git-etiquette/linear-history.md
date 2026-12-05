# Git etiquette — linear history

This repository keeps **linear** history: the default branch is a single line of commits with no merge commits. Every
pull request lands by squash or by rebase, on top of the current tip.

This is the sibling of semi-linear history, for repositories that chose one line over a spine of merge commits. A
repository follows one or the other, never both.

## Working on a change

- **Never commit directly to the default branch.** Branch first, even for a one-line fix.
- Keep the branch current by **rebasing onto the base branch**, never by merging the base into it:
  ```bash
  git fetch origin main
  git rebase origin/main
  ```
- Rewrite freely on your own unmerged branch. With squash merging, the pull request title and description become the
  commit, so write them as a commit message: imperative subject, body that says why.

## Merging

- **Squash or rebase merge only.** No merge commits.
- **The branch is rebased onto the current tip before it lands.** A pull request whose merge base is not the tip of the
  default branch is out of date, even when GitHub reports no conflict, because its checks ran against a base that no
  longer exists.
- Delete the branch after merge. Follow-up work starts from a fresh branch off the updated base.

## Force-pushing

`--force-with-lease`, never bare `--force`; only onto your own unmerged branch; never onto the default branch.

## Enforcing this on GitHub

Import this ruleset (Settings → Rules → Rulesets → Import, or `POST /repos/{owner}/{repo}/rulesets`). Replace the
status-check context with the job name of the check below.

```json
{
  "name": "linear-history",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "required_linear_history" },
    {
      "type": "pull_request",
      "parameters": {
        "allowed_merge_methods": ["squash", "rebase"],
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": true
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [{ "context": "based-on-tip" }]
      }
    }
  ]
}
```

GitHub's "up to date" requirement compares against the base when the check ran, so add a check that fails unless the
pull request's head is based on the current tip:

```yaml
name: based-on-tip
on:
  pull_request:
    types: [opened, synchronize, reopened]
jobs:
  based-on-tip:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          ref: ${{ github.event.pull_request.head.sha }}
          fetch-depth: 0
      - name: Head is rebased onto the tip of the base branch
        run: |
          base="origin/${{ github.event.pull_request.base.ref }}"
          git fetch origin "${{ github.event.pull_request.base.ref }}"
          if [ "$(git merge-base HEAD "$base")" = "$(git rev-parse "$base")" ]; then
            echo "PASS: head is based on the tip of $base"
          else
            echo "FAIL: rebase onto $base before merging"
            exit 1
          fi
```
