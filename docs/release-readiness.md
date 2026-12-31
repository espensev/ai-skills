# Release Readiness

This repository contains multiple package shapes. Not every package is shipped
the same way, so release readiness is tracked explicitly.

## Ready Packages

| Package | Status | Delivery | Notes |
|---|---|---|---|
| `codex-skills` | Ready | Portable runtime package | Ships skill docs, contracts, and Python runtime modules. |
| `claude-skills` | Ready | Portable runtime package | Ships skill docs, contracts, and Python runtime modules. |

## Not Part Of Skill Export

| Package | Status | Notes |
|---|---|---|
| `project-workers` for [Codex](../codex-skills/skills/project-workers/README.md) and [Claude Code](../claude-skills/skills/project-workers/README.md) | Source-only skills | Select explicitly for one project. Agent registration stays separate. |
| [`refine-documents`](../codex-skills/skills/refine-documents/SKILL.md) | Source-only Codex skill | Tightens one page while keeping its links, evidence and limits. Select it explicitly. |
| [`refine-doc-tree`](../codex-skills/skills/refine-doc-tree/SKILL.md) for Codex, Claude Code and Grok | Source-only skill | Improves a folder of documents one bounded pass at a time. Select it explicitly. |
| `telemetry-live-ops` | Source-only machine-local skill | Kept under provider skill trees for this workstation's live `ollama-telemetry` deployment; listed as source-only in the install manifests and excluded from ready exports. |
| `devhome-lifecycle` | Source-only local Codex plugin | Offered through the `ai-skills` repository marketplace; excluded from portable manifests and verified with source/runtime plus source/cache contracts. |
| [Grok skills and crew](../README.md#grok-skills) | Direct install | Review the selected skills, support files and crew separately from the two portable packages. |

## Release Checklist

Run the full local release gate before shipping. The repo scripts require
**PowerShell 7+ (`pwsh`)** — they rely on .NET APIs such as
`[System.IO.Path]::GetRelativePath` that Windows PowerShell 5.1 does not have:

```powershell
.\scripts\Test-ReleaseReadiness.ps1
```

The workflow in `.github/workflows/ci.yml` defines the offline check for
pull requests and `main`. Run it locally when hosted Actions are disabled.
A local result applies to the tested revision only. The workflow omits
`-IncludeLiveRootCompare`. [Check account coverage](local-agent-skill-access.md#check-each-account)
separately before reporting installed state.
The controller-only plugin-cache lane runs only when the checkout is the
declared `-SourcePackageRoot`.

The wrapper runs ready-package validation, README manifest count checks, the
single-source skill regeneration check, provider parity enforcement, offline
repository telemetry and invocation tests, Codex and Claude contract tests,
isolated machine-local lifecycle catalog/cache/runtime
contracts, provider parity reporting, and git whitespace checks. Parity
*enforcement* is a separate, non-skippable step: `-SkipParityReport` silences
the human-readable table but never the gate. The lifecycle
Pester tests use disposable fixtures; this source-only gate does not invoke the
installed Claude Remember plugin or prove that the user has trusted the Codex
SessionStart hook.
Live [skill-selection replays](skill-invocation-checks.md) are opt-in and are
never launched by this wrapper.
Use `-IncludeLiveRootCompare` after syncing local Codex and Claude skill roots.

Individual checks are also available when narrowing a failure:

```powershell
.\scripts\Update-ReadmePackageCounts.ps1 -Check
.\scripts\Build-ProviderSkillPackages.ps1 -Check
.\scripts\Compare-ProviderSkillParity.ps1 -MaxRows 20
.\scripts\Compare-ProviderSkillParity.ps1 -FailOnUndeclaredFork
```

## Provider Parity Enforcement

`Compare-ProviderSkillParity.ps1` compares every skill that ships in both
`claude-skills/skills/` and `codex-skills/skills/`, including pairs held out of
the portable release. It classifies each pair:

- **Generator-enforced** — listed in `generated_skills`. Body differences are
  produced by the generator and byte-verified by
  `Build-ProviderSkillPackages.ps1 -Check`, so they are not reported as drift.
  These pairs are instead linted for description declaration: each provider's
  canon must resolve to exactly one `description:` line, and if the two
  providers' descriptions differ, each must come from its own
  `{{#claude}}` / `{{#codex}}` conditional block. A description that diverges
  without a conditional block declaring it is an error.
- **Declared fork** — listed in `declared_provider_forks` in
  `skills-src/manifest.json` with a reason. Reported, never failed.
- **Undeclared fork** — a pair that differs, is not generated, and is not
  declared. This is the failure case.

`-FailOnUndeclaredFork` exits 1 naming the offending skill. It runs as its own
release-gate step with an explicit `$LASTEXITCODE` guard, because `Invoke-Step`
does not propagate child exit codes.

## Single-Source Skill Layer

Author each `generated_skills` entry from [the manifest](../skills-src/manifest.json)
in `skills-src/<skill>/SKILL.src.md`. Put shared files in `files/` and
provider-specific files in `files-claude/`, `files-codex/` or `files-grok/`
under the same skill directory. Regenerate Claude, Codex and Grok together.

```powershell
.\scripts\Build-ProviderSkillPackages.ps1
.\scripts\Build-ProviderSkillPackages.ps1 -Check
```

Review and commit the sources with their generated files. The check detects
stale outputs, unplanned files inside generated skill directories and CRLF
in source templates. Other skills remain provider-owned. The release and
install manifests determine what ships in the portable packages.

## Export Flow

Validate the ready-package manifests, source-only exclusions, README counts,
export smoke, and installer smoke first:

```powershell
.\scripts\Test-ReadyPackages.ps1
```

Use the root export script to gather the ready packages into one destination:

```powershell
.\scripts\export-ready-skill-packages.ps1 -TargetDir ".\dist\ai-skills-ready-packages" -Force
```

The script reads `release-manifest.json` and exports only packages whose status
is `ready`. If `-TargetDir` is omitted, the script falls back to the manifest
default export location.

## Local Root Compare

After running `Install-AgentSkills.ps1`, compare installed Codex and Claude
skill roots against manifest-listed source files:

```powershell
.\scripts\Compare-AgentSkillRoots.ps1 -Provider Both -FailOnMissingOrStale
```

Pass `-IncludeExtra` when you intentionally want to list unrelated local skills
that are present in an agent root but not managed by these packages.

## Machine-Local Lifecycle Acceptance

After the source-only gate passes, explicitly check the local plugin cache and
DevHome runtime projection:

```powershell
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeLifecyclePlugin.ps1 -Check
.\codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeCodexHooks.ps1 -Check
```

The two checks report differently. The plugin check passes only with
`Status = CURRENT` and exit code `0`; it prints `STALE` or `MISSING` and exits
`1` without throwing. The runtime check throws on drift.

Check [each account's hook registration](local-agent-skill-access.md#read-only-hook-checks).
In a fresh session, confirm enablement, review the command in `/hooks` with
the user and verify one invocation for each intended purpose. Keep file
comparison, trust decisions and observed behavior separate in the report.

Use the [runtime tests](../codex-skills/local-hooks/devhome-lifecycle/tests/DevHome-Hooks.Tests.ps1)
and [plugin tests](../codex-skills/local-hooks/devhome-lifecycle/tests/DevHome-PluginSync.Tests.ps1)
to check that an ambient AppData `CODEX_HOME` cannot redirect hook execution
or plugin registration. The [lifecycle guide](../codex-skills/local-hooks/devhome-lifecycle/README.md)
records retirement of the old Windows adapter in 0.3.1. Verify Remember
capture separately against the upstream plugin.
