# CI — generated artifacts must match their sources

A committed file that a tool generates — a lockfile, a rendered diagram, generated code, a schema dump, a formatted
manifest — is correct only if regenerating it changes nothing.

## The guard

Regenerate, then fail on any difference:

```bash
make generate            # or the repository's own generate command
git diff --exit-code     # fails, and prints the drift, if any generated file changed
test -z "$(git status --porcelain --untracked-files=all)"   # fails on a newly generated file nobody committed
```

- **Run it locally and in CI**, with the same command. The local run catches drift before a push; the CI run catches the
  commit made from a machine that skipped it, or through the web interface or the API.
- **Print the diff on failure.** "Generated files are stale" without the diff sends the reader to reproduce it.
- **Pin the generator's version.** A guard that regenerates with whatever version is installed fails on every machine
  whose version differs, and gets disabled.

## When the guard fails

Regenerate and commit the result with the source change that caused it. Never edit a generated file by hand to make the
guard pass; change its source.
