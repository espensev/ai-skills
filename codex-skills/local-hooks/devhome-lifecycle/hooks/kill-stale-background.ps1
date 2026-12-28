# First-pass Stop gate. Asks the model to stop duplicate background work
# or work it already called finished. It does not kill processes itself.
# Dot-source safe: Get-KillStaleBackgroundDecision returns text and does not exit.

function Test-Flag($Value) {
    if ($null -eq $Value) { return $false }
    if ($Value -is [bool]) { return $Value }
    $text = [string]$Value
    return $text -eq 'true' -or $text -eq '1'
}

function ConvertTo-EventArray($Value) {
    if ($null -eq $Value) { return @() }
    if ($Value -is [System.Array]) { return $Value }
    return @($Value)
}

function Get-Normalized([string]$Text) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    return ([regex]::Replace($Text.ToLowerInvariant(), '\s+', ' ')).Trim()
}

function Test-DevServer([string]$Command) {
    if ([string]::IsNullOrWhiteSpace($Command)) { return $false }
    $patterns = @(
        '(^|[\s;&|])(npm|pnpm|yarn|bun)(\.cmd)?\s+(run\s+)?dev\b',
        '\bvite\b',
        '\bnext\s+dev\b',
        '\bnuxt\s+dev\b',
        '\bng\s+serve\b',
        '\bdotnet\s+(run|watch)\b',
        '\buvicorn\b',
        '\bflask\s+run\b',
        '\bpython(\d+(\.\d+)*)?(\.exe)?\s+-m\s+http\.server\b',
        '\bwrangler\s+dev\b',
        '\bfunc\s+start\b'
    )
    foreach ($pattern in $patterns) {
        if ($Command -match $pattern) { return $true }
    }
    return $false
}

function Test-TerminalStatus([string]$Status) {
    if ([string]::IsNullOrWhiteSpace($Status)) { return $false }
    return $Status.ToLowerInvariant() -match '^(completed|complete|exited|killed|stopped|success|succeeded|failed|cancelled|canceled)$'
}

function Test-CalledDone([string]$Message, [string]$Id) {
    if ([string]::IsNullOrWhiteSpace($Message) -or [string]::IsNullOrWhiteSpace($Id)) { return $false }
    $start = 0
    while (($index = $Message.IndexOf($Id, $start, [StringComparison]::Ordinal)) -ge 0) {
        $from = [Math]::Max(0, $index - 80)
        $to = [Math]::Min($Message.Length, $index + $Id.Length + 80)
        $window = $Message.Substring($from, $to - $from)
        $done = $window -match '(?i)\b(done|finished|completed|cancelled|canceled|replaced|stale|stopped)\b'
        $keep = $window -match '(?i)\b(leave|keep|still running|do not kill|don''t kill)\b'
        if ($done -and -not $keep) { return $true }
        $start = $index + $Id.Length
        if ($start -ge $Message.Length) { break }
    }
    return $false
}

function Get-PropertyValue($Object, [string[]]$Names) {
    foreach ($name in $Names) {
        $property = $Object.PSObject.Properties[$name]
        if ($null -ne $property) { return $property.Value }
    }
    return $null
}

function Get-KillStaleBackgroundDecision {
    param([string] $RawInput)
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Stop'
    try {
    $raw = [string] $RawInput
    if ([string]::IsNullOrWhiteSpace($raw)) { return '' }

    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $event = $raw | ConvertFrom-Json -Depth 8
    } else {
        $event = $raw | ConvertFrom-Json
    }

    $reason = [string](Get-PropertyValue $event @('reason'))
    if ($reason -ne 'end_turn') { return '' }

    if (Test-Flag (Get-PropertyValue $event @('stopHookActive', 'stop_hook_active'))) { return '' }

    $subagent = [string](Get-PropertyValue $event @('subagentType', 'subagent_type'))
    if (-not [string]::IsNullOrWhiteSpace($subagent)) { return '' }

    $message = [string](Get-PropertyValue $event @('lastAssistantMessage', 'last_assistant_message'))
    $tasks = ConvertTo-EventArray (Get-PropertyValue $event @('backgroundTasks'))
    $crons = ConvertTo-EventArray (Get-PropertyValue $event @('sessionCrons'))

    $groups = [ordered]@{}
    $liveIds = @{}
    foreach ($task in $tasks) {
        $id = [string](Get-PropertyValue $task @('id'))
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        if (Test-TerminalStatus ([string](Get-PropertyValue $task @('status')))) { continue }
        $type = [string](Get-PropertyValue $task @('type'))
        if ([string]::IsNullOrWhiteSpace($type)) { $type = 'task' }
        $label = ''
        if ($type -eq 'shell') {
            $label = [string](Get-PropertyValue $task @('command'))
        } else {
            $label = [string](Get-PropertyValue $task @('description'))
        }
        $keyText = Get-Normalized $label
        if ([string]::IsNullOrWhiteSpace($keyText)) { continue }
        $liveIds[$id] = $true
        $key = $type + '|' + $keyText
        if (-not $groups.Contains($key)) {
            $groups[$key] = New-Object System.Collections.Generic.List[object]
        }
        $groups[$key].Add([pscustomobject]@{
            Id = $id
            Type = $type
            DevServer = (($type -eq 'shell') -and (Test-DevServer $label))
        }) | Out-Null
    }

    $cronGroups = [ordered]@{}
    foreach ($cron in $crons) {
        $id = [string](Get-PropertyValue $cron @('id'))
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        $prompt = Get-Normalized ([string](Get-PropertyValue $cron @('prompt')))
        if ([string]::IsNullOrWhiteSpace($prompt)) { continue }
        $liveIds[$id] = $true
        if (-not $cronGroups.Contains($prompt)) {
            $cronGroups[$prompt] = New-Object System.Collections.Generic.List[string]
        }
        $cronGroups[$prompt].Add($id) | Out-Null
    }

    $duplicateIds = @{}
    $sentences = New-Object System.Collections.Generic.List[string]
    foreach ($key in $groups.Keys) {
        $items = $groups[$key]
        if ($items.Count -lt 2) { continue }
        $ids = @($items | ForEach-Object { $_.Id })
        foreach ($id in $ids) { $duplicateIds[$id] = $true }
        $kind = [string]$items[0].Type
        if ($items[0].DevServer) {
            $sentences.Add("Dev server copies still running: $($ids -join ', '). Keep one. Call kill_command_or_subagent on the extras.") | Out-Null
        } else {
            $sentences.Add("$kind copies still running: $($ids -join ', '). Keep the copy you just started, or the one the user asked to keep. Call kill_command_or_subagent on the others.") | Out-Null
        }
    }

    foreach ($prompt in $cronGroups.Keys) {
        $ids = @($cronGroups[$prompt])
        if ($ids.Count -lt 2) { continue }
        foreach ($id in $ids) { $duplicateIds[$id] = $true }
        $sentences.Add("Loop copies still scheduled: $($ids -join ', '). Keep one. Call scheduler_delete on the extras.") | Out-Null
    }

    $finishedKill = New-Object System.Collections.Generic.List[string]
    $finishedCron = New-Object System.Collections.Generic.List[string]
    foreach ($task in $tasks) {
        $id = [string](Get-PropertyValue $task @('id'))
        if (-not $liveIds.ContainsKey($id)) { continue }
        if ($duplicateIds.ContainsKey($id)) { continue }
        $type = [string](Get-PropertyValue $task @('type'))
        $command = [string](Get-PropertyValue $task @('command'))
        if (($type -eq 'shell') -and (Test-DevServer $command)) { continue }
        if (-not (Test-CalledDone $message $id)) { continue }
        $finishedKill.Add($id) | Out-Null
    }
    foreach ($cron in $crons) {
        $id = [string](Get-PropertyValue $cron @('id'))
        if (-not $liveIds.ContainsKey($id)) { continue }
        if ($duplicateIds.ContainsKey($id)) { continue }
        if (-not (Test-CalledDone $message $id)) { continue }
        $finishedCron.Add($id) | Out-Null
    }

    if ($finishedKill.Count -gt 0) {
        $sentences.Add("The turn already called these ids finished: $($finishedKill -join ', '). Call kill_command_or_subagent on them.") | Out-Null
    }
    if ($finishedCron.Count -gt 0) {
        $sentences.Add("The turn already called these loops finished: $($finishedCron -join ', '). Call scheduler_delete on them.") | Out-Null
    }

    if ($sentences.Count -eq 0) { return '' }

    $sentences.Add('Leave every unique dev server, every unique watch the user asked to keep, and any command whose wait returned early. This check runs once this turn.') | Out-Null
    $reasonText = [string]::Join(' ', $sentences.ToArray())
    if ($reasonText.Length -gt 4000) { $reasonText = $reasonText.Substring(0, 4000) }

    $payload = @{ decision = 'block'; reason = $reasonText }
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $json = $payload | ConvertTo-Json -Compress -Depth 4
    } else {
        $json = $payload | ConvertTo-Json -Compress
    }
    return $json
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        return ''
    } finally {
        $ErrorActionPreference = $previousPreference
    }
}

if ($script:KillStaleDotSource -or $MyInvocation.InvocationName -eq '.') {
    return
}

$ErrorActionPreference = 'Stop'
try {
    $raw = [Console]::In.ReadToEnd()
    $decision = Get-KillStaleBackgroundDecision -RawInput $raw
    if (-not [string]::IsNullOrWhiteSpace($decision)) {
        [Console]::Out.WriteLine($decision)
    }
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 0
}
