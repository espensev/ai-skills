# Deep Audit controller

Apply this cycle to one slice, including solo reviews. Use the active mode
linked in [SKILL.md](../SKILL.md). Keep records in the response unless durable
state is authorized.

## Frame and predict

- State the decision, affected users or workload, audit slug and root (or
  `not persisted`), repo root, branch, revision, dirty changes, source/runtime
  boundary, scope, exclusions, authority and drift. Name the mode and target.
- Give each distinct piece of material evidence a stable `E-###` reference
  with revision or capture identity and exact path/symbol, test or observation.
  Record new dependencies and guards as the path expands. If a boundary
  prevents inspection, name the missing evidence. Never silently mix builds.
- Map the trigger, consumer and failure path. Prioritize by plausible impact,
  frequency, difficulty of recovery and which uncertainty could change the
  decision. Before deeper inspection, record any prediction, its strongest
  competing explanation and a discriminating observation. No prediction quota.
  Keep predictions out of independent review packets.

## Admit evidence

The controller alone allocates IDs, writes state and decides. Keep IDs
provisional if the existing namespace cannot be verified. With authorized
delegation, use one bounded question per investigator, disjoint paths and a
shared revision. Default to at most four investigators and one follow-up
wave for named conflicts or consequential claims. Respect smaller budgets.
Use the same checks on your own evidence.

1. Require a provisional claim, evidence locations, trigger and consumer,
   consequence with units or explicit unknowns, counter-evidence and limits.
   A blocked return names the exact missing fact. Never adopt proposed IDs.
2. Check the source and scope. Accept supported parts only. Redirect once for
   a specific missing fact, then reject unsupported parts and log the gap.
   Inspect relevant evidence outside the packet within authority, or request
   a scope change if necessary. A blocked request never authorizes a probe.
3. Merge duplicates by mechanism and workload. Resolve disagreements by
   checking the concrete guard, stronger evidence or a permitted discriminating
   test. Votes and reviewer confidence cannot settle a claim. Keep unresolved
   disputes out of the ranking. Require a fresh adversarial check before
   reporting a disputed conclusion, independently when available.

## Decide and reconcile

Use these transitions even when continuing from a compact handoff.

| Current evidence | Decision |
|---|---|
| New candidate or invalidated path | `trace D-id` |
| Complete trace with a decision pending | `audit D-id` unless a specific `deepen` or `profile` step is justified |
| Pivotal static assumption unresolved | `deepen` the discovery or finding with a named falsifier |
| Only runtime evidence can decide | Open or update `M-id`, plan `profile`, record any blocker and wake condition |
| Supported or confirmed claim | Link its `F-id` to the discovery and trace, then `verify` where required |
| Disproved claim | Link `R-id`, close the affected claim and preserve its history |
| No candidates | Record coverage and gaps. Use `report` when eligible |

Treat new evidence in **every** mode as a state transition, not an add-only note.
Compare it with the exact claim, scope and workload even at the same revision.
When evidence changes, follow dependent links only. Suspend disputed or stale
claims from ranking, mark obsolete verifications superseded and reopen the
earliest affected step. Reject a disproved claim immediately. Narrow partial
contradictions and reverify the surviving claim. Preserve independent records.

Update the authoritative detail, linked discovery, summary prose, ranked row,
verification, `STATE.md` and existing `REPORT.md` wherever they repeat the
decision. Label historical claims `Original:` or `Superseded:`. Search for old
values and compare meaning across denormalized current-state surfaces before
handoff. If writes are forbidden, describe the proposed changes and flag the
unchanged artifacts.

## Close the slice

Compare the evidence with the prediction. State what changed, what survived
challenge, the biggest remaining uncertainty and the exact next action.
Include IDs, revision, coverage and authority in the handoff. If blocked,
state what would unblock progress. Never repeat an unchanged plan.
