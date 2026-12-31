# Review - Skill Metadata and DevHome Sync

**Date:** 2026-06-27
**Surface:** ready skill packages, legacy Gemini adapter, and local Codex/Claude skill roots
**Verdict:** PASS

> **Historical record.** The Gemini surface described below was removed on
> 2026-08-09. Findings remain valid only for the June audit state.

Full text through 2026-08-09: git show de057c5:docs/reviews/review-2026-06-27-skill-devhome-audit.md

## Findings

High: none. Medium: none.

- Low, [axis: skill-discovery]: several manifest-listed skills had useful trigger guidance only in the body or implicit in terse descriptions; `scripts/Test-ReadyPackages.ps1` first failed on `worktree-preflight` in both `codex-skills` and `claude-skills`. A model-invoked skill can be missed if its `description` does not expose when it should trigger.

## Outcome

- Ready-package frontmatter descriptions gained explicit `Use when`, `Use for` or `Use before` trigger phrasing, starting with `manager`, `ship`, `observer`, `worktree-preflight` and related shared ops skills. The Antigravity adapter and the legacy Gemini adapter got the same cleanup, Gemini staying legacy and outside the default ready export.
- Added a ready-package validation check that fails a manifest-listed skill whose `SKILL.md` frontmatter lacks a discoverable trigger phrase.
- Refreshed the local Codex and Claude skill roots in the user homes and under `D:\DevHome\state` with `.\scripts\Install-AgentSkills.ps1 -Provider Both -Force`. `D:\DevHome\state\agents\skills` was not overwritten: it is a broader shared provider inventory, and the repo installer targets the Codex and Claude package roots.
- Verified with `.\scripts\Test-ReadyPackages.ps1` (pass, including export smoke), the package contract tests for Codex and Claude (18 tests), `git diff --check` (CRLF conversion warnings only) and a spot-check of the copied frontmatter in the DevHome and user-home skill roots. `quick_validate.py` under DevHome could not run because `PyYAML` was not installed; the repo-owned ready-package gate covers the package and export contracts used for this pass.
