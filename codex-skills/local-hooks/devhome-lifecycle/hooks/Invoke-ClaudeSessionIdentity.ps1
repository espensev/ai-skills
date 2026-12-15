#Requires -Version 7.2
<#
.SYNOPSIS
    Claude SessionStart hook: print one line naming the machine this session runs on.
.DESCRIPTION
    Runs the installed machine verifier from the LocalApplicationData known
    folder and prints exactly one line. The line names the verified machine ID,
    the live Windows name and the instance only when the verifier returns
    exactly one VERIFIED result. Every other outcome prints one NOT VERIFIED
    line and never guesses from the host name. Always exits 0, so a failed
    check never blocks a session.
#>
param(
    # Test seam only. The hook registration never passes it.
    [Parameter(DontShow)][string]$TestOnlyVerifierPath
)

# No Set-StrictMode here: it would also apply to the verifier, which runs in
# a child scope of this script.
$ErrorActionPreference = 'Stop'

function Write-IdentityLine([string]$Text) {
    [Console]::Out.WriteLine($Text)
    exit 0
}

function Get-Field([object]$Value, [string]$Name) {
    if ($null -eq $Value) { return '' }
    $property = $Value.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return '' }
    return [string]$property.Value
}

$notVerified = 'Machine identity NOT VERIFIED ({0}). Do not assume which machine this session runs on; run the installed verifier before any machine-sensitive change.'

try {
    $verifier = if ($TestOnlyVerifierPath) {
        $TestOnlyVerifierPath
    } else {
        Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)) 'common_dev/v2/Test-LocalMachineIdentity.ps1'
    }
    if (-not (Test-Path -LiteralPath $verifier -PathType Leaf)) {
        Write-IdentityLine ($notVerified -f 'installed verifier not found')
    }
    # Only result objects count. Other streams would add lines to the context.
    $results = @(& $verifier 2>$null 3>$null 4>$null 5>$null 6>$null)
    if ($results.Count -ne 1) {
        Write-IdentityLine ($notVerified -f "verifier returned $($results.Count) results")
    }
    $result = $results[0]
    $status = Get-Field $result 'status'
    if ($status -cne 'VERIFIED') {
        $shown = if ($status) { $status } else { 'no status' }
        Write-IdentityLine ($notVerified -f "verifier status: $shown")
    }
    $machineId = Get-Field $result 'machineId'
    $computerName = Get-Field $result 'computerName'
    $instanceId = Get-Field $result 'instanceId'
    if (-not $machineId -or -not $computerName -or -not $instanceId) {
        Write-IdentityLine ($notVerified -f 'verifier result is missing a field')
    }
    Write-IdentityLine "Machine identity VERIFIED: DevMesh $machineId, Windows name $computerName, instance $instanceId. Commands for another machine must name their target."
} catch {
    Write-IdentityLine ($notVerified -f 'verifier failed')
}
