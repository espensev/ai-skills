#Requires -Version 7.2
# Claude SessionStart handoff wrapper that resolves Test-HandoffNote.ps1 from the installed DevHome runtime.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-PhysicalPath([string]$Path) {
    if (![IO.Path]::IsPathFullyQualified($Path)) { throw 'Expected an absolute path.' }
    $full = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path))
    for ($part = $full; $part; $part = [IO.Path]::GetDirectoryName($part)) {
        $item = Get-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing a redirected runtime path: $part"
        }
    }
    return $full
}

if ([string]::IsNullOrWhiteSpace($env:MACHINE_TOOLS_ROOT)) {
    throw 'MACHINE_TOOLS_ROOT is required to resolve the installed DevHome runtime.'
}
$toolsRoot = Get-PhysicalPath $env:MACHINE_TOOLS_ROOT
$manifestPath = Get-PhysicalPath (Join-Path $toolsRoot 'SevLocal/Data/DevHome/install-manifest.json')
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "DevHome shell runtime install manifest not found: $manifestPath"
}
$manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json -AsHashtable
if ([string]$manifest.artifact -cne 'devhome-shell-runtime' -or [string]$manifest.commit -cnotmatch '^[a-f0-9]{40}$') {
    throw 'Invalid DevHome shell runtime install manifest.'
}
$releaseRoot = Get-PhysicalPath (Join-Path $toolsRoot ("SevLocal/Apps/DevHome/runtime/$($manifest.commit)"))
if ([string]::IsNullOrWhiteSpace([string]$manifest.releaseRoot) -or (Get-PhysicalPath ([string]$manifest.releaseRoot)) -ne $releaseRoot) {
    throw 'DevHome install manifest releaseRoot does not match installed runtime path.'
}
$target = Get-PhysicalPath (Join-Path $releaseRoot 'shell/powershell/scripts/Test-HandoffNote.ps1')
if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
    throw "Installed DevHome handoff script missing: $target"
}
# A stale claim can leave Git's failure in LASTEXITCODE after a normal return.
# Isolate the verifier so only its own process status reaches Claude.
& (Join-Path $PSHOME 'pwsh') -NoLogo -NoProfile -NonInteractive -File $target @args
exit $LASTEXITCODE
