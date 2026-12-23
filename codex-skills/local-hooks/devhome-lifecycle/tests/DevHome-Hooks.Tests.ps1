Describe 'DevHome Codex lifecycle hooks' {
    BeforeAll {
        $script:PackageRoot = Split-Path -Parent $PSScriptRoot
        $script:HookScript = Join-Path $script:PackageRoot 'hooks\Invoke-DevHomeHook.ps1'
        $script:HandoffRelayScript = Join-Path $script:PackageRoot 'hooks\Invoke-HandoffRelay.ps1'
        $script:HooksConfig = Join-Path $script:PackageRoot 'hooks.json'
        $script:Installer = Join-Path $script:PackageRoot 'Install-DevHomeCodexHooks.ps1'
        $script:ClaudeHandoffInstaller = Join-Path $script:PackageRoot 'Install-DevHomeClaudeHandoffRelay.ps1'
        $script:Synchronizer = Join-Path $script:PackageRoot 'Sync-DevHomeCodexHooks.ps1'
        $script:PluginManifest = Join-Path $script:PackageRoot '.codex-plugin\plugin.json'
        $script:PluginHooksConfig = Join-Path $script:PackageRoot 'hooks\hooks.json'
        $script:PluginSkill = Join-Path $script:PackageRoot 'skills\devhome-lifecycle\SKILL.md'
        $script:RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $script:PackageRoot '..\..\..'))
        $script:AgentSkillInstaller = Join-Path $script:RepoRoot 'scripts\Install-AgentSkills.ps1'
        $script:PhysicalCodexHome = 'D:\DevHome\state\codex'
        $script:PhysicalClaudeHome = 'D:\DevHome\state\claude'

        function New-CapturingInstallerPackage {
            $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $root -Force
            @'
[CmdletBinding()]
param(
    [string] $TargetRoot,
    [switch] $Check,
    [string] $VerifierPath,
    [string] $ExpectedMachineId,
    [string] $ExpectedInstallationId
)
Add-Content -LiteralPath $env:FAKE_RUNTIME_TARGET_MARKER -Value $TargetRoot
[pscustomobject]@{ Status = if ($Check) { 'CURRENT' } else { 'UNCHANGED' } }
'@ | Set-Content -LiteralPath (Join-Path $root 'Install-DevHomeCodexHooks.ps1') -Encoding utf8NoBOM
            return $root
        }

        function Invoke-HookProcess {
            param(
                [Parameter(Mandatory)]
                [ValidateSet('PreToolUse', 'UserPromptSubmit')]
                [string] $Event,

                [Parameter(Mandatory)]
                [hashtable] $Payload
            )

            $inputPath = Join-Path $TestDrive 'hook-input.json'
            $outputPath = Join-Path $TestDrive 'hook-output.json'
            $errorPath = Join-Path $TestDrive 'hook-error.txt'
            $Payload | ConvertTo-Json -Depth 12 -Compress | Set-Content -LiteralPath $inputPath -Encoding utf8NoBOM

            $process = Start-Process -FilePath (Get-Command pwsh).Source `
                -WindowStyle Hidden `
                -ArgumentList @('-NoProfile', '-File', $script:HookScript, '-Event', $Event) `
                -RedirectStandardInput $inputPath `
                -RedirectStandardOutput $outputPath `
                -RedirectStandardError $errorPath `
                -Wait `
                -PassThru

            [pscustomobject]@{
                ExitCode = $process.ExitCode
                Output = Get-Content -Raw -LiteralPath $outputPath
                Error = Get-Content -Raw -LiteralPath $errorPath
            }
        }

        function Invoke-HandoffRelayProcess {
            param(
                [Parameter(Mandatory = $false)]
                [AllowNull()]
                [hashtable] $Payload,

                [Parameter(Mandatory = $false)]
                [string] $RawInput,

                [Parameter(Mandatory)]
                [string] $RememberProjectsRoot,

                [Parameter(Mandatory = $false)]
                [ValidateSet('Codex', 'Claude')]
                [string] $Provider = 'Codex',

                [Parameter(Mandatory = $false)]
                [string] $VerifierPath,

                [Parameter(Mandatory = $false)]
                [hashtable] $HookParameters = @{}
            )

            if ([string]::IsNullOrWhiteSpace($VerifierPath)) {
                $VerifierPath = New-TestMachineVerifier
            }

            $inputPath = Join-Path $TestDrive 'handoff-relay-input.json'
            $outputPath = Join-Path $TestDrive 'handoff-relay-output.json'
            $errorPath = Join-Path $TestDrive 'handoff-relay-error.txt'
            $renderedInput = if ($PSBoundParameters.ContainsKey('RawInput')) {
                $RawInput
            }
            elseif ($null -ne $Payload) {
                $Payload | ConvertTo-Json -Depth 20 -Compress
            }
            else {
                throw 'Payload or RawInput is required.'
            }
            Set-Content -LiteralPath $inputPath -Value $renderedInput -Encoding utf8NoBOM -NoNewline

            $argumentList = [System.Collections.Generic.List[string]]::new()
            foreach ($argument in @(
                '-NoLogo',
                '-NoProfile',
                '-NonInteractive',
                '-File',
                $script:HandoffRelayScript,
                '-RememberProjectsRoot',
                $RememberProjectsRoot,
                '-Provider',
                $Provider,
                '-VerifierPath',
                $VerifierPath
            )) {
                $argumentList.Add([string] $argument)
            }
            foreach ($name in @($HookParameters.Keys | Sort-Object)) {
                $argumentList.Add("-$name")
                $argumentList.Add([string] $HookParameters[$name])
            }

            $process = Start-Process -FilePath (Get-Command pwsh).Source `
                -WindowStyle Hidden `
                -ArgumentList $argumentList `
                -RedirectStandardInput $inputPath `
                -RedirectStandardOutput $outputPath `
                -RedirectStandardError $errorPath `
                -Wait `
                -PassThru

            [pscustomobject]@{
                ExitCode = $process.ExitCode
                Output = if (Test-Path -LiteralPath $outputPath) {
                    Get-Content -Raw -LiteralPath $outputPath
                }
                else {
                    ''
                }
                Error = if (Test-Path -LiteralPath $errorPath) {
                    Get-Content -Raw -LiteralPath $errorPath
                }
                else {
                    ''
                }
            }
        }

        function Write-HandoffRelayTranscript {
            param(
                [Parameter(Mandatory)]
                [object[]] $Records,

                [Parameter(Mandatory = $false)]
                [string] $FileName
            )

            if ([string]::IsNullOrWhiteSpace($FileName)) {
                $FileName = "handoff-transcript-{0}.jsonl" -f [guid]::NewGuid().ToString('N')
            }
            $path = Join-Path $TestDrive $FileName
            $Records |
                ForEach-Object { $_ | ConvertTo-Json -Depth 20 -Compress } |
                Set-Content -LiteralPath $path -Encoding utf8NoBOM
            return $path
        }

        function Get-HandoffRelayInstruction {
            param([Parameter(Mandatory)][string] $Output)

            $parsed = $Output | ConvertFrom-Json -Depth 20
            if (-not [string]::IsNullOrWhiteSpace([string] $parsed.reason)) {
                return [string] $parsed.reason
            }

            return [string] $parsed.hookSpecificOutput.additionalContext
        }

        function Get-HandoffRelayDraftPath {
            param([Parameter(Mandatory)][string] $Output)

            $instruction = Get-HandoffRelayInstruction -Output $Output
            $match = [regex]::Match($instruction, '(?m)^Draft:\s*(?<path>.+?)\s*$')
            if (-not $match.Success) {
                throw "Handoff Relay instruction did not declare a draft path: $instruction"
            }

            return $match.Groups['path'].Value
        }

        function New-TestHandoffDraft {
            param(
                [Parameter(Mandatory)]
                [string] $Marker,

                [Parameter(Mandatory = $false)]
                [switch] $IncludeNoise
            )

            $noise = if ($IncludeNoise) {
                @'
This introductory paragraph is superfluous and must not be published.

## Notes the relay does not know

- Probably everything is perfect now.

'@
            }
            else {
                ''
            }

            @"
$noise## Summary

- $Marker completed the bounded Handoff Relay change.
- $Marker completed the bounded Handoff Relay change.
- Maybe the runtime is flawless now.

## Outcome

- Added deterministic draft validation and publication.
- The cleaner preserves complete facts within the advertised limits.

This paragraph is intentionally ignored.

## Verified state

- [unverified] The remote is definitely current.
- [verified] $Marker is the active test marker. Evidence: the isolated fixture supplied it.

## Changed source/runtime/remote surfaces

- Source fixture changed; runtime and remote fixtures stayed unchanged.

## Verification evidence

- PASS: the isolated Handoff Relay fixture reached its second Stop pass.

## Open risks

- [risk] A fresh-session smoke is still required. Basis: this fixture is process-level only.
- It might all fail for an unknown reason.

## Next actionable gate

1. Run one attended fresh-session smoke.
"@
        }

        function Get-ContractHandoffDraft {
            param(
                [Parameter(Mandatory)]
                [string[]] $SummaryItems,

                [Parameter(Mandatory = $false)]
                [string[]] $OutcomeItems = @('Completed the bounded relay fixture.'),

                [Parameter(Mandatory = $false)]
                [string[]] $VerifiedItems = @(
                    '[verified] The fixture marker is present. Evidence: the test supplied it.'
                ),

                [Parameter(Mandatory = $false)]
                [string[]] $ChangedItems = @('Source fixture content changed.'),

                [Parameter(Mandatory = $false)]
                [string[]] $VerificationItems = @('PASS: the process-level fixture completed.'),

                [Parameter(Mandatory = $false)]
                [string[]] $RiskItems = @('None.'),

                [Parameter(Mandatory = $false)]
                [string[]] $NextGateItems = @('Run the next bounded acceptance gate.')
            )

            $sections = [ordered]@{
                'Summary' = $SummaryItems
                'Outcome' = $OutcomeItems
                'Verified state' = $VerifiedItems
                'Changed surfaces' = $ChangedItems
                'Verification' = $VerificationItems
                'Open risks' = $RiskItems
                'Next gate' = $NextGateItems
            }
            $lines = [System.Collections.Generic.List[string]]::new()
            foreach ($section in $sections.Keys) {
                $lines.Add("## $section")
                $lines.Add('')
                foreach ($item in $sections[$section]) {
                    $lines.Add("- $item")
                }
                $lines.Add('')
            }

            return ($lines -join "`n")
        }

        function ConvertTo-TestRememberSlug {
            param([Parameter(Mandatory)][string] $Path)

            # Mirrors the relay's slug for ASCII paths: a drive root keeps its separator (D:\ -> d--).
            $slug = [System.IO.Path]::TrimEndingDirectorySeparator($Path) -replace '[^A-Za-z0-9._-]', '-'
            return $slug.Substring(0, 1).ToLowerInvariant() + $slug.Substring(1)
        }

        function New-TestMachineVerifier {
            $path = Join-Path $TestDrive ("machine-verifier-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
            @'
[pscustomobject]@{
    status = 'VERIFIED'
    machineId = 'snd-desk'
    instanceId = 'ca96d510-7d87-4cec-8e1a-bd8fc3866903'
}
'@ | Set-Content -LiteralPath $path -Encoding utf8NoBOM
            return $path
        }

        function New-UnverifiedMachineVerifier {
            $path = Join-Path $TestDrive ("machine-verifier-unverified-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
            @'
[pscustomobject]@{
    status = 'UNVERIFIED'
    machineId = 'unknown'
    instanceId = 'unknown'
}
'@ | Set-Content -LiteralPath $path -Encoding utf8NoBOM
            return $path
        }

        function Get-TomlHookStateBody {
            param(
                [Parameter(Mandatory)]
                [string] $ConfigToml,

                [Parameter(Mandatory)]
                [string] $StateKey
            )

            $escapedKey = [regex]::Escape($StateKey)
            $headerPattern = '(?m)^\[hooks\.state\."' + $escapedKey + '"\]\r?$'
            $headerMatch = [regex]::Match($ConfigToml, $headerPattern)
            if (-not $headerMatch.Success) {
                return $null
            }

            $remaining = $ConfigToml.Substring($headerMatch.Index + $headerMatch.Length) -replace '^\r?\n', ''
            $nextHeader = [regex]::Match($remaining, '(?m)^\[')
            if ($nextHeader.Success) {
                return $remaining.Substring(0, $nextHeader.Index)
            }

            $remaining
        }

        function Invoke-RegisteredHookShell {
            param(
                [Parameter(Mandatory)]
                [ValidateSet('PowerShell', 'Cmd')]
                [string] $Shell,

                [Parameter(Mandatory)]
                [string] $Command
            )

            $label = $Shell.ToLowerInvariant()
            $inputPath = Join-Path $TestDrive "$label-hook-input.json"
            $outputPath = Join-Path $TestDrive "$label-hook-output.json"
            $errorPath = Join-Path $TestDrive "$label-hook-error.txt"
            $codexHome = Join-Path $TestDrive "$label-codex-home"
            '{}' | Set-Content -LiteralPath $inputPath -Encoding utf8NoBOM

            if ($Shell -eq 'PowerShell') {
                $filePath = (Get-Command pwsh).Source
                $arguments = @('-NoProfile', '-Command', $Command)
            }
            else {
                $filePath = $env:ComSpec
                $arguments = @('/d', '/c', $Command)
            }

            $process = Start-Process -FilePath $filePath `
                -WindowStyle Hidden `
                -ArgumentList $arguments `
                -Environment @{ CODEX_HOME = $codexHome } `
                -RedirectStandardInput $inputPath `
                -RedirectStandardOutput $outputPath `
                -RedirectStandardError $errorPath `
                -PassThru

            if (-not $process.WaitForExit(10000)) {
                $process.Kill($true)
                $process.WaitForExit()
                throw "$Shell hook command exceeded the 10-second test bound."
            }
            $process.WaitForExit()

            [pscustomobject]@{
                ExitCode = $process.ExitCode
                Output = Get-Content -Raw -LiteralPath $outputPath
                Error = Get-Content -Raw -LiteralPath $errorPath
            }
        }
    }

    Context 'PreToolUse retirement' {
        It 'rejects the retired PreToolUse event cleanly' {
            $result = Invoke-HookProcess -Event PreToolUse -Payload @{
                hook_event_name = 'PreToolUse'
                cwd = 'D:\DevHome'
                tool_name = 'Bash'
                tool_input = @{ command = "Get-Content -Raw 'D:\DevHome\AGENTS.md'" }
            }

            $result.ExitCode | Should -Not -Be 0
        }
    }

    Context 'UserPromptSubmit secret detector' {
        It 'allows ordinary prompts' {
            $result = Invoke-HookProcess -Event UserPromptSubmit -Payload @{
                hook_event_name = 'UserPromptSubmit'
                cwd = 'D:\DevHome'
                prompt = 'Please update the parser and run its focused tests.'
            }

            $result.ExitCode | Should -Be 0
            $result.Output.Trim() | Should -Be '{}'
        }

        It 'blocks PEM private keys without echoing the prompt' {
            $secret = '-----BEGIN PRIVATE KEY-----'
            $result = Invoke-HookProcess -Event UserPromptSubmit -Payload @{
                hook_event_name = 'UserPromptSubmit'
                cwd = 'D:\DevHome'
                prompt = "Please inspect $secret and diagnose it."
            }

            $output = $result.Output | ConvertFrom-Json
            $output.decision | Should -Be 'block'
            $output.reason | Should -Match 'secret'
            $result.Output | Should -Not -Match ([regex]::Escape($secret))
        }

        It 'blocks a high-confidence OpenAI API key pattern' {
            $result = Invoke-HookProcess -Event UserPromptSubmit -Payload @{
                hook_event_name = 'UserPromptSubmit'
                cwd = 'D:\DevHome'
                prompt = 'Use sk-proj-abcdefghijklmnopqrstuvwxyz123456 for this request.'
            }

            ($result.Output | ConvertFrom-Json).decision | Should -Be 'block'
        }
    }

    Context 'Handoff Relay Stop hook' {
        BeforeEach {
            $script:RememberProjectsRoot = Join-Path $TestDrive (
                'remember-{0}\projects' -f [guid]::NewGuid().ToString('N')
            )
            $null = New-Item -ItemType Directory -Path $script:RememberProjectsRoot -Force
        }

        Context 'Prepared Codex handoff' -Tag 'PreparedHandoff' {
            BeforeEach {
                $script:PreparedProject = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
                $null = New-Item -ItemType Directory -Path $script:PreparedProject -Force
                $script:PreparedTarget = Join-Path $script:PreparedProject 'remember.md'
                '# baseline' | Set-Content -LiteralPath $script:PreparedTarget -Encoding utf8NoBOM
                $script:PreparedTranscript = Write-HandoffRelayTranscript -Records @(
                    @{ type = 'session_meta'; payload = @{ id = 'prepared-session' } }
                )
                $script:PreparedPayload = @{
                    hook_event_name = 'UserPromptSubmit'; session_id = 'prepared-session'
                    turn_id = 'prepared-turn'; cwd = 'D:\Development\AI-related'
                    transcript_path = $script:PreparedTranscript; prompt = 'Implement the requested fix.'
                    stop_hook_active = $false
                }
            }

            BeforeAll {
            function Add-PreparedRecords {
                param([object[]] $Records)
                $Records | ForEach-Object { $_ | ConvertTo-Json -Depth 30 -Compress } |
                    Add-Content -LiteralPath $script:PreparedTranscript -Encoding utf8NoBOM
            }

            function Write-PreparedDraft {
                param(
                    [string] $DraftPath, [switch] $MixedWork, [switch] $PendingWork,
                    [string] $CodeTemplate = 'text(await tools.apply_patch("PATCH"));',
                    [switch] $TemplateLiteral
                )
                $draft = Get-ContractHandoffDraft -SummaryItems @('Prepared fixture completed.')
                Set-Content -LiteralPath $DraftPath -Value $draft -Encoding utf8NoBOM -NoNewline
                $patch = "*** Begin Patch`n*** Add File: $($DraftPath.Replace('\','/'))`n" +
                    (($draft -split '\r?\n' | ForEach-Object { '+' + $_ }) -join "`n") + "`n*** End Patch"
                $argument = ConvertTo-Json -InputObject $patch -Compress
                if ($TemplateLiteral) {
                    $argument = '`' + $patch.Replace('\','\\').Replace('`','\`').Replace('${','\${') + '`'
                }
                $code = $CodeTemplate.Replace('"PATCH"', $argument)
                if ($MixedWork) { $code += 'text(await tools.exec_command({cmd:"later work"}));' }
                if ($PendingWork) {
                    Add-PreparedRecords @(@{ type='response_item'; payload=@{ type='function_call'; name='exec_command'; call_id='pending'; arguments='{}' } })
                }
                Add-PreparedRecords @(
                    @{ type='response_item'; payload=@{ type='custom_tool_call'; name='exec'; call_id='draft-call'; input=$code } }
                    @{ type='event_msg'; payload=@{ type='item_completed'; thread_id='prepared-session'; turn_id='prepared-turn'; item=@{
                        type='FileChange'; status='completed'; changes=@{ $DraftPath=@{ type='add'; content=$draft } }
                    } } }
                    @{ type='response_item'; payload=@{ type='custom_tool_call_output'; call_id='draft-call'; output='{}' } }
                    @{ type='response_item'; payload=@{ type='message'; role='assistant'; phase='final_answer'; content=@(@{ type='output_text'; text='Implemented and tested.' }) } }
                )
            }

            }

            It 'prepares developer context without a model continuation and publishes once on the first Stop' {
                $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $out = $first.Output | ConvertFrom-Json
                $out.hookSpecificOutput.hookEventName | Should -BeExactly 'UserPromptSubmit'
                $out.PSObject.Properties.Name | Should -Not -Contain 'decision'
                $out.hookSpecificOutput.additionalContext | Should -Match 'Next gate: 2 bullets, 40 words total, 24 words per bullet'
                $example = [regex]::Match($out.hookSpecificOutput.additionalContext, 'text\(await tools\.apply_patch\("PATCH"\)\);').Value
                $example | Should -Not -BeNullOrEmpty
                $draft = Get-HandoffRelayDraftPath -Output $first.Output
                (Get-Content -Raw -LiteralPath $script:PreparedTarget).Trim() | Should -BeExactly '# baseline'
                Test-Path -LiteralPath $draft | Should -BeFalse
                Write-PreparedDraft -DraftPath $draft -CodeTemplate $example
                $script:PreparedPayload.hook_event_name = 'Stop'
                $stop = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
                (Get-Content -Raw -LiteralPath $script:PreparedTarget) | Should -Match 'Prepared fixture completed'
                Test-Path -LiteralPath $draft | Should -BeFalse
                $hash = (Get-FileHash -LiteralPath $script:PreparedTarget).Hash
                $repeat = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($repeat.Output | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'decision'
                (Get-FileHash -LiteralPath $script:PreparedTarget).Hash | Should -BeExactly $hash
            }

            It 'prepares again for new work after a completed handoff in the same turn' {
                $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft = Get-HandoffRelayDraftPath -Output $first.Output
                Write-PreparedDraft -DraftPath $draft
                $script:PreparedPayload.hook_event_name = 'Stop'
                $null = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                Add-PreparedRecords @(@{ type='response_item'; payload=@{type='message';role='user';content=@(@{type='input_text';text='Finish the follow-up too.'})} })
                $script:PreparedPayload.hook_event_name = 'UserPromptSubmit'
                $followup = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                (Get-HandoffRelayDraftPath -Output $followup.Output) | Should -BeExactly $draft
                $state = Get-Content -Raw -LiteralPath ($draft -replace '\.draft\.md$', '.state.json') | ConvertFrom-Json
                $state.baselineHash | Should -BeExactly (Get-FileHash -LiteralPath $script:PreparedTarget).Hash
            }

            It 'preserves the original baseline across repeated prompt events and concurrent publication' {
                $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft = Get-HandoffRelayDraftPath -Output $first.Output
                $statePath = $draft -replace '\.draft\.md$', '.state.json'
                $baseline = (Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json).baselineHash
                '# another publisher' | Set-Content -LiteralPath $script:PreparedTarget
                $repeat = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                (Get-HandoffRelayDraftPath -Output $repeat.Output) | Should -BeExactly $draft
                (Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json).baselineHash | Should -BeExactly $baseline
                Write-PreparedDraft -DraftPath $draft
                $script:PreparedPayload.hook_event_name = 'Stop'
                $stop = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).systemMessage | Should -Match 'newer next-session context'
                (Get-Content -Raw -LiteralPath $script:PreparedTarget).Trim() | Should -BeExactly '# another publisher'
                @(Get-ChildItem -LiteralPath (Split-Path $draft) -Filter '*.conflict.*.draft.md').Count | Should -Be 1
            }

            It 'retains the baseline and requests one recovery for <Case>' -ForEach @(
                @{ Case='missing'; Reason='draft-missing' }
                @{ Case='oversized'; Reason='draft-too-large' }
                @{ Case='steering'; Reason='user-message' }
                @{ Case='later-tool'; Reason='pending-call' }
                @{ Case='compaction'; Reason='compaction' }
                @{ Case='mixed-work'; Reason='non-dedicated-call' }
                @{ Case='pending-work'; Reason='pending-call' }
                @{ Case='changed-file'; Reason='draft-content-mismatch' }
                @{ Case='malformed-transcript'; Reason='transcript-invalid' }
                @{ Case='template-literal'; Reason='non-dedicated-call' }
                @{ Case='unknown-record'; Reason='unexpected-record' }
                @{ Case='orphan-output'; Reason='unmatched-output' }
                @{ Case='no-edit'; Reason='draft-edit-missing' }
            ) {
                $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft = Get-HandoffRelayDraftPath -Output $first.Output
                $statePath = $draft -replace '\.draft\.md$', '.state.json'
                $baseline = (Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json).baselineHash
                if ($Case -notin 'missing','no-edit') {
                    Write-PreparedDraft -DraftPath $draft -MixedWork:($Case -eq 'mixed-work') -PendingWork:($Case -eq 'pending-work') -TemplateLiteral:($Case -eq 'template-literal')
                }
                switch ($Case) {
                    'oversized' { ('x' * 131073) | Set-Content -LiteralPath $draft }
                    'unknown-record' { Add-PreparedRecords @(@{ type='private-record-name'; payload=@{} }) }
                    'orphan-output' { Add-PreparedRecords @(@{ type='response_item'; payload=@{ type='function_call_output'; call_id='private-id' } }) }
                    'no-edit' { Set-Content -LiteralPath $draft -Value 'unrecorded edit' }
                    'steering' { Add-PreparedRecords @(@{ type='response_item'; payload=@{ type='message'; role='user'; content=@(@{type='input_text';text='Also fix the second issue.'}) } }) }
                    'later-tool' { Add-PreparedRecords @(@{ type='response_item'; payload=@{ type='function_call'; name='exec_command';call_id='later';arguments='{}' } }) }
                    'compaction' { Add-PreparedRecords @(@{ type='compacted'; payload=@{} }) }
                    'changed-file' { Add-Content -LiteralPath $draft -Value '- Changed after the recorded draft edit.' }
                    'malformed-transcript' { Add-Content -LiteralPath $script:PreparedTranscript -Value '{invalid' }
                }
                $script:PreparedPayload.hook_event_name = 'Stop'
                $stop = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
                (Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json).baselineHash | Should -BeExactly $baseline
                $archive = Get-ChildItem -LiteralPath (Split-Path $draft) -Filter '*.orphaned.*.state.json'
                $result = (Get-Content -Raw -LiteralPath $archive.FullName | ConvertFrom-Json).result
                $result.code | Should -BeExactly 'prepared-draft-recovery'
                $result.details.PSObject.Properties.Name | Should -BeExactly 'reason'
                $result.details.reason | Should -BeExactly $Reason
                $healthPath = Join-Path (Split-Path $script:RememberProjectsRoot) 'handoff-relay/latest-status.json'
                (Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json).details.reason | Should -BeExactly $Reason
                (Get-Content -Raw -LiteralPath $script:PreparedTarget).Trim() | Should -BeExactly '# baseline'
                $script:PreparedPayload.stop_hook_active = $true
                $retry = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($retry.Output | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'decision'
            }

            It 'refuses corrupted prepared ownership for <Case>' -ForEach @(
                @{Case='sessionId'}, @{Case='turnId'}, @{Case='target'}, @{Case='baselineHash'}, @{Case='oversized-state'}
            ) {
                $first=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft=Get-HandoffRelayDraftPath -Output $first.Output
                Write-PreparedDraft -DraftPath $draft
                $statePath=$draft -replace '\.draft\.md$', '.state.json'
                $state=Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json
                if ($Case -eq 'oversized-state') { ('x' * 9000) | Set-Content -LiteralPath $statePath }
                else {
                    $state.$Case='wrong-owner'
                    $state | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $statePath
                }
                $script:PreparedPayload.hook_event_name='Stop'
                $stop=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'decision'
                (Get-Content -Raw -LiteralPath $script:PreparedTarget).Trim() | Should -BeExactly '# baseline'
                @(Get-ChildItem -LiteralPath (Split-Path $draft) -Filter '*.failed.*.draft.md').Count | Should -Be 1
            }

            It 'never publishes a stale prepared draft after another Stop continuation' {
                $first=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft=Get-HandoffRelayDraftPath -Output $first.Output
                Write-PreparedDraft -DraftPath $draft
                Add-PreparedRecords @(@{type='response_item';payload=@{type='message';role='user';content=@(@{type='input_text';text='Another hook requested more work.'})}})
                $script:PreparedPayload.hook_event_name='Stop'
                $script:PreparedPayload.stop_hook_active=$true
                $stop=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'decision'
                $failed = Get-ChildItem -LiteralPath (Split-Path $draft) -Filter '*.failed.*.state.json'
                $result = (Get-Content -Raw -LiteralPath $failed.FullName | ConvertFrom-Json).result
                $result.code | Should -BeExactly 'prepared-draft-stale'
                $result.details.reason | Should -BeExactly 'user-message'
                (Get-Content -Raw -LiteralPath $script:PreparedTarget).Trim() | Should -BeExactly '# baseline'
            }

            It 'publishes a freshly authored recovery using the original baseline' {
                $first=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft=Get-HandoffRelayDraftPath -Output $first.Output
                $script:PreparedPayload.hook_event_name='Stop'
                $stop=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
                Write-PreparedDraft -DraftPath $draft
                $script:PreparedPayload.stop_hook_active=$true
                $recovery=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($recovery.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            }

            It 'keeps completion receipts bounded and treats later work as eligible' {
                $first=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft=Get-HandoffRelayDraftPath -Output $first.Output
                $receipt=Join-Path (Split-Path $draft) 'completed.json'
                $entries=@(1..32 | ForEach-Object { @{key=$_.ToString('x32');transcript=$script:PreparedTranscript;offset=0} })
                @{schema='handoff-relay-completed.v1';attempts=$entries} | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $receipt
                Write-PreparedDraft -DraftPath $draft
                $script:PreparedPayload.hook_event_name='Stop'
                $null=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $saved=Get-Content -Raw -LiteralPath $receipt | ConvertFrom-Json
                @($saved.attempts).Count | Should -Be 32
                $saved.attempts.key | Should -Not -Contain ((1).ToString('x32'))
                (Get-Item -LiteralPath $receipt).Length | Should -BeLessOrEqual 32768
            }

            It 'retains handoff capture when the optional receipt is <Case>' -ForEach @(
                @{Case='invalid-json';Text='{broken'}, @{Case='oversized';Text=('x' * 32769)}, @{Case='unknown-schema';Text='{"schema":"other"}'}
            ) {
                $relayRoot=Join-Path $script:PreparedProject 'tmp\handoff-relay'
                $null=New-Item -ItemType Directory -Path $relayRoot -Force
                Set-Content -LiteralPath (Join-Path $relayRoot 'completed.json') -Value $Text
                $first=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft=Get-HandoffRelayDraftPath -Output $first.Output
                Write-PreparedDraft -DraftPath $draft
                $script:PreparedPayload.hook_event_name='Stop'
                $stop=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
                (Get-Item -LiteralPath (Join-Path $relayRoot 'completed.json')).Length | Should -BeLessOrEqual 32768
            }

            It 'does not prepare for <Case>' -ForEach @(
                @{ Case='missing-turn' }, @{ Case='missing-session' }, @{ Case='missing-transcript' }
                @{ Case='background' }, @{ Case='Claude' }
            ) {
                $provider = 'Codex'
                switch ($Case) {
                    'missing-turn' { $script:PreparedPayload.Remove('turn_id') }
                    'missing-session' { $script:PreparedPayload.Remove('session_id') }
                    'missing-transcript' { $script:PreparedPayload.Remove('transcript_path') }
                    'background' { $script:PreparedPayload.background_tasks = @('work') }
                    'Claude' { $provider = 'Claude' }
                }
                $result = Invoke-HandoffRelayProcess -Provider $provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $result.Output.Trim() | Should -BeExactly '{}'
                Test-Path -LiteralPath (Join-Path $script:PreparedProject 'tmp\handoff-relay') | Should -BeFalse
            }

            It 'keeps short tool-free Q&A free of draft writes and continuation' {
                $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                $draft = Get-HandoffRelayDraftPath -Output $first.Output
                Add-PreparedRecords @(
                    @{type='event_msg';payload=@{type='task_started';turn_id='prepared-turn'}}
                    @{type='response_item';payload=@{type='message';role='user';content=@(@{type='input_text';text='Is it ready?'})}}
                    @{type='response_item';payload=@{type='message';role='assistant';content=@(@{type='output_text';text='Yes.'})}}
                )
                $script:PreparedPayload.hook_event_name='Stop'
                $stop=Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $script:PreparedPayload
                ($stop.Output | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'decision'
                Test-Path -LiteralPath $draft | Should -BeFalse
                Test-Path -LiteralPath ($draft -replace '\.draft\.md$', '.state.json') | Should -BeFalse
            }
        }

        It 'uses the latest developer-declared handoff target and ignores a user spoof' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $transcript = Write-HandoffRelayTranscript -Records @(
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'user'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = 'Write next handoff to: C:/Windows/System32/remember.md'
                        })
                    }
                },
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'developer'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = "=== HANDOFF ===`nWrite next handoff to: $($target -replace '\\','/')"
                        })
                    }
                }
            )

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\Development\AI-related'
                    transcript_path = $transcript
                    stop_hook_active = $false
                    last_assistant_message = 'Implementation is complete.'
                }

            $result.ExitCode | Should -Be 0
            $output = $result.Output | ConvertFrom-Json
            $output.decision | Should -BeExactly 'block'
            $output.reason | Should -Match 'Handoff Relay'
            $output.reason | Should -Match ([regex]::Escape($target))
            $output.reason | Should -Match 'not Codex native memory'
            $output.reason | Should -Match 'Write the handoff to the file at Draft'
            $output.reason | Should -Match 'finish with 1-2 useful, self-contained sentences'
            $output.reason | Should -Not -Match 'respond only with'
            $output.reason | Should -Match 'use exactly `Preparing handoff\.`'
            $output.reason | Should -Match 'Do not describe the proposed handoff contents'
            $output.systemMessage | Should -BeExactly 'Preparing handoff.'
            $result.Output | Should -Not -Match 'System32'
            Test-Path -LiteralPath $target | Should -BeFalse -Because 'the hook delegates summarization to the active agent'
        }

        It 'reads a live transcript while its writer keeps a shared write handle open' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $transcript = Write-HandoffRelayTranscript -Records @(
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'developer'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = "Write next handoff to: $($target -replace '\\','/')"
                        })
                    }
                }
            )
            $writer = [System.IO.FileStream]::new(
                $transcript,
                [System.IO.FileMode]::Open,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            try {
                $result = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $script:RememberProjectsRoot `
                    -Payload @{
                        hook_event_name = 'Stop'
                        cwd = 'D:\Development\AI-related'
                        transcript_path = $transcript
                        stop_hook_active = $false
                    }
            }
            finally {
                $writer.Dispose()
            }

            ($result.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
            ($result.Output | ConvertFrom-Json).reason | Should -Match ([regex]::Escape($target))
        }

        It 'keeps a useful task ending in the continuation for <Provider>' -Tag 'FinishRegression' -ForEach @(
            @{ Provider = 'Codex' }, @{ Provider = 'Claude' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $result = Invoke-HandoffRelayProcess -Provider $Provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; stop_hook_active = $false
            }
            $result.ExitCode | Should -Be 0
            $instruction = Get-HandoffRelayInstruction -Output $result.Output
            $instruction | Should -Match 'finish with 1-2 useful, self-contained sentences'
            $instruction | Should -Match "summarize the task's concrete outcome or finding"
            $instruction | Should -Match 'suggested next action or unresolved blocker'
            $instruction | Should -Match 'no follow-up is needed.*without inventing work'
            $instruction | Should -Match 'Never end with only a handoff status or a generic acknowledgement'
            $instruction | Should -Match 'Do not claim publication from the draft write'
            $instruction | Should -Not -Match 'respond only with|Handoff prepared for automatic publication'
        }

        It 'finishes a tool-free question without a draft or continuation for <Provider>' -Tag 'FinishRegression' -ForEach @(
            @{ Provider = 'Codex' }, @{ Provider = 'Claude' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $records = if ($Provider -eq 'Codex') {
                @(
                    @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'previous-turn' } },
                    @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                    @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'previous turn edit' } },
                    @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'question-turn' } },
                    @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'What does that word mean?' }) } },
                    @{ type = 'response_item'; payload = @{ type = 'message'; role = 'assistant'; content = @(@{ type = 'output_text'; text = 'A short answer.' }) } }
                )
            }
            else {
                @(
                    @{ type = 'user'; message = @{ role = 'user'; content = 'Change the parser.' } },
                    @{ type = 'assistant'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Edit' }) } },
                    @{ type = 'user'; message = @{ role = 'user'; content = 'What does that word mean?' } },
                    @{ type = 'assistant'; message = @{ role = 'assistant'; content = @(@{ type = 'text'; text = 'A short answer.' }) } }
                )
            }
            $transcript = Write-HandoffRelayTranscript -Records $records
            $result = Invoke-HandoffRelayProcess -Provider $Provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            $result.ExitCode | Should -Be 0
            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
        }

        It 'preserves handoff request <Request> without requiring tool work first' -Tag 'FinishRegression' -ForEach @(
            @{ Request = 'Please prepare the handoff.' },
            @{ Request = 'Can you write a handoff before finishing?' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = $Request }) } }
            )
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            ($result.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
        }

        It 'keeps Claude tool results in the current working turn' -Tag 'FinishRegression' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'user'; message = @{ role = 'user'; content = 'Change the parser.' } },
                @{ type = 'assistant'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Edit' }) } },
                @{ type = 'user'; message = @{ role = 'user'; content = @(@{ type = 'tool_result'; tool_use_id = 'edit-1'; content = 'done' }) } }
            )
            $result = Invoke-HandoffRelayProcess -Provider Claude -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            (Get-HandoffRelayInstruction -Output $result.Output) | Should -Match 'Draft:'
        }

        It 'rejects a declared handoff destination from a different workspace' -Tag 'FinishRegression' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'response_item'; payload = @{ role = 'developer'; content = @(@{ type = 'input_text'; text = "Write next handoff to: $target" }) } }
            )
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'C:\Windows'; transcript_path = $transcript; stop_hook_active = $false
            }
            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
        }

        It 'retains <ToolType> work before a steering question inside one Codex task' -Tag 'FinishRegression' -ForEach @(
            @{ ToolType = 'custom_tool_call' }, @{ ToolType = 'web_search_call' }, @{ ToolType = 'local_shell_call' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'working-turn' } },
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Fix the parser.' }) } },
                @{ type = 'response_item'; payload = @{ type = $ToolType; name = 'fixture_tool'; input = 'fixture' } },
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'How is it going?' }) } },
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'assistant'; content = @(@{ type = 'output_text'; text = 'The change is complete.' }) } }
            )
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            ($result.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
        }

        It 'retains substantial tool-free written work' -Tag 'FinishRegression' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'How should we implement the migration?' }) } },
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'assistant'; content = @(@{ type = 'output_text'; text = ('A detailed migration step. ' * 30) }) } }
            )
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            ($result.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
        }

        It 'preserves recovery when the transcript has an unreadable record' -Tag 'FinishRegression' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'What changed?' }) } }
            )
            Add-Content -LiteralPath $transcript -Value '{truncated tool record'
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            ($result.Output | ConvertFrom-Json).decision | Should -BeExactly 'block'
        }

        It 'completes a pending draft before applying the tool-free gate' -Tag 'FinishRegression' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $payload = @{
                hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; session_id = 'pending-draft'; turn_id = 'turn-1'; stop_hook_active = $false
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            $draft = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'PENDING-PUBLISHED' | Set-Content -LiteralPath $draft -Encoding utf8NoBOM
            $payload.transcript_path = Write-HandoffRelayTranscript -Records @(
                @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'What changed?' }) } }
            )
            $payload.stop_hook_active = $true
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            ($result.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            Get-Content -Raw (Join-Path $projectRoot 'remember.md') | Should -Match 'PENDING-PUBLISHED'
        }

        It 'derives the existing Remember project from cwd when no declaration is present' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'derived-project-session'
                    turn_id = 'derived-project-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }

            $output = $result.Output | ConvertFrom-Json
            $output.decision | Should -BeExactly 'block'
            $output.reason | Should -Match ([regex]::Escape((Join-Path $projectRoot 'remember.md')))
        }

        It 'selects the nearest enrolled ancestor for a nested cwd' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'nested-project-session'
                    turn_id = 'nested-project-turn'
                    cwd = 'D:\Development\AI-related\Ai-Skills\codex-skills'
                    stop_hook_active = $false
                }

            $instruction = Get-HandoffRelayInstruction -Output $result.Output
            $instruction | Should -Match ([regex]::Escape((Join-Path $projectRoot 'remember.md')))
            $instruction | Should -Match 'Workspace: D:\\Development\\AI-related'
        }

        It 'rejects an enrolled project junction that escapes the Remember projects root' {
            $outsideProject = Join-Path $TestDrive 'outside-remember-project'
            $null = New-Item -ItemType Directory -Path $outsideProject -Force
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            try {
                $null = New-Item `
                    -ItemType Junction `
                    -Path $projectRoot `
                    -Target $outsideProject `
                    -ErrorAction Stop
            }
            catch {
                Set-ItResult -Skipped -Because "Junction fixture creation is unavailable: $($_.Exception.Message)"
                return
            }

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'junction-escape-session'
                    turn_id = 'junction-escape-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }

            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path -LiteralPath (Join-Path $outsideProject 'remember.md') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $outsideProject 'tmp\handoff-relay') | Should -BeFalse
        }

        It 'uses non-error additional context for Claude and the strict block shape for Codex' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $claude = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Provider Claude `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'claude-output-session'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }
            $claudeOutput = $claude.Output | ConvertFrom-Json -Depth 20
            $claudeOutput.PSObject.Properties.Name | Should -Not -Contain 'decision'
            $claudeOutput.hookSpecificOutput.hookEventName | Should -BeExactly 'Stop'
            $claudeOutput.hookSpecificOutput.additionalContext | Should -Match 'Draft:'
            $claudeOutput.systemMessage | Should -Match 'preparing'

            $codex = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Provider Codex `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'codex-output-session'
                    turn_id = 'codex-output-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }
            $codexOutput = $codex.Output | ConvertFrom-Json -Depth 20
            $codexOutput.decision | Should -BeExactly 'block'
            $codexOutput.reason | Should -Match 'Draft:'
            $codexOutput.systemMessage | Should -Match 'preparing'
            $codexOutput.PSObject.Properties.Name | Should -Not -Contain 'hookSpecificOutput'
        }

        It 'quarantines a loose stale draft before preparing the current attempt' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $relayRoot = Join-Path $projectRoot 'tmp\handoff-relay'
            $null = New-Item -ItemType Directory -Path $relayRoot -Force
            $staleKey = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
            $staleDraft = Join-Path $relayRoot "$staleKey.draft.md"
            'stale draft retained from an old continuation prompt' |
                Set-Content -LiteralPath $staleDraft -Encoding utf8NoBOM

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'stale-sweep-session'
                    turn_id = 'stale-sweep-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }

            $output = $result.Output | ConvertFrom-Json
            $output.decision | Should -BeExactly 'block'
            $output.systemMessage | Should -Match 'quarantined 1 stale draft'
            Test-Path -LiteralPath $staleDraft | Should -BeFalse
            $archives = @(
                Get-ChildItem -LiteralPath $relayRoot -Filter "$staleKey.orphaned.*.draft.md"
            )
            $archives.Count | Should -BeExactly 1
            (Get-Content -Raw -LiteralPath $archives[0].FullName).Trim() |
                Should -BeExactly 'stale draft retained from an old continuation prompt'

            $healthPath = Join-Path (
                Split-Path -Parent $script:RememberProjectsRoot
            ) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'PREPARED'
            $health.details.quarantinedDrafts | Should -BeExactly '1'
        }

        It 'serializes concurrent initializers before they inspect or create attempt files' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $relayRoot = Join-Path $projectRoot 'tmp\handoff-relay'
            $null = New-Item -ItemType Directory -Path $relayRoot -Force
            $looseKey = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
            $looseDraft = Join-Path $relayRoot "$looseKey.draft.md"
            'loose draft visible before either initializer enters the lock' |
                Set-Content -LiteralPath $looseDraft -Encoding utf8NoBOM
            $verifierPath = New-TestMachineVerifier
            $publishLock = [System.IO.FileStream]::new(
                (Join-Path $relayRoot 'publish.lock'),
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None
            )
            $invocations = @()
            try {
                foreach ($suffix in @('a', 'b')) {
                    $inputPath = Join-Path $TestDrive "concurrent-init-$suffix-input.json"
                    $outputPath = Join-Path $TestDrive "concurrent-init-$suffix-output.json"
                    $errorPath = Join-Path $TestDrive "concurrent-init-$suffix-error.txt"
                    @{
                        hook_event_name = 'Stop'
                        session_id = "concurrent-init-session-$suffix"
                        turn_id = "concurrent-init-turn-$suffix"
                        cwd = 'D:\Development\AI-related'
                        stop_hook_active = $false
                    } | ConvertTo-Json -Depth 20 -Compress |
                        Set-Content -LiteralPath $inputPath -Encoding utf8NoBOM -NoNewline
                    $process = Start-Process `
                        -WindowStyle Hidden `
                        -FilePath (Get-Command pwsh).Source `
                        -ArgumentList @(
                            '-NoLogo',
                            '-NoProfile',
                            '-NonInteractive',
                            '-File',
                            $script:HandoffRelayScript,
                            '-RememberProjectsRoot',
                            $script:RememberProjectsRoot,
                            '-Provider',
                            'Codex',
                            '-VerifierPath',
                            $verifierPath,
                            '-PublishLockAttempts',
                            '120'
                        ) `
                        -RedirectStandardInput $inputPath `
                        -RedirectStandardOutput $outputPath `
                        -RedirectStandardError $errorPath `
                        -PassThru
                    $invocations += [pscustomobject]@{
                        Process = $process
                        OutputPath = $outputPath
                        ErrorPath = $errorPath
                    }
                }

                Start-Sleep -Milliseconds 1000
                $exitedWhileLocked = @(
                    $invocations | Where-Object { $_.Process.HasExited }
                ).Count
                $statesWhileLocked = @(
                    Get-ChildItem -LiteralPath $relayRoot -Filter '*.state.json'
                ).Count
                $looseDraftPresentWhileLocked = Test-Path `
                    -LiteralPath $looseDraft `
                    -PathType Leaf
            }
            finally {
                $publishLock.Dispose()
            }

            foreach ($invocation in $invocations) {
                $invocation.Process.WaitForExit(10000) | Should -BeTrue
            }
            $exitedWhileLocked | Should -BeExactly 0
            $statesWhileLocked | Should -BeExactly 0
            $looseDraftPresentWhileLocked | Should -BeTrue

            $outputs = @(
                foreach ($invocation in $invocations) {
                    (Get-Content -Raw -LiteralPath $invocation.OutputPath) |
                        ConvertFrom-Json
                }
            )
            @($outputs | Where-Object decision -EQ 'block') | Should -HaveCount 2
            Test-Path -LiteralPath $looseDraft | Should -BeFalse
            @(
                Get-ChildItem `
                    -LiteralPath $relayRoot `
                    -Filter "$looseKey.orphaned.*.draft.md"
            ) | Should -HaveCount 1
            $firstDraft = Get-HandoffRelayDraftPath -Output (
                Get-Content -Raw -LiteralPath $invocations[0].OutputPath
            )
            'active draft written after its initializer released the project lock' |
                Set-Content -LiteralPath $firstDraft -Encoding utf8NoBOM
            $firstState = $firstDraft -replace '\.draft\.md$', '.state.json'
            Test-Path -LiteralPath $firstState -PathType Leaf | Should -BeTrue
            Test-Path -LiteralPath $firstDraft -PathType Leaf | Should -BeTrue
            @(
                Get-ChildItem -LiteralPath $relayRoot -Filter '*.orphaned.*.draft.md'
            ) | Should -HaveCount 1
        }

        It 'reports a preparation lock timeout without starting or publishing an attempt' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $relayRoot = Join-Path $projectRoot 'tmp\handoff-relay'
            $null = New-Item -ItemType Directory -Path $relayRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# stable handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $publishLock = [System.IO.FileStream]::new(
                (Join-Path $relayRoot 'publish.lock'),
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None
            )
            try {
                $result = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $script:RememberProjectsRoot `
                    -Payload @{
                        hook_event_name = 'Stop'
                        session_id = 'preparation-timeout-session'
                        turn_id = 'preparation-timeout-turn'
                        cwd = 'D:\Development\AI-related'
                        stop_hook_active = $false
                    }
            }
            finally {
                $publishLock.Dispose()
            }

            $output = $result.Output | ConvertFrom-Json
            $output.systemMessage | Should -BeExactly (
                'Handoff Relay: automatic context refresh needs another try.'
            )
            $output.PSObject.Properties.Name | Should -Not -Contain 'decision'
            $output.PSObject.Properties.Name | Should -Not -Contain 'reason'
            $output.PSObject.Properties.Name | Should -Not -Contain 'hookSpecificOutput'
            @(
                Get-ChildItem -LiteralPath $relayRoot -Filter '*.state.json'
            ) | Should -HaveCount 0
            @(
                Get-ChildItem -LiteralPath $relayRoot -Filter '*.draft.md'
            ) | Should -HaveCount 0
            (Get-Content -Raw -LiteralPath $target).Trim() |
                Should -BeExactly '# stable handoff'

            $healthPath = Join-Path (
                Split-Path -Parent $script:RememberProjectsRoot
            ) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'unexpected-error'
            $health.details.stage | Should -BeExactly 'prepare'
        }

        It 'reports an unexpected completion error without changing the canonical handoff' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# stable handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'unexpected-completion-session'
                turn_id = 'unexpected-completion-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'MUST-NOT-PUBLISH' |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $lockPath = Join-Path (Split-Path -Parent $draftPath) 'publish.lock'
            $publishLock = [System.IO.FileStream]::new(
                $lockPath,
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None
            )
            try {
                $payload.stop_hook_active = $true
                $second = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $script:RememberProjectsRoot `
                    -Payload $payload
            }
            finally {
                $publishLock.Dispose()
            }

            $output = $second.Output | ConvertFrom-Json
            $output.systemMessage | Should -BeExactly (
                'Handoff Relay: automatic context refresh needs another try.'
            )
            (Get-Content -Raw -LiteralPath $target).Trim() |
                Should -BeExactly '# stable handoff'

            $healthPath = Join-Path (
                Split-Path -Parent $script:RememberProjectsRoot
            ) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'unexpected-error'
            $health.details.stage | Should -BeExactly 'complete'
        }

        It 'preserves active and archived attempts when draft archival cannot start' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# stable handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $firstPayload = @{
                hook_event_name = 'Stop'
                session_id = 'archive-race-session'
                turn_id = 'archive-race-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $firstPayload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            $statePath = $draftPath -replace '\.draft\.md$', '.state.json'
            '# invalid draft held across archival' |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $relayRoot = Split-Path -Parent $draftPath
            $failedDraft = Join-Path $relayRoot (
                'dddddddddddddddddddddddddddddddd.failed.20260825T010203004Z.draft.md'
            )
            $conflictState = Join-Path $relayRoot (
                'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee.conflict.20260825T010203004Z.state.json'
            )
            $nonRawDraft = Join-Path $relayRoot 'not-a-session-key.draft.md'
            $looseKey = 'cccccccccccccccccccccccccccccccc'
            $looseDraft = Join-Path $relayRoot "$looseKey.draft.md"
            'failed archive' | Set-Content -LiteralPath $failedDraft -Encoding utf8NoBOM
            '{"archive":"conflict"}' |
                Set-Content -LiteralPath $conflictState -Encoding utf8NoBOM
            'not an exact raw name' |
                Set-Content -LiteralPath $nonRawDraft -Encoding utf8NoBOM
            'truly loose draft' | Set-Content -LiteralPath $looseDraft -Encoding utf8NoBOM

            $draftLock = [System.IO.FileStream]::new(
                $draftPath,
                [System.IO.FileMode]::Open,
                [System.IO.FileAccess]::Read,
                [System.IO.FileShare]::Read
            )
            try {
                $firstPayload.stop_hook_active = $true
                $failedCompletion = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $script:RememberProjectsRoot `
                    -Payload $firstPayload
            }
            finally {
                $draftLock.Dispose()
            }

            $secondPreparation = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'concurrent-preparation-session'
                    turn_id = 'concurrent-preparation-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }

            ($failedCompletion.Output | ConvertFrom-Json).systemMessage |
                Should -BeExactly 'Handoff Relay: automatic context refresh needs another try.'
            ($secondPreparation.Output | ConvertFrom-Json).decision |
                Should -BeExactly 'block'
            Test-Path -LiteralPath $statePath -PathType Leaf | Should -BeTrue
            Test-Path -LiteralPath $draftPath -PathType Leaf | Should -BeTrue
            (Get-Content -Raw -LiteralPath $draftPath).Trim() |
                Should -BeExactly '# invalid draft held across archival'
            @(Get-ChildItem -LiteralPath $relayRoot -Filter '*.orphaned.*.draft.md' |
                Where-Object Name -Like "$(Split-Path -LeafBase $draftPath).orphaned.*") |
                Should -HaveCount 0
            Test-Path -LiteralPath $looseDraft | Should -BeFalse
            @(Get-ChildItem -LiteralPath $relayRoot -Filter "$looseKey.orphaned.*.draft.md") |
                Should -HaveCount 1
            (Get-Content -Raw -LiteralPath $failedDraft).Trim() |
                Should -BeExactly 'failed archive'
            (Get-Content -Raw -LiteralPath $conflictState).Trim() |
                Should -BeExactly '{"archive":"conflict"}'
            (Get-Content -Raw -LiteralPath $nonRawDraft).Trim() |
                Should -BeExactly 'not an exact raw name'
            (Get-Content -Raw -LiteralPath $target).Trim() |
                Should -BeExactly '# stable handoff'
        }

        It 'rejects over-budget <Case> without replacing the previous context for <Provider>' -Tag 'HandoffBudget' -ForEach @(
            @{ Case = 'bullet-count'; Provider = 'Codex' }
            @{ Case = 'bullet-count'; Provider = 'Claude' }
            @{ Case = 'bullet-words'; Provider = 'Codex' }
            @{ Case = 'section-words'; Provider = 'Codex' }
            @{ Case = 'characters'; Provider = 'Codex' }
            @{ Case = 'utf8'; Provider = 'Codex' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# preserved complete context' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $before = (Get-FileHash -LiteralPath $target).Hash
            $payload = @{
                hook_event_name = 'Stop'; session_id = "budget-$Case-$Provider"
                turn_id = 'budget-turn'; cwd = 'D:\Development\AI-related'; stop_hook_active = $false
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider $Provider
            $instruction = Get-HandoffRelayInstruction -Output $first.Output
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            $draftParameters = @{ SummaryItems = @('Completed the bounded Codex change.') }
            switch ($Case) {
                'bullet-count' { $draftParameters.NextGateItems = @('Resume Codex work.', 'Read the deferred note.', 'Preserve this third gate.') }
                'bullet-words' { $draftParameters.SummaryItems = @(('fact ' * 27).Trim()) }
                'section-words' { $draftParameters.SummaryItems = @(('first ' * 26).Trim(), ('second ' * 20).Trim()) }
                'characters' { $draftParameters.SummaryItems = @('A' * 513) }
                'utf8' { $draftParameters.SummaryItems = @([char]::ConvertFromUtf32(0x1F600) * 300) }
            }
            Get-ContractHandoffDraft @draftParameters | Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $draftHash = (Get-FileHash -LiteralPath $draftPath).Hash
            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider $Provider
            $second.ExitCode | Should -Be 0
            $result = $second.Output | ConvertFrom-Json
            $result.PSObject.Properties.Name | Should -Not -Contain 'decision'
            (Get-FileHash -LiteralPath $target).Hash | Should -BeExactly $before
            $result.systemMessage | Should -Match 'draft exceeds the stated limits; previous context kept'
            $archive = @(Get-ChildItem -LiteralPath (Split-Path -Parent $draftPath) -Filter '*.failed.*.draft.md')
            $archive | Should -HaveCount 1
            (Get-FileHash -LiteralPath $archive[0].FullName).Hash | Should -BeExactly $draftHash
            $healthPath = Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'draft-budget-exceeded'
            $instruction | Should -Match 'Next gate: 2 bullets, 40 words total, 24 words per bullet'
            $instruction | Should -Match 'including labels and evidence'
        }

        It 'publishes exact word limits intact and ignores duplicates after the bullet limit' -Tag 'HandoffBudget' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $payload = @{
                hook_event_name = 'Stop'; session_id = 'exact-budget'; turn_id = 'exact-turn'
                cwd = 'D:\Development\AI-related'; stop_hook_active = $false
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            $summary = @(('first ' * 26).Trim(), ('second ' * 19).Trim())
            $gates = @(('primary ' * 24).Trim(), ('secondary ' * 16).Trim())
            Get-ContractHandoffDraft -SummaryItems $summary -NextGateItems @($gates[0], $gates[1], $gates[0].ToUpperInvariant()) |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            ($second.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            $lines = @(Get-Content -LiteralPath $target)
            foreach ($item in @($summary) + @($gates)) { $lines | Should -Contain "- $item" }
            @($lines | Where-Object { $_ -ceq "- $($gates[0].ToUpperInvariant())" }) | Should -HaveCount 0
            (Get-Content -Raw -LiteralPath $target) | Should -Match 'truncated=0'
        }

        It 'cleans a noisy draft and atomically publishes the compact fixed schema on the second Stop' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# old handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'publish-session'
                turn_id = 'publish-turn'
                cwd = 'D:\Development\AI-related\Ai-Skills'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'PUBLISH-MARKER' -IncludeNoise |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM

            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload

            $secondOutput = $second.Output | ConvertFrom-Json
            $secondOutput.PSObject.Properties.Name | Should -Not -Contain 'decision'
            $secondOutput.systemMessage | Should -BeExactly (
                'Handoff Relay: next-session context refreshed.'
            )
            $published = Get-Content -Raw -LiteralPath $target
            $published | Should -Match '^# Handoff'
            $published | Should -Match 'handoff-relay:v1'
            $published | Should -Match '(?m)^## Summary\r?$'
            $published | Should -Match '(?m)^## Changed surfaces\r?$'
            $published | Should -Match '(?m)^## Verification\r?$'
            $published | Should -Match '(?m)^## Next gate\r?$'
            $published | Should -Match 'PUBLISH-MARKER'
            $published | Should -Not -Match 'superfluous'
            $published | Should -Not -Match '(?i)maybe|probably|unverified|might all fail'
            @($published -split '\s+' | Where-Object { $_ }).Count | Should -BeLessOrEqual 450
            Test-Path -LiteralPath $draftPath | Should -BeFalse

            $healthPath = Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'PUBLISHED'
            $health.code | Should -BeExactly 'published'
            $health.cleaning.droppedItems | Should -BeGreaterThan 0
            $health.cleaning.truncatedItems | Should -Be 0
            $health.cleaning.ignoredLines | Should -BeGreaterThan 0
        }

        It 'accepts exact section names without Markdown prefixes and publishes the handoff' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# old handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'plain-heading-session'
                turn_id = 'plain-heading-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            @'
Summary
- Plain headings came from the exact failed runtime shape.
Outcome
- The completed work remains available for the next session.
Verified state
- [verified] The regression fixture is complete. Evidence: every required section is present.
Changed surfaces
- Source and test fixtures changed.
Verification
- The isolated relay process reached its publication pass.
Open risks
- None.
Next gate
- Run the full lifecycle suite.
'@ | Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM

            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload

            $secondOutput = $second.Output | ConvertFrom-Json
            $secondOutput.systemMessage | Should -BeExactly (
                'Handoff Relay: next-session context refreshed.'
            )
            $published = Get-Content -Raw -LiteralPath $target
            $published | Should -Match '(?m)^## Summary\r?$'
            $published | Should -Match 'Plain headings came from the exact failed runtime shape.'
        }

        It 'quarantines and reports a current draft whose transaction state disappeared' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# stable handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'missing-state-session'
                turn_id = 'missing-state-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'MISSING-STATE-MARKER' |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $statePath = $draftPath -replace '\.draft\.md$', '.state.json'
            Remove-Item -LiteralPath $statePath -Force

            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload

            $secondOutput = $second.Output | ConvertFrom-Json
            $secondOutput.systemMessage | Should -BeExactly (
                'Handoff Relay: automatic context refresh needs another try.'
            )
            (Get-Content -Raw -LiteralPath $target).Trim() | Should -BeExactly '# stable handoff'
            Test-Path -LiteralPath $draftPath | Should -BeFalse
            @(
                Get-ChildItem `
                    -LiteralPath (Split-Path -Parent $draftPath) `
                    -Filter '*.orphaned.*.draft.md'
            ).Count | Should -BeExactly 1

            $healthPath = Join-Path (
                Split-Path -Parent $script:RememberProjectsRoot
            ) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'state-missing'
            $health.details.draftQuarantined | Should -BeExactly 'True'
        }

        It 'drops explicit speculation from factual sections without rejecting a contract-valid risk' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# baseline' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'speculation-filter-session'
                turn_id = 'speculation-filter-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            Get-ContractHandoffDraft `
                -SummaryItems @(
                    'Stable summary evidence is retained.',
                    'FACT-SUMMARY could fail after publication.'
                ) `
                -OutcomeItems @(
                    'Stable outcome evidence is retained.',
                    'FACT-OUTCOME might produce a different result.',
                    'FACT-MAY may contain stale state.'
                ) `
                -VerifiedItems @(
                    '[verified] Stable state is present. Evidence: the fixture supplied it.',
                    '[verified] FACT-ALLEGED is allegedly complete. Evidence: a rumor supplied it.'
                ) `
                -ChangedItems @(
                    'Stable source fixture content changed.',
                    'FACT-APPEARS appears current.'
                ) `
                -VerificationItems @(
                    'PASS: stable verification completed.',
                    'FACT-EXPECTED is expected to pass.'
                ) `
                -RiskItems @(
                    '[risk] RISK-MODAL could fail after publication. Basis: the attended smoke is pending.'
                ) |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM

            $payload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload |
                Out-Null

            $published = Get-Content -Raw -LiteralPath $target
            $published | Should -Match 'Stable summary evidence is retained'
            $published | Should -Match 'RISK-MODAL could fail'
            foreach ($marker in @(
                'FACT-SUMMARY',
                'FACT-OUTCOME',
                'FACT-MAY',
                'FACT-ALLEGED',
                'FACT-APPEARS',
                'FACT-EXPECTED'
            )) {
                $published | Should -Not -Match $marker
            }
        }

        It 'accepts inclusive per-item character and UTF-8 boundaries without clipping giant tokens' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# baseline' | Set-Content -LiteralPath $target -Encoding utf8NoBOM

            $characterPayload = @{
                hook_event_name = 'Stop'
                session_id = 'character-boundary-session'
                turn_id = 'character-boundary-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }
            $characterParameters = @{
                MaxItemCharacters = 64
                MaxItemUtf8Bytes = 128
            }
            $characterLimit = 'A' * 64
            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $characterPayload `
                -HookParameters $characterParameters
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            Get-ContractHandoffDraft -SummaryItems @($characterLimit) -VerifiedItems @('[verified] Marker exists. Evidence: fixture.') |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $characterPayload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $characterPayload `
                -HookParameters $characterParameters |
                Out-Null

            $characterLines = @(Get-Content -LiteralPath $target)
            $characterLines | Should -Contain "- $characterLimit"
            (Get-Content -Raw -LiteralPath $target) | Should -Match 'truncated=0'

            $utf8Payload = @{
                hook_event_name = 'Stop'
                session_id = 'utf8-boundary-session'
                turn_id = 'utf8-boundary-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }
            $utf8Parameters = @{
                MaxItemCharacters = 256
                MaxItemUtf8Bytes = 128
            }
            $utf8Limit = ([string] [char] 0x00E9) * 64
            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $utf8Payload `
                -HookParameters $utf8Parameters
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            Get-ContractHandoffDraft -SummaryItems @($utf8Limit) |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $utf8Payload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $utf8Payload `
                -HookParameters $utf8Parameters |
                Out-Null

            $utf8Lines = @(Get-Content -LiteralPath $target)
            $utf8Lines | Should -Contain "- $utf8Limit"
            (Get-Content -Raw -LiteralPath $target) | Should -Match 'truncated=0'
        }

        It 'accepts an exact final-document UTF-8 cap and rejects one byte below it' {
            function Invoke-DocumentCapCase {
                param(
                    [Parameter(Mandatory)][string] $Root,
                    [Parameter(Mandatory = $false)][int] $MaximumBytes = 0
                )

                $projectsRoot = Join-Path $Root 'projects'
                $projectRoot = Join-Path $projectsRoot 'd--Development-AI-related'
                $null = New-Item -ItemType Directory -Path $projectRoot -Force
                $target = Join-Path $projectRoot 'remember.md'
                '# baseline' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
                $payload = @{
                    hook_event_name = 'Stop'
                    session_id = 'document-boundary-session'
                    turn_id = 'document-boundary-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }
                $parameters = @{}
                if ($MaximumBytes -gt 0) {
                    $parameters.MaxPublishedBytes = $MaximumBytes
                }

                $first = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $projectsRoot `
                    -Payload $payload `
                    -HookParameters $parameters
                $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
                Get-ContractHandoffDraft -SummaryItems @('Stable document-cap fixture summary.') |
                    Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
                $payload.stop_hook_active = $true
                $second = Invoke-HandoffRelayProcess `
                    -RememberProjectsRoot $projectsRoot `
                    -Payload $payload `
                    -HookParameters $parameters

                return [pscustomobject]@{
                    Target = $target
                    HealthPath = Join-Path $Root 'handoff-relay\latest-status.json'
                    Second = $second
                }
            }

            $reference = Invoke-DocumentCapCase -Root (Join-Path $TestDrive 'document-cap-reference')
            $referenceDocument = Get-Content -Raw -LiteralPath $reference.Target
            $actualBytes = [System.Text.UTF8Encoding]::new($false).GetByteCount($referenceDocument)

            $exact = Invoke-DocumentCapCase `
                -Root (Join-Path $TestDrive 'document-cap-exact') `
                -MaximumBytes $actualBytes
            $exactDocument = Get-Content -Raw -LiteralPath $exact.Target
            [System.Text.UTF8Encoding]::new($false).GetByteCount($exactDocument) |
                Should -BeExactly $actualBytes

            $below = Invoke-DocumentCapCase `
                -Root (Join-Path $TestDrive 'document-cap-below') `
                -MaximumBytes ($actualBytes - 1)
            (Get-Content -Raw -LiteralPath $below.Target).Trim() | Should -BeExactly '# baseline'
            $belowHealth = Get-Content -Raw -LiteralPath $below.HealthPath | ConvertFrom-Json
            $belowHealth.status | Should -BeExactly 'FAILED'
            $belowHealth.code | Should -BeExactly 'document-too-large'
            $belowHealth.details.maximumBytes | Should -BeExactly ([string] ($actualBytes - 1))
            $belowHealth.details.actualBytes | Should -BeExactly ([string] $actualBytes)
        }

        It 'rejects a draft that loses a required section during cleaning and records a bounded failure' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# preserved handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'invalid-draft-session'
                turn_id = 'invalid-draft-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            @'
## Summary
- Invalid draft.
## Outcome
- It omits most required sections.
'@ | Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM

            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload

            $failureMessage = ($second.Output | ConvertFrom-Json).systemMessage
            $failureMessage | Should -BeExactly (
                'Handoff Relay: automatic context refresh needs another try.'
            )
            $failureMessage | Should -Not -Match 'draft-invalid|canonical|not published'
            (Get-Content -Raw -LiteralPath $target).Trim() | Should -BeExactly '# preserved handoff'
            $healthPath = Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'draft-invalid'
            @(Get-ChildItem -LiteralPath (Split-Path -Parent $draftPath) -Filter '*.failed.*.draft.md') |
                Should -HaveCount 1
        }

        It 'creates the canonical remember file on first successful publication for an enrolled project' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $payload = @{
                hook_event_name = 'Stop'
                session_id = 'first-publication-session'
                turn_id = 'first-publication-turn'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $first = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'FIRST-PUBLICATION' |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM

            $payload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $payload |
                Out-Null

            Test-Path -LiteralPath $target -PathType Leaf | Should -BeTrue
            $published = Get-Content -Raw -LiteralPath $target
            $published | Should -Match 'FIRST-PUBLICATION'
            $published | Should -Match 'baseline_sha256: <absent>'
        }

        It 'preserves the later draft as a conflict when another session changed the canonical handoff' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# baseline handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $firstPayload = @{
                hook_event_name = 'Stop'
                session_id = 'concurrent-session-a'
                turn_id = 'concurrent-turn-a'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }
            $secondPayload = @{
                hook_event_name = 'Stop'
                session_id = 'concurrent-session-b'
                turn_id = 'concurrent-turn-b'
                cwd = 'D:\Development\AI-related'
                stop_hook_active = $false
            }

            $firstStart = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $firstPayload
            $secondStart = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $secondPayload
            $firstDraft = Get-HandoffRelayDraftPath -Output $firstStart.Output
            $secondDraft = Get-HandoffRelayDraftPath -Output $secondStart.Output
            New-TestHandoffDraft -Marker 'SESSION-A' | Set-Content -LiteralPath $firstDraft -Encoding utf8NoBOM
            New-TestHandoffDraft -Marker 'SESSION-B' | Set-Content -LiteralPath $secondDraft -Encoding utf8NoBOM

            $firstPayload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $firstPayload |
                Out-Null
            $secondPayload.stop_hook_active = $true
            Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload $secondPayload |
                Out-Null

            $published = Get-Content -Raw -LiteralPath $target
            $published | Should -Match 'SESSION-A'
            $published | Should -Not -Match 'SESSION-B'
            $healthPath = Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'CONFLICT'
            $health.code | Should -BeExactly 'canonical-changed'
            @(Get-ChildItem -LiteralPath (Split-Path -Parent $secondDraft) -Filter '*.conflict.*.draft.md') |
                Should -HaveCount 1
        }

        It 'allows the second Stop pass without creating a continuation loop' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $true
                }

            $result.Output.Trim() | Should -BeExactly '{}'
        }

        It 'does not finalize while Claude still has background work' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                    background_tasks = @(@{ id = 'task-1'; status = 'running' })
                    session_crons = @()
                }

            $result.Output.Trim() | Should -BeExactly '{}'
        }

        It 'publishes on a camelCase second Stop instead of re-preparing (grok compat envelope)' -Tag 'CompatEnvelope' {
            # grok runs Claude settings hooks but keeps its own camelCase envelope. Reading only
            # stop_hook_active made every grok Stop a first pass: the relay orphaned the draft it
            # had just requested and asked again until grok's eight-continuation cap.
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            '# old handoff' | Set-Content -LiteralPath $target -Encoding utf8NoBOM
            $payload = @{
                hook_event_name = 'Stop'; hookEventName = 'stop'; session_id = 'grok-compat-session'
                cwd = 'D:\Development\AI-related'; stopHookActive = $false; reason = 'end_turn'
            }

            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider Claude
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'GROK-COMPAT-MARKER' | Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $payload.stopHookActive = $true
            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider Claude

            ($second.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            Get-Content -Raw -LiteralPath $target | Should -Match 'GROK-COMPAT-MARKER'
            @(Get-ChildItem -LiteralPath (Split-Path -Parent $draftPath) -Filter '*.orphaned.*') | Should -HaveCount 0
        }

        It 'defers on camelCase <Field> like its snake_case twin' -Tag 'CompatEnvelope' -ForEach @(
            @{ Field = 'backgroundTasks'; Value = @(@{ id = 'task-1'; type = 'shell' }) }
            @{ Field = 'sessionCrons'; Value = @(@{ id = 'cron-1'; schedule = 'every 5 minutes' }) }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $payload = @{ hook_event_name = 'Stop'; cwd = 'D:\Development\AI-related'; stopHookActive = $false }
            $payload[$Field] = $Value

            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider Claude

            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path -LiteralPath (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
        }

        It 'limits the Grok decision to an isolated first-pass Stop (<Case>)' -Tag 'CompatEnvelope' -ForEach @(
            @{ Case='tasks'; Block=$true }
            @{ Case='crons'; Block=$true }
            @{ Case='second pass'; Block=$false }
            @{ Case='shutdown'; Block=$false }
            @{ Case='Codex'; Block=$false }
            @{ Case='snake case'; Block=$false }
            @{ Case='other home'; Block=$false }
            @{ Case='invalid output'; Block=$false }
            @{ Case='array'; Block=$false }
            @{ Case='failure'; Block=$false }
        ) {
            $previous = $env:GROK_HOME
            try {
                $state = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
                $projects = Join-Path $state 'remember/projects'
                $null = [IO.Directory]::CreateDirectory($projects)
                $env:GROK_HOME = Join-Path $state 'grok'
                $directory = Join-Path $env:GROK_HOME 'hooks'
                $null = [IO.Directory]::CreateDirectory($directory)
                $helper = Join-Path $directory 'kill-stale-background.ps1'
                $trace = Join-Path $directory 'calls'
                $provider = 'Claude'
                $payload = @{hook_event_name='Stop'; reason='end_turn'; stopHookActive=$false; backgroundTasks=@(@{id='one'})}
                $body = @'
$event = [Console]::In.ReadToEnd() | ConvertFrom-Json
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls') -Value 'called'
if ($event.backgroundTasks[0].id -eq 'one' -or $event.sessionCrons[0].id -eq 'two') {
    '{"decision":"block","reason":"inspect duplicate","unrelated":1}'
}
'@
                switch ($Case) {
                    'crons' { $payload.backgroundTasks = @(); $payload.sessionCrons = @(@{id='two'}) }
                    'second pass' { $payload.stopHookActive = $true }
                    'shutdown' { $payload.reason = 'shutdown' }
                    'Codex' { $provider = 'Codex' }
                    'snake case' { $payload.background_tasks = $payload.backgroundTasks; $payload.Remove('backgroundTasks') }
                    'other home' { $env:GROK_HOME = Join-Path $state 'other' }
                    'invalid output' { $body += [Environment]::NewLine + '"extra"' }
                    'array' { $body = $body.Replace('{"decision"', '[{"decision"').Replace('"unrelated":1}', '"unrelated":1}]') }
                    'failure' { $body += [Environment]::NewLine + 'exit 9' }
                }
                [IO.File]::WriteAllText($helper, $body)
                $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $projects -Payload $payload -Provider $provider
                $result.ExitCode | Should -Be 0
                if ($Block) {
                    $decision = $result.Output | ConvertFrom-Json -AsHashtable
                    $decision.decision | Should -BeExactly 'block'
                    $decision.reason | Should -BeExactly 'inspect duplicate'
                    $decision.Count | Should -Be 2
                } else { $result.Output.Trim() | Should -BeExactly '{}' }
                if ($Block -or $Case -in 'failure','invalid output','array') {
                    @(Get-Content -LiteralPath $trace) | Should -HaveCount 1
                } else { Test-Path -LiteralPath $trace | Should -BeFalse }
            } finally { $env:GROK_HOME = $previous }
        }

        It 'leaves no attempt behind for an observe-only session-end Stop (<Reason>)' -Tag 'CompatEnvelope' -ForEach @(
            @{ Reason = 'shutdown' }
            @{ Reason = 'channel_closed' }
        ) {
            # grok fires one more Stop when the session closes and ignores its decision, so a
            # prepared state could never be completed and would sit there as an active attempt.
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Provider Claude -Payload @{
                hook_event_name = 'Stop'; session_id = "session-end-$Reason"; cwd = 'D:\Development\AI-related'
                stopHookActive = $false; reason = $Reason
            }

            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path -LiteralPath (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
        }

        It 'settles a pending attempt on a session-end Stop instead of leaking it' -Tag 'CompatEnvelope' {
            # A turn cut short after the first pass never sends its second Stop. The session-end
            # fire is the last chance to publish the draft the model already wrote.
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $payload = @{
                hook_event_name = 'Stop'; session_id = 'session-end-pending'; cwd = 'D:\Development\AI-related'
                stopHookActive = $false; reason = 'end_turn'
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider Claude
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            New-TestHandoffDraft -Marker 'SESSION-END-MARKER' | Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $payload.reason = 'shutdown'

            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload -Provider Claude

            ($second.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            Get-Content -Raw -LiteralPath $target | Should -Match 'SESSION-END-MARKER'
            @(Get-ChildItem -LiteralPath (Split-Path -Parent $draftPath) -Filter '*.state.json') | Should -HaveCount 0
        }

        It 'publishes three 25-word risk bullets at the 75-word section total' -Tag 'HandoffBudget' {
            # Measured on 168 archived failures: 137 of 201 budget breaches were the Open risks
            # section total (then 55), median four words over. 75 is what the 450-word body
            # leaves; three bullets at the full 26-word allowance (78) still do not fit.
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $target = Join-Path $projectRoot 'remember.md'
            $payload = @{
                hook_event_name = 'Stop'; session_id = 'risk-budget'; turn_id = 'risk-turn'
                cwd = 'D:\Development\AI-related'; stop_hook_active = $false
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            $risks = @('alpha', 'beta', 'gamma' | ForEach-Object { "[risk] $(("$_ " * 22).Trim()) Basis: fixture." })
            Get-ContractHandoffDraft -SummaryItems @('Completed the bounded relay change.') -RiskItems $risks |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload

            ($second.Output | ConvertFrom-Json).systemMessage | Should -BeExactly 'Handoff Relay: next-session context refreshed.'
            $lines = @(Get-Content -LiteralPath $target)
            foreach ($risk in $risks) { $lines | Should -Contain "- $risk" }
            Get-HandoffRelayInstruction -Output $first.Output | Should -Match 'Open risks: 3 bullets, 75 words total, 26 words per bullet'
        }

        It 'records why an attempt was archived inside the archived state' -Tag 'HandoffBudget' {
            # The health record is one global last-writer file, so without this the reason for a
            # failed or orphaned attempt is gone as soon as the next hook runs.
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $payload = @{
                hook_event_name = 'Stop'; session_id = 'archive-reason'; turn_id = 'archive-reason-turn'
                cwd = 'D:\Development\AI-related'; stop_hook_active = $false
            }
            $first = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            $draftPath = Get-HandoffRelayDraftPath -Output $first.Output
            $relayRoot = Split-Path -Parent $draftPath

            # A repeated first pass supersedes the pending attempt.
            $null = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload
            $orphan = @(Get-ChildItem -LiteralPath $relayRoot -Filter '*.orphaned.*.state.json')
            $orphan | Should -HaveCount 1
            (Get-Content -Raw -LiteralPath $orphan[0].FullName | ConvertFrom-Json).result.code | Should -BeExactly 'superseded'

            $risks = @('alpha', 'beta', 'gamma' | ForEach-Object { "[risk] $(("$_ " * 23).Trim()) Basis: fixture." })
            Get-ContractHandoffDraft -SummaryItems @('Completed the bounded relay change.') -RiskItems $risks |
                Set-Content -LiteralPath $draftPath -Encoding utf8NoBOM
            $payload.stop_hook_active = $true
            $second = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload $payload

            ($second.Output | ConvertFrom-Json).systemMessage | Should -Match 'Over: Open risks section-words \+3\.'
            $failed = @(Get-ChildItem -LiteralPath $relayRoot -Filter '*.failed.*.state.json')
            $failed | Should -HaveCount 1
            $archived = Get-Content -Raw -LiteralPath $failed[0].FullName | ConvertFrom-Json
            $archived.schema | Should -BeExactly 'handoff-relay-state.v1'
            $archived.result.code | Should -BeExactly 'draft-budget-exceeded'
            $archived.result.details.budget | Should -BeExactly 'Open risks section-words +3'
            $healthPath = Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            (Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json).details.budget | Should -BeExactly 'Open risks section-words +3'
        }

        It 'ignores user-only target text and refuses targets outside the Remember store' {
            $transcript = Write-HandoffRelayTranscript -Records @(
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'user'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = 'Write next handoff to: C:/Windows/System32/remember.md'
                        })
                    }
                },
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'developer'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = 'Write next handoff to: C:/Windows/System32/remember.md'
                        })
                    }
                }
            )

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\No-Remember-Project'
                    transcript_path = $transcript
                    stop_hook_active = $false
                }

            $result.Output.Trim() | Should -BeExactly '{}'
        }

        It 'refuses a relative developer-declared target even if process cwd could resolve it' {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $transcript = Write-HandoffRelayTranscript -Records @(
                [ordered]@{
                    type = 'response_item'
                    payload = [ordered]@{
                        role = 'developer'
                        content = @([ordered]@{
                            type = 'input_text'
                            text = 'Write next handoff to: d--Development-AI-related/remember.md'
                        })
                    }
                }
            )

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\Development\AI-related'
                    transcript_path = $transcript
                    stop_hook_active = $false
                }

            $result.Output.Trim() | Should -BeExactly '{}'
        }

        It 'skips a <Case> session without a draft, continuation, or canonical write' -Tag 'SessionKind' -ForEach @(
            @{ Case = 'claude-sdk-env'; Provider = 'Claude'; Expected = 'sdk' }
            @{ Case = 'claude-sdk-transcript'; Provider = 'Claude'; Expected = 'sdk' }
            @{ Case = 'codex-exec'; Provider = 'Codex'; Expected = 'exec' }
            @{ Case = 'codex-subagent'; Provider = 'Codex'; Expected = 'subagent' }
            @{ Case = 'codex-subagent-root-id-only'; Provider = 'Codex'; Expected = 'subagent' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $rolloutId = '01a08b72-4b02-7451-932a-a8c232c3de8a'
            $parentId = '01a08b5c-5218-7821-b0d0-7865158e9cfd'
            $savedEntrypoint = [Environment]::GetEnvironmentVariable('CLAUDE_CODE_ENTRYPOINT')
            try {
                switch ($Case) {
                    'claude-sdk-env' {
                        [Environment]::SetEnvironmentVariable('CLAUDE_CODE_ENTRYPOINT', 'sdk-cli')
                        $transcript = Write-HandoffRelayTranscript -Records @(
                            @{ type = 'user'; entrypoint = 'cli'; message = @{ role = 'user'; content = 'usage' } },
                            @{ type = 'assistant'; entrypoint = 'cli'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Bash' }) } }
                        )
                    }
                    'claude-sdk-transcript' {
                        [Environment]::SetEnvironmentVariable('CLAUDE_CODE_ENTRYPOINT', $null)
                        $transcript = Write-HandoffRelayTranscript -Records @(
                            @{ type = 'last-prompt'; lastPrompt = 'usage' },
                            @{ type = 'user'; entrypoint = 'sdk-py'; message = @{ role = 'user'; content = 'usage' } },
                            @{ type = 'assistant'; entrypoint = 'sdk-py'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Bash' }) } }
                        )
                    }
                    'codex-exec' {
                        $transcript = Write-HandoffRelayTranscript -FileName "rollout-2026-09-10T12-00-00-$rolloutId.jsonl" -Records @(
                            @{ type = 'session_meta'; payload = @{ id = $rolloutId; session_id = $rolloutId; source = 'exec'; originator = 'codex_exec'; cwd = 'D:\Development\AI-related' } },
                            @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'exec-turn' } },
                            @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                            @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'edit' } }
                        )
                    }
                    'codex-subagent' {
                        $transcript = Write-HandoffRelayTranscript -FileName "rollout-2026-09-10T12-00-00-$rolloutId.jsonl" -Records @(
                            @{ type = 'session_meta'; payload = @{ id = $rolloutId; session_id = $parentId; source = @{ subagent = @{ thread_spawn = @{ parent_thread_id = $parentId; depth = 1; agent_role = 'explorer' } } }; originator = 'codex-tui'; cwd = 'D:\Development\AI-related' } },
                            @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'worker-turn' } },
                            @{ type = 'response_item'; payload = @{ type = 'message'; role = 'developer'; content = @(@{ type = 'input_text'; text = 'You are an agent in a team of agents.' }) } },
                            @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                            @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'edit' } }
                        )
                    }
                    'codex-subagent-root-id-only' {
                        $transcript = Write-HandoffRelayTranscript -FileName "rollout-2026-09-10T12-00-00-$rolloutId.jsonl" -Records @(
                            @{ type = 'session_meta'; payload = @{ id = $rolloutId; session_id = $parentId; source = 'cli'; originator = 'codex-tui'; cwd = 'D:\Development\AI-related' } },
                            @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'worker-turn' } },
                            @{ type = 'response_item'; payload = @{ type = 'message'; role = 'developer'; content = @(@{ type = 'input_text'; text = 'You are an agent in a team of agents.' }) } },
                            @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                            @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'edit' } }
                        )
                    }
                }
                $result = Invoke-HandoffRelayProcess -Provider $Provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                    hook_event_name = 'Stop'; session_id = $rolloutId; turn_id = 'any-turn'
                    cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
                }
            }
            finally {
                [Environment]::SetEnvironmentVariable('CLAUDE_CODE_ENTRYPOINT', $savedEntrypoint)
            }
            $result.ExitCode | Should -Be 0
            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
            Test-Path (Join-Path $projectRoot 'remember.md') | Should -BeFalse
            $health = Get-Content -Raw -LiteralPath (
                Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            ) | ConvertFrom-Json
            $health.status | Should -BeExactly 'SKIPPED'
            $health.code | Should -BeExactly "non-interactive-$Expected"
            $health.project | Should -BeExactly 'd--Development-AI-related'
        }

        It 'keeps the normal path for an interactive <Case> session' -Tag 'SessionKind' -ForEach @(
            @{ Case = 'codex-root-thread'; Provider = 'Codex' }
            @{ Case = 'claude-cli'; Provider = 'Claude' }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $rolloutId = '01a08c53-e3bc-7ff3-ba3a-e762ecf4ab8e'
            $transcript = if ($Provider -eq 'Codex') {
                Write-HandoffRelayTranscript -FileName "rollout-2026-09-10T12-00-00-$rolloutId.jsonl" -Records @(
                    @{ type = 'session_meta'; payload = @{ id = $rolloutId; session_id = $rolloutId; source = 'cli'; originator = 'codex-tui'; cwd = 'D:\Development\AI-related' } },
                    @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'root-turn' } },
                    @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                    @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'edit' } }
                )
            }
            else {
                Write-HandoffRelayTranscript -Records @(
                    @{ type = 'last-prompt'; lastPrompt = 'Change the parser.' },
                    @{ type = 'user'; entrypoint = 'cli'; message = @{ role = 'user'; content = 'Change the parser.' } },
                    @{ type = 'assistant'; entrypoint = 'cli'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Edit' }) } }
                )
            }
            $result = Invoke-HandoffRelayProcess -Provider $Provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; session_id = $rolloutId; turn_id = 'root-turn'
                cwd = 'D:\Development\AI-related'; transcript_path = $transcript; stop_hook_active = $false
            }
            $output = $result.Output | ConvertFrom-Json -Depth 20
            if ($Provider -eq 'Codex') {
                $output.decision | Should -BeExactly 'block'
                $output.reason | Should -Match 'Draft:'
            }
            else {
                $output.hookSpecificOutput.additionalContext | Should -Match 'Draft:'
            }
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeTrue
        }

        It 'skips a non-project <Case> cwd without a draft, continuation, or canonical write' -Tag 'CwdGate' -ForEach @(
            @{ Case = 'drive-root'; Provider = 'Codex'; Event = 'Stop' }
            @{ Case = 'profile-root'; Provider = 'Claude'; Event = 'Stop' }
            @{ Case = 'desktop'; Provider = 'Claude'; Event = 'Stop' }
            @{ Case = 'documents-root'; Provider = 'Codex'; Event = 'Stop' }
            @{ Case = 'documents-codex-scratch'; Provider = 'Codex'; Event = 'UserPromptSubmit' }
            @{ Case = 'codex-home-scratch'; Provider = 'Codex'; Event = 'UserPromptSubmit' }
            @{ Case = 'windows-system32'; Provider = 'Codex'; Event = 'Stop' }
        ) {
            $documents = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
            $codexHome = Join-Path $TestDrive 'codex-home'
            $cwd = switch ($Case) {
                'drive-root' { 'D:\' }
                'profile-root' { [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile) }
                'desktop' { [Environment]::GetFolderPath([Environment+SpecialFolder]::DesktopDirectory) }
                'documents-root' { $documents }
                'documents-codex-scratch' { Join-Path $documents 'Codex\2026-09-24-x' }
                'codex-home-scratch' { Join-Path $codexHome 'Documents\Codex\2026-09-16\rea' }
                'windows-system32' { 'C:\Windows\System32' }
            }
            # Enroll the cwd itself so only the gate, not a missing store, can skip it.
            $projectRoot = Join-Path $script:RememberProjectsRoot (ConvertTo-TestRememberSlug -Path $cwd)
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $rolloutId = '01a08d10-5c2e-7a41-9b1f-3c5e7d9f1a2b'
            $transcript = if ($Provider -eq 'Codex') {
                Write-HandoffRelayTranscript -FileName "rollout-2026-09-24T12-00-00-$rolloutId.jsonl" -Records @(
                    @{ type = 'session_meta'; payload = @{ id = $rolloutId; session_id = $rolloutId; source = 'cli'; originator = 'codex-tui'; cwd = $cwd } },
                    @{ type = 'event_msg'; payload = @{ type = 'task_started'; turn_id = 'cwd-turn' } },
                    @{ type = 'response_item'; payload = @{ type = 'message'; role = 'user'; content = @(@{ type = 'input_text'; text = 'Change the parser.' }) } },
                    @{ type = 'response_item'; payload = @{ type = 'custom_tool_call'; name = 'apply_patch'; input = 'edit' } }
                )
            }
            else {
                Write-HandoffRelayTranscript -Records @(
                    @{ type = 'user'; entrypoint = 'cli'; message = @{ role = 'user'; content = 'Change the parser.' } },
                    @{ type = 'assistant'; entrypoint = 'cli'; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; name = 'Edit' }) } }
                )
            }
            $savedCodexHome = [Environment]::GetEnvironmentVariable('CODEX_HOME')
            try {
                [Environment]::SetEnvironmentVariable('CODEX_HOME', $codexHome)
                $result = Invoke-HandoffRelayProcess -Provider $Provider -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                    hook_event_name = $Event; session_id = $rolloutId; turn_id = 'cwd-turn'
                    cwd = $cwd; transcript_path = $transcript; stop_hook_active = $false
                }
            }
            finally {
                [Environment]::SetEnvironmentVariable('CODEX_HOME', $savedCodexHome)
            }
            $result.ExitCode | Should -Be 0
            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
            Test-Path (Join-Path $projectRoot 'remember.md') | Should -BeFalse
            $health = Get-Content -Raw -LiteralPath (
                Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            ) | ConvertFrom-Json
            $health.status | Should -BeExactly 'SKIPPED'
            $health.code | Should -BeExactly 'non-project-cwd'
            $health.project | Should -BeExactly (Split-Path -Leaf $projectRoot)
        }

        It 'skips an unenrolled cwd whose nearest enrolled ancestor is a non-project store' -Tag 'CwdGate' {
            $profileRoot = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
            $projectRoot = Join-Path $script:RememberProjectsRoot (ConvertTo-TestRememberSlug -Path $profileRoot)
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; session_id = 'ancestor-session'; turn_id = 'ancestor-turn'
                cwd = (Join-Path $profileRoot 'Downloads\x'); stop_hook_active = $false
            }
            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
            $health = Get-Content -Raw -LiteralPath (
                Join-Path (Split-Path -Parent $script:RememberProjectsRoot) 'handoff-relay\latest-status.json'
            ) | ConvertFrom-Json
            $health.code | Should -BeExactly 'non-project-cwd'
        }

        It 'keeps the normal path for the project cwd <Cwd>' -Tag 'CwdGate' -ForEach @(
            @{ Cwd = 'D:\Development\foo' }
            @{ Cwd = 'D:\DevHome' }
            @{ Cwd = (Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)) 'WaveSpeed') }
        ) {
            $projectRoot = Join-Path $script:RememberProjectsRoot (ConvertTo-TestRememberSlug -Path $Cwd)
            $null = New-Item -ItemType Directory -Path $projectRoot -Force
            $result = Invoke-HandoffRelayProcess -RememberProjectsRoot $script:RememberProjectsRoot -Payload @{
                hook_event_name = 'Stop'; session_id = 'project-cwd-session'; turn_id = 'project-cwd-turn'
                cwd = $Cwd; stop_hook_active = $false
            }
            $output = $result.Output | ConvertFrom-Json -Depth 20
            $output.decision | Should -BeExactly 'block'
            $output.reason | Should -Match 'Draft:'
            Test-Path (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeTrue
        }

        It 'does nothing when Remember has not enrolled the cwd project' {
            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -Payload @{
                    hook_event_name = 'Stop'
                    cwd = 'D:\New-Project'
                    stop_hook_active = $false
                }

            $result.Output.Trim() | Should -BeExactly '{}'
        }

        It 'records malformed Stop input after the configured root and machine are safely established' {
            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $script:RememberProjectsRoot `
                -RawInput '{not-json'

            $result.Output.Trim() | Should -BeExactly '{}'
            $healthPath = Join-Path (
                Split-Path -Parent $script:RememberProjectsRoot
            ) 'handoff-relay\latest-status.json'
            $health = Get-Content -Raw -LiteralPath $healthPath | ConvertFrom-Json
            $health.status | Should -BeExactly 'FAILED'
            $health.code | Should -BeExactly 'unexpected-error'
            $health.details.stage | Should -BeExactly 'read-input'
            $health.project | Should -BeNullOrEmpty
        }

        It 'does not invent a health target when the configured projects root is unavailable' {
            $missingProjectsRoot = Join-Path $TestDrive 'missing-remember-root\projects'
            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $missingProjectsRoot `
                -RawInput '{not-json'

            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path -LiteralPath (
                Join-Path (Split-Path -Parent $missingProjectsRoot) 'handoff-relay\latest-status.json'
            ) | Should -BeFalse
        }

        It 'does not create draft, health, or canonical state when machine identity is unverified' {
            $isolatedProjectsRoot = Join-Path $TestDrive 'unverified\remember\projects'
            $projectRoot = Join-Path $isolatedProjectsRoot 'd--Development-AI-related'
            $null = New-Item -ItemType Directory -Path $projectRoot -Force

            $result = Invoke-HandoffRelayProcess `
                -RememberProjectsRoot $isolatedProjectsRoot `
                -VerifierPath (New-UnverifiedMachineVerifier) `
                -Payload @{
                    hook_event_name = 'Stop'
                    session_id = 'unverified-session'
                    turn_id = 'unverified-turn'
                    cwd = 'D:\Development\AI-related'
                    stop_hook_active = $false
                }

            $result.Output.Trim() | Should -BeExactly '{}'
            Test-Path -LiteralPath (Join-Path $projectRoot 'remember.md') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $projectRoot 'tmp\handoff-relay') | Should -BeFalse
            Test-Path -LiteralPath (
                Join-Path (Split-Path -Parent $isolatedProjectsRoot) 'handoff-relay\latest-status.json'
            ) | Should -BeFalse
        }
    }

    Context 'Codex hook configuration' {
        It 'runs the registered UserPromptSubmit command through PowerShell and cmd' {
            $config = Get-Content -Raw -LiteralPath $script:HooksConfig | ConvertFrom-Json
            $command = $config.hooks.UserPromptSubmit[0].hooks[0].command
            $registeredScript = [regex]::Match($command, '(?i)-File\s+"([^"]+)"').Groups[1].Value
            if (-not (Test-Path -LiteralPath $registeredScript -PathType Leaf)) {
                $command = $command.Replace($registeredScript, $script:HookScript)
            }

            $results = foreach ($shell in @('PowerShell', 'Cmd')) {
                [pscustomobject]@{
                    Shell = $shell
                    Result = Invoke-RegisteredHookShell -Shell $shell -Command $command
                }
            }

            foreach ($invocation in $results) {
                $invocation.Result.ExitCode | Should -Be 0 -Because "$($invocation.Shell) must execute the registered hook command successfully"
                $invocation.Result.Output.Trim() | Should -BeExactly '{}'
                { $invocation.Result.Output | ConvertFrom-Json -ErrorAction Stop } | Should -Not -Throw
            }
        }

        It 'registers the approved Windows-native safety and Handoff Relay hooks' {
            $config = Get-Content -Raw -LiteralPath $script:HooksConfig | ConvertFrom-Json

            $eventNames = @($config.hooks.PSObject.Properties.Name)
            $eventNames | Should -Not -Contain 'PreToolUse' -Because 'per-tool regex interception was retired in 0.3.5'
            $eventNames | Should -Contain 'UserPromptSubmit'
            $eventNames | Should -Contain 'Stop'
            $eventNames | Should -Not -Contain 'SessionStart' -Because 'Remember context now arrives through the remember@remember-dev plugin hooks, not this projection'
            $eventNames | Should -Not -Contain 'PostToolUse' -Because 'the retired Remember adapter was the only PostToolUse registration'
            @($config.hooks.UserPromptSubmit).Count | Should -Be 2 -Because 'the existing secret blocker and one relay preparation hook have separate registrations'
            @($config.hooks.UserPromptSubmit[1].hooks).Count | Should -Be 1
            $config.hooks.UserPromptSubmit[1].hooks[0].timeout | Should -Be 5
            $registrations = @(
                @{
                    Hook = $config.hooks.UserPromptSubmit[0].hooks[0]
                    Command = 'pwsh -NoProfile -File "D:\DevHome\state\codex\hooks\Invoke-DevHomeHook.ps1" -Event UserPromptSubmit'
                },
                @{
                    Hook = $config.hooks.UserPromptSubmit[1].hooks[0]
                    Command = 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "D:\DevHome\state\codex\hooks\Invoke-HandoffRelay.ps1" -Provider Codex'
                },
                @{
                    Hook = $config.hooks.Stop[0].hooks[0]
                    Command = 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "D:\DevHome\state\codex\hooks\Invoke-HandoffRelay.ps1" -Provider Codex'
                }
            )
            foreach ($registration in $registrations) {
                $registration.Hook.command | Should -BeExactly $registration.Command
                $registration.Hook.commandWindows | Should -BeExactly $registration.Command
            }
            @($config.hooks.Stop).Count | Should -Be 1
            $config.hooks.Stop[0].PSObject.Properties.Name | Should -Not -Contain 'matcher'
            @($config.hooks.Stop[0].hooks).Count | Should -Be 1 -Because 'Handoff Relay is the only Stop registration once the Remember adapter is retired'
            $config.hooks.Stop[0].hooks[0].timeout | Should -Be 5
            $config.hooks.Stop[0].hooks[0].statusMessage | Should -Be 'Handoff Relay: preparing next-session context'
            ($config | ConvertTo-Json -Depth 20) | Should -Not -Match 'bash \\"'
            ($config | ConvertTo-Json -Depth 20) | Should -Not -Match 'remember\\[0-9]+\.[0-9]+\.[0-9]+'
            ($config | ConvertTo-Json -Depth 20) | Should -Not -Match 'Invoke-RememberAdapter|Invoke-RememberClaude'
        }

        It 'does not register the raw Remember plugin hooks' {
            $codexHome = if ([string]::IsNullOrWhiteSpace($env:CODEX_HOME)) {
                'D:\DevHome\state\codex'
            }
            else {
                $env:CODEX_HOME
            }
            $configTomlPath = Join-Path $codexHome 'config.toml'
            if (-not (Test-Path -LiteralPath $configTomlPath -PathType Leaf)) {
                Set-ItResult -Skipped -Because "installed Codex config is absent at $configTomlPath"
            }
            $configToml = Get-Content -Raw -LiteralPath $configTomlPath
            $configToml | Should -Not -Match 'remember@claude-plugins-official:hooks/hooks\.json'
        }

        It 'does not borrow disabled state from a later TOML section' {
            $configToml = @'
[hooks.state."remember@claude-plugins-official:hooks/hooks.json:session_start:0:0"]
trusted_hash = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

[hooks.state."unrelated:hooks/hooks.json:session_start:0:0"]
enabled = false
'@

            $stateKey = 'remember@claude-plugins-official:hooks/hooks.json:session_start:0:0'
            $sectionBody = Get-TomlHookStateBody -ConfigToml $configToml -StateKey $stateKey
            $disabledLines = @($sectionBody -split '\r?\n' | Where-Object { $_ -ceq 'enabled = false' })

            $disabledLines.Count | Should -Be 0
        }
    }

    Context 'Source-controlled installation' {
        It 'uses the installed DevMesh v2 verifier as its default mutation gate' {
            $installerText = Get-Content -Raw -LiteralPath $script:Installer

            $installerText | Should -Match 'common_dev\\v2\\Test-LocalMachineIdentity\.ps1'
            $installerText | Should -Not -Match 'common_development\\common_dev\\Get-VerifiedMachineIdentity\.ps1'
        }

        It 'keeps the direct installer default on physical DevHome despite ambient CODEX_HOME' {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                $script:Installer,
                [ref]$tokens,
                [ref]$parseErrors
            )
            $parseErrors | Should -HaveCount 0
            $targetParameter = @(
                $ast.ParamBlock.Parameters |
                    Where-Object { $_.Name.VariablePath.UserPath -ceq 'TargetRoot' }
            )
            $targetParameter | Should -HaveCount 1

            $hadCodexHome = Test-Path Env:CODEX_HOME
            $previousCodexHome = $env:CODEX_HOME
            try {
                $env:CODEX_HOME = Join-Path $TestDrive 'AppData\Local\Codex'
                $defaultTarget = & ([scriptblock]::Create(
                    $targetParameter[0].DefaultValue.Extent.Text
                ))
            }
            finally {
                if ($hadCodexHome) {
                    $env:CODEX_HOME = $previousCodexHome
                }
                else {
                    Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue
                }
            }

            $defaultTarget | Should -BeExactly $script:PhysicalCodexHome
        }

        It 'rejects an AppData direct-installer target before verifier drift or writes' {
            $alternateRoot = Join-Path $TestDrive 'AppData\Local\Codex'
            $null = New-Item -ItemType Directory -Path $alternateRoot -Force
            $sentinel = Join-Path $alternateRoot 'sentinel.txt'
            Set-Content -LiteralPath $sentinel -Value 'unchanged' -Encoding ascii
            $verifierMarker = Join-Path $TestDrive 'direct-installer-verifier-called.txt'
            $verifier = Join-Path $TestDrive 'direct-installer-verifier.ps1'
            @"
Set-Content -LiteralPath '$verifierMarker' -Value 'called' -Encoding ascii
[pscustomobject]@{
    status = 'VERIFIED'
    machineId = 'snd-desk'
    instanceId = 'ca96d510-7d87-4cec-8e1a-bd8fc3866903'
}
"@ | Set-Content -LiteralPath $verifier -Encoding utf8NoBOM

            {
                & $script:Installer `
                    -TargetRoot $alternateRoot `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Throw '*physical DevHome Codex root*test-only*'

            Test-Path -LiteralPath $verifierMarker | Should -BeFalse
            (Get-Content -Raw -LiteralPath $sentinel).Trim() | Should -BeExactly 'unchanged'
            Test-Path -LiteralPath (Join-Path $alternateRoot 'hooks.json') | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $alternateRoot 'hooks') | Should -BeFalse
        }

        It 'pins ambient AppData CODEX_HOME to the physical startup runtime target' {
            $fakePackage = New-CapturingInstallerPackage
            $marker = Join-Path $TestDrive 'captured-runtime-target.txt'
            $ambientCodexHome = Join-Path $TestDrive 'AppData\Local\Codex'
            $hadCodexHome = Test-Path Env:CODEX_HOME
            $previousCodexHome = $env:CODEX_HOME
            $env:FAKE_RUNTIME_TARGET_MARKER = $marker
            try {
                $env:CODEX_HOME = $ambientCodexHome
                @(
                    & $script:Synchronizer `
                        -SourcePackageRoot $fakePackage `
                        -Check `
                        -Quiet
                ).Count | Should -Be 0
            }
            finally {
                Remove-Item Env:FAKE_RUNTIME_TARGET_MARKER -ErrorAction SilentlyContinue
                if ($hadCodexHome) {
                    $env:CODEX_HOME = $previousCodexHome
                }
                else {
                    Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue
                }
            }

            (Get-Content -LiteralPath $marker -Tail 1) | Should -BeExactly $script:PhysicalCodexHome
        }

        It 'rejects an alternate runtime target before invoking the source installer' {
            $fakePackage = New-CapturingInstallerPackage
            $marker = Join-Path $TestDrive 'rejected-runtime-target.txt'
            $env:FAKE_RUNTIME_TARGET_MARKER = $marker
            try {
                {
                    & $script:Synchronizer `
                        -SourcePackageRoot $fakePackage `
                        -TargetRoot (Join-Path $TestDrive 'alternate-codex-home') `
                        -Check `
                        -Quiet
                } | Should -Throw '*physical DevHome Codex root*test-only*'
            }
            finally {
                Remove-Item Env:FAKE_RUNTIME_TARGET_MARKER -ErrorAction SilentlyContinue
            }

            Test-Path -LiteralPath $marker | Should -BeFalse
        }

        It 'makes Install-AgentSkills delegate physical home resolution to the selected account' {
            $installerText = Get-Content -Raw -LiteralPath $script:AgentSkillInstaller

            $parameters = [regex]::Match($installerText, '(?s)\$PluginSyncParameters\s*=\s*@\{(?<body>.*?)\}')
            $parameters.Success | Should -BeTrue
            $parameters.Groups['body'].Value | Should -Match 'Account\s*=\s*\$CodexLocalPluginAccount'
            $parameters.Groups['body'].Value | Should -Not -Match '\bCodexHome\s*='
        }

        It 'installs the closed hook set and proves it has no drift' {
            Test-Path -LiteralPath $script:Installer -PathType Leaf | Should -BeTrue
            $targetRoot = Join-Path $TestDrive 'codex-home'
            $verifier = New-TestMachineVerifier

            & $script:Installer `
                -TargetRoot $targetRoot `
                -AllowTestOnlyTargetRootOverride `
                -VerifierPath $verifier |
                Out-Null
            {
                & $script:Installer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Not -Throw

            $expectedFiles = @(
                'hooks.json',
                'hooks\Invoke-DevHomeHook.ps1',
                'hooks\Invoke-HandoffRelay.ps1'
            )
            foreach ($relativePath in $expectedFiles) {
                Test-Path -LiteralPath (Join-Path $targetRoot $relativePath) -PathType Leaf | Should -BeTrue
            }

            $installedConfig = Get-Content -Raw -LiteralPath (Join-Path $targetRoot 'hooks.json')
            $installedConfig | Should -Not -Match 'D:\\DevHome\\state\\codex'
            { $installedConfig | ConvertFrom-Json -ErrorAction Stop } | Should -Not -Throw
            $parsedConfig = $installedConfig | ConvertFrom-Json
            $parsedConfig.hooks.UserPromptSubmit[0].hooks[0].command | Should -Match ([regex]::Escape($targetRoot))
        }

        It 'detects installed hook drift without repairing it in check mode' {
            $targetRoot = Join-Path $TestDrive 'drifted-codex-home'
            $verifier = New-TestMachineVerifier
            & $script:Installer `
                -TargetRoot $targetRoot `
                -AllowTestOnlyTargetRootOverride `
                -VerifierPath $verifier |
                Out-Null
            $driftedPath = Join-Path $targetRoot 'hooks\Invoke-DevHomeHook.ps1'
            Add-Content -LiteralPath $driftedPath -Value '# drift probe'

            {
                & $script:Installer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Throw '*drift*'
            (Get-Content -LiteralPath $driftedPath -Tail 1) | Should -BeExactly '# drift probe'
        }

        It 'quietly repairs runtime drift through the plugin synchronizer' {
            Test-Path -LiteralPath $script:Synchronizer -PathType Leaf | Should -BeTrue
            $targetRoot = Join-Path $TestDrive 'synchronized-codex-home'
            $verifier = New-TestMachineVerifier

            @(
                & $script:Synchronizer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Quiet
            ).Count | Should -Be 0
            {
                & $script:Synchronizer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check `
                    -Quiet
            } | Should -Not -Throw

            $driftedPath = Join-Path $targetRoot 'hooks\Invoke-DevHomeHook.ps1'
            Add-Content -LiteralPath $driftedPath -Value '# synchronizer drift probe'

            @(
                & $script:Synchronizer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Quiet
            ).Count | Should -Be 0
            {
                & $script:Installer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Not -Throw
            (Get-Content -LiteralPath $driftedPath -Tail 1) | Should -Not -BeExactly '# synchronizer drift probe'
        }

        It 'installs the Claude Handoff Relay without replacing unrelated settings or hooks' {
            Test-Path -LiteralPath $script:ClaudeHandoffInstaller -PathType Leaf | Should -BeTrue
            $targetRoot = Join-Path $TestDrive 'claude-home'
            $null = New-Item -ItemType Directory -Path $targetRoot -Force
            $legacyOwnedCommand = 'pwsh -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f (
                (Join-Path $targetRoot 'hooks\Invoke-HandoffRelay.ps1') -replace '\\','/'
            )
            [ordered]@{
                model = 'opus'
                hooks = [ordered]@{
                    Stop = @(
                        [ordered]@{
                            hooks = @(
                                [ordered]@{
                                    type = 'command'
                                    command = 'python existing-stop-hook.py'
                                    timeout = 7
                                },
                                [ordered]@{
                                    type = 'command'
                                    command = 'pwsh -NoProfile -File "C:/OtherProduct/hooks/Invoke-HandoffRelay.ps1"'
                                    timeout = 9
                                },
                                [ordered]@{
                                    type = 'command'
                                    command = $legacyOwnedCommand
                                    timeout = 5
                                    statusMessage = 'Legacy provider-specific display text'
                                }
                            )
                        }
                    )
                }
                theme = 'dark'
            } | ConvertTo-Json -Depth 20 |
                Set-Content -LiteralPath (Join-Path $targetRoot 'settings.json') -Encoding utf8NoBOM

            $verifier = New-TestMachineVerifier
            & $script:ClaudeHandoffInstaller `
                -TargetRoot $targetRoot `
                -AllowTestOnlyTargetRootOverride `
                -VerifierPath $verifier |
                Out-Null

            {
                & $script:ClaudeHandoffInstaller `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Not -Throw

            $settings = Get-Content -Raw -LiteralPath (Join-Path $targetRoot 'settings.json') |
                ConvertFrom-Json -Depth 30
            $settings.model | Should -BeExactly 'opus'
            $settings.theme | Should -BeExactly 'dark'
            $commands = @($settings.hooks.Stop | ForEach-Object { @($_.hooks).command })
            $commands | Should -Contain 'python existing-stop-hook.py'
            $commands | Should -Contain 'pwsh -NoProfile -File "C:/OtherProduct/hooks/Invoke-HandoffRelay.ps1"'
            $commands | Should -Not -Contain $legacyOwnedCommand
            @($commands | Where-Object { $_ -match 'Invoke-HandoffRelay\.ps1' }) | Should -HaveCount 2
            @($commands | Where-Object { $_ -match [regex]::Escape(($targetRoot -replace '\\','/')) }) |
                Should -HaveCount 1
            @($commands | Where-Object { $_ -match [regex]::Escape(($targetRoot -replace '\\','/')) })[0] |
                Should -Match '-Provider Claude$'
            ($commands -join "`n") | Should -Match ([regex]::Escape(($targetRoot -replace '\\','/')))
            $ownedHandler = @($settings.hooks.Stop | ForEach-Object { $_.hooks } |
                Where-Object { $_.command -match '-Provider Claude$' })[0]
            $ownedHandler.PSObject.Properties.Name | Should -Not -Contain 'statusMessage' `
                -Because 'Grok imports the shared Claude registration but cannot use this display field'
            Test-Path -LiteralPath (Join-Path $targetRoot 'hooks\Invoke-HandoffRelay.ps1') -PathType Leaf |
                Should -BeTrue
        }

        It 'detects Claude Handoff Relay drift without rewriting it in check mode' {
            $targetRoot = Join-Path $TestDrive 'drifted-claude-home'
            $null = New-Item -ItemType Directory -Path $targetRoot -Force
            '{}' | Set-Content -LiteralPath (Join-Path $targetRoot 'settings.json') -Encoding utf8NoBOM
            $verifier = New-TestMachineVerifier
            & $script:ClaudeHandoffInstaller `
                -TargetRoot $targetRoot `
                -AllowTestOnlyTargetRootOverride `
                -VerifierPath $verifier |
                Out-Null
            $hookPath = Join-Path $targetRoot 'hooks\Invoke-HandoffRelay.ps1'
            Add-Content -LiteralPath $hookPath -Value '# drift probe'

            {
                & $script:ClaudeHandoffInstaller `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Throw '*drift*'
            (Get-Content -LiteralPath $hookPath -Tail 1) | Should -BeExactly '# drift probe'
        }

        It 'uses the canonical source package when invoked from a stale plugin cache' {
            $cachedRoot = Join-Path $TestDrive 'stale-plugin-cache'
            New-Item -ItemType Directory -Path $cachedRoot -Force | Out-Null
            Copy-Item -LiteralPath $script:Synchronizer -Destination $cachedRoot
            $cachedSynchronizer = Join-Path $cachedRoot 'Sync-DevHomeCodexHooks.ps1'
            $targetRoot = Join-Path $TestDrive 'source-delegated-codex-home'

            $verifier = New-TestMachineVerifier
            {
                & $cachedSynchronizer `
                    -SourcePackageRoot $script:PackageRoot `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Quiet
            } | Should -Not -Throw
            {
                & $script:Installer `
                    -TargetRoot $targetRoot `
                    -AllowTestOnlyTargetRootOverride `
                    -VerifierPath $verifier `
                    -Check
            } | Should -Not -Throw
        }
    }

    Context 'Ai-Skills plugin package' {
        It 'declares the lifecycle plugin and bundled operator skill' {
            $manifest = Get-Content -Raw -LiteralPath $script:PluginManifest | ConvertFrom-Json

            $manifest.name | Should -BeExactly 'devhome-lifecycle'
            $manifest.version | Should -Match '^\d+\.\d+\.\d+$'
            $manifest.hooks | Should -BeExactly './hooks/hooks.json'
            $manifest.skills | Should -BeExactly './skills/'
            Test-Path -LiteralPath $script:PluginSkill -PathType Leaf | Should -BeTrue
            (Get-Content -Raw -LiteralPath $script:PluginSkill) | Should -Match '(?m)^name: devhome-lifecycle$'
        }

        It 'documents behavioral health and foreign hook attribution' {
            $skill = Get-Content -Raw -LiteralPath $script:PluginSkill

            $skill | Should -Match 'durable capture output'
            $skill | Should -Match 'exact failing launcher token'
            $skill | Should -Match 'Get-Command python3 -All'
            $skill | Should -Match 'foreign plugin hooks'
            $skill | Should -Match 'does not clear a foreign hook failure'
        }

        It 'registers one reconciliation hook without duplicating behavior hooks' {
            $pluginHooks = Get-Content -Raw -LiteralPath $script:PluginHooksConfig | ConvertFrom-Json
            $eventNames = @($pluginHooks.hooks.PSObject.Properties.Name)

            $eventNames | Should -HaveCount 1
            $eventNames[0] | Should -BeExactly 'SessionStart'
            $definitions = @($pluginHooks.hooks.SessionStart)
            $definitions | Should -HaveCount 1
            $definitions[0].matcher | Should -BeExactly 'startup|resume'

            $commands = @($definitions[0].hooks)
            $commands | Should -HaveCount 1
            $commands[0].command | Should -Match '\$\{PLUGIN_ROOT\}/Sync-DevHomeCodexHooks\.ps1'
            $commands[0].command | Should -Match '-SourcePackageRoot.+Ai-Skills/codex-skills/local-hooks/devhome-lifecycle'
            $commands[0].commandWindows | Should -BeExactly $commands[0].command
            $commands[0].command | Should -Not -Match 'Invoke-RememberAdapter|Invoke-DevHomeHook'
            $commands[0].command | Should -Not -Match 'AllowTestOnly'
        }
    }
}

Describe 'concurrent-safe hooks.json publication' {
    BeforeAll {
        $script:PackageRoot = Split-Path -Parent $PSScriptRoot
        $script:HooksInstaller = Join-Path $script:PackageRoot 'Install-DevHomeCodexHooks.ps1'

        function Get-HooksPublishFunction {
            $text = Get-Content -Raw -LiteralPath $script:HooksInstaller
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
            $functions = @(
                $ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    @('Set-HooksConfigContent', 'Get-HooksConfigBytes') -ccontains $node.Name
                }, $true) | ForEach-Object { $_.Extent.Text }
            )
            if ($functions.Count -lt 2) {
                throw 'Install-DevHomeCodexHooks.ps1 lacks its concurrent-safe hooks.json publication functions.'
            }
            return [scriptblock]::Create(($functions -join "`n"))
        }
    }

    It 'does not write hooks.json with a bare full-file write' {
        $text = Get-Content -Raw -LiteralPath $script:HooksInstaller
        $text | Should -Not -Match 'WriteAllText\(\s*\$targetConfigPath'
        $text | Should -Match '\[System\.IO\.File\]::Replace'
    }

    It 'refuses to replace hooks.json that changed after it was read' {
        . (Get-HooksPublishFunction)
        $target = Join-Path $TestDrive 'conflict\hooks.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        [System.IO.File]::WriteAllText($target, 'current concurrent content')
        $staleBytes = [System.Text.Encoding]::UTF8.GetBytes('content as it was when drift was measured')

        { Set-HooksConfigContent -TargetConfigPath $target -ExpectedExistingBytes $staleBytes -Content 'rendered expected config' -Encoding ([System.Text.UTF8Encoding]::new($false)) } |
            Should -Throw '*oncurrent modification*'
        (Get-Content -Raw -LiteralPath $target) | Should -BeExactly 'current concurrent content'
        @(Get-ChildItem -LiteralPath (Split-Path -Parent $target) -Filter '*.tmp' -Force) | Should -HaveCount 0
    }

    It 'atomically replaces matching content and leaves no temporary file' {
        . (Get-HooksPublishFunction)
        $target = Join-Path $TestDrive 'clean\hooks.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        [System.IO.File]::WriteAllText($target, 'previous owned config')
        $expectedBytes = [System.IO.File]::ReadAllBytes($target)

        Set-HooksConfigContent -TargetConfigPath $target -ExpectedExistingBytes $expectedBytes -Content 'rendered expected config' -Encoding ([System.Text.UTF8Encoding]::new($false))

        (Get-Content -Raw -LiteralPath $target) | Should -BeExactly 'rendered expected config'
        @(Get-ChildItem -LiteralPath (Split-Path -Parent $target) -Filter '*.tmp' -Force) | Should -HaveCount 0
    }

    It 'creates a missing hooks.json without a conflict claim' {
        . (Get-HooksPublishFunction)
        $target = Join-Path $TestDrive 'fresh\hooks.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force

        Set-HooksConfigContent -TargetConfigPath $target -ExpectedExistingBytes $null -Content 'rendered expected config' -Encoding ([System.Text.UTF8Encoding]::new($false))

        (Get-Content -Raw -LiteralPath $target) | Should -BeExactly 'rendered expected config'
    }

    It 'refuses when the destination appeared after it was read' {
        . (Get-HooksPublishFunction)
        $target = Join-Path $TestDrive 'appeared\hooks.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        [System.IO.File]::WriteAllText($target, 'created concurrently')

        { Set-HooksConfigContent -TargetConfigPath $target -ExpectedExistingBytes $null -Content 'rendered expected config' -Encoding ([System.Text.UTF8Encoding]::new($false)) } |
            Should -Throw '*oncurrent modification*'
        (Get-Content -Raw -LiteralPath $target) | Should -BeExactly 'created concurrently'
    }
}

# Engine-neutral on purpose: this block also runs under Windows PowerShell 5.1.
Describe 'DevHome Codex hooks account mode' -Tag 'AccountMode' {
    BeforeAll {
        $script:PackageRoot = Split-Path -Parent $PSScriptRoot
        $script:Installer = Join-Path $script:PackageRoot 'Install-DevHomeCodexHooks.ps1'
        $script:Synchronizer = Join-Path $script:PackageRoot 'Sync-DevHomeCodexHooks.ps1'

        function New-AccountFixture {
            param([string[]] $Accounts = @('alt'))

            $stateRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            $mainRoot = Join-Path $stateRoot 'codex'
            $accountsRoot = Join-Path $stateRoot 'codex-accounts'
            $null = New-Item -ItemType Directory -Path $mainRoot, $accountsRoot -Force
            foreach ($name in $Accounts) {
                $null = New-Item -ItemType Directory -Path (Join-Path $accountsRoot $name) -Force
            }
            $marker = Join-Path $stateRoot 'verifier-called.txt'
            $verifier = Join-Path $stateRoot 'verifier.ps1'
            [System.IO.File]::WriteAllText($verifier, @"
Add-Content -LiteralPath '$marker' -Value 'called'
[pscustomobject]@{
    status = 'VERIFIED'
    machineId = 'snd-desk'
    instanceId = 'ca96d510-7d87-4cec-8e1a-bd8fc3866903'
}
"@)

            [pscustomobject]@{
                StateRoot = $stateRoot
                MainRoot = $mainRoot
                AccountsRoot = $accountsRoot
                Verifier = $verifier
                VerifierMarker = $marker
            }
        }

        function Invoke-FixtureSync {
            param(
                [Parameter(Mandatory)] $Fixture,
                [string] $Account,
                [switch] $Check
            )

            $parameters = @{
                TargetRoot = $Fixture.MainRoot
                AllowTestOnlyTargetRootOverride = $true
                VerifierPath = $Fixture.Verifier
                Check = $Check
            }
            if ($PSBoundParameters.ContainsKey('Account')) {
                $parameters.Account = $Account
            }
            & $script:Synchronizer @parameters
        }

        function Get-TreeSnapshot {
            param([Parameter(Mandatory)][string] $Root)

            @(
                Get-ChildItem -LiteralPath $Root -Recurse -Force |
                    Sort-Object FullName |
                    ForEach-Object {
                        if ($_.PSIsContainer) {
                            $_.FullName
                        }
                        else {
                            '{0}|{1}' -f $_.FullName, [Convert]::ToBase64String(
                                [System.IO.File]::ReadAllBytes($_.FullName)
                            )
                        }
                    }
            ) -join "`n"
        }

        function Invoke-SyncProcess {
            param([Parameter(Mandatory)][string[]] $Arguments)

            $engine = (Get-Process -Id $PID).Path
            $outputPath = Join-Path $TestDrive ('sync-{0}.out' -f [guid]::NewGuid().ToString('N'))
            $errorPath = "$outputPath.err"
            $process = Start-Process -FilePath $engine `
                -WindowStyle Hidden `
                -ArgumentList (@('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $script:Synchronizer) + $Arguments) `
                -RedirectStandardOutput $outputPath `
                -RedirectStandardError $errorPath `
                -Wait `
                -PassThru
            [pscustomobject]@{
                ExitCode = $process.ExitCode
                Error = [System.IO.File]::ReadAllText($errorPath)
            }
        }
    }

    It 'writes the main-rendered hooks.json to the account home and copies no scripts' {
        $fixture = New-AccountFixture
        $accountRoot = Join-Path $fixture.AccountsRoot 'alt'
        $configToml = Join-Path $accountRoot 'config.toml'
        $tomlText = "[hooks.state.`"stale-entry`"]`ntrusted_hash = `"sha256:abc`"`n"
        [System.IO.File]::WriteAllText($configToml, $tomlText)

        Invoke-FixtureSync -Fixture $fixture | Out-Null
        Remove-Item -LiteralPath $fixture.VerifierMarker
        $result = @(Invoke-FixtureSync -Fixture $fixture -Account 'alt')[-1]

        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeTrue -Because 'an account write passes the machine verifier gate'
        $result.Status | Should -BeExactly 'INSTALLED'
        $result.Target | Should -BeExactly $accountRoot
        $result.Files | Should -Be 1
        $result.TrustReviewRequired | Should -BeTrue
        $mainBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.MainRoot 'hooks.json'))
        $accountBytes = [System.IO.File]::ReadAllBytes((Join-Path $accountRoot 'hooks.json'))
        [Convert]::ToBase64String($accountBytes) | Should -BeExactly ([Convert]::ToBase64String($mainBytes))
        [System.Text.Encoding]::UTF8.GetString($accountBytes) |
            Should -Match ([regex]::Escape((Join-Path $fixture.MainRoot 'hooks').Replace('\', '\\')))
        Test-Path -LiteralPath (Join-Path $accountRoot 'hooks') | Should -BeFalse
        [System.IO.File]::ReadAllText($configToml) | Should -BeExactly $tomlText
        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' -Check } | Should -Not -Throw
        (@(Invoke-FixtureSync -Fixture $fixture -Account 'alt' -Check)[-1]).Status | Should -BeExactly 'CURRENT'
    }

    It 'backs up a drifted account hooks.json before replacing it' {
        $fixture = New-AccountFixture
        $accountRoot = Join-Path $fixture.AccountsRoot 'alt'
        $accountConfig = Join-Path $accountRoot 'hooks.json'
        [System.IO.File]::WriteAllText($accountConfig, '{"hooks":{}}')

        $result = @(Invoke-FixtureSync -Fixture $fixture -Account 'alt')[-1]

        $result.Status | Should -BeExactly 'INSTALLED'
        $result.Backup | Should -Not -BeNullOrEmpty
        $result.Backup.StartsWith((Join-Path $accountRoot 'hook-backups'), [System.StringComparison]::OrdinalIgnoreCase) |
            Should -BeTrue
        [System.IO.File]::ReadAllText((Join-Path $result.Backup 'hooks.json')) | Should -BeExactly '{"hooks":{}}'
        Test-Path -LiteralPath (Join-Path $fixture.MainRoot 'hooks.json') | Should -BeFalse
    }

    It 'refuses an account write when the machine verifier does not return VERIFIED' {
        $fixture = New-AccountFixture
        $accountRoot = Join-Path $fixture.AccountsRoot 'alt'
        $accountConfig = Join-Path $accountRoot 'hooks.json'
        [System.IO.File]::WriteAllText($accountConfig, '{"hooks":{}}')
        $unverified = Join-Path $fixture.StateRoot 'verifier-unverified.ps1'
        [System.IO.File]::WriteAllText($unverified, @"
Add-Content -LiteralPath '$($fixture.VerifierMarker)' -Value 'called'
[pscustomobject]@{
    status = 'UNVERIFIED'
    machineId = 'snd-desk'
    instanceId = 'ca96d510-7d87-4cec-8e1a-bd8fc3866903'
}
"@)
        $fixture.Verifier = $unverified

        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' } | Should -Throw '*Machine identity mismatch*'

        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeTrue
        [System.IO.File]::ReadAllText($accountConfig) | Should -BeExactly '{"hooks":{}}'
        Test-Path -LiteralPath (Join-Path $accountRoot 'hook-backups') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $fixture.MainRoot 'hooks.json') | Should -BeFalse
    }

    It 'refuses account <Name> before the verifier or any write' -ForEach @(
        @{ Name = 'missing' }
        @{ Name = 'main' }
        @{ Name = 'MAIN' }
        @{ Name = '..' }
        @{ Name = '.' }
        @{ Name = 'alt.old' }
        @{ Name = 'alt\..\alt' }
        @{ Name = 'alt/x' }
        @{ Name = '..\codex' }
        @{ Name = '2026-12-16' }
        @{ Name = '' }
    ) {
        $fixture = New-AccountFixture -Accounts @('alt', 'main', 'alt.old', '2026-12-16')
        $before = Get-TreeSnapshot -Root $fixture.StateRoot

        { Invoke-FixtureSync -Fixture $fixture -Account $Name } | Should -Throw '*Refusing Codex account*'
        { Invoke-FixtureSync -Fixture $fixture -Account $Name -Check } | Should -Throw '*Refusing Codex account*'

        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeFalse
        Get-TreeSnapshot -Root $fixture.StateRoot | Should -BeExactly $before
    }

    It 'refuses an account home that is a reparse point' {
        $fixture = New-AccountFixture -Accounts @()
        $outside = Join-Path $fixture.StateRoot 'outside-account'
        $null = New-Item -ItemType Directory -Path $outside -Force
        try {
            $null = New-Item -ItemType Junction -Path (Join-Path $fixture.AccountsRoot 'linked') -Target $outside -ErrorAction Stop
        }
        catch {
            Set-ItResult -Skipped -Because "Junction fixture creation is unavailable: $($_.Exception.Message)"
            return
        }

        { Invoke-FixtureSync -Fixture $fixture -Account 'linked' } | Should -Throw '*Refusing Codex account*reparse*'
        { Invoke-FixtureSync -Fixture $fixture -Account 'linked' -Check } | Should -Throw '*Refusing Codex account*reparse*'

        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $outside 'hooks.json') | Should -BeFalse
    }

    It 'refuses an accounts parent that is a reparse point' {
        $fixture = New-AccountFixture -Accounts @()
        $outside = Join-Path $fixture.StateRoot 'outside-accounts'
        $null = New-Item -ItemType Directory -Path (Join-Path $outside 'alt') -Force
        Remove-Item -LiteralPath $fixture.AccountsRoot
        try {
            $null = New-Item -ItemType Junction -Path $fixture.AccountsRoot -Target $outside -ErrorAction Stop
        }
        catch {
            Set-ItResult -Skipped -Because "Junction fixture creation is unavailable: $($_.Exception.Message)"
            return
        }

        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' } | Should -Throw '*Refusing Codex account*reparse*codex-accounts'
        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' -Check } | Should -Throw '*Refusing Codex account*reparse*codex-accounts'

        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $outside 'alt\hooks.json') | Should -BeFalse
    }

    It 'reports account drift in check mode without writing' {
        $fixture = New-AccountFixture
        $accountRoot = Join-Path $fixture.AccountsRoot 'alt'
        $accountConfig = Join-Path $accountRoot 'hooks.json'

        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' -Check } | Should -Throw '*drift*hooks.json missing*'
        Test-Path -LiteralPath $accountConfig | Should -BeFalse

        [System.IO.File]::WriteAllText($accountConfig, '{"hooks":{}}')
        { Invoke-FixtureSync -Fixture $fixture -Account 'alt' -Check } | Should -Throw '*drift*hooks.json differs*'
        [System.IO.File]::ReadAllText($accountConfig) | Should -BeExactly '{"hooks":{}}'
        Test-Path -LiteralPath $fixture.VerifierMarker | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $accountRoot 'hook-backups') | Should -BeFalse
    }

    It 'exits a drifted check with the same code in account and main mode' {
        $fixture = New-AccountFixture
        $common = @('-TargetRoot', $fixture.MainRoot, '-AllowTestOnlyTargetRootOverride', '-VerifierPath', $fixture.Verifier, '-Check', '-Quiet')

        $main = Invoke-SyncProcess -Arguments $common
        $account = Invoke-SyncProcess -Arguments ($common + @('-Account', 'alt'))

        $main.ExitCode | Should -Not -Be 0
        $account.ExitCode | Should -Be $main.ExitCode
        $account.Error | Should -Match 'hooks\.json missing'
        Test-Path -LiteralPath (Join-Path $fixture.AccountsRoot 'alt\hooks.json') | Should -BeFalse
    }

    It 'keeps main mode installing the closed hook set into the main home only' {
        $fixture = New-AccountFixture
        $before = Get-TreeSnapshot -Root $fixture.AccountsRoot

        $result = @(Invoke-FixtureSync -Fixture $fixture)[-1]

        $result.Status | Should -BeExactly 'INSTALLED'
        $result.Target | Should -BeExactly $fixture.MainRoot
        $result.Files | Should -Be 3
        foreach ($relativePath in @('hooks.json', 'hooks\Invoke-DevHomeHook.ps1', 'hooks\Invoke-HandoffRelay.ps1')) {
            Test-Path -LiteralPath (Join-Path $fixture.MainRoot $relativePath) -PathType Leaf | Should -BeTrue
        }
        Get-TreeSnapshot -Root $fixture.AccountsRoot | Should -BeExactly $before
        { Invoke-FixtureSync -Fixture $fixture -Check } | Should -Not -Throw
    }
}
