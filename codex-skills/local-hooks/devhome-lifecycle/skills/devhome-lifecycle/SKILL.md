---
name: devhome-lifecycle
description: Check, synchronize, or diagnose the machine-local DevHome Codex safety lifecycle hooks plus the shared Claude/Codex Handoff Relay on enrolled snd-desk. Use when asked about hook drift, lifecycle plugin status, automatic handoffs, or updating either DevHome hook projection.
---

# DevHome lifecycle

Maintain the Codex lifecycle hooks and shared Claude/Codex Handoff Relay for
verified controller `snd-desk` without editing installed projections or Codex
trust state by hand.

## Authority

- Source authority:
  `%MACHINE_CODE_ROOT%AI4000\skills\Ai-Skills\codex-skills\local-hooks\devhome-lifecycle`
- Codex projection: `D:\DevHome\state\codex\hooks.json` and the two owned
  scripts under `D:\DevHome\state\codex\hooks`
- Claude projection: `D:\DevHome\state\claude\settings.json` plus
  `D:\DevHome\state\claude\hooks\Invoke-HandoffRelay.ps1`
- Plugin cache:
  `D:\DevHome\state\codex\plugins\cache\ai-skills\devhome-lifecycle` for `main`,
  or the selected existing home under `D:\DevHome\state\codex-accounts`; never
  develop in a cache or relocate it through `CODEX_HOME`
- Remember: Codex capture runs through the upstream `remember@remember-dev`
  plugin (pinned checkout `D:\DevHome\state\remember\artifacts\remember-current`),
  not through this package; the former Windows adapter was retired in 0.3.1.

Resolve the source authority once in the PowerShell session before running the
commands below:

```powershell
$skillsCodeRoot = [Environment]::GetEnvironmentVariable('MACHINE_CODE_ROOT', 'Process')
foreach ($skillsRootScope in 'User', 'Machine') {
    if ([string]::IsNullOrWhiteSpace($skillsCodeRoot)) {
        $skillsCodeRoot = [Environment]::GetEnvironmentVariable('MACHINE_CODE_ROOT', $skillsRootScope)
    }
}
if ([string]::IsNullOrWhiteSpace($skillsCodeRoot) -or
    -not [IO.Path]::IsPathFullyQualified($skillsCodeRoot)) {
    throw 'MACHINE_CODE_ROOT must resolve to an absolute code-volume root.'
}
$skillsRepo = Join-Path $skillsCodeRoot 'AI4000\skills\Ai-Skills'
$lifecycleSource = Join-Path $skillsRepo 'codex-skills\local-hooks\devhome-lifecycle'
if (-not (Test-Path -LiteralPath $lifecycleSource -PathType Container)) {
    throw 'The canonical DevHome lifecycle source is unavailable.'
}
```

Plugin synchronization defaults to account `main`. Select an existing named
account explicitly with `-Account account3`, or use
`-CodexLocalPluginAccount account3` on the repository installer. This selects
only plugin registration and cache under `D:\DevHome\state\codex-accounts\account3`.
The lifecycle runtime remains at the primary DevHome Codex home shown above.
Ambient `CODEX_HOME` does not select a plugin account. Do not use the test-only
home override for production account homes.

The package remains outside the portable provider manifests. The
`devhome-lifecycle@ai-skills` plugin contributes this skill and one startup
reconciler; the two Codex event groups remain registered only through the
installed DevHome projection so they do not execute twice. Handoff Relay is the
shared Stop implementation installed into both agents.

When Codex supplies a supported `UserPromptSubmit` payload, the hook prepares a
verified turn-bound draft transaction and supplies its exact destination as
developer context. Confirm that context in the actual session; an enabled
administrative definition alone does not prove host adoption. Complete material work
and verification, add only that draft with a dedicated `apply_patch` call, then
give the normal final answer and required Run closeout. In code mode use only
`text(await tools.apply_patch("PATCH"));` in the call. Replace `"PATCH"` with the
full patch as one double-quoted JSON string, using `\n` for line breaks.
First Stop publishes when the native transcript proves a completed single-file
Add with matching content and no later work. Mixed calls, shell writes, pending tools, steering,
post-draft compaction or unknown transcript shapes retain bounded recovery.
Repeated prompt events and recovery preserve the original canonical baseline.
The active draft instruction governs authoring; keep the canonical startup
declaration for routing. A bounded completion receipt suppresses repeated Stops
only while no later transcript work exists. Review the new prompt relay entry
in `/hooks` after source synchronization; do not edit Codex trust state.

Claude and unprepared Codex turns retain the verified two-pass draft protocol.
It skips SDK-driven Claude sessions, `codex exec` runs, and Codex subagent
rollouts entirely (health code `non-interactive-sdk|exec|subagent`), and it
skips short tool-free
Q&A identified in supported transcripts, except handoff-related requests. The
question must end in `?`, and question/reply must each fit 500 characters;
substantial written work and missing replies retain recovery. Other
unknown or unreadable transcripts retain recovery. Tool use remains a
conservative checkpoint signal, including read-only calls. This does not replace
the separate startup write instruction or establish explicit project opt-in.
It resolves the nearest enrolled ancestor for nested working directories,
rejects declared targets belonging to another workspace, and writes agent output to
session-scoped temporary state, structurally cleans the seven-section handoff,
then hash-checks and atomically publishes under a project lock. Exact section
names are accepted with or without Markdown heading prefixes. Stop preparation and
the final outcome surface as bounded plain-language UI messages; internal error
codes stay in health records. After a Stop recovery prompt, close with two or
three self-contained sentences: the concrete outcome with the commits, pull
requests or paths that show it, then the next action that moves the work
forward, or the blocker and who resolves it. Give each decision the owner owes
one line with your suggested answer, and say so when the work is complete and
needs no follow-up. Condense the earlier answer, leave its Run closeout where it
stands, and leave the publication result to the relay; a handoff status or a
generic acknowledgement alone is not a closing. Read
the global most-recent redacted
result at `D:\DevHome\state\remember\handoff-relay\latest-status.json`; it can
be overwritten by a later project. Do not edit or promote draft/conflict files
by hand. State-less raw drafts are quarantined as orphaned on the next attempt
for that project. The cleaner removes unsupported forms and explicit
speculation. Both prompts state the exact section budgets from the validator's
shared definition, including labels and evidence. Follow those budgets and put
the current user priority first as the next action; link the plan for later
work separately. Record each decision the owner owes and each open defect under
Open risks, with your suggested answer or the repair that keeps the capability.
Over-budget
content fails the whole draft with `draft-budget-exceeded`, retaining the old
canonical context and the original draft, without another continuation. Exact
duplicates can be removed, but facts and gates are never clipped to fit.
Each bullet is bounded to 512 text elements and 1,024 UTF-8 bytes, with publication
capped at 32 KiB. The cleaner does not semantically prove a claim.

## Refresh the plugin choice

Check the requested account with the source synchronizer. Use the first
command for the main account or the second for `account3`.

```powershell
& (Join-Path $lifecycleSource 'Sync-DevHomeLifecyclePlugin.ps1') -Check
& (Join-Path $lifecycleSource 'Sync-DevHomeLifecyclePlugin.ps1') -Account account3 -Check
```

When a plugin refresh is requested, run the `ConvergeCommand` returned by
that check. It selects the same plugin account and works from any PowerShell
directory. Use the repository installer when the request also covers portable
skills.

The check exits `0` only when `Status` is `CURRENT` and still prints the full
state. Read `LoadedDrift` before escalating a `STALE` result: it lists only the
drift in files Codex loads or runs from the cache. When it is empty, the drifted
files are inert copies, Codex behaves the same, and convergence can wait;
`NextStep` says which case applies.

The startup bootstrap receives the canonical source path, so runtime
reconciliation still uses current repository files if the materialized plugin
cache is old. Plugin enablement and hook trust remain Codex-managed user state;
an installed/current cache does not prove that SessionStart is active. The
check reports `Enabled` as Codex returns it and never reads hook trust.

## Check

Run the read-only convergence check from the source authority:

```powershell
& (Join-Path $lifecycleSource 'Sync-DevHomeCodexHooks.ps1') -Check
```

## Diagnose visible hook failures

Convergence checks prove only the owned source-to-projection bytes. They do not
clear failures from foreign plugin hooks and they do not prove behavioral
capture. For a visible `PreToolUse:<tool>` or `PostToolUse:<tool>` error:

1. Preserve the exact event/tool label, status text, exit code, and timestamp.
2. Inspect effective `D:\DevHome\state\claude\settings.json` registrations and
   the enabled plugin manifests. Map the matching command to its owner before
   changing anything; Hookify and other foreign plugin hooks are outside this
   package's source authority.
3. Probe the exact failing launcher token in the hook process environment. For
   a `python3` registration on Windows, run `Get-Command python3 -All`,
   `where.exe python3`, and `python3 --version`, recording `$LASTEXITCODE`.
   Probe `python` or `py -3` separately only to identify a supported repair;
   their success does not make `python3` healthy.
4. Reproduce with one harmless tool call, apply any authorized fix at the
   owning source or supported provider setting, restart the affected provider,
   and repeat that same call.

Treat hook log pings as liveness breadcrumbs, not durable capture output. For
Remember, check whether the store checkpoint (`tmp\last-save.json`) and the
event's expected artifact under `D:\DevHome\state\remember\projects\<slug>`
advance before and after the exact event. Do not patch an installed plugin cache, and do
not disable or rewrite a foreign hook without user authorization. A successful
DevHome lifecycle `-Check` does not clear a foreign hook failure.

## Synchronize

If the check reports drift, run the same script without `-Check`. It delegates
mutation to the identity-gated installer and verifies convergence afterward:

```powershell
& (Join-Path $lifecycleSource 'Sync-DevHomeCodexHooks.ps1')
```

Do not copy files manually, edit generated native memory, or manufacture hook
trust. After refreshing a changed hook definition, restart Codex and review the
new definition in `/hooks`.

Check or synchronize the Claude projection with the dedicated installer:

```powershell
& (Join-Path $lifecycleSource 'Install-DevHomeClaudeHandoffRelay.ps1') -Check
& (Join-Path $lifecycleSource 'Install-DevHomeClaudeHandoffRelay.ps1')
```

Start a fresh Claude session after synchronization. The installer preserves
unrelated settings and hooks and backs up any files it replaces.

Source acquisition is separate: never pull, reset, or clean the Ai-Skills
checkout as part of lifecycle reconciliation.
