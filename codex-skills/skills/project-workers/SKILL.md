---
name: project-workers
description: "Use when explicitly asked to coordinate project workers for one shared change. Do not use for routine review, tracked campaigns or gated remediation."
---

# Coordinate project workers

Read the assignment after `$project-workers` and the applicable `AGENTS.md` files.
Honor plan-only, read-only and delivery limits throughout. Keep simple work local.
As lead, own the decisions, integration, final verification and authorized Git delivery.
Use the project's existing approval process. This skill grants no release authority.

## Choose the workers

Select only the roles needed. Read each selected template relative to this skill.

| Role | Assignment |
|---|---|
| [implementer](workers/implementer.toml) | Reproduce a defect, edit owned code and tests, and verify the fix. |
| [researcher](workers/researcher.toml) | Trace a question to sources. Edit only expressly assigned documentation. |
| [inventory](workers/inventory.toml) | Enumerate a fixed set and provide a reproducible count without writes. |
| [release-engineer](workers/release-engineer.toml) | Check release and rollback paths. Separate source, preview and authorized operations. |
| [independent-reviewer](workers/independent-reviewer.toml) | Challenge another author's pinned change through the final head without writes. |

Check which roles this session offers. The templates do not register agents.
Use a matching registered role by name. Check for conflicting local instructions.
If unavailable, report the gap and any proposed substitution before dispatch.
When substitution is allowed, give a compatible available agent the template's
`developer_instructions` and the brief below. Never install agents during an assignment.

Workers inherit the parent session's permissions. Read-only instructions prohibit
edits and checks that write files. They cannot enforce a separate sandbox.
If required isolation, reviewer independence or a named role cannot be satisfied,
mark that assignment BLOCKED and continue unrelated work.

## Delegate

Give each worker a self-contained brief. Keep one writer per path.

```text
Outcome   One result and the checks that establish it
Target    Source checkout, revision or exact patch, inputs and relevant callers
Limits    Owned paths or no writes, exclusions, holds and delivery owner
Stop      Conflicts, missing proof, refusal and any permitted read-only correction
Return    Four lines with verdict, gaps, evidence and next decision
```

Pass the source checkout separately from any installed target.
Dispatch independent assignments in parallel within the session's limits.
Use configured model and effort defaults unless directed otherwise.
Confirm the actual role and model where visible. Mark unknowns and explain substitutions.
Continue lead work while waiting. Reuse workers for corrections.

Stop a refused action. Only repeat a specifically permitted read-only correction.
A refused write needs fresh authorization. Never change workers to bypass a refusal.

## Accept the result

Have each worker refresh the evidence and return four lines.

```text
Verdict   DONE, PARTIAL or BLOCKED and revision or patch. Review uses ACCEPT, REJECT or BLOCKED.
Gaps      Skips, conflicts, missing evidence or none
Evidence  Paths, observed results and a reproducible check
Next      Decision or action, owner or none
```

1. Reopen cited results. Check the actual outcome, including refusals after exit zero.
   Recount inventories independently from the same inputs. Resolve differences before using totals.
2. For live routing or recovery changes, require independent review before integration.
   Give a non-author the base and head IDs, complete diff, matching snapshot and results.
   Have the reviewer inspect fixes and all intervening changes through the final head.
   Only ACCEPT on that head satisfies this review.
3. Run remaining required checks on the integrated change. Reuse results only for unchanged inputs.
   Report changed paths, verified outcomes, unresolved gaps and delivery status.
   Separate proposed work, preview results and observed live effects.

For an agreed trial, use the [two-session scorecard](references/pilot.md).
