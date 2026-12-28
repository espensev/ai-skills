Describe 'Grok Stop helper (kill-stale-background)' {
    BeforeAll {
        $package = Split-Path -Parent $PSScriptRoot
        $script:hookScript = Join-Path $package 'hooks/kill-stale-background.ps1'
        $script:hookManifest = Join-Path $package 'hooks/kill-stale-background.json'
        $script:KillStaleDotSource = $true
        . $script:hookScript

        function Invoke-KillStaleSubprocess([string]$InputText) {
            $psi = [System.Diagnostics.ProcessStartInfo]::new('pwsh')
            $psi.ArgumentList.Add('-NoLogo')
            $psi.ArgumentList.Add('-NoProfile')
            $psi.ArgumentList.Add('-NonInteractive')
            $psi.ArgumentList.Add('-File')
            $psi.ArgumentList.Add($script:hookScript)
            $psi.UseShellExecute = $false
            $psi.RedirectStandardInput = $true
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true
            $psi.CreateNoWindow = $true
            $proc = [System.Diagnostics.Process]::Start($psi)
            try {
                $proc.StandardInput.Write($InputText)
                $proc.StandardInput.Close()
                $stdout = $proc.StandardOutput.ReadToEnd()
                $stderr = $proc.StandardError.ReadToEnd()
                $proc.WaitForExit()
                [pscustomobject]@{
                    ExitCode = $proc.ExitCode
                    StdOut   = $stdout.Trim()
                    StdErr   = $stderr.Trim()
                }
            }
            finally {
                $proc.Dispose()
            }
        }
    }

    It 'ships a valid Stop hook manifest pointing at kill-stale-background.ps1' {
        Test-Path -LiteralPath $hookManifest -PathType Leaf | Should -BeTrue
        $manifest = Get-Content -LiteralPath $hookManifest -Raw | ConvertFrom-Json
        @($manifest.hooks.Stop).Count | Should -Be 1
        $entries = @($manifest.hooks.Stop[0].hooks)
        $entries.Count | Should -Be 1
        $entries[0].type | Should -Be 'command'
        $entries[0].command | Should -Be 'kill-stale-background.ps1'
        $entries[0].timeout | Should -Be 15
    }

    It 'returns empty output for blank input, non-end_turn reasons, active stop hooks, and subagents' {
        Get-KillStaleBackgroundDecision -RawInput '' | Should -Be ''
        Get-KillStaleBackgroundDecision -RawInput '   ' | Should -Be ''

        $nonEndTurn = @{ reason = 'shutdown'; backgroundTasks = @(@{ id = 't1'; type = 'shell'; command = 'npm test'; status = 'running' }, @{ id = 't2'; type = 'shell'; command = 'npm test'; status = 'running' }) } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $nonEndTurn | Should -Be ''

        $alreadyActive = @{ reason = 'end_turn'; stopHookActive = $true; backgroundTasks = @(@{ id = 't1'; type = 'shell'; command = 'npm test'; status = 'running' }, @{ id = 't2'; type = 'shell'; command = 'npm test'; status = 'running' }) } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $alreadyActive | Should -Be ''

        $subagent = @{ reason = 'end_turn'; subagentType = 'scout'; backgroundTasks = @(@{ id = 't1'; type = 'shell'; command = 'npm test'; status = 'running' }, @{ id = 't2'; type = 'shell'; command = 'npm test'; status = 'running' }) } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $subagent | Should -Be ''
    }

    It 'blocks duplicate non-devserver shell tasks while ignoring terminal statuses' {
        $payload = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'sh-1'; type = 'shell'; command = '  pwsh -File test.ps1  '; status = 'running' }
                @{ id = 'sh-2'; type = 'shell'; command = "pwsh -File test.ps1`r`n"; status = 'running' }
                @{ id = 'sh-3'; type = 'shell'; command = 'pwsh -File test.ps1'; status = 'completed' }
            )
        } | ConvertTo-Json -Depth 6

        $raw = Get-KillStaleBackgroundDecision -RawInput $payload
        $raw | Should -Not -BeNullOrEmpty
        $result = $raw | ConvertFrom-Json
        $result.decision | Should -Be 'block'
        $result.reason | Should -Match 'shell copies still running: sh-1, sh-2\.'
        $result.reason | Should -Not -Match 'sh-3'
        $result.reason | Should -Match 'kill_command_or_subagent'
    }

    It 'uses dev server guidance for duplicate dev servers and leaves unique dev servers alone' {
        $uniqueDev = @{
            reason = 'end_turn'
            lastAssistantMessage = 'Task dev-1 is finished.'
            backgroundTasks = @(
                @{ id = 'dev-1'; type = 'shell'; command = 'npm run dev'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $uniqueDev | Should -Be ''

        $dupDev = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'dev-1'; type = 'shell'; command = 'npm run dev'; status = 'running' }
                @{ id = 'dev-2'; type = 'shell'; command = 'npm run dev'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        $result = (Get-KillStaleBackgroundDecision -RawInput $dupDev) | ConvertFrom-Json
        $result.decision | Should -Be 'block'
        $result.reason | Should -Match 'Dev server copies still running: dev-1, dev-2\.'
    }

    It 'preserves argument case, quoted whitespace, and multiline command separators in shell duplicate keys' {
        $caseDifferent = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'sh-a'; type = 'shell'; command = 'python worker.py --tenant Alpha'; status = 'running' }
                @{ id = 'sh-b'; type = 'shell'; command = 'python worker.py --tenant alpha'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $caseDifferent | Should -Be ''

        $quotedSpaceDifferent = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'sh-c'; type = 'shell'; command = 'python worker.py --msg "a  b"'; status = 'running' }
                @{ id = 'sh-d'; type = 'shell'; command = 'python worker.py --msg "a b"'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $quotedSpaceDifferent | Should -Be ''

        $multilineDifferent = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'sh-e'; type = 'shell'; command = "python first.py`npython second.py"; status = 'running' }
                @{ id = 'sh-f'; type = 'shell'; command = 'python first.py python second.py'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $multilineDifferent | Should -Be ''

        $multilineDuplicate = @{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'sh-g'; type = 'shell'; command = "python first.py`r`npython second.py"; status = 'running' }
                @{ id = 'sh-h'; type = 'shell'; command = "python first.py`npython second.py"; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        $dupResult = (Get-KillStaleBackgroundDecision -RawInput $multilineDuplicate) | ConvertFrom-Json
        $dupResult.decision | Should -Be 'block'
        $dupResult.reason | Should -Match 'shell copies still running: sh-g, sh-h\.'
    }

    It 'blocks duplicate scheduled session crons with matching schedule and keeps distinct schedules separate' {
        $distinctSchedules = @{
            reason = 'end_turn'
            sessionCrons = @(
                @{ id = 'cron-am'; schedule = '0 9 * * *'; prompt = 'Check build status' }
                @{ id = 'cron-pm'; schedule = '0 17 * * *'; prompt = 'Check build status' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $distinctSchedules | Should -Be ''

        $payload = @{
            reason = 'end_turn'
            lastAssistantMessage = 'Loop cron-3 is cancelled now.'
            sessionCrons = @(
                @{ id = 'cron-1'; schedule = 'every 5 minutes'; prompt = 'Check build status' }
                @{ id = 'cron-2'; schedule = 'EVERY  5  MINUTES'; prompt = 'check   build   status' }
                @{ id = 'cron-3'; schedule = 'every 10 minutes'; prompt = 'Poll deployment once' }
            )
        } | ConvertTo-Json -Depth 6

        $result = (Get-KillStaleBackgroundDecision -RawInput $payload) | ConvertFrom-Json
        $result.decision | Should -Be 'block'
        $result.reason | Should -Match 'Loop copies still scheduled: cron-1, cron-2\. Keep one\. Call scheduler_delete on the extras\.'
        $result.reason | Should -Match 'The turn already called these loops finished: cron-3\. Call scheduler_delete on them\.'
    }

    It 'blocks tasks declared finished unless negated, conditional, kept running, or referring to another task' {
        foreach ($doneMsg in @(
            'Background build job-7 is completed and no longer needed.',
            'Stopped job-7.'
        )) {
            $donePayload = @{
                reason = 'end_turn'
                lastAssistantMessage = $doneMsg
                backgroundTasks = @(
                    @{ id = 'job-7'; type = 'shell'; command = 'dotnet build'; status = 'running' }
                )
            } | ConvertTo-Json -Depth 6
            $result = (Get-KillStaleBackgroundDecision -RawInput $donePayload) | ConvertFrom-Json
            $result.decision | Should -Be 'block'
            $result.reason | Should -Match 'The turn already called these ids finished: job-7\.'
        }

        foreach ($msg in @(
            'job-7 has not finished yet.',
            "job-7 isn't done.",
            'Wait until job-7 is completed.',
            'Build job-7 finished compiling; keep it still running for log tailing.',
            'job-8 is completed. job-7 is processing data.',
            'job-8 is completed; job-7 is processing data.',
            'job-8 is completed, and job-7 is running.'
        )) {
            $nonFinishedPayload = @{
                reason = 'end_turn'
                lastAssistantMessage = $msg
                backgroundTasks = @(
                    @{ id = 'job-7'; type = 'shell'; command = 'dotnet build'; status = 'running' }
                )
            } | ConvertTo-Json -Depth 6
            Get-KillStaleBackgroundDecision -RawInput $nonFinishedPayload | Should -Be '' -Because "message '$msg' does not declare job-7 finished"
        }

        $twoTaskPayload = @{
            reason = 'end_turn'
            lastAssistantMessage = 'job-7 started and job-8 finished.'
            backgroundTasks = @(
                @{ id = 'job-7'; type = 'shell'; command = 'dotnet build'; status = 'running' }
                @{ id = 'job-8'; type = 'shell'; command = 'dotnet test'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        $twoTaskResult = (Get-KillStaleBackgroundDecision -RawInput $twoTaskPayload) | ConvertFrom-Json
        $twoTaskResult.decision | Should -Be 'block'
        $twoTaskResult.reason | Should -Match 'The turn already called these ids finished: job-8\.'
        $twoTaskResult.reason | Should -Not -Match 'job-7'

        $prefixIdPayload = @{
            reason = 'end_turn'
            lastAssistantMessage = 'job-10 is completed.'
            backgroundTasks = @(
                @{ id = 'job-1'; type = 'shell'; command = 'dotnet build'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6
        Get-KillStaleBackgroundDecision -RawInput $prefixIdPayload | Should -Be ''
    }

    It 'fails open with exit code 0 on malformed JSON and passes through clean turns in a subprocess' {
        $bad = Invoke-KillStaleSubprocess -InputText '{not-json'
        $bad.ExitCode | Should -Be 0
        $bad.StdOut | Should -Be ''

        $clean = Invoke-KillStaleSubprocess -InputText (@{
            reason = 'end_turn'
            lastAssistantMessage = 'Waiting on single watcher.'
            backgroundTasks = @(@{ id = 'w-1'; type = 'shell'; command = 'pwsh -File watch.ps1'; status = 'running' })
        } | ConvertTo-Json -Depth 6)
        $clean.ExitCode | Should -Be 0
        $clean.StdOut | Should -Be ''

        $blocked = Invoke-KillStaleSubprocess -InputText (@{
            reason = 'end_turn'
            backgroundTasks = @(
                @{ id = 'a-1'; type = 'agent'; description = 'audit logs'; status = 'running' }
                @{ id = 'a-2'; type = 'agent'; description = 'audit logs'; status = 'running' }
            )
        } | ConvertTo-Json -Depth 6)
        $blocked.ExitCode | Should -Be 0
        ($blocked.StdOut | ConvertFrom-Json).decision | Should -Be 'block'
    }
}
