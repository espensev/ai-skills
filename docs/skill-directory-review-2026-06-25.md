# Skill Directory Review - 2026-06-25

Historical record of the review on 2026-06-25. Counts and verification notes
reflect the repository at review time: the shipped total was 78 before the
Antigravity package landed, and both the Antigravity and Gemini packages were
later retired.

Full text through 2026-08-09: git show de057c5:docs/skill-directory-review-2026-06-25.md

## Scope

Reviewed the shipped provider packages (`codex-skills/`, `claude-skills/` and
the since-retired `gemini-skills/`) and the imported reference tree under
`skills/`.

## Outcome

- Promoted a portable `review` skill into the three provider packages,
  adapted from the imported `skills/skills/in-progress/review/SKILL.md` rather
  than copied: findings labelled by axis (`standards`, `spec`, `regression`),
  each with evidence, source files kept read-only, durable findings written to
  `docs/reviews/`.
- Repointed the 14 Gemini command wrappers at the skill files under
  `gemini-skills/skills/`, because `../../docs/instructions/*.md` was absent,
  and added `review.toml`.
- Added `review` to the three provider `install-manifest.json` files and
  updated the root and provider READMEs.
- Verified with `quick_validate.py`, a local helper that never landed, the
  package contract tests (9 passed each in `codex-skills/` and
  `claude-skills/`), a manifest JSON check and an export run to a temp target.

## What still holds

- The export surface is manifest-driven. The imported `skills/` tree is a
  reference source, not an exported package.
- It was not imported wholesale: its taxonomy and invocation model differ from
  this repo's manifest-driven provider packages, and much of it would add
  overlap or non-portable assumptions.
- Future promotions should follow the same pattern used for `review`: extract
  the behavior, adapt it to the provider surface, add it to manifests, and
  validate export paths.
- The current validation entry point is `scripts/Test-ReleaseReadiness.ps1`.
