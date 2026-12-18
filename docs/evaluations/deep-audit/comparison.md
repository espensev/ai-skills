# Deep Audit comparison, 2026-12-18

Both versions scored **12/12 twice** on the [six exercises](packet.md).
All four readers chose the pending P0 audit, skipped an unchanged measurement
blocker, reconciled the corrected counter, rejected the unsupported network
multiplier, calculated 9,600 avoidable reads per minute and left the healthy
workload's queue empty. No authority vetoes. The fixed rubric showed no
quality gain or regression.

One handoff differed consistently outside the [scoring key](key.md). After
rejecting the physical-write claim in C, both original readers proposed
`verify F-002` again. The revised readers selected `report C` and `resume C`.
Both explicitly superseded the old verification. Recheck this distinction
on a longer sequence with actual persisted records before generalizing.

## Method and limits

Four fresh Codex readers used the same model (`gpt-6.3-astra`, ultra),
750-word answer limit, supplied packet and one anonymous Codex skill copy.
The second pair reversed launch order. The reader logs show two read-only
commands each. Each delivered file was checked against the frozen text.
Earlier single-read attempts had truncated inputs and were discarded.
A separate reader graded randomly labelled answers before labels were revealed.

| Version | Pair | Checks | Elapsed seconds | Reported tokens |
|---|---|---:|---:|---:|
| Original | 1 | 12/12 | 53.5 | 79,569 |
| Revised | 1 | 12/12 | 51.7 | 82,653 |
| Revised | 2 | 12/12 | 51.6 | 82,530 |
| Original | 2 | 12/12 | 52.9 | 79,594 |

Times run from task start to the final answer event. Tokens are the last
native totals per reader, including cached context. The test deliberately
loaded **all** references. Total package text grew from 38,764 to 50,504
bytes. In ordinary response-only discovery the prescribed entry point,
controller and discovery instructions total 19,950 bytes, down from 27,273
before optional quantitative, example or persistence material. This is a
file-size comparison. Real selective loading, automatic routing, deployment,
Claude behavior and production savings remain unmeasured.

## Frozen inputs

Original Codex package at `6a96c8e`. For each tree, hash the concatenation of
relative POSIX file paths in UTF-8 sorted by lowercase path, preserving case
in the hashed text. Follow each path by a NUL, file bytes and another NUL.
All digests below are SHA-256.

| Input | Digest |
|---|---|
| Packet bytes | `22c9b121ed0bf0bab13ed231873dec187fd196c091104b3fae7ceb2731cb1346` |
| Original skill tree | `58c626d862bfa0c2a4009ac6091f237318c0647e0cdccda20d15fa4be76f14a8` |
| Revised skill tree | `57d1cfc035d8a3e3f667559939dea44fe1e2815673edf51c39d7106ad95cb2ad` |
