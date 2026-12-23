#Requires -Version 7.5
<#
.SYNOPSIS
    Install or check the Claude SessionStart handoff-note check in one enrolled home.
.DESCRIPTION
    Copies hooks/Invoke-ClaudeSessionHandoff.ps1 into the selected Claude home
    and keeps exactly one SessionStart group that runs it. Other groups,
    including the identity hook, keep their values and order.
.PARAMETER ClaudeHome
    Existing Claude settings home. Defaults to CLAUDE_CONFIG_DIR.
.PARAMETER Check
    Read only. Throws if the hook file or its registration differs.
.EXAMPLE
    .\Install-DevHomeClaudeSessionHandoffHook.ps1 -Check
#>
[CmdletBinding(SupportsShouldProcess)]
param([string]$ClaudeHome = $env:CLAUDE_CONFIG_DIR, [switch]$Check)

$ErrorActionPreference = 'Stop'
if (![IO.Path]::IsPathFullyQualified($env:MACHINE_CODE_ROOT) -or ![IO.Path]::IsPathFullyQualified($ClaudeHome)) {
    throw 'Absolute MACHINE_CODE_ROOT and Claude home are required.'
}
$stateRoot = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state'
$allowed = @((Join-Path $stateRoot 'claude')) + @(foreach ($account in 'alt','account3','account4') {
    Join-Path $stateRoot "claude-accounts/$account"
})
$target = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($ClaudeHome))
if ($target -notin $allowed) { throw 'Claude home is outside the enrolled account homes.' }
$hookName = 'Invoke-ClaudeSessionHandoff.ps1'
$source = Join-Path $PSScriptRoot "hooks/$hookName"
$projection = Join-Path $target "hooks/$hookName"
$settingsPath = Join-Path $target 'settings.json'
$backupRoot = Join-Path $target 'hook-backups/session-handoff'
foreach ($path in $projection,$settingsPath,$backupRoot) {
    for ($part = $path; $part; $part = [IO.Path]::GetDirectoryName($part)) {
        if ((Get-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Refusing redirected Claude target: $part"
        }
    }
}
$original = [IO.File]::ReadAllText($settingsPath)
$settings = ConvertFrom-Json -InputObject $original -AsHashtable -Depth 100 -DateKind String
if ($settings -isnot [Collections.IDictionary]) { throw 'Claude settings must be a JSON object.' }
if (!$settings.Contains('hooks')) { $settings.hooks = [ordered]@{} }
if ($settings.hooks -isnot [Collections.IDictionary]) { throw 'Claude hooks must be a JSON object.' }

# JSON settings do not expand variables, so the command carries the resolved path.
$command = 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $projection.Replace('\','/') + '" -Summary'
$mainProjection = Join-Path $stateRoot "claude/hooks/$hookName"
$mainCommand = $command.Replace($projection.Replace('\','/'), $mainProjection.Replace('\','/'))
# Preserve the installed startup, resume, and clear behavior. Grok imports
# these settings and rejects statusMessage.
$desired = [ordered]@{
    matcher = 'startup|resume|clear'
    hooks = @([ordered]@{type='command'; command=$command; timeout=10})
}
$desiredJson = ConvertTo-Json -InputObject $desired -Compress -Depth 8

$current = @($settings.hooks['SessionStart'] | Where-Object { $null -ne $_ })
$kept = [Collections.Generic.List[object]]::new()
$ownedJson = [Collections.Generic.List[string]]::new()
$firstOwned = -1
foreach ($group in $current) {
    if ($group -isnot [Collections.IDictionary]) { throw "Claude SessionStart group in $target is not a JSON object. Registration retained." }
    $handlers = @($group['hooks'] | Where-Object { $null -ne $_ })
    $owned = @($handlers | Where-Object {
        $_ -is [Collections.IDictionary] -and $_.type -ceq 'command' -and $_.command -is [string] -and
            $_.command.Replace('\','/') -in @(
                $command, $command.Replace(' -Summary',''), $mainCommand, $mainCommand.Replace(' -Summary','')
            )
    })
    if ($owned.Count -eq 0) { $kept.Add($group); continue }
    if ($owned.Count -ne $handlers.Count) {
        throw "Claude SessionStart group in $target mixes the handoff hook with other handlers. Registration retained."
    }
    if ($firstOwned -lt 0) { $firstOwned = $kept.Count }
    $ownedJson.Add((ConvertTo-Json -InputObject $group -Compress -Depth 100))
}
$settingsDrift = $ownedJson.Count -ne 1 -or $ownedJson[0] -cne $desiredJson
if ($firstOwned -lt 0) { $firstOwned = $kept.Count }
$kept.Insert($firstOwned, $desired)

$scriptDrift = !(Test-Path -LiteralPath $projection -PathType Leaf) -or
    (Get-FileHash -LiteralPath $projection).Hash -ne (Get-FileHash -LiteralPath $source).Hash
if (!$settingsDrift -and !$scriptDrift) {
    [pscustomobject]@{Status='CURRENT'; Home=$target}
    return
}
if ($Check) { throw "Claude handoff hook differs in $target (settings=$settingsDrift, script=$scriptDrift)." }
if (!$PSCmdlet.ShouldProcess($target, 'Install Claude SessionStart handoff hook')) { return }
$canonical = Join-Path $env:MACHINE_CODE_ROOT 'AI4000/skills/Ai-Skills/codex-skills/local-hooks/devhome-lifecycle'
if ([IO.Path]::GetFullPath($canonical) -ne $PSScriptRoot) { throw 'Install live hooks from the canonical main checkout.' }
$branch = & git --no-optional-locks -C $PSScriptRoot branch --show-current
if ($LASTEXITCODE -ne 0 -or $branch -cne 'main') { throw 'Live installation requires the main branch.' }
$repoRoot = @(& git --no-optional-locks -C $PSScriptRoot rev-parse --show-toplevel)
if ($LASTEXITCODE -ne 0 -or $repoRoot.Count -ne 1) { throw 'Cannot identify the canonical source repository.' }
foreach ($path in @($PSCommandPath, $source)) {
    $relative = [IO.Path]::GetRelativePath($repoRoot[0], $path).Replace('\','/')
    if ($relative -eq '..' -or $relative.StartsWith('../')) { throw 'Hook source is outside the repository.' }
    & git --no-optional-locks -C $repoRoot[0] cat-file -e "HEAD:$relative" 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'The Claude handoff installer and hook must be tracked in HEAD before live installation.' }
}
& git --no-optional-locks -C $PSScriptRoot diff --quiet HEAD -- $PSCommandPath $source
if ($LASTEXITCODE -ne 0) { throw 'The Claude handoff installer or hook differs from the main commit.' }
$verifier = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'common_dev/v2/Test-LocalMachineIdentity.ps1'
$identity = @(& $verifier)
if ($identity.Count -ne 1 -or $identity[0].status -cne 'VERIFIED' -or
    $identity[0].machineId -cne 'snd-desk' -or $identity[0].instanceId -cne 'ca96d510-7d87-4cec-8e1a-bd8fc3866903') {
    throw 'Local machine identity is not verified.'
}
$backup = Join-Path $backupRoot ([guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($backup)
$null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($projection))
if ($scriptDrift) {
    $temp = "$projection.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::Copy($source, $temp)
        if ([IO.File]::Exists($projection)) { [IO.File]::Replace($temp, $projection, (Join-Path $backup $hookName)) }
        else { [IO.File]::Move($temp, $projection) }
    } finally { [IO.File]::Delete($temp) }
}
if ($settingsDrift) {
    $settings.hooks['SessionStart'] = $kept.ToArray()
    $temp = "$settingsPath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $rendered = (ConvertTo-Json -InputObject $settings -Depth 100) + [Environment]::NewLine
        [IO.File]::WriteAllText($temp, $rendered)
        if ([IO.File]::ReadAllText($settingsPath) -cne $original) { throw 'Claude settings changed during installation. Retry.' }
        [IO.File]::Replace($temp, $settingsPath, (Join-Path $backup 'settings.json'))
    } finally { [IO.File]::Delete($temp) }
}
$null = & $PSCommandPath -ClaudeHome $target -Check
[pscustomobject]@{Status='INSTALLED'; Home=$target; Backup=$backup}
