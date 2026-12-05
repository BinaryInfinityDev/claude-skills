# CI — line endings are normalized

A `.gitattributes` file states how each file type's line endings are stored. It is enforced only for commits made by a
git client that reads it. A commit made through the hosting service's web editor or API, or by a tool that writes
objects directly, bypasses it and can store CRLF where the repository expects LF.

## The check

Run this in CI on every pull request:

```bash
git add --renormalize .
if ! git diff --cached --quiet; then
  echo "FAIL: files whose stored line endings do not match .gitattributes:"
  git diff --cached --name-only
  exit 1
fi
echo "PASS: line endings match .gitattributes"
```

`git add --renormalize` re-applies the attributes to every tracked file. A non-empty result names the files committed
around them.

## Fixing a failure

Run the same `git add --renormalize .` locally, commit the result alone with a message that says it only normalizes line
endings, and keep it out of any commit that changes content — a mixed commit hides the real change in a whole-file diff.
