# Branch Policy

`main` is protected by the `protect-main` ruleset; a local git hook also blocks direct pushes.

## Protected branch

| Branch | How changes land |
|--------|------------------|
| `main` | Feature branch → PR → CI green → merge → delete feature branch |

This repo has **no `dev` branch**. If `dev` is added later, treat it like other AutomationNexus repos: feature branch PRs into `dev`, then promote to `main` via workflow — never direct push to either.

Direct `git push` to `main` is blocked locally (`.githooks/pre-push`).

A merge that changes the Dockerfile, the build workflow or the start test builds the image at once, and the pools pull it.

## Feature branch workflow

```cmd
git checkout main
git pull origin main
git checkout -b ci/short-description
REM ... edit Dockerfile.runner, tools/start-test.sh and/or a workflow ...
git diff --check
git push -u origin HEAD
gh pr create --base main --title "Short title" --body "Summary and test plan"
```

The `build-check` job builds the image and runs the start test in it. After CI is green on the PR, merge on GitHub. Delete the feature branch when prompted.

The base image stays `ghcr.io/actions/actions-runner:latest`, so a runner release needs no change here. Start test, red nightly builds and the way back: see the [README](../../README.md).

## Local hook setup (once per clone)

```cmd
tools\install-githooks.cmd
```

Or manually: `git config core.hooksPath .githooks`

Requires Git Bash (Git for Windows). The hook blocks `git push` to `main`.

## Actions

Every action in a workflow is pinned by commit hash, with the version as a comment.

## Agent rules

- Never `git push origin main`.
- Never ask the user to bypass CI guards.
- Work on a feature branch; open a PR to `main`; merge only after CI is green and user approval.
