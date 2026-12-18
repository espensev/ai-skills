---
name: deep-audit
description: Use when the user asks for an evidence-backed, multi-pass runtime-efficiency or scalability audit across real execution paths. Covers hot-path reconstruction, CPU, allocation/retention, I/O, concurrency, queues, retries, scheduling, and lifecycle. Do not use for diff review, one known regression with a requested fix, tests, security assessment, bounded feasibility research, or parallel remediation.
{{#claude}}
argument-hint: "[discover|trace|audit|deepen|verify|profile|resume|report] [target]"
user-invocable: true
{{/claude}}
---

# Deep Audit - Runtime and Efficiency Investigation

Reconstruct how a system actually executes, identify the multipliers that make
work operationally significant, and separate proven findings from suspicions.
Prefer a few deeply evidenced findings over a catalog of local code smells.

## Scope and Routing

Use this skill for repository or subsystem audits centered on:

- CPU work and algorithmic growth
- allocations, copying, retention, and garbage-collection pressure
- filesystem, network, database, process, device, logging, and IPC behavior
- concurrency, scheduling, locks, queues, timers, workers, and backpressure
- repeated, discarded, eager, overlapping, or retry-amplified work
- startup, steady state, failure, cancellation, recovery, and shutdown
- latency, throughput, responsiveness, scalability, and resource saturation

Route narrower requests elsewhere:

- Use `review` for a branch, PR, staged, or working-tree diff review.
- Use `diagnosing-bugs` for one reproducible failure or performance regression
  when the goal includes a fix.
{{#codex}}
- Use `discover` for bounded pre-planning research that does not require a
  runtime cost model or multi-pass audit state.
{{/codex}}
{{#claude}}
- Inspect the relevant code directly for bounded pre-planning research.
{{/claude}}
- Use `qa` for test execution, coverage, and failure triage.
- Use a security-specific workflow for authentication, authorization,
  injection, secrets, supply-chain, or vulnerability assessment. Do not claim
  security coverage from a runtime-efficiency audit.
- Use a provider's orchestration workflow when the primary request is parallel
  agents, gate ownership, implementation, and remediation. Deep Audit supplies
  the runtime investigation method; it does not own remediation gates.

This is not a style, naming, formatting, documentation, or general cleanliness
review. Mention those concerns only when they change runtime behavior, hide a
critical invariant, or block reliable operation.

## Modes

Read the [controller](references/mode-contracts.md) and **only the active mode**
before acting. Use the [state and report contract](references/state-and-report-contracts.md)
for persistence, resume or reporting. Consult the
[cost model](references/cost-model.md) when quantifying work, overlap or savings.
Resolve each link relative to its containing file. Provider invocation syntax
may differ.

| Mode | Target | Purpose |
|---|---|---|
| [discover](references/modes/discover.md) | Optional scope | Map runtime roots and prioritize candidates |
| [trace](references/modes/trace.md) | D-id or symbol | Reconstruct one end-to-end execution path |
| [audit](references/modes/audit.md) | D-id or symbol | Decide a traced candidate |
| [deepen](references/modes/deepen.md) | D-id, F-id or symbol | Challenge pivotal assumptions |
| [verify](references/modes/verify.md) | F-id | Try to disprove or narrow a finding |
| [profile](references/modes/profile.md) | D-id, F-id, M-id or hypothesis | Plan a measurement and run only if authorized |
| [resume](references/modes/resume.md) | Optional audit slug | Recover and execute one actionable step |
| [report](references/state-and-report-contracts.md) | Optional audit slug | Synthesize verified results and gaps |

For a new audit default to `discover`. For a terse continuation, use `resume`
only with an unambiguous audit root or supplied handoff. Context pressure
alone never warrants a report.

### First-Pass Mode Isolation

A new audit, whether selected automatically from natural language or invoked as
`discover`, completes one discovery slice only. It MUST NOT create `F-###` or
`V-###` records, assign finding severity, present a final/comprehensive report,
or prescribe a correction as though it were already validated. Produce the
runtime maps, evidence-backed `D-###` queue, gaps, and one exact next mode and
target. A small repository or apparently obvious issue does not waive this
gate; later `trace`, `audit`, and `verify` passes exist to prevent premature
promotion.

When an amplification claim activates only after a runtime threshold is crossed
(for example duration greater than a timer period, arrivals greater than service
rate, or failures sufficient to trigger retry growth), code shape proves the
mechanism but not that the threshold is crossed. Keep the activation and impact
as `HYPOTHESIS` or `MEASUREMENT REQUIRED` until evidence establishes the runtime
condition.

For one start every interval `I` with fixed finite run duration `D`, steady-state
active runs are bounded by `ceil(D / I)`. Absence of an in-flight guard proves
possible overlap, not time-growing concurrency. Call growth unbounded only when
evidence establishes non-completion, an accumulating queue, or feedback or
slowdown that makes duration or arrival pressure grow with overlap.

Treat bounds and eviction as counter-evidence before calling them waste or
retention problems. A capacity mismatch, cache eviction, or bounded collection
is not a finding without a proven consumer, required lifetime or hit behavior,
and operational impact. Reject or defer a plausible decoy rather than inventing
benefit for data whose use is not established.

## Authority and Safety Gate

Establish the allowed boundary before investigating:

1. **Product code:** deep audit is read-only by default. Recommend changes, but
   do not implement them unless the user separately asks for fixes.
2. **Audit state:** create repository-local state only when the request permits
   durable audit artifacts. Otherwise keep the result in the response or use a
   user-specified output path.
3. **Runtime access:** passive local inspection and existing safe tests are
   allowed when relevant. Do not run production profiling, load tests, fault
   injection, privileged diagnostics, paid workloads, or service restarts
   without explicit authority.
4. **Instrumentation:** prefer existing telemetry. If measurement requires code
   changes, dependency installation, or persistent configuration, stop at a
   measurement plan unless that mutation is explicitly authorized. Isolate any
   authorized temporary instrumentation and account for cleanup.
5. **Existing work:** preserve dirty worktree changes and distinguish source,
   generated, deployed, and live runtime copies before drawing conclusions.

An explicit narrower user restriction overrides every default allowance above.
If the user says not to run tests, probes, commands, or measurements, do not run
them even when they appear local, harmless, read-only, or useful; inspect
existing artifacts only. Never infer authority from low risk. Accurately record
every test, probe, runtime command, and measurement that was actually executed;
do not claim an activity was skipped when the tool trace shows otherwise.

If a requested measurement could materially affect users, data, cost, service
health, or machine state, report the exact risk and required authority instead
of silently executing it.

## PASS 0: Establish Current Truth

Before opening discoveries:

- resolve the repository root and applicable instruction files
- record branch, revision, dirty state, and relevant submodule or worktree state
- identify the audited source tree and any deployed or generated runtime copy
- freeze the audit scope, exclusions, workload assumptions, and environment
- locate existing architecture docs, tests, benchmarks, telemetry, and prior
  audit state, but verify drift-prone claims against current code
- state whether repository-local audit writes and runtime measurements are
  permitted

Do not treat comments, filenames, old reports, or textual call searches as
proof of live reachability. Resolve registrations, configuration, factories,
dependency injection, reflection, callbacks, generated code, framework hooks,
and native boundaries where they can affect the path.

## Cost model

Count work at a named boundary for one workload and window. For steady state,
multiply admitted starts/s by items/start, attempts/item and operations/attempt.
Count fan-out and retries once. Concurrency describes occupancy. Multiplying
a measured rate by active runs again double-counts work. Check throughput,
queue growth, suspended producers, failure and shutdown separately.

Report total and avoidable operations separately. Define the required baseline
under the same correctness constraints before using `redundant = total - required`.
Test plausible bounds and competing explanations. State what changes the
decision. Big-O, a suspicious statement or a microbenchmark alone cannot
establish operational importance.

## Evidence and Depth

Label material claims:

- `FACT`: directly established by implementation, configuration, test output,
  runtime output, or measurement
- `INFERENCE`: strongly implied by multiple facts but not directly measured
- `HYPOTHESIS`: plausible and falsifiable, with important evidence missing
- `MEASUREMENT REQUIRED`: static evidence cannot establish the key runtime fact

Use stable identifiers across passes: `E-###` evidence, `D-###` discovery,
`T-###` trace, `F-###`
finding, `V-###` verification, `M-###` measurement, and `R-###` rejected
hypothesis. Never renumber or reuse an identifier. In multi-agent work, the
controller is the only state writer and ID allocator; reviewers return proposed
records without assigning final IDs.

Track depth independently from severity:

- **Depth 0 - Shape:** suspicious pattern only
- **Depth 1 - Local:** implementation and immediate data structures inspected
- **Depth 2 - Call chain:** relevant callers, callees, and concrete runtime
  implementations inspected
- **Depth 3 - Runtime context:** trigger, reachability, frequency, cardinality,
  configuration, execution context, and lifecycle established or measured
- **Depth 4 - Amplification and semantics:** overlap, retries, failure,
  backpressure, ownership, shutdown, and correctness constraints inspected
- **Depth 5 - Validation:** the claim was adversarially verified or measured
  with objective pass and reject criteria

Do not rank a finding at Depth 0 or 1. Critical and High findings normally need
Depth 4 and an independent `verify` pass before final reporting.

## Operating loop

Run one coherent slice per pass. Apply the controller from framing to handoff.
Follow dependencies beyond the local symptom, check safeguards and compare
alternative causes. Stop at a safe boundary when the scope grows too broad.
Reconcile changed evidence in every mode, including `profile` and `deepen`.

## Finding Promotion Gate

Before creating a ranked `F-###`, confirm that:

- the reachable concrete implementation and relevant trigger were inspected
- frequency and input cardinality were proven, bounded, or assigned an `M-###`
- dominant downstream work, consumers, and resource lifetime were inspected
- execution context, overlap, retries, queueing, and slow-dependency behavior
  were considered
- failure, cancellation, disposal, restart, and shutdown were considered
- caches, bounds, pools, batching, deduplication, throttling, and rate limits
  were checked across layers
- ordering, freshness, consistency, idempotency, timing, ownership, and
  backpressure constraints were recorded
- counter-evidence was actively sought
- the operational impact is precise and falsifiable
- the recommendation is targeted and has objective pass and reject criteria

If the gate is incomplete, retain the item as a discovery, hypothesis, or
measurement requirement. `Confirmed` requires direct measurement or equivalent
deterministic proof; strong static evidence is `Supported`.

## Recommendation rules

Compare the cheapest upstream intervention with leaving the path unchanged.
Name the operation, wait or resource that should decrease, the expected range,
what breaks if the change is wrong, and how to reject it. Prefer eliminating
proven work before adding infrastructure. Caching needs a key, owner,
invalidation, synchronization and memory bound. Parallelism needs ordering,
capacity, rate limits, cancellation and backpressure.

## Persistent State and Handoff

When durable state is authorized, default to:

```text
.audit/deep-audit/<audit-slug>/
```

Use a repository convention such as `docs/audits/` instead when one exists, and
record the chosen root. State artifacts do not authorize product-code changes.

At the end of every pass, report:

- repository revision and drift status
- mode and target completed
- files, symbols, runtime roots, and evidence inspected
- identifiers opened, changed, verified, measured, or rejected
- coverage gaps and remaining uncertainty
- highest-priority next item and exact next mode

## Completion

Before a final report, account for the frozen scope, major runtime roots,
CPU, memory, I/O, concurrency, failure, cancellation and shutdown. Resolve
P0 and P1 candidates or document an explicit measurement blocker. Exclude
unresolved disputes, adversarially verify Critical and High findings, reconcile
drift and disclose gaps. Apply the full report gate even for response-only
audits, using equivalent coverage in the response. Label any report that
falls short `Interim Deep Audit Report`.

Use [depth-test.md](examples/depth-test.md) only to evaluate auditor behavior or
when a pass is stuck at a local code smell.
