---
description: Run local QA checks and report pass/fail blockers.
argument-hint: [optional scope]
---

Dispatch `qa-gatekeeper`: `git status --short --branch` (confirm not `main`), check the image
rules from `CLAUDE.md` (base image, start test before the push in
`.github/workflows/build-runner-image.yml`, new image parts covered by `tools/start-test.sh`,
pinned actions), then `git diff --check`. Return pass/fail and actionable blockers only. No
file edits. Arguments: $ARGUMENTS
