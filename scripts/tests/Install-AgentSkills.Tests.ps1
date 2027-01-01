BeforeAll {
    $script:RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
    $script:Installer = Join-Path $script:RepoRoot "scripts\Install-AgentSkills.ps1"
    $script:Comparator = Join-Path $script:RepoRoot "scripts\Compare-AgentSkillRoots.ps1"
    $script:RegistryPath = Join-Path $script:RepoRoot "scripts\retired-skills.json"
    $script:Registry = Get-Content -Raw -LiteralPath $script:RegistryPath | ConvertFrom-Json
    $script:RetiredNames = @($script:Registry.retired_skills | ForEach-Object { [string]$_.name })
}

Describe "selective skill installation" -Tag 'SelectiveSkills' {
    It "updates only the requested skill and preserves unrelated skills, support files and retired entries" {
        $target = Join-Path $TestDrive 'selective-codex'
        foreach ($name in @('handoff', 'qa', 'agent-report')) {
            New-Item -ItemType Directory -Path (Join-Path $target $name) -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target "$name\SKILL.md") -Value "existing $name"
        }
        Set-Content -LiteralPath (Join-Path $target 'planning-contract.md') -Value 'existing contract'
        $preserved = @('qa\SKILL.md', 'agent-report\SKILL.md', 'planning-contract.md')
        $hashes = @{}
        foreach ($path in $preserved) { $hashes[$path] = (Get-FileHash -LiteralPath (Join-Path $target $path)).Hash }
        & $script:Installer -Provider Codex -CodexTargets $target -SkillNames handoff -Force | Out-Null
        (Get-FileHash -LiteralPath (Join-Path $target 'handoff\SKILL.md')).Hash |
            Should -BeExactly (Get-FileHash -LiteralPath (Join-Path $script:RepoRoot 'codex-skills\skills\handoff\SKILL.md')).Hash
        foreach ($path in $preserved) { (Get-FileHash -LiteralPath (Join-Path $target $path)).Hash | Should -BeExactly $hashes[$path] }
        @(Get-ChildItem -LiteralPath $target -Force) | Should -HaveCount 4
    }

    It "validates the entire selection before creating any target" {
        $target = Join-Path $TestDrive 'invalid-selection'
        { & $script:Installer -Provider Codex -CodexTargets $target -SkillNames @('handoff', '../outside') -Force } |
            Should -Throw '*Invalid selected skill*'
        Test-Path -LiteralPath $target | Should -BeFalse
        { & $script:Installer -Provider Codex -CodexTargets $target -SkillNames @('handoff', 'missing-skill') -Force } |
            Should -Throw '*Invalid selected skill*'
        Test-Path -LiteralPath $target | Should -BeFalse
    }

    It "requires a single provider and excludes plugin synchronization when selecting skills" {
        { & $script:Installer -SkillNames handoff } | Should -Throw '*single provider*'
        { & $script:Installer -Provider Codex -SkillNames handoff -CodexLocalPlugin DevHomeLifecycle } |
            Should -Throw '*separate invocation*'
    }

    It "honors selective dry-run without creating the target" {
        $target = Join-Path $TestDrive 'selective-dry-run'
        & $script:Installer -Provider Codex -CodexTargets $target -SkillNames handoff -Force -DryRun | Out-Null
        Test-Path -LiteralPath $target | Should -BeFalse
    }

    It "requires explicit selection, destination and opt-in for source-only skills" {
        $target = Join-Path $TestDrive 'source-only'
        { & $script:Installer -Provider Codex -CodexTargets $target -SkillNames devhome-shell-verify } |
            Should -Throw '*Invalid selected skill*'
        { & $script:Installer -Provider Codex -CodexTargets $target -AllowSourceOnly } |
            Should -Throw '*requires SkillNames and explicit targets*'
        { & $script:Installer -Provider Codex -SkillNames devhome-shell-verify -AllowSourceOnly } |
            Should -Throw '*requires SkillNames and explicit targets*'
        { & $script:Installer -Provider Codex -CodexTargets $target -SkillNames @('devhome-shell-verify', '../escape') -AllowSourceOnly } |
            Should -Throw '*Invalid selected skill*'
        Test-Path -LiteralPath $target | Should -BeFalse
    }

    It "copies <Provider> project worker templates only on request and never activates them" -ForEach @(
        @{ Provider = 'Claude'; Root = '.claude'; Config = '.claude'; Extension = 'md'; Instructions = 'CLAUDE.md' }
        @{ Provider = 'Codex'; Root = '.agents'; Config = '.codex'; Extension = 'toml'; Instructions = 'AGENTS.md' }
    ) {
        $project = Join-Path $TestDrive "project-$Provider"
        $target = Join-Path $project "$Root/skills"
        $selection = @{ Provider = $Provider }
        $selection["${Provider}Targets"] = $target
        { & $script:Installer @selection -SkillNames project-workers } | Should -Throw '*Invalid selected skill*'
        & $script:Installer @selection -DryRun -SkillNames project-workers -AllowSourceOnly | Out-Null
        Test-Path -LiteralPath $project | Should -BeFalse
        & $script:Installer @selection | Out-Null
        Test-Path -LiteralPath (Join-Path $target 'project-workers') | Should -BeFalse
        $selection.SkillNames = 'project-workers'
        & $script:Installer @selection -AllowSourceOnly | Out-Null
        $check = & $script:Installer @selection -AllowSourceOnly -Check
        $check | Should -Contain 'PASS - installed entries match source'
        @(Get-ChildItem -LiteralPath (Join-Path $target 'project-workers/workers') -Filter "*.$Extension") | Should -HaveCount 5
        Test-Path -LiteralPath (Join-Path $project "$Config/agents") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $project "$Config/$Instructions") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $project $Instructions) | Should -BeFalse
    }

    It "installs and checks only explicitly selected source-only skills for <Provider>" -ForEach @(
        @{ Provider = 'Codex'; Package = 'codex-skills'; TargetParameter = 'CodexTargets' }
        @{ Provider = 'Claude'; Package = 'claude-skills'; TargetParameter = 'ClaudeTargets' }
    ) {
        $target = Join-Path $TestDrive "local-$Provider"
        $selection = @{ Provider = $Provider; SkillNames = 'devhome-shell-verify'; AllowSourceOnly = $true }
        $selection[$TargetParameter] = $target
        & $script:Installer @selection -DryRun | Out-Null
        Test-Path -LiteralPath $target | Should -BeFalse
        & $script:Installer @selection | Out-Null
        @(Get-ChildItem -LiteralPath $target) | Should -HaveCount 1
        (Get-FileHash -LiteralPath (Join-Path $target 'devhome-shell-verify/SKILL.md')).Hash |
            Should -BeExactly (Get-FileHash -LiteralPath (Join-Path $script:RepoRoot "$Package/skills/devhome-shell-verify/SKILL.md")).Hash
        $check = & $script:Installer @selection -Check
        $check | Should -Contain 'PASS - installed entries match source'
        Add-Content -LiteralPath (Join-Path $target 'devhome-shell-verify/SKILL.md') -Value 'local drift'
        { & $script:Installer @selection -Check | Out-Null } | Should -Throw '*1 drifted*'
        & $script:Installer @selection -Force | Out-Null
        & $script:Installer @selection -Check | Out-Null
    }
}

Describe "account-specific local plugin dispatch" -Tag 'LocalPluginAccount' {
    BeforeEach {
        $script:PluginRepo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $scripts = New-Item -ItemType Directory -Path (Join-Path $script:PluginRepo 'scripts') -Force
        Copy-Item -LiteralPath $script:Installer, $script:RegistryPath -Destination $scripts.FullName
        foreach ($provider in 'codex', 'claude') {
            $package = Join-Path $script:PluginRepo "$provider-skills"
            New-Item -ItemType Directory -Path (Join-Path $package 'package'), (Join-Path $package 'skills\example') -Force | Out-Null
            '{"default_skills":["example"],"optional_skills":[],"contract_files":[],"optional_contract_files":[],"runtime_files":[],"runtime_directories":[]}' |
                Set-Content -LiteralPath (Join-Path $package 'package\install-manifest.json')
            Set-Content -LiteralPath (Join-Path $package 'skills\example\SKILL.md') -Value "$provider fixture"
        }
        $plugin = New-Item -ItemType Directory -Path (Join-Path $script:PluginRepo 'codex-skills\local-hooks\devhome-lifecycle') -Force
        $script:DispatchRecord = Join-Path $plugin.FullName 'dispatch.json'
        @'
param([string]$Account, [string]$CodexHome, [switch]$Check, [switch]$Force)
$PSBoundParameters | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'dispatch.json')
$global:LASTEXITCODE = 0
[pscustomobject]@{ Status = 'CURRENT'; Account = $Account }
'@ | Set-Content -LiteralPath (Join-Path $plugin.FullName 'Sync-DevHomeLifecyclePlugin.ps1')
        $script:FixtureInstaller = Join-Path $script:PluginRepo 'scripts\Install-AgentSkills.ps1'
        $script:FixtureCodex = Join-Path $script:PluginRepo 'codex-target'
        $script:FixtureClaude = Join-Path $script:PluginRepo 'claude-target'
    }

    It "defaults plugin synchronization to main" {
        & $script:FixtureInstaller -Provider Codex -CodexTargets $script:FixtureCodex -CodexLocalPlugin DevHomeLifecycle | Out-Null
        $dispatch = Get-Content -Raw -LiteralPath $script:DispatchRecord | ConvertFrom-Json
        $dispatch.Account | Should -BeExactly 'main'
        $dispatch.PSObject.Properties.Name | Should -Not -Contain 'CodexHome'
    }

    It "forwards account3 and <Mode> without changing skill roots" -ForEach @(
        @{ Mode = 'Force'; Expected = 'Force' }
        @{ Mode = 'DryRun'; Expected = 'Check' }
        @{ Mode = 'Check'; Expected = 'Check' }
    ) {
        if ($Mode -eq 'Check') {
            & $script:FixtureInstaller -Provider Both -CodexTargets $script:FixtureCodex -ClaudeTargets $script:FixtureClaude | Out-Null
        }
        $parameters = @{
            Provider = 'Both'; CodexTargets = $script:FixtureCodex; ClaudeTargets = $script:FixtureClaude
            CodexLocalPlugin = 'DevHomeLifecycle'; CodexLocalPluginAccount = 'account3'
        }
        $parameters[$Mode] = $true
        & $script:FixtureInstaller @parameters | Out-Null
        $dispatch = Get-Content -Raw -LiteralPath $script:DispatchRecord | ConvertFrom-Json
        $dispatch.Account | Should -BeExactly 'account3'
        $dispatch.$Expected | Should -BeTrue
        $dispatch.PSObject.Properties.Name | Should -Not -Contain 'CodexHome'
        foreach ($provider in 'codex', 'claude') {
            $installed = Join-Path $script:PluginRepo "$provider-target\example\SKILL.md"
            if ($Mode -eq 'DryRun') { Test-Path -LiteralPath $installed | Should -BeFalse }
            else { (Get-Content -Raw -LiteralPath $installed).Trim() | Should -BeExactly "$provider fixture" }
        }
        Test-Path -LiteralPath (Join-Path $script:PluginRepo 'account3') | Should -BeFalse
    }

    It "rejects an account selector without a Codex plugin before writes" {
        { & $script:FixtureInstaller -Provider Codex -CodexTargets $script:FixtureCodex -CodexLocalPluginAccount account3 } |
            Should -Throw '*CodexLocalPluginAccount requires*'
        { & $script:FixtureInstaller -Provider Claude -ClaudeTargets $script:FixtureClaude -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount account3 } |
            Should -Throw '*requires Provider Codex or Both*'
        Test-Path -LiteralPath $script:FixtureCodex | Should -BeFalse
        Test-Path -LiteralPath $script:FixtureClaude | Should -BeFalse
        Test-Path -LiteralPath $script:DispatchRecord | Should -BeFalse
    }

    It "rejects path-shaped account names before writes" {
        { & $script:FixtureInstaller -Provider Codex -CodexTargets $script:FixtureCodex -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount '../outside' } |
            Should -Throw
        { & $script:FixtureInstaller -Provider Codex -CodexTargets $script:FixtureCodex -CodexLocalPlugin DevHomeLifecycle -CodexLocalPluginAccount "account3`n" } |
            Should -Throw
        Test-Path -LiteralPath $script:FixtureCodex | Should -BeFalse
        Test-Path -LiteralPath $script:DispatchRecord | Should -BeFalse
    }
}

Describe "content-aware repair without -Force" -Tag 'Repair' {
    BeforeAll {
        function Get-SourceHash {
            param ([string]$RelativePath)
            (Get-FileHash -LiteralPath (Join-Path $script:RepoRoot "codex-skills\$RelativePath")).Hash
        }
    }

    It "repairs an emptied skill directory and missing runtime files on a bare run" {
        $target = Join-Path $TestDrive 'repair-emptied'
        & $script:Installer -Provider Codex -CodexTargets $target *>&1 | Out-Null
        Get-ChildItem -LiteralPath (Join-Path $target 'qa') -Force | Remove-Item -Recurse -Force
        Remove-Item -LiteralPath (Join-Path $target 'scripts\task_manager.py')
        Remove-Item -LiteralPath (Join-Path $target 'scripts\analysis\engine.py')

        $output = (& $script:Installer -Provider Codex -CodexTargets $target 6>&1) | Out-String

        $output | Should -Match ([regex]::Escape('Skill repaired [Codex]: qa (1 missing: SKILL.md)'))
        $output | Should -Match ([regex]::Escape('Directory repaired [Codex]: scripts/analysis (1 missing: engine.py)'))
        (Get-FileHash -LiteralPath (Join-Path $target 'qa\SKILL.md')).Hash | Should -BeExactly (Get-SourceHash 'skills\qa\SKILL.md')
        foreach ($path in @('scripts\task_manager.py', 'scripts\analysis\engine.py')) {
            (Get-FileHash -LiteralPath (Join-Path $target $path)).Hash | Should -BeExactly (Get-SourceHash $path)
        }
    }

    It "restores only the missing files and keeps a locally edited file" {
        $target = Join-Path $TestDrive 'repair-partial'
        $skillDir = Join-Path $target 'deep-audit'
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $skillDir 'SKILL.md') -Value 'local edit'
        $editedHash = (Get-FileHash -LiteralPath (Join-Path $skillDir 'SKILL.md')).Hash

        $output = (& $script:Installer -Provider Codex -CodexTargets $target -SkillNames deep-audit 6>&1) | Out-String

        $source = Join-Path $script:RepoRoot 'codex-skills\skills\deep-audit'
        $support = @(Get-ChildItem -LiteralPath $source -Recurse -File |
            Where-Object { $_.FullName -ne (Join-Path $source 'SKILL.md') })
        $output | Should -Match ([regex]::Escape("Skill repaired [Codex]: deep-audit ($($support.Count) missing:"))
        (Get-FileHash -LiteralPath (Join-Path $skillDir 'SKILL.md')).Hash | Should -BeExactly $editedHash
        foreach ($file in $support) {
            $path = [IO.Path]::GetRelativePath($source, $file.FullName)
            (Get-FileHash -LiteralPath (Join-Path $skillDir $path)).Hash | Should -BeExactly (Get-SourceHash "skills\deep-audit\$path")
        }
    }

    It "reports the repair under -DryRun without writing" {
        $target = Join-Path $TestDrive 'repair-dry-run'
        New-Item -ItemType Directory -Path (Join-Path $target 'qa') -Force | Out-Null

        $output = (& $script:Installer -Provider Codex -CodexTargets $target -SkillNames qa -DryRun 6>&1) | Out-String

        $output | Should -Match ([regex]::Escape('Skill would-repair [Codex]: qa (1 missing: SKILL.md)'))
        @(Get-ChildItem -LiteralPath (Join-Path $target 'qa') -Force) | Should -HaveCount 0
    }

    It "throws when a copy leaves SKILL.md absent after the run" {
        # A directory squatting on SKILL.md makes Copy-Item copy into it without
        # error, so only the post-install verification can notice the missing file.
        $target = Join-Path $TestDrive 'verify-absent'
        New-Item -ItemType Directory -Path (Join-Path $target 'qa\SKILL.md') -Force | Out-Null

        { & $script:Installer -Provider Codex -CodexTargets $target -SkillNames qa 6>$null } |
            Should -Throw '*Post-install verification failed*qa/SKILL.md*'
    }
}

Describe "read-only install check" -Tag 'Check' {
    BeforeAll {
        function Invoke-InstallerCheck {
            param ([string]$Target)
            $output = (& pwsh -NoProfile -File $script:Installer -Provider Codex -CodexTargets $Target -Check 2>&1) | Out-String
            [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
        }

        function Get-TreeSnapshot {
            param ([string]$Root)
            @(Get-ChildItem -LiteralPath $Root -Recurse -Force | Sort-Object FullName | ForEach-Object {
                if ($_.PSIsContainer) { "$($_.FullName) <dir>" } else { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
            }) -join "`n"
        }
    }

    It "passes a clean install and treats a CRLF-only difference as clean" {
        $target = Join-Path $TestDrive 'check-clean'
        & $script:Installer -Provider Codex -CodexTargets $target *>&1 | Out-Null
        $skillFile = Join-Path $target 'qa\SKILL.md'
        [System.IO.File]::WriteAllText($skillFile, ([System.IO.File]::ReadAllText($skillFile) -replace "`r?`n", "`r`n"))
        (Get-FileHash -LiteralPath $skillFile).Hash |
            Should -Not -BeExactly (Get-FileHash -LiteralPath (Join-Path $script:RepoRoot 'codex-skills\skills\qa\SKILL.md')).Hash

        $result = Invoke-InstallerCheck $target

        $result.ExitCode | Should -Be 0
        $result.Output | Should -Match ([regex]::Escape("Check [Codex]: $target"))
        $result.Output | Should -Match 'PASS'
    }

    It "fails on a missing SKILL.md without writing anything" {
        $target = Join-Path $TestDrive 'check-missing'
        & $script:Installer -Provider Codex -CodexTargets $target *>&1 | Out-Null
        Remove-Item -LiteralPath (Join-Path $target 'qa\SKILL.md')
        New-Item -ItemType Directory -Path (Join-Path $target "$($script:RetiredNames[0])") -Force | Out-Null
        $before = Get-TreeSnapshot $target

        $result = Invoke-InstallerCheck $target

        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match ([regex]::Escape('FINDING Missing [Codex] Skill qa/SKILL.md'))
        Get-TreeSnapshot $target | Should -BeExactly $before
    }

    It "fails on drifted content" {
        $target = Join-Path $TestDrive 'check-drift'
        & $script:Installer -Provider Codex -CodexTargets $target *>&1 | Out-Null
        Add-Content -LiteralPath (Join-Path $target 'scripts\analysis\engine.py') -Value '# local drift'

        $result = Invoke-InstallerCheck $target

        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match ([regex]::Escape('FINDING Drifted [Codex] Directory scripts/analysis/engine.py'))
    }

    It "refuses -Force or -DryRun alongside -Check" {
        $target = Join-Path $TestDrive 'check-exclusive'
        { & $script:Installer -Provider Codex -CodexTargets $target -Check -Force } | Should -Throw '*Check cannot be combined*'
        { & $script:Installer -Provider Codex -CodexTargets $target -Check -DryRun } | Should -Throw '*Check cannot be combined*'
        Test-Path -LiteralPath $target | Should -BeFalse
    }
}

Describe "retired skill installation contract" {
    It "keeps the complete retirement set in one registry" {
        $script:Registry.schema | Should -Be "ai-skills/retired-skills/v2"
        $required = @(
            "agent-report",
            "api-design",
            "backend-patterns",
            "deep-research",
            "e2e-testing",
            "frontend-patterns",
            "loop",
            "observer-test",
            "refactor-planner",
            "session-stats",
            "token-audit",
            "worktree-manager"
        )
        foreach ($name in @("discover", "manager", "codebase-design")) {
            ($script:Registry.retired_skills | Where-Object name -eq $name).provider | Should -Be "Claude"
        }
        foreach ($name in $required) {
            $script:RetiredNames | Should -Contain $name
        }
        @($script:RetiredNames | Sort-Object -Unique).Count | Should -Be $script:RetiredNames.Count
    }

    It "reports each retired directory in dry-run mode without deleting it" {
        $target = Join-Path $TestDrive "dry-codex"
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        foreach ($name in $script:RetiredNames) {
            New-Item -ItemType Directory -Path (Join-Path $target $name) -Force | Out-Null
        }

        $output = (& $script:Installer `
            -Provider Codex `
            -CodexTargets $target `
            -Force `
            -DryRun 6>&1) | Out-String

        foreach ($record in $script:Registry.retired_skills) {
            $name = $record.name
            Test-Path -LiteralPath (Join-Path $target $name) | Should -BeTrue
            $wouldRemove = $output.Contains("Retired skill would-remove [Codex]: $name ->")
            $wouldRemove | Should -Be ($record.provider -ne "Claude")
        }
    }

    It "prunes provider retirements and preserves local additions in surviving skills" {
        $codexTarget = Join-Path $TestDrive "codex-skills"
        $claudeTarget = Join-Path $TestDrive "claude-skills"
        foreach ($target in @($codexTarget, $claudeTarget)) {
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $target "keep-me") -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target "keep-me\marker.txt") -Value "preserve"
            foreach ($name in $script:RetiredNames) {
                $retiredPath = Join-Path $target $name
                New-Item -ItemType Directory -Path $retiredPath -Force | Out-Null
                Set-Content -LiteralPath (Join-Path $retiredPath "stale.txt") -Value "stale"
            }
        }

        $redOutput = (& pwsh -NoProfile -File $script:Comparator `
            -Provider Codex `
            -CodexTargets $codexTarget 2>&1) | Out-String
        $LASTEXITCODE | Should -Be 0
        $redOutput | Should -Match "RetiredInstalled"

        $installOutput = (& $script:Installer `
            -Provider Both `
            -CodexTargets $codexTarget `
            -ClaudeTargets $claudeTarget `
            -Force 6>&1) | Out-String

        foreach ($providerCase in @(
            @{ Name = "Codex"; Target = $codexTarget },
            @{ Name = "Claude"; Target = $claudeTarget }
        )) {
            Test-Path -LiteralPath (Join-Path $providerCase.Target "keep-me\marker.txt") | Should -BeTrue
            foreach ($record in $script:Registry.retired_skills) {
                $name = $record.name
                $applies = -not $record.provider -or $record.provider -eq $providerCase.Name
                Test-Path -LiteralPath (Join-Path $providerCase.Target $name) | Should -Be (-not $applies)
                $installOutput.Contains("Retired skill removed [$($providerCase.Name)]: $name ->") | Should -Be $applies
            }
        }

        Test-Path -LiteralPath (Join-Path $codexTarget "repo-conventions\SKILL.md") | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $codexTarget "usage-stats\SKILL.md") | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $claudeTarget "usage-stats\SKILL.md") | Should -BeTrue

        $greenOutput = (& pwsh -NoProfile -File $script:Comparator `
            -Provider Both `
            -CodexTargets $codexTarget `
            -ClaudeTargets $claudeTarget `
            -FailOnMissingOrStale 2>&1) | Out-String
        $LASTEXITCODE | Should -Be 0
        $findings = @($greenOutput -split "\r?\n" | Where-Object { $_ -like "FINDING *" })
        $findings | Should -HaveCount 2
        foreach ($name in @("discover", "manager")) {
            (Get-Content -LiteralPath (Join-Path $codexTarget "$name/stale.txt")) | Should -Be "stale"
            $findings | Should -Contain "FINDING ExtraFile [Codex] Skill $name/stale.txt <- $codexTarget"
        }
    }
}

$script:ResolverScenarios = @(
    @{ Script = (Join-Path $PSScriptRoot '..\Install-AgentSkills.ps1'); Kind = 'installer' }
    @{ Script = (Join-Path $PSScriptRoot '..\Compare-AgentSkillRoots.ps1'); Kind = 'comparison' }
)

Describe "default target selection" -Tag 'TargetResolution' {
    BeforeAll {
        # Extract only the target-resolution functions so the resolver can be
        # evaluated without running either script's install/check pipeline.
        function Get-ResolverFunctions {
            param ([string]$ScriptPath)

            $text = Get-Content -Raw -LiteralPath $ScriptPath
            $shared = Join-Path (Split-Path -Parent $ScriptPath) 'Get-DefaultCodexTargets.ps1'
            $text += "`n" + (Get-Content -Raw -LiteralPath $shared)
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
            if ($errors.Count -gt 0) {
                throw "Could not parse $ScriptPath"
            }
            $names = @('Get-PathIdentity', 'Test-FullyQualifiedPath', 'Get-UniquePaths', 'Get-DefaultCodexTargets', 'Get-DefaultClaudeTargets')
            $definitions = @(
                $ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $names -ccontains $node.Name
                }, $true) | ForEach-Object { $_.Extent.Text }
            )
            if ($definitions.Count -lt 4) {
                throw "Resolver functions missing from $ScriptPath"
            }
            return [scriptblock]::Create(($definitions -join "`n"))
        }

        # The selected alternate account home, as the account launchers set it.
        $script:AccountHome = Join-Path $TestDrive 'claude-accounts\account3'
        $script:AccountSkills = Join-Path $script:AccountHome 'skills'
        $null = New-Item -ItemType Directory -Path $script:AccountSkills -Force

    }

    It "covers the Claude account selected through CLAUDE_CONFIG_DIR (<Kind>)" -ForEach $script:ResolverScenarios {
        $previousConfigDir = [Environment]::GetEnvironmentVariable('CLAUDE_CONFIG_DIR', 'Process')
        $previousClaudeHome = [Environment]::GetEnvironmentVariable('CLAUDE_HOME', 'Process')
        $previousHome = $env:HOME
        $isolatedHome = Join-Path $TestDrive "isolated-home-$Kind"
        $null = New-Item -ItemType Directory -Path (Join-Path $isolatedHome '.claude'), (Join-Path $isolatedHome '.claude\skills') -Force
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $script:AccountHome, 'Process')
            [Environment]::SetEnvironmentVariable('CLAUDE_HOME', $null, 'Process')
            Set-Item Env:HOME $isolatedHome

            . (Get-ResolverFunctions -ScriptPath $_.Script)
            $targets = @(Get-DefaultClaudeTargets)

            (@($targets | Where-Object { $_ -ceq $script:AccountSkills }).Count) | Should -Be 1
        }
        finally {
            [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $previousConfigDir, 'Process')
            [Environment]::SetEnvironmentVariable('CLAUDE_HOME', $previousClaudeHome, 'Process')
            if ($null -eq $previousHome) { Remove-Item Env:HOME -ErrorAction SilentlyContinue } else { Set-Item Env:HOME $previousHome }
        }
    }

    It "keeps explicit Claude target overrides authoritative over CLAUDE_CONFIG_DIR" {
        $explicit = Join-Path $TestDrive 'explicit-claude-target'
        $previousConfigDir = [Environment]::GetEnvironmentVariable('CLAUDE_CONFIG_DIR', 'Process')
        try {
            [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $script:AccountHome, 'Process')
            & $script:Installer -Provider Claude -ClaudeTargets $explicit -SkillNames handoff -Force | Out-Null
        }
        finally {
            [Environment]::SetEnvironmentVariable('CLAUDE_CONFIG_DIR', $previousConfigDir, 'Process')
        }

        Test-Path -LiteralPath (Join-Path $explicit 'handoff\SKILL.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:AccountSkills 'handoff\SKILL.md') | Should -BeFalse
    }

    It "derives both provider state roots from MACHINE_CODE_ROOT (<Kind>)" -ForEach $script:ResolverScenarios {
        $previousCodeRoot = $env:MACHINE_CODE_ROOT
        $fixtureCodeRoot = Join-Path $TestDrive "code-root-$Kind"
        $codexSkills = Join-Path $fixtureCodeRoot 'DevHome/state/codex/skills'
        $claudeSkills = Join-Path $fixtureCodeRoot 'DevHome/state/claude/skills'
        New-Item -ItemType Directory -Path $codexSkills, $claudeSkills -Force | Out-Null
        try {
            $env:MACHINE_CODE_ROOT = $fixtureCodeRoot
            . (Get-ResolverFunctions -ScriptPath $_.Script)
            @(Get-DefaultCodexTargets) | Should -Contain $codexSkills
            @(Get-DefaultClaudeTargets) | Should -Contain $claudeSkills
            $env:MACHINE_CODE_ROOT = 'relative-code-root'
            { Get-DefaultCodexTargets } | Should -Throw '*MACHINE_CODE_ROOT must be fully qualified*'
            { Get-DefaultClaudeTargets } | Should -Throw '*MACHINE_CODE_ROOT must be fully qualified*'
        }
        finally { $env:MACHINE_CODE_ROOT = $previousCodeRoot }
    }

    It "rejects targets that are not fully qualified (<Kind>)" -ForEach $script:ResolverScenarios {
        . (Get-ResolverFunctions -ScriptPath $_.Script)
        { Get-UniquePaths @('\root-relative\skills') } | Should -Throw '*fully qualified*'
        { Get-UniquePaths @('relative\skills') } | Should -Throw '*fully qualified*'
        { Get-UniquePaths @('C:drive-relative\skills') } | Should -Throw '*fully qualified*'
    }

    It "rejects a filesystem root as a target (<Kind>)" -ForEach $script:ResolverScenarios {
        . (Get-ResolverFunctions -ScriptPath $_.Script)
        { Get-UniquePaths @('C:\') } | Should -Throw '*filesystem root*'
    }

    It "deduplicates case, slash, and trailing-separator variants (<Kind>)" -ForEach $script:ResolverScenarios {
        . (Get-ResolverFunctions -ScriptPath $_.Script)
        $base = (Join-Path $TestDrive ("Dedupe-$Kind" -replace '-', '_')).TrimEnd('\', '/')
        $result = @(Get-UniquePaths @(($base + '\Skills\'), ($base + '/skills')))
        $result | Should -HaveCount 1
        $result[0] | Should -BeExactly ($base + '\Skills')
    }

    It "excludes ChatGPT Desktop homes and targets shared and managed CLI skill roots (<Kind>)" -ForEach $script:ResolverScenarios {
        $previousCodexHome = [Environment]::GetEnvironmentVariable('CODEX_HOME', 'Process')
        $previousCodeRoot = $env:MACHINE_CODE_ROOT
        $previousHome = $env:HOME
        $fixture = Join-Path $TestDrive "desktop-split-$Kind"
        $desktopHome = Join-Path $fixture 'DevHome\state\codex-accounts'
        $desktopCompat = Join-Path $fixture 'DevHome\state\codex\codex-app'
        $agentsSkills = Join-Path $fixture 'DevHome\state\agents\skills'
        $acct1Skills = Join-Path $desktopHome 'account1\skills'
        $acct3Skills = Join-Path $desktopHome 'account3\skills'
        $isolatedHome = Join-Path $fixture 'home'
        New-Item -ItemType Directory -Path $desktopHome, $desktopCompat, $agentsSkills, $acct1Skills, $acct3Skills, $isolatedHome -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $acct3Skills 'project.toml.template') -Value '# managed'
        New-Item -ItemType Junction -Path (Join-Path $isolatedHome '.codex') -Target $desktopCompat | Out-Null
        New-Item -ItemType Junction -Path (Join-Path $isolatedHome '.agents') -Target (Join-Path $fixture 'DevHome\state\agents') | Out-Null
        try {
            [Environment]::SetEnvironmentVariable('CODEX_HOME', $desktopHome, 'Process')
            $env:MACHINE_CODE_ROOT = $fixture
            Set-Item Env:HOME $isolatedHome

            . (Get-ResolverFunctions -ScriptPath $_.Script)
            $targets = @(Get-DefaultCodexTargets)

            $targets | Should -Not -Contain (Join-Path $desktopHome 'skills')
            $targets | Should -Not -Contain (Join-Path $desktopCompat 'skills')
            $targets | Should -Not -Contain (Join-Path $isolatedHome '.codex\skills')
            $targets | Should -Not -Contain (Join-Path $fixture 'DevHome\state\codex\skills')
            $targets | Should -Not -Contain $acct1Skills
            $targets | Should -Contain $acct3Skills
            (@($targets | Where-Object { (Get-PathIdentity $_) -ieq (Get-PathIdentity $agentsSkills) }).Count) | Should -Be 1
        }
        finally {
            [Environment]::SetEnvironmentVariable('CODEX_HOME', $previousCodexHome, 'Process')
            $env:MACHINE_CODE_ROOT = $previousCodeRoot
            if ($null -eq $previousHome) { Remove-Item Env:HOME -ErrorAction SilentlyContinue } else { Set-Item Env:HOME $previousHome }
        }
    }
}
