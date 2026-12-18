# `verify` — Post-Merge Validation

Validates the merged codebase and assesses readiness for the next campaign.
Runs autonomously after backend `go` reaches merge completion (or standalone
any time). For a read-only assessment of saved results, use phases 3 and
6 with the supplied evidence. Return feedback inline. Skip execution,
state cleanup and writes to logs or reports.

Read the provider context's `project.toml` for the project's build/test/compile
commands.

Backend `verify <plan-id> --json` performs recovery and sync, evaluates
**all** task and merge statuses, and writes the shared execution manifest.
For a mixed roster, run the configured checks directly and inspect the
selected tasks' results and merge records. Report those findings separately
from any backend gate. Leave unrelated records intact.

### Phase 1: Build + compile checks

Run the compile command from `[commands].compile` in project.toml (with `{files}`
expanded to the active plan's owned files). If `[commands].build` is configured,
run that too.

Report any failures immediately.

### Phase 2: Full test suite

Run the test command from `[commands].test` in project.toml. If you explicitly
request `verify --profile fast` or `verify --profile full`, the backend will
prefer `[commands].test_fast` or `[commands].test_full` when configured and
fall back to `[commands].test` otherwise.

All tests must pass. If failures exist, report them with file:line and the
failing assertion. Do not proceed to Phase 3 until builds and tests are green
(or failures are clearly pre-existing).

### Phase 3: Exit criteria verification

For a read-only report, inspect the saved canonical plan JSON or its
captured criteria output. Loading task state can write migrations. For
authorized verification, get the exit criteria with this command.

```bash
python scripts/task_manager.py plan criteria <plan-id> --json
```

Check the returned `plan_id` against the requested campaign.
If the plan cannot be matched or has no criteria, report the gap and
leave acceptance unverified. Never reconstruct criteria from markdown.

Record the plan ID and merged revision. For each canonical criterion, inspect
the merged source or run a permitted check that exercises it. Reuse relevant
results from phases 1 and 2 on that revision. A worker summary alone cannot
establish acceptance.

| Criterion as written | PASS / FAIL / UNVERIFIED | Observed file:line or command and result | Remaining check |
|---|---|---|---|

Use PASS for demonstrated behavior, FAIL for a demonstrated violation and
UNVERIFIED for missing, stale or inconclusive evidence. Report the backend
command/task result separately. Even with a green backend, withhold full
acceptance while any criterion failed or remains unverified.

### Phase 4: Optional drift follow-up

If you need deeper drift review, treat it as a follow-up audit rather than part
of the backend pass/fail gate. Good manual follow-ups include campaign markdown
drift, tracker inconsistencies, and conventions docs that no longer match the
codebase.

### Phase 5: Stale state cleanup

Refresh only when the full roster is in scope and sync is authorized.
Otherwise inspect the saved state directly.

```bash
python scripts/task_manager.py sync
```

Then check for:
- Reconcile running tasks with their workers and reservations before any reset or retry. A missing path alone does not prove a worker stopped.
- Report and retain unknown or unregistered worktrees. Leave cleanup to the runtime, which requires a unique task attachment to the original clean, unlocked checkout and a branch tip already merged into the receiving HEAD. Never force removal or branch deletion.
- Draft plans that were never executed — report for cleanup consideration

### Phase 6: Readiness report

Produce a summary with:

- **Build status**: pass/fail
- **Test status**: N passed, N failed
- **Exit criteria** with the evidence table and separate backend gate result
- **Drift findings**: optional follow-up audit findings, if any
- **Stale state**: items cleaned up (or "none")
- **Blockers**: anything that would prevent the next `go` from succeeding
- **Observer flags**: if `data/observations.jsonl` contains recent `blocker` (warning), `regression` (failure), or `workaround` (warning/debt) observations
- **Feedback handoff**: which findings should stay local, enter the
  observation log, or become eval cases — recorded for future planning, not just
  mentioned in the current report

### Refactor-aware verification

When the active plan includes refactor elements (R1, R2, R3 from the planning
contract's refactor mode), verify adds these checks:

- **R2 — Behavioral invariants:** For each invariant listed in the plan, confirm
  the behavior is preserved (run the test or command that exercises it). Report
  any broken invariant as a verify failure.
- **R3 — Rollback strategy:** Confirm the rollback mechanism described in the
  plan is still viable (e.g., the backup branch exists, the migration has a
  down path). Report as a warning if rollback readiness cannot be confirmed.

### Integration with `go`:

The `go` command's full lifecycle is: `plan` → backend `go` → `merge` → `verify`.
If `verify` finds test failures or build errors after merge, it reports them
but does not attempt auto-fixes (that would exceed merge scope).

### Discovery-replan during execution

If during `run` or `merge` an agent reports a blocker that requires more
research (e.g., an undocumented API, an unexpected dependency):

1. Mark the agent as `failed` with a clear reason.
2. Continue with remaining agents (standard error recovery).
3. In the final summary, recommend the `discover` skill with a targeted
   question, followed by re-planning to address the gap.

Do not pause the entire pipeline for discovery — complete what can be completed,
then report what needs further research.

### Optional durable feedback

If the repo already keeps an observation log, or the user explicitly asks for a
feedback trail:

- record evidence-backed blockers, regressions, and drift in
  `data/observations.jsonl`
- refresh `docs/observer/project-intelligence.md` when the summary is stale
- append recurring blocker/regression patterns to the observation log so the
  next campaign starts from better evidence
- where the repository provides an observation-to-eval converter, convert those
  patterns into eval cases with it; if the converter is not present (for
  example a skills-only install without the runtime files), record the
  eval-case candidate in the observation entry or report instead.
