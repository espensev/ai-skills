---
name: memory-management
description: "Use when recording lessons or decisions into agent memory, compressing or pruning memory, filtering out stale, false, or irrelevant entries, auditing memory health, or deciding whether a fact belongs in memory, rules, code comments, or always-loaded context. Governs the agent memory store with a typed write schema, locality routing, and a hard index budget. Do not use for the repo observation log or for ordinary code comments and docs."
argument-hint: "<record|update|audit|route|compress> — memory hygiene operation"
user-invocable: true
metadata:
  extracted-from: jau123/claude-memory-manager
  portable-since: 2026-07-02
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
| `compress` | `/memory-management compress` | Back up the store, merge duplicates, fix stale claims and remove verified obsolete entries under `references/compress.md` |

Route a bare fact. When asked to save a specific lesson, verify and record
it. For a vague request, propose what to add, update or split and wait for
user confirmation before writing.
An explicit `audit` is read-only. For cleanup, run `compress`. A bare
`/memory-management` runs `audit`, then `compress` on its findings.
Apply the backup and confirmation rules in `references/compress.md`.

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

### 4. Update before create

Prefer updating the existing topic file; create a new one only when the topic
is orthogonal. Split signals:

- existing file > 100 lines and the addition is orthogonal to its topic
- existing file already has 5 or more H2 sections
- total length crosses ~150 lines after the addition (evaluate a split)
- the addition does not match the file's declared title/description
- an index group reaches 15+ entries — build a hub file and point entries at it

Superseded protocol: when a conclusion is overturned, the old file gets
`⚠️ Superseded by [[new-slug]]` at the top and the new file states what it
replaces.

Flag a false claim as soon as you verify it. Cite the check and stop relying
on the claim. During a read-only audit or while confirmation is pending,
report the correction inline without editing. When authorized, correct or
supersede the entry under the selected operation's rules.

### 5. Index budget

Use these local targets to stay within Claude Code's startup limits.

- Crown entries ("read this before touching X") ≤ 160 chars, placed near the top as truncation insurance.
- Normal entries ≤ 110 chars (advisory).
- Long-tail entries packed into aggregate lines: `topic → [a](f1.md) · [b](f2.md)` — 5–10 files per line.
- Short link labels: `[foo-bar](foo-bar.md)`, never the filename twice.

Slimming priority when over budget (compressing descriptions FIRST is the
worst move — it self-harms recall):

1. Migrate file-local entries out (to code comments / rules) — the index shrinks AND hit rate rises.
2. During `compress`, remove retirement notes only after verifying that nobody still needs the redirect or warning.
3. Move crown entries to the top.
4. Tier the budgets (crown / normal / aggregate).
5. Compress individual descriptions — last resort.

### 6. Description quality — the description IS the hit rate

Recall is an index scan, not semantic search. Every description must pack
scenario keywords + the core conclusion:

| Good | Bad |
|---|---|
| `browser-side supabase.from() mutation deadlocks after tab switch — use fetch() against the REST API` | `Supabase issues` |
| `RLS policies must wrap auth.uid() in (SELECT ...) or it re-evaluates per row` | `RLS performance` |

The test: can you imagine the future question that would match this
description? If not, it isn't done.

### 7. Group the index

- Fewer than 15 entries — keep a flat list.
- 15–25 entries — organize them into 3–5 groups.
- More than 25 entries — freeze the groups. Add entries to existing groups
  and cross-reference other themes as needed.

### 8. Self-check after writing

- Type correct? Naming correct? Frontmatter complete?
- feedback → Why present + reuse trigger?
- Description passes the future-question test?
- Does the index follow the grouping rule in §7?
- Split thresholds respected?
- Index still under budget?

---

## Claude Code Mechanics

### Where memory lives
Check `/memory` for the active store. By default, worktrees and subdirectories
of a repository share one memory directory. Pass the actual directory to
the audit tool with `--dir` if its working-directory guess differs.

### Startup limits

With auto memory enabled, [Claude Code](https://code.claude.com/docs/en/memory#how-it-works)
loads up to **200 lines or 25KB** of `MEMORY.md` at startup, whichever comes
first. It reads topic files on demand. Near a limit, Claude Code prompts
you to shorten the index. An over-limit write succeeds, but Claude Code
returns an error asking for a rewrite. The next load drops the excess.
Shorten the index and recheck it.

The audit tool uses local warnings for lines, decoded characters and UTF-8
bytes. See `references/audit-tool.md` for the thresholds.

### Canonical file schema

- Filename: kebab-case slug matching `name:` — `ai-skills-share-topology.md`. No `type_` prefix.
- Required frontmatter:

  ```yaml
  ---
  name: kebab-case-slug
  description: scenario keywords + core conclusion
  metadata:
    type: user | feedback | project | reference
  ---
  ```

  Legacy flat `type:` is accepted by the audit tool as input but never written.
- `feedback` bodies carry `## Why` (or `## Root cause`, or bold-inline `**Why:**`).
- Index lines: `- [short-label](file.md) — hook`.

### Path-scoped rules

[Rules with `paths` frontmatter](https://code.claude.com/docs/en/memory#path-specific-rules)
load on a matching Read, Write, Edit or qualifying Bash read. Project patterns
start at the directory containing `.claude/`. User patterns start at the
session's primary working directory. Shell edits such as `sed -i` do not
trigger them. Put instructions needed for every edit in startup rules.

### Enforcement

Keep memory checks advisory. Do not add blocking hooks.

### Audit tool

Set `CLAUDE_MEMORY_DIR` to the intended project's memory directory. Select
the audit tool for the installation you use. A full global install includes
the runtime alongside the skill folders.

```bash
skills_root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
audit="$skills_root/scripts/memory_audit.py"
```

- For a skills-only install, the runtime is absent. From the Ai-Skills
  checkout root, use `audit=claude-skills/scripts/memory_audit.py`.
- For a project install with the runtime, use `audit=scripts/memory_audit.py`
  from the project root.
- Use another account's tools only when the installation is intentionally
  shared. Select that tool path explicitly and keep the target memory directory.

```bash
python "${audit:?Select the audit tool first}" --dir "${CLAUDE_MEMORY_DIR:?Select the memory directory first}"
```

The default lookup without either directory override uses `~/.claude` even
when the selected account differs. See `references/audit-tool.md` for details.

Resolution precedence: `--dir` > `CLAUDE_MEMORY_DIR` env > cwd-derived
default. Exit 0 means the audit ran. Read the report for violations and check
for ≥ 95% hard-rule compliance. Exit 2 means the directory is missing or unreadable.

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
   correction → update; bare fact → route; "clean up / prune / shrink
   memory" → compress; "audit / report health" → audit; bare invocation →
   audit, then compress on its findings.
2. For recall: search the always-loaded index first, then only the one or two
   backing topic files needed; verify drift-prone facts live when practical.
3. For `record` or `update`: apply the gate and schema, determine machine
   scope, then write the topic file and index entry per the mechanics above.
4. For `audit`, run the audit tool and report the findings. Stop there for a
   standalone audit. For cleanup or a bare invocation, continue to compression.
5. For `compress`: follow `references/compress.md` end to end — back up,
   verify claims against live state, classify (always-loaded duplicates
   first, false or drifted claims, obsolete retirement notes, irrelevant entries,
   same-scenario merges), rewrite survivors, rebuild the index, then run
   both `scripts/verify_memory.py` and the audit tool. Only `compress` can
   delete entries, and it requires a backup. Confirm before deleting anything
   you cannot verify live, changing entries with remote or unknown machine
   scope, or restructuring the whole store.

---

## Integration

| Skill | How Memory Management Helps |
|-------|------------------------------|
| Observation log | `data/observations.jsonl` records observations; memory-management routes durable lessons into schema-clean memory |
| `/docs-sync` | Optional. Use it when available to check documentation drift. |
| `/review` | Review findings worth keeping become `feedback` entries with a Why |
| `/qa` | Repeated QA findings are candidates for reusable lessons |

---

## Conventions

- Propose-then-confirm for vague record triggers; never bulk-write new
  memories unprompted. An explicit cleanup request or a bare invocation
  authorizes the safe-fix classes in `references/compress.md`.
- Update before create; no new index groups once grouping is frozen.
- Descriptions carry scenario keywords + conclusion, ≤ 160 chars.
- `audit` alone is read-only. For `compress`, apply the backup and confirmation
  rules in `references/compress.md` before making changes.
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
