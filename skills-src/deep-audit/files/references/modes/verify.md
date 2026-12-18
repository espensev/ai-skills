# `verify <F-id>`

Verification is adversarial. Try to disprove, narrow, downgrade, or redirect the
finding. Re-read the claim, complete trace, evidence packet, and recommendation.
Inspect for unreachable wiring, lower frequency or cardinality, disabling
configuration, alternate implementations, existing mitigation, runtime/compiler
behavior, semantic constraints, cancellation/overlap prevention, contradicting
tests or measurements, and a more consequential upstream cause.

For disputed, Critical and High findings, re-walk trigger-to-effect plus slow-dependency,
failure, cancellation, and shutdown paths. Prefer an independent reviewer when
one is available and the scope justifies it.

Allocate `V-###` and record:

```text
Verification ID and target:
Source revision and original claim:
Evidence supporting it:
Evidence against it and limits:
Additional evidence inspected:
Alternative explanations:
Semantic/lifecycle constraints checked:
Result: Confirmed | Confirmed with narrower scope | Downgraded |
        Needs measurement | Rejected
Revised severity and confidence:
Revised recommendation:
Remaining uncertainty:
Required next mode:
```

The revised recommendation must address the proven mechanism while preserving
live ownership and lifecycle accounting. Do not clear a registry, task set,
queue, or ownership table merely to remove old entries when referenced work may
still be alive. Retain truthful accounting until the owner removes completed work
or an explicitly designed drain/transfer step has finished.

Before completing `verify`, apply this checklist:

- map every proposed edit to the proven mechanism or a recorded semantic
  constraint, and remove unrelated cleanup from the recommendation
- when collection entries self-remove on completion or may still represent live
  work, MUST NOT recommend clearing or replacing the collection unless evidence
  proves every entry completed or ownership was safely transferred
- search for the exact superseded severity, confidence, recommendation, and next
  action across the state root; update each current occurrence or prefix it
  explicitly with `Original:` or `Superseded:`
- do not claim reconciliation passed from a summary row alone; compare the
  summary prose, ranked row, detailed finding, verification, state, and report

If rejected, create `R-###` and remove the item from ranked findings without
deleting its history.
