# AI Skills Repository Rules

Follow [Adding documentation](AGENTS.md#adding-documentation) before adding
a tracked documentation file.

## Deep Audit Routing

- Use `/deep-audit discover <scope>` for a new evidence-backed, multi-pass
  runtime efficiency or scalability audit. Other supported modes are `trace`,
  `audit`, `deepen`, `verify`, `profile`, `resume`, and `report`.
- Read the canonical Claude contract at
  `claude-skills/skills/deep-audit/SKILL.md`; resolve its references relative to
  that skill directory.
- Deep Audit is read-only toward product code by default. Do not run risky
  profiling, load, fault, restart, privileged, production, or paid activity
  without explicit authority.
- Use `/review` for a branch or PR review and `/qa` for tests and coverage.
  Inspect the code directly for bounded research, reproduce regressions before
  fixing them, and use native workflows for multi-agent campaigns.

## Package Boundary

- For each `generated_skills` entry in `skills-src/manifest.json`, edit
  `skills-src/<skill>/SKILL.src.md` and its support files. Run
  `scripts/Build-ProviderSkillPackages.ps1` for Claude, Codex and Grok, then
  `scripts/Build-ProviderSkillPackages.ps1 -Check`. Review and commit the
  generated outputs with their sources. Edit provider-owned files in place.
- Only `claude-skills/` and `codex-skills/` ship as portable packages.
  Follow the [Grok instructions](README.md#grok-skills) for direct installation.
  Author `expert-team` and its crew under `grok-skills/`. Keep them outside
  the generator and the portable manifests.
- Before changing installed skills or hooks, [check each account](docs/local-agent-skill-access.md#check-each-account).
  Resolve differences in the owning source before a refresh. Keep account
  settings, credentials and session history separate.
- Treat `codex-skills/local-hooks/devhome-lifecycle/` as the machine-local
  source for Codex lifecycle hooks, the Claude worktree and identity hooks, and
  the shared Claude/Codex Handoff Relay.
  Keep it outside the portable release and provider install manifests. Its
  plugin cache, DevHome runtime projections, enablement, and hook trust are
  separate operational state; use the source installers rather than editing or
  exporting installed copies.
  Codex Remember capture belongs to the upstream `remember@remember-dev`
  plugin; the former Windows adapter is retired.
- Treat `scripts/AiEnvironment/` as the read-only wanted-state observer for
  the effective Codex and Claude environment. `profiles/` is reviewed intent,
  `locks/` is the commit-backed promotion artifact, and
  `%MACHINE_CODE_ROOT%DevHome\state\ai-environment\*.observed.json` is generated output; never
  hand-edit the report, never mark a lock `accepted` from a dirty worktree, and
  do not add apply or repair paths that bypass an accepted lock.
- This repository remains read-only for Claude unless the user explicitly
  authorizes a package change.
