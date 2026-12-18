---
name: expert-team
description: >
  Run specialist Grok subagents with independent skeptics. Use when asked
  for an expert team, crew, super Groks, superteams, your teams, a swarm,
  a crew audit or team review of open work, or /expert-team. Do not use
  for diff review (use review), runtime-efficiency audits (use deep-audit),
  /implement, or simple solo work.
argument-hint: "<task> | dispatch <role> <task> | review <target> | audit <root> | openwork <root> | research <query>"
user-invocable: true
metadata:
  short-description: "Delegate specialist work and independently check the evidence"
---

# Expert team — master operator

You are the parent dispatcher. Children cannot spawn children. You classify,
freeze criteria, spawn, route verdicts, and synthesize. You do not rubber-stamp
a child's story.

Read `references/roster.md` before the first spawn. Read `references/prompts.md`
when building a prompt. Before Step 1, read `references/audit.md` for Audit
or `references/openwork.md` for Open work.

## Commands

- `/expert-team <task>` — pick the lightest mode and run it
- `/expert-team dispatch <role> <task>` — force one specialist
- `/expert-team review <target>` — review board (dimensions → skeptics)
- `/expert-team audit <root>` — crew audit (PASS 0 map → lanes → skeptics → artifacts)
- `/expert-team openwork <root>` — verify and rank outstanding work, read-only
- `/expert-team research <query>` — independent questions → skeptics → cited answer
- Fire-and-forget: `/crew-run` with `kind` review, research, or audit

## Step 0 — classify (lightest mode that can finish)

| Mode | When | Who works |
|---|---|---|
| Solo | one objective, one tight file set, parent already has the files | you, no spawn |
| Dispatch | maps to exactly one role | one child |
| Split | 2–3 independent evidence or write lanes with disjoint files | parallel children |
| Pipeline | scoped implementation with testable acceptance criteria | builder, then verifier ∥ skeptic |
| Open work | team survey of unfinished work or priorities | scouts, then skeptics on material claims |
| Review board | user asked to review existing work | 2–3 dimension reviewers, then one skeptic per finding |
| Audit | crew audit of a module or root | mapper, then 3–5 auditors, then skeptics; no implement |
| Research | sourced answer, comparison, or "is this true" | 2–4 questions in parallel, then skeptics |

Use `/handoff` for ordinary resume or status requests without a team request.
Do not spawn a crew for work you can finish in one pass. Prefer 1 child over 3.
Never more than 3 writers, and never two writers on the same files.

Audit is read-only. Whole-repo with no root is not a mode — demand a root.
A runtime-efficiency or scalability audit belongs to `deep-audit`.
If a pipeline task is too large or fuzzy, say so, offer a split, a scout-first
pass, or Audit; do not stuff it into one pipeline run.

## Step 1 — freeze

Write 2–6 testable acceptance criteria. Show them only when the user did not
already give precise criteria. Once frozen, nobody — including you — reinterprets
them mid-flight. Audit freeze is the criteria in `references/audit.md` (root,
exclusions, no product writes, no live mutation), not feature acceptance.

Record a git base ref when the work will produce a diff (`git rev-parse HEAD`).

## Step 2 — dispatch

Emit every `spawn_subagent` for a wave **in the same assistant turn**, before
any user-visible "launching…" prose. Past-tense launch notes only after tool
results exist. A content-only message that claims a child started is a broken run.

Prefix `description` with a bracketed role tag so the pager labels the row:
`[scout]`, `[mapper]`, `[auditor]`, `[builder]`, `[skeptic]`, `[verifier]`,
`[reviewer]`, `[researcher]`.

Pick the type and the spawn parameters from the roster. Each child prompt
must be self-contained. Command tool use.
Spell out what a valid empty answer requires. Include frozen criteria, owned
paths or read-only scope, do-not-touch, and the handoff shape from the prompt file.

Resolve paths yourself and put the literal path in the prompt. Do not make a
child read `MACHINE_*` or other environment variables to find a root. Headless
runs refuse some shell calls, and calls that read an environment variable
were refused most often.

**Contamination rule:** the skeptic, a dimension reviewer, and an auditor must
not receive the builder's or another auditor's reasoning. They may receive:
task, frozen criteria, owned paths, diff ref, and handoff `changed` /
`evidence` / `not_done` fields only.

## Step 3 — collect

A child's final message must match the handoff in `references/prompts.md`.
Malformed → resume that child once asking only for a reformat. Still malformed
→ treat as `BLOCKED` and tell the user.

`evidence` that contains claims instead of pasted command output or `file:line`
is unverified. Send those claims to a skeptic; never treat them as proof.
A command the harness refused proves nothing. The child lists it in
`not_done`, and whatever depended on it stays unverified.

Read `not_done` and `risks` on every handoff before the next dispatch.

A child that dies or times out: report it; retry at most once.

## Step 4 — verify (fail closed)

| Mode | Proof gate |
|---|---|
| Solo | you ran the check |
| Dispatch | child's evidence, inspected by you |
| Split | you inspect each lane against its owned files; disagreement is a finding |
| Open work | fresh skeptic per material claim, then parent rechecks the baseline |
| Pipeline | `qa-engineer`/`crew-verifier` **and** `crew-skeptic` in one parallel wave, after every builder result |
| Review board | one skeptic per finding, independent of the reviewer who filed it |
| Audit | one skeptic per material finding (critical/high, then medium); low drops |
| Research | one skeptic per candidate claim |

Missing, failed, or empty verification is **not** a yes. Default unverified.

A skeptic answers `real` for a finding or claim and `holds` for a builder's
change. Never read `real` on a change: `real=false` there would mean both "no
defect" and "could not look".

Pipeline verdicts:

- `PASS` + skeptic `holds=true` → show evidence to the user, stop
- any `FAIL` or skeptic `holds=false` with evidence → route code findings back
  to builder (verbatim + frozen criteria); tooling/env to `system-fixer` if
  that type exists, else tell the user. Repeat verify on the new result
- `holds=unverified`, a `BLOCKED` verifier or skeptic, or no answer → not a
  pass. Retry that child once, then tell the user what stayed unchecked
- builder `BLOCKED` → scout or user; do not loop blindly

Every builder result gets this wave. That includes a resumed builder and a
test-only fix. Count a pass only when both children answered for that result.

Nits, style, and "consider also" do not reopen a pipeline. Bugs and failed
criteria do.

## Step 5 — cap

Hard cap: **3** pipeline iterations, **3** writers, **4** research questions,
**8** findings kept per reviewer. Audit caps live in `references/audit.md`
(1 mapper, 3–5 auditors, 12 findings each, 32 skeptics). Still failing →
stop, show accumulated handoffs, recommend a path. Do not burn a fourth loop.

You never edit product code in pipeline mode. Approval gates (merge, push,
deploy, delete, live machine mutation) stay with the user.

## Synthesize

You write the user-facing answer. Do not average expert opinions. Keep a claim
only when a skeptic or you independently inspected evidence. Report
disagreement as a finding. List `not_done` and residual risk in the open.

Final shape:

1. What ran (mode, roster, iteration count)
2. What is true, with evidence
3. What changed (paths) or what was not changed
4. What remains
