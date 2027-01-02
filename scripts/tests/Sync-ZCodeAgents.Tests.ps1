BeforeAll {
    $script:RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
    $script:SyncScript = Join-Path $script:RepoRoot "scripts\Sync-ZCodeAgents.ps1"
    $script:CanonicalAgents = Join-Path $script:RepoRoot "zcode-skills\agent-definitions"

    function New-AgentSource {
        param ([Parameter(Mandatory)][string]$Root, [string[]]$Names = @("alpha", "beta"))
        New-Item -ItemType Directory -Path $Root -Force | Out-Null
        foreach ($name in $Names) {
            $lines = @(
                '---',
                "name: $name",
                'description: "Worker for the projection tests."',
                '---',
                '',
                "# $name",
                'Read only.'
            )
            [System.IO.File]::WriteAllText((Join-Path $Root "$name.md"), ($lines -join "`n") + "`n")
        }
    }
}

Describe "Sync-ZCodeAgents" -Tag 'ZCodeAgents' {
    Context "check mode (read-only)" {
        It "reports drift and exits non-zero when the target is missing" {
            $target = Join-Path $TestDrive 'missing-target'
            $out = & $script:SyncScript -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Not -Be 0
            ($out -join "`n") | Should -Match 'missing: builder\.md'
        }

        It "reports drift and exits non-zero when a projected file differs" {
            $target = Join-Path $TestDrive 'drifted-target'
            & $script:SyncScript -TargetAgentsRoot $target -Apply | Out-Null
            $LASTEXITCODE | Should -Be 0
            Set-Content -LiteralPath (Join-Path $target 'builder.md') -Value 'drifted'

            $out = & $script:SyncScript -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Not -Be 0
            ($out -join "`n") | Should -Match 'changed: builder\.md'
        }

        It "exits zero and changes nothing when the target is in sync" {
            $target = Join-Path $TestDrive 'synced-target'
            & $script:SyncScript -TargetAgentsRoot $target -Apply | Out-Null
            $before = Get-ChildItem -LiteralPath $target -File | ForEach-Object { $_.Name + ':' + (Get-FileHash -LiteralPath $_.FullName).Hash }

            $out = & $script:SyncScript -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Be 0
            ($out -join "`n") | Should -Match 'in-sync'
            $after = Get-ChildItem -LiteralPath $target -File | ForEach-Object { $_.Name + ':' + (Get-FileHash -LiteralPath $_.FullName).Hash }
            $after | Should -Be $before
        }

        It "does not count line endings as a difference" {
            $source = Join-Path $TestDrive 'lf-source'
            $target = Join-Path $TestDrive 'crlf-target'
            New-AgentSource -Root $source
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target 'alpha.md') -Value ([System.IO.File]::ReadAllText((Join-Path $source 'alpha.md')) -replace "`n", "`r`n") -NoNewline
            Set-Content -LiteralPath (Join-Path $target 'beta.md') -Value ([System.IO.File]::ReadAllText((Join-Path $source 'beta.md')) -replace "`n", "`r`n") -NoNewline

            $out = & $script:SyncScript -SourceRoot $source -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Be 0
            ($out -join "`n") | Should -Match 'in-sync'
        }

        It "reports a file that differs only in capitalization as changed" {
            $source = Join-Path $TestDrive 'case-source'
            $target = Join-Path $TestDrive 'case-target'
            New-AgentSource -Root $source
            & $script:SyncScript -SourceRoot $source -TargetAgentsRoot $target -Apply | Out-Null
            [System.IO.File]::WriteAllText(
                (Join-Path $target 'alpha.md'),
                [System.IO.File]::ReadAllText((Join-Path $source 'alpha.md')).Replace('Read only.', 'READ ONLY.'))

            $out = & $script:SyncScript -SourceRoot $source -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Not -Be 0
            ($out -join "`n") | Should -Match 'changed: alpha\.md'
        }

        It "lists a worker the source does not hold as unmanaged and stays in sync" {
            $target = Join-Path $TestDrive 'unmanaged-target'
            & $script:SyncScript -TargetAgentsRoot $target -Apply | Out-Null
            Set-Content -LiteralPath (Join-Path $target 'made-in-settings.md') -Value 'made in the ZCode settings'

            $out = & $script:SyncScript -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Be 0
            ($out -join "`n") | Should -Match 'unmanaged: made-in-settings\.md'
        }
    }

    Context "apply mode" {
        It "projects every canonical agent and nothing else" {
            $target = Join-Path $TestDrive 'apply-target'
            $out = & $script:SyncScript -TargetAgentsRoot $target -Apply 2>&1
            $LASTEXITCODE | Should -Be 0
            ($out -join "`n") | Should -Match 'projected'

            $sourceFiles = @(Get-ChildItem -LiteralPath $script:CanonicalAgents -File -Filter "*.md" | Where-Object { $_.Name -ne "README.md" })
            $sourceFiles.Count | Should -BeGreaterThan 0
            (Get-ChildItem -LiteralPath $target -File).Count | Should -Be $sourceFiles.Count
            Test-Path -LiteralPath (Join-Path $target 'README.md') | Should -BeFalse
            foreach ($file in $sourceFiles) {
                $projected = Join-Path $target $file.Name
                (Get-FileHash -LiteralPath $projected).Hash |
                    Should -BeExactly (Get-FileHash -LiteralPath $file.FullName).Hash
            }

            $out = & $script:SyncScript -TargetAgentsRoot $target 2>&1
            $LASTEXITCODE | Should -Be 0
        }

        It "replaces a changed file and preserves an unmanaged sibling" {
            $source = Join-Path $TestDrive 'replace-source'
            $target = Join-Path $TestDrive 'replace-target'
            New-AgentSource -Root $source
            & $script:SyncScript -SourceRoot $source -TargetAgentsRoot $target -Apply | Out-Null
            Set-Content -LiteralPath (Join-Path $target 'alpha.md') -Value 'stale'
            Set-Content -LiteralPath (Join-Path $target 'local-worker.md') -Value 'keep me'

            $out = & $script:SyncScript -SourceRoot $source -TargetAgentsRoot $target -Apply 2>&1
            $LASTEXITCODE | Should -Be 0
            (Get-Content -LiteralPath (Join-Path $target 'alpha.md') -Raw) |
                Should -BeExactly (Get-Content -LiteralPath (Join-Path $source 'alpha.md') -Raw)
            (Get-Content -LiteralPath (Join-Path $target 'local-worker.md') -Raw).Trim() | Should -BeExactly 'keep me'
        }
    }

    Context "refusals" {
        It "refuses a source file whose frontmatter name is not its file name" {
            $source = Join-Path $TestDrive 'name-source'
            New-AgentSource -Root $source
            (Get-Content -LiteralPath (Join-Path $source 'alpha.md')) -replace '^name: alpha$', 'name: other' |
                Set-Content -LiteralPath (Join-Path $source 'alpha.md')

            { & $script:SyncScript -SourceRoot $source -TargetAgentsRoot (Join-Path $TestDrive 'name-target') -Apply } |
                Should -Throw "*frontmatter name is 'other'*"
            Test-Path -LiteralPath (Join-Path $TestDrive 'name-target') | Should -BeFalse
        }

        It "refuses a source file without a description" {
            $source = Join-Path $TestDrive 'description-source'
            New-AgentSource -Root $source
            (Get-Content -LiteralPath (Join-Path $source 'beta.md')) | Where-Object { $_ -notmatch '^description:' } |
                Set-Content -LiteralPath (Join-Path $source 'beta.md')

            { & $script:SyncScript -SourceRoot $source -TargetAgentsRoot (Join-Path $TestDrive 'description-target') -Apply } |
                Should -Throw '*no description*'
        }

        It "refuses an unsafe worker name" {
            $source = Join-Path $TestDrive 'unsafe-source'
            New-AgentSource -Root $source -Names @('Bad_Name')
            { & $script:SyncScript -SourceRoot $source -TargetAgentsRoot (Join-Path $TestDrive 'unsafe-target') -Apply } |
                Should -Throw '*lowercase letters, digits and hyphens*'
        }

        It "refuses a source folder without agent files" {
            $source = Join-Path $TestDrive 'empty-source'
            New-Item -ItemType Directory -Path $source -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $source 'README.md') -Value 'only a readme'
            { & $script:SyncScript -SourceRoot $source -TargetAgentsRoot (Join-Path $TestDrive 'empty-target') -Apply } |
                Should -Throw '*No agent files*'
        }

        It "refuses a target that resolves inside the source folder" {
            $inside = Join-Path $script:CanonicalAgents 'sub\dir'
            { & $script:SyncScript -TargetAgentsRoot $inside -Apply } |
                Should -Throw '*inside the source*'
        }

        It "refuses a target that is a reparse point and leaves what it points to untouched" {
            $realDirectory = Join-Path $TestDrive 'junction-real'
            New-Item -ItemType Directory -Path $realDirectory -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $realDirectory 'keep.txt') -Value 'keep'
            $junction = Join-Path $TestDrive 'junction-link'
            New-Item -ItemType Junction -Path $junction -Target $realDirectory | Out-Null

            { & $script:SyncScript -TargetAgentsRoot $junction -Apply } |
                Should -Throw '*reparse point*'
            Test-Path -LiteralPath (Join-Path $realDirectory 'keep.txt') | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $realDirectory 'builder.md') | Should -BeFalse
        }

        It "refuses a target that is a file" {
            $filePath = Join-Path $TestDrive 'target-file'
            Set-Content -LiteralPath $filePath -Value 'not a directory'

            { & $script:SyncScript -TargetAgentsRoot $filePath -Apply } |
                Should -Throw '*not a directory*'
        }
    }
}
