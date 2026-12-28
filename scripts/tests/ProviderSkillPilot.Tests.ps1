# Disposable homes only. The native budget tools report eligible paths, not
# which skill a fresh CLI or Desktop session will choose.
BeforeAll {
    $installer = Join-Path $PSScriptRoot '../Install-AgentSkills.ps1'
    $comparer = Join-Path $PSScriptRoot '../Compare-AgentSkillRoots.ps1'

    function Write-PilotFile ($Path, $Text) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
        [IO.File]::WriteAllText($Path, $Text)
    }

    function New-PilotJunction ($Link, $Target) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Link))
        $item = New-Item -ItemType Junction -Path $Link -Target $Target -ErrorAction Stop
        $item.ResolveLinkTarget($true).FullName | Should -Be $Target
    }
}

BeforeDiscovery {
    $installed = $IsWindows -and $env:MACHINE_TOOLS_ROOT -and
        (Test-Path -LiteralPath (Join-Path $env:MACHINE_TOOLS_ROOT 'SevLocal/Data/DevHome/install-manifest.json'))
}

Describe 'Installed DevHome budget scanners with isolated homes' -Skip:(-not $installed) {
    BeforeAll {
        $manifestPath = Join-Path $env:MACHINE_TOOLS_ROOT 'SevLocal/Data/DevHome/install-manifest.json'
        $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
        $manifest.artifact | Should -BeExactly 'devhome-shell-runtime'
        $manifest.commit | Should -MatchExactly '^[0-9a-f]{40}$'
        $release = Join-Path $env:MACHINE_TOOLS_ROOT "SevLocal/Apps/DevHome/runtime/$($manifest.commit)"
        $manifest.releaseRoot | Should -Be $release
        $tools = @{}
        $unifiedRecord = @($manifest.nativeTools | Where-Object name -eq 'devhome-tool')
        foreach ($name in 'codex-skill-budget', 'claude-config-budget') {
            $record = @($manifest.nativeTools | Where-Object name -eq $name)
            if ($record.Count -eq 1) {
                $exe = Join-Path $release "shell/native/bin/$name.exe"
                (Get-FileHash -LiteralPath $exe).Hash | Should -Be $record[0].sha256
                $tools[$name] = @{ Exe = $exe; Prefix = @() }
            }
            else {
                $unifiedRecord | Should -HaveCount 1
                $exe = Join-Path $release ([string]$unifiedRecord[0].path)
                (Get-FileHash -LiteralPath $exe).Hash | Should -Be $unifiedRecord[0].sha256
                $tools[$name] = @{ Exe = $exe; Prefix = @($name) }
            }
        }

        function Get-PilotBudget ($Name, $Arguments) {
            $tool = $tools[$Name]
            $result = & $tool.Exe @($tool.Prefix) @Arguments --edition Core --show-active --show-disabled --show-duplicates
            $LASTEXITCODE | Should -Be 0
            $result | ConvertFrom-Json
        }

        function Get-PilotSnapshot ($Root) {
            Get-ChildItem -LiteralPath $Root -Recurse -Force -File | Sort-Object FullName |
                ForEach-Object { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
        }
    }

    It 'PROV-03 keeps one shared candidate after cutover and restores the old runtime, duplicates and disables together' {
        $state = Join-Path $TestDrive 'state'
        $account = Join-Path $state 'codex'
        $shared = Join-Path $state 'agents/skills'
        $workspace = Join-Path $TestDrive 'workspace'
        $config = Join-Path $account 'config.toml'
        $argsForScan = @('--codex-home', $account, '--agent-skill-root', $shared, '--workspace-root', $workspace)
        $scope = @{ Provider = 'Codex'; CodexTargets = $shared; ClaudeTargets = $TestDrive }
        & $installer @scope -SkillNames qa | Out-Null
        $local = Join-Path $account 'skills/qa'
        Write-PilotFile (Join-Path $local 'SKILL.md') 'local copy'
        Write-PilotFile (Join-Path $shared 'scripts/task_manager.py') 'old runtime'
        Write-PilotFile (Join-Path $shared 'manager/references/extra.md') 'unowned'
        $other = Join-Path $workspace '.agents/skills/other/SKILL.md'
        Write-PilotFile $other 'workspace only'
        $sharedSkill = Join-Path $shared 'qa/SKILL.md'
        $preserve = "[[skills.config]]`npath = $(ConvertTo-Json $other -Compress)`nenabled = false`n"
        Write-PilotFile $config $preserve
        $duplicates = Get-PilotBudget 'codex-skill-budget' $argsForScan
        $duplicates.summary.ActiveDuplicateNames | Should -Be 1
        ($duplicates.active | Where-Object Name -eq qa).Root | Should -Contain 'codex'
        ($duplicates.active | Where-Object Name -eq qa).Root | Should -Contain 'agents'

        $disable = "[[skills.config]]`npath = $(ConvertTo-Json $sharedSkill -Compress)`nenabled = false`n"
        Write-PilotFile $config ($preserve + $disable)
        $before = Get-PilotBudget 'codex-skill-budget' $argsForScan
        $before.summary.ActiveDuplicateNames | Should -Be 0
        $before.active.Path | Should -Be (Join-Path $local 'SKILL.md')
        $before.disabled.Path | Should -Contain $sharedSkill
        $snapshot = Get-PilotSnapshot $state
        $backup = Join-Path $TestDrive 'backup'
        Copy-Item -LiteralPath $shared -Destination $backup -Recurse
        $quarantine = Join-Path $TestDrive 'original-qa'
        Move-Item -LiteralPath $local -Destination $quarantine
        Move-Item -LiteralPath $config -Destination (Join-Path $TestDrive 'original.toml')
        Write-PilotFile $config $preserve
        & $installer @scope -Force | Out-Null
        & $installer @scope -Check | Out-Null
        $after = Get-PilotBudget 'codex-skill-budget' $argsForScan
        $after.summary.ActiveDuplicateNames | Should -Be 0
        $after.summary.MissingDisabledSkillPaths | Should -Be 0
        $after.disabled.Path | Should -Be $other
        ($after.active | Where-Object Name -eq qa).Path | Should -Be $sharedSkill
        foreach ($added in 'land', 'grand-sweep', 'codex-state-cleanup') {
            $after.active.Name | Should -Contain $added
        }
        [IO.File]::ReadAllText((Join-Path $shared 'manager/references/extra.md')) | Should -Be 'unowned'

        Move-Item -LiteralPath $shared -Destination (Join-Path $TestDrive 'candidate')
        Move-Item -LiteralPath $backup -Destination $shared
        Move-Item -LiteralPath $quarantine -Destination $local
        Move-Item -LiteralPath (Join-Path $TestDrive 'original.toml') -Destination $config -Force
        Get-PilotSnapshot $state | Should -Be $snapshot
        $rollback = Get-PilotBudget 'codex-skill-budget' $argsForScan
        $rollback.active.Path | Should -Be $before.active.Path
        $rollback.disabled.Path | Should -Be $before.disabled.Path
    }

    It 'DEP-08 shows the shared .trash risk of a folder junction and isolates entry links with opposing overrides' {
        $projection = Join-Path $TestDrive 'claude-projection'
        $homes = Join-Path $TestDrive 'claude-accounts'
        $overrides = @{ alt = 'on'; account3 = 'off' }
        & $installer -Provider Claude -ClaudeTargets $projection -CodexTargets $TestDrive -SkillNames qa | Out-Null
        foreach ($name in $overrides.Keys) {
            $account = Join-Path $homes $name
            $settings = @{ skillOverrides = @{ qa = $overrides[$name] } } | ConvertTo-Json
            Write-PilotFile (Join-Path $account 'settings.json') $settings
            foreach ($file in 'plugins/marker', 'history.marker', 'private.marker', 'skills/qa/SKILL.md') {
                Write-PilotFile (Join-Path $account $file) $name
            }
        }
        $snapshot = Get-PilotSnapshot $homes
        foreach ($name in $overrides.Keys) {
            $skills = Join-Path $homes "$name/skills"
            Move-Item -LiteralPath $skills -Destination (Join-Path $TestDrive "$name-backup")
            New-PilotJunction $skills $projection
        }
        Write-PilotFile (Join-Path $homes 'alt/skills/.trash/test') 'alt'
        [IO.File]::ReadAllText((Join-Path $homes 'account3/skills/.trash/test')) | Should -Be 'alt'
        foreach ($name in $overrides.Keys) {
            $skills = Join-Path $homes "$name/skills"
            [IO.Directory]::Delete($skills, $false)
            New-PilotJunction (Join-Path $skills 'qa') (Join-Path $projection 'qa')
            & $installer -Provider Claude -ClaudeTargets $skills -CodexTargets $TestDrive -SkillNames qa -Check | Out-Null
        }
        $baseline = Get-PilotSnapshot $projection
        $alt = Join-Path $homes 'alt'
        $third = Join-Path $homes 'account3'
        $enabled = Get-PilotBudget 'claude-config-budget' @('--claude-home', $alt)
        $disabled = Get-PilotBudget 'claude-config-budget' @('--claude-home', $third)
        $enabled.active.Path | Should -Be (Join-Path $alt 'skills/qa/SKILL.md')
        $disabled.disabled.Path | Should -Be (Join-Path $third 'skills/qa/SKILL.md')
        $disabled.disabled.DisabledBy | Should -Be 'override'
        $disabled.summary.ActiveSkills | Should -Be 0

        $trash = Join-Path $alt 'skills/.trash'
        [void][IO.Directory]::CreateDirectory($trash)
        [IO.Directory]::Move((Join-Path $alt 'skills/qa'), (Join-Path $trash 'qa'))
        (Get-PilotBudget 'claude-config-budget' @('--claude-home', $alt)).summary.TotalSkills | Should -Be 0
        Test-Path -LiteralPath (Join-Path $third 'skills/.trash') | Should -BeFalse
        (Get-Item -LiteralPath (Join-Path $third 'skills/qa')).ResolveLinkTarget($true).FullName |
            Should -Be (Join-Path $projection 'qa')
        [IO.Directory]::Delete((Join-Path $trash 'qa'), $false)
        [IO.Directory]::Delete((Join-Path $third 'skills/qa'), $false)
        foreach ($name in $overrides.Keys) {
            $skills = Join-Path $homes "$name/skills"
            Move-Item -LiteralPath $skills -Destination (Join-Path $TestDrive "$name-candidate")
            Move-Item -LiteralPath (Join-Path $TestDrive "$name-backup") -Destination $skills
        }
        Get-PilotSnapshot $projection | Should -Be $baseline
        Get-PilotSnapshot $homes | Should -Be $snapshot
    }
}

Describe 'DEP-08 installer boundaries' -Skip:(-not $IsWindows) {
    BeforeEach {
        $caseRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
    }

    It 'refuses to prune through a linked skills root' {
        $target = Join-Path $caseRoot 'alt/skills'
        $projection = Join-Path $caseRoot 'projection'
        $marker = Join-Path $projection 'agent-report/SKILL.md'
        Write-PilotFile $marker 'shared'
        New-PilotJunction $target $projection
        Mock Remove-Item { throw 'attempted deletion through skills root' }
        { & $installer -Provider Claude -ClaudeTargets $target -CodexTargets $TestDrive -PruneRetiredOnly } |
            Should -Throw '*linked*'
        Should -Invoke Remove-Item -Exactly -Times 0
        [IO.File]::ReadAllText($marker) | Should -Be 'shared'
    }

    It 'refuses a hard link at <Relative> before overwriting a peer file' -ForEach @(
        @{ Relative = 'qa/SKILL.md' }
        @{ Relative = 'scripts/task_manager.py' }
    ) {
        $target = Join-Path $caseRoot 'alt/skills'
        $peer = Join-Path $caseRoot "account3/skills/$Relative"
        $link = Join-Path $target $Relative
        Write-PilotFile $peer 'peer'
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($link))
        $null = New-Item -Path $link -ItemType HardLink -Target $peer
        (Get-Item -LiteralPath $link).LinkType | Should -Be 'HardLink'
        $hash = (Get-FileHash -LiteralPath $peer).Hash
        $failure = try {
            & $installer -Provider Claude -ClaudeTargets $target -CodexTargets $TestDrive -Force | Out-Null
        } catch { $_.Exception.Message }
        (Get-FileHash -LiteralPath $peer).Hash | Should -Be $hash
        $failure | Should -Match 'linked'
    }

    It 'validates Claude before starting Codex <Mode>' -ForEach @(
        @{ Mode = 'refresh'; Options = @{ Force = $true } }
        @{ Mode = 'preview'; Options = @{ DryRun = $true } }
        @{ Mode = 'prune'; Options = @{ PruneRetiredOnly = $true } }
        @{ Mode = 'prune preview'; Options = @{ PruneRetiredOnly = $true; DryRun = $true } }
    ) {
        $codex = Join-Path $caseRoot 'codex/skills'
        $retired = Join-Path $codex 'agent-report/SKILL.md'
        Write-PilotFile $retired 'keep'
        $claude = Join-Path $caseRoot 'claude/skills'
        $projection = Join-Path $caseRoot 'projection'
        [void][IO.Directory]::CreateDirectory($projection)
        New-PilotJunction $claude $projection
        Mock Write-Host { throw 'premature Codex prune preview' }
        { & $installer -Provider Both -CodexTargets $codex -ClaudeTargets $claude @Options } |
            Should -Throw '*linked*'
        [IO.File]::ReadAllText($retired) | Should -Be 'keep'
        Test-Path -LiteralPath (Join-Path $codex 'qa') | Should -BeFalse
    }

    It 'refuses a dangling projected skill before creating missing files' {
        $target = Join-Path $caseRoot 'alt/skills'
        $projection = Join-Path $caseRoot 'missing'
        [void][IO.Directory]::CreateDirectory($projection)
        New-PilotJunction (Join-Path $target 'qa') $projection
        [IO.Directory]::Delete($projection, $false)
        { & $installer -Provider Claude -ClaudeTargets $target -CodexTargets $TestDrive -SkillNames qa } |
            Should -Throw '*linked*'
        Test-Path -LiteralPath $projection | Should -BeFalse
    }

    It 'leaves an unrelated entry usable but refuses a selective repair through the projected entry' {
        $target = Join-Path $caseRoot 'alt/skills'
        $projection = Join-Path $caseRoot 'projection/qa'
        [void][IO.Directory]::CreateDirectory($projection)
        New-PilotJunction (Join-Path $target 'qa') $projection
        $scope = @{ Provider = 'Claude'; ClaudeTargets = $target; CodexTargets = $TestDrive }
        & $installer @scope -SkillNames handoff | Out-Null
        { & $installer @scope -SkillNames qa } | Should -Throw '*linked*'
        Test-Path -LiteralPath (Join-Path $projection 'SKILL.md') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $target 'handoff/SKILL.md') | Should -BeTrue
    }

    It 'keeps a target under a nested junction intact when pruning a retired directory' {
        $target = Join-Path $caseRoot 'alt/skills'
        $projection = Join-Path $caseRoot 'projection'
        $marker = Join-Path $projection 'SKILL.md'
        Write-PilotFile $marker 'shared'
        New-PilotJunction (Join-Path $target 'agent-report/references') $projection
        & $installer -Provider Claude -ClaudeTargets $target -CodexTargets $TestDrive -PruneRetiredOnly | Out-Null
        Test-Path -LiteralPath (Join-Path $target 'agent-report') | Should -BeFalse
        [IO.File]::ReadAllText($marker) | Should -Be 'shared'
    }

    It 'can unlink each agent and command file without deleting its source or its peer' {
        $projection = Join-Path $caseRoot 'projection'
        $agent = Join-Path $PSScriptRoot '../../claude-skills/agent-definitions/qa-engineer.md'
        Write-PilotFile (Join-Path $projection 'agents/qa-engineer.md') ([IO.File]::ReadAllText($agent))
        # No commands ship in the Claude manifest. Use only a synthetic marker.
        Write-PilotFile (Join-Path $projection 'commands/pilot.md') 'fixture'
        foreach ($entry in 'agents/qa-engineer.md', 'commands/pilot.md') {
            $source = Join-Path $projection $entry
            $hash = (Get-FileHash -LiteralPath $source).Hash
            foreach ($name in 'alt', 'account3') {
                $link = Join-Path $caseRoot "$name/$entry"
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($link))
                try {
                    $item = [IO.File]::CreateSymbolicLink($link, $source)
                } catch {
                    if (($_.Exception.GetBaseException().HResult -band 0xffff) -ne 1314) { throw }
                    Set-ItResult -Skipped -Because 'File symlink privilege unavailable. Retest in the attended window.'
                    return
                }
                $item.ResolveLinkTarget($true).FullName | Should -Be $source
            }
            [IO.File]::Delete((Join-Path $caseRoot "alt/$entry"))
            (Get-FileHash -LiteralPath (Join-Path $caseRoot "account3/$entry")).Hash | Should -Be $hash
            [IO.File]::Delete((Join-Path $caseRoot "account3/$entry"))
            (Get-FileHash -LiteralPath $source).Hash | Should -Be $hash
        }
    }

    It 'blocks refresh of a linked <Kind> before pruning or copying' -ForEach @(
        @{ Kind = 'root'; Relative = '' }
        @{ Kind = 'skill'; Relative = 'qa' }
        @{ Kind = 'runtime parent'; Relative = 'scripts' }
        @{ Kind = 'nested directory'; Relative = 'qa/references' }
    ) {
        $target = Join-Path $caseRoot 'account3/skills'
        $projection = Join-Path $caseRoot 'projection'
        Write-PilotFile (Join-Path $projection 'SKILL.md') 'shared'
        New-PilotJunction (Join-Path $target $Relative) $projection
        $retired = Join-Path $target 'agent-report/SKILL.md'
        Write-PilotFile $retired 'retired'
        Mock Remove-Item { throw 'unexpected deletion' }
        Mock Copy-Item { throw 'unexpected copy' }
        { & $installer -Provider Claude -ClaudeTargets $target -CodexTargets $TestDrive -Force } |
            Should -Throw '*linked*'
        [IO.File]::ReadAllText($retired) | Should -Be 'retired'
    }

    It 'keeps home aliases working and unlinks only the retired junction after a read-only comparison' {
        $account = Join-Path $caseRoot 'account'
        $alias = Join-Path $caseRoot 'alias'
        $projection = Join-Path $caseRoot 'projection'
        $marker = Join-Path $projection 'SKILL.md'
        Write-PilotFile $marker 'shared'
        New-PilotJunction (Join-Path $account 'skills/agent-report') $projection
        New-PilotJunction $alias $account
        $target = Join-Path $alias 'skills'
        $scope = @{ Provider = 'Claude'; ClaudeTargets = $target; CodexTargets = $TestDrive }
        $output = & $comparer @scope | Out-String
        $output | Should -Match 'FINDING RetiredInstalled \[Claude\] RetiredSkill agent-report'
        (Get-Item -LiteralPath (Join-Path $target 'agent-report')).LinkType | Should -Be 'Junction'
        & $installer @scope -PruneRetiredOnly | Out-Null
        Test-Path -LiteralPath (Join-Path $account 'skills/agent-report') | Should -BeFalse
        [IO.File]::ReadAllText($marker) | Should -Be 'shared'
        & $installer @scope -SkillNames qa | Out-Null
        Test-Path -LiteralPath (Join-Path $account 'skills/qa/SKILL.md') | Should -BeTrue
    }
}
