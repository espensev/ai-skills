# Review - AI Skills Package Surface

**Date:** 2026-06-26
**Scope:** root README positioning, package manifests, ready-package boundaries, and high-signal upgrade candidates.
**Verdict:** PASS with one low-risk packaging hygiene follow-up.

## Historical Status

This review was first superseded by the 2026-06-26 Antigravity split. Both the
Antigravity and Gemini packages were subsequently removed on 2026-08-09; the
findings below remain point-in-time evidence.

Full text through 2026-08-09: git show de057c5:docs/reviews/review-2026-06-26-ai-skills-intro.md

## Outcome

- The package surface was clear and shippable: `release-manifest.json` marked `claude-skills`, `codex-skills` and the then-current Google-facing package as ready packages, `wt-cli` remained source-only tooling, the README skill counts matched the manifests (81 install-ready skills), and no manifest-listed `SKILL.md` was missing.
- Strongest reusable workflows: the campaign core (`discover`, `planner`, `manager`, `qa`, `ship`), the portable `review` and `diagnosing-bugs` skills, the ops and analytics suite, and telemetry-aware delegation and evaluation.
- Rewrote the root README intro to explain the manifest-driven shipping boundary before the package table, and stated that imported or source-only skills are reference material unless listed in the install manifests.
- Promoted `diagnosing-bugs` as a portable optional skill across Claude, Codex and Gemini.
- Checked manifest counts, missing manifest-listed skill, runtime and wrapper files, real conflict markers, and README paths and commands against `scripts/export-ready-skill-packages.ps1`, `gemini-skills/scripts/bootstrap.ps1`, `docs/ollama-telemetry-integration.md` and `LICENSE`.

## Open items

- Reconcile the three extra Gemini command wrappers only if the legacy Gemini package is reactivated for release.
- Keep using the root ready-package validation script so manifest counts, missing files, provider entrypoint drift, source-only exclusions, and export smoke checks can be run with one command.
- Promote future skills one at a time. `tdd` and merge-conflict resolution remain useful candidates, but both need provider adaptation before shipping.
