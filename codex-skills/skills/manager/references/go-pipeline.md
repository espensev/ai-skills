# `go` — Full Autonomous Pipeline

An explicit review or approval gate overrides `go`. Route gated remediation
to `audit-gated-subagents` and launch zero agents before the requested review
and any required approval. For an authorized autonomous campaign, proceed in order.

1. **Analyze** the codebase (`analyze`)
2. **Design** agent breakdown
3. **Register** agents in the plan (`plan`)
4. **Auto-approve and execute** the plan
5. **Fill in all spec files** with complete instructions
6. **Reserve** group 0 agents (`run`) and `attach` each lane before dispatch
7. **Auto-advance** through subsequent groups as agents complete
8. **Merge** all agent worktrees into main (`merge`)
9. **Verify** builds, tests, and readiness (`verify`)
10. **Deliver** the validated campaign (providers whose delivery contract
    includes autonomous commit and push; otherwise stop at the verified state
    and report the remaining gate)

Internally this prefers the backend lifecycle: `plan` → backend `go`.

## Phase ownership

- Phases 1–5 follow the `analyze` and `plan` sections of SKILL.md and the
  planning details in [planning-handoff.md](planning-handoff.md).
- Phases 6–7 follow the `run` loop in [run-and-merge.md](run-and-merge.md).
- Phase 8 follows the `merge` procedure in
  [run-and-merge.md](run-and-merge.md).
- Phase 9 follows the `verify` phases in [verify.md](verify.md).
- Phase 10 follows the provider's delivery contract; the manager entrypoint
  states the delivery rule that applies to this provider.

## Non-interactive emphasis

Within the authorized scope, continue unless blocked. Complete specs before
launch and use task-manager commands to update runtime state. Mark failures
and continue with independent work. Report completed, failed and blocked
agents. For a blocker, identify the command or file that prevented progress.
