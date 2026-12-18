# `trace <D-id or symbol>`

Trace beyond the initially named function.

Upstream, establish:

- entry point, registration, callers, branches, and live reachability
- frequency source and controlling configuration
- normal and maximum input cardinality

Downstream, establish:

- concrete implementation selected at runtime
- dominant CPU work, allocations, copies, I/O, and consumers
- ownership, disposal, queues, and backpressure
- errors, retries, fallbacks, cancellation, restart, and shutdown

Resolve the executing thread/task/dispatcher/scheduler, locks and channels,
overlap/reentrancy/fan-out, exception observation, and cancellation propagation.
Search other layers for caching, pooling, batching, deduplication, single-flight,
throttling, capacity bounds, expiration, and rate limiting.

Create `T-###` with this table:

| Step | Path and symbol | Trigger/condition | Frequency/cardinality | Execution context | Work/side effect | Multiplier | Evidence class |
|---|---|---|---|---|---|---|---|

Then record:

```text
Trace ID:
Target:
Depth reached:
Established facts:
Strong inferences:
Remaining hypotheses:
Dominant suspected cost:
Amplification model with variables:
Counter-evidence and safeguards:
Semantic/lifecycle constraints:
Decision: audit | deepen | profile | downgrade | reject
Exact next inspection target:
```

Link the trace and its decision to the discovery immediately. An unresolved
candidate stays open after tracing, including after a priority downgrade.
Record the exact pending action. A complete trace normally leads to `audit`.
