# `audit <D-id or symbol>`

Audit one candidate or tightly related cluster. Check the linked trace against
the current implementation. If missing or invalid, request the specific trace
before promotion. Before deciding status, answer or explicitly defer:

1. Is the path reachable in the current wiring and workload?
2. What triggers it, how often, and with what cardinality?
3. Can it overlap, reenter, fan out, retry, or queue?
4. What CPU, allocation, retention, copying, I/O, and synchronization occur?
5. What happens when dependencies slow or fail?
6. What happens on cancellation, restart, disposal, and shutdown?
7. Is equivalent work performed elsewhere or discarded?
8. Which safeguards or bounds already exist?
9. Which ordering, freshness, consistency, idempotency, timing, ownership,
   observability, rate-limit, or backpressure constraints apply?
10. What evidence could disprove the concern or the proposed correction?
11. Would a competing explanation fit the evidence? What remains necessary if
    the suspected work disappears? Which upstream change has the smallest risk?

Assign one status: `Hypothesis`, `Supported`, `Confirmed`, `Rejected`, or
`Needs runtime measurement`.

Severity is operational impact under a realistic workload:

- `Critical`: credible catastrophic availability, resource exhaustion, or
  safety impact with little containment
- `High`: reachable, material user/service impact or strong scaling/failure
  amplification
- `Medium`: bounded but meaningful cost or lifecycle risk
- `Low`: localized, small, or workload-limited impact

Confidence is evidence strength, independent of severity.

For `Hypothesis`, retain the discovery and name a discriminating next step.
For `Supported` or `Confirmed`, apply the promotion gate in SKILL.md and
create or update the linked `F-###`:

```text
Finding ID:
Claim: one precise falsifiable statement
Status:
Severity:
Confidence:
Depth reached:
Exact location:
Source revision and evidence citations:
Established call path and unresolved runtime edges:
Trigger and reachability:
Frequency and evidence source:
Input cardinality, bounds, and source:
Current operation count/model:
CPU behavior:
Allocation and lifetime behavior:
I/O behavior:
Concurrency and scheduling behavior:
Failure/cancellation/shutdown amplification:
Existing safeguards:
Counter-evidence considered:
Assumptions and missing evidence:
Operational impact:
Recommended targeted change:
Semantic and lifecycle risks:
Expected impact:
Likely implementation scope:
Validation plan:
Pass criteria:
Reject criteria:
Required follow-up:
```

For a rejected candidate, create `R-###` with the evidence and conditions under
which it could become material. For a measurement-blocked candidate, create an
`M-###` rather than inflating confidence.
