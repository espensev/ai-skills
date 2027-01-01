---
name: discover
description: "Use for bounded codebase questions about dependencies, impact, patterns, constraints, feasibility or optimization opportunities. Do not use for implementation, diff review or a multi-pass runtime audit."
---

# Discover

Answer the question from repository evidence. Return findings inline by default.
Read-only requests leave files untouched. Discovery alone never authorizes
implementation or campaign planning. The researchers it dispatches stay
read-only.

## Frame the question

For `$discover <question>` or an ordinary research request, identify the decision
the answer should inform. For a simple lookup, answer directly. For broader
questions, group the work into up to seven specific questions per pass. State
material assumptions. If a question requires running the application or calling
an external service, separate what the code proves from what needs a live check.

For example, to assess splitting `collector.py`, trace public imports, callers,
internal references, module-level side effects and tests that rely on the
existing module boundary.

## Inspect the smallest relevant scope

Use `rg --files` and `rg -n` or equivalent repository search to locate candidates.
Read definitions and callers before treating a name match as a dependency.
Check generated sources, aliases, dynamic registration and configuration when
they could change the answer. State search limits that affect completeness.

| Question | Evidence to gather |
|---|---|
| Dependency map | Trace imports and call edges from entry points. Show verified cycles and shared dependencies. |
| Impact | Identify consumers, behavior changes, tests and coverage gaps. |
| Feasibility | Check library, schema and operational constraints. Name prerequisites and viable alternatives. |
| Pattern inventory | Compare representative implementations and cite variants or exceptions. |
| Gap analysis | Compare requirements with current behavior and rank the missing pieces. |
| Public interface | Trace exports, route registrations, configuration keys and signatures to their definitions. |

If a question grows beyond roughly 20 files, split it by module or entry point.
Use parallel research when it is useful for independent work, with at most
three researchers. A small lookup needs no delegation.

## Optimization questions

Separate requested candidates, incidental suggestions and deferred work.
Check for repeated I/O or parsing, allocations, duplicate helpers, dependency
overlap, redundant builds and verification gaps. For each viable candidate give
the evidence, risk, confidence and a way to verify the result. Record the
baseline metric and measurement method if available. Otherwise identify the
missing baseline and avoid claims of measured savings.

For a multi-pass investigation of runtime behavior use `$deep-audit`. For an
explicitly requested campaign pass dependencies, ownership conflicts, risks
and open questions to `$manager plan`. A single local improvement needs no
campaign.

## Answer and stop

1. Answer each question with evidence from `file:line` or command output and
   explain the practical implication. Distinguish inference from observed facts.
2. State the constraints, risks and unresolved questions that affect the
   decision. Mark incomplete coverage as partial. Recommend a next step only
   when useful, including the smallest missing check if the answer is uncertain.
3. Save a document only when requested, required by the repository or needed
   for an authorized downstream workflow. Respect any read-only constraint.
   Use the designated path or `docs/discovery-{short-slug}.md` and report the
   verified path. Inline findings can be used directly in the same session.
4. Stop after answering a research-only request. If the user also asked for
   changes, carry the evidence into that separately authorized step.
