BeforeDiscovery {
    # Installation and the real identity line need the enrolled controller's
    # installed verifier. Portable CI has none, so those cases skip there.
    $verifier = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'common_dev/v2/Test-LocalMachineIdentity.ps1'
    $script:onController = $false
    if (Test-Path -LiteralPath $verifier -PathType Leaf) {
        try {
            $identity = @(& $verifier 2>$null 3>$null 6>$null)
            $script:onController = $identity.Count -eq 1 -and $identity[0].status -ceq 'VERIFIED' -and $identity[0].machineId -ceq 'snd-desk'
        } catch { $script:onController = $false }
    }
}

Describe 'Claude SessionStart identity hook' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:hook = Join-Path $package 'hooks/Invoke-ClaudeSessionIdentity.ps1'
        $script:installer = Join-Path $package 'Install-DevHomeClaudeIdentityHook.ps1'
        $script:originalRoot = $env:MACHINE_CODE_ROOT
        $script:verifiers = Join-Path $TestDrive 'verifiers'
        $null = [IO.Directory]::CreateDirectory($verifiers)

        function New-FakeVerifier([string]$Name, [string]$Body) {
            $path = Join-Path $verifiers "$Name.ps1"
            [IO.File]::WriteAllText($path, $Body)
            $path
        }
        function Invoke-IdentityHook([string]$VerifierPath) {
            $lines = @(& pwsh -NoLogo -NoProfile -NonInteractive -File $hook -TestOnlyVerifierPath $VerifierPath 2>&1)
            [pscustomobject]@{Code=$LASTEXITCODE; Lines=$lines}
        }
        function Get-HookCommand([string]$HomePath) {
            $projection = Join-Path $HomePath 'hooks/Invoke-ClaudeSessionIdentity.ps1'
            'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $projection.Replace('\','/') + '"'
        }
        function New-FixtureHome([string]$Account, [string]$SettingsJson) {
            $relative = if ($Account -eq 'main') { 'DevHome/state/claude' } else { "DevHome/state/claude-accounts/$Account" }
            $homePath = Join-Path $env:MACHINE_CODE_ROOT $relative
            $null = [IO.Directory]::CreateDirectory($homePath)
            [IO.File]::WriteAllText((Join-Path $homePath 'settings.json'), $SettingsJson)
            $homePath
        }
        $script:handoffGroup = [ordered]@{
            matcher = 'startup|resume|clear'
            hooks = @([ordered]@{type='command'; command='pwsh -File "handoff.ps1" -Summary'; timeout=10})
        }
    }

    BeforeEach {
        $env:MACHINE_CODE_ROOT = Join-Path $TestDrive ('machine-' + [guid]::NewGuid().ToString('N'))
    }

    AfterAll {
        $env:MACHINE_CODE_ROOT = $originalRoot
    }

    It 'prints one verified line from a single VERIFIED result' {
        $fake = New-FakeVerifier 'verified' @'
Write-Information 'information noise'
Write-Warning 'warning noise'
[pscustomobject]@{status='VERIFIED'; machineId='fixture-machine'; computerName='FIXTURE-PC'; instanceId='00000000-0000-4000-8000-000000000001'}
'@
        $result = Invoke-IdentityHook $fake
        $result.Code | Should -Be 0
        $result.Lines.Count | Should -Be 1 -Because ($result.Lines -join ' | ')
        $result.Lines[0] | Should -BeExactly 'Machine identity VERIFIED: DevMesh fixture-machine, Windows name FIXTURE-PC, instance 00000000-0000-4000-8000-000000000001. Commands for another machine must name their target.'
    }

    It 'prints one NOT VERIFIED line and exits 0 when <Case>' -TestCases @(
        @{Case='the verifier is missing'; Body=$null; Reason='installed verifier not found'}
        @{Case='the verifier returns nothing'; Body='$null = 1'; Reason='verifier returned 0 results'}
        @{Case='the verifier returns two results'; Body="[pscustomobject]@{status='VERIFIED'}; [pscustomobject]@{status='VERIFIED'}"; Reason='verifier returned 2 results'}
        @{Case='the status is not VERIFIED'; Body="[pscustomobject]@{status='MISMATCH'; machineId='a'; computerName='b'; instanceId='c'}"; Reason='verifier status: MISMATCH'}
        @{Case='the result has no status'; Body="'plain text'"; Reason='verifier status: no status'}
        @{Case='a field is missing'; Body="[pscustomobject]@{status='VERIFIED'; machineId='a'; instanceId='c'}"; Reason='verifier result is missing a field'}
        @{Case='the verifier throws'; Body="throw 'broken'"; Reason='verifier failed'}
    ) {
        param($Case, $Body, $Reason)
        $fake = if ($null -eq $Body) { Join-Path $verifiers 'absent.ps1' } else { New-FakeVerifier ([guid]::NewGuid().ToString('N')) $Body }
        $result = Invoke-IdentityHook $fake
        $result.Code | Should -Be 0
        $result.Lines.Count | Should -Be 1 -Because ($result.Lines -join ' | ')
        $result.Lines[0] | Should -BeLike "Machine identity NOT VERIFIED ($Reason).*"
        $result.Lines[0] | Should -Not -Match 'fixture|SND-|snd-'
    }

    It 'previews without writing and reports a missing registration' {
        $settingsJson = ConvertTo-Json -Depth 10 -InputObject ([ordered]@{
            statusLine = [ordered]@{type='command'; command='other'}
            hooks = [ordered]@{SessionStart=@($handoffGroup); Stop=@()}
        })
        $homePath = New-FixtureHome 'alt' $settingsJson
        $settings = Join-Path $homePath 'settings.json'
        $hash = (Get-FileHash $settings).Hash
        & $installer -ClaudeHome $homePath -WhatIf
        (Get-FileHash $settings).Hash | Should -Be $hash
        (Test-Path -LiteralPath (Join-Path $homePath 'hooks')) | Should -BeFalse
        { & $installer -ClaudeHome $homePath -Check } | Should -Throw '*differs*settings=True, script=True*'
    }

    It 'accepts its exact group beside other SessionStart groups and flags a duplicate' {
        $homePath = New-FixtureHome 'main' '{}'
        $desired = [ordered]@{
            matcher = 'startup|resume|clear|compact'
            hooks = @([ordered]@{type='command'; command=(Get-HookCommand $homePath); timeout=10})
        }
        $null = [IO.Directory]::CreateDirectory((Join-Path $homePath 'hooks'))
        Copy-Item -LiteralPath $hook -Destination (Join-Path $homePath 'hooks/Invoke-ClaudeSessionIdentity.ps1')
        $settings = Join-Path $homePath 'settings.json'
        [IO.File]::WriteAllText($settings, (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{hooks=[ordered]@{SessionStart=@($handoffGroup, $desired)}})))
        $current = & $installer -ClaudeHome $homePath -Check
        $current.Status | Should -Be 'CURRENT'
        [IO.File]::WriteAllText($settings, (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{hooks=[ordered]@{SessionStart=@($desired, $handoffGroup, $desired)}})))
        { & $installer -ClaudeHome $homePath -Check } | Should -Throw '*differs*settings=True, script=False*'
    }

    It 'refuses a group that mixes the identity hook with another handler' {
        $homePath = New-FixtureHome 'account3' '{}'
        $mixed = [ordered]@{
            matcher = 'startup'
            hooks = @(
                [ordered]@{type='command'; command=(Get-HookCommand $homePath); timeout=10}
                [ordered]@{type='command'; command='foreign'; timeout=10}
            )
        }
        $settings = Join-Path $homePath 'settings.json'
        [IO.File]::WriteAllText($settings, (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{hooks=[ordered]@{SessionStart=@($mixed)}})))
        $hash = (Get-FileHash $settings).Hash
        { & $installer -ClaudeHome $homePath -WhatIf } | Should -Throw '*mixes*'
        (Get-FileHash $settings).Hash | Should -Be $hash
    }

    It 'installs beside other groups, keeps their order, and is idempotent on the controller' -Skip:(-not $onController) {
        $package = Join-Path $env:MACHINE_CODE_ROOT 'AI4000/skills/Ai-Skills/codex-skills/local-hooks/devhome-lifecycle'
        $null = [IO.Directory]::CreateDirectory((Join-Path $package 'hooks'))
        Copy-Item -LiteralPath $installer -Destination $package
        Copy-Item -LiteralPath $hook -Destination (Join-Path $package 'hooks')
        $null = git init -q -b main $package
        git -C $package config user.name 'Fixture'
        git -C $package config user.email 'fixture@example.invalid'
        git -C $package config core.autocrlf false
        git -C $package add -A
        git -C $package commit -qm fixture
        $fixtureInstaller = Join-Path $package 'Install-DevHomeClaudeIdentityHook.ps1'

        $stop = [ordered]@{hooks=@([ordered]@{type='command'; command='stop.ps1'; timeout=5})}
        $stale = [ordered]@{
            matcher = 'startup'
            hooks = @([ordered]@{type='command'; timeout=99
                command=(Get-HookCommand (Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude'))})
        }
        # The same script name below another folder belongs to someone else.
        $lookalike = [ordered]@{
            matcher = 'startup'
            hooks = @([ordered]@{type='command'; command='pwsh -File "old/Invoke-ClaudeSessionIdentity.ps1"'; timeout=99})
        }
        $homePath = New-FixtureHome 'main' (ConvertTo-Json -Depth 10 -InputObject ([ordered]@{
            model = 'fixture-model'
            hooks = [ordered]@{SessionStart=@($stale, $handoffGroup, $lookalike); Stop=@($stop)}
        }))
        $installed = & $fixtureInstaller -ClaudeHome $homePath -Confirm:$false
        $installed.Status | Should -Be 'INSTALLED'
        (Test-Path -LiteralPath (Join-Path $installed.Backup 'settings.json')) | Should -BeTrue

        $after = Get-Content -LiteralPath (Join-Path $homePath 'settings.json') -Raw | ConvertFrom-Json -AsHashtable
        $after.model | Should -Be 'fixture-model'
        (ConvertTo-Json -InputObject $after.hooks.Stop -Compress -Depth 10) | Should -Be (ConvertTo-Json -InputObject @($stop) -Compress -Depth 10)
        @($after.hooks.SessionStart).Count | Should -Be 3
        $after.hooks.SessionStart[0].matcher | Should -Be 'startup|resume|clear|compact'
        $after.hooks.SessionStart[0].hooks[0].command | Should -BeExactly (Get-HookCommand $homePath)
        $after.hooks.SessionStart[0].hooks[0].timeout | Should -Be 10
        (ConvertTo-Json -InputObject $after.hooks.SessionStart[1] -Compress -Depth 10) | Should -Be (ConvertTo-Json -InputObject $handoffGroup -Compress -Depth 10)
        (ConvertTo-Json -InputObject $after.hooks.SessionStart[2] -Compress -Depth 10) | Should -Be (ConvertTo-Json -InputObject $lookalike -Compress -Depth 10)
        (Get-FileHash (Join-Path $homePath 'hooks/Invoke-ClaudeSessionIdentity.ps1')).Hash | Should -Be (Get-FileHash $hook).Hash

        (& $fixtureInstaller -ClaudeHome $homePath -Confirm:$false).Status | Should -Be 'CURRENT'
    }

    It 'prints the controller identity from the installed verifier' -Skip:(-not $onController) {
        $lines = @(& pwsh -NoLogo -NoProfile -NonInteractive -File $hook 2>&1)
        $LASTEXITCODE | Should -Be 0
        $lines.Count | Should -Be 1 -Because ($lines -join ' | ')
        $lines[0] | Should -BeLike 'Machine identity VERIFIED: DevMesh snd-desk, Windows name *, instance *'
    }

    It 'refuses a home outside the enrolled account homes' {
        $other = Join-Path $env:MACHINE_CODE_ROOT 'elsewhere'
        $null = [IO.Directory]::CreateDirectory($other)
        [IO.File]::WriteAllText((Join-Path $other 'settings.json'), '{}')
        { & $installer -ClaudeHome $other -Check } | Should -Throw '*outside the enrolled*'
    }
}
