# AI Skills Repository Rules

## Adding documentation

Update existing documentation by default. Add a file when a future reader has
a lasting need that existing material cannot meet. Prefer a test, schema, or
command help when it answers the question. Keep one-off plans, progress,
investigations, and handoffs in the issue, PR, or work tracker. Move
lasting decisions and procedures to their existing home. Link to the
authoritative source for details that change.

Record these answers for each new tracked document in the PR. For direct
pushes, use the commit message or a linked work item.

1. **Need.** Who needs it, when, and what mistake or delay would it prevent?
2. **Placement.** What did you search? Why would updating or linking from the
   closest existing section fall short?
3. **Accuracy.** What code, test, decision, or observed result supports it?
   For procedures, state the expected result and what you verified. Flag
   untested steps.
4. **Discovery.** Where will readers find it while doing the task? Add the
   link in the same change.
5. **Maintenance.** Who owns it? What change would trigger an update or removal?

Cite any file requirement in place of the answers it settles. For automatic
discovery, name the tool in place of a link. Review required generated copies
with their source. Name the source and regeneration command, and run the
relevant generation check.

Reviewers follow the entry point, check for overlap, and verify the key claim
or procedure. Resolve missing or weak answers before merging or pushing directly.
Check local links, assets, and path case with the repository's available checks.
Fix incoming links and remove superseded guidance when moving or replacing
documents.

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

- For each `generated_skills` entry in `skills-src/manifest.json`, edit
  `skills-src/<skill>/SKILL.src.md` and its support files. Run
  `scripts/Build-ProviderSkillPackages.ps1` for Claude, Codex and Grok, then
  `scripts/Build-ProviderSkillPackages.ps1 -Check`. Review and commit the
  generated outputs with their sources. Edit provider-owned files in place.
- Only `claude-skills/` and `codex-skills/` ship as portable packages.
  Follow the [Grok instructions](README.md#grok-skills) for direct installation.
  Author `expert-team` and its crew under `grok-skills/`. Keep them outside
  the generator and the portable manifests.
- Author ZCode workers under `zcode-skills/agent-definitions/`. The six
  shared workers are generated from the Claude definitions by
  `scripts/build_zcode_agents.py`; edit them there or in `source.json`, then
  regenerate and run `--check`. `scripts/Sync-ZCodeAgents.ps1` projects the
  folder into the ZCode home and removes nothing. Keep the folder outside
  the skill generator and the portable manifests.
- Before changing installed skills or hooks, [check each account](docs/local-agent-skill-access.md#check-each-account).
  Resolve differences in the owning source before a refresh. Keep account
  settings, credentials and session history separate.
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
  `%MACHINE_CODE_ROOT%DevHome\state\ai-environment\*.observed.json` is generated output; never
  hand-edit the report, never mark a lock `accepted` from a dirty worktree, and
  do not add apply or repair paths that bypass an accepted lock.
