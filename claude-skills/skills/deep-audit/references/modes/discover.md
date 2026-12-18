# `discover [scope]`

Discovery maps runtime architecture and prioritizes investigation. It does not
produce ranked findings.

Inspect, where applicable:

- executable, service, request, message, callback, and event entry points
- startup construction, registration, configuration, and feature gates
- timers, polling loops, schedulers, workers, queues, render/update loops
- filesystem, network, database, process, device, logging, and IPC boundaries
- retry, reconnect, fallback, cancellation, recovery, and shutdown paths
- normal and maximum frequency/cardinality sources

Open zero or more evidence-backed candidates, normally capped at 12 for a
repository-wide pass. Never invent candidates to meet a quota. For every
candidate record:

```text
Discovery ID: D-###
Priority: P0 | P1 | P2 | P3
Categories:
Location: exact path, symbol, and line when available
Runtime entry or suspected path:
FACT evidence already observed:
Suspected cost and amplification model:
Current depth:
Counter-evidence or safeguards already found:
Unknowns:
Required next inspection:
Recommended next mode:
```

Priority reflects investigation urgency, not confirmed severity:

- `P0`: plausible material amplification or lifecycle risk on a reachable path;
  trace next
- `P1`: strong runtime candidate with one or more important bounds unresolved
- `P2`: bounded or secondary candidate worth revisiting after P0/P1
- `P3`: low expected value, preserve only to avoid rediscovery

Also produce:

1. runtime architecture map
2. frequency and cardinality boundary map
3. thread, task, scheduler, dispatcher, lock, and queue boundary map
4. prioritized discovery queue
5. coverage gaps and excluded areas

Stop once the map is coherent and the next target is clear. With no candidates,
record why the observed work is necessary or bounded. Hand off to `report`
when eligible, or name the uncovered runtime root. Never invent work.
