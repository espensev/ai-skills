# `go` — Full Autonomous Pipeline

An explicit review or approval gate overrides `go`. Route gated remediation
to `audit-gated-subagents` and launch zero agents before the requested review
and any required approval. For an authorized autonomous campaign, proceed in order.

1. **Analyze and plan.** Follow `%MACHINE_CODE_ROOT%DevHome\docs\planning-contract.md`
   (planning contract, v1 schema, and planning handoff).
   Check the plan, approval state and generated specs. Resume at the first
   unfinished step for an existing campaign.
2. **Reserve and attach.** After approval, registration and spec validation,
   recheck [roster and scope](../SKILL.md#command-go) before every
   `go <plan-id> --json`, including polls. For a mixed roster, skip backend
   `go` and select explicit IDs for launch and merge. Attach each new offer to its
   verified worktree before dispatch. Follow the full campaign loop in
   [run-and-merge.md](run-and-merge.md).
3. **Integrate and verify.** The backend can merge and verify as the campaign
   advances. Inspect its results before repeating any phase. Check the plan's
   exit criteria separately using [verify.md](verify.md).
4. **Deliver within scope.** Follow the project's delivery contract for
   validated changes. Report any hold and the remaining step.

## Non-interactive emphasis

Within the authorized scope, continue unless blocked. Complete specs before
launch and use task-manager commands to update runtime state. Mark failures
and continue with independent work. Report completed, failed and blocked
agents. For a blocker, identify the command or file that prevented progress.
