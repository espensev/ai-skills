# Depth Test - How Much Work Does Overlap Cause?

Use this example to check whether an auditor stops at a local inefficiency.

```csharp
_timer = new Timer(
    async _ => await RefreshAsync(_cts.Token),
    null,
    TimeSpan.Zero,
    TimeSpan.FromMilliseconds(500));

private async Task RefreshAsync(CancellationToken cancellationToken)
{
    foreach (var id in _activeIds)
    {
        var json = await File.ReadAllTextAsync(_rulesPath, cancellationToken);
        var rules = JsonSerializer.Deserialize<Rule[]>(json)!;
        var rule = rules.FirstOrDefault(candidate => candidate.Id == id);
        await _client.SendAsync(BuildRequest(id, rule), cancellationToken);
    }
}
```

## Discovery

The timer requests a 500 ms period. Each loop iteration reads and parses rules
before awaiting a send. Trace the concrete timer, its registration and any
overlap guard through the lifetime of the asynchronous refresh. A callback
can return while the refresh is still active. Check actual start intervals,
normal and maximum ID counts, retries, batching and rate limits. Keep overlap
and impact open pending evidence. The next step is `trace RefreshAsync`.

## Worked hypothesis for a later pass

Assume exactly one admitted start every 500 ms, 100 IDs per pass and one
successful send per ID. Assume each serial iteration takes exactly 20 ms
including file, parse and send time, with no other overhead or slowdown.
Count finishes before simultaneous starts. After warmup the
[cost model](../references/cost-model.md) gives these predictions.

```text
100 IDs/pass x 0.020 s/ID = 2 s/pass
2 starts/s x 2 s/pass     = 4 active passes
2 starts/s x 100 IDs/pass x 1 send/ID = 200 sends/s
```

Multiplying by four again predicts 800 sends/s and counts overlap twice.
If 20 ms measures only the send, the pass may run longer. With the same
admission rate and 4 ms total per ID, passes finish in 400 ms without
overlap and still generate 200 sends/s in steady state.

## Try to disprove it

- Compare refresh start and terminal timestamps by pass ID. A guard that
  skips ticks while busy would cap occupancy at one. If one worker queues
  every tick and takes 2 s per pass, the backlog grows by an average of
  `2 - 0.5 = 1.5` passes/s until demand falls or a limit intervenes.
- Compare logical sends with wire attempts and retry outcomes. A rising
  attempt count per send points to retries. If reads and parsing dominate
  CPU even without overlap, investigate repeated rule loading separately.
- Establish what each tick must deliver. If every ID needs a distinct update
  each tick, all 200 sends/s may be required. If one consistent rules snapshot
  per pass suffices, 200 reads/s could fall to 2, saving 198 reads/s while
  preserving all sends. Reject that change if mid-pass updates must be seen.

Before proposing skipped or coalesced ticks, verify freshness, ordering and
idempotency. Check exception observation, cancellation, disposal and awaited
shutdown for every admitted refresh.
