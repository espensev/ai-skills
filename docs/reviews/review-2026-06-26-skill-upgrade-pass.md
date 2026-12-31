# Review - Skill Upgrade Pass

**Date:** 2026-06-26
**Surface:** ready-package skill upgrade batch
**Spec source:** user request to seek upgrades across skills if needed
**Verdict:** PASS WITH NOTES

## Historical Status

The Gemini wrapper drift below became legacy-package hygiene after the
Antigravity split. Both provider packages were removed on 2026-08-09; the
findings below remain a record of the June upgrade pass.

Full text through 2026-08-09: git show de057c5:docs/reviews/review-2026-06-26-skill-upgrade-pass.md

## Findings

High: none. Medium: none.

- Low, [axis: standards]: `continuous-learning.toml`, `tdd.toml` and `telemetry-live-ops.toml` under `gemini-skills/.gemini/commands/` were tracked command wrappers outside `gemini-skills/package/install-manifest.json`. `scripts/Test-ReadyPackages.ps1` reported the three files as extra wrappers. Ready-package exports stayed correct because export and bootstrap are manifest-driven, but the source command folder was not a clean mirror of the shipping manifest. Recommended: move source-only wrappers out of `.gemini/commands/`, promote their target skills deliberately, or keep them with an explicit source-only policy.

## Outcome

- Added `scripts/Test-ReadyPackages.ps1` as the root ready-package validation and export-smoke gate.
- Promoted `diagnosing-bugs` to Claude, Codex and Gemini, including `gemini-skills/.gemini/commands/diagnosing-bugs.toml`.
- Updated the manifests to Claude 20, Codex 32 and Gemini 29 (81 in total), and the root and provider READMEs, release-readiness docs, discovery notes and package contract tests.
- Verified with `.\scripts\Test-ReadyPackages.ps1` (pass, with the known extra-wrapper warning), the package contract tests (9 passed each in `claude-skills/` and `codex-skills/`) and `git diff --check` (pass, CRLF conversion warnings only).
- Covered the ready-package shipping path only. The imported top-level `skills/` tree and the large Gemini and ECC import were not bulk-promoted; they remain reference material until individual skills are adapted and manifest-listed.
