# DevHome lifecycle hooks

This directory is the source authority for the machine-local Codex lifecycle
hooks, the Claude worktree and identity hooks, and the shared Claude/Codex
**Handoff Relay** used on verified controller
`snd-desk`. The installed projections are under `D:\DevHome\state\codex` and
`D:\DevHome\state\claude`; do not develop the runtime copies independently.

Codex Remember capture is not part of this package. It runs through the
upstream Claude Remember Codex plugin (`remember@remember-dev`, served from the
pinned checkout at `D:\DevHome\state\remember\artifacts\remember-current`);
the former Windows adapter was retired in 0.3.1.

The package is source-only. It is deliberately absent from
`release-manifest.json` and `codex-skills/package/install-manifest.json` because
the DevHome guardrails and Handoff Relay are not portable defaults.

It is also exposed as `devhome-lifecycle@ai-skills` through the repository's
local Codex marketplace. The plugin bundles an operator skill and one startup
reconciler; it does not register a second copy of the behavior hooks below.

## Active hooks

| Event | Behavior |
|---|---|
| `UserPromptSubmit` | Blocks high-confidence secrets; separately prepares a turn-bound Codex handoff destination. |
| `Stop` | Runs the compact, evidence-labelled Handoff Relay. |

The legacy `PreToolUse` per-tool PowerShell regex hook was retired in `0.3.5` in favor of native sandbox and OS ACL enforcement.

## Handoff Relay

Handoff Relay is one shared, synchronous implementation with provider-specific
`Stop` output: Claude receives non-error `additionalContext`; Codex receives its
strict `decision: block` continuation shape. It defers while Claude reports
background tasks or session crons. Both providers receive bounded
`systemMessage` notices when preparation starts and when publication succeeds,
fails, or conflicts.

For Codex, the relay's `UserPromptSubmit` handler verifies `snd-desk`, resolves
the enrolled target, and snapshots its hash before model work. It supplies the
exact draft destination as developer context without a preparation tool call or
model continuation. Session ID, turn ID and a readable transcript are required;
missing preparation retains the two-pass Stop protocol below. The canonical
startup declaration remains routing information; the active draft instruction
directs authoring for this turn.

After completing all work and verification, the agent adds only the draft in a
dedicated `apply_patch` call, then gives its normal final answer and required Run
closeout. In code mode, use `text(await tools.apply_patch("PATCH"));` and
replace `"PATCH"` with the full patch as one double-quoted JSON string. Encode
line breaks as `\n`. A JavaScript template literal triggers recovery.
First Stop accepts this path only when the native transcript
records a completed single-file Add for this session/turn, the recorded content
matches the bounded draft, the dedicated call completes, and no later work or
steering appears. Mixed calls, shell writes, update-only records, pending tools,
post-draft compaction, and unknown transcript shapes retain recovery. This is a
conservative adapter for observed Codex 0.153.4 records, not a stable transcript
API or semantic proof of the handoff's claims.

Repeated prompt events preserve an active baseline. A missing or stale draft
requests at most one recovery continuation without refreshing that baseline;
the stale attempt is archived. If another Stop handler has already continued
the turn, stale prepared content fails neutrally instead of creating a loop.
For both outcomes, archived `result.details.reason` and health `details.reason`
record a fixed code such as `draft-missing`, `draft-too-large`, `pending-call`,
`user-message`, or `draft-content-mismatch`. No transcript or draft text goes
into these details. An outstanding call takes precedence over the last
disqualifying transcript record.
Q&A still skips draft authoring/publication, although prompt-time preparation
adds one bounded process and temporary state write. Background-work skips remain.
Compaction or missing instructions cannot grant publication on file existence.

Prepared publication and Q&A skips record at most 32 completion entries in one
32-KiB-bounded `completed.json` under the project lock. A repeated Stop is skipped
only while its transcript has no later work; new messages or tools need another
capture. Failed/conflict attempts remain archived as before. The receipt is
duplicate suppression, not proof of publication; a receipt-write failure after
publication remains a PUBLISHED result with `completionReceiptSaved=false`.

A harness that runs the Claude registration through a compatibility layer can
keep its own envelope. grok sends camelCase `stopHookActive`, `sessionId`,
`backgroundTasks`, and `sessionCrons`; the relay reads each one when its
snake_case name is absent. Without that, every grok Stop looked like a first
pass: the relay orphaned the draft it had just requested and asked again until
grok's eight-continuation cap, and nothing was published. grok also fires one
observe-only Stop as the session closes (`reason` `shutdown` or
`channel_closed`). The relay never prepares there; it only settles an attempt
that is already pending.

Grok checks for duplicate or finished background work itself. Its tracked
source authority is `hooks/kill-stale-background.ps1` and
`hooks/kill-stale-background.json` here; `%GROK_HOME%\hooks\` carries the live
projection, and Grok runs that Stop hook beside this relay. The relay stays
neutral on background work and never calls the helper, so the model gets the
request once. Run `grok inspect --json` to list the hooks Grok loads (expect
each Stop hook once), and compare SHA-256 hashes read-only before refreshing
`%GROK_HOME%\hooks\`:

```powershell
foreach ($name in 'kill-stale-background.ps1', 'kill-stale-background.json') {
    $src = Join-Path '.\codex-skills\local-hooks\devhome-lifecycle\hooks' $name
    $live = Join-Path $env:GROK_HOME "hooks\$name"
    [pscustomobject]@{
        File  = $name
        Match = (Test-Path -LiteralPath $live -PathType Leaf) -and
            ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -ceq (Get-FileHash -LiteralPath $live -Algorithm SHA256).Hash)
    }
}
```

When `Match` is `False`, `%GROK_HOME%\hooks\` still holds an older projection
until the operator refreshes it.

Only interactive sessions relay. After project resolution the hook classifies
the session and records a neutral `SKIPPED` health result with code
`non-interactive-sdk` (Claude: `CLAUDE_CODE_ENTRYPOINT` starts with `sdk`, or
the transcript's records carry an `sdk*` entrypoint), `non-interactive-exec`
(Codex: `session_meta` source `exec` or originator `codex_exec`), or
`non-interactive-subagent` (Codex: `session_meta.source` carries a `subagent`
object, or `session_meta.session_id` names a root thread other than the
rollout's own `id`; a spawned worker writes its own rollout under its own id).
Those sessions get no draft, no continuation prompt, and no canonical write;
an unreadable or unrecognized transcript stays on the interactive path.
Sessions whose `cwd` is not a project are skipped the same way with code
`non-project-cwd`: a drive root, the user profile, Desktop, Documents itself, a
Codex desktop scratch folder under `Documents\Codex` or
`%CODEX_HOME%\Documents\Codex`, or the Windows directory tree. The same check
applies to the enrolled workspace the cwd resolves to, so `Downloads\x` does not
fall back into the profile store. The folders come from the known-folder APIs
and `CODEX_HOME` at run time; project directories such as `D:\DevHome`,
`D:\Development\*` and repos kept directly in Documents keep relaying.

For Claude and unprepared Codex turns, the first Stop verifies `snd-desk`, resolves the canonical target, snapshots its
hash, and creates a session/turn-scoped draft under the enrolled project's
`tmp\handoff-relay` directory. A declared target must match the nearest enrolled
workspace; a declaration for another project is skipped. When a supported
transcript establishes a short Q&A turn with no tools, Stop skips preparation
except for handoff-related requests. The question must end in `?`; both the
question and accumulated assistant reply are limited to 500 characters each.
Substantial written work and missing replies retain recovery. Missing, malformed,
or unrecognized transcripts retain the recovery path. Tool activity is a
conservative checkpoint signal, including read-only tools; this is not yet an
explicit project opt-in policy or a semantic change detector.

In that recovery protocol, the agent edits only the draft, then closes with two
or three self-contained sentences: the concrete outcome with the commits, pull
requests or paths that show it, then the next action that moves the work
forward, or the blocker and who resolves it. Each decision the owner owes gets
one line with a suggested answer. When the work is complete and needs no
follow-up, it says so. A handoff status or generic acknowledgement alone is
insufficient. It condenses the earlier answer, leaves its Run closeout where it
stands, and leaves the publication result to the relay. Both prompts share one
format text: every heading needs a bullet, owner decisions and open defects go
under Open risks with the suggested answer or the repair that keeps the
capability, and Next gate names the next action before the plan for later work.
The second Stop validates the state and draft, takes a per-project lock, rejects
a changed canonical hash as a preserved conflict, and atomically publishes
`remember.md`.

The prompt handler adds a new Codex-managed hook definition. After synchronizing,
review that `UserPromptSubmit` relay entry in `/hooks` in a fresh Codex session.
Installation proves file convergence; it does not manufacture hook trust or
prove that a running session loaded the new definition. Whole-task model/time
savings still require matched native-session measurements; fixture success does
not establish the observed 37.7-second continuation is entirely avoidable.

Target resolution accepts the latest exact `Write next handoff to:` declaration
only from a developer/system transcript record. Without one, it walks `cwd` and
its parents to the nearest enrolled Remember project. The canonical file may be
created on first successful publication, but its parent must already be an
enrolled `D:\DevHome\state\remember\projects\<project>` directory. User-authored
targets, relative paths, unenrolled projects, and paths outside that store do
not write a handoff.

Published handoffs use seven ordered sections: Summary, Outcome, Verified state,
Changed surfaces, Verification, Open risks, and Next gate. The cleaner accepts
those exact section names with or without Markdown heading prefixes, keeps
bullets only, deduplicates them, limits the body to 450 words, removes
extra prose/code/unknown sections, and drops explicitly unverified or
speculative fact bullets. Verified-state bullets require `[verified]` plus
`Evidence:`; risks require `[risk]` plus `Basis:`. This is deterministic
provenance enforcement, not semantic fact-checking. Missing required content is
preserved as a failed draft instead of replacing the canonical handoff.
Both authoring prompts render the same section limits consumed by validation:

| Section | Maximum bullets | Total words | Words per bullet |
|---|---:|---:|---:|
| Summary | 2 | 45 | 26 |
| Outcome | 3 | 60 | 26 |
| Verified state | 4 | 100 | 34 |
| Changed surfaces | 4 | 60 | 24 |
| Verification | 4 | 70 | 26 |
| Open risks | 3 | 75 | 26 |
| Next gate | 2 | 40 | 24 |

The section totals add up to the 450-word body limit. Open risks allows 75
words, raised from 55: of 168 archived failures measured on 2026-09-20, 137 of
201 breaches were that one total, by a median of four words. 75 is what the body
limit leaves. Three bullets at the full 26-word allowance (78) still do not fit,
and no archived draft needed the difference: 75 and 78 publish the same 113.

Word counts include labels and evidence. An over-budget unique fact or gate
fails the entire draft with `draft-budget-exceeded`; it is never clipped or
dropped to make a successful publication fit. The previous canonical bytes
remain intact, the original draft is archived, and Stop returns a bounded
message without another continuation. That message names each exceeded limit
and the overage, for example `Over: Open risks section-words +4.`; the figures
cover the whole section, and the health record and the archived state carry the
same text as `details.budget`. Exact duplicates remain safe to remove,
including duplicates encountered after a section reaches its bullet limit.
Put the current priority first in Next gate and link deferred work separately.
Each bullet is also bounded to 512 text elements and 1,024 UTF-8 bytes; the
published document is capped at 32 KiB.

The latest redacted result is written atomically to
`D:\DevHome\state\remember\handoff-relay\latest-status.json`. This is a global
most-recent record and can be replaced by a later project, so the live
`systemMessage` uses plain outcome language while internal diagnostics retain
stable error codes. The handoff header is the completion evidence for a specific
turn. Raw failed or conflicting drafts remain under the enrolled
project's bounded temporary relay directory for diagnosis. Because the health
record is replaced by every later result, each archived `*.state.json` also
receives a `result` object (`kind`, `code`, `archivedUtc`, `details`) naming why
the attempt was archived; orphans record `superseded`, `state-missing`,
`tool-free-turn`, or `prepared-draft-recovery`. The stamp is best effort and
never blocks the archive move. A state-less raw
draft is quarantined as `*.orphaned.*.draft.md` on the next relay attempt for
that project instead of remaining indefinitely active-looking. Shutdown remains
fail-open after recording a bounded failure.

Visible Claude hook errors must be attributed to their registration owner. An
owned projection check does not clear foreign plugin hooks such as Hookify. Probe
the registration's exact launcher token in Claude's environment (`python3` is
distinct from `python` on Windows), then repair the owning source or supported
provider setting rather than an installed plugin cache.

This projection registers no Remember hooks. Codex loads them from the
`remember@remember-dev` plugin's own `hooks/hooks.codex.json`, which runs the
upstream Bash scripts directly (Git Bash must be on the user PATH).

## Plugin choice and automatic reconciliation

From the Ai-Skills repository root, select the local plugin through the normal
agent-skill synchronization entrypoint:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount account3
```

That command registers the repository marketplace, hash-checks the closed plugin
payload in Codex's materialized cache, and installs or refreshes it when needed.
Re-run it after source changes; do not rely on a Codex restart to refresh a local
plugin cache. Use `-Force` when an explicit remove-and-reinstall is wanted.
The plugin account defaults to `main`, at `D:\DevHome\state\codex`.
`-CodexLocalPluginAccount account3` selects the existing direct-child home
`D:\DevHome\state\codex-accounts\account3` for marketplace configuration and
plugin cache. Account names use letters, digits and hyphens, begin with a letter,
and contain at most 32 characters; matching is case-insensitive. Missing account
homes and paths that escape the physical DevHome state root are rejected.
Ambient `CODEX_HOME` never selects the plugin target. The script starts
the Codex program that `CODEX_EXE` names, because the launcher behind a plain
`codex` selects its own account. It asks only about the `ai-skills` marketplace,
so another source with a missing folder does not stop it. Ordinary skill installation
keeps its existing destination rules, and the three Codex runtime files remain
at `D:\DevHome\state\codex` for every plugin account.

The command does not acquire source changes: update this checkout separately,
then run synchronization. It never pulls, resets, or cleans Git. Codex owns the
plugin's enabled state and hook-trust records; synchronization proves catalog
and payload convergence, not activation.

The trusted plugin `SessionStart` hook runs its cached bootstrap with the
canonical Ai-Skills source path. The bootstrap therefore checks the three-file
runtime projection against current repository source, not against a possibly
stale cache, and invokes the verified-machine installer only when drift exists.

Plugin hooks are not trusted automatically. Review the reconciliation hook in
`/hooks` after first installation or after its command definition changes. The
existing behavior hooks remain the only registrations for safety and Handoff Relay,
so enabling the plugin does not double-submit lifecycle events.

Until that SessionStart definition is explicitly trusted, the plugin can be
installed and enabled while automatic runtime reconciliation is still skipped.

Read-only plugin-cache convergence check:

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeLifecyclePlugin.ps1 -Check
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeLifecyclePlugin.ps1 -Account account3 -Check
```

`-Check` never mutates and carries its verdict in the exit code: `0` only when
`Status` is `CURRENT`, `1` for `STALE`, `MISSING`, or `CONFLICT`. It still emits
the full state object, so the entrypoint's `-DryRun` prints the report and a
gate reads `$LASTEXITCODE`. The two sibling checks below throw on drift instead.

Every run prints what it acted on: `CodexExecutable` and `CodexVersion` (the
resolved application or script, never a same-named alias or function),
`Account`, `CodexHome`, the plugin's `Enabled` flag as Codex reports it, and a `NextStep`
line. For a plugin-only refresh, the reported `ConvergeCommand` runs this
synchronizer from any PowerShell directory and targets the selected account.
The repository installer above also synchronizes portable Codex skills.
`Drift` lists every difference in the closed payload. `LoadedDrift` is the
subset Codex itself loads or runs from the cache: the plugin manifest,
`hooks/hooks.json`, the cached `Sync-DevHomeCodexHooks.ps1`, the `skills/` tree,
and any `.mcp.json`. The other payload files are inert copies there, because the
SessionStart hook delegates to this checkout through `-SourcePackageRoot`. An
empty `LoadedDrift` under `STALE` therefore means Codex behaves the same and
convergence can wait. `TrustReviewRequired` is set whenever a run changed the
installed plugin; the script never reads or writes hook-trust state, which the
AI environment observer reports.

A refresh is `codex plugin remove` followed by `codex plugin add`, which is not
atomic; Codex 0.155.1 has no plugin refresh command. If the add fails, the error
says the plugin is now uninstalled; running the command again reinstalls it. The
identity gate takes exactly one `VERIFIED` result, and a `-VerifierPath`
override cannot gate a mutation of any production Codex account home. Arbitrary
`CodexHome` overrides remain available only for isolated tests.

## Install or refresh Codex

The installer runs the hash-bound DevMesh v2 verifier from the local machine
kit and matches the enrolled machine and instance IDs before mutation. It backs
up the closed set of files it replaces, renders absolute command paths for the
target, and never edits Codex hook-trust state.
Its default target is always `D:\DevHome\state\codex`, independent of
`CODEX_HOME`.

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeCodexHooks.ps1
```

After refreshing a changed hook definition, restart Codex and review it in `/hooks`.
Referenced script content is deployed by the installer, but hook trust remains
an explicit user decision.

Read-only drift check:

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeCodexHooks.ps1 -Check
```

### Codex account homes

`-Account <name>` gives a Codex account home the same behavior hooks. It
writes the main-rendered `hooks.json`, byte for byte what the main home
receives, to `D:\DevHome\state\codex-accounts\<name>\hooks.json`. Its commands
keep running the hook scripts in the main home, so account mode copies no
scripts; refresh the main home first. The accounts folder is derived as the
sibling `codex-accounts` of the pinned main root, and the name must be 1-32
letters, digits or hyphens starting with a letter. The home must already exist
as an ordinary directory, neither it nor the accounts folder may be a reparse
point, and `main` is refused. Every refusal happens before the verifier runs
or anything is written.

The verifier gate, `-Check`, the concurrent-write check, backups (under the
account's `hook-backups`) and the result object work as in main mode. Account
mode never edits `config.toml` or its `[hooks.state]` trust entries: review
the hooks in `/hooks` in a fresh session of that account. Nothing refreshes an
account's `hooks.json` automatically; the plugin's `SessionStart` reconciler
covers only the main home, so re-run account mode after a hook definition
changes.

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeCodexHooks.ps1 -Account alt -Check
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeCodexHooks.ps1 -Account alt
```

## Install or refresh Claude

The Claude installer uses the same identity gate, installs the shared relay
script under `D:\DevHome\state\claude\hooks`, and merges one owned `Stop`
registration into `settings.json` while preserving unrelated settings and
hooks. It backs up any replaced settings/script files.

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeClaudeHandoffRelay.ps1
```

Read-only drift check:

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeClaudeHandoffRelay.ps1 -Check
```

Start a fresh Claude session after installation. Codex likewise needs a fresh
session and explicit `/hooks` trust review when its hook definition changes.

The Claude Stop registration omits `statusMessage` because Grok also imports
these settings and reports that display field as unsupported. The command,
timeout and synchronous behavior remain provider-compatible.

## Verification

The repository release gate covers isolated marketplace, cache, installer, and
runtime-projection contracts:

```powershell
Invoke-Pester -Path @(
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\DevHome-Hooks.Tests.ps1',
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\DevHome-PluginSync.Tests.ps1',
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\ClaudeWorktreeHooks.Tests.ps1',
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\ClaudeIdentityHook.Tests.ps1',
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\ClaudeSessionHandoffHook.Tests.ps1',
    '.\codex-skills\local-hooks\devhome-lifecycle\tests\GrokKillStaleBackground.Tests.ps1'
) -Output Detailed
```

Tests that install into a fixture home, read the real identity or use the
installed DevHome release run only where the installed verifier returns
`VERIFIED` for `snd-desk`; they skip in portable CI.

Live Remember capture for Codex is accepted separately against the
`remember@remember-dev` plugin; these tests do not exercise it.
## Claude worktree hooks

On the enrolled controller, run `Install-DevHomeClaudeWorktreeHooks.ps1`
from the canonical main checkout. It defaults to `CLAUDE_CONFIG_DIR` and
accepts `-ClaudeHome` for main, alt, account3 and account4. Run it with
`-Check` to detect file or registration drift and with `-WhatIf` to preview.
It backs up replaced files under the selected home's `hook-backups/worktree`.
Claude settings receive both event handlers together. The installer stops for
an existing foreign worktree handler so that two creators cannot run together.

The installer and creation hook both check the installed shell release.
Run `./hooks/Invoke-ClaudeShelfWorktree.ps1 -CheckRuntime` here to print
the verified adapter path without creating a checkout. The hook uses
`SevLocal/Data/DevHome/install-manifest.json` under `MACHINE_TOOLS_ROOT`.
It checks the schema, commit directory, adapter hash and any active pointer.
If verification fails, stop the refresh and have DevHome repair the release.
Removal of an owned checkout works independently of release availability.

Run all three account installers with the same explicit `-ClaudeHome`.
They can replace main's inherited commands with the selected home's
create, remove, identity and SessionStart handoff commands. Check each
resolved path and both SessionStart matchers. Keep the Stop relay installed
in main only. An existing alternate Stop command targeting main stays
there. Do not add it to other accounts as part of this repair.
Record original hashes and absent files before installing. To roll back,
close affected sessions, check for concurrent changes, then restore each
installer's backups in reverse order. Remove only unchanged files that the
install added. Recheck hashes, command targets and fresh-session behavior.

Creation delegates to DevHome's machine-verified adapter and records the
session, path, original branch and starting commit in the linked checkout's
Git administration directory. Removal checks that evidence and the full
checkout status, including ignored files, before invoking Git's ordinary
worktree removal and merged-branch deletion. A changed, locked, moved,
unowned or detached checkout needs manual review. New Claude sessions pick
up the hook registration. Direct shell invocations of Git still use the
machine's placement policy.

## Claude identity hook

`hooks/Invoke-ClaudeSessionIdentity.ps1` runs at Claude `SessionStart` for
`startup`, `resume`, `clear` and `compact`. It runs the installed machine
verifier from the LocalApplicationData known folder and adds one line to the
session context:

```text
Machine identity VERIFIED: DevMesh <machineId>, Windows name <computerName>, instance <instanceId>. Commands for another machine must name their target.
```

Only exactly one `VERIFIED` result with all three fields produces that line.
Any other outcome prints one `Machine identity NOT VERIFIED (<reason>)` line,
and the hook never falls back to the host name. It always exits 0, so a failed
check never blocks a session. On the controller it took 732-798 ms over seven
runs. Including `compact` puts the line back after a summary replaces the
context.

On the enrolled controller, run `Install-DevHomeClaudeIdentityHook.ps1` from
the canonical main checkout. It defaults to `CLAUDE_CONFIG_DIR` and accepts
`-ClaudeHome` for main, alt, account3 and account4. Use `-Check` to detect file
or registration drift and `-WhatIf` to preview. The installer owns one
`SessionStart` group, recognized by its launcher and target path. Other
`SessionStart` groups, such as the handoff check, keep their place. It stops on
a group that mixes its handler with another one. Replaced files are backed up
under the selected home's `hook-backups/identity`. The registration has no
`statusMessage`, for the same Grok reason as the Stop registration. New Claude
sessions pick it up.

## Claude SessionStart handoff check

`hooks/Invoke-ClaudeSessionHandoff.ps1` resolves `Test-HandoffNote.ps1` through
the installed DevHome runtime manifest under `$env:MACHINE_TOOLS_ROOT`. It
retains the runtime path and manifest checks and runs the verifier in a child
PowerShell process with Claude's stdin and `-Summary` argument. A missing
note or stale claim returns 0 regardless of the last Git lookup. Explicit
nonzero exits and unhandled verifier exceptions still fail the hook.

From the canonical main checkout, install or check its projection in the
selected `CLAUDE_CONFIG_DIR` home:

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeClaudeSessionHandoffHook.ps1
.\codex-skills\local-hooks\devhome-lifecycle\Install-DevHomeClaudeSessionHandoffHook.ps1 -Check
```

The installer keeps one `SessionStart` registration for `startup|resume|clear`
with `-Summary` and a 10-second timeout. It preserves other settings and hook
groups, backs up replaced files under `hook-backups/session-handoff`, and
accepts `-ClaudeHome` for enrolled Claude homes. New sessions load the change.
