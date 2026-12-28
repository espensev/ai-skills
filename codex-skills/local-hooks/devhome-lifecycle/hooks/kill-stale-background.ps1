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

function Get-NormalizedShellCommand([string]$Command) {
    if ([string]::IsNullOrWhiteSpace($Command)) { return '' }
    return ($Command -replace "\r\n?", "`n").Trim()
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

function Test-CalledDone([string]$Message, [string]$Id, [string[]]$OtherIds = @()) {
    if ([string]::IsNullOrWhiteSpace($Message) -or [string]::IsNullOrWhiteSpace($Id)) { return $false }
    $idPattern = '(?<![A-Za-z0-9_-])' + [regex]::Escape($Id) + '(?![A-Za-z0-9_-])'
    $idMatches = [regex]::Matches($Message, $idPattern)
    $sentenceBreaks = [char[]]@('.', '!', '?', "`r", "`n")
    $negationPattern = '(?i)\b(not|no|never|neither|nor|[a-z]+n[''\u2019]t|without|until|before|once|when|after|if|whether|yet\s+to\s+be|far\s+from)\b'

    foreach ($idMatch in $idMatches) {
        $idStart = $idMatch.Index
        $idEnd = $idStart + $idMatch.Length

        $minFrom = [Math]::Max(0, $idStart - 100)
        $maxTo = [Math]::Min($Message.Length, $idEnd + 100)

        $sentStart = $minFrom
        if ($idStart -gt $minFrom) {
            $prevBreak = $Message.LastIndexOfAny($sentenceBreaks, $idStart - 1, $idStart - $minFrom)
            if ($prevBreak -ge 0) { $sentStart = $prevBreak + 1 }
        }
        $sentEnd = $maxTo
        if ($idEnd -lt $maxTo) {
            $nextBreak = $Message.IndexOfAny($sentenceBreaks, $idEnd, $maxTo - $idEnd)
            if ($nextBreak -ge 0) { $sentEnd = $nextBreak }
        }

        $sentence = $Message.Substring($sentStart, $sentEnd - $sentStart)
        $keep = $sentence -match '(?i)\b(leave|keep|still running|still active|in progress|unfinished|incomplete|do not kill|don[''\u2019]t kill|do not stop|don[''\u2019]t stop)\b'
        if ($keep) { continue }

        $clauseStart = $sentStart
        if ($idStart -gt $sentStart) {
            $prevSemi = $Message.LastIndexOf(';', $idStart - 1, $idStart - $sentStart)
            if ($prevSemi -ge 0) { $clauseStart = $prevSemi + 1 }
        }
        $clauseEnd = $sentEnd
        if ($idEnd -lt $sentEnd) {
            $nextSemi = $Message.IndexOf(';', $idEnd, $sentEnd - $idEnd)
            if ($nextSemi -ge 0) { $clauseEnd = $nextSemi }
        }

        $clause = $Message.Substring($clauseStart, $clauseEnd - $clauseStart)
        $relIndex = $idStart - $clauseStart
        $relEnd = $relIndex + $idMatch.Length

        $doneMatches = [regex]::Matches($clause, '(?i)\b(done|finished|completed|cancelled|canceled|replaced|stale|stopped)\b')
        foreach ($doneMatch in $doneMatches) {
            $prefixStart = [Math]::Max(0, $doneMatch.Index - 40)
            $prefix = $clause.Substring($prefixStart, $doneMatch.Index - $prefixStart)
            $commaBreak = $prefix.LastIndexOf(',')
            if ($commaBreak -ge 0) { $prefix = $prefix.Substring($commaBreak + 1) }
            if ($prefix -match $negationPattern) { continue }

            if ($doneMatch.Index -ge $relEnd) {
                $between = $clause.Substring($relEnd, $doneMatch.Index - $relEnd)
                if ($between.Length -gt 60) { continue }
                if ($between -match '(?i)(,|;|\b(?:but|while|whereas|although|though)\b)') { continue }

                $mentionsOther = $false
                foreach ($otherId in $OtherIds) {
                    if ([string]::IsNullOrWhiteSpace($otherId)) { continue }
                    if ($between -match ('(?<![A-Za-z0-9_-])' + [regex]::Escape($otherId) + '(?![A-Za-z0-9_-])')) {
                        $mentionsOther = $true
                        break
                    }
                }
                if ($mentionsOther -and ($between -notmatch '(?i)^\s*(?:,\s*[`\x27"]?[A-Za-z0-9_-]+[`\x27"]?)*\s*(?:,?\s*(?:and|&)\s+[`\x27"]?[A-Za-z0-9_-]+[`\x27"]?)+\s+(?:are|were|have|both|all)\b')) {
                    continue
                }
                return $true
            } else {
                $doneEnd = $doneMatch.Index + $doneMatch.Length
                if ($doneEnd -gt $relIndex) { continue }
                $between = $clause.Substring($doneEnd, $relIndex - $doneEnd)
                if ($between.Length -gt 60) { continue }
                $beforeDone = $clause.Substring(0, $doneMatch.Index)
                if ($beforeDone -match '(?i)\b(is|was|has|had|are|were|have)\s+$') { continue }
                if ($between -match '(?i)^\s*(?:these\s+)?(?:tasks?|jobs?|loops?|crons?|commands?|processes|workers?|subagents?|ids?)?\s*(?::|-)?\s*(?:[`\x27"]?[A-Za-z0-9_-]+[`\x27"]?\s*(?:,\s*|\s+and\s+))*[`\x27"]?$') {
                    return $true
                }
            }
        }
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

    $groups = New-Object System.Collections.Specialized.OrderedDictionary ([System.StringComparer]::Ordinal)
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
            $keyText = Get-NormalizedShellCommand $label
        } else {
            $label = [string](Get-PropertyValue $task @('description'))
            $keyText = Get-Normalized $label
        }
        if ([string]::IsNullOrWhiteSpace($keyText)) { continue }
        $liveIds[$id] = $true
        $key = $type.ToLowerInvariant() + '|' + $keyText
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
        $schedule = Get-Normalized ([string](Get-PropertyValue $cron @('schedule', 'cron', 'cronExpression', 'cron_expression')))
        $liveIds[$id] = $true
        $cronKey = $schedule + '|' + $prompt
        if (-not $cronGroups.Contains($cronKey)) {
            $cronGroups[$cronKey] = New-Object System.Collections.Generic.List[string]
        }
        $cronGroups[$cronKey].Add($id) | Out-Null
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

    foreach ($cronKey in $cronGroups.Keys) {
        $ids = @($cronGroups[$cronKey])
        if ($ids.Count -lt 2) { continue }
        foreach ($id in $ids) { $duplicateIds[$id] = $true }
        $sentences.Add("Loop copies still scheduled: $($ids -join ', '). Keep one. Call scheduler_delete on the extras.") | Out-Null
    }

    $allIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    foreach ($task in $tasks) {
        $tid = [string](Get-PropertyValue $task @('id'))
        if (-not [string]::IsNullOrWhiteSpace($tid)) { [void]$allIds.Add($tid) }
    }
    foreach ($cron in $crons) {
        $cid = [string](Get-PropertyValue $cron @('id'))
        if (-not [string]::IsNullOrWhiteSpace($cid)) { [void]$allIds.Add($cid) }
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
        $otherIds = @($allIds | Where-Object { $_ -cne $id })
        if (-not (Test-CalledDone $message $id $otherIds)) { continue }
        $finishedKill.Add($id) | Out-Null
    }
    foreach ($cron in $crons) {
        $id = [string](Get-PropertyValue $cron @('id'))
        if (-not $liveIds.ContainsKey($id)) { continue }
        if ($duplicateIds.ContainsKey($id)) { continue }
        $otherIds = @($allIds | Where-Object { $_ -cne $id })
        if (-not (Test-CalledDone $message $id $otherIds)) { continue }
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
