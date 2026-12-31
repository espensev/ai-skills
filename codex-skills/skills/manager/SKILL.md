---
name: manager
description: "Use when planning, running or checking a multi-agent campaign with tracked tasks, dependencies, worktrees or merges. Do not use for a single fix or to approve gated remediation."
---

# Manager — Multi-Agent Orchestrator

Use the Python task manager for campaign state and isolated Git worktrees for
workers. Match the requested outcome to one workflow. Stop at the requested
boundary even when the backend can advance further.

| Request | Invocation | Outcome |
|---|---|---|
| Check progress, dependencies or what is ready, or invoke `$manager` alone | `$manager status` | Report the last saved snapshot by default |
| Inspect a project's structure | `$manager analyze` | Report relevant planning data |
| Design a campaign or prepare specs for review | `$manager plan <description>` | Return the draft and requested specs before approval or launch |
| Execute a campaign end to end | `$manager go <description>` | Verify the integrated result or identify the blocker |
| Launch specific workers or advance ready work | `$manager run <letters>` or `$manager next` | Finish the authorized assignments |
| Integrate completed work or validate integration | `$manager merge` or `$manager verify` | Report the requested phase's results |
| Add one worker to the campaign | `$manager new <name> [scope]` | Register it and fill its spec |
| Accept or reject an agent's result in campaign state | `$manager review <agent>` | Record the verified decision |

Explicit review and approval gates take precedence. Use `audit-gated-subagents`
for independent audit and remediation gates. If the user requires review
before any dispatch, launch zero agents until that review and any required
approval are complete. For a critique alone, use the separate `review` skill.
For an authorized execution request, continue through independent work without
seeking the same permission again.

## Project configuration

Read `.codex/skills/project.toml` and the conventions in
`[project].conventions` (default `AGENTS.md`). Resolve relative paths from the
project root. Backend examples use `python scripts/task_manager.py`.

| Setting | Default | Content |
|---|---|---|
| `[paths].state` | `data/tasks.json` | Saved runtime state |
| `[paths].plans` | `data/plans` | Authoritative plan JSON |
| `[paths].specs` | `agents/` | Agent specs |
| `[paths].tracker` | `live-tracker.md` | Verified work, when enabled |

## Command: `status`

For a read-only progress request, read the existing `[paths].state` JSON
directly. Label the result **last saved snapshot** and include `updated_at`
when present. Summarize the relevant `tasks`, their `status` and `deps`, and
the `execution_manifest` for the requested campaign. Distinguish recorded
reservations from confirmed live workers. If the snapshot is missing, invalid
or mismatched, report the gap without creating or repairing it.

Use `python scripts/task_manager.py status --json` only when refreshing
campaign state is authorized. Both `status` and `status --json` synchronize
specs and tracker data and can write state. `--json` controls formatting.
`sync`, `graph`, `ready` and `next` also synchronize state. Do not run any
of them for read-only inspection. Derive a dependency view from saved
`deps` instead.

## Command: `analyze`

Use `python scripts/task_manager.py analyze --json` for file inventory,
module boundaries, imports, project graph, conflict zones and
`analysis_v2.planning_context`. Analysis can update the cache.

## Command: `plan`

Read `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md` (the consolidated
planning contract, v1 plan schema, and planning handoff — replacing the former
local `.codex/skills/planning-contract.md` and `references/planning-handoff.md`).
For a saved campaign, run `plan preflight` before creation and use
`analysis_v2.planning_context` to assign dependencies and exclusive file
ownership.

If the request limits writes to a draft or spec file, save it only there.
Skip `plan create`, which syncs shared tasks and writes plan artifacts.
For a backend plan, keep the plan JSON authoritative. Derive the campaign
document and prepare the requested spec drafts. Return the draft for
plan-only work or pending review. For a read-only design, outline the plan inline without running
stateful commands. Only proceed to approval and task registration when
authorized.

## Command: `go`

Use `$manager go <description>` for authorized end-to-end execution. Backend
`go <plan-id> --json` can approve a draft, register tasks, reserve workers,
merge and verify. Never use it just to inspect status or run one phase.

Before registration and **each** backend `go`, including polls, compare the
approved IDs, dependencies and owned files with `[paths].state`, all
`agent-*-*.md` specs in `[paths].specs` and the configured tracker. Resolve
collisions before proceeding. The plan ID selects the plan. Backend `go`
can recover workers, reserve every ready task and merge all eligible done
tasks across the shared roster.

When unrelated assignments coexist, skip `go`. Use explicit IDs for
both `run` and `merge` and [verify the selected work](references/verify.md)
directly. Even `run a` syncs all specs and tracker entries and can remove
unreferenced tasks with missing specs. If a refresh would disturb unrelated
work, hold that operation and report the affected IDs.

Follow [references/go-pipeline.md](references/go-pipeline.md). Analyze,
plan, approve and execute the authorized plan, fill the generated specs,
then use the launch loop below. Continue through merge and verification.
Respect the project's delivery rules and the user's scope.

## Commands: `run` and `next`

Validate each selected spec before reserving work. Require a concrete
`## Task`, a `## Verification` command and no `TODO` placeholders. Resolve
unclear ownership or blocked dependencies before launching.

- For a bounded launch use `run a,b --json` with the requested letters.
  Use `run ready --json` only if the entire roster is in scope. Read new
  offers from `agents`.
  For `$manager next`, backend `next` reports candidates.
  Launch only workers authorized to advance. A question about what is next
  belongs to `status`.
- For a full campaign covering the entire roster, poll `go <plan-id> --json`
  after recording results and repeating the scope check.
  Dispatch only new offers in `launch.agents`. Reconcile pending reservations
  before any retry.
- Create or verify each isolated worktree and record `attach` before dispatch.
  Honor the backend model tier. Run independent workers in parallel within
  available slots. Record each `result` through the backend. Continue with
  independent assignments after failures and report completed, failed and
  blocked agents.

See [references/run-and-merge.md](references/run-and-merge.md) for the
full campaign loop, model selection, recovery and conflict handling.

## Command: `merge`

Use `merge a,b --json` for selected workers. Omitting IDs selects all done
tasks. Preflight all sources and destinations together. Stop on overlapping claims,
local changes to a target or a failed backup. Preserve unrelated work and
reconcile conflicts explicitly. A standalone `merge` changes the working tree.
Inspect the saved manifest for a status question.

Verify merged changes with configured tests and follow the authorized
delivery contract. Leave unknown lanes intact. Allow cleanup only for
uniquely attached, clean, unlocked worktrees already merged into HEAD.

## Command: `verify`

Check build, tests and readiness. Attribute any pre-existing failures with
evidence. Check each exit criterion against the authoritative plan JSON.
Do not claim that the backend proved natural-language criteria without
checking them separately. Report build and test results, criteria, stale
state, blockers, observer flags and optional follow-up audit findings.
See [references/verify.md](references/verify.md) for drift, refactor checks,
replanning and feedback.

## Commands: `new` and `review`

Use `new` to register a worker and complete its spec. For campaign acceptance,
read the spec and diff, run its checks and assess the result before recording
`complete` or `fail`. Update the tracker only for verified work. Follow
[references/tracker-and-status.md](references/tracker-and-status.md) for
commands and tracker format. Use backend commands for all runtime changes.
