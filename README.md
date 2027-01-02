# AI Skills

**Manifest-driven skill packages for AI coding agents — ready-to-export bundles for Claude Code and Codex, plus the shared contracts and validation tooling that support them.**

The two provider packages include skills for handoffs, testing, review,
delivery and measured usage reporting. Each package's
`package/install-manifest.json` lists its exported skills and runtime files.

28 install-ready skills ship across two provider-specific packages:

| Package | Skills | What it adds |
|---|:---:|---|
| **claude-skills** | 11 | Handoffs, QA, shipping, review, debugging, documentation and analytics for Claude Code |
| **codex-skills** | 17 | Shared development skills plus repository research, campaign orchestration, gated audits and Codex maintenance |

> Counts reflect each ready package's `package/install-manifest.json`.
> Explicit `source_only_skills` entries and unmanifested imported material stay as
> reference surfaces and do not ship in ready-package exports.

### Project workers for Codex and Claude Code

Choose [`$project-workers` for Codex](codex-skills/skills/project-workers/README.md)
or [`/project-workers` for Claude Code](claude-skills/skills/project-workers/README.md).
Both source-only skills include five role templates, assignment briefs and a two-session scorecard.
Use them to split a change, recount inventories and review the final revision independently.
Installing the skill leaves standing agents and model defaults unchanged.

## Grok skills

Thirteen [Grok skills](grok-skills/skills/) are generated from the shared
sources. `expert-team` is authored there directly, and its six crew agents
live in `grok-skills/agent-definitions/`. The generator leaves both alone.
Use [`/expert-team openwork <root>`](grok-skills/skills/expert-team/references/openwork.md)
for a read-only team survey of unfinished work. Use `/handoff` for ordinary resume requests.

Copy each selected skill directory, including its support files, into the
`skills` directory under the active `GROK_HOME`. Copy the crew agents into its
`agents` directory. Check for local changes before replacing a file. Confirm
the selected files with PowerShell.

```powershell
(grok inspect --json | ConvertFrom-Json).skills |
    Select-Object name, @{Name='Path'; Expression={ $_.source.path }}
```

Kimi Code and Z.ai through Claude Code can reuse portable instructions.
Check for client-specific commands and local dependencies first. For example,
`devhome-shell-verify` requires DevHome. The release installer and exporter still target
Claude and Codex only.

## ZCode subagents

ZCode's standing team is authored in
[`zcode-skills/agent-definitions/`](zcode-skills/agent-definitions/README.md):
six workers generated from the Claude definitions and six authored for ZCode,
five of them for documentation (a survey, a refine, a prune by age, a merge of
two pages and a critic for the edit). Project the folder into the ZCode home
with `scripts/Sync-ZCodeAgents.ps1 -Apply`. The projection removes nothing,
and its contracts run in the release readiness suite.

## Quick Start

**Run the release checklist**:

```powershell
.\scripts\Test-ReleaseReadiness.ps1
```

**Validate ready packages** with manifest, export, and installer smoke checks:

```powershell
.\scripts\Test-ReadyPackages.ps1
```

**Export all ready packages** into a target folder:

```powershell
.\scripts\export-ready-skill-packages.ps1 -TargetDir ".\dist\ai-skills-ready-packages" -Force
```

[Check the installed accounts](docs/local-agent-skill-access.md#check-each-account)
and preview the proposed changes before refreshing Codex and Claude skills.
A full install can prune retired skills. Check the destination and preserve
local fixes before using `-Force`.

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Both -DryRun
```

To update selected skills in an existing provider installation:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Codex -SkillNames handoff -CodexTargets (Join-Path $env:CODEX_HOME 'skills') -Force
```

`-SkillNames` requires one provider, validates every selected name before
writing, and copies only those skill directories. It preserves other skills,
retired entries, shared contracts and runtime files. Use a full package install
when shared dependencies also need updating. Synchronize local plugins in a
separate invocation. `-DryRun` previews either mode without writing.

For Deep Audit, update the whole `deep-audit` directory together. The entry
point dispatches to separate mode files. Existing `deep-audit/v1` audits
remain readable. Resume rebuilds a missing work index from the records and
persists it only when authorized. The
[comparison exercises](docs/evaluations/deep-audit/packet.md) cover recovery,
conflicting evidence, cost modelling and a clean workload. Keep the
[scoring key](docs/evaluations/deep-audit/key.md) and
[comparison results](docs/evaluations/deep-audit/comparison.md) separate
from readers.

Compare the installed Codex and Claude roots against the manifests:

```powershell
.\scripts\Compare-AgentSkillRoots.ps1 -Provider Both -FailOnMissingOrStale
```

Package installs also prune retired standalone skill directories. The one
authoritative retirement registry, including each replacement route, is
[`scripts/retired-skills.json`](scripts/retired-skills.json); both the installer
and root comparator apply entries to the named provider, or to both when the provider is omitted.

### Measure hook cost

Measure hook outcomes, Stop-continuation duration/tokens, injected-context
size, and skill/Agent usage from local Claude Code and Codex CLI transcripts:

```powershell
python scripts/measure_hook_cost.py --days 30
```

The CLI reads `CLAUDE_CONFIG_DIR` and `CODEX_HOME` for the selected providers.
Use `--provider claude|codex` to select one and `--claude-root` or
`--codex-root` to override its directory. In `--json` output, Codex
`skill_usage` counts raw path mentions for compatibility. For audits, use
`skill_path_references` to count calls by session lineage, call ID and tool
input across the in-window records. A call can reference several skills. The
report counts repeated records and records lacking identity separately. A path
in a tool input can also come from a search, an edit or an example. Confirming
a load or a task outcome requires its corresponding result. See
[`scripts/measure_hook_cost.py`](scripts/measure_hook_cost.py) for the exact
metrics and format assumptions; tests live in
[`scripts/tests/test_measure_hook_cost.py`](scripts/tests/test_measure_hook_cost.py).

### Check automatic skill selection

Replay saved positive and negative requests with fresh provider CLI sessions
using [`scripts/run_skill_invocation_checks.py`](scripts/run_skill_invocation_checks.py).
The [runner guide](docs/skill-invocation-checks.md) covers installed-root inputs,
routing verdicts, preserved evidence, and task-result review. Live checks are
opt-in; the release gate runs deterministic tests without provider calls.

## What's Inside

### Development skills

| Skill | Purpose |
|---|---|
| **manager** (Codex) | Check a saved campaign snapshot or manage plans, launches, worktrees and integration |
| **audit-gated-subagents** (Codex) | Define audit scope and independent reviews before remediation. The owner's request is the authorization. |
| **grand-sweep** (Codex) | Run a ZCode crew audit and report closure, coverage and verdict separately |
| **handoff** | Verify earlier state and report or resume work as requested |
| **discover** (Codex) | Answer bounded codebase questions inline, with evidence and constraints |
| **qa** | Map changes to tests, run scoped or full suites, check coverage, triage failures, smoke-test a configured app (HTTP or desktop/GUI), generate regression tests |
| **diagnosing-bugs** | Build a tight red-capable feedback loop, reproduce/minimize the symptom, fix, and verify hard bugs or performance regressions |
| **review** | Review a diff, PR, plan or handoff. Return findings inline unless a saved report is requested or required and permitted |
| **land** | Preview, commit, push existing commits or deliver changes within the requested scope |

`repo-conventions` (codex-skills only) starts from the target repository's own
rules, then supplies fallback playbooks for APIs, backend/frontend structure,
Playwright E2E, current research, and bounded inspect-edit-verify cycles.

### Ops & analytics suite (shared across packages)

| Skill | Purpose |
|---|---|
| **docs-sync** | Detect and fix drift between docs and code (versions, paths, conflict markers) |
| **usage-stats** | Token/cost/budget/forecast intelligence, compact execution closeouts, session tool/agent/timeline analytics, and agent performance/cost reports — measured counters first with heuristic fallback |
| **deep-audit** | Trace runtime costs, challenge evidence and resume the next actionable decision after interruption |
| **skill-authoring** | Create or revise Agent Skills with focused discovery metadata, progressive disclosure, support files, and package wiring |

`codex-state-cleanup` (Codex only) audits, compresses, and safely prunes native
memory, archived sessions, databases, caches, logs, and temporary state under
the physical Codex home.

### DevHome browser control

`browser-control` uses DevHome-managed Opera Developer. Verify the installed
account launcher and its private headless endpoint before using MCP. An
explicit `--browser-url` must match the verified shared endpoint or the
provider profile the user selected. If MCP attachment is unclear, use the
bundled direct-CDP helper on a verified endpoint. See the Codex preflight,
configuration boundary and attended acceptance procedure in
[`CODEX-INTEGRATION.md`](codex-skills/skills/browser-control/CODEX-INTEGRATION.md).

### Usage reporting

`usage-stats` uses **measured counters first**: native Codex `token_count`
events when present, otherwise the local `ollama-telemetry` API at
`http://127.0.0.1:8099`. Its `closeout` command combines outcome, elapsed time,
tokens, execution/errors, verification, and the next risk in a compact report;
heuristic estimates remain a clearly labelled last resort.

Telemetry integration is deliberately split by portability:

- `usage-stats` ships with both provider packages.
- `telemetry-live-ops` is machine-local, points at a personal live deployment, and is not exported.
See [docs/ollama-telemetry-integration.md](docs/ollama-telemetry-integration.md) for the integration boundary.

### Machine-local ops

| Skill | Purpose |
|---|---|
| **telemetry-live-ops** | Machine-local skill that starts/verifies a live `ollama-telemetry` deployment over SSH. Retarget via `OLLAMA_TELEMETRY_*` env vars; not a portable skill. |

`telemetry-live-ops` is kept in this source repo for this workstation only. It is intentionally excluded from the install manifests and ready-package export.

### Machine-local lifecycle hooks

The source authority for the DevHome safety hooks, the Claude worktree and
identity hooks, and the shared Claude/Codex **Handoff Relay** hooks is
[`codex-skills/local-hooks/devhome-lifecycle`](codex-skills/local-hooks/devhome-lifecycle/README.md).
It remains outside the portable ready-package manifests and is available as the
`devhome-lifecycle` choice in the repository's local **AI Skills** Codex
marketplace. Its sync-only plugin hook keeps the verified
`D:\DevHome\state\codex` projection current once it is enabled and trusted,
without registering the behavior hooks twice. Codex Remember capture belongs
to the upstream `remember@remember-dev` plugin; the former Windows adapter was
retired in 0.3.1.

Handoff Relay uses each agent's synchronous `Stop` event as a compact publisher.
Codex can prepare a session-scoped draft destination on `UserPromptSubmit` and
publish a verified draft on the first Stop. Claude and unprepared Codex turns
use the two-pass Stop recovery protocol. Publication cleans and validates the
fixed evidence-labelled schema, checks the canonical hash under a project lock,
and atomically publishes the enrolled project's `remember.md`.
Nested working directories resolve to the nearest enrolled ancestor. Invalid,
oversized, or conflicting drafts are preserved and cannot overwrite newer
state.

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount account3
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeClaudeHandoffRelay.ps1
```

Use `-Provider Both` with the same `-CodexLocalPlugin` choice when the Claude
package roots should be refreshed in the same run. Re-run the command after
updating this checkout; it hash-checks the materialized plugin cache and
refreshes it only when needed, while `-Force` requests an explicit reinstall.
Source acquisition is deliberately separate, so the synchronizer never pulls,
cleans, or otherwise changes Git state.
The plugin account defaults to `main`, at `D:\DevHome\state\codex`.
`-CodexLocalPluginAccount account3` selects an existing
`D:\DevHome\state\codex-accounts\account3` home for plugin registration and cache.
The account selector does not change ordinary skill destinations. Lifecycle
runtime stays at `D:\DevHome\state\codex`, and the Claude relay projection stays
at `D:\DevHome\state\claude`; ambient home variables do not relocate them.
Plugin enablement and hook trust remain user-controlled
Codex state. After first installation or a hook command change, start fresh
agent sessions, confirm the Codex plugin is enabled, and review its definitions
in `/hooks`.

Live Remember capture is accepted separately against its upstream plugin;
lifecycle package tests do not verify it. See the
[lifecycle guide](codex-skills/local-hooks/devhome-lifecycle/README.md) for
current ownership, installation, and acceptance boundaries.

### AI environment wanted state

The read-only cross-provider observer at
[`scripts/AiEnvironment`](scripts/AiEnvironment/README.md) compares reviewed
intent, a candidate or accepted lock, and the effective Codex/Claude state. It
reports source, projection, activation, trust, compatibility, and acceptance as
separate reason-coded lanes. It exports six functions: `Get-AiEnvironmentState`,
`New-AiEnvironmentPlan`, `Test-AiEnvironment` and `Save-AiEnvironmentState`, plus
the Phase 2 lock pair `Update-AiEnvironmentLock` and `Approve-AiEnvironmentLock`.
It does not change provider configuration or apply a plan.

## Architecture

Each ready package follows a **contract-first, read-all write-scoped** design:

- Skills reference the consolidated DevHome planning contract (`%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md`) for required plan elements, schema, and agent specs
- Agents read the full repo for context but only write to explicitly scoped files
- All material claims require source evidence (file path, line number, or command output)
- Shared skills keep an equivalent workflow across providers. Declare any
  provider-specific behavior in the shared source or ownership manifest.

The export script reads `release-manifest.json` to determine which packages are
ready and applies the `portable-runtime` strategy to Claude and Codex.

## Repository Layout

```
codex-skills/       Codex package — skills, contracts, Python runtime
claude-skills/      Claude package — skills, contracts, Python runtime
grok-skills/        Grok skills for direct installation
zcode-skills/       ZCode agent definitions, projected into the ZCode home
skills-src/         Shared sources for Claude, Codex and Grok
scripts/            Export automation and cross-provider wanted-state observer
docs/               Release notes and readiness tracking
```

Shared skills are single-sourced. Every skill listed under `generated_skills` in
`skills-src/manifest.json` is authored once in `skills-src/<skill>/SKILL.src.md`
and regenerated for Claude, Codex and Grok by
`scripts/Build-ProviderSkillPackages.ps1`. Commit the generated files.
Use conditional blocks such as `{{#grok}}` … `{{/grok}}` or
`{{#claude,grok}}` … `{{/claude,grok}}` and `{{token}}` substitutions for
provider differences. Put shared support files in `skills-src/<skill>/files/`
and provider-specific files in `skills-src/<skill>/files-<provider>/`.
`Build-ProviderSkillPackages.ps1 -Check` verifies all three outputs byte for
byte. The provider-owned shared skills are listed in
`provider_owned_shared_skills` and each has a reason in
`declared_provider_forks`. The two `project-workers` skills use different agent
formats and permission rules. Each provider also maintains its own machine-local
`telemetry-live-ops` guide. Every shared pair that is neither
generated nor declared fails the release gate:
`scripts/Compare-ProviderSkillParity.ps1 -FailOnUndeclaredFork` exits non-zero
on an undeclared fork, and on a generated pair whose `description:` diverges
without a `{{#claude}}` / `{{#codex}}` block in the canon declaring it.

## License

[MIT](LICENSE) - Espen Severinsen
