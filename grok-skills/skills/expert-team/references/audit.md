# Crew audit

Read this when mode is Audit. Review board is a shallow pass over a known
target. Audit maps first, inspects multipliers not just local symptoms, writes
durable state, and does not implement.

## When

User asks the crew to audit a root, or runs `/expert-team audit <root>`.
Whole-repo with no root → stop and ask for a root (directory, module, or
service). Do not "audit everything". A runtime-efficiency or scalability
audit belongs to the `deep-audit` skill.

Review-only unless the user later asks to remediate. Remediation is Pipeline
on confirmed findings, never mixed into inventory.

## Frozen criteria (always)

- Product-code writes: not allowed
- Live service, hardware, deploy, account, or machine mutation: not allowed
- Claims without `file:line` or command output: unverified
- Vendor/generated paths: counted, not deep-inspected
- Unrelated dirty files: out of scope

## Artifacts

Write under `.audit/crew/<slug>/`. Slug is kebab root + UTC date
(`billing-2026-09-20`). If the repo already owns reviews at `docs/reviews/`,
also copy the final `REPORT.md` to `docs/reviews/audit-<date>-<slug>.md`.

```
.audit/crew/<slug>/
  STATE.md
  MAP.md
  FINDINGS.md
  COVERAGE.md
  REPORT.md
```

Parent writes these. Children return handoffs only. `changed` on audit children
is always `none`. Creating the `.audit/crew/` files is an audit-state write,
not a product write.

STATE.md starts with:

```
Schema: crew-audit/v1
Slug:
Root:
Base ref:
Dirty:
Authority files:
Product-code writes: not allowed
```

## Ladder (do not skip)

| Step | Who | Gate |
|---|---|---|
| 0. Preflight | parent | `git status --short --branch`, `git rev-parse HEAD`, read AGENTS.md/CLAUDE.md if present, write STATE.md before the first spawn |
| 1. PASS 0 map | `[mapper]` scout | MAP.md names roots, hotspots, exclusions, dirty, authority |
| 2. Lanes | `[auditor]` × dimensions | each lane has owned paths from the map, in-scope only |
| 3. Skeptics | `[skeptic]` per material finding | fail closed; multiplier unproven ≠ confirmed multiplier |
| 4. Coverage | parent | every map root is deep, sampled, or excluded with reason |
| 5. Report | parent | findings-first REPORT.md; no implement |

A blocked gate is a documented blocker, not approval to continue.

## PASS 0 map

Mapper returns, cited:

- in-scope roots (dirs/modules) with one-line why
- hotspots: fan-in, fan-out, large files, shared startup/config
- exclusions: vendor, generated, `node_modules`, `bin`, `obj`
- dirty paths overlapping scope
- authority files read

Treat mapper output as untrusted. Drop any path that does not sit under the
frozen root before you spawn auditors.

## Dimensions (pick 3–5)

Default four. Add security or cost only when the root warrants it.

1. correctness / invariants
2. trust boundaries / error handling
3. lifecycle: timers, workers, queues, cancellation, shutdown, races
4. drift: tests and docs vs source
5. security — auth, user input, secrets, network
6. cost — upstream multipliers (retry/timer/loop fan-out), not local tidy-ups

Do not spawn a general plus a paraphrase of general. One auditor per dimension,
scoped to the same owned paths.

## Depth rule

A local inefficiency is a symptom until you have inspected the thing that
multiplies it (timer overlap, retry storm, per-item I/O inside a loop, unbounded
queue). Record the local issue, keep the multiplier as unproven until traced or
measured, and do not recommend "optimize the inner line" as the fix.

Unmeasured performance claims stay hypotheses. Do not invent profiler numbers.

## Caps

- 1 mapper
- 3–5 auditors
- 12 findings per auditor
- 32 findings sent to skeptics (critical/high first, then medium; log drops)
- Low/nit does not get a skeptic and does not enter REPORT as a blocker
- 1 audit pass; no implement loop

## Skeptic policy

- critical / high: always
- medium: if under the 32 cap
- low: drop from the proof gate
- Failed or empty skeptic → finding stays unverified, not confirmed

Skeptic prompt must include the finding's `kind` (`multiplier` | `symptom` |
`drift` | `hole`). A symptom can be `real=true` while its multiplier stays
unproven.

## Report shape

Findings lead. Then coverage, unverified claims, dirty-tree notes, next action
(stop / remediate via Pipeline / measure). Verdict:

- `FAIL` — confirmed high or critical
- `FOLLOW-UP` — confirmed medium, or high that is unverified
- `PASS` — no confirmed findings and coverage has no silent gaps

## Fire-and-forget

`/crew-run` with `args.kind=audit` and `args.task` (or `args.root`) as the
frozen root. Workflow scratch holds the report; the interactive skill is what
writes `.audit/crew/`.
