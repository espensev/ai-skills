# Skill and agent evidence review, 2026-12-18

## What failed

The interrupted branch had 36 Codex and 16 Claude mock responses. All 52
passed. Keeping selection, review label, files and command history intact,
replacing just the answer with the required keywords still passed 17 Codex
and 5 Claude cases. Replacing just the command outputs with `ok` passed the
same 22. Empty strings already failed. This measures the scorer's ability
to reject weak answers. It gives no estimate of provider success rates.

The integrated suite also includes two independent review and acceptance
cases from `687a23f`. All 38 Codex and 16 Claude positive examples pass.
None of the 54 keyword substitutions pass. Across 106 recorded steps, each
individual omission, blank output, generic output or wrong exit status now
fails with the rest of the evidence intact.

## How usage informed the changes

`python -B scripts/measure_hook_cost.py --days 30` used the selected
`CLAUDE_CONFIG_DIR` and `CODEX_HOME`. These figures describe those roots
at review time. Do not pool counts across account selections.

- The 127 Claude session files included 41 handoff requests, 14 review,
  9 verify, 7 memory-management and 5 land. Of 180 Agent calls, 59 were
  critic, 39 scout, 23 QA, 20 builder and 2 review-specialist.
- The selected Codex root contained 42 interactive, 40 exec and 444 subagent
  files. There were 119 distinct calls mentioning skill paths. A path mention
  alone establishes neither selection nor execution.
- The prior session's matched sample reported 178 asynchronous launches,
  six builder briefs with commit holds and 17 of 23 QA assignments with an
  Edit call. These historical counts were not independently recounted.
  Tool use alone cannot establish whether a write was in scope. All six
  observed builder verify requests involved shell work, so the sample gives
  no reason to classify those requests as misrouting.

## Decisions and evidence

| Risk | Change | Check |
|---|---|---|
| Treating a previous blocker as current | Read the named handoff and check both the revision and present behavior. | Remove either read or change its recorded hash. |
| Repeating a review or QA procedure without a result | Name the affected path, show expected and proposed arithmetic, map tests and report gaps. Leave unsupported causes open. | Reverse the subtraction result, substitute a path or claim a cause from a failure count alone. |
| Advancing a campaign beyond its assignment | Check the shared roster before each reservation. Use explicit worker IDs for scoped launch and merge. Check individual criteria on the merged revision. | Inspect `task_runtime/orchestration.py`, `merge.py` and `verify.py` under the Codex scripts directory. The mixed-roster probe selected both workers for an unscoped merge and only A for an explicit merge. |
| Accepting a launch as completion | Require the offer, attachment, dispatch, result, merge and verification in order. Keep draft-only work separate. | Swap adjacent events, add a worker or supply an unready preflight with exit zero. |
| Confusing audit closure with complete coverage | Match lens and candidate identities, require frozen input hashes and report coverage separately from the verdict. | Exercise absent or altered receipts, mismatched verdicts and terminal gaps in `test_grand_sweep_crew.py`. |
| Treating a worker's status as proof | Clarify ownership, holds and incomplete evidence across the [six Claude definitions](../../claude-skills/agent-definitions/README.md). | Check role boundaries and compare the selected copies with `python -B scripts/compare_claude_agents.py`. All six differed during review. |

## Reproduce and interpret

Run from the repository root.

```powershell
python -B -m unittest scripts.tests.test_evaluation_evidence scripts.tests.test_codex_case_evidence scripts.tests.test_manager_evidence scripts.tests.test_compare_claude_agents
./scripts/Test-ReleaseReadiness.ps1
```

The [Codex](../../codex-skills/eval/README.md) and
[Claude](../../claude-skills/eval/README.md) snapshots score synthetic
records. Fixed sequences deliberately constrain actions and order. A
different valid workflow needs its own exercise or human review. Independent
file trees can be checked with `--artifacts`. The scorer cannot attest to
missing events or judge arbitrary prose.

[Invocation controls](../skill-invocation-checks.md) cover the 17 Codex and
11 Claude installable skills. Fresh provider trials remain opt-in. This
review changed source only and makes no claim about installation or live
improvement.
