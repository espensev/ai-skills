<#
.SYNOPSIS
    Inventory a tree of documents for refine-doc-tree and keep its ledger.
.DESCRIPTION
    Without -Mark, -Run or -Runs, list every document under -Root with its ledger
    state and cheap signals, most urgent first, then one summary line.
    With -Mark, set the status of the named pages in the ledger.
    With -Run, append a run line to the ledger.
    With -Runs, list the passes of the tree: for each pass the pages it changed
    and the lines it added and removed, then the pages over all passes, the
    proposals and one summary line. -Since leaves out earlier passes.
    The script reads documents only. It writes nothing but the ledger.
    Signals are leads, not verdicts: a page is judged by reading it.
.EXAMPLE
    pwsh -NoProfile -File inventory.ps1 -Root docs
.EXAMPLE
    pwsh -NoProfile -File inventory.ps1 -Root docs -Mark passed -Paths guide/setup.md,guide/cli.md
.EXAMPLE
    pwsh -NoProfile -File inventory.ps1 -Root docs -Run "light deep=4 clean=2 broken=9->0"
.EXAMPLE
    pwsh -NoProfile -File inventory.ps1 -Root docs -Runs -Since 2026-10-01
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Root,

    [string[]]$Extensions = @('.md', '.mdx', '.markdown', '.rst', '.adoc'),

    [string]$Ledger,

    [ValidateSet('passed', 'touched', 'watch', 'skipped', 'keep')]
    [string]$Mark,

    [string[]]$Paths = @(),

    [string]$Run,

    [switch]$Runs,

    # With -Runs: the first day of the passes to list, as yyyy-MM-dd.
    [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
    [string]$Since,

    [ValidateRange(0, 100000)]
    [int]$Top = 0,

    [ValidateSet('tsv', 'summary')]
    [string]$Format = 'tsv',

    [switch]$NoGit
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

function Split-List {
    param([string[]]$Items)
    @($Items | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

function Resolve-FullPath {
    # A relative path is read against the shell's location, not against the
    # folder the process started in, which .NET would otherwise use.
    param([string]$Path)
    if (-not [IO.Path]::IsPathRooted($Path)) { $Path = Join-Path -Path $PWD.ProviderPath -ChildPath $Path }
    [IO.Path]::GetFullPath($Path)
}

$rootFull = Resolve-FullPath $Root
# A folder root loses its trailing separator; a drive or share root keeps it.
if (-not $rootFull.Equals([IO.Path]::GetPathRoot($rootFull), [StringComparison]::OrdinalIgnoreCase)) {
    $rootFull = $rootFull.TrimEnd('\', '/')
}
if (-not (Test-Path -LiteralPath $rootFull -PathType Container)) {
    throw "Root is not a folder: $rootFull"
}
$rootPrefix = if ($rootFull.EndsWith([IO.Path]::DirectorySeparatorChar)) { $rootFull } else { $rootFull + [IO.Path]::DirectorySeparatorChar }
if (-not $Ledger) { $Ledger = Join-Path (Join-Path $rootFull '.refine-doc-tree') 'ledger.tsv' }
else { $Ledger = Resolve-FullPath $Ledger }
if ($Top -eq 0) { $Top = 100000 }

$extSet = @{}
foreach ($ext in (Split-List $Extensions)) {
    if (-not $ext.StartsWith('.')) { $ext = '.' + $ext }
    $extSet[$ext.ToLowerInvariant()] = $true
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
$today = [DateTime]::UtcNow.ToString('yyyy-MM-dd')
$tab = [string][char]9

function Get-RelativePath {
    param([string]$FullPath)
    $FullPath.Substring($rootFull.Length).TrimStart('\', '/').Replace('\', '/')
}

function Get-NormalizedText {
    # One hash for the same content whatever its line endings or byte-order mark.
    param([string]$Path)
    [IO.File]::ReadAllText($Path).Replace("`r`n", "`n").Replace("`r", "`n").TrimStart([char]0xFEFF)
}

function Get-TextHash {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hex = [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($Text))).Replace('-', '').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
    $hex.Substring(0, 8)
}

function Read-LedgerRow {
    param([string]$Line)
    $parts = $Line.Split([char]9)
    @{ hash = $parts[2]; date = $parts[3]; passes = [int]$parts[4]; status = $parts[5] }
}

function Write-Ledger {
    param([string[]]$Lines)
    $folder = Split-Path -Parent $Ledger
    if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }
    [IO.File]::WriteAllText($Ledger, (($Lines -join "`n") + "`n"), $utf8)
}

# The ledger is tab-separated. A doc line is: doc, path, hash, date, passes, status.
# Any other line (run, proposal) is carried forward as written. Rows keep the
# exact case of their path, because two pages may differ only by case.
$ledgerRows = New-Object System.Collections.Specialized.OrderedDictionary -ArgumentList ([System.StringComparer]::Ordinal)
$ledgerOther = New-Object System.Collections.Generic.List[string]
if (Test-Path -LiteralPath $Ledger -PathType Leaf) {
    foreach ($line in [IO.File]::ReadAllLines($Ledger)) {
        $parts = $line.Split([char]9)
        if ($parts.Length -ge 6 -and $parts[0] -eq 'doc') { $ledgerRows[$parts[1]] = $line }
        elseif ($line.Trim()) { $ledgerOther.Add($line) }
    }
}

function Find-LedgerKey {
    # The row for a path. Exact case wins. A row that differs only by case is
    # used when exactly one exists, so a lowercase path still finds its row.
    param([string]$RelativePath)
    if ($ledgerRows.Contains($RelativePath)) { return $RelativePath }
    $match = $null
    foreach ($key in $ledgerRows.Keys) {
        if ($key.Equals($RelativePath, [StringComparison]::OrdinalIgnoreCase)) {
            if ($null -ne $match) { return $null }
            $match = $key
        }
    }
    return $match
}

if ($Mark -or $Run) {
    $marked = 0
    if ($Run) { $ledgerOther.Add("run" + $tab + $today + $tab + $Run) }
    if ($Mark) {
        foreach ($item in (Split-List $Paths)) {
            $rel = [regex]::Replace($item.Replace('\', '/'), '^(?:\.[\\/])+', '')
            if (-not (Test-Path -LiteralPath (Join-Path $rootFull $rel) -PathType Leaf)) {
                throw "Cannot mark a page that is not a file under the root: $rel"
            }
            $key = Find-LedgerKey $rel
            if (-not $key) { $key = $rel }
            $passes = 1
            if ($ledgerRows.Contains($key)) { $passes = (Read-LedgerRow $ledgerRows[$key]).passes + 1 }
            $hash = Get-TextHash (Get-NormalizedText (Join-Path $rootFull $rel))
            $ledgerRows[$key] = "doc" + $tab + $key + $tab + $hash + $tab + $today + $tab + $passes + $tab + $Mark
            $marked++
        }
    }
    $kept = New-Object System.Collections.Generic.List[string]
    $pruned = 0
    foreach ($key in @($ledgerRows.Keys)) {
        $rowPath = $ledgerRows[$key].Split([char]9)[1]
        if (Test-Path -LiteralPath (Join-Path $rootFull $rowPath) -PathType Leaf) { $kept.Add($ledgerRows[$key]) }
        else { $pruned++ }
    }
    $sorted = @($kept)
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    Write-Ledger (@($ledgerOther) + $sorted)
    $runNote = if ($Run) { 'run line added' } else { 'run line unchanged' }
    Write-Output "ledger: marked $marked page(s) as $Mark; $runNote; pruned $pruned row(s) for pages that are gone; $($sorted.Count) page rows kept"
    exit 0
}

# The owner can leave folders or pages out for good by listing their paths,
# one per line, in .refine-doc-tree/ignore beside the ledger.
$ignored = @()
$ignoreFile = Join-Path (Split-Path -Parent $Ledger) 'ignore'
if (Test-Path -LiteralPath $ignoreFile -PathType Leaf) {
    $ignored = @([IO.File]::ReadAllLines($ignoreFile) |
        ForEach-Object { $_.Trim().Replace('\', '/').TrimEnd('/') } |
        Where-Object { $_ -and -not $_.StartsWith('#') })
}
function Test-Ignored {
    param([string]$RelativePath)
    foreach ($entry in $ignored) {
        if ($RelativePath.Equals($entry, [StringComparison]::OrdinalIgnoreCase) -or
            $RelativePath.StartsWith($entry + '/', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# In a Git repository, Git names the documents and applies its ignore rules.
# Elsewhere a folder walk with the usual generated and vendored folders left out.
$gitTop = $null
if (-not $NoGit -and (Get-Command git -ErrorAction SilentlyContinue)) {
    $toplevel = & git -C $rootFull rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -eq 0 -and $toplevel) { $gitTop = ([string]$toplevel).Replace('\', '/').TrimEnd('/') }
}
$docPaths = New-Object System.Collections.Generic.List[string]
if ($gitTop) {
    $patterns = @($extSet.Keys | ForEach-Object { '*' + $_ })
    # -z separates entries with NUL and prints each path as it is.
    $rawListed = (& git -C $rootFull ls-files -z --cached --others --exclude-standard -- @patterns 2>$null) -join "`n"
    foreach ($rel in $rawListed.Split([char]0)) {
        # An index entry whose file was deleted but not staged is not a page.
        if ($rel -and -not (Test-Ignored $rel.Replace('\', '/')) -and
            (Test-Path -LiteralPath (Join-Path $rootFull $rel) -PathType Leaf)) {
            $docPaths.Add($rel.Replace('\', '/'))
        }
    }
}
else {
    $skipFolders = @('.git', '.refine-doc-tree', 'node_modules', '.venv', 'venv', '__pycache__', 'vendor', 'dist', 'build', 'target')
    foreach ($file in (Get-ChildItem -LiteralPath $rootFull -Recurse -File)) {
        if (-not $extSet.ContainsKey($file.Extension.ToLowerInvariant())) { continue }
        $rel = Get-RelativePath $file.FullName
        $skipped = Test-Ignored $rel
        foreach ($part in $rel.Split('/')) { if ($skipFolders -contains $part) { $skipped = $true; break } }
        if (-not $skipped) { $docPaths.Add($rel) }
    }
}

if ($Runs) {
    # A pass is known from its run line and from the commit that merged its
    # pull request. Git counts the pages and the lines; the ledger adds what
    # the pass read. A run line with PR=none changed nothing.
    $passes = New-Object System.Collections.Generic.List[object]
    $proposals = New-Object System.Collections.Generic.List[object]
    foreach ($line in $ledgerOther) {
        $parts = $line.Split([char]9)
        if ($parts[0] -eq 'run' -and $parts.Length -ge 3) {
            $values = @{}
            $budget = ''
            foreach ($token in ($parts[2] -split ' ')) {
                if ($token -match '^([A-Za-z][A-Za-z0-9]*)=(.+)$') {
                    if (-not $values.ContainsKey($Matches[1])) { $values[$Matches[1]] = $Matches[2] }
                }
                elseif ($token -and -not $budget) { $budget = $token }
            }
            $pr = ''
            if ($values.ContainsKey('PR') -and $values.PR -match '^\d+$') { $pr = $values.PR }
            # A run line from before the PR field names no pull request, so its edits are unknown.
            $passes.Add(@{ date = $parts[1]; budget = $budget; values = $values; pr = $pr; prField = $values.ContainsKey('PR'); commit = ''; files = $null; inLedger = $true })
        }
        elseif ($parts[0] -eq 'proposal' -and $parts.Length -ge 5) {
            $proposals.Add(@{ id = $parts[1]; state = $parts[$parts.Length - 1]; date = $parts[$parts.Length - 2]; text = ($parts[2..($parts.Length - 3)] -join ' | ') })
        }
    }

    # Git names the root's place in the repository itself, whatever path
    # spelling or link reached it.
    $runPrefix = ''
    if ($gitTop) { $runPrefix = ((& git -C $rootFull rev-parse --show-prefix 2>$null) -join '').Replace('\', '/') }
    function Get-ChangedPages {
        # The documents a commit changed under the root, with their lines. The
        # inventory's rules decide what is a page, so an asset or an ignored
        # page is not a page here either. A deleted page still counts, because
        # its path needs no file. Returns nothing when Git cannot read the
        # diff, as in a shallow checkout: the counts are then unknown, not zero.
        param([string]$Commit)
        $files = New-Object System.Collections.Generic.List[object]
        # --no-relative names each file from the repository root, whatever the
        # user's Git configuration, so the root's prefix can be taken off.
        # --no-renames lists a removed page and an added page, not one pair.
        # -z ends each record with NUL and prints a name as it is, quotes or
        # not, where the text form would quote some names.
        $raw = (& git -C $rootFull -c core.quotePath=false diff --numstat -z --no-renames --no-relative ($Commit + '^') $Commit -- . 2>$null) -join "`n"
        if ($LASTEXITCODE -ne 0) { return $null }
        foreach ($record in $raw.Split([char]0)) {
            if (-not $record) { continue }
            $p = $record.Split([char]9)
            if ($p.Length -lt 3) { continue }
            $path = $p[2].Replace('\', '/')
            if ($runPrefix) {
                if (-not $path.StartsWith($runPrefix, [StringComparison]::Ordinal)) { continue }
                $path = $path.Substring($runPrefix.Length)
            }
            if (-not $extSet.ContainsKey([IO.Path]::GetExtension($path).ToLowerInvariant())) { continue }
            if (Test-Ignored $path) { continue }
            $added = 0; $deleted = 0
            if ($p[0] -match '^\d+$') { $added = [int]$p[0] }
            if ($p[1] -match '^\d+$') { $deleted = [int]$p[1] }
            $files.Add(@{ path = $path; added = $added; deleted = $deleted })
        }
        return ,$files
    }
    $mergeByPr = @{}
    if ($gitTop) {
        # A pass merges from a lane named refine-doc-tree-pass. Only the subject
        # counts: a body that mentions the lane is not a pass. A run line may
        # also name a pull request merged another way: a squash merge ends its
        # subject with the number in brackets.
        foreach ($line in (& git -C $rootFull log --first-parent --merges --grep=refine-doc-tree-pass --format=%H%x09%cs%x09%s 2>$null)) {
            $p = ([string]$line).Split([char]9)
            if ($p.Length -ge 3 -and $p[2] -match '^Merge pull request #(\d+) from \S*refine-doc-tree-pass') { $mergeByPr[$Matches[1]] = @{ commit = $p[0]; date = $p[1] } }
        }
        foreach ($pass in $passes) {
            if ($pass.pr -and -not $mergeByPr.ContainsKey($pass.pr)) {
                # Git matches a pattern anywhere in a message, so a later commit
                # whose body names the pull request can come first. Its subject
                # must be the merge, or end with the number in brackets.
                $pattern = '(^Merge pull request #' + $pass.pr + ' |\(#' + $pass.pr + '\)$)'
                foreach ($hit in (& git -C $rootFull log --first-parent -E --format=%H%x09%cs%x09%s --grep=$pattern 2>$null)) {
                    $p = ([string]$hit).Split([char]9)
                    if ($p.Length -ge 3 -and ($p[2] -match ('^Merge pull request #' + $pass.pr + ' ') -or $p[2] -match ('\(#' + $pass.pr + '\)$'))) {
                        $mergeByPr[$pass.pr] = @{ commit = $p[0]; date = $p[1] }
                        break
                    }
                }
            }
        }
        # A pass that left a merge but no run line is still an edit of the tree,
        # as long as the merge touched this tree.
        foreach ($pr in @($mergeByPr.Keys)) {
            $known = $false
            foreach ($pass in $passes) { if ($pass.pr -eq $pr) { $known = $true } }
            if (-not $known) {
                $files = Get-ChangedPages $mergeByPr[$pr].commit
                if ($null -ne $files -and $files.Count -gt 0) { $passes.Add(@{ date = $mergeByPr[$pr].date; budget = ''; values = @{}; pr = $pr; prField = $true; commit = $mergeByPr[$pr].commit; files = $files; inLedger = $false }) }
            }
        }
    }
    # Two run lines that name one pull request, as after a repeated merge, are one pass.
    $seenPr = @{}
    $unique = New-Object System.Collections.Generic.List[object]
    foreach ($pass in $passes) {
        if ($pass.pr) {
            if ($seenPr.ContainsKey($pass.pr)) { continue }
            $seenPr[$pass.pr] = $true
        }
        $unique.Add($pass)
    }
    $passes = @($unique | Where-Object { -not $Since -or $_.date -ge $Since } |
        Sort-Object -Property @{ Expression = { $_.date } }, @{ Expression = { if ($_.pr) { [int]$_.pr } else { 0 } } })

    $pages = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($pass in $passes) {
        if ($pass.pr -and $mergeByPr.ContainsKey($pass.pr)) { $pass.commit = $mergeByPr[$pass.pr].commit }
        if (-not $pass.commit) { continue }
        if ($null -eq $pass.files) { $pass.files = Get-ChangedPages $pass.commit }
        foreach ($file in $pass.files) {
            $path = $file.path
            if (-not $pages.ContainsKey($path)) { $pages[$path] = @{ path = $path; passes = 0; added = 0; deleted = 0; first = $pass.date; last = $pass.date } }
            $pages[$path].passes++
            $pages[$path].added += $file.added
            $pages[$path].deleted += $file.deleted
            $pages[$path].last = $pass.date
        }
    }

    # A pass whose edits Git cannot count has empty counts: it names a pull
    # request Git cannot find, or its run line names none at all. PR=none means
    # the pass changed nothing.
    $changed = 0; $uncounted = 0; $addedTotal = 0; $deletedTotal = 0
    # @() keeps an empty list when no pass is left, so the summary counts zero runs.
    $runRows = @(foreach ($pass in $passes) {
        $added = 0; $deleted = 0; $count = 0
        if ($null -ne $pass.files) {
            $count = $pass.files.Count
            foreach ($file in $pass.files) { $added += $file.added; $deleted += $file.deleted }
            if ($count -gt 0) { $changed++ }
            $addedTotal += $added; $deletedTotal += $deleted
        }
        elseif ($pass.pr -or -not $pass.prField) { $uncounted++; $count = ''; $added = ''; $deleted = '' }
        $value = @{}
        foreach ($key in 'deep', 'lines', 'condensed', 'merged') {
            $value[$key] = if ($pass.values.ContainsKey($key)) { $pass.values[$key] } else { '' }
        }
        [pscustomobject]@{
            Date = $pass.date; Budget = $pass.budget; Read = $value.deep; Pages = $count
            Added = $added; Deleted = $deleted; Condensed = $value.condensed; Merged = $value.merged
            Never = if ($pass.values.ContainsKey('never')) { ($pass.values.never -split '->')[-1] } else { '' }
            Lines = $value.lines; Pr = $pass.pr; PrField = $pass.prField; Ledger = $pass.inLedger
            Commit = if ($pass.commit) { $pass.commit.Substring(0, 7) } else { '' }
        }
    })
    $sized = @($runRows | Where-Object { $_.Lines })
    $treeLines = ''
    if ($sized.Count) { $treeLines = ($sized[0].Lines -split '->')[0] + '->' + ($sized[-1].Lines -split '->')[-1] }
    $open = @($proposals | Where-Object { $_.state -eq 'open' }).Count
    # The tree as it is now gives the edited lines a scale.
    $linesNow = 0
    foreach ($rel in $docPaths) {
        try { $text = Get-NormalizedText (Join-Path $rootFull $rel) } catch { continue }
        $linesNow += [regex]::Matches($text, "`n").Count + [int](-not ($text.EndsWith("`n") -or $text.Length -eq 0))
    }

    if ($Format -eq 'tsv') {
        Write-Output ('#' + (@('date', 'budget', 'read', 'pages', 'added', 'deleted', 'condensed', 'merged', 'never', 'lines', 'pr', 'ledger', 'commit') -join $tab))
        foreach ($row in $runRows) {
            Write-Output (@($row.Date, $row.Budget, $row.Read, $row.Pages, $row.Added, $row.Deleted, $row.Condensed, $row.Merged, $row.Never, $row.Lines,
                    $(if ($row.Pr) { $row.Pr } elseif ($row.PrField) { 'none' } else { '-' }), $(if ($row.Ledger) { 'yes' } else { 'no' }), $row.Commit) -join $tab)
        }
        Write-Output ('#' + (@('path', 'passes', 'added', 'deleted', 'first', 'last') -join $tab))
        foreach ($page in (@($pages.Values) | Sort-Object -Property @{ Expression = { $_.added + $_.deleted }; Descending = $true }, @{ Expression = { $_.path } } | Select-Object -First $Top)) {
            Write-Output (@($page.path, $page.passes, $page.added, $page.deleted, $page.first, $page.last) -join $tab)
        }
        Write-Output ('#' + (@('proposal', 'state', 'date', 'text') -join $tab))
        foreach ($item in $proposals) { Write-Output (@($item.id, $item.state, $item.date, $item.text) -join $tab) }
    }
    Write-Output ("# runs=$(@($runRows).Count) with_changes=$changed uncounted=$uncounted pages=$($pages.Count) added=$addedTotal deleted=$deletedTotal docs=$($docPaths.Count) lines_now=$linesNow tree_lines=$treeLines proposals_open=$open proposals_total=$($proposals.Count) since=$(if ($Since) { $Since } else { 'all' }) git=$(if ($gitTop) { 'yes' } else { 'no' })")
    exit 0
}

# Pass 1: read every document once. Code fences and inline code are dropped
# before scanning, so an example link is never reported as a broken one.
# Pages are keyed by their exact path. A second, lowercased map serves a link
# or ledger row written in another case, and only while that case is unique.
$docs = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
$docsFold = @{}
$records = New-Object System.Collections.Generic.List[object]
$byStem = @{}
$byNoExtExact = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
$byNoExt = @{}
$markerPattern = '\b(?:TODO|FIXME|TBD|WIP|XXX)\b|\boutdated\b|\bto be (?:decided|determined|confirmed)\b'
foreach ($rel in $docPaths) {
    # A page another process removed since Git listed it is left out, not fatal.
    try { $text = Get-NormalizedText (Join-Path $rootFull $rel) } catch { continue }
    $fenced = [regex]::Replace($text, '(?ms)^[ \t]*(`{3,}|~{3,})[^\n]*\n.*?^[ \t]*\1[ \t]*$', '')
    $plain = [regex]::Replace($fenced, '`[^`\n]*`', '')
    $record = [pscustomobject]@{
        Path = $rel
        Hash = (Get-TextHash $text)
        Text = $plain
        Lines = ([regex]::Matches($text, "`n").Count + [int](-not ($text.EndsWith("`n") -or $text.Length -eq 0)))
        Inbound = 0
        Broken = 0
        Markers = [regex]::Matches($plain, $markerPattern).Count
        LastCommit = ''
    }
    $records.Add($record)
    $docs[$rel] = $record
    $fold = $rel.ToLowerInvariant()
    if ($docsFold.ContainsKey($fold)) { $docsFold[$fold] = $null } else { $docsFold[$fold] = $record }
    $stem = [IO.Path]::GetFileNameWithoutExtension($rel).ToLowerInvariant()
    if (-not $byStem.ContainsKey($stem)) { $byStem[$stem] = New-Object System.Collections.Generic.List[string] }
    $byStem[$stem].Add($rel)
    $noExtension = [regex]::Replace($rel, '\.[^./]+$', '')
    $byNoExtExact[$noExtension] = $rel
    $byNoExt[$noExtension.ToLowerInvariant()] = $rel
}

function Find-Doc {
    param([string]$RelativePath)
    if ($docs.ContainsKey($RelativePath)) { return $docs[$RelativePath] }
    $fold = $RelativePath.ToLowerInvariant()
    if ($docsFold.ContainsKey($fold) -and $null -ne $docsFold[$fold]) { return $docsFold[$fold] }
    return $null
}

function Add-InboundRel {
    param([string]$RelativePath)
    $target = Find-Doc $RelativePath
    if ($null -ne $target) { $target.Inbound++ }
}

function Add-InboundFull {
    # A target outside the root is a valid link and counts for nothing.
    param([string]$FullPath)
    if (-not $FullPath.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) { return }
    $relative = Get-RelativePath $FullPath
    if (-not $relative.StartsWith('../')) { Add-InboundRel $relative }
}

function Resolve-DocLink {
    # A Markdown link target. Returns skip, ok or broken.
    param([string]$Target, [string]$FromFolder)
    $target = $Target.Trim()
    if ($target -eq '' -or $target.StartsWith('#') -or $target.StartsWith('//')) { return 'skip' }
    if ($target -match '^[a-zA-Z][a-zA-Z0-9+.\-]*:') { return 'skip' }
    $cut = $target.IndexOfAny([char[]]'?#')
    if ($cut -ge 0) { $target = $target.Substring(0, $cut) }
    if ($target -eq '') { return 'skip' }
    try { $target = [uri]::UnescapeDataString($target.Replace('\', '/')) } catch { }
    if ($target.StartsWith('/')) { return 'skip' }
    try { $full = [IO.Path]::GetFullPath((Join-Path $FromFolder $target)) } catch { return 'skip' }
    if (Test-Path -LiteralPath $full) {
        if (Test-Path -LiteralPath $full -PathType Container) {
            foreach ($name in 'README.md', 'index.md', 'Home.md') {
                $entry = Join-Path $full $name
                if (Test-Path -LiteralPath $entry -PathType Leaf) { Add-InboundFull $entry; break }
            }
        }
        else { Add-InboundFull $full }
        return 'ok'
    }
    if (Test-Path -LiteralPath ($full + '.md') -PathType Leaf) {
        Add-InboundFull ($full + '.md')
        return 'ok'
    }
    return 'broken'
}

function Resolve-WikiLink {
    # A [[page]], [[folder/page]] or [[page.md]] target by note name.
    # Returns the page path, $null when no page has that name, or skip for an
    # embedded non-document such as an image.
    param([string]$Target, [string]$FromPath)
    $target = $Target.Trim().Replace('\', '/')
    $extension = [IO.Path]::GetExtension($target).ToLowerInvariant()
    if ($extension -and -not $extSet.ContainsKey($extension)) { return 'skip' }
    $target = [regex]::Replace($target, '\.[^./]+$', '')
    if ($byNoExtExact.ContainsKey($target)) { return $byNoExtExact[$target] }
    if ($byNoExt.ContainsKey($target.ToLowerInvariant())) { return $byNoExt[$target.ToLowerInvariant()] }
    $stem = [IO.Path]::GetFileName($target)
    if (-not $byStem.ContainsKey($stem.ToLowerInvariant())) { return $null }
    $candidates = @($byStem[$stem.ToLowerInvariant()])
    $exact = @($candidates | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -ceq $stem })
    if ($exact.Count -eq 1) { return $exact[0] }
    $folder = [IO.Path]::GetDirectoryName($FromPath).Replace('\', '/').ToLowerInvariant()
    $same = @($candidates | Where-Object { [IO.Path]::GetDirectoryName($_).Replace('\', '/').ToLowerInvariant() -eq $folder })
    if ($same.Count -gt 0) { return $same[0] }
    return $candidates[0]
}

# Pass 2: links in and out. A page's inbound count is how many pages reach it.
# An inline target is bare or wrapped in angle brackets when it has spaces.
$inlineLink = '!?\[[^\]\n]*\]\(\s*(?:<([^<>\n]+)>|([^\)\s>]+))(?:\s+"[^"\n]*")?\s*\)'
$referenceLink = '(?m)^[ \t]{0,3}\[[^\]\n]+\]:[ \t]*<?([^\s>]+)>?'
$wikiLink = '\[\[([^\]\|#\n]+)(?:#[^\]\|\n]*)?(?:\|[^\]\n]*)?\]\]'
foreach ($record in $records) {
    $folder = Split-Path -Parent (Join-Path $rootFull $record.Path)
    foreach ($match in [regex]::Matches($record.Text, $inlineLink)) {
        $target = if ($match.Groups[1].Success) { $match.Groups[1].Value } else { $match.Groups[2].Value }
        if ((Resolve-DocLink $target $folder) -eq 'broken') { $record.Broken++ }
    }
    foreach ($match in [regex]::Matches($record.Text, $referenceLink)) {
        if ((Resolve-DocLink $match.Groups[1].Value $folder) -eq 'broken') { $record.Broken++ }
    }
    foreach ($match in [regex]::Matches($record.Text, $wikiLink)) {
        $found = Resolve-WikiLink $match.Groups[1].Value $record.Path
        if ($found -eq 'skip') { continue }
        if ($found) { Add-InboundRel ([string]$found) } else { $record.Broken++ }
    }
}

# Git adds the last commit date of each page and the owner's uncommitted work.
$lastCommit = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
$dirty = [System.Collections.Generic.Dictionary[string, bool]]::new([System.StringComparer]::Ordinal)
if ($gitTop) {
    # A tag marks each date line, so a path can never be mistaken for a date.
    # quotePath=false prints a name that is not ASCII as it is.
    $log = & git -C $rootFull -c core.quotePath=false log --no-renames --format=%x01%cs --name-only --relative -- . 2>$null
    $date = ''
    foreach ($line in $log) {
        $text = [string]$line
        if ($text.StartsWith([char]1)) { $date = $text.Substring(1); continue }
        if ($text -eq '') { continue }
        $path = $text.Replace('\', '/')
        if (-not $lastCommit.ContainsKey($path)) { $lastCommit[$path] = $date }
    }
    # Porcelain paths are relative to the repository; pages are relative to the
    # root. Git names the root's place in the repository itself, whatever path
    # spelling or link reached it.
    $prefix = ((& git -C $rootFull rev-parse --show-prefix 2>$null) -join '').Replace('\', '/')
    # --untracked-files=all names each new page; otherwise Git may fold a new
    # folder into one line and its pages would not count as the owner's work.
    # --no-renames lists a staged rename as a deletion and an addition, so the
    # new page is seen; otherwise Git prints "old -> new" as one path.
    # -z separates entries with NUL and prints each path as it is, so a page
    # whose name has a space is not quoted and lost.
    $rawStatus = (& git -C $rootFull status --porcelain -z --untracked-files=all --no-renames -- . 2>$null) -join "`n"
    foreach ($entry in $rawStatus.Split([char]0)) {
        if ($entry.Length -le 3) { continue }
        $path = $entry.Substring(3).Replace('\', '/')
        if ($prefix) {
            if (-not $path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $path = $path.Substring($prefix.Length)
        }
        $dirty[$path] = $true
    }
}

# Pass 3: ledger state. A page exactly as a pass left it keeps that pass's
# status, even while its edits are uncommitted. Uncommitted edits on top of
# another state are the owner's work in progress and are left alone.
$weight = @{ changed = 40; never = 30; touched = 30; watch = 20; dirty = 10; passed = 5; keep = 0; skipped = 0 }
$indexNames = @('readme.md', 'index.md', 'home.md', '_index.md')
$rows = New-Object System.Collections.Generic.List[object]
$counts = @{ never = 0; changed = 0; dirty = 0; passed = 0; touched = 0; watch = 0; keep = 0; skipped = 0 }
$brokenTotal = 0
$markerTotal = 0
$unlinked = 0
$lineCounts = New-Object System.Collections.Generic.List[int]
foreach ($record in $records) {
    $key = Find-LedgerKey $record.Path
    $known = -not [string]::IsNullOrEmpty($key)
    $status = 'never'
    if ($dirty.ContainsKey($record.Path)) { $status = 'dirty' }
    if ($known -and (Read-LedgerRow $ledgerRows[$key]).hash -eq $record.Hash) { $status = (Read-LedgerRow $ledgerRows[$key]).status }
    elseif ($known -and $status -ne 'dirty') { $status = 'changed' }
    if (-not $weight.ContainsKey($status)) { $status = 'watch' }
    $last = ''
    if ($lastCommit.ContainsKey($record.Path)) { $last = $lastCommit[$record.Path] }
    $score = $weight[$status] + [Math]::Min($record.Inbound, 20) + [int]($record.Broken -gt 0) * 15 + 5 * [Math]::Min($record.Markers, 3)
    $rows.Add([pscustomobject]@{
        Status = $status; Path = $record.Path; Hash = $record.Hash; Lines = $record.Lines
        Inbound = $record.Inbound; Broken = $record.Broken; Markers = $record.Markers
        LastCommit = $last; Score = $score
    })
    $counts[$status]++
    $brokenTotal += $record.Broken
    $markerTotal += $record.Markers
    $lineCounts.Add($record.Lines)
    if ($record.Inbound -eq 0 -and $indexNames -notcontains [IO.Path]::GetFileName($record.Path).ToLowerInvariant()) { $unlinked++ }
}
$gone = 0
foreach ($key in $ledgerRows.Keys) {
    $rowPath = $ledgerRows[$key].Split([char]9)[1]
    if ($null -eq (Find-Doc $rowPath) -and -not (Test-Path -LiteralPath (Join-Path $rootFull $rowPath) -PathType Leaf)) { $gone++ }
}
$median = 0
if ($lineCounts.Count -gt 0) {
    $sortedLines = @($lineCounts)
    [Array]::Sort($sortedLines)
    $median = $sortedLines[[int][Math]::Floor(($sortedLines.Count - 1) / 2)]
}

$ordered = @($rows | Sort-Object -Property @{ Expression = 'Score'; Descending = $true }, @{ Expression = 'Path'; Descending = $false })
if ($Format -eq 'tsv') {
    Write-Output ('#' + (@('status', 'path', 'hash', 'lines', 'inbound', 'broken', 'markers', 'lastcommit') -join $tab))
    foreach ($row in ($ordered | Select-Object -First $Top)) {
        Write-Output (@($row.Status, $row.Path, $row.Hash, $row.Lines, $row.Inbound, $row.Broken, $row.Markers, $row.LastCommit) -join $tab)
    }
}
Write-Output ("# docs=$($records.Count) never=$($counts.never) changed=$($counts.changed) dirty=$($counts.dirty) touched=$($counts.touched) passed=$($counts.passed) watch=$($counts.watch) keep=$($counts.keep) skipped=$($counts.skipped) gone=$gone broken_links=$brokenTotal unlinked=$unlinked markers=$markerTotal median_lines=$median")
