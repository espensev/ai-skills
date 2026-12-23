#Requires -Version 7.2
# Claude command hook. Its final stdout line on creation must be the checkout path.
[CmdletBinding()]
param([switch]$CheckRuntime)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Invoke-CheckoutGit([string]$Directory, [string[]]$Arguments) {
    $output = @(& git --no-optional-locks -C $Directory @Arguments)
    if ($LASTEXITCODE -ne 0) { throw "Cannot verify or update Git checkout ($($Arguments[0])). Worktree retained where possible." }
    return $output
}

function Get-PhysicalPath([string]$Path) {
    if (![IO.Path]::IsPathFullyQualified($Path)) { throw 'Expected an absolute path.' }
    $full = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path))
    for ($part = $full; $part; $part = [IO.Path]::GetDirectoryName($part)) {
        $item = Get-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing a redirected worktree path: $part"
        }
    }
    return $full
}

function Get-InstalledAdapter {
    # Match DevHome's shell publisher and task runtime. Neither receipt gets
    # to supply an arbitrary script path. Only the pinned release can run.
    $tools = Get-PhysicalPath $env:MACHINE_TOOLS_ROOT
    $data = Join-Path $tools 'SevLocal/Data/DevHome'
    $path = Get-PhysicalPath (Join-Path $data 'install-manifest.json')
    $manifest = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($path)) -AsHashtable -NoEnumerate
    if ($manifest -isnot [Collections.IDictionary] -or
        $manifest.artifact -isnot [string] -or $manifest.artifact -cne 'devhome-shell-runtime' -or
        $manifest.schemaVersion -isnot [long] -or $manifest.schemaVersion -ne 1 -or
        $manifest.commit -isnot [string] -or $manifest.commit -cnotmatch '\A[a-f0-9]{40}\z' -or
        $manifest.files -isnot [array]) { throw 'Invalid DevHome runtime manifest.' }
    $release = Get-PhysicalPath (Join-Path $tools "SevLocal/Apps/DevHome/runtime/$($manifest.commit)")
    if ($manifest.releaseRoot -isnot [string] -or $manifest.releaseRoot -ine $release) {
        throw 'DevHome releaseRoot does not match the installed commit.'
    }
    $relative = 'shell/powershell/scripts/Invoke-ClaudeWorktreeCreate.ps1'
    $adapter = Get-PhysicalPath (Join-Path $release $relative)
    $entries = @($manifest.files | Where-Object { $_.path.Replace('\','/') -ieq $relative })
    if ($entries.Count -ne 1 -or $entries[0].sha256 -isnot [string] -or
        (Get-FileHash -LiteralPath $adapter -Algorithm SHA256).Hash -cne $entries[0].sha256) {
        throw 'DevHome worktree adapter integrity check failed.'
    }
    # Publish-DevHomeShellRuntime -Mode Validate checks the pointer when present.
    $pointerPath = Get-PhysicalPath (Join-Path $data 'active-runtime.json')
    if (Test-Path -LiteralPath $pointerPath) {
        $active = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pointerPath)) -AsHashtable -NoEnumerate
        $bootstrap = @($manifest.files | Where-Object {
            $_.path.Replace('\','/') -ieq 'shell/powershell/bootstrap/Enter-DevHomeRuntime.ps1'
        })
        if ($active -isnot [Collections.IDictionary] -or $active.artifact -isnot [string] -or
            $active.artifact -cne 'devhome-shell-active-runtime' -or
            $active.schemaVersion -isnot [long] -or $active.schemaVersion -ne 1 -or
            $active.commit -isnot [string] -or $active.commit -cne $manifest.commit -or
            $active.releaseRoot -isnot [string] -or $active.releaseRoot -ine $release -or
            $active.manifestPath -isnot [string] -or $active.manifestPath -ine $path -or
            $bootstrap.Count -ne 1 -or $active.enterRuntimeSha256 -isnot [string] -or
            $active.enterRuntimeSha256 -cne $bootstrap[0].sha256) {
            throw 'Active runtime pointer disagrees with the installed DevHome manifest.'
        }
    }
    return $adapter
}

function Get-CheckoutRegistration([string]$Directory) {
    $records = (Invoke-CheckoutGit $Directory @('worktree','list','--porcelain','-z')) -split "\0\0"
    foreach ($record in $records) {
        if (!$record) { continue }
        $first = ($record -split "\0", 2)[0]
        if (!$first.StartsWith('worktree ')) { throw 'Invalid Git worktree registration.' }
        [IO.Path]::GetFullPath($first.Substring(9))
    }
}

function Get-ProjectShelf([string]$Main) {
    $project = [IO.Path]::GetFileName($Main)
    if ($project -eq 'work') { $project = [IO.Path]::GetFileName([IO.Path]::GetDirectoryName($Main)) }
    Get-PhysicalPath (Join-Path $env:MACHINE_CODE_ROOT "DevHome/worktrees/$project")
}

function Get-AdminDirectory([string]$Lane, [string]$Main) {
    $gitdir = Get-PhysicalPath (Invoke-CheckoutGit $Lane @('rev-parse','--absolute-git-dir'))
    $common = Get-PhysicalPath (Invoke-CheckoutGit $Main @('rev-parse','--path-format=absolute','--git-common-dir'))
    if ([IO.Path]::GetDirectoryName($gitdir) -ne (Join-Path $common 'worktrees') -or
        (Get-PhysicalPath ([IO.File]::ReadAllText((Join-Path $gitdir 'gitdir')).Trim())) -ne (Join-Path $Lane '.git')) {
        throw 'Git administrative directory does not belong to this linked worktree.'
    }
    return $gitdir
}

if ($CheckRuntime) { return Get-InstalledAdapter }
$raw = [Console]::In.ReadToEnd()
$request = $raw | ConvertFrom-Json -AsHashtable
if ([string]::IsNullOrWhiteSpace($request.session_id)) { throw 'A Claude session ID is required.' }
$null = Get-PhysicalPath $env:MACHINE_CODE_ROOT
$markerFile = 'devhome-claude-worktree.json'
switch ($request.hook_event_name) {
    'WorktreeCreate' {
        $main = @(Get-CheckoutRegistration $request.cwd)[0]
        $projectShelf = Get-ProjectShelf $main
        $adapter = Get-InstalledAdapter
        $output = @($raw | & (Join-Path $PSHOME 'pwsh') -NoLogo -NoProfile -NonInteractive -File $adapter)
        if ($LASTEXITCODE -ne 0 -or $output.Count -ne 1) { throw 'DevHome worktree creation failed.' }
        $lane = Get-PhysicalPath $output[0]
        if ([IO.Path]::GetDirectoryName($lane) -ne $projectShelf) { throw 'Created worktree is outside its project shelf.' }
        $gitdir = Get-AdminDirectory $lane $main
        $marker = [ordered]@{
            session = $request.session_id
            path = $lane
            main = $main
            branch = Invoke-CheckoutGit $lane @('symbolic-ref','--short','HEAD')
            head = Invoke-CheckoutGit $lane @('rev-parse','HEAD')
        }
        $stream = [IO.File]::Open((Join-Path $gitdir $markerFile), 'CreateNew', 'Write', 'None')
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes(($marker | ConvertTo-Json -Compress))
            $stream.Write($bytes, 0, $bytes.Length)
        } finally { $stream.Dispose() }
        [Console]::Out.WriteLine($lane)
    }
    'WorktreeRemove' {
        $lane = Get-PhysicalPath $request.worktree_path
        $records = @(Get-CheckoutRegistration $lane)
        $main = $records[0]
        if ($lane -eq $main -or $lane -notin $records -or
            [IO.Path]::GetDirectoryName($lane) -ne (Get-ProjectShelf $main)) {
            throw 'Refusing to remove a checkout outside its registered project shelf.'
        }
        $gitdir = Get-AdminDirectory $lane $main
        $markerPath = Get-PhysicalPath (Join-Path $gitdir $markerFile)
        $marker = [IO.File]::ReadAllText($markerPath) | ConvertFrom-Json -AsHashtable
        $branch = Invoke-CheckoutGit $lane @('symbolic-ref','--short','HEAD')
        $head = Invoke-CheckoutGit $lane @('rev-parse','HEAD')
        if ($marker.session -cne $request.session_id -or $marker.path -ne $lane -or
            $marker.main -ne $main -or $marker.branch -cne $branch -or $branch -cne ('wt/' + [IO.Path]::GetFileName($lane)) -or
            $marker.head -cne $head) { throw 'Worktree owner, path, branch or starting commit changed. Worktree retained.' }
        # Normal status can hide working file changes marked skip-worktree or assume-unchanged.
        $hidden = Invoke-CheckoutGit $lane @('ls-files','-v') | Where-Object { $_ -cmatch '^[a-zS] ' } | Select-Object -First 1
        if ($hidden) { throw 'Git index flags can conceal changes. Worktree retained.' }
        $status = @(Invoke-CheckoutGit $lane @('status','--porcelain=v1','--untracked-files=all','--ignored','--ignore-submodules=none'))
        if ($status.Count) { throw 'Worktree contains changes, untracked files or ignored files. Worktree retained.' }
        Invoke-CheckoutGit $main @('worktree','remove','--',$lane) | Out-Null
        # Ordinary Git branch deletion verifies reachability and refuses branches in use.
        & git --no-optional-locks -C $main branch -d -- $branch 1>$null
        if ($LASTEXITCODE -ne 0) { [Console]::Error.WriteLine("Worktree removed. Git retained branch $branch.") }
        exit 0
    }
    default { throw 'Expected a Claude worktree lifecycle event.' }
}
