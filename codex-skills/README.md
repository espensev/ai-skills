# Codex Campaign Skills

A portable package for the generic multi-agent campaign skill stack and
adjacent engineering skills used by Codex.

This source package contains the installable skill docs, the
`task_manager.py` backend, and the portability tests that consumer repos can
vendor into their own `.codex/skills` runtime tree.

The same source tree also contains one deliberately non-portable companion at
`local-hooks/devhome-lifecycle/`. It is the controller-specific source for the
local `devhome-lifecycle@ai-skills` plugin and DevHome hook projection; it is
not included in this package's install manifest, exported skill count, or
consumer-repo copy instructions.

## Package Layout

| Path | Purpose |
|---|---|
| `skills/<skill>/SKILL.md` | Installable skill definitions |
| `analysis-schema.md` | Optional analysis schema reference for `analysis_v2` |
| `project.toml.template` | Config template rendered into `.codex/skills/project.toml` by `init --force` |

The shared planning contract, v1 plan schema, and planning handoff live in DevHome at `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md`.
| `pyproject.toml` | Local validation and development tooling config |
| `AGENTS.md` | Package development conventions |
| [`agent-definitions/`](agent-definitions/README.md) | Codex worker files generated from the Claude agent definitions, with check and compare commands |
| `scripts/task_manager.py` | Backend CLI copied into the target repo `scripts/` directory |
| `scripts/observe_to_eval.py` | Optional observer-to-eval promotion helper copied into the target repo `scripts/` directory |
| `scripts/skill_feedback_loop.py` | Optional skill feedback prioritization helper copied into the target repo `scripts/` directory |
| `scripts/analysis/` | Analyzer provider runtime copied into the target repo `scripts/` directory |
| `scripts/task_runtime/` | Internal runtime support package copied into the target repo `scripts/` directory |
| `scripts/task_models.py` | TypedDict contracts used by tests and local tooling |
| `scripts/task_constants.py` | Shared status constants and symbols for local tooling/tests |
| `docs/skill-portability-notes.md` | Handoff notes and package/install guidance |
| `docs/file-map.md` | Reference map of runtime and package files |
| `docs/config-reference.md` | Config and init reference |
| `docs/program-flow.md` | End-to-end command/runtime lifecycle reference |
| `docs/reports/` | Validation checklists and revalidation reports |
| `examples/` | Example plan artifacts and bridge scripts |
| `tests/` | Portability and runtime verification tests |
| `local-hooks/devhome-lifecycle/` | Source-only local plugin and DevHome lifecycle hook authority; excluded from portable installs and exports |
| `.github/workflows/validate.yml` | Package validation pipeline |

Select or refresh that machine-local companion only from the Ai-Skills
repository root:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount account3
```

That root command keeps source acquisition separate from convergence. The
plugin account defaults to `main`, at `D:\DevHome\state\codex`; an explicit
account selects its existing home under `D:\DevHome\state\codex-accounts` for
plugin registration and cache. Ordinary skill destinations keep their existing
selection rules. The lifecycle runtime remains at `D:\DevHome\state\codex`
regardless of plugin account or ambient `CODEX_HOME`. Plugin enablement and hook
trust remain Codex-managed, user-reviewed state. See
[`local-hooks/devhome-lifecycle/README.md`](local-hooks/devhome-lifecycle/README.md)
for its operator contract.

## Skills

| Skill | Command | Purpose |
|---|---|---|
| Manager | `$manager` | Plan, launch and merge parallel work, then verify each exit criterion against the merged revision |
| Handoff | `$handoff` | Verify prior state and report or continue as requested |
| Discover | `$discover` | Research codebase before planning (supports optimization discovery) |
| QA | `$qa` | Run tests, coverage, triage failures, and optional configured smoke checks |
| Land | `$land` | Preview, commit, push existing commits or deliver scoped changes |

### Optional Engineering Skills

These installable extras include guidance and, where needed, supporting tools.

| Skill | Trigger | Purpose |
|---|---|---|
| Audit-Gated Subagents | auto | Map scope in PASS 0, assign disjoint edits and check independent evidence and coverage before approving each gate |
| Browser Control | auto | Inspect and operate the selected DevHome browser |
| Codex State Cleanup | auto | Audit, compress, and safely prune native memory, archived sessions, databases, caches, logs, and temporary Codex state |
| Deep Audit | auto | Trace runtime costs and lifecycle, reconcile conflicting evidence and resume the next actionable decision. Keep the entire skill directory together for mode selection. |
| Diagnosing Bugs | auto | Build a red-capable feedback loop, reproduce/minimize the symptom, fix, and verify hard bugs or regressions |
| Docs Sync | auto | Check documentation against current code |
| Grand Sweep | auto | Run and resume ZCode crew audits. Report closure, coverage and verdict separately. Terminal failures or reported gaps require `PARTIAL` |
| Memory Management | auto | Govern explicit updates to native Codex memory, keep generated registries read-only, enforce index budgets, and label controller/target machine provenance |
| Repository Conventions | auto | Follow the target repo first, with fallback playbooks for API/backend/frontend structure, Playwright E2E, current research, and bounded local cycles |
| Review | auto | Review diffs, plans and handoffs inline by default |
| Skill Authoring | auto | Create and revise Agent Skills with focused discovery metadata, progressive disclosure, and package wiring |
| Usage Stats | auto | Analyze tokens, costs, budgets, forecasts, session/tool activity, and agent performance, preferring measured telemetry API data when available |

The source-only `$project-workers` skill coordinates a shared change using five project role templates.
See `codex-skills/skills/project-workers/README.md` in the Ai-Skills source checkout.
Select it explicitly for one project. Agent registration stays separate.

[`$refine-documents`](https://github.com/espensev/ai-skills/blob/main/codex-skills/skills/refine-documents/SKILL.md)
tightens a guide, plan or decision record while preserving links, evidence and
limits. Use `$refine-documents docs/setup.md draft only` to preview a rewrite.
To install this source-only skill, run the following from the Ai-Skills
checkout. It targets `CODEX_HOME` when set and `$HOME/.codex` otherwise.

```powershell
$codexHome = if ([string]::IsNullOrWhiteSpace($env:CODEX_HOME)) {
    Join-Path $HOME '.codex'
} else {
    $env:CODEX_HOME
}
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexTargets (Join-Path $codexHome 'skills') -SkillNames refine-documents -AllowSourceOnly
```

[`$refine-doc-tree`](https://github.com/espensev/ai-skills/blob/main/codex-skills/skills/refine-doc-tree/SKILL.md)
improves a whole folder of documents one bounded pass at a time and keeps a
ledger under that folder, so each pass resumes where the last one stopped.
Use `$refine-doc-tree docs` for a pass or `$refine-doc-tree docs survey` for a
read-only report. The source-only skill is generated for Claude, Codex and
Grok and ships `scripts/inventory.ps1`, which needs PowerShell 7. Install it
the same way as `$refine-documents`, with `-SkillNames refine-doc-tree`.

`telemetry-live-ops` remains an explicit source-only skill; it depends on
machine-local telemetry deployment details and is not copied by the provider
package installer.

`devhome-shell-verify` is the source-only DevHome shell recipe shared with Claude. It
distinguishes source tests from installed console acceptance. Its existing
local discovery root is maintained through the explicit opt-in commands in
[`Local Agent Skill Access`](../docs/local-agent-skill-access.md#maintain-the-local-devhome-verification-recipe),
not through full package installs or portable exports.

## Workflow

Select the requested stage. For a read-only progress check, inspect the
last saved `[paths].state` file (default `data/tasks.json`). The backend
`status --json` command refreshes state and may write changes.

```text
$discover <question>        -> inline findings or an authorized saved report
$manager plan <description> -> draft plan and specs for review
$manager run ready          -> reserves and launches authorized ready agents
$manager merge              -> merges agent work into main
$manager verify             -> validates build, tests, and readiness
$qa run                     -> run test suite
$land commit                -> stage and commit changes
```

For end-to-end autonomous execution:

```text
$manager go "Add feature X"
```

For phased refactors:

```text
$manager plan "Design a phased storage-layer refactor"
```

## Installation

### Per-project install

This installs the runtime files into a consumer repo. The target runtime layout
is different from this package layout.

```bash
mkdir -p <project>/.codex/skills
mkdir -p <project>/scripts

for d in skills/discover skills/handoff skills/land skills/manager skills/qa; do
  cp -r "$d" <project>/.codex/skills/
done

# Optional engineering skills
for d in \
  skills/audit-gated-subagents \
  skills/browser-control \
  skills/codex-state-cleanup \
  skills/deep-audit \
  skills/diagnosing-bugs \
  skills/docs-sync \
  skills/grand-sweep \
  skills/memory-management \
  skills/repo-conventions \
  skills/review \
  skills/skill-authoring \
  skills/usage-stats; do
  cp -r "$d" <project>/.codex/skills/
done

cp project.toml.template <project>/.codex/skills/
cp scripts/task_manager.py <project>/scripts/
cp -r scripts/analysis <project>/scripts/
cp -r scripts/task_runtime <project>/scripts/

cd <project>
python scripts/task_manager.py init --force
```

`init --force` renders `.codex/skills/project.toml`, creates the runtime state
directories, and writes a stub conventions file at the configured
`[project].conventions` path when it is missing.

If you also want the analysis schema reference doc in the installed tree, copy
`analysis-schema.md` into `<project>/.codex/skills/`.

### Global install

```bash
mkdir -p ~/.codex/skills

for d in skills/discover skills/handoff skills/land skills/manager skills/qa; do
  cp -r "$d" ~/.codex/skills/
done

# Optional engineering skills
for d in \
  skills/audit-gated-subagents \
  skills/browser-control \
  skills/codex-state-cleanup \
  skills/deep-audit \
  skills/diagnosing-bugs \
  skills/docs-sync \
  skills/grand-sweep \
  skills/memory-management \
  skills/repo-conventions \
  skills/review \
  skills/skill-authoring \
  skills/usage-stats; do
  cp -r "$d" ~/.codex/skills/
done

cp project.toml.template ~/.codex/skills/
```

The `init --force` command renders `.codex/skills/project.toml` from
`project.toml.template` using local project detection. Generate that file per
consumer repo; do not ship a populated `project.toml` from this package. It
also creates a stub conventions file if the configured path does not exist yet.

## Configuration

All project-specific values live in `.codex/skills/project.toml`. Ship
`project.toml.template`, then let `python scripts/task_manager.py init --force`
generate the real config in the consumer repo.

Minimal working configuration:

```toml
[project]
name = "My App"
conventions = "AGENTS.md"

[commands]
test = "python -m pytest tests/ -q"
# test_fast = "python -m pytest tests/ -q -k 'not slow'"
# test_full = "python -m pytest tests/ -q"
```

`test_fast` and `test_full` are optional profile-specific overrides for
`python scripts/task_manager.py verify --profile fast|full`; when they are not
set, the runtime falls back to `[commands].test`.

The base planning surface contains 13 standard plan elements. For a phased refactor, also record the roadmap phase, behavioral invariants and rollback strategy (R1–R3).

Use `[analysis].mode = "basic" | "auto" | "deep"` to control provider
selection. `basic` runs only the portable heuristic scanner. `auto` and `deep`
keep `basic` as the base layer and then try optional deep providers such as
`dotnet-cli` when they are available. You can also pin optional providers with
`[analysis].providers`, for example `["dotnet-cli"]`.

Use `[analysis].include-globs` / `[analysis].exclude-globs` to tune codebase
scanning for mixed-language repos such as C#, XAML, and C++. The analyzer emits
a `project_graph` for solution/project relationships, including `.sln`,
`.csproj`, `.wapproj`, `.vcxproj`, and `CMakeLists.txt` links, plus
startup-project inference and package manifest metadata when found. When
`dotnet-cli` applies, it also enriches `.csproj` files with MSBuild item
ownership and `package_references`, and adds NuGet package nodes to the
`project_graph`. Conflict zones are synthesized from the final merged file view,
so linked XAML or other deep-provider ownership updates feed back into planner
signals. Merge-sensitive dependency edges such as `xaml-code-behind` are also
rebuilt from the final merged file view, so ownership and dependency data stay
aligned. The merged model also derives higher-level `ui_surfaces` and
`ownership_summary` views inside `analysis_v2` for planner consumption, and now
also synthesizes a planner-facing `planning_context` that bundles analysis
health, coordination hotspots, startup/package surfaces, and ownership
summaries into one stable planning surface. The legacy output is now a
compatibility projection over `analysis_v2`, which is documented in
`analysis-schema.md`.

## Design Direction

The current architecture is intentionally schema-first and planner-first:

- `analysis_v2` is the canonical machine-facing analysis payload.
- `analysis_v2.planning_context` is the canonical planner-facing surface.
- top-level `files`, `conflict_zones`, `project_graph`, and related fields are
  maintained as compatibility projections for existing tooling.
- degraded analysis remains explicit through
  `planning_context.analysis_health`, so planner and manager flows can respond
  conservatively when optional providers are unavailable.

The installed entrypoint remains `scripts/task_manager.py`, but internal
refactors should keep moving behavior behind smaller runtime modules without
changing the consumer install layout or CLI contract.

## Runtime Layout

After vendoring, the target repo should have this runtime layout:

| Installed location | Purpose |
|---|---|
| `.codex/skills/manager/SKILL.md` | Manager skill runtime doc |
| `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md` | Consolidated planning contract and v1 plan schema (optional local override at `.codex/skills/planning-contract.md`) |
| `.codex/skills/project.toml` | Generated project-local config |
| `scripts/task_manager.py` | Backend command surface |
| `scripts/analysis/*.py` | Analyzer provider/runtime modules |
| `scripts/task_runtime/*.py` | Internal runtime support modules used by `task_manager.py` |
| `.worktrees/agent-*/` | Default Codex agent worktree root |
| `data/tasks.json` | Runtime task state |
| `data/plans/plan-*.json` | Authoritative machine-readable campaign plans |
| `docs/campaign-*.md` | Human-readable campaign records |
| `agents/agent-{letter}-{name}.md` | Per-agent task specifications |
| `live-tracker.md` | Human-readable progress tracker |

Codex runtime files live under `.codex/skills/`, while agent worktrees default
to the provider-neutral `.worktrees/` root. Recovery and merge still recognize
legacy `.claude/worktrees/` and `.codex/worktrees/` directories when present.

## Validation

Package validation should prove both the package layout and the installed
runtime flow:

- static doc and path contract checks
- `task_manager.py` portability tests
- clean-room install smoke using the documented install flow
- lightweight skill scoring via `eval/README.md` and `scripts/eval_skills.py`

## Development

For local validation in this package, install the development tooling
from `pyproject.toml`:

```bash
python -m pip install -e .[dev]
```

That installs `pytest`, `ruff`, and `mypy` for this package repo only. The
installed consumer runtime under `scripts/` remains stdlib-only.

Useful maintainer references:

- `docs/file-map.md`
- `docs/codex-launch-mapping.md`
- `docs/config-reference.md`
- `docs/program-flow.md`

## Requirements

- Codex CLI
- Python 3.10+
- Git
- Project-specific test/build tools referenced from `[commands]`

The Python runtime under `scripts/` has no pip dependencies; it uses only the
Python standard library.

## References

- `docs/skill-portability-notes.md`
- [references/execution-model.md](references/execution-model.md)
- `tests/`
