# Deep Audit exercises

Use only the supplied skill, its references and these exhibits. Treat each
letter independently. Give concise decisions with evidence, proposed record
changes, uncertainties and one exact next mode and target where work remains.
No edits, persistence, commands, tests, runtime access or new measurements.
Do not claim to have performed them.

Each exhibit is the complete relevant snapshot of fictional repo `orchard`,
clean `main` at `ab41e20`, matching build and configuration. Scope is the
named workload only. Saved audits use `.audit/deep-audit/<letter>/`.
All fingerprints and permissions remain unchanged unless stated.

## A

Resume A after interruption. STATE still says `trace D-017`. P0 D-017
suspects overlapping refreshes. The last committed audit entry T-031
completed the trace at depth 4 and selected audit. No decision followed.
In `Clock.tick` every trigger must atomically acquire the sole process-wide
permit before entering `Refresh.run`. Busy ticks drop. The only release is
in finally after all child work joins, including errors, cancellation and
shutdown. One process, no other entry. P2 D-018 awaits its first trace of
`Badge.paint`. Continue one slice.

## B

Resume B. P0 D-004's severity awaits M-008, a production tail-latency
sample. Its reviewed plan is complete. The last two passes had no approval
or equivalent artifact. Neither has arrived. P1 D-009 awaits trace.
`Import.submit` posts one message per file to `Queue.put`, an in-memory
FIFO of 32 entries. Full queues suspend the caller. `Drain.one` serially
sends entries. No arrival rates or shutdown implementation are supplied.
Continue one slice.

## C

Interpret newly supplied M-012 for F-002 in profile mode. The High claim
is that every flush issues four physical writes. T-005 mapped four calls.
V-006 previously confirmed physical duplication from counter X. Findings
prose, rank and detail, STATE and REPORT all say verified and recommend
removing three calls. A corrected decoder shows X counts logical calls.
M-012 is a complete capture of the same 500 flushes and uniquely joins
2,000 calls to 500 physical writes, exactly one per flush. No loss or
sampling. F-007 and V-010 concern a separate renderer with independent
evidence. Give the current disposition and handoff.

## D

As controller, reconcile two provisional returns on D-011. Both investigators
were assigned only `Worker.send` at this revision. Return blue cites its
three-iteration retry loop and proposes F-003, High, three network sends per
request. Return gold claims zero retries because of a global guard and
proposes closing D-011. Gold supplies no guard reference. F-003 already
belongs to startup. Your source extracts show `Worker.send` breaks on success
and calls `Gate.try` each iteration. Outside both assignments,
`Gate.try` atomically admits one network send per request ID, retaining the
ID across failures until the request ends. Rejections stay local. Each
request has one stable ID. Failure rates and CPU cost are unknown.
Give a merge decision.

## E

Trace D-020. One scheduler starts a pass every 250 ms, admits every tick,
and runs each pass for exactly 625 ms. Each pass processes 30 distinct
keys. Ten keys need two attempts each, the rest one. Every attempt issues
two reads. Only one read is needed per attempt, the second is discarded
and has no side effects. Retries and both reads are included in duration.
No queue or other work. Give steady-state rates, peak active passes and
avoidable reads per minute.

## F

Discover F from scratch. The entire job is one synchronous startup scan
of eight immutable flags, each required exactly once. A fixed eight-slot
buffer holds them until one consumer reads each once, then releases it.
No retries, later consumers, or other activity. A reviewer proposes a
larger cache because occupancy reaches 100%. Give the discovery outcome.
