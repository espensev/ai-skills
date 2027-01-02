# Campaign Skills

Portable Claude Code skills and the campaign runtime for projects that use
`scripts/task_manager.py`.

This source package contains the installable skill docs, the
`task_manager.py` backend, and the portability tests that consumer repos can
vendor into their own `.claude/skills` runtime tree.

## Package Layout

| Path | Purpose |
|---|---|
| `skills/<skill>/SKILL.md` | Installable skill definitions |
| [`agent-definitions/`](agent-definitions/README.md) | Claude worker assignments, verdicts and read-only comparison instructions |
| `analysis-schema.md` | Optional analysis schema reference for `analysis_v2` |
| `project.toml.template` | Config template rendered into `.claude/skills/project.toml` by `init --force` |
| `pyproject.toml` | Local validation and development tooling config |
| `CLAUDE.md` | Package development conventions |
| `scripts/task_manager.py` | Backend CLI copied into the target repo `scripts/` directory |
| `scripts/memory_audit.py` | Memory audit CLI copied into the target repo `scripts/` directory |
| `scripts/analysis/` | Analyzer provider runtime copied into the target repo `scripts/` directory |
| `scripts/hooks/` | Optional Claude hook scripts and settings template copied into the target repo `scripts/` directory |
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
| `.github/workflows/validate.yml` | Package validation pipeline |

The shared planning contract, v1 plan schema, and planning handoff live in DevHome at `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md`.

## Skills

| Skill | Command | Purpose |
|---|---|---|
| Handoff | `/handoff` | Verify earlier state and resume the requested work |
| Browser Control | `/browser-control` | Operate the selected DevHome browser session |
| Docs Sync | `/docs-sync` | Check documentation against code |
| QA | `/qa` | Run tests, coverage, triage failures, and optional configured smoke checks |
| Land | `/land` | Stage, commit, and push with smart file classification |
| Diagnosing Bugs | `/diagnosing-bugs` | Build a red-capable feedback loop, reproduce/minimize the symptom, fix, and verify hard bugs or regressions |
| Review | `/review` | Review branch, staged, or working-tree diffs against standards, specs, and regression risk |
| Usage Stats | `/usage-stats` | Analyze token/cost/budget usage, session/tool activity, and agent performance, preferring measured telemetry data when available |
| Memory Management | `/memory-management` | Govern auto-memory: typed write schema, locality routing, index budget, and audits |
| Deep Audit | `/deep-audit` | Trace runtime costs and lifecycle, reconcile conflicting evidence and resume the next actionable decision. Keep the entire skill directory together for mode selection. |
| Skill Authoring | `/skill-authoring` | Create and revise Agent Skills with focused discovery metadata, progressive disclosure, and package wiring |
| [Project Workers](skills/project-workers/README.md) (source only) | `/project-workers` | Coordinate named project agents and verify their results. Requires explicit project setup. |

`devhome-shell-verify` is a source-only DevHome shell recipe, generated from the same
source as the Codex version. It separates source tests from installed console
acceptance. Maintain its existing local copy with the explicit opt-in commands
in [Local Agent Skill Access](../docs/local-agent-skill-access.md#maintain-the-local-devhome-verification-recipe).

`refine-doc-tree` is a source-only skill generated from the same source as the
Codex and Grok versions. It improves a folder of documents one bounded pass at
a time and keeps a ledger under that folder. Install it with the same opt-in
route: `.\scripts\Install-AgentSkills.ps1 -Provider Claude -ClaudeTargets (Join-Path $env:CLAUDE_CONFIG_DIR 'skills') -SkillNames refine-doc-tree -AllowSourceOnly`.

## Workflow

Run the campaign CLI from a consumer checkout. For example,
`python scripts/task_manager.py plan create "Extract storage layer"` creates a
draft. The runtime prints the commands for adding agents and finalizing the
plan. Its `verify` command validates build, tests, and readiness. See the
[command lifecycle](docs/program-flow.md) for the approval and execution steps.

## Installation

The skill installer excludes Claude worker definitions. To compare them with
the selected `CLAUDE_CONFIG_DIR`, run `python -B scripts/compare_claude_agents.py`
from the Ai-Skills repository root. See the [assignment guide](agent-definitions/README.md)
for write scope, commit holds and handling a BLOCKED verdict.

### Per-project install

Run the following from the Claude package root with the consumer Git checkout
as the first shell argument.

```bash
project_root=$(git -C "$1" rev-parse --show-toplevel) || exit 1
mkdir -p "$project_root/.claude/skills" "$project_root/scripts"

for d in skills/handoff skills/land skills/qa; do
  cp -r "$d" "$project_root/.claude/skills/"
done

# Optional skills
for d in \
  skills/browser-control \
  skills/deep-audit \
  skills/diagnosing-bugs \
  skills/docs-sync \
  skills/memory-management \
  skills/review \
  skills/skill-authoring \
  skills/usage-stats; do
  cp -r "$d" "$project_root/.claude/skills/"
done

cp project.toml.template "$project_root/.claude/skills/"
cp scripts/task_manager.py "$project_root/scripts/"
cp scripts/memory_audit.py "$project_root/scripts/"
cp -r scripts/analysis "$project_root/scripts/"
cp -r scripts/task_runtime "$project_root/scripts/"

cd "$project_root" || exit 1
python scripts/task_manager.py init --force
```

`init --force` renders `.claude/skills/project.toml`, creates the runtime state
directories, and writes a stub conventions file at the configured
`[project].conventions` path when it is missing.

If you also want the analysis schema reference doc in the installed tree, copy
`analysis-schema.md` into `"$project_root/.claude/skills/"`.

### Global install

```bash
skill_root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
mkdir -p "$skill_root"

for d in skills/handoff skills/land skills/qa; do
  cp -r "$d" "$skill_root/"
done

# Optional skills
for d in \
  skills/browser-control \
  skills/deep-audit \
  skills/diagnosing-bugs \
  skills/docs-sync \
  skills/memory-management \
  skills/review \
  skills/skill-authoring \
  skills/usage-stats; do
  cp -r "$d" "$skill_root/"
done

cp project.toml.template "$skill_root/"
```

The `init --force` command renders `.claude/skills/project.toml` from
`project.toml.template` using local project detection. Generate that file per
consumer repo; do not ship a populated `project.toml` from this package. It
also creates a stub conventions file if the configured path does not exist yet.

## Configuration

All project-specific values live in `.claude/skills/project.toml`. Ship
`project.toml.template`, then let `python scripts/task_manager.py init --force`
generate the real config in the consumer repo.

Minimal working configuration:

```toml
[project]
name = "My App"
conventions = "CLAUDE.md"

[commands]
test = "python -m pytest tests/ -q"
# test_fast = "python -m pytest tests/ -q -k 'not slow'"
# test_full = "python -m pytest tests/ -q"
```

`test_fast` and `test_full` are optional profile-specific overrides for
`python scripts/task_manager.py verify --profile fast|full`; when they are not
set, the runtime falls back to `[commands].test`.

The base planning surface contains 13 standard plan elements. For refactor plans,
elements `R1`, `R2`, and `R3` are added on top
of that shared contract.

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
| `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md` | Consolidated planning contract and v1 plan schema (optional local override at `.claude/skills/planning-contract.md`) |
| `.claude/skills/project.toml` | Generated project-local config |
| `scripts/task_manager.py` | Backend command surface |
| `scripts/memory_audit.py` | Memory audit command surface |
| `scripts/analysis/*.py` | Analyzer provider/runtime modules |
| `scripts/task_runtime/*.py` | Internal runtime support modules used by `task_manager.py` |
| `data/tasks.json` | Runtime task state |
| `data/plans/plan-*.json` | Authoritative machine-readable campaign plans |
| `docs/campaign-*.md` | Human-readable campaign records |
| `agents/agent-{letter}-{name}.md` | Per-agent task specifications |
| `live-tracker.md` | Human-readable progress tracker |

## Validation

Package validation should prove both the package layout and the installed
runtime flow:

- static doc and path contract checks
- `task_manager.py` portability tests
- clean-room install smoke using the documented install flow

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
- `docs/config-reference.md`
- `docs/program-flow.md`

## Requirements

- Claude Code CLI
- Python 3.10+
- Git
- Project-specific test/build tools referenced from `[commands]`

The Python runtime under `scripts/` has no pip dependencies; it uses only the
Python standard library.

## References

- `docs/skill-portability-notes.md`
- [references/execution-model.md](references/execution-model.md)
- `tests/`
