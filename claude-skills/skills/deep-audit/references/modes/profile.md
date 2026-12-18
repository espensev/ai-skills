# `profile <D-id, F-id, M-id, or hypothesis>`

First design the smallest focused measurement. Execute it only when the
authority and safety gate permits.

Inspect existing telemetry, diagnostics, benchmarks, and workload fixtures
before adding instrumentation. Prefer distributions and counts over isolated
averages: invocation rate, inter-arrival time, duration percentiles, active
concurrency, queue depth/age, retry rate, CPU samples, allocation rate, retained
memory, GC, lock wait/hold, thread-pool or dispatcher delay, I/O count/bytes,
payload size, spawn count, frame time, and startup/shutdown duration as relevant.

Create or update `M-###`:

```text
Measurement ID and related item:
Hypothesis:
Why static inspection is insufficient:
Environment and revision:
Workload, data shape, concurrency, warmup, repetitions, and duration:
Instrumentation point/tool and overhead:
Metrics and units:
Baseline:
Expected signal if true:
Confirmation threshold:
Rejection threshold:
Confounders/noise controls:
Safety, cost, cleanup, and authorization:
Commands or procedure:
Raw artifact location:
Execution status: planned | partial | completed | blocked
Observed data with units and sample counts:
Interpretation: confirmed | rejected | narrowed | inconclusive
Next action:
```

Do not infer causality from correlation or use a microbenchmark as proof of an
end-to-end bottleneck without connecting it to real frequency and workload.

Apply the result to the linked claim now, even at the same revision. Distinguish
the observed counter from the operation it is supposed to measure. Reconcile
dependent records under the controller rules. For a disproved claim supersede
obsolete verification, withdraw the recommendation, record the rejection and
move to other actionable work. Do not reopen a settled rejection merely to
repeat verification. For an unchanged block, retain the plan, missing authority
or evidence and the condition that would let this measurement proceed.
