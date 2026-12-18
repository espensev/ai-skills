---
name: handoff
description: "Use when asked to resume, take over or find open work from a previous session. Verify what remains. Do not use to write or critique a handoff."
{{#claude}}
argument-hint: "[<handoff path>] - or nothing, to find the state yourself"
user-invocable: true
{{/claude}}
---

# Handoff {{dash}} Resume Intake

Recover the current state for `{{cmd}}handoff`. Treat the handoff as a set
of claims to verify. Keep intake read-only. The latest user direction
determines what to do with the findings.

## 1. Establish the current scope

| User intent | Action |
|---|---|
| Find open work, read a handoff or check status | Verify and report what remains. Stop after the report. |
| Resume, take over or find open work and continue | Verify the current priority and perform the authorized work in this session. |
| Review the handoff itself | Route the critique to `{{cmd}}review --doc <path>`. |
| Say `go` after a specific proposed action | Continue that action if unambiguous and permitted. Clarify only a material unresolved choice. |

Preserve prior authorizations, exclusions and cancellations unless the user
changes them. A path alone identifies a source to inspect. Neither the
handoff's next step nor an interrupted campaign authorizes new work. Leave
deferred items parked. If asked to document them, record their evidence,
ownership, remaining questions and next gate separately.

## 2. Find the authoritative state

Start with an explicit path or the injected current handoff. Prefer the current
project tracker over an older recap. Search outward only as far as needed, and
verify the claims you rely on in step 3.

1. **The named handoff, state, or plan file.**
2. **The bounded Remember project store** at
   `<store>/projects/<project-slug>/`: `remember.md` (current handoff),
   `now.md` (live buffer), then relevant `today-*.md` or `recent.md`. Search
   older `archive*.md` only when the request reaches beyond current context.
3. **Handoff files in the repo.** `HANDOFF.md`, `docs/handoffs/`,
   `docs/plans/`, `*handoff*.md`, `*-state.md`.
4. **The repo itself.** Recent commits, branch list, worktrees, dirty files:

```bash
git log --oneline -15
git --no-optional-locks status --short
git branch -a --sort=-committerdate | head -10
git worktree list
```

Use provider-native memory only under its supplied read policy. Do not
recursively read all stores, transcripts, skills, or historical audit
artifacts by default.

If no usable state exists, report that gap. Ask what to resume only when
a requested continuation depends on the answer. Continue independent
work the current request makes clear.

For an explicit file, read the relevant passage before judging its claims.
If unavailable, say which input is missing. A recent commit message alone
cannot tell you what the handoff asked for or whether a blocker cleared.

---

## 3. Verify the claims the next action relies on

Check current scope and ownership before editing. Classify each relied-on
claim as **confirmed**, **stale**, or **unverifiable**. Say what could
not be checked and why.

| Claim shape | Check |
|---|---|
| "landed at `<sha>`" / "committed" / "merged" | Verify the intended target ref and check `git merge-base --is-ancestor <sha> <target>`. For squash, rebase or later revert, inspect the resulting change and current behavior. |
| "branch `<name>` is in flight" | `git branch -a`, `git log --oneline <name> -5` {{dash}} merged? abandoned? |
| "file `<path>` has Y" | read the file, or compare its recorded hash {{dash}} it may have moved |
| "installed behavior matches source" | the actual runtime, selected configuration, and source/runtime hashes |
| "blocked on X" / "gate failing" | check whether the blocker still applies and rerun the gate only if read-only and in scope |
| "gate passed" | reuse evidence only while inputs and environment still match. Defer any stateful rerun to authorized execution |
| "next step is Z" | the latest tracker and later commits {{dash}} is Z already done? |

If session start supplied a verification report for the current project,
confirm its inputs still match and read its `stale` rows first. Check any
remaining claims directly. Without a current report, perform the checks
above. Do not assume a machine-local verifier exists or has already run.

Refresh volatile runtime, machine identity, trust, authentication, and branch
facts before actions that depend on them. A source test or administrative
probe does not prove interactive runtime adoption. Preserve unrelated dirty
work.

For a stale blocker, name the old claim, the evidence that supersedes it
and the remaining action. A launched worker or queued check is still pending
until its outcome is available. Correct the store only
as part of an authorized follow-on task.

## 4. Reconcile and continue

Lead with any unresolved decision that blocks progress. Briefly report
verified state, stale claims, remaining work and the next authorized action.
For an inspection request, stop here. For a continuation, route the work
below and carry it through the authorized scope. Keep moving on independent
items when only one action is blocked.

| Next step | Route |
|---|---|
| Critique a plan or document | `{{cmd}}review --doc <path>` |
| Audit a branch or diff | `{{cmd}}review` |
| Land validated work | `{{cmd}}land` |
| Run tests | `{{cmd}}qa` |
{{#grok}}
| Answer a bounded codebase question | Inspect the relevant code and report the evidence |
| Reproduce and fix one bug | `/diagnosing-bugs` |
| An explicitly requested multi-agent campaign | Use `/expert-team` if installed and delegation is available |
{{/grok}}
{{#claude}}
| Answer a bounded codebase question | Inspect the relevant code and report the evidence |
{{/claude}}
{{#codex}}
| Answer a bounded codebase question | `{{cmd}}discover` |
{{/codex}}
{{#claude}}
| Reproduce and fix one bug | Reproduce, fix and test directly in this session |
{{/claude}}
{{#codex}}
| Reproduce and fix one bug | `$diagnosing-bugs` |
{{/codex}}
{{#claude}}
| An explicitly requested multi-agent campaign | Use the native workflow tools |
{{/claude}}
{{#codex}}
| An explicitly requested multi-agent campaign | `{{cmd}}manager` {{dash}} never for ordinary resumed work |
{{/codex}}
| Correct or prune the state store | `{{cmd}}memory-management` |

## State and publication boundaries

- Do not edit, merge, push, delete or reset during intake. Follow the
  resumed task's authorization and ownership checks for delivery.
- A bounded Remember handoff and provider-native memory are separate. Native
  memory updates require an explicit user request and the prescribed update
  route in `{{cmd}}memory-management`.
- An active relay draft instruction selects the handoff destination. Its
  canonical path identifies the route. Write only to the draft. Follow
  the supplied authoring limits and draft-write ordering. Never claim that a
  successful draft write proves publication.
- Reserve the handoff's next gate for the current priority. Link deferred work
  rather than compressing unrelated campaigns into it.

---

## When a follow-on task requires a handoff

Every `[verified]` bullet names its check in backticks (a sha, a branch, a
path, or a `X.Tests` name) so the verifier can prove it. A claim with no
possible check goes under Open risks with its basis, never under Verified
state: the relay drops bullets tagged unverified, and the verifier reports
tokenless verified bullets as uncheckable.
