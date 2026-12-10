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

This is a ruleset and a based-on-tip check, applied once by an admin; the catalog this rule comes from documents them.
