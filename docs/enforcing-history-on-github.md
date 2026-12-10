# Enforcing a history policy on GitHub

Setup notes for a repository admin. The `semi-linear-history` and `linear-history` rules say how to work; this page says
how to make GitHub refuse anything else. It is kept out of the rule files because a rule is loaded into every session
and these settings are applied once. The `stacked-doctor` skill checks the semi-linear settings and fixes what an API
call can.

## Semi-linear history

GitHub has no single "semi-linear" switch; it is three settings together.

| Setting                                          | Value   | Why                                                                                |
| ------------------------------------------------ | ------- | ---------------------------------------------------------------------------------- |
| Allow merge commits                              | **on**  | The merge commit is the spine                                                      |
| Allow squash merging                             | **off** | Squashing discards the PR's commits                                                |
| Allow rebase merging                             | **off** | Rebase-merging produces linear history, not semi-linear                            |
| Require branches to be up to date before merging | **on**  | This is what makes the result semi-linear rather than a lattice                    |
| Automatically delete head branches               | **on**  | Keeps follow-up work from stacking on merged history                               |
| Branch protection → **Require linear history**   | **off** | Despite the name, this _forbids merge commits_ — it enforces squash/rebase merging |

As a repository ruleset — import it (Settings → Rules → Rulesets → Import, or `POST /repos/{owner}/{repo}/rulesets`) and
replace the status-check context with one of the repository's own checks. "Up to date before merging" is the
`strict_required_status_checks_policy` flag, which only applies alongside a required check. The repository-level "Allow
squash merging", "Allow rebase merging", and "Automatically delete head branches" settings are still set in the table
above; the ruleset adds the merge-method restriction for the default branch.

```json
{
  "name": "semi-linear-history",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    {
      "type": "pull_request",
      "parameters": {
        "allowed_merge_methods": ["merge"],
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
        "required_status_checks": [{ "context": "ci" }]
      }
    }
  ]
}
```

The ruleset deliberately has no `required_linear_history` rule, and the last row of the table is the trap: "Require
linear history" sounds like it enforces this policy and does the opposite. Leave it off and rely on "require branches to
be up to date" instead.

## Linear history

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
