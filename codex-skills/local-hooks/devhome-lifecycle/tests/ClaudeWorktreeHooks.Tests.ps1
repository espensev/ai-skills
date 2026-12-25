BeforeDiscovery {
    $verifier = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'common_dev/v2/Test-LocalMachineIdentity.ps1'
    $script:onController = $false
    if (Test-Path -LiteralPath $verifier -PathType Leaf) {
        $identity = @(& $verifier)
        $script:onController = $identity.Count -eq 1 -and $identity[0].status -ceq 'VERIFIED' -and $identity[0].machineId -ceq 'snd-desk'
    }
}

Describe 'Claude native worktree lifecycle' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:hook = Join-Path $package 'hooks/Invoke-ClaudeShelfWorktree.ps1'
        $script:installer = Join-Path $package 'Install-DevHomeClaudeWorktreeHooks.ps1'
        $script:originalRoot = $env:MACHINE_CODE_ROOT
        $script:originalTools = $env:MACHINE_TOOLS_ROOT
        $script:project = 'claude-hook-fixture-' + [guid]::NewGuid().ToString('N')
        $script:repo = Join-Path $TestDrive $project
        $null = git init -q -b main $repo
        git -C $repo config user.name 'Fixture'
        git -C $repo config user.email 'fixture@example.invalid'
        'ignored-local.txt' | Set-Content -LiteralPath (Join-Path $repo '.gitignore')
        git -C $repo add .gitignore
        git -C $repo commit -qm initial
        if (!$env:MACHINE_CODE_ROOT) {
            $env:MACHINE_CODE_ROOT = Join-Path $TestDrive 'machine'
        }
        $script:shelf = Join-Path $env:MACHINE_CODE_ROOT ("DevHome/worktrees/" + $project)
        $script:relative = 'shell\powershell\scripts\Invoke-ClaudeWorktreeCreate.ps1'
        function New-FixtureRelease([string]$Body) {
            $env:MACHINE_TOOLS_ROOT = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $commit = 'a' * 40
            $release = Join-Path $env:MACHINE_TOOLS_ROOT "SevLocal/Apps/DevHome/runtime/$commit"
            $script:manifest = Join-Path $env:MACHINE_TOOLS_ROOT 'SevLocal/Data/DevHome/install-manifest.json'
            $script:adapter = Join-Path $release $relative
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($manifest))
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($adapter))
            [IO.File]::WriteAllText($adapter, $Body)
            $script:receipt = @{
                artifact='devhome-shell-runtime'; schemaVersion=1; commit=$commit; releaseRoot=$release
                files=@(
                    @{path=$relative; sha256=(Get-FileHash -LiteralPath $adapter).Hash}
                    @{path='shell\powershell\bootstrap\Enter-DevHomeRuntime.ps1'; sha256='A'*64}
                )
            }
            $script:pointerPath = Join-Path (Split-Path $manifest) 'active-runtime.json'
            $script:pointer = @{
                artifact='devhome-shell-active-runtime'; schemaVersion=1; commit=$commit
                releaseRoot=$release; manifestPath=$manifest; enterRuntimeSha256='A'*64
            }
            Save-FixtureRelease
        }
        function Save-FixtureRelease {
            ConvertTo-Json -InputObject $receipt -Depth 6 | Set-Content -LiteralPath $manifest
            ConvertTo-Json -InputObject $pointer -Depth 6 | Set-Content -LiteralPath $pointerPath
        }
        $script:createBody = @'
$ErrorActionPreference = 'Stop'
$request = [Console]::In.ReadToEnd() | ConvertFrom-Json
$name = 'claude-' + $request.name + '-20000101'
$shelf = Join-Path $env:MACHINE_CODE_ROOT ('DevHome/worktrees/' + [IO.Path]::GetFileName($request.cwd))
$path = Join-Path $shelf $name
git -C $request.cwd worktree add -q -b "wt/$name" $path
if ($LASTEXITCODE) { exit $LASTEXITCODE }
[Console]::Out.WriteLine($path)
'@
        function Invoke-FixtureHook([string]$HookEvent, [string]$Session, [string]$Path) {
            $inputJson = @{hook_event_name=$HookEvent; session_id=$Session; cwd=$repo; name='probe'; worktree_path=$Path} | ConvertTo-Json -Compress
            $messages = @($inputJson | & pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $hook 2>&1)
            [pscustomobject]@{Code=$LASTEXITCODE; Output=$messages}
        }

        function Invoke-RegisteredFixture([string]$Command, [string]$Event, [string]$Lane) {
            # Only replay the exact fixture commands asserted by the caller.
            $parts = $Command.Split('"')
            $arguments = @($parts[0].Trim().Split(' ') | Select-Object -Skip 1) + @($parts[1])
            if ($parts[2]) { $arguments += $parts[2].Trim().Split(' ') }
            if ($Event -eq 'Stop') {
                $projects = Join-Path $TestDrive 'remember/projects'
                $null = [IO.Directory]::CreateDirectory($projects)
                $arguments += @('-RememberProjectsRoot', $projects)
            }
            $inputJson = @{
                hook_event_name=$Event; session_id='owner'; cwd=$repo; name='probe'; worktree_path=$Lane
                background_tasks=@(@{id='fixture'})
            } | ConvertTo-Json -Compress
            $output = @($inputJson | & pwsh @arguments 2>&1)
            $LASTEXITCODE | Should -Be 0 -Because ($output -join ' ')
            $output
        }
    }

    Context 'installed dispatch' {
        BeforeEach {
            $script:previousRoot = $env:MACHINE_CODE_ROOT
            $env:MACHINE_CODE_ROOT = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $checkout = Join-Path $env:MACHINE_CODE_ROOT "DevHome/$relative"
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($checkout))
            $script:trace = Join-Path $env:MACHINE_CODE_ROOT 'called'
            [IO.File]::WriteAllText($checkout, '"checkout" | Add-Content (Join-Path $env:MACHINE_CODE_ROOT called)')
            $script:recordCall = '"installed" | Add-Content (Join-Path $env:MACHINE_CODE_ROOT called); '
        }
        AfterEach { $env:MACHINE_CODE_ROOT = $previousRoot }

        It 'uses only the installed adapter when both exist, even when it fails (<_>)' -ForEach 'matching pointer', 'no pointer' {
            New-FixtureRelease ($recordCall + 'Write-Output $env:MACHINE_CODE_ROOT; exit 9')
            if ($_ -eq 'no pointer') { [IO.File]::Delete($pointerPath) }
            $result = Invoke-FixtureHook WorktreeCreate owner ''
            @(Get-Content -LiteralPath $trace) -join ',' | Should -BeExactly 'installed'
            $result.Code | Should -Not -Be 0
            ($result.Output -join ' ') | Should -Match 'DevHome worktree creation failed'
        }

        It 'refuses <_> without invoking either adapter' -ForEach @(
            'missing manifest', 'wrong artifact', 'wrong schema', 'unpinned release', 'mismatched release',
            'absent adapter', 'tampered adapter', 'duplicate adapter', 'redirected release',
            'pointer artifact', 'pointer schemaVersion', 'pointer commit', 'pointer releaseRoot',
            'pointer manifestPath', 'pointer enterRuntimeSha256', 'pointer array'
        ) {
            $case = $_
            New-FixtureRelease $recordCall
            switch ($case) {
                'wrong artifact' { $receipt.artifact = 'other' }
                'wrong schema' { $receipt.schemaVersion = 2 }
                'unpinned release' {
                    # Every path agrees, but no commit pins the folder.
                    $named = Join-Path (Split-Path $receipt.releaseRoot) 'current'
                    [IO.Directory]::Move($receipt.releaseRoot, $named)
                    foreach ($record in $receipt, $pointer) { $record.commit = 'current'; $record.releaseRoot = $named }
                }
                'mismatched release' { $receipt.releaseRoot = Join-Path $env:MACHINE_CODE_ROOT 'DevHome' }
                'absent adapter' { [IO.File]::Delete($adapter) }
                'tampered adapter' { [IO.File]::AppendAllText($adapter, '# drift') }
                'duplicate adapter' { $receipt.files += $receipt.files[0] }
                'pointer array' { $script:pointer = @($pointer) }
                { $_ -like 'pointer *' -and $_ -ne 'pointer array' } {
                    $field = $case.Split(' ')[1]
                    $pointer[$field] = $(if ($field -eq 'schemaVersion') { 2 } else { "$($pointer[$field]).other" })
                }
                'redirected release' {
                    $other = Join-Path $env:MACHINE_TOOLS_ROOT 'other'
                    [IO.Directory]::Move($receipt.releaseRoot, $other)
                    $null = New-Item -ItemType $(if ($IsWindows) {'Junction'} else {'SymbolicLink'}) -Path $receipt.releaseRoot -Target $other
                }
            }
            Save-FixtureRelease
            if ($case -eq 'missing manifest') {
                [IO.File]::Delete($manifest)
                Test-Path -LiteralPath $manifest | Should -BeFalse
            }
            (Invoke-FixtureHook WorktreeCreate owner '').Code | Should -Not -Be 0
            Test-Path -LiteralPath $trace | Should -BeFalse
        }

        It 'rejects <Case> adapter output' -ForEach @(
            @{Case='empty'; Body='exit 0'; Reason='DevHome worktree creation failed'}
            @{Case='multiple'; Body='"a"; "b"'; Reason='DevHome worktree creation failed'}
            @{Case='relative'; Body='"relative"'; Reason='Expected an absolute path'}
            @{Case='outside'; Body='$env:MACHINE_CODE_ROOT'; Reason='outside its project shelf'}
        ) {
            New-FixtureRelease ($recordCall + $Body)
            $result = Invoke-FixtureHook WorktreeCreate owner ''
            $result.Code | Should -Not -Be 0
            ($result.Output -join ' ') | Should -Match $Reason
            Get-Content -LiteralPath $trace | Should -BeExactly installed
        }
    }

    It 'creates one native path, retains foreign or changed work, and removes only the unchanged owned checkout' {
        New-FixtureRelease $createBody
        $created = Invoke-FixtureHook WorktreeCreate owner ''
        $created.Code | Should -Be 0 -Because ($created.Output -join ' ')
        $created.Output.Count | Should -Be 1
        $script:lane = [string]$created.Output[0]
        [IO.Path]::GetFileName($lane) | Should -BeExactly 'claude-probe-20000101'
        [IO.Path]::GetDirectoryName($lane) | Should -Be $shelf
        $foreign = Join-Path $shelf 'foreign'
        git -C $repo worktree add -q --detach $foreign HEAD
        (Invoke-FixtureHook WorktreeRemove owner $foreign).Code | Should -Not -Be 0
        (Invoke-FixtureHook WorktreeRemove owner $repo).Code | Should -Not -Be 0
        (Invoke-FixtureHook WorktreeRemove other $lane).Code | Should -Not -Be 0
        foreach ($name in 'untracked.txt','ignored-local.txt') {
            $file = Join-Path $lane $name
            'retain' | Set-Content -LiteralPath $file
            (Invoke-FixtureHook WorktreeRemove owner $lane).Code | Should -Not -Be 0
            [IO.File]::ReadAllText($file).Trim() | Should -Be 'retain'
            [IO.File]::Delete($file)
        }
        $branch = git -C $lane branch --show-current
        git -C $lane update-index --assume-unchanged .gitignore
        (Invoke-FixtureHook WorktreeRemove owner $lane).Code | Should -Not -Be 0
        git -C $lane update-index --no-assume-unchanged .gitignore
        git -C $repo worktree lock $lane
        (Invoke-FixtureHook WorktreeRemove owner $lane).Code | Should -Not -Be 0
        git -C $repo worktree unlock $lane
        $start = git -C $lane rev-parse HEAD
        git -C $lane commit --allow-empty -qm 'fixture unique commit'
        (Invoke-FixtureHook WorktreeRemove owner $lane).Code | Should -Not -Be 0
        # Restore the deliberately empty test commit without discarding any file.
        git -C $lane reset --soft $start
        # An outage must not strand an already verified, owned checkout.
        [IO.File]::Delete($manifest)
        $removed = Invoke-FixtureHook WorktreeRemove owner $lane
        $removed.Code | Should -Be 0 -Because ($removed.Output -join ' ')
        (Test-Path -LiteralPath $lane) | Should -BeFalse
        @(git -C $repo branch --list $branch).Count | Should -Be 0
        (Test-Path -LiteralPath $foreign) | Should -BeTrue
    }

    It 'creates and removes a checkout through the release installed on the controller' -Skip:(-not $onController) {
        $env:MACHINE_TOOLS_ROOT = $originalTools
        $created = Invoke-FixtureHook WorktreeCreate owner ''
        $created.Code | Should -Be 0 -Because ($created.Output -join ' ')
        $created.Output.Count | Should -Be 1
        $installed = [string]$created.Output[0]
        [IO.Path]::GetDirectoryName($installed) | Should -Be $shelf
        [IO.Path]::GetFileName($installed) | Should -Match '^claude-probe-\d{8}$'
        $removed = Invoke-FixtureHook WorktreeRemove owner $installed
        $removed.Code | Should -Be 0 -Because ($removed.Output -join ' ')
        Test-Path -LiteralPath $installed | Should -BeFalse
        @(git -C $repo branch --list "wt/$([IO.Path]::GetFileName($installed))").Count | Should -Be 0
    }

    It 'refuses a competing creator and preserves unrelated settings during preview' {
        $oldRoot = $env:MACHINE_CODE_ROOT
        try {
            New-FixtureRelease 'exit 1'
            $env:MACHINE_CODE_ROOT = Join-Path $TestDrive 'settings-fixture'
            $homePath = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude-accounts/alt'
            $null = [IO.Directory]::CreateDirectory($homePath)
            $settings = Join-Path $homePath 'settings.json'
            [IO.File]::WriteAllText($settings,'{"statusLine":{"type":"command","command":"other"},"hooks":{"Stop":[]}}')
            $hash = (Get-FileHash $settings).Hash
            & $installer -ClaudeHome $homePath -WhatIf
            (Get-FileHash $settings).Hash | Should -Be $hash
            { & $installer -ClaudeHome $homePath -Check } | Should -Throw '*differ*'
            [IO.File]::WriteAllText($settings,'{"hooks":{"WorktreeCreate":[{"hooks":[{"type":"command","command":"foreign"}]}]}}')
            $hash = (Get-FileHash $settings).Hash
            { & $installer -ClaudeHome $homePath -WhatIf } | Should -Throw '*foreign*'
            (Get-FileHash $settings).Hash | Should -Be $hash
        } finally { $env:MACHINE_CODE_ROOT = $oldRoot }
    }

    It 'repairs four isolated homes, rechecks the actual targets and rolls back in reverse order' -Skip:(-not $onController) {
        $oldRoot = $env:MACHINE_CODE_ROOT
        try {
            $env:MACHINE_CODE_ROOT = Join-Path $TestDrive 'four homes'
            New-FixtureRelease $createBody
            $report = Join-Path (Split-Path $adapter) 'Test-HandoffNote.ps1'
            [IO.File]::WriteAllText($report, 'param([switch]$Summary) if ($Summary) { "checked" }')
            $source = Join-Path $env:MACHINE_CODE_ROOT 'AI4000/skills/Ai-Skills/codex-skills/local-hooks/devhome-lifecycle'
            $null = [IO.Directory]::CreateDirectory("$source/hooks")
            $scripts = [ordered]@{
                WorktreeHooks='Invoke-ClaudeShelfWorktree.ps1'
                IdentityHook='Invoke-ClaudeSessionIdentity.ps1'
                SessionHandoffHook='Invoke-ClaudeSessionHandoff.ps1'
                HandoffRelay='Invoke-HandoffRelay.ps1'
            }
            foreach ($key in $scripts.Keys) {
                Copy-Item -LiteralPath "$package/Install-DevHomeClaude$key.ps1" -Destination $source
                Copy-Item -LiteralPath "$package/hooks/$($scripts[$key])" -Destination "$source/hooks"
            }
            git init -q -b main $source
            git -C $source config core.autocrlf false
            git -C $source add -A
            git -C $source -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
            $LASTEXITCODE | Should -Be 0

            $mainHome = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude'
            $undo = [Collections.Generic.Stack[object]]::new()
            $before = @{}
            foreach ($account in 'main','alt','account3','account4') {
                $root = if ($account -eq 'main') { $mainHome } else {
                    Join-Path $env:MACHINE_CODE_ROOT "DevHome/state/claude-accounts/$account"
                }
                $null = [IO.Directory]::CreateDirectory("$root/hooks")
                $settings = Join-Path $root 'settings.json'
                $foreign = @{hooks=@(@{type='command'; command='other'})}
                $lookalike = 'pwsh -File "../foreign/Invoke-ClaudeSessionIdentity.ps1"'
                $groups = @{Stop=@($foreign); SessionStart=@($foreign,@{hooks=@(@{type='command'; command=$lookalike})})}
                if ($account -eq 'alt') {
                    # Reproduce five main commands despite existing local files.
                    $groups = (Get-Content -Raw -LiteralPath "$mainHome/settings.json" | ConvertFrom-Json -AsHashtable).hooks
                    $legacy = $groups.SessionStart[-1].hooks[0].command.Replace(' -Summary','')
                    $groups.SessionStart += @{hooks=@(@{type='command'; command=$legacy})}
                    $groups.WorktreeCreate += $groups.WorktreeCreate[0]
                }
                # An installer that parses and rewrites these must return every one unchanged.
                $unrelated = [ordered]@{
                    model=$account; permissions=[ordered]@{allow=@('Read'); deny=@()}
                    env=[ordered]@{EMPTY=''; NOTE="<$([char]0xF8)> & 'q'"}; seen='2000-01-01T00:00:00+05:00'; ratio=1.0; none=$null
                }
                ($unrelated + @{hooks=$groups}) | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $settings
                $before[$settings] = (Get-FileHash -LiteralPath $settings).Hash
                foreach ($key in $scripts.Keys) {
                    $file = Join-Path $root "hooks/$($scripts[$key])"
                    if ($account -in 'main','alt' -or $key -eq 'WorktreeHooks') {
                        [IO.File]::WriteAllText($file, "old $account $key")
                        $before[$file] = (Get-FileHash -LiteralPath $file).Hash
                    }
                    if ($key -eq 'HandoffRelay' -and $account -ne 'main') { continue }
                    $params = if ($key -eq 'HandoffRelay') {
                        @{TargetRoot=$root; AllowTestOnlyTargetRootOverride=$true}
                    } else { @{ClaudeHome=$root} }
                    $install = Join-Path $source "Install-DevHomeClaude$key.ps1"
                    $prior = (Get-FileHash -LiteralPath $settings).Hash
                    $result = & $install @params -Confirm:$false
                    $result.Status | Should -BeExactly 'INSTALLED'
                    $undo.Push(@{folder=$result.Backup; settings=$settings; prior=$prior; file=$file; relay=($key -eq 'HandoffRelay')})
                    (Get-FileHash -LiteralPath $file).Hash | Should -Be (Get-FileHash -LiteralPath "$package/hooks/$($scripts[$key])").Hash
                    (& $install @params -Check).Status | Should -BeExactly 'CURRENT'
                    $stamp = (Get-Item -LiteralPath $settings,$file).LastWriteTimeUtc
                    (& $install @params -Confirm:$false).Status | Should -BeIn 'CURRENT','UNCHANGED'
                    (Get-Item -LiteralPath $settings,$file).LastWriteTimeUtc | Should -Be $stamp
                }
                $after = Get-Content -Raw -LiteralPath $settings | ConvertFrom-Json -AsHashtable -DateKind String
                $kept = [ordered]@{}
                foreach ($key in $after.Keys) { if ($key -cne 'hooks') { $kept[$key] = $after[$key] } }
                ConvertTo-Json -InputObject $kept -Depth 12 | Should -BeExactly (ConvertTo-Json -InputObject $unrelated -Depth 12)
                $after.hooks.Stop[0].hooks[0].command | Should -BeExactly 'other'
                $after.hooks.SessionStart[0].hooks[0].command | Should -BeExactly 'other'
                $prefix = 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'
                $local = $prefix + $root.Replace('\','/') + '/hooks/'
                $worktree = $local + $scripts.WorktreeHooks + '"'
                @($after.hooks.WorktreeCreate.hooks.command) | Should -Be @($worktree)
                @($after.hooks.WorktreeRemove.hooks.command) | Should -Be @($worktree)
                @($after.hooks.SessionStart.hooks.command) | Should -Be @(
                    'other'
                    $lookalike
                    $local + $scripts.IdentityHook + '"'
                    $local + $scripts.SessionHandoffHook + '" -Summary'
                )
                @($after.hooks.SessionStart[2,3].matcher) | Should -Be @('startup|resume|clear|compact','startup|resume|clear')
                $stop = @('other')
                if ($account -in 'main','alt') {
                    $stop += $prefix + $mainHome.Replace('\','/') + '/hooks/Invoke-HandoffRelay.ps1" -Provider Claude'
                }
                @($after.hooks.Stop.hooks.command) | Should -Be $stop
                $fixtureRoot = $env:MACHINE_CODE_ROOT
                try {
                    # Only the disposable repo creates lanes on the actual machine shelf.
                    $env:MACHINE_CODE_ROOT = $oldRoot
                    $created = Invoke-RegisteredFixture $after.hooks.WorktreeCreate[0].hooks[0].command WorktreeCreate
                    $created | Should -Be (Join-Path $shelf 'claude-probe-20000101')
                    Invoke-RegisteredFixture $after.hooks.WorktreeRemove[0].hooks[0].command WorktreeRemove $created
                    Test-Path -LiteralPath $created | Should -BeFalse
                    Invoke-RegisteredFixture $after.hooks.SessionStart[2].hooks[0].command SessionStart |
                        Should -BeLike 'Machine identity VERIFIED: DevMesh snd-desk, Windows name *, instance *'
                    Invoke-RegisteredFixture $after.hooks.SessionStart[3].hooks[0].command SessionStart | Should -BeExactly 'checked'
                    if ($stop.Count -eq 2) {
                        Invoke-RegisteredFixture $after.hooks.Stop[1].hooks[0].command Stop | Should -BeExactly '{}'
                    }
                } finally { $env:MACHINE_CODE_ROOT = $fixtureRoot }
            }
            while ($undo.Count) {
                $step = $undo.Pop()
                $priorSettings = Join-Path $step.folder 'settings.json'
                if (Test-Path -LiteralPath $priorSettings) { [IO.File]::Copy($priorSettings, $step.settings, $true) }
                # Each step undoes its own change, so a rollback can also stop part way.
                (Get-FileHash -LiteralPath $step.settings).Hash | Should -BeExactly $step.prior
                $name = [IO.Path]::GetFileName($step.file)
                if ($step.relay) { $name = "hooks/$name" }
                if ($before.ContainsKey($step.file)) {
                    [IO.File]::Copy((Join-Path $step.folder $name), $step.file, $true)
                } else {
                    [IO.File]::Delete($step.file)
                    Test-Path -LiteralPath $step.file | Should -BeFalse
                }
            }
            foreach ($path in $before.Keys) { (Get-FileHash -LiteralPath $path).Hash | Should -BeExactly $before[$path] }
        } finally { $env:MACHINE_CODE_ROOT = $oldRoot }
    }

    AfterAll {
        # Only remove registrations in this unique disposable repository and project shelf.
        foreach ($record in @(git -C $repo -c core.quotepath=false worktree list --porcelain)) {
            if (!$record.StartsWith('worktree ')) { continue }
            $path = [IO.Path]::GetFullPath($record.Substring(9))
            if ([IO.Path]::GetDirectoryName($path) -eq $shelf) { git -C $repo worktree remove -- $path }
        }
        if ([IO.Directory]::Exists($shelf)) { [IO.Directory]::Delete($shelf, $false) }
        $env:MACHINE_CODE_ROOT = $originalRoot
        $env:MACHINE_TOOLS_ROOT = $originalTools
    }
}
