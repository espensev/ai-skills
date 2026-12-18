# Runtime cost model

Use the smallest model that could change the decision. Name the workload,
time window, population (one process, tenant, or fleet), operation boundary
and unit. Cite the source of each input and label estimates and unknowns.

## From triggers to work

Trace attempted starts through filtering, single-flight guards, coalescing
and queueing. Count admitted starts where execution begins. A timer period
describes nominal demand. Check actual dispatch, skips and delayed starts.

For steady state, use ratios from the same population at each step.

```text
logical calls/s = admitted starts/s x items/start x logical calls/item
attempts/s      = logical calls/s x attempts/logical call
CPU seconds/s   = attempts/s x CPU seconds/attempt
```

Count fan-out after batching and deduplication. Include the first attempt
and retries across all layers exactly once. If a counter already counts wire
attempts, use it directly. Split paths by outcome or sum actual event costs
when large inputs, failures and expensive retries coincide. Keep wall time,
CPU time, allocation bytes/s and retained bytes separate.

## Occupancy, throughput and queues

With stable arrivals and departures, mean active runs equal admitted starts/s
times mean seconds active per run. Include suspended work until it finishes.
Exclude waiting before admission. Never multiply that work rate by active
runs again. Attribute extra work to a demonstrated mechanism such as retries
under contention. For fixed duration `D` and one start every `I` seconds,
peak occupancy is `ceil(D / I)` with half-open lifetimes. A percentile cannot
establish that bound.

For a finite window of `W` seconds, count operations inside the window,
including work from earlier starts. Compute mean occupancy by summing each
run's seconds inside the window and dividing by `W`. Reconcile both boundaries.

```text
active_end - active_start = starts - terminal exits
queued_end - queued_start = enqueues - starts from queue - other removals
useful throughput         = distinct required outputs delivered / W
```

Count each exit once, including cancellations. Distinguish rejected arrivals
from evictions. Compare offered load with sustainable service capacity. Check
queue depth, oldest age, drops, backpressure and upstream wait. A burst can
drain, and a full bounded queue can shift the cost to blocked producers.

## Required baseline and sensitivity

Build a counterfactual for the same inputs, useful outputs and time horizon.
Specify what must still happen to preserve ordering, freshness, consistency,
idempotency, rate limits, cancellation and shutdown. Include replacement work
and deferred backlog. Compute `avoidable = observed - required` in matching
units only when the required baseline is defensible. Otherwise report the
conditional difference and the evidence needed to resolve it.

Vary uncertain inputs across justified low, typical and high cases. Show the
threshold where the verdict changes, respect joint constraints and identify
which observation would rule out the proposed explanation. Leave impact
unresolved if the range crosses that threshold.
