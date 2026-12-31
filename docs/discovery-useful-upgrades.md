# Discovery - Useful Upgrades

**Goal:** Review what is useful in this repo and suggest upgrades.
**Date:** 2026-06-26
**Status:** historical; superseded 2026-08-09
**Recommended next:** none for the Google-provider adapters; both Antigravity
and Gemini packages were subsequently retired from this repository.

Full text through 2026-06-26: git show ea87145:docs/discovery-useful-upgrades.md

## Outcome

Implemented on 2026-06-26: `scripts/Test-ReadyPackages.ps1` as the root
ready-package validation and export-smoke gate, and the portable
`diagnosing-bugs` skill across Claude, Codex and the then-current
Google-facing package. Counts then: 81 install-ready skills (Claude 20,
Codex 32, Antigravity 29); the imported `skills/` tree (35 `SKILL.md`
files, 33 unshipped) stayed reference material, and the larger Gemini/ECC
import stayed out of the ready export.

Findings that hold: the shipping surface is the manifest-driven provider
packages plus export tooling; `telemetry-live-ops` is machine-local and
must stay out of portable manifests; promote imported skills one at a
time, adapted per provider, with manifest changes and export validation.

Still unimplemented candidates: adapt and promote `tdd`; adapt the
merge-conflict checklist into a skill that allows abort and escalation;
use `writing-great-skills` guidance as an internal authoring reference.
The Gemini wrapper reconciliation question ended with the package's
retirement on 2026-08-09.

`wt-cli`, treated here as source-only tooling with an open release-lane
question, was removed on 2026-08-09: its only documented consumer was the
retired `worktree-manager`, and current managers use the Python task
runtime ([the August audit](reviews/review-2026-08-09-ai-skills-current-use-audit.md)).
That question is closed.
