param (
    [Parameter(Mandatory=$false)]
    [ValidateSet("Both", "Codex", "Claude")]
    [string]$Provider = "Both",

    [Parameter(Mandatory=$false)]
    [string[]]$CodexTargets,

    [Parameter(Mandatory=$false)]
    [string[]]$ClaudeTargets,

    [Parameter(Mandatory=$false)]
    [ValidateNotNullOrEmpty()]
    [string[]]$SkillNames,

    [Parameter(Mandatory=$false)]
    [switch]$AllowSourceOnly,

    [Parameter(Mandatory=$false)]
    [ValidateSet("None", "DevHomeLifecycle")]
    [string]$CodexLocalPlugin = "None",

    [Parameter(Mandatory=$false)]
    [ValidatePattern('\A[A-Za-z][A-Za-z0-9-]{0,31}\z')]
    [string]$CodexLocalPluginAccount = "main",

    [Parameter(Mandatory=$false)]
    [switch]$Force,

    [Parameter(Mandatory=$false)]
    [switch]$DryRun,

    [Parameter(Mandatory=$false)]
    [switch]$Check,

    [Parameter(Mandatory=$false)]
    [switch]$PruneRetiredOnly
)

$ErrorActionPreference = "Stop"

if ($Check -and ($Force -or $DryRun)) {
    throw "Check cannot be combined with Force or DryRun; it is already read-only"
}
if ($PruneRetiredOnly -and ($Check -or $SkillNames -or $AllowSourceOnly -or $Force)) {
    throw "PruneRetiredOnly cannot be combined with Check, SkillNames, AllowSourceOnly, or Force"
}
if ($PruneRetiredOnly -and $CodexLocalPlugin -ne "None") {
    throw "PruneRetiredOnly cannot be combined with CodexLocalPlugin"
}
if ($SkillNames -and $Provider -eq "Both") {
    throw "SkillNames requires a single provider: Codex or Claude"
}
if ($SkillNames -and $CodexLocalPlugin -ne "None") {
    throw "Synchronize the local plugin in a separate invocation from selected skills"
}
if ($AllowSourceOnly -and (-not $SkillNames -or
        ($Provider -eq 'Codex' -and -not $CodexTargets) -or
        ($Provider -eq 'Claude' -and -not $ClaudeTargets))) {
    throw "AllowSourceOnly requires SkillNames and explicit targets for the selected provider"
}
if ($PSBoundParameters.ContainsKey('CodexLocalPluginAccount') -and $CodexLocalPlugin -eq "None") {
    throw "CodexLocalPluginAccount requires a CodexLocalPlugin choice"
}

$ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptRoot
$RetiredSkillsPath = Join-Path $ScriptRoot "retired-skills.json"

function Get-RetiredSkillRecords {
    if (-not (Test-Path -LiteralPath $RetiredSkillsPath -PathType Leaf)) {
        throw "Retired skill registry missing: $RetiredSkillsPath"
    }

    $Registry = Get-Content -Raw -LiteralPath $RetiredSkillsPath | ConvertFrom-Json
    if ($Registry.schema -notin @("ai-skills/retired-skills/v1","ai-skills/retired-skills/v2")) {
        throw "Unsupported retired skill registry schema: $($Registry.schema)"
    }

    $Records = @($Registry.retired_skills)
    if ($Records.Count -eq 0) {
        throw "Retired skill registry is empty: $RetiredSkillsPath"
    }

    $Seen = @{}
    foreach ($Record in $Records) {
        $Name = [string]$Record.name
        $Replacement = [string]$Record.replacement
        if ($Name -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
            throw "Unsafe retired skill name in registry: $Name"
        }
        if ([string]::IsNullOrWhiteSpace($Replacement)) {
            throw "Retired skill '$Name' has no replacement route"
        }
        if ($Record.PSObject.Properties["provider"] -and $Record.provider -notin @("Codex", "Claude")) {
            throw "Invalid provider for retired skill '$Name'"
        }
        if ($Seen.ContainsKey($Name)) {
            throw "Duplicate retired skill in registry: $Name"
        }
        $Seen[$Name] = $true
    }

    return @($Records | Sort-Object name)
}

$RetiredSkillRecords = Get-RetiredSkillRecords

if ($Provider -eq "Claude" -and $CodexLocalPlugin -ne "None") {
    throw "CodexLocalPlugin requires Provider Codex or Both"
}

function Test-GeneratedPackageArtifact {
    param ([string]$Path)

    return ($Path -match '(^|[\\/])__pycache__([\\/]|$)' -or $Path -match '\.py[co]$')
}

function Get-PathIdentity {
    param ([string]$Path)

    $FullPath = [System.IO.Path]::GetFullPath($Path)
    $Item = Get-Item -LiteralPath $FullPath -Force -ErrorAction SilentlyContinue
    if ($Item -and $Item.LinkType -and $Item.Target) {
        return [System.IO.Path]::GetFullPath([string]@($Item.Target)[0])
    }

    $ParentPath = Split-Path -Parent $FullPath
    $ParentItem = Get-Item -LiteralPath $ParentPath -Force -ErrorAction SilentlyContinue
    if ($ParentItem -and $ParentItem.LinkType -and $ParentItem.Target) {
        return Join-Path ([string]@($ParentItem.Target)[0]) (Split-Path -Leaf $FullPath)
    }

    return $FullPath
}

function Get-PackageFiles {
    param ([string]$SourcePath)

    $SourcePrefix = [System.IO.Path]::GetFullPath($SourcePath).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar,
        [System.IO.Path]::AltDirectorySeparatorChar
    ) + [System.IO.Path]::DirectorySeparatorChar
    return @(Get-ChildItem -LiteralPath $SourcePath -Recurse -File -Force |
        Where-Object { -not (Test-GeneratedPackageArtifact $_.FullName) } |
        ForEach-Object { $_.FullName.Substring($SourcePrefix.Length) })
}

function Test-SameFileContent {
    param (
        [string]$SourceFile,
        [string]$TargetFile
    )

    # ISO-8859-1 (Latin-1) maps each byte to one char, so these strings are the raw bytes. Text
    # compares with CRLF folded to LF, because a line-ending flip is not drift; a
    # NUL byte marks a binary file, which compares raw.
    $SourceBytes = [System.IO.File]::ReadAllBytes($SourceFile)
    $TargetBytes = [System.IO.File]::ReadAllBytes($TargetFile)
    $SourceText = [System.Text.Encoding]::GetEncoding(28591).GetString($SourceBytes)
    $TargetText = [System.Text.Encoding]::GetEncoding(28591).GetString($TargetBytes)
    if ([Array]::IndexOf($SourceBytes, [byte]0) -lt 0 -and [Array]::IndexOf($TargetBytes, [byte]0) -lt 0) {
        $SourceText = $SourceText.Replace("`r`n", "`n")
        $TargetText = $TargetText.Replace("`r`n", "`n")
    }
    return [string]::Equals($SourceText, $TargetText, [System.StringComparison]::Ordinal)
}

function Copy-CleanDirectory {
    param (
        [string]$SourcePath,
        [string]$TargetPath
    )

    New-Item -ItemType Directory -Path $TargetPath -Force | Out-Null
    foreach ($RelativeFile in Get-PackageFiles $SourcePath) {
        $TargetFile = Join-Path $TargetPath $RelativeFile
        New-Item -ItemType Directory -Path (Split-Path -Parent $TargetFile) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $SourcePath $RelativeFile) -Destination $TargetFile -Force
    }

    Get-ChildItem -LiteralPath $TargetPath -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { Test-GeneratedPackageArtifact $_.FullName } |
        Remove-Item -Force
    Get-ChildItem -LiteralPath $TargetPath -Recurse -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq "__pycache__" } |
        Sort-Object FullName -Descending |
        Remove-Item -Recurse -Force
}

function Test-FullyQualifiedPath {
    param ([string]$Path)

    # Root-relative ("\state\claude") and drive-relative ("C:state") paths
    # resolve against the process's current drive or directory, so a target
    # that is not fully qualified can silently redirect writes.
    return ($Path -match '^[A-Za-z]:[\\/]' -or $Path.StartsWith('\\'))
}

function Get-UniquePaths {
    param ([string[]]$Paths, [switch]$ForWrite, [object]$Selection)

    $Seen = @{}
    $Result = @()

    foreach ($Path in @($Paths)) {
        if ([string]::IsNullOrWhiteSpace($Path)) {
            continue
        }

        $Expanded = [Environment]::ExpandEnvironmentVariables($Path)
        if (-not (Test-FullyQualifiedPath $Expanded)) {
            throw "Target paths must be fully qualified (drive or UNC): $Path"
        }
        $FullPath = [System.IO.Path]::GetFullPath($Expanded).TrimEnd(
            [System.IO.Path]::DirectorySeparatorChar,
            [System.IO.Path]::AltDirectorySeparatorChar
        )
        if ($FullPath -ceq [System.IO.Path]::GetPathRoot($FullPath).TrimEnd(
                [System.IO.Path]::DirectorySeparatorChar,
                [System.IO.Path]::AltDirectorySeparatorChar
            )) {
            throw "Refusing a filesystem root as a target: $FullPath"
        }
        if ($ForWrite) {
            Assert-WritableSkillTarget -TargetRoot $FullPath -Selection $Selection
        }
        $Key = (Get-PathIdentity $FullPath).TrimEnd(
            [System.IO.Path]::DirectorySeparatorChar,
            [System.IO.Path]::AltDirectorySeparatorChar
        ).ToLowerInvariant()
        if (-not $Seen.ContainsKey($Key)) {
            $Seen[$Key] = $true
            $Result += $FullPath
        }
    }

    return @($Result)
}

function Get-DefaultCodexTargets {
    $Paths = @()
    $resolveIdentity = {
        param ([string]$Path)
        if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
        return (Get-PathIdentity $Path).TrimEnd(
            [System.IO.Path]::DirectorySeparatorChar,
            [System.IO.Path]::AltDirectorySeparatorChar
        )
    }
    $testDesktopHome = {
        param ([string]$HomePath)
        $resolved = & $resolveIdentity $HomePath
        if ([string]::IsNullOrWhiteSpace($resolved)) { return $false }
        $leaf = Split-Path -Leaf $resolved
        return ($leaf -ieq 'codex-app' -or $leaf -ieq 'codex-accounts')
    }
    $testManagedAccountSkills = {
        param ([string]$SkillsRoot)
        return (
            (Test-Path -LiteralPath (Join-Path $SkillsRoot 'project.toml.template') -PathType Leaf) -or
            (Test-Path -LiteralPath (Join-Path $SkillsRoot 'qa\SKILL.md') -PathType Leaf)
        )
    }

    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_HOME) -and -not (& $testDesktopHome $env:CODEX_HOME)) {
        $resolvedCodexHome = & $resolveIdentity $env:CODEX_HOME
        $codexParent = Split-Path -Parent $resolvedCodexHome
        $codexParentLeaf = if ($codexParent) { Split-Path -Leaf $codexParent } else { '' }
        $codexHomeSkills = Join-Path $env:CODEX_HOME 'skills'
        if ($codexParentLeaf -ine 'codex-accounts' -or (& $testManagedAccountSkills $codexHomeSkills)) {
            $Paths += $codexHomeSkills
        }
    }

    $AgentsSkills = Join-Path $HOME '.agents\skills'
    if (Test-Path -LiteralPath $AgentsSkills -PathType Container) {
        $Paths += $AgentsSkills
    }

    $HomeCodex = Join-Path $HOME '.codex'
    if (-not (& $testDesktopHome $HomeCodex)) {
        $Paths += (Join-Path $HomeCodex 'skills')
    }

    if (-not [string]::IsNullOrWhiteSpace($env:MACHINE_CODE_ROOT)) {
        if (-not (Test-FullyQualifiedPath $env:MACHINE_CODE_ROOT)) {
            throw 'MACHINE_CODE_ROOT must be fully qualified'
        }
        $AgentsStateSkills = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/agents/skills'
        if (Test-Path -LiteralPath $AgentsStateSkills -PathType Container) {
            $Paths += $AgentsStateSkills
        }
        $LegacyCodexSkills = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/codex/skills'
        if (Test-Path -LiteralPath $LegacyCodexSkills -PathType Container) {
            $Paths += $LegacyCodexSkills
        }
        $AccountsRoot = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/codex-accounts'
        if (Test-Path -LiteralPath $AccountsRoot -PathType Container) {
            foreach ($acct in Get-ChildItem -LiteralPath $AccountsRoot -Directory -ErrorAction SilentlyContinue) {
                $acctSkills = Join-Path $acct.FullName 'skills'
                if (& $testManagedAccountSkills $acctSkills) {
                    $Paths += $acctSkills
                }
            }
        }
    }

    return Get-UniquePaths @($Paths)
}

function Get-DefaultClaudeTargets {
    $Paths = @()

    # CLAUDE_CONFIG_DIR is the native selector set by the Claude account
    # launchers (Invoke-ClaudeAlternateShortcut), so an operator running from
    # a selected alternate account gets that account's skills root. Explicit
    # -ClaudeTargets still bypasses this function entirely.
    if (-not [string]::IsNullOrWhiteSpace($env:CLAUDE_CONFIG_DIR)) {
        $Paths += (Join-Path $env:CLAUDE_CONFIG_DIR "skills")
    }
    if (-not [string]::IsNullOrWhiteSpace($env:CLAUDE_HOME)) {
        $Paths += (Join-Path $env:CLAUDE_HOME "skills")
    }

    $Paths += (Join-Path $HOME ".claude\skills")

    if (-not [string]::IsNullOrWhiteSpace($env:MACHINE_CODE_ROOT)) {
        if (-not (Test-FullyQualifiedPath $env:MACHINE_CODE_ROOT)) {
            throw 'MACHINE_CODE_ROOT must be fully qualified'
        }
        $StateRoot = Join-Path $env:MACHINE_CODE_ROOT 'DevHome/state/claude'
        if (Test-Path -LiteralPath $StateRoot) {
            $Paths += (Join-Path $StateRoot 'skills')
        }
    }

    return Get-UniquePaths @($Paths)
}

function Copy-ManifestFile {
    param (
        [string]$SourceRoot,
        [string]$TargetRoot,
        [string]$RelativePath
    )

    $SourcePath = Join-Path $SourceRoot ($RelativePath -replace "/", [System.IO.Path]::DirectorySeparatorChar)
    $TargetPath = Join-Path $TargetRoot ($RelativePath -replace "/", [System.IO.Path]::DirectorySeparatorChar)

    if (-not (Test-Path $SourcePath)) {
        throw "Manifest references missing file: $SourcePath"
    }

    if ((Test-Path $TargetPath) -and -not $Force) {
        return "skipped"
    }

    if ($DryRun) {
        return "would-copy"
    }

    New-Item -ItemType Directory -Path (Split-Path -Parent $TargetPath) -Force | Out-Null
    Copy-Item -LiteralPath $SourcePath -Destination $TargetPath -Force
    return "copied"
}

function Repair-MissingFiles {
    param (
        [string]$ProviderName,
        [string]$Kind,
        [string]$Name,
        [string]$SourcePath,
        [string]$TargetPath
    )

    # Without -Force an existing directory is only topped up: copy the source
    # files it lacks and never overwrite one that is there, so local edits survive.
    $Missing = @(Get-PackageFiles $SourcePath | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $TargetPath $_) -PathType Leaf)
    })
    if ($Missing.Count -eq 0) {
        return "skipped"
    }

    $Action = "repaired"
    if ($DryRun) {
        $Action = "would-repair"
    } else {
        foreach ($RelativeFile in $Missing) {
            $TargetFile = Join-Path $TargetPath $RelativeFile
            New-Item -ItemType Directory -Path (Split-Path -Parent $TargetFile) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $SourcePath $RelativeFile) -Destination $TargetFile -Force
        }
    }

    $MissingList = ($Missing -replace "\\", "/") -join ", "
    Write-Host "$Kind $Action [$ProviderName]: $Name ($($Missing.Count) missing: $MissingList) -> $TargetPath"
    return $Action
}

function Copy-SkillDirectory {
    param (
        [string]$ProviderName,
        [string]$SourceRoot,
        [string]$TargetRoot,
        [string]$SkillName
    )

    $SourcePath = Join-Path $SourceRoot ("skills\" + $SkillName)
    $TargetPath = Join-Path $TargetRoot $SkillName

    if (-not (Test-Path (Join-Path $SourcePath "SKILL.md"))) {
        throw "Manifest references missing skill: $SourcePath"
    }

    if ((Test-Path $TargetPath) -and -not $Force) {
        return Repair-MissingFiles -ProviderName $ProviderName -Kind "Skill" -Name $SkillName -SourcePath $SourcePath -TargetPath $TargetPath
    }

    if ($DryRun) {
        if (Test-Path $TargetPath) {
            return "would-refresh"
        }
        return "would-copy"
    }

    Copy-CleanDirectory -SourcePath $SourcePath -TargetPath $TargetPath

    if (Test-Path $TargetPath) {
        return "copied"
    }

    return "missing"
}

function Copy-ManifestDirectory {
    param (
        [string]$ProviderName,
        [string]$SourceRoot,
        [string]$TargetRoot,
        [string]$RelativePath
    )

    $SourcePath = Join-Path $SourceRoot ($RelativePath -replace "/", [System.IO.Path]::DirectorySeparatorChar)
    $TargetPath = Join-Path $TargetRoot ($RelativePath -replace "/", [System.IO.Path]::DirectorySeparatorChar)

    if (-not (Test-Path $SourcePath)) {
        throw "Manifest references missing directory: $SourcePath"
    }

    if ((Test-Path $TargetPath) -and -not $Force) {
        return Repair-MissingFiles -ProviderName $ProviderName -Kind "Directory" -Name $RelativePath -SourcePath $SourcePath -TargetPath $TargetPath
    }

    if ($DryRun) {
        if (Test-Path $TargetPath) {
            return "would-refresh"
        }
        return "would-copy"
    }

    Copy-CleanDirectory -SourcePath $SourcePath -TargetPath $TargetPath

    if (Test-Path $TargetPath) {
        return "copied"
    }

    return "missing"
}

function Assert-WritableSkillTarget {
    param ([string]$TargetRoot, [object]$Selection)

    # A provider home may be an alias. Stop at the skills boundary: writing
    # through a projected root or managed entry can change other accounts.
    if (-not (Test-Path -LiteralPath $TargetRoot)) { return }
    $Root = Get-Item -LiteralPath $TargetRoot -Force
    if ($Root.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to modify linked skills root: $TargetRoot"
    }
    if (-not $Root.PSIsContainer) { throw "Skills root is not a directory: $TargetRoot" }
    if (-not $Selection) { return } # Prune only. A retired link is unlinked as a leaf.

    foreach ($Relative in ($Selection.Skills + $Selection.SupportDirectories + $Selection.SupportFiles)) {
        $Path = $TargetRoot
        foreach ($Part in ($Relative -split '[\\/]')) {
            $Path = Join-Path $Path $Part
            if (-not (Test-Path -LiteralPath $Path)) { break }
            $Item = Get-Item -LiteralPath $Path -Force
            if (($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $Item.LinkType) {
                throw "Refusing to modify linked package entry: $Path"
            }
        }
        # Force refresh also cleans generated files below managed directories.
        if (Test-Path -LiteralPath $Path -PathType Container) {
            # NTFS hard links share file bytes without setting ReparsePoint.
            $Link = Get-ChildItem -LiteralPath $Path -Recurse -Force |
                Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $_.LinkType } |
                Select-Object -First 1
            if ($Link) { throw "Refusing to modify linked package entry: $($Link.FullName)" }
        }
    }
}

function Remove-RetiredSkillDirectories {
    param (
        [string]$ProviderName,
        [string]$TargetRoot,
        [object[]]$RetiredSkills
    )

    $TargetFull = [System.IO.Path]::GetFullPath($TargetRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar,
        [System.IO.Path]::AltDirectorySeparatorChar
    )
    $TargetPrefix = $TargetFull + [System.IO.Path]::DirectorySeparatorChar
    $Pruned = @()

    foreach ($Record in @($RetiredSkills)) {
        if ($Record.PSObject.Properties["provider"] -and $Record.provider -ne $ProviderName) {
            continue
        }
        $Name = [string]$Record.name
        $Replacement = [string]$Record.replacement
        $RetiredPath = [System.IO.Path]::GetFullPath((Join-Path $TargetFull $Name))
        if (-not $RetiredPath.StartsWith($TargetPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Refusing retired skill path outside target root: $RetiredPath"
        }
        if (-not (Test-Path -LiteralPath $RetiredPath)) {
            continue
        }

        $Item = Get-Item -LiteralPath $RetiredPath -Force
        if (-not $Item.PSIsContainer) {
            throw "Retired skill target is not a directory: $RetiredPath"
        }

        $Action = "removed"
        if ($DryRun) {
            $Action = "would-remove"
        } elseif ($Item.LinkType) {
            Remove-Item -LiteralPath $RetiredPath -Force
        } else {
            Remove-Item -LiteralPath $RetiredPath -Recurse -Force
        }

        Write-Host "Retired skill $Action [$ProviderName]: $Name -> $Replacement ($RetiredPath)"
        $Pruned += $Name
    }

    return @($Pruned)
}

function Get-ProviderSelection {
    param (
        [string]$ProviderName,
        [string]$PackageDirectory
    )

    $PackageRoot = Join-Path $RepoRoot $PackageDirectory
    $ManifestPath = Join-Path $PackageRoot "package\install-manifest.json"

    if (-not (Test-Path $ManifestPath)) {
        throw "$ProviderName package manifest missing: $ManifestPath"
    }

    $Manifest = Get-Content -Raw $ManifestPath | ConvertFrom-Json
    $Skills = @($Manifest.default_skills) + @($Manifest.optional_skills)
    $SupportFiles = @($Manifest.contract_files) + @($Manifest.optional_contract_files) + @($Manifest.runtime_files)
    $SupportDirectories = @($Manifest.runtime_directories)
    if ($SkillNames) {
        $AllowedSkills = @($Skills)
        if ($AllowSourceOnly) {
            $AllowedSkills += @($Manifest.source_only_skills)
        }
        foreach ($Name in $SkillNames) {
            if ($Name -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$' -or $Name -notin $AllowedSkills) {
                throw "Invalid selected skill '$Name' for $ProviderName"
            }
            if (-not (Test-Path -LiteralPath (Join-Path $PackageRoot "skills\$Name\SKILL.md") -PathType Leaf)) {
                throw "Invalid selected skill '$Name': source SKILL.md missing"
            }
        }
        $Skills = @($SkillNames | Select-Object -Unique)
        $SupportFiles = @()
        $SupportDirectories = @()
    }

    return [pscustomobject]@{
        PackageRoot = $PackageRoot
        Skills = @($Skills)
        SupportFiles = @($SupportFiles)
        SupportDirectories = @($SupportDirectories)
    }
}

function Get-InstallFindings {
    param (
        [string]$ProviderName,
        [string]$TargetRoot,
        [object]$Selection,
        [switch]$IncludeDrift
    )

    # One entry per selected source file; skills install at the target root, not
    # under skills\, so each entry carries both of its paths.
    $Entries = @()
    foreach ($File in $Selection.SupportFiles) {
        $NativeFile = $File -replace "/", [System.IO.Path]::DirectorySeparatorChar
        $Entries += [pscustomobject]@{
            Kind = "File"
            Path = $File
            Source = Join-Path $Selection.PackageRoot $NativeFile
            Target = Join-Path $TargetRoot $NativeFile
        }
    }
    $Groups = @(
        foreach ($Directory in $Selection.SupportDirectories) {
            $NativeDirectory = $Directory -replace "/", [System.IO.Path]::DirectorySeparatorChar
            @{ Kind = "Directory"; Name = $Directory; Source = Join-Path $Selection.PackageRoot $NativeDirectory; Target = Join-Path $TargetRoot $NativeDirectory }
        }
        foreach ($Skill in $Selection.Skills) {
            @{ Kind = "Skill"; Name = $Skill; Source = Join-Path $Selection.PackageRoot "skills\$Skill"; Target = Join-Path $TargetRoot $Skill }
        }
    )
    foreach ($Group in $Groups) {
        foreach ($RelativeFile in Get-PackageFiles $Group.Source) {
            $Entries += [pscustomobject]@{
                Kind = $Group.Kind
                Path = "$($Group.Name)/$($RelativeFile -replace "\\", "/")"
                Source = Join-Path $Group.Source $RelativeFile
                Target = Join-Path $Group.Target $RelativeFile
            }
        }
    }

    foreach ($Entry in $Entries) {
        if (-not (Test-Path -LiteralPath $Entry.Source -PathType Leaf)) {
            throw "Manifest references missing file: $($Entry.Source)"
        }

        $Status = $null
        if (-not (Test-Path -LiteralPath $Entry.Target -PathType Leaf)) {
            $Status = "Missing"
        } elseif ($IncludeDrift -and -not (Test-SameFileContent -SourceFile $Entry.Source -TargetFile $Entry.Target)) {
            $Status = "Drifted"
        }
        if ($Status) {
            [pscustomobject]@{
                Provider = $ProviderName
                Target = $TargetRoot
                Kind = $Entry.Kind
                Path = $Entry.Path
                Status = $Status
            }
        }
    }
}

function Test-ProviderPackage {
    param (
        [string]$ProviderName,
        [string]$PackageDirectory,
        [string[]]$TargetRoots
    )

    $Selection = Get-ProviderSelection -ProviderName $ProviderName -PackageDirectory $PackageDirectory
    $Targets = Get-UniquePaths $TargetRoots
    if ($Targets.Count -eq 0) {
        throw "$ProviderName has no target skill roots"
    }

    foreach ($TargetRoot in $Targets) {
        Write-Host "Check [$ProviderName]: $TargetRoot ($($Selection.Skills.Count) skills, $($Selection.SupportFiles.Count) files, $($Selection.SupportDirectories.Count) directories) against $($Selection.PackageRoot)"
        Get-InstallFindings -ProviderName $ProviderName -TargetRoot $TargetRoot -Selection $Selection -IncludeDrift
    }
}

function Sync-ProviderPackage {
    param (
        [string]$ProviderName,
        [object]$Selection,
        [string[]]$Targets
    )

    $PackageRoot = $Selection.PackageRoot
    $Skills = $Selection.Skills
    $SupportFiles = $Selection.SupportFiles
    $SupportDirectories = $Selection.SupportDirectories
    $Rows = @()

    foreach ($TargetRoot in $Targets) {
        if (-not $DryRun) {
            New-Item -ItemType Directory -Path $TargetRoot -Force | Out-Null
        }

        $FilesCopied = 0
        $FilesSkipped = 0
        $DirectoriesCopied = 0
        $DirectoriesRepaired = 0
        $DirectoriesSkipped = 0
        $SkillsCopied = 0
        $SkillsRepaired = 0
        $SkillsSkipped = 0
        $RetiredSkillsPruned = @(
            if (-not $SkillNames) {
                Remove-RetiredSkillDirectories `
                    -ProviderName $ProviderName `
                    -TargetRoot $TargetRoot `
                    -RetiredSkills $RetiredSkillRecords
            }
        )

        foreach ($File in $SupportFiles) {
            $Result = Copy-ManifestFile -SourceRoot $PackageRoot -TargetRoot $TargetRoot -RelativePath $File
            if ($Result -eq "skipped") {
                $FilesSkipped += 1
            } else {
                $FilesCopied += 1
            }
        }

        foreach ($Directory in $SupportDirectories) {
            $Result = Copy-ManifestDirectory -ProviderName $ProviderName -SourceRoot $PackageRoot -TargetRoot $TargetRoot -RelativePath $Directory
            if ($Result -eq "skipped") {
                $DirectoriesSkipped += 1
            } elseif ($Result -in @("repaired", "would-repair")) {
                $DirectoriesRepaired += 1
            } else {
                $DirectoriesCopied += 1
            }
        }

        foreach ($Skill in $Skills) {
            $Result = Copy-SkillDirectory -ProviderName $ProviderName -SourceRoot $PackageRoot -TargetRoot $TargetRoot -SkillName $Skill
            if ($Result -eq "skipped") {
                $SkillsSkipped += 1
            } elseif ($Result -in @("repaired", "would-repair")) {
                $SkillsRepaired += 1
            } else {
                $SkillsCopied += 1
            }
        }

        if (-not $DryRun) {
            # A copy that returned is not proof it landed: every selected source
            # file, each skill's SKILL.md included, must now exist in the target.
            $Missing = @(Get-InstallFindings -ProviderName $ProviderName -TargetRoot $TargetRoot -Selection $Selection)
            if ($Missing.Count -gt 0) {
                throw "Post-install verification failed [$ProviderName] ${TargetRoot}: $($Missing.Count) missing: $(($Missing | ForEach-Object { $_.Path }) -join ', ')"
            }
        }

        $Rows += [pscustomobject]@{
            Provider = $ProviderName
            Target = $TargetRoot
            Skills = $Skills.Count
            SkillsCopied = $SkillsCopied
            SkillsRepaired = $SkillsRepaired
            SkillsSkipped = $SkillsSkipped
            FilesCopied = $FilesCopied
            FilesSkipped = $FilesSkipped
            DirectoriesCopied = $DirectoriesCopied
            DirectoriesRepaired = $DirectoriesRepaired
            DirectoriesSkipped = $DirectoriesSkipped
            RetiredSkillsPruned = $RetiredSkillsPruned.Count
            DryRun = [bool]$DryRun
            Force = [bool]$Force
        }
    }

    return @($Rows)
}

if (-not $CodexTargets) {
    $CodexTargets = Get-DefaultCodexTargets
}
if (-not $ClaudeTargets) {
    $ClaudeTargets = Get-DefaultClaudeTargets
}

$AllRows = @()
$CheckRows = @()
$LocalPluginResult = $null
$LocalPluginCheckFailed = $false

function Prune-ProviderRetiredSkills {
    param (
        [string]$ProviderName,
        [string[]]$Targets
    )

    $Rows = @()
    foreach ($TargetRoot in $Targets) {
        $RetiredSkillsPruned = @()
        if (Test-Path -LiteralPath $TargetRoot -PathType Container) {
            $RetiredSkillsPruned = @(Remove-RetiredSkillDirectories `
                -ProviderName $ProviderName `
                -TargetRoot $TargetRoot `
                -RetiredSkills $RetiredSkillRecords)
        }
        $Rows += [pscustomobject]@{
            Provider = $ProviderName
            Target = $TargetRoot
            Skills = 0
            SkillsCopied = 0
            SkillsRepaired = 0
            SkillsSkipped = 0
            FilesCopied = 0
            FilesSkipped = 0
            DirectoriesCopied = 0
            DirectoriesRepaired = 0
            DirectoriesSkipped = 0
            RetiredSkillsPruned = $RetiredSkillsPruned.Count
            DryRun = [bool]$DryRun
            Force = $false
        }
    }

    return @($Rows)
}

# Validate all requested targets before the first copy, prune or plugin sync.
# Dry runs follow the same preflight. Read-only checks may inspect linked entries.
$Plans = @{}
if (-not $Check) {
    foreach ($Name in 'Codex', 'Claude') {
        if ($Provider -notin 'Both', $Name) { continue }
        $Roots = if ($Name -eq 'Codex') { $CodexTargets } else { $ClaudeTargets }
        $Plan = @{ ProviderName = $Name }
        if (-not $PruneRetiredOnly) {
            $Plan.Selection = Get-ProviderSelection -ProviderName $Name -PackageDirectory "$($Name.ToLowerInvariant())-skills"
        }
        $Plan.Targets = @(Get-UniquePaths -Paths $Roots -ForWrite -Selection $Plan['Selection'])
        if ($Plan.Targets.Count -eq 0) { throw "$Name has no target skill roots" }
        $Plans[$Name] = $Plan
    }
}

if ($Provider -eq "Both" -or $Provider -eq "Codex") {
    $Plan = $Plans['Codex']
    if ($PruneRetiredOnly) {
        foreach ($Row in Prune-ProviderRetiredSkills @Plan) {
            $AllRows += $Row
        }
    }
    elseif ($Check) {
        $CheckRows += @(Test-ProviderPackage -ProviderName "Codex" -PackageDirectory "codex-skills" -TargetRoots $CodexTargets)
    } else {
        foreach ($Row in Sync-ProviderPackage @Plan) {
            $AllRows += $Row
        }
    }

    if ($CodexLocalPlugin -eq "DevHomeLifecycle") {
        $PluginSyncPath = Join-Path $RepoRoot "codex-skills\local-hooks\devhome-lifecycle\Sync-DevHomeLifecyclePlugin.ps1"
        if (-not (Test-Path -LiteralPath $PluginSyncPath -PathType Leaf)) {
            throw "DevHome lifecycle plugin synchronizer is missing: $PluginSyncPath"
        }

        $PluginSyncParameters = @{
            Account = $CodexLocalPluginAccount
        }
        if ($DryRun -or $Check) {
            $PluginSyncParameters.Check = $true
        }
        elseif ($Force) {
            $PluginSyncParameters.Force = $true
        }
        $LocalPluginResult = & $PluginSyncPath @PluginSyncParameters
        # The synchronizer's -Check carries its verdict in the exit code.
        $LocalPluginCheckFailed = $Check -and $LASTEXITCODE -ne 0
    }
}

if ($Provider -eq "Both" -or $Provider -eq "Claude") {
    $Plan = $Plans['Claude']
    if ($PruneRetiredOnly) {
        foreach ($Row in Prune-ProviderRetiredSkills @Plan) {
            $AllRows += $Row
        }
    }
    elseif ($Check) {
        $CheckRows += @(Test-ProviderPackage -ProviderName "Claude" -PackageDirectory "claude-skills" -TargetRoots $ClaudeTargets)
    } else {
        foreach ($Row in Sync-ProviderPackage @Plan) {
            $AllRows += $Row
        }
    }
}

if ($Check) {
    Write-Output ""
    Write-Output "Local Agent Skill Check (read-only)"
    Write-Output ""
    $SortedCheckRows = @($CheckRows | Sort-Object Provider, Target, Status, Kind, Path)
    if ($SortedCheckRows.Count -gt 0) {
        $SortedCheckRows | Format-Table -AutoSize
        # Format-Table truncates to the host width; these lines are the
        # untruncated surface that callers and tests match on.
        foreach ($Row in $SortedCheckRows) {
            Write-Output "FINDING $($Row.Status) [$($Row.Provider)] $($Row.Kind) $($Row.Path) <- $($Row.Target)"
        }
    }

    if ($null -ne $LocalPluginResult) {
        Write-Output ""
        Write-Output "Local Codex Plugin Check"
        $LocalPluginResult | Format-List
    }

    if ($SortedCheckRows.Count -gt 0 -or $LocalPluginCheckFailed) {
        $MissingCount = @($SortedCheckRows | Where-Object { $_.Status -eq "Missing" }).Count
        $DriftedCount = @($SortedCheckRows | Where-Object { $_.Status -eq "Drifted" }).Count
        $PluginNote = if ($LocalPluginCheckFailed) { "; local Codex plugin is not current" } else { "" }
        throw "Install check failed: $MissingCount missing, $DriftedCount drifted$PluginNote. Re-run without -Check to restore missing files, or add -Force to overwrite drifted ones."
    }

    Write-Output "PASS - installed entries match source"
    return
}

Write-Output "Local Agent Skill Sync"
Write-Output ""
$AllRows | Format-Table -AutoSize

if ($null -ne $LocalPluginResult) {
    Write-Output ""
    Write-Output "Local Codex Plugin Sync"
    $LocalPluginResult | Format-List
}

if ($DryRun) {
    Write-Output ""
    Write-Output "Dry run only. Re-run without -DryRun to copy missing entries, or add -Force to refresh existing manifest-listed entries."
}
