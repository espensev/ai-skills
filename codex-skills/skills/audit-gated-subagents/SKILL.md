---
name: audit-gated-subagents
description: "Use when an audit or remediation needs a PASS 0 inventory, independent plan review or approval before dispatch. Do not use for parallel work alone."
---

# Audit-Gated Subagents

The controller checks the evidence and enforces the requested gates.
Workers may recommend a verdict. They cannot approve their own work or
grant permission to merge, deploy or change live systems. Use `manager`
for task state, worktrees, dependencies and integration once permitted.

## Establish the stopping point

- **Read-only or review-only.** Inspect and report the requested scope.
  Return findings inline unless a saved review is authorized. Do not
  implement fixes.
- **Review before any dispatch.** Prepare the inventory and proposed
  assignments in the controller thread. Launch zero agents, including
  reviewers, until that gate clears.
- **Independent review before fixes.** When dispatch is allowed, assign a
  reviewer who did not write the plan. Require a PASS on the plan and specs
  before implementation. A reviewer PASS cannot replace user approval.
- **Approved remediation.** Execute only the approved scope and independently
  verify each implementation. Resume from the last verified phase when
  evidence, scope and approvals still match.

## Run the authorized phases in order

1. **Check authority and ownership.** Read repository instructions, build
   and test guidance, safety notes, active plans and trackers. Inspect
   `git status --short --branch` and relevant worktrees. Protect unrelated
   changes, including untracked files.
2. **Build the PASS 0 inventory read-only.** Map entry points, modules,
   imports, consumers, shared surfaces and generated or vendor exclusions.
   Identify dependencies with many callers, concentrated startup work,
   duplication and stale documentation. Treat history and markers as leads.
   Report findings first, citing paths, lines, commands or artifacts.
3. **Design assignments.** Define the goal, exit criteria, dependencies,
   conflicts, risks and required documentation changes. Give each worker
   exact owned paths, required evidence, scope exclusions, constraints,
   verification commands and expected output. Assign a separate verifier.
   Keep comment-only work and generated-output cleanup narrowly scoped.
4. **Review the plan and specs.** Check ownership, coverage and safety
   against PASS 0. If a reviewer returns FAIL, correct the packet within
   scope and repeat the review. If independent review is unavailable,
   report the missing evidence and leave the gate open.
5. **Implement approved changes.** Check each assignment against current
   work before dispatch. Pause any lane with conflicting edits, missing
   ownership or missing validation. Keep operator decisions in the
   controller thread.
6. **Verify and report.** Have each change reviewed independently.
   The controller checks diffs, tests, remaining risks and the disposition
   of each finding. Report passed gates, missing proof and deferred work.

When preparing assignments or judging returns, load [the PASS 0 checklist and packet templates](references/pass0-and-gates.md).
Use the repository's existing review or status location for required records.
Save the structural map, findings, plan, worker and verifier packets and
gate decisions as each becomes due. If a required record cannot be saved
within scope, show the proposed content inline and stop before the dependent
action.

Separate work status from the verdict. A completed review can return FAIL.
Require evidence for each criterion, including what was inspected for a
clean review. Reconcile coverage against PASS 0 and withhold PASS if
required evidence is missing or stale. Keep records inline when writes
are prohibited.

## Operational boundaries

Do not run live hardware, services, scheduled tasks, destructive cleanup,
deployments, account changes or external mutations without explicit
authorization for that operation. Report the affected phase and exact
missing evidence when a gate or required command fails. Continue unrelated
authorized checks where possible.

When a CC Workflow Studio run observer is active, follow its existing JSONL
contract for node `start`, `finish`, `branch`, `error` and `note` events.

## Validation

| Change | Evidence |
|---|---|
| Review only | Read back the findings and check any authorized artifact diff |
| Documentation or comments | Read back changes, check links or paths and run `git diff --check` |
| Product behavior | Run the repository's build and test wrapper |
| Release, script or deployment | Use the repository's release or CI wrapper within scope. Report a broken wrapper separately. |
