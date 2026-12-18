---
name: diagnosing-bugs
description: "Use when reproducing, diagnosing or fixing a specific bug, hook failure or performance regression. Do not use for routine test triage or a broad runtime audit."
{{#claude}}
argument-hint: "[<symptom|command>] - loop | perf | fix | postmortem"
user-invocable: true
{{/claude}}
---

# Diagnosing Bugs - Tight Feedback Loop

Use `{{cmd}}diagnosing-bugs <symptom>` to isolate a reported failure. Match
the evidence and stopping point to the question.

## Choose the stopping point

| Request | Command | Finish with |
|---|---|---|
| Reproduce or isolate | `loop` | A repeatable command, expected result and observed symptom |
| Explain the cause | Diagnosis only | The evidence, likely cause, uncertainty and smallest next check |
| Measure a slowdown | `perf` | A comparable baseline and a measured regression or a stated gap |
| Correct the bug | `fix` | A minimal correction verified by the original reproduction and regression test |
| Explain a resolved incident | `postmortem` | Cause, evidence, coverage and prevention |

A concrete bug report defaults to `fix` unless the user limits the scope.
For a question about why something failed, stop after diagnosis. Use existing
evidence and permitted probes. A read-only request excludes instrumentation
edits, new tests and temporary harness files. No mode grants permission to
restart services or change live state.

## Core Rule

For a fix, establish a check that fails on the reported symptom before
editing. For diagnosis from supplied evidence alone, explain what that
evidence establishes, label hypotheses and identify the smallest missing
check. Do not claim to have reproduced anything you did not run.

A valid loop is:

- **Specific:** it asserts the user's symptom, not just "does not crash".
- **Runnable:** it can be run unattended by the agent.
- **Deterministic enough:** it gives the same verdict, or raises a flaky
  reproduction rate high enough to debug.
- **Fast enough:** seconds if possible; narrow minutes only when the system
  genuinely requires it.

If reproduction is blocked, report what was tried and which evidence is
missing. Ask for a log, trace or fixture only when needed to proceed.

---

## Phase 1: Build the Feedback Loop

Read local context first: `CONTEXT.md`, `{{ctx}}`, nearby ADRs, failing test
docs, and the smallest relevant source area.

Choose the first permitted loop that can expose the symptom.

1. Existing failing test narrowed to the bug.
2. New regression test at the seam that reaches the real bug path.
3. CLI invocation with fixture input and expected output.
4. Curl or HTTP script against a running dev server.
5. Headless browser script with DOM, console, or network assertions.
6. Replay of a captured trace, request, event log, or payload.
7. Throwaway harness that calls the smallest real code path.
8. Property, fuzz, stress, or repetition loop for nondeterministic bugs.
9. Differential loop against an older version, config, dataset, or commit.
10. Human-in-the-loop script only when a manual click is unavoidable.

Record the exact command and one observed result before moving on.

### Tighten the Loop

Make the signal sharper before expanding the search:

- Assert the exact symptom.
- Cut setup cost.
- Pin time, random seed, locale, environment, and filesystem paths when useful.
- Remove unrelated services, data, and initialization.
- For flaky bugs, run repeated attempts and report the reproduction rate.

### Wrapper and Hook Failures

When a command is wrapped by lifecycle hooks, the diagnostic surface includes
both the wrapped command and the hooks around it. Build a two-part loop: one
minimal invocation that reproduces the visible hook banner and one direct probe
of the hook command or launcher. A valid wrapped command and a failing hook can
coexist.

1. Capture the exact event and tool label, status, exit code, stderr, and time.
2. Enumerate matching registrations from the effective provider configuration
   and the contributing plugin manifests. Identify the owner before proposing a
   change.
3. Replay the exact launcher token from the registration in the same process
   environment. Do not silently substitute a similar command.
4. Classify the failing boundary: registration, launcher/dependency, hook body,
   wrapped tool, or post-processing.
5. Re-run the original wrapped invocation after the repair; a direct launcher
   probe alone is not end-to-end verification.

On Windows, resolve the exact launcher token with `Get-Command <token> -All`
and `where.exe <token>`, then run it and record `$LASTEXITCODE`. `python3` is
not evidence about `python`; they can resolve to different executables, and an
App Execution Alias can fail while another Python installation works.

Treat enabled status, registration, and byte convergence as configuration
evidence, not behavioral health. Treat an installed plugin cache as evidence,
not an editing surface: repair the owning source or supported provider setting.
Do not blame the wrapped payload from a `PreToolUse` or `PostToolUse` banner
until the hook boundary has been separated and reproduced.

---

## Phase 2: Reproduce and Minimize

Run the loop and watch it fail for the right reason.

Confirm:

- The observed failure matches the user's symptom.
- The failure reproduces across repeated runs, or has a measured flaky rate.
- The error text, bad output, timing, or UI state is captured.

Minimize one variable at a time: input, config, caller, data, service, or timing.
Keep only load-bearing elements. Do not discard the original unminimized loop;
it is the final verification command.

---

## Phase 3: Hypothesize

Create 3-5 ranked, falsifiable hypotheses before changing code.

Use this format:

```text
If <cause> is true, then <probe/change> should make <observable> change.
```

Surface the ranked list when useful, but do not block progress if the user is
not present. Test the highest-value falsifiable probe first.

---

## Phase 4: Instrument

Probe one variable at a time. Prefer existing traces, a debugger or a REPL.
Add temporary logs only when edits are in scope.

For temporary logs:

- Prefix every line with a unique tag such as `[DEBUG-7c4a]`.
- Keep the probe small.
- Remove every tagged line before handoff.

For performance regressions, measure before fixing. Capture baseline timing,
profiler output, query plan, flamegraph, or benchmark output, then compare after
the change.

---

## Phase 5: Fix and Lock Down

For an authorized fix, use the following steps when a suitable test seam exists.

1. Turn the minimized repro into a failing regression test.
2. Run it and confirm it fails for the expected reason.
3. Apply the smallest fix that explains the evidence.
4. Run the regression test.
5. Run the original Phase 1 loop.

If no correct test seam exists, document that as part of the finding and still
verify with the original loop. Do not add a shallow test that cannot catch the
real failure mode.

---

## Phase 6: Cleanup and Handoff

For an implemented fix, confirm the following before reporting completion.

- Re-run the original loop and report the command.
- Run the regression test or explain why no correct seam exists.
- Remove temporary debug logs and throwaway harnesses, unless they were
  intentionally promoted to tests or documented tools.
- State the confirmed cause and why the fix addresses it.
- Note what would have prevented the bug: test coverage, guardrail, type,
  schema, observability, or architecture change.

If the same blocker repeats after real attempts, stop with the exact missing
artifact or access needed rather than inventing a diagnosis.
