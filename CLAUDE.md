# CLAUDE.md — ARCRunner

This repo builds the custom GitHub Actions runner image used by the AutomationNexus ARC (actions-runner-controller) pools. It is **public** and contains
`Dockerfile.runner`, its start test and the workflows that build, check and roll back the image — no secrets.

> **Personal-account repo, not an AutomationNexus org repo.** This repo was transferred out
> of the `AutomationNexus` org to the personal account `ghostkernel-core` — it no longer has
> access to that org's private ARC pool, CI-Bot App secrets, or shared reusable workflows.
> Every workflow here is self-contained (GitHub-hosted `ubuntu-latest`, `GITHUB_TOKEN` only)
> as a result — do not reintroduce a `uses: automationnexus/.github/...@v1` call or an
> `automationnexus/...` `gh --repo` target; they will not resolve from here.

> **Note on this file's location:** the AutomationNexus org convention (which this repo no
> longer belongs to) commits `CLAUDE.md`/`.claude/` on `dev` and strips them from `main`. This
> repo is **main-only** (no `dev` branch), so that mechanism doesn't apply — this file is
> committed directly on `main` as an explicit, documented exception, since the alternative
> (local-only/gitignored) would mean Claude Code has no committed instructions for this repo
> at all. If a `dev` branch is ever added to this repo, revisit this.

## Branch rules

- This repo is **main-only** (no `dev` branch). If a `dev` branch is added later, use
  feature-branch PRs into it first; never push directly to `dev` or `main`.
- Never push directly to `main` except via the `github-actions[bot]` actor (workflow
  promotion). Use a feature branch and open a PR to `main` for all human changes.
- Start every task with `git status --short --branch` before edits.
- Enable local hook once per clone: `tools\install-githooks.cmd` (blocks direct pushes to
  protected branches).
- This repo is no longer part of the AutomationNexus org workspace — the workspace-root
  `CLAUDE.md`'s org-wide CI/PR flow, auto-versioning, and shared-workflow rules do **not**
  apply here. This file plus the workflow files under `.github/workflows/` are the full
  source of truth for this repo's CI.

## Editable files

- Only edit `Dockerfile.runner`, `tools/start-test.sh` and
  `.github/workflows/build-runner-image.yml` unless the user explicitly requests other paths.

## Image rules

- The base stays `FROM ghcr.io/actions/actions-runner:latest`. There is no runner version to
  bump by hand: the nightly build takes the newest runner. `TAG` in the build workflow is the
  name of the snapshot (`snapshot-YYYYMMDD-<sha>`); it has nothing to match in `FROM`.
- The build workflow builds the image, runs `tools/start-test.sh` in it, and pushes the snapshot
  and `:latest` only when the test passed. Never push `:latest` before the test, and never
  weaken a check to get a build through.
- A new tool or path in the image that jobs rely on needs a check in `tools/start-test.sh`.
  `ci.yml` (job `build-check`) runs the same test on every PR.
- Actions are pinned by commit hash, with the version as a comment.

## Way back

For an image that passed the test and is still bad. The full steps are in README, "Way back to
an older image"; the order matters:

1. Wait until no build is queued or running. It would overwrite `:latest`, and its `keepalive` job
   switches the build workflow on again.
2. `gh workflow disable build-runner-image.yml --repo ghostkernel-core/ARCRunner`
3. Confirm that no build started in between and that the workflow is still `disabled_manually`
   (command in README). If not, repeat from step 1.
4. `gh workflow run rollback-runner-image.yml --repo ghostkernel-core/ARCRunner -f snapshot=<tag>`
   with the last good `snapshot-...` tag.
5. After the fix is merged, enable the build workflow and run it. Do not leave it off.

These commands change the image every runner pod takes: run them only when the user asks for it.

## QA gates

Before opening a PR, run local QA in the same task:

```
git status --short --branch   # confirm not on main
git diff --check
```
Plus: check the image rules above. Dispatch `qa-gatekeeper` or run `/qa` before push. Run
`/prepush` before opening or updating a PR.

## Shell (Windows local)

- Agent terminal commands use PowerShell (`powershell`; use `pwsh` if installed).
- Chain with `;`, not `&&`. Use Windows paths (`tools\install-githooks.cmd`).
- One shell per tool call when debugging; do not mix cmd/bash/PowerShell in one pipeline.
- Outside the clone: `gh --repo ghostkernel-core/ARCRunner <subcommand>`.
- Tail logs: `... | Select-Object -Last N`. CI workflows stay bash/ubuntu — do not change.

## Subagents

| Agent | Use for | Model |
|-------|---------|-------|
| `qa-gatekeeper` | Branch policy + image rules check before PR | haiku |

This repo's scope is small enough (one Dockerfile, a few workflows) that no architect/reviewer/
security-auditor agents are warranted — adding them would be over-engineering for the
surface area here. This deliberately minimal team is a documented exception within the
broader cross-repo org model; see the workspace-root `CLAUDE.md`'s "Agent organization"
section for the full rationale.

## Slash commands

`/execute` (apply plan + QA gate), `/qa` (QA gate), `/prepush` (PR readiness check).

## CI is self-contained

All four workflows (`ci.yml`, `build-runner-image.yml`, `rollback-runner-image.yml`,
`semgrep.yml`) run entirely on GitHub-hosted `ubuntu-latest` with `GITHUB_TOKEN` only — no
reusable-workflow calls, no CI-Bot App, no org secrets. This repo no longer has access to any of those (see the
personal-account note above), so there is nothing to route through a shared workflow. If a
future need genuinely requires cross-repo automation, that's a fresh design decision, not a
reconnection to the old AutomationNexus machinery.

## Do not

- Do not add model/provider/router config anywhere in this repo. Claude Code talks directly
  to Anthropic with the operator's own account.
