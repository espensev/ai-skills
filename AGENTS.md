# AI Skills Repository Rules

## Deep Audit Routing

- Use `deep-audit` for evidence-backed, multi-pass runtime efficiency or
  scalability audits that reconstruct real execution paths across CPU,
  allocation and retention, I/O, concurrency, queues, retries, scheduling, and
  lifecycle behavior.
- Read the canonical Codex contract at
  `codex-skills/skills/deep-audit/SKILL.md`; resolve its references relative to
  that skill directory.
- Deep Audit is read-only toward product code by default. Do not run risky
  profiling, load, fault, restart, privileged, production, or paid activity
  without explicit authority.
- Route ordinary branch or PR review to `review`, one known regression with a
  requested fix to `diagnosing-bugs`, bounded feasibility research to
  `discover`, tests and coverage to `qa`, and security assessment to a
  security-specific workflow. Route parallel audit/remediation, approval gates,
  and implementation ownership to `manager` or another orchestration workflow.

## Package Boundary

- Treat `codex-skills/` and `claude-skills/` as the provider package surfaces.
  For entries in `skills-src/manifest.json` under `generated_skills`, author
  `skills-src/<skill>/SKILL.src.md` and its support files, then run
  `scripts/Build-ProviderSkillPackages.ps1`; the provider copies are committed
  build outputs. Check them with `Build-ProviderSkillPackages.ps1 -Check`.
  Other skills and package runtime files are authored in their provider
  package. Do not create another full repo-local copy merely for discovery.
- Preserve unrelated dirty-worktree changes and keep package docs, manifests,
  eval cases, tests, and installed-root guidance aligned when changing a skill.
- Treat `codex-skills/local-hooks/devhome-lifecycle/` as a machine-local source
  authority, not a portable package entry. Keep it out of `release-manifest.json`
  and both provider install manifests; reconcile its Codex plugin/runtime and
  Claude projections (Handoff Relay, worktree and identity hooks) through their
  source installers, never by
  editing installed copies or Codex hook-trust state. Keep production
  lifecycle state on the same physical DevHome root; ambient
  `CODEX_HOME` is not authority to relocate it.
  Codex Remember capture belongs to the upstream `remember@remember-dev`
  plugin; the former Windows adapter is retired.
- Treat `scripts/AiEnvironment/` as the read-only wanted-state observer for
  the effective Codex and Claude environment. `profiles/` is reviewed intent,
  `locks/` is the commit-backed promotion artifact, and
  `D:\DevHome\state\ai-environment\*.observed.json` is generated output; never
  hand-edit the report, never mark a lock `accepted` from a dirty worktree, and
  do not add apply or repair paths that bypass an accepted lock.
