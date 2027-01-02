<#
.SYNOPSIS
    Projects the ZCode agent definitions into the agents directory of a ZCode home.
    On DevHome that is %MACHINE_CODE_ROOT%DevHome\state\zcode\agents, reached from
    the user profile through the .zcode junction; elsewhere ~\.zcode\agents.

.DESCRIPTION
    The source is zcode-skills\agent-definitions\*.md; README.md is excluded.

    Check mode (default) compares every source file against the target and
    reports drift (missing, changed). A file in the target that the source
    does not hold is listed as unmanaged and left alone. Exits 1 when drifted,
    0 when in sync. -Apply copies every source file over the target and
    removes nothing, so a worker created in the ZCode settings survives. Line
    endings do not count as a difference; capitalization does.

    Before either mode it refuses: a source file whose frontmatter name is
    not its file name or that has no description, an unsafe worker name, a
    target that resolves inside the source, and a target that is a file or a
    reparse point.

.PARAMETER SourceRoot
    The folder that holds the agent Markdown files. Defaults to the
    repository's zcode-skills\agent-definitions.

.PARAMETER TargetAgentsRoot
    The projected agents directory, not its parent. Defaults to the ZCode
    home's agents directory.

.PARAMETER Apply
    Copy the source files over the target. Without it, check only.

.EXAMPLE
    pwsh scripts/Sync-ZCodeAgents.ps1              # check, exit 1 on drift
    pwsh scripts/Sync-ZCodeAgents.ps1 -Apply       # project
#>
[CmdletBinding()]
param (
    [Parameter(Mandatory=$false)]
    [string]$SourceRoot,

    [Parameter(Mandatory=$false)]
    [string]$TargetAgentsRoot,

    [Parameter(Mandatory=$false)]
    [switch]$Apply
)

$ErrorActionPreference = "Stop"

$ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptRoot
if ([string]::IsNullOrWhiteSpace($SourceRoot)) {
    $SourceRoot = Join-Path $RepoRoot "zcode-skills\agent-definitions"
}
$SourceRoot = [System.IO.Path]::GetFullPath($SourceRoot)
if (-not (Test-Path -LiteralPath $SourceRoot -PathType Container)) {
    throw "Source folder not found: $SourceRoot"
}

if ([string]::IsNullOrWhiteSpace($TargetAgentsRoot)) {
    $devHomeAgents = if ($env:MACHINE_CODE_ROOT) { Join-Path $env:MACHINE_CODE_ROOT "DevHome\state\zcode\agents" } else { $null }
    if ($devHomeAgents -and (Test-Path -LiteralPath $devHomeAgents -PathType Container)) {
        $TargetAgentsRoot = $devHomeAgents
    }
    else {
        $TargetAgentsRoot = Join-Path ([Environment]::GetFolderPath("UserProfile")) ".zcode\agents"
    }
}
$TargetAgentsRoot = [System.IO.Path]::GetFullPath($TargetAgentsRoot)

if ($TargetAgentsRoot -eq $SourceRoot -or $TargetAgentsRoot.StartsWith($SourceRoot + [System.IO.Path]::DirectorySeparatorChar)) {
    throw "Refusing target '$TargetAgentsRoot': it resolves inside the source folder"
}

function Read-AgentFrontmatter {
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Label
    )

    $lines = [System.IO.File]::ReadAllLines($Path)
    if ($lines.Length -lt 2 -or $lines[0].Trim() -ne "---") {
        throw "Refusing '$Label': no frontmatter"
    }
    $name = $null
    $description = $null
    $closed = $false
    for ($i = 1; $i -lt $lines.Length; $i++) {
        $line = $lines[$i]
        if ($line.Trim() -eq "---") { $closed = $true; break }
        if ($null -eq $name -and $line -match '^name:\s*(.+)$') {
            $name = $Matches[1].Trim().Trim('"').Trim("'")
        }
        if ($null -eq $description -and $line -match '^description:\s*(.+)$') {
            $description = $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
    if (-not $closed) { throw "Refusing '$Label': unterminated frontmatter" }

    [pscustomobject]@{ Name = $name; Description = $description }
}

function Get-AgentText {
    param ([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
}

$sourceFiles = @(
    Get-ChildItem -LiteralPath $SourceRoot -File -Filter "*.md" |
        Where-Object { $_.Name -ne "README.md" } |
        Sort-Object Name
)
if ($sourceFiles.Count -eq 0) {
    throw "No agent files found in '$SourceRoot'"
}

foreach ($file in $sourceFiles) {
    $expected = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
    if ($expected -notmatch '\A[a-z0-9][a-z0-9-]*\z') {
        throw "Refusing '$($file.Name)': a worker name is lowercase letters, digits and hyphens"
    }
    $frontmatter = Read-AgentFrontmatter -Path $file.FullName -Label $file.Name
    if ($frontmatter.Name -cne $expected) {
        throw "Refusing '$($file.Name)': frontmatter name is '$($frontmatter.Name)'"
    }
    if ([string]::IsNullOrWhiteSpace($frontmatter.Description)) {
        throw "Refusing '$($file.Name)': no description"
    }
}

$missing = @()
$changed = @()
foreach ($file in $sourceFiles) {
    $projected = Get-AgentText -Path (Join-Path $TargetAgentsRoot $file.Name)
    if ($null -eq $projected) {
        $missing += $file.Name
    }
    # -cne: a model id, a path or a command that differs only in case is a change.
    elseif ($projected -cne (Get-AgentText -Path $file.FullName)) {
        $changed += $file.Name
    }
}

$sourceNames = @($sourceFiles | ForEach-Object { $_.Name })
$unmanaged = @()
if (Test-Path -LiteralPath $TargetAgentsRoot -PathType Container) {
    $unmanaged = @(
        Get-ChildItem -LiteralPath $TargetAgentsRoot -File |
            Where-Object { $_.Extension -in ".md", ".markdown" -and $_.Name -notin $sourceNames } |
            ForEach-Object { $_.Name } |
            Sort-Object
    )
}

if (-not $Apply) {
    foreach ($item in $missing) { Write-Output "missing: $item" }
    foreach ($item in $changed) { Write-Output "changed: $item" }
    foreach ($item in $unmanaged) { Write-Output "unmanaged: $item (left alone)" }
    if ($missing.Count -eq 0 -and $changed.Count -eq 0) {
        Write-Output "in-sync: $($sourceFiles.Count) ZCode agents at '$TargetAgentsRoot' match the source"
        exit 0
    }
    Write-Output ("drift: {0} missing, {1} changed in '{2}'" -f $missing.Count, $changed.Count, $TargetAgentsRoot)
    exit 1
}

if (Test-Path -LiteralPath $TargetAgentsRoot) {
    $targetItem = Get-Item -LiteralPath $TargetAgentsRoot -Force
    if (-not $targetItem.PSIsContainer) {
        throw "Refusing target '$TargetAgentsRoot': it is not a directory"
    }
    if (($targetItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Refusing target '$TargetAgentsRoot': it is a reparse point (junction or link); project into its real directory instead"
    }
}
else {
    New-Item -ItemType Directory -Path $TargetAgentsRoot -Force | Out-Null
}

foreach ($file in $sourceFiles) {
    Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $TargetAgentsRoot $file.Name) -Force
}

Write-Output ("applied: projected {0} ZCode agents -> '{1}'" -f $sourceFiles.Count, $TargetAgentsRoot)
exit 0
