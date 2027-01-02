# Local Agent Skill Access

Use this guide to compare installed Claude and Codex files with their sources
and to check which account actually uses them. [Grok skills and crew](../README.md#grok-skills)
have a separate installation procedure.

## Default Roots

The script targets the local roots that exist on this workstation:

| Provider | Default roots |
|---|---|
| Codex | `$env:CODEX_HOME/skills`, `$HOME/.codex/skills`, and `DevHome/state/codex/skills` below `MACHINE_CODE_ROOT` when present |
| Claude | `$env:CLAUDE_CONFIG_DIR/skills`, legacy `$env:CLAUDE_HOME/skills`, `$HOME/.claude/skills`, and `DevHome/state/claude/skills` below `MACHINE_CODE_ROOT` when present |

On the enrolled desk, profile paths can be junctions to the same DevHome
roots. The comparison resolves aliases. Use explicit `-CodexTargets` and
`-ClaudeTargets` to check homes outside the current session.

## Check each account

Start with a read-only comparison. The default roots above can omit
alternate homes and the shared `.agents` tree. On DevHome, run the following
from the repository root in PowerShell 7. Adjust the account list to the
registered homes. A missing root is useful evidence.

```powershell
$state = Join-Path $env:MACHINE_CODE_ROOT 'DevHome\state'
$accounts = 'alt', 'account3', 'account4'
$codex = @(Join-Path $state 'codex\skills')
$codex += Join-Path $state 'agents\skills'
$claude = @(Join-Path $state 'claude\skills')
foreach ($name in $accounts) {
    $codex += Join-Path $state "codex-accounts\$name\skills"
    $claude += Join-Path $state "claude-accounts\$name\skills"
}
.\scripts\Compare-AgentSkillRoots.ps1 -Provider Both -CodexTargets $codex -ClaudeTargets $claude
```

The comparison covers default and optional skills, contracts and runtime
files. For source-only content, run `Install-AgentSkills.ps1 -Check` with
`-AllowSourceOnly`, one provider, an explicit target and the skill name.
See [the verification recipe](#maintain-the-local-devhome-verification-recipe).

Check each finding against the intended contents of that root. A shared
copy may supply a missing local skill, and a disabled path may hide a
matching one. A current `SKILL.md` can still call an older helper.

1. Record the account, source revision, physical root and any disabled paths.
   Compare [Codex agents](../codex-skills/agent-definitions/README.md) and
   [Claude agents](../claude-skills/agent-definitions/README.md) separately.
2. Before replacing files, check who owns any differences. Preserve local
   fixes and unrelated files. A full install can remove [retired skills](../scripts/retired-skills.json).
   Preview the intended scope with `-DryRun` and identify the rollback copy.
3. After an authorized change, repeat the same comparison. Verify discovery
   in a fresh session with one request that should select the skill and one
   nearby request that should leave it idle. Record any untested account.

Keep each account's settings, history and trash separate. A junction for
the whole skills folder shares its trash too. The installer accepts home
aliases but refuses a refresh through a linked skills root or selected
package entry. Check links read-only and refresh the physical projection
directly. Pruning a retired entry can unlink that entry. See the
[isolated account tests](../scripts/tests/ProviderSkillPilot.Tests.ps1).

## Common base for every account

Every Claude and Codex account on `snd-desk` shares one base of agents and
plugins (owner decisions `UPD-01` and `DEP-08`, 28 December 2026, in
`DevHome\state\shell\decisions\2026-12-28-owner-decisions.md` below
`MACHINE_CODE_ROOT`). This repository records the base. Sev selects what
enters it.

| Part | Base | Homes |
|---|---|---|
| Agents | The [Claude definitions](../claude-skills/agent-definitions/README.md) and the [Codex definitions](../codex-skills/agent-definitions/README.md) generated from them | All four Claude homes and all five Codex homes |
| ZCode agents | The [ZCode definitions](../zcode-skills/agent-definitions/README.md): the same six workers generated for ZCode, plus the document workers and the code reviewer | The ZCode home, `DevHome\state\zcode` below `MACHINE_CODE_ROOT`; its user-profile `.zcode` is a link to it |
| Plugins | `whisperstream@whisperstream` | Claude `main`, `alt` and `account3`; all five Codex homes |

Claude `account4` is reserved for Z.AI and takes no plugin from the base.

Whisperstream owns the plugin and both of its marketplaces, below the
LocalApplicationData known folder: `Whisperstream\claude-plugin` for Claude and
`Whisperstream\codex-plugin-marketplace` for Codex. Ai-Skills does not ship it.

Check all homes from the repository root in PowerShell 7. The check only reads.
It reads the Codex settings file because an unfiltered `codex plugin list`
(even with `--json`) fetches and parses the ~344 MiB `openai-curated-remote`
catalog into `%CODEX_HOME%\cache\remote_plugin_catalog` on a cold cache, which
can exceed 60 seconds; to query Codex directly without waiting on remote
marketplaces, filter by marketplace (`codex plugin list -m whisperstream --json`,
~65 ms).

```powershell
$state = Join-Path $env:MACHINE_CODE_ROOT 'DevHome\state'
$plugin = 'whisperstream@whisperstream'
$savedClaude = $env:CLAUDE_CONFIG_DIR
$savedCodex = $env:CODEX_HOME
try {
    foreach ($name in 'claude', 'claude-accounts\alt', 'claude-accounts\account3', 'claude-accounts\account4') {
        $env:CLAUDE_CONFIG_DIR = Join-Path $state $name
        $null = python -B scripts/compare_claude_agents.py 2>&1
        $agents = $LASTEXITCODE
        $found = claude plugin list --json | ConvertFrom-Json | Where-Object id -eq $plugin | Select-Object -First 1
        '{0,-26} agents exit {1}  plugin enabled {2}' -f $name, $agents, [bool]($found -and $found.enabled)
    }
    foreach ($name in 'codex', 'codex-accounts\account1', 'codex-accounts\alt', 'codex-accounts\account3', 'codex-accounts\account4') {
        $env:CODEX_HOME = Join-Path $state $name
        $null = python -B scripts/build_codex_agents.py --installed 2>&1
        $agents = $LASTEXITCODE
        $config = Join-Path $env:CODEX_HOME 'config.toml'
        $entry = Select-String -LiteralPath $config -SimpleMatch "[plugins.`"$plugin`"]" -Context 0, 2
        $enabled = [bool]($entry.Context.PostContext -match '^enabled = true')
        $trusted = @(Select-String -LiteralPath $config -SimpleMatch "[hooks.state.`"${plugin}:").Count
        '{0,-26} agents exit {1}  plugin enabled {2}  trusted hooks {3}' -f $name, $agents, $enabled, $trusted
    }
}
finally {
    $env:CLAUDE_CONFIG_DIR = $savedClaude
    $env:CODEX_HOME = $savedCodex
}
```

Expect `agents exit 0` in all nine homes and `plugin enabled True` in every
home except Claude `account4`.

To bring a home in line, copy the agent definitions as their guides describe.
Add the plugin with the provider's own command, with `CLAUDE_CONFIG_DIR` or
`CODEX_HOME` set to that home:

```powershell
$whisperstream = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Whisperstream'
claude plugin marketplace add (Join-Path $whisperstream 'claude-plugin') --scope user
claude plugin install whisperstream@whisperstream --scope user

codex plugin marketplace add (Join-Path $whisperstream 'codex-plugin-marketplace')
codex plugin add whisperstream@whisperstream
```

Codex does not trust a plugin's hooks on install. Sev reviews them in `/hooks`
in each account, and they stay off until then. Claude has no separate hook
trust: an enabled plugin's hooks run.

## Commands

### Automatic selection

Packaged skills can be selected from ordinary requests or invoked by name. Skill selection uses the task description and
preserves the task's action limits: documentation checks stay read-only,
test-selection questions do not run tests, and closeouts do not write history
or memory. A selected skill with subcommands maps the request to the command
that does the work: `land` commits and normally pushes without a second
confirmation, and the Codex `manager` runs `go` or `plan` rather than `status`.

No model-selectable skill carries an `allowed-tools` grant. In Claude Code
that field pre-approves tools for the invoking turn, so a skill the model can
select on its own would let it grant itself access; pre-approve tools through
provider permission settings when a workflow needs it.

After installing those skills, check the effective provider settings:

- Codex: an `enabled = false` entry in `[[skills.config]]` hides that exact
  `SKILL.md` path. Enable the canonical installed copy, preserving disables
  for duplicate copies. `agents/openai.yaml` must not set
  `policy.allow_implicit_invocation: false` for an automatic skill.
- Claude: `skillOverrides` must allow the skill (`on` or no override; the
  `name-only`, `user-invocable-only`, and `off` states hide the description
  from Claude), and its frontmatter must not set
  `disable-model-invocation: true`. The skill listing shares a budget of about
  one percent of the context window; above it Claude Code drops the
  descriptions of the least-used skills, so keep descriptions short and turn
  off skills that are not in use. `/doctor` reports the listing cost.

Restart Codex after changing its config. Test a fresh session with a request
that omits the skill name, then inspect whether it loads the intended skill
and completes the requested action. Include nearby requests that should not
select it. An installer or fixture pass proves file integrity, not model
selection.

Provider contracts: [Codex skills](https://learn.chatgpt.com/docs/build-skills)
and [Claude skills](https://code.claude.com/docs/en/skills).

### Install and compare

Preview what would be copied:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Both -DryRun
```

Copy only missing manifest-listed package entries. An existing skill or runtime
directory that lost files (for example an emptied skill) is repaired by copying
back only the missing files; files already present are never overwritten
without `-Force`. Every real run then verifies that each selected source file,
including each `SKILL.md`, exists in the target:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Both
```

Check installed state read-only; exits non-zero on a missing file or content
drift (CRLF-only differences are not drift):

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Both -Check
```

Refresh existing manifest-listed entries as well:

```powershell
.\scripts\Install-AgentSkills.ps1 -Provider Both -Force
```

Compare installed files against the package manifests:

```powershell
.\scripts\Compare-AgentSkillRoots.ps1 -Provider Both -FailOnMissingOrStale
```

Pass `-IncludeExtra` only when auditing unrelated local skills in the same
roots; extras are intentionally ignored by the default compare.

The script copies only the skills, support files, runtime files, and runtime
directories listed in each provider's `package/install-manifest.json`. It does
not delete unrelated local skills, and it does not copy source-only package
material such as `telemetry-live-ops` by default.

### Maintain the local DevHome verification recipe

`devhome-shell-verify` is a machine-specific, source-only skill generated for
each provider from `skills-src/devhome-shell-verify/SKILL.src.md`. It was
named `verify` until 2026-12-18. That name replaced Claude Code's own `verify`
skill, which Claude Code runs before each commit. Codex discovers it in the
shared agents root, and Claude below `CLAUDE_CONFIG_DIR`. Keep those two roots:

```powershell
$agentsRoot = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/agents/skills'
$claudeRoot = Join-Path $env:CLAUDE_CONFIG_DIR 'skills'
.\scripts\Install-AgentSkills.ps1 -Provider Codex -CodexTargets $agentsRoot -SkillNames devhome-shell-verify -AllowSourceOnly -Force
.\scripts\Install-AgentSkills.ps1 -Provider Claude -ClaudeTargets $claudeRoot -SkillNames devhome-shell-verify -AllowSourceOnly -Force
```

Replace `-Force` with `-Check` for a read-only drift check, or with `-DryRun`
for a preview. `-AllowSourceOnly` requires named skills, one provider, and an
explicit destination. It adds only declared source-only skills to the allowed
selection; full installs and portable exports continue to exclude them. Other
skills, shared runtime files, and provider enablement settings are preserved.

The source-only `refine-doc-tree` skill takes the same two commands with
`-SkillNames refine-doc-tree`. The shared agents root makes it available to
every account that reads it, ZCode included.

## Local Codex plugin choice

The [lifecycle guide](../codex-skills/local-hooks/devhome-lifecycle/README.md)
owns installation and recovery. Check the source, registration and dispatch
target independently. Updating the checkout alone leaves installed copies in place.

| Component | What to check |
|---|---|
| Codex plugin | Registration and cache belong to the selected account. The installer defaults to main. `-CodexLocalPluginAccount account3` selects an existing alternate home. `CODEX_HOME` controls ordinary skill discovery separately. |
| Codex runtime | Main owns `hooks.json` and the two runtime scripts. Alternate registrations call those same scripts. The startup reconciler refreshes main only. After hook changes, verify main first, then each alternate registration. |
| Claude | Check the worktree, identity and session handoff registrations against each selected physical home. The Stop relay installer targets main. Two SessionStart handlers may serve different purposes. Check for one invocation per intended purpose. |
| Grok | Grok imports main's Claude hooks through `~/.claude` and adds its own Stop hook for background work. Run `grok inspect --json` and expect each handler once. Observe a real session before claiming coverage. |

### Read-only hook checks

Run each applicable command separately from the canonical checkout. For
Codex main omit `-Account` on both scripts. For an alternate, check both its
plugin cache and its runtime registration. The plugin check reports
`CURRENT` with exit code 0 on success. The runtime check throws on drift.

```powershell
$hooks = '.\codex-skills\local-hooks\devhome-lifecycle'
& "$hooks\Sync-DevHomeLifecyclePlugin.ps1" -Account account3 -Check
& "$hooks\Sync-DevHomeCodexHooks.ps1" -Account account3 -Check
```

For Claude, pass the actual home to the first three checks. Check the
main Stop relay once. A matching file alone cannot confirm where a
registered command will run.

```powershell
$hooks = '.\codex-skills\local-hooks\devhome-lifecycle'
$claudeHome = Join-Path $env:MACHINE_CODE_ROOT 'DevHome\state\claude-accounts\alt'
& "$hooks\Install-DevHomeClaudeWorktreeHooks.ps1" -ClaudeHome $claudeHome -Check
& "$hooks\Install-DevHomeClaudeIdentityHook.ps1" -ClaudeHome $claudeHome -Check
& "$hooks\Install-DevHomeClaudeSessionHandoffHook.ps1" -ClaudeHome $claudeHome -Check
& "$hooks\Install-DevHomeClaudeHandoffRelay.ps1" -Check
```

If the installed worktree hook resolves a verified DevHome release while
the source selects a checkout, pause that refresh. Reconcile the dispatch
path in source and exercise it in an isolated fixture before installing.
After an authorized update, verify the actual handler in a fresh session.
Review Codex enablement and trust in `/hooks` for each account. Leave trust
decisions to the user.
