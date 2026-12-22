---
name: project-workers
description: "Use when explicitly asked to coordinate named project workers on a shared change. Do not use for a single lookup or routine diff review."
argument-hint: "<outcome and constraints>"
user-invocable: true
disable-model-invocation: true
---

# Coordinate project workers

Treat `$ARGUMENTS` as the assignment. Read the project's instructions and confirm the requested outcome.
Keep simple tasks local. As lead, own scope, decisions, integration, final checks and Git delivery.
Pass all holds to every worker. Read-only assignments exclude checks that write files.
This command grants no permission to release or change live state.

## Assign only the work you need

Select the agent by name on each launch. Use its declared model by default.
Run independent assignments in parallel when permitted. Keep dependent decisions with the lead.
Reuse the same worker for corrections and record reasons for overrides.

| Agent | Model | Assignment |
|---|---|---|
| [implementer](workers/implementer.md) | sonnet | Reproduce a defect, change code and tests, run focused checks. |
| [researcher](workers/researcher.md) | sonnet | Trace callers and contracts. Edit only explicitly assigned documentation. |
| [inventory](workers/inventory.md) | haiku | List and count a bounded set with reproducible filters. |
| [release-engineer](workers/release-engineer.md) | opus | Check recovery logic and release readiness. Separate source changes from live actions. |
| [independent-reviewer](workers/independent-reviewer.md) | opus | Challenge another author's changes using a fixed diff and matching evidence. |

Check which agents the session actually offers. The linked files are templates.
Report a missing role before substituting. Preserve tool limits and reviewer independence.
If either constraint would fail, block that assignment. Continue unrelated work.
Never install agents as part of a task.

Give each worker a complete brief. Keep one writer per path.

```text
Outcome     <one result and its acceptance checks>
Target      <source checkout, starting revision, relevant paths and inputs>
Limits      <allowed writes or none, exclusions, delivery owner and holds>
Stop        <conflicts, missing proof, refusal and any permitted read-only retry>
Return      <verdict and revision, gaps, evidence, next decision>
```

Pass the source root separately when checking an installed copy.
On refusal, stop that action. Only retry a specific read-only correction allowed by the brief.
A refused write needs fresh authorization. Never switch workers to bypass a refusal.

## Verify before accepting

Ask for a concise report with the verdict and revision or exact patch, gaps, evidence and next decision.
Include skipped checks, where to find the results, what they show and who owns any pending decision.
Use DONE, PARTIAL or BLOCKED for tasks and ACCEPT, REJECT or BLOCKED for reviews.

- Reviewers report every blocker inline with its path:line, trigger and impact.
- Inventory returns the requested list inline with the count, filters and recount method.
  Withhold the total for incomplete lists. Use PARTIAL for verified subsets and BLOCKED if nothing is verifiable.
- Researchers give the cited answer inline.
- Implementers name changed paths and check results. Release engineers separate previews from live outcomes.

1. Check the actual role and model where available. Record unknowns and substitutions.
   Work independently while workers run. Prefer completion events or a bounded wait.
2. Recount inventories from the same inputs. Reconcile every discrepancy before using the total.
   For behavior changes, check shipped defaults and direct callers before costly optional paths.
   Time slow cases before proposing any cuts.
3. For changes to live routing or recovery, require independent review before integration.
   Supply base and head IDs, the complete diff, a matching source snapshot and check results.
   Send fixes and every intervening change back through review up to the final head.
   Block integration until the reviewer accepts the final head.
4. Match the report to the assignment and revision. If inputs change or new evidence
   contradicts a claim, recheck that claim. Correct stale records within write scope.
   Distinguish a plan, a preview and an observed live result.
   Check the action's outcome even when the command exited successfully.
   Reuse valid checks for unchanged inputs. Run remaining required checks on the integrated revision.
   Report what changed, what passed, gaps and pending decisions.

For an agreed trial, use the [two-session scorecard](references/pilot.md).
