[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory = $false)]
    [string] $TargetRoot = 'D:\DevHome\state\codex',

    [Parameter(Mandatory = $false)]
    [switch] $AllowTestOnlyTargetRootOverride,

    # Account mode: write only the main-rendered hooks.json into this existing
    # account home beside the main root; the commands keep running the main
    # home's hook scripts.
    [Parameter(Mandatory = $false)]
    [string] $Account,

    [Parameter(Mandatory = $false)]
    [switch] $Check,

    [Parameter(Mandatory = $false)]
    [string] $VerifierPath = $(
        Join-Path `
            ([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)) `
            'common_dev\v2\Test-LocalMachineIdentity.ps1'
    ),

    [Parameter(Mandatory = $false)]
    [string] $ExpectedMachineId = 'snd-desk',

    [Parameter(Mandatory = $false)]
    [string] $ExpectedInstallationId = 'ca96d510-7d87-4cec-8e1a-bd8fc3866903'
)

$ErrorActionPreference = 'Stop'

$PackageRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceHooksRoot = Join-Path $PackageRoot 'hooks'
$SourceConfigPath = Join-Path $PackageRoot 'hooks.json'
$DefaultRuntimeRoot = 'D:\DevHome\state\codex'
$OwnedHookFiles = @(
    'Invoke-DevHomeHook.ps1',
    'Invoke-HandoffRelay.ps1'
)

function ConvertTo-JsonPathText {
    param([Parameter(Mandatory)][string] $Path)

    return (($Path | ConvertTo-Json -Compress).Trim('"'))
}

function Get-ExpectedHooksConfig {
    param([Parameter(Mandatory)][string] $ResolvedTargetRoot)

    $sourceText = [System.IO.File]::ReadAllText($SourceConfigPath)
    $sourceRootText = ConvertTo-JsonPathText -Path $DefaultRuntimeRoot
    $targetRootText = ConvertTo-JsonPathText -Path $ResolvedTargetRoot
    $rendered = $sourceText.Replace($sourceRootText, $targetRootText)

    $null = $rendered | ConvertFrom-Json -ErrorAction Stop
    return $rendered
}

function Get-HooksConfigBytes {
    param([Parameter(Mandatory)][string] $Path)

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        return , [System.IO.File]::ReadAllBytes($Path)
    }
    return , [byte[]] $null
}

function Set-HooksConfigContent {
    param(
        [Parameter(Mandatory)][string] $TargetConfigPath,
        # Byte-for-byte pre-state captured when drift was measured; a mismatch
        # means another writer touched hooks.json in the read-to-write window.
        [Parameter(Mandatory)][AllowNull()][byte[]] $ExpectedExistingBytes,
        [Parameter(Mandatory)][string] $Content,
        [Parameter(Mandatory)][System.Text.Encoding] $Encoding
    )

    $currentBytes = Get-HooksConfigBytes -Path $TargetConfigPath
    if ($null -ne $currentBytes) {
        if ($null -eq $ExpectedExistingBytes) {
            throw "Concurrent modification of hooks.json detected: the destination appeared after it was read: $TargetConfigPath"
        }
        if (-not [System.Linq.Enumerable]::SequenceEqual([byte[]] $currentBytes, [byte[]] $ExpectedExistingBytes)) {
            throw "Concurrent modification of hooks.json detected: refusing to replace a destination changed since it was read: $TargetConfigPath"
        }
    }
    elseif ($null -ne $ExpectedExistingBytes) {
        throw "Concurrent modification of hooks.json detected: the destination disappeared after it was read: $TargetConfigPath"
    }

    $tempPath = "$TargetConfigPath.$PID.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [System.IO.File]::WriteAllText($tempPath, $Content, $Encoding)
        if ($null -ne $currentBytes) {
            # [NullString]::Value keeps the no-backup overload usable from
            # both PowerShell engines; a plain $null binds as an empty path.
            [System.IO.File]::Replace($tempPath, $TargetConfigPath, [NullString]::Value)
        }
        else {
            [System.IO.File]::Move($tempPath, $TargetConfigPath)
        }
    }
    finally {
        if (Test-Path -LiteralPath $tempPath -PathType Leaf) {
            Remove-Item -LiteralPath $tempPath -Force
        }
    }
}

function Get-HookDrift {
    param(
        [Parameter(Mandatory)][string] $ResolvedTargetRoot,
        [Parameter(Mandatory)][string] $ExpectedConfig
    )

    $drift = [System.Collections.Generic.List[string]]::new()
    $targetConfigPath = Join-Path $ResolvedTargetRoot 'hooks.json'
    if (-not (Test-Path -LiteralPath $targetConfigPath -PathType Leaf)) {
        $drift.Add('hooks.json missing')
    }
    elseif ([System.IO.File]::ReadAllText($targetConfigPath) -cne $ExpectedConfig) {
        $drift.Add('hooks.json differs')
    }

    foreach ($fileName in $InstalledHookFiles) {
        $sourcePath = Join-Path $SourceHooksRoot $fileName
        $targetPath = Join-Path (Join-Path $ResolvedTargetRoot 'hooks') $fileName
        if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
            $drift.Add("hooks/$fileName missing")
            continue
        }

        $sourceHash = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash
        $targetHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
        if ($sourceHash -cne $targetHash) {
            $drift.Add("hooks/$fileName differs")
        }
    }

    return @($drift)
}

function Assert-VerifiedMachine {
    if (-not (Test-Path -LiteralPath $VerifierPath -PathType Leaf)) {
        throw "Machine verifier is missing: $VerifierPath"
    }

    $identity = & $VerifierPath
    if ($null -eq $identity) {
        throw 'Machine verifier returned no identity.'
    }
    $identity = @($identity)[-1]
    if (
        $identity.status -cne 'VERIFIED' -or
        $identity.machineId -cne $ExpectedMachineId -or
        $identity.instanceId -cne $ExpectedInstallationId
    ) {
        throw "Machine identity mismatch. Expected VERIFIED $ExpectedMachineId/$ExpectedInstallationId."
    }

    return $identity
}

if (-not (Test-Path -LiteralPath $SourceConfigPath -PathType Leaf)) {
    throw "Source hook configuration is missing: $SourceConfigPath"
}
foreach ($fileName in $OwnedHookFiles) {
    $sourcePath = Join-Path $SourceHooksRoot $fileName
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "Source hook file is missing: $sourcePath"
    }
}

$ResolvedTargetRoot = [System.IO.Path]::GetFullPath(
    [Environment]::ExpandEnvironmentVariables($TargetRoot)
).TrimEnd(
    [System.IO.Path]::DirectorySeparatorChar,
    [System.IO.Path]::AltDirectorySeparatorChar
)
$targetPathRoot = [System.IO.Path]::GetPathRoot($ResolvedTargetRoot).TrimEnd(
    [System.IO.Path]::DirectorySeparatorChar,
    [System.IO.Path]::AltDirectorySeparatorChar
)
if ($ResolvedTargetRoot -ceq $targetPathRoot) {
    throw "Refusing to use a filesystem root as the Codex target: $ResolvedTargetRoot"
}
$resolvedDefaultRuntimeRoot = [System.IO.Path]::GetFullPath($DefaultRuntimeRoot).TrimEnd(
    [System.IO.Path]::DirectorySeparatorChar,
    [System.IO.Path]::AltDirectorySeparatorChar
)
if (
    -not [string]::Equals(
        $ResolvedTargetRoot,
        $resolvedDefaultRuntimeRoot,
        [System.StringComparison]::OrdinalIgnoreCase
    ) -and
    -not $AllowTestOnlyTargetRootOverride
) {
    throw "Refusing alternate hook target '$ResolvedTargetRoot'; lifecycle hooks are pinned to the physical DevHome Codex root '$resolvedDefaultRuntimeRoot'. Use the test-only override only for isolated tests."
}

# Main mode writes the main home; account mode writes only hooks.json into an
# account home. Either way the rendered commands name the main home's scripts.
$DestinationRoot = $ResolvedTargetRoot
$InstalledHookFiles = $OwnedHookFiles
if ($PSBoundParameters.ContainsKey('Account')) {
    if ($Account -notmatch '\A[A-Za-z][A-Za-z0-9-]{0,31}\z') {
        throw "Refusing Codex account '$Account'; use 1-32 letters, digits, or hyphens, starting with a letter."
    }
    if ($Account -ieq 'main') {
        throw "Refusing Codex account 'main'; the main home is the default target, not an account."
    }
    $accountsRoot = Join-Path (Split-Path -Parent $ResolvedTargetRoot) 'codex-accounts'
    $DestinationRoot = Join-Path $accountsRoot $Account
    foreach ($path in @($accountsRoot, $DestinationRoot)) {
        $item = Get-Item -LiteralPath $path -Force -ErrorAction Ignore
        if ($item -isnot [System.IO.DirectoryInfo]) {
            throw "Refusing Codex account '$Account'; its home is not an existing directory: $path"
        }
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Refusing Codex account '$Account'; reparse point in its home path: $path"
        }
    }
    $InstalledHookFiles = @()
}

$ExpectedConfig = Get-ExpectedHooksConfig -ResolvedTargetRoot $ResolvedTargetRoot
$InitialDrift = @(Get-HookDrift -ResolvedTargetRoot $DestinationRoot -ExpectedConfig $ExpectedConfig)
$PreWriteConfigBytes = Get-HooksConfigBytes -Path (Join-Path $DestinationRoot 'hooks.json')

if ($Check) {
    if ($InitialDrift.Count -gt 0) {
        throw "Installed Codex hook drift: $($InitialDrift -join '; ')"
    }

    [pscustomobject]@{
        Status = 'CURRENT'
        Source = $PackageRoot
        Target = $DestinationRoot
        Files = $InstalledHookFiles.Count + 1
    }
    return
}

$identity = Assert-VerifiedMachine
if ($InitialDrift.Count -eq 0) {
    [pscustomobject]@{
        Status = 'UNCHANGED'
        MachineId = $identity.machineId
        Source = $PackageRoot
        Target = $DestinationRoot
        Backup = $null
        Files = $InstalledHookFiles.Count + 1
    }
    return
}

if (-not $PSCmdlet.ShouldProcess($DestinationRoot, 'Install DevHome Codex lifecycle hooks')) {
    return
}

$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot = Join-Path (Join-Path $DestinationRoot 'hook-backups') $timestamp
$targetConfigPath = Join-Path $DestinationRoot 'hooks.json'
$targetHooksRoot = Join-Path $DestinationRoot 'hooks'
$backupCreated = $false

foreach ($relativePath in @('hooks.json') + @($InstalledHookFiles | ForEach-Object { "hooks\$_" })) {
    $existingPath = Join-Path $DestinationRoot $relativePath
    if (-not (Test-Path -LiteralPath $existingPath -PathType Leaf)) {
        continue
    }

    $backupPath = Join-Path $backupRoot $relativePath
    New-Item -ItemType Directory -Path (Split-Path -Parent $backupPath) -Force | Out-Null
    Copy-Item -LiteralPath $existingPath -Destination $backupPath -Force
    $backupCreated = $true
}

if ($InstalledHookFiles.Count -gt 0) {
    New-Item -ItemType Directory -Path $DestinationRoot,$targetHooksRoot -Force | Out-Null
}
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
Set-HooksConfigContent `
    -TargetConfigPath $targetConfigPath `
    -ExpectedExistingBytes $PreWriteConfigBytes `
    -Content $ExpectedConfig `
    -Encoding $utf8NoBom
foreach ($fileName in $InstalledHookFiles) {
    Copy-Item -LiteralPath (Join-Path $SourceHooksRoot $fileName) `
        -Destination (Join-Path $targetHooksRoot $fileName) `
        -Force
}

$RemainingDrift = @(Get-HookDrift -ResolvedTargetRoot $DestinationRoot -ExpectedConfig $ExpectedConfig)
if ($RemainingDrift.Count -gt 0) {
    throw "Codex hook installation did not converge: $($RemainingDrift -join '; ')"
}

[pscustomobject]@{
    Status = 'INSTALLED'
    MachineId = $identity.machineId
    Source = $PackageRoot
    Target = $DestinationRoot
    Backup = if ($backupCreated) { $backupRoot } else { $null }
    Files = $InstalledHookFiles.Count + 1
    TrustReviewRequired = $true
}
