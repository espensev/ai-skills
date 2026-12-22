---
name: memory-management
description: "Use when deciding what belongs in Grok memory, checking stale claims or recording lessons. Do not use for disk cleanup or routine documentation."
---

# Memory Management — Durable Memory Hygiene

Decide which facts will help a later session and where they belong.
Use the repository observation log (`data/observations.jsonl`) for passive
observations. Verify a reusable lesson before proposing it for memory.

## Commands

| Command | Usage | Purpose |
|---------|-------|---------|
| `record` | `/memory-management record <lesson>` | Write a new memory entry through the schema |
| `update` | `/memory-management update <topic>` | Update or supersede an existing entry |
| `route` | `/memory-management route <fact>` | Decide placement: comment, rules, memory, or always-loaded |
| `audit` | `/memory-management audit` | Run the schema/budget audit and report compliance |


## Discipline Core

Use the criteria below to assess candidate content. Apply the provider's
storage and permission rules before acting on any recommendation.

### 1. Decide whether it is worth recording

| Signal | Record? |
|---|---|
| Same trap hit a second time | Propose a reusable lesson with its trigger |
| Non-obvious conclusion from an adversarial review or debugging session | Yes — record the Why |
| Reusable baseline numbers (benchmarks, limits, comparisons) | Yes |
| One-off bug, fixed, no reusable lesson | No — the commit message is enough |
| Transient state that will change soon | Only if it keeps mattering across sessions |
| Low-frequency but critical (untouched for months, still the only truth) | Keep while useful, regardless of age |

### 2. Typed schema — four types

| Type | Meaning | Required content |
|---|---|---|
| `user` | Who the user is: role, expertise, preferences | — |
| `feedback` | A lesson learned: SDK bug, platform limit, correction | A **Why** section AND a reuse trigger (a How-to-apply section, or scenario keywords in the description) |
| `project` | State snapshots: architecture, in-flight work, decisions | — |
| `reference` | Deep topic reference, SOPs, reusable pipelines | — |

The Why is mandatory for feedback because without the reasoning, the next
session re-litigates the same decision and often lands on the same wrong
conclusion.

### 3. Locality routing — write it where you'll trip over it

| Trigger | Destination |
|---|---|
| Staring at one line/block; the WHY fits in a sentence | Inline code comment, directly above the line |
| Multi-point contract over a known set of files | Path-scoped rules (see runtime mechanics) |
| A scenario, error class, or cross-file/platform pitfall | The memory store (this skill) |
| A rule every session must follow | Always-loaded context (see runtime mechanics) |

**File-bound feedback defaults to SPLIT**: the file-local kernel goes into an
inline code comment (grep that code first — an equivalent comment often
already exists); memory keeps only the cross-cutting principle plus a pointer
to the file.

Anti-over-migration guardrails (prefer memory when unsure):

- If removing the specific file still leaves a general lesson, it stays in memory.
- Platform/SDK behavior that reproduces across files stays in memory.
- Keep a retirement note ("X retired — see Y") while it directs readers to a
  replacement or prevents reuse of X.
- Keep investigation procedures and the reasoning behind business decisions.


---

## Grok memory

Start with the active Grok instructions and the selected workspace. Check
`GROK_HOME` and the current memory rules before relying on a path. Use
`memory-v2` only where the active installation declares it. Keep global
and workspace topics separate. Respect any protected topics or projects.

For a bare invocation, audit the relevant claims read-only. Verify each
against its source and report proposed corrections. For an authorized
update, use only the declared writable surfaces, such as topic Markdown
or the observation inbox. Never edit generated indexes, databases or
archives. If the target or authority is unclear, offer the draft inline.







---

## Machine Provenance

Machine-sensitive memories must distinguish the controller from any target:

- `machine_scope`: `local`, `remote`, `shared`, `portable`, or `unknown`
- `controller_machine_id`: the verified machine running the agent
- `target_machine_ids`: explicitly named remote targets, if any
- `transport`: `local`, `ssh`, `shared`, or `unknown`

Never infer a machine from a working directory, username, repository history,
snapshot filename, or prose mention. For new machine-sensitive memory, stop if
controller or target identity cannot be verified. Historical material stays
`unknown` unless provenance can be proved; do not manufacture certainty during
backfill.

---

## Workflow

1. Classify the request: recall → read; explicit lesson → propose/record;
   correction → verify before updating. Audit by default.
2. For recall: search the always-loaded index first, then only the one or two
   backing topic files needed; verify drift-prone facts live when practical.
3. For `record` or `update`: apply the gate and schema, determine machine
   scope, then apply the explicit request and write authority checks above.

---

## Integration

| Skill | How Memory Management Helps |
|-------|------------------------------|
| Observation log | `data/observations.jsonl` records observations; memory-management routes durable lessons into schema-clean memory |
| `/docs-sync` | Docs drift checks complement memory audits — different truth surfaces |
| `/review` | Review findings worth keeping become `feedback` entries with a Why |
| `/qa` | Repeated QA findings are candidates for reusable lessons |

---

## Conventions

- Current project trackers and verified live state outrank historical memory.
- Do not report unverified historical or machine-specific claims as current.
- Keep provider-neutral discipline aligned across the sibling packages, while
  preserving each provider's distinct memory authority and write surface.

---

## Output

Default response shape:

1. Placement decision or findings, including machine scope when relevant.
2. What was written (entry, update, or note), when the user authorized a write.
3. Self-check or audit results.
4. Anything deferred for confirmation or follow-up.
