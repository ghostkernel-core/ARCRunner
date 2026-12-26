# ARCRunner

Builds the custom GitHub Actions runner image used by the AutomationNexus
ARC (actions-runner-controller) pools.

This repo is **public** on purpose — it holds only a Dockerfile, a start test and workflows
(no secrets). It's a personal repo (moved out of the AutomationNexus org) — the image it
builds is still consumed by the org's self-hosted k3s runner pools (gh-runner-cloud and
gh-runner-home).

The image build runs on GitHub-hosted `ubuntu-latest` — this repo has no access to either
org's private ARC pool, and building the pool's own image on GitHub-hosted infra avoids the
bootstrap risk of a self-hosted build breaking its own runners.

## Tags

| Tag | What it is |
|-----|------------|
| `ghcr.io/ghostkernel-core/arcrunner:latest` | What the pools pull for every new runner pod |
| `ghcr.io/ghostkernel-core/arcrunner:snapshot-YYYYMMDD-<sha>` | One per build, to go back to. A second build of the same commit on the same UTC day replaces it |

The base image is `ghcr.io/actions/actions-runner:latest` on purpose, so a new runner release
arrives with the next build without a merge. The same source therefore does not give the same
image twice.

## Build / rebuild the image

The build runs every night (02:00 UTC schedule), on a push to `main` that changes the
Dockerfile, the build workflow or the start test, and by hand:
**Actions → "Build ARC runner image" → Run workflow**.

The GHCR package should be **public** so the k3s nodes pull it with no credential.

## Start test

`tools/start-test.sh` runs inside the built image, as the runner user, without network. It
checks the user and folders, the runner binary, Docker and buildx, the Python and Node tool
caches, the CLI tools and one headless page per baked browser. Each check prints one line, all
checks run, and any failure ends it with exit 1.

- **Image build:** the image is built into the local Docker, tested, and only then pushed —
  the tested image itself, not a second build. A failed test pushes nothing.
- **Pull requests:** `ci.yml` builds the image and runs the same test.

When the image gets something the runners depend on, add a check for it.

## When the nightly build is red

The pools keep using the last pushed `:latest`, so CI goes on working. Do not leave it: the
runner in that image only gets newer with a new image, and after about 63 days without a new
runner version GitHub gives it no more jobs.

Read the failed step. A `FAIL` line names what was expected. Fix the Dockerfile (or the test,
if the test is wrong) by pull request. A passing upstream problem can be retried with
**Run workflow**.

## Way back to an older image

For an image that passed the test and is still bad. The order matters:

1. Wait until no build is queued or running. It would push `:latest` afterwards, and the job
   `keepalive` in every nightly or hand-started run switches the build workflow on again:
   `gh run list --workflow=build-runner-image.yml --repo ghostkernel-core/ARCRunner --limit 5`
2. Switch the build off, so that no nightly run or merge overwrites `:latest`:
   `gh workflow disable build-runner-image.yml --repo ghostkernel-core/ARCRunner`
3. Confirm that it is still off. Run the list from step 1 again; if a build started in between,
   wait for it and repeat step 2. Then this must print `disabled_manually`:
   `gh api repos/ghostkernel-core/ARCRunner/actions/workflows/build-runner-image.yml --jq .state`
4. Pick the last good `snapshot-...` tag (package page, or the log of a good build run).
5. **Actions → "Point :latest at a snapshot" → Run workflow** with that tag, or:
   `gh workflow run rollback-runner-image.yml --repo ghostkernel-core/ARCRunner -f snapshot=<tag>`
6. The run shows the digest of `:latest` before and after. New runner pods take the old image
   by themselves; pods that already run a job finish on the image they started with. Idle pods
   keep theirs until they have run one job or are deleted.
7. When the fix is merged, switch the build on again and start it:
   `gh workflow enable build-runner-image.yml --repo ghostkernel-core/ARCRunner` and
   `gh workflow run build-runner-image.yml --repo ghostkernel-core/ARCRunner`

Do not leave the build off: the 63 days above apply, and the keepalive in the build workflow
does not run either, so GitHub also disables the weekly Semgrep schedule after 60 quiet days.

## Local build (fallback, no Actions)

Run the start test before the push; in Git Bash:

```bash
gh auth token | docker login ghcr.io -u <your-gh-login> --password-stdin
docker buildx build --platform linux/amd64 --load \
  -t ghcr.io/ghostkernel-core/arcrunner:latest -f Dockerfile.runner .
MSYS_NO_PATHCONV=1 docker run --rm --network none \
  -v "$(pwd -W 2>/dev/null || pwd)/tools/start-test.sh:/tmp/start-test.sh:ro" \
  ghcr.io/ghostkernel-core/arcrunner:latest bash /tmp/start-test.sh \
  && docker push ghcr.io/ghostkernel-core/arcrunner:latest
```
