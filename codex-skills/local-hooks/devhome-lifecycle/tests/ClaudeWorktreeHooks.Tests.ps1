Describe 'Claude native worktree lifecycle' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:hook = Join-Path $package 'hooks/Invoke-ClaudeShelfWorktree.ps1'
        $script:installer = Join-Path $package 'Install-DevHomeClaudeWorktreeHooks.ps1'
        $script:originalRoot = $env:MACHINE_CODE_ROOT
        $script:project = 'claude-hook-fixture-' + [guid]::NewGuid().ToString('N')
        $script:repo = Join-Path $TestDrive $project
        $null = git init -q -b main $repo
        git -C $repo config user.name 'Fixture'
        git -C $repo config user.email 'fixture@example.invalid'
        'ignored-local.txt' | Set-Content -LiteralPath (Join-Path $repo '.gitignore')
        git -C $repo add .gitignore
        git -C $repo commit -qm initial
        if (!$env:MACHINE_CODE_ROOT) {
            # Portable CI has no enrolled controller or DevHome adapter.
            $env:MACHINE_CODE_ROOT = Join-Path $TestDrive 'machine'
            $scripts = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/shell/powershell/scripts'
            $null = [IO.Directory]::CreateDirectory($scripts)
            @'
$ErrorActionPreference = 'Stop'
$request = [Console]::In.ReadToEnd() | ConvertFrom-Json
$name = 'claude-' + $request.name + '-20000101'
$shelf = Join-Path $env:MACHINE_CODE_ROOT ('DevHome/worktrees/' + [IO.Path]::GetFileName($request.cwd))
$path = Join-Path $shelf $name
git -C $request.cwd worktree add -q -b "wt/$name" $path
if ($LASTEXITCODE) { exit $LASTEXITCODE }
[Console]::Out.WriteLine($path)
'@ | Set-Content -LiteralPath (Join-Path $scripts 'Invoke-ClaudeWorktreeCreate.ps1')
        }
        $script:shelf = Join-Path $env:MACHINE_CODE_ROOT ("DevHome/worktrees/" + $project)
        function Invoke-FixtureHook([string]$HookEvent, [string]$Session, [string]$Path) {
            $inputJson = @{hook_event_name=$HookEvent; session_id=$Session; cwd=$repo; name='probe'; worktree_path=$Path} | ConvertTo-Json -Compress
            $messages = @($inputJson | & pwsh -NoLogo -NoProfile -NonInteractive -File $hook 2>&1)
            [pscustomobject]@{Code=$LASTEXITCODE; Output=$messages}
        }
    }

    It 'creates one native path, retains foreign or changed work, and removes only the unchanged owned checkout' {
        $created = Invoke-FixtureHook WorktreeCreate owner ''
        $created.Code | Should -Be 0 -Because ($created.Output -join ' ')
        $created.Output.Count | Should -Be 1
        $script:lane = [string]$created.Output[0]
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
        $removed = Invoke-FixtureHook WorktreeRemove owner $lane
        $removed.Code | Should -Be 0 -Because ($removed.Output -join ' ')
        (Test-Path -LiteralPath $lane) | Should -BeFalse
        @(git -C $repo branch --list $branch).Count | Should -Be 0
        (Test-Path -LiteralPath $foreign) | Should -BeTrue
    }

    It 'refuses a competing creator and preserves unrelated settings during preview' {
        $oldRoot = $env:MACHINE_CODE_ROOT
        try {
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

    AfterAll {
        # Only remove registrations in this unique disposable repository and project shelf.
        foreach ($record in @(git -C $repo -c core.quotepath=false worktree list --porcelain)) {
            if (!$record.StartsWith('worktree ')) { continue }
            $path = [IO.Path]::GetFullPath($record.Substring(9))
            if ([IO.Path]::GetDirectoryName($path) -eq $shelf) { git -C $repo worktree remove -- $path }
        }
        if ([IO.Directory]::Exists($shelf)) { [IO.Directory]::Delete($shelf, $false) }
        $env:MACHINE_CODE_ROOT = $originalRoot
    }
}
