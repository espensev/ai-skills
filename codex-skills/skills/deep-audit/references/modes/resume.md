# `resume [audit-slug]`

Recover the highest-priority **actionable** step and execute one slice. A plan
or a repeat of the last handoff is insufficient when work can advance.

## Recover

1. Resolve one audit and recheck authority. Load `STATE.md`, its pending work
   and the records required by the [state contract](../state-and-report-contracts.md).
   Recover from an explicit response-only handoff when the user supplies it.
   If the audit identity or evidence is ambiguous, name the missing input.
2. Compare the recorded baseline with current instructions, repository, branch,
   revision, dirty and untracked changes, runtime selection and workload.
   Inspect evidence added since the handoff, even on a clean, unchanged tree.
3. A complete, current trace or decision outranks an older pointer. Reconstruct
   the next step from linked records and the controller transitions. Resolve
   contradictions by evidence. Revalidate only affected dependencies. Never
   silently accept partial records, reuse IDs or repeat a valid trace.
4. Remove unchanged blockers from the runnable queue. Retain the affected IDs,
   reason, pending mode, wake condition and last check. A finished plan awaiting
   permission or data stays blocked until permission or equivalent evidence
   arrives. Recheck relevance before waking it. Continue other safe work.

## Select

Take the first applicable row. Within a row prefer higher urgency, impact and
uncertainty, then a still-valid handoff, then the oldest open ID.

1. Stale, disputed or unverified Critical/High claims. Repair invalid evidence
   first, otherwise `verify F-id`.
2. Any open P0. For an incomplete trace run `trace D-id`. For a complete
   trace awaiting decision run **`audit D-id` now**, even if the handoff
   still says trace. Honor a justified pending deepen, profile or verification.
3. Actionable measurement that blocks a decision, then uncovered failure,
   cancellation, shutdown, overlap or high-frequency paths.
4. Remaining P1, P2 and P3 work in order, including decisions after tracing.
5. Report if eligible or explicitly requested. If only blocked work remains,
   list blockers and the first conditional next action. End the pass without
   polling, replanning or manufacturing a conclusion.

Read the selected mode and carry out that step under the existing authority.
Preserve unrelated valid work, refresh the queue and hand off the next
runnable action. If all work is resolved, use the completion gate.
