# Installer and comparator share the same default selection. Explicit targets
# bypass discovery, including any lookup of machine-local configuration.
function Get-DefaultCodexTargets {
    $codeRoot = $env:MACHINE_CODE_ROOT
    if (-not $codeRoot) { $codeRoot = [Environment]::GetEnvironmentVariable('MACHINE_CODE_ROOT', 'User') }
    if (-not $codeRoot) { $codeRoot = [Environment]::GetEnvironmentVariable('MACHINE_CODE_ROOT', 'Machine') }

    $desktop = $null
    if ($codeRoot) {
        if (-not (Test-FullyQualifiedPath $codeRoot)) {
            throw 'MACHINE_CODE_ROOT must be fully qualified'
        }
        $stateRoot = Join-Path $codeRoot 'DevHome/state'
        $accounts = Join-Path $stateRoot 'codex-accounts'
        $mapPath = Join-Path $stateRoot 'shell/codex-homes.json'
        $resolveDesktop = Get-Command 'DevHome.AgentSpec\Get-DevHomeCodexDesktopHome' -ErrorAction SilentlyContinue
        if ($resolveDesktop) {
            $spec = DevHome.AgentSpec\Get-DevHomeAgentSpec -Provider codex
            $desktop = & $resolveDesktop -SpecBundle $spec -StateRoot $stateRoot
        }
        elseif (Test-Path -LiteralPath $mapPath -PathType Leaf) {
            # Standalone pwsh and older shell releases may lack AgentSpec.
            $name = (Get-Content -LiteralPath $mapPath -Raw | ConvertFrom-Json).desktop
            if ($name -isnot [string] -or $name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]*\z') {
                throw "Invalid Desktop folder in $mapPath"
            }
            $desktop = Join-Path $accounts $name
        }
    }

    $paths = @()
    $candidates = @()
    if ($env:CODEX_HOME) { $candidates += $env:CODEX_HOME }
    $candidates += Join-Path $HOME '.codex'
    $mapped = $desktop -and $desktop -ine $accounts
    $excluded = @()
    if ($codeRoot) {
        $excluded = @($accounts, $desktop, (Join-Path $stateRoot 'codex/codex-app'))
    }
    if ($codeRoot -and (Test-Path -LiteralPath $accounts -PathType Container)) {
        $candidates += @(Get-ChildItem -LiteralPath $accounts -Directory -ErrorAction SilentlyContinue |
            Select-Object -ExpandProperty FullName)
    }

    :nextHome foreach ($candidate in $candidates) {
        $homePath = [IO.Path]::GetFullPath($candidate).TrimEnd('\', '/')
        $resolved = $homePath
        # A plain profile is a CLI home. Check each junction hop so the legacy
        # codex/codex-app alias stays excluded even when it leads to a CLI.
        for ($hop = 0; ; $hop++) {
            if ($resolved -in $excluded) { continue nextHome }
            if (-not $mapped -and (Split-Path -Leaf $resolved) -in 'codex-app', 'codex-accounts') {
                continue nextHome
            }
            $item = Get-Item -LiteralPath $resolved -Force -ErrorAction SilentlyContinue
            if ($item -and $item.LinkType) {
                $target = [string]@($item.Target)[0]
                if (-not $target) { throw "Unresolved Codex home link: $resolved" }
                $resolved = [IO.Path]::GetFullPath($target, (Split-Path -Parent $resolved)).TrimEnd('\', '/')
            }
            else {
                # The home itself may sit immediately below a linked parent.
                $identity = (Get-PathIdentity $resolved).TrimEnd('\', '/')
                if ($identity -ieq $resolved) { break }
                $resolved = $identity
            }
            if ($hop -ge 31) { throw "Too many Codex home links: $homePath" }
        }

        $skills = Join-Path $candidate 'skills'
        # Only maintain account homes that already have a managed installation.
        $parent = Split-Path -Parent $resolved
        $accountHome = ($parent -and (Split-Path -Leaf $parent) -ieq 'codex-accounts') -or
            ($codeRoot -and (Split-Path -Parent $homePath) -ieq $accounts)
        if ($accountHome -and
            -not (Test-Path -LiteralPath (Join-Path $skills 'project.toml.template') -PathType Leaf) -and
            -not (Test-Path -LiteralPath (Join-Path $skills 'qa/SKILL.md') -PathType Leaf)) { continue }
        $paths += $skills
    }

    $shared = @(Join-Path $HOME '.agents/skills')
    if ($codeRoot) {
        $shared += Join-Path $stateRoot 'agents/skills'
        $shared += Join-Path $stateRoot 'codex/skills'
    }
    foreach ($skills in $shared) {
        if (Test-Path -LiteralPath $skills -PathType Container) { $paths += $skills }
    }
    return Get-UniquePaths @($paths)
}
