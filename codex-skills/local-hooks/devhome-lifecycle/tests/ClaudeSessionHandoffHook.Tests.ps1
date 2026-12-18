BeforeDiscovery {
    $script:hasVerifierSource = $env:MACHINE_CODE_ROOT -and (Test-Path -LiteralPath (
        Join-Path $env:MACHINE_CODE_ROOT 'DevHome/shell/powershell/scripts/Test-HandoffNote.ps1'
    ) -PathType Leaf)
    $verifier = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'common_dev/v2/Test-LocalMachineIdentity.ps1'
    $script:onController = $false
    if (Test-Path -LiteralPath $verifier -PathType Leaf) {
        try {
            $identity = @(& $verifier 2>$null 3>$null 6>$null)
            $script:onController = $identity.Count -eq 1 -and $identity[0].status -ceq 'VERIFIED' -and $identity[0].machineId -ceq 'snd-desk'
        } catch { $script:onController = $false }
    }
}

Describe 'Claude SessionStart handoff wrapper' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:hook = Join-Path $package 'hooks/Invoke-ClaudeSessionHandoff.ps1'
        $script:originalToolsRoot = $env:MACHINE_TOOLS_ROOT

        function New-InstalledHandoffFixture([string]$Body) {
            $env:MACHINE_TOOLS_ROOT = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $commit = 'a' * 40
            $releaseRoot = Join-Path $env:MACHINE_TOOLS_ROOT "SevLocal/Apps/DevHome/runtime/$commit"
            $manifestPath = Join-Path $env:MACHINE_TOOLS_ROOT 'SevLocal/Data/DevHome/install-manifest.json'
            $verifierPath = Join-Path $releaseRoot 'shell/powershell/scripts/Test-HandoffNote.ps1'
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($manifestPath))
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($verifierPath))
            [IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject @{
                artifact = 'devhome-shell-runtime'
                commit = $commit
                releaseRoot = $releaseRoot
            }))
            [IO.File]::WriteAllText($verifierPath, $Body)
            return $manifestPath
        }

        function Invoke-SessionHandoff([string]$MissingPath) {
            $lines = @(& pwsh -NoLogo -NoProfile -NonInteractive -File $hook -Summary -Path $MissingPath 2>&1)
            return [pscustomobject]@{ Code = $LASTEXITCODE; Lines = $lines }
        }
    }

    AfterAll {
        $env:MACHINE_TOOLS_ROOT = $originalToolsRoot
    }

    It 'returns success when the installed verifier reports a missing note and returns normally' {
        $null = New-InstalledHandoffFixture @'
param([string]$Path, [switch]$Summary)
if (Test-Path -LiteralPath $Path -PathType Leaf) { exit 9 }
"Handoff verify: no handoff note at $Path"
'@
        $missingPath = Join-Path $TestDrive 'missing-remember.md'
        $result = Invoke-SessionHandoff $missingPath
        $result.Code | Should -Be 0 -Because ($result.Lines -join ' | ')
        $result.Lines | Should -HaveCount 1
        $result.Lines[0] | Should -BeExactly "Handoff verify: no handoff note at $missingPath"
    }

    It 'propagates a genuine nonzero exit from the installed verifier' {
        $null = New-InstalledHandoffFixture 'exit 7'
        $result = Invoke-SessionHandoff (Join-Path $TestDrive 'missing-remember.md')
        $result.Code | Should -Be 7 -Because ($result.Lines -join ' | ')
    }

    It 'preserves redirected hook input and ignores a failed native probe on normal return' {
        $null = New-InstalledHandoffFixture @'
param([switch]$Summary)
git cat-file -e 'missing-revision^{commit}' 2>$null
if ($LASTEXITCODE -eq 0) { throw 'Expected the lookup to fail' }
([Console]::In.ReadToEnd() | ConvertFrom-Json).cwd
'@
        $lines = @('{"cwd":"fixture workspace"}' | & pwsh -NoProfile -NonInteractive -File $hook -Summary 2>&1)
        $LASTEXITCODE | Should -Be 0 -Because ($lines -join ' | ')
        $lines | Should -Be 'fixture workspace'
    }

    It 'propagates an unhandled verifier exception' {
        $null = New-InstalledHandoffFixture "throw 'fixture verifier failed'"
        $result = Invoke-SessionHandoff (Join-Path $TestDrive 'unused.md')
        $result.Code | Should -Be 1
        ($result.Lines -join ' | ') | Should -Match 'fixture verifier failed'
    }

    Context 'DevHome report-only verifier' -Skip:(-not $hasVerifierSource) {
        BeforeAll {
            $source = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/shell/powershell/scripts/Test-HandoffNote.ps1'
            $null = New-InstalledHandoffFixture ([IO.File]::ReadAllText($source))
            $repo = Join-Path $TestDrive 'fixture repo'
            git init -q -b main $repo
            git -C $repo -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm baseline --allow-empty
            $head = git -C $repo rev-parse HEAD
            $null = [IO.Directory]::CreateDirectory((Join-Path $repo 'docs'))
            [IO.File]::WriteAllText((Join-Path $repo 'docs/test.md'), 'fixture')
        }

        It 'reports <claims> without failing startup' -ForEach @(
            @{ claims = 'HEAD'; confirmed = 1; stale = 0 }
            @{ claims = 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeef'; confirmed = 0; stale = 1 }
            @{ claims = 'fix/missing'; confirmed = 0; stale = 1 }
            @{ claims = 'docs/test.md'; confirmed = 1; stale = 0 }
            @{ claims = 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeef HEAD'; confirmed = 1; stale = 1 }
            @{ claims = 'HEAD deadbeefdeadbeefdeadbeefdeadbeefdeadbeef'; confirmed = 1; stale = 1 }
        ) {
            $note = Join-Path $repo 'fixture note.md'
            $claims.Replace('HEAD', $head).Split(' ') | ForEach-Object { '`' + $_ + '`' } | Set-Content -LiteralPath $note
            $lines = @(& pwsh -NoProfile -NonInteractive -File $hook -Summary -Path $note -RepoRoot $repo 2>&1)
            $LASTEXITCODE | Should -Be 0 -Because ($lines -join ' | ')
            $lines[0] | Should -Match "confirmed=$confirmed stale=$stale unverifiable=0 uncheckable=0"
        }
    }

    It 'rejects a releaseRoot that differs from the manifest commit path' {
        $manifestPath = New-InstalledHandoffFixture 'exit 0'
        $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json -AsHashtable
        $manifest.releaseRoot = Join-Path $env:MACHINE_TOOLS_ROOT 'other-runtime'
        [IO.File]::WriteAllText($manifestPath, (ConvertTo-Json -InputObject $manifest))
        $result = Invoke-SessionHandoff (Join-Path $TestDrive 'missing-remember.md')
        $result.Code | Should -Not -Be 0
        ($result.Lines -join ' | ') | Should -Match 'releaseRoot does not match installed runtime path'
    }
}

Describe 'Claude SessionStart handoff installer' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:sourceHook = Join-Path $package 'hooks/Invoke-ClaudeSessionHandoff.ps1'
        $script:installer = Join-Path $package 'Install-DevHomeClaudeSessionHandoffHook.ps1'
        $script:originalCodeRoot = $env:MACHINE_CODE_ROOT

        function New-FixtureHome([string]$SettingsJson) {
            $claudeHomePath = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude'
            $null = [IO.Directory]::CreateDirectory($claudeHomePath)
            [IO.File]::WriteAllText((Join-Path $claudeHomePath 'settings.json'), $SettingsJson)
            return $claudeHomePath
        }

        function Get-HandoffCommand([string]$ClaudeHomePath) {
            $projection = Join-Path $ClaudeHomePath 'hooks/Invoke-ClaudeSessionHandoff.ps1'
            return 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $projection.Replace('\','/') + '" -Summary'
        }

        function New-CanonicalFixturePackage([switch]$CommitSource) {
            $fixturePackage = Join-Path $env:MACHINE_CODE_ROOT 'AI4000/skills/Ai-Skills/codex-skills/local-hooks/devhome-lifecycle'
            $null = [IO.Directory]::CreateDirectory((Join-Path $fixturePackage 'hooks'))
            '__pycache__/', '*.pyc', 'dist/', 'node_modules/' |
                Set-Content -LiteralPath (Join-Path $fixturePackage '.gitignore')
            $null = git init -q -b main $fixturePackage
            git -C $fixturePackage config user.name 'Fixture'
            git -C $fixturePackage config user.email 'fixture@example.invalid'
            git -C $fixturePackage config core.autocrlf false
            git -C $fixturePackage add .gitignore
            git -C $fixturePackage commit -qm baseline
            Copy-Item -LiteralPath $installer -Destination $fixturePackage
            Copy-Item -LiteralPath $sourceHook -Destination (Join-Path $fixturePackage 'hooks')
            if ($CommitSource) {
                git -C $fixturePackage add 'Install-DevHomeClaudeSessionHandoffHook.ps1' 'hooks/Invoke-ClaudeSessionHandoff.ps1'
                git -C $fixturePackage commit -qm source
            }
            return $fixturePackage
        }
    }

    BeforeEach {
        $env:MACHINE_CODE_ROOT = Join-Path $TestDrive ('machine-' + [guid]::NewGuid().ToString('N'))
    }

    AfterAll {
        $env:MACHINE_CODE_ROOT = $originalCodeRoot
    }

    It 'previews without writing and reports a missing registration' {
        $foreign = [ordered]@{matcher='startup'; hooks=@([ordered]@{type='command'; command='foreign.ps1'; timeout=9})}
        $claudeHomePath = New-FixtureHome (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{
            model='fixture-model'
            hooks=[ordered]@{SessionStart=@($foreign); Stop=@()}
        }))
        $settingsPath = Join-Path $claudeHomePath 'settings.json'
        $before = (Get-FileHash -LiteralPath $settingsPath).Hash
        & $installer -ClaudeHome $claudeHomePath -WhatIf
        (Get-FileHash -LiteralPath $settingsPath).Hash | Should -BeExactly $before
        Test-Path -LiteralPath (Join-Path $claudeHomePath 'hooks/Invoke-ClaudeSessionHandoff.ps1') | Should -BeFalse
        { & $installer -ClaudeHome $claudeHomePath -Check } | Should -Throw '*differs*settings=True, script=True*'
    }

    It 'installs beside other groups, preserves their settings, and is idempotent' -Skip:(-not $onController) {
        $fixturePackage = New-CanonicalFixturePackage -CommitSource

        $stale = [ordered]@{matcher='startup'; hooks=@([ordered]@{
            type='command'; command=(Get-HandoffCommand (Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude')); timeout=99
        })}
        $stale.hooks[0].command = $stale.hooks[0].command.Replace(' -Summary', '')
        $foreignPath = (Join-Path $TestDrive 'foreign/Invoke-ClaudeSessionHandoff.ps1').Replace('\','/')
        $foreign = [ordered]@{matcher='startup|resume|clear|compact'; hooks=@([ordered]@{
            type='command'; command=('pwsh -File "' + $foreignPath + '"'); timeout=10
        })}
        $stop = [ordered]@{hooks=@([ordered]@{type='command'; command='foreign-stop.ps1'; timeout=5})}
        $claudeHomePath = New-FixtureHome (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{
            model='fixture-model'
            hooks=[ordered]@{SessionStart=@($stale,$foreign); Stop=@($stop)}
        }))
        $fixtureInstaller = Join-Path $fixturePackage 'Install-DevHomeClaudeSessionHandoffHook.ps1'
        $installed = & $fixtureInstaller -ClaudeHome $claudeHomePath -Confirm:$false
        $installed.Status | Should -Be 'INSTALLED'
        (& $fixtureInstaller -ClaudeHome $claudeHomePath -Check).Status | Should -Be 'CURRENT'
        (& $fixtureInstaller -ClaudeHome $claudeHomePath -Confirm:$false).Status | Should -Be 'CURRENT'

        $settings = Get-Content -Raw -LiteralPath (Join-Path $claudeHomePath 'settings.json') | ConvertFrom-Json -AsHashtable
        $settings.model | Should -BeExactly 'fixture-model'
        (ConvertTo-Json -InputObject $settings.hooks.Stop -Compress -Depth 10) | Should -Be (ConvertTo-Json -InputObject @($stop) -Compress -Depth 10)
        @($settings.hooks.SessionStart).Count | Should -Be 2
        $settings.hooks.SessionStart[0].matcher | Should -BeExactly 'startup|resume|clear'
        $settings.hooks.SessionStart[0].hooks[0].command | Should -BeExactly (Get-HandoffCommand $claudeHomePath)
        $settings.hooks.SessionStart[0].hooks[0].timeout | Should -Be 10
        (ConvertTo-Json -InputObject $settings.hooks.SessionStart[1] -Compress -Depth 10) | Should -Be (ConvertTo-Json -InputObject $foreign -Compress -Depth 10)
        (Get-FileHash -LiteralPath (Join-Path $claudeHomePath 'hooks/Invoke-ClaudeSessionHandoff.ps1')).Hash | Should -Be (Get-FileHash -LiteralPath $sourceHook).Hash
    }

    It 'refuses an untracked canonical installer and hook before touching the Claude home' -Skip:(-not $onController) {
        $fixturePackage = New-CanonicalFixturePackage
        $claudeHomePath = New-FixtureHome '{}'
        $settingsPath = Join-Path $claudeHomePath 'settings.json'
        $before = (Get-FileHash -LiteralPath $settingsPath).Hash
        $fixtureInstaller = Join-Path $fixturePackage 'Install-DevHomeClaudeSessionHandoffHook.ps1'

        { & $fixtureInstaller -ClaudeHome $claudeHomePath -Confirm:$false } |
            Should -Throw '*tracked in HEAD*'
        (Get-FileHash -LiteralPath $settingsPath).Hash | Should -BeExactly $before
        Test-Path -LiteralPath (Join-Path $claudeHomePath 'hooks/Invoke-ClaudeSessionHandoff.ps1') |
            Should -BeFalse
    }

    It 'refuses a group that mixes the owned handoff command with a foreign handler' {
        $claudeHomePath = New-FixtureHome '{}'
        $mixed = [ordered]@{matcher='startup'; hooks=@(
            [ordered]@{type='command'; command=(Get-HandoffCommand $claudeHomePath); timeout=10}
            [ordered]@{type='command'; command='foreign.ps1'; timeout=10}
        )}
        $settingsPath = Join-Path $claudeHomePath 'settings.json'
        [IO.File]::WriteAllText($settingsPath, (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{hooks=[ordered]@{SessionStart=@($mixed)}})))
        $before = (Get-FileHash -LiteralPath $settingsPath).Hash
        { & $installer -ClaudeHome $claudeHomePath -WhatIf } | Should -Throw '*mixes*'
        (Get-FileHash -LiteralPath $settingsPath).Hash | Should -BeExactly $before
    }
}
