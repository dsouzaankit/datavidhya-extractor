<#
  cleanup.ps1 - delete old run folders, keeping the newest N runs of each list.

  Every run of run.ps1 writes what it added to <root>\Practice\<section>\<choices>\<yyyy-MM-dd_HHmmss>\ (+ its index
  <run>.md beside it). When a list is complete, <run>_complete\ holds all of it, and the one before is renamed
  <run>_complete_old\.

  This keeps the newest N runs of each <choices> folder and every <run>_complete, and removes the older run folders
  and <run>_complete_old copies with their indexes, after showing them and asking.
  - Only folders named like a run are considered; .md files lying directly in a <choices> folder are not.
  - A folder is left alone, with the reason, when it holds anything run.ps1 did not write, or a file you changed:
    one that matches neither a kept copy nor what its raw record gives now. A problem that changed on the site since,
    or was written by an older version of these scripts, counts too; -IncludeChanged removes those folders as well.
  - The raw records in extraction_script\data are never touched: the next run of the list writes a problem again
    from its record when no folder has it any more.
  - Removed folders go to the Recycle Bin unless -Permanent is given. A drive with no Recycle Bin (network or
    removable, e.g. a mapped cloud drive) deletes them permanently, and it says so first.

  Usage: right-click cleanup.ps1 > Run with PowerShell, or
      pwsh -File cleanup.ps1 [-Keep N] [-OutRoot <folder>] [-IncludeChanged] [-Permanent] [-Yes] [-WhatIf]
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [int]$Keep = -1,          # runs to keep; asked for when not given (Enter keeps the last answer, default 3)
    [string]$OutRoot,         # the folder that holds Practice; default: from config.json
    [switch]$IncludeChanged,
    [switch]$Permanent,
    [switch]$Yes,             # do not ask for confirmation
    [switch]$WhatIf           # only show what would be removed
)
$ErrorActionPreference = 'Stop'
trap { Write-Host "`nERROR: $_" -ForegroundColor Red; try { if (-not [Console]::IsInputRedirected) { Read-Host 'Press Enter to close' | Out-Null } } catch {}; exit 1 }
. (Join-Path $PSScriptRoot 'cleanup_common.ps1')
$env:PYTHONUTF8 = '1'
if (-not $WhatIf) { Assert-NoRun }

# ---------------------------------------------------------------- find the runs
$OutRoot = Get-OutRoot $OutRoot
Write-Host "Output root: $OutRoot" -ForegroundColor Cyan
function Get-Stamp([string]$Name) { $Name.Substring(0, 17) }
$lists = @(foreach ($c in Get-ChoiceFolders $OutRoot) {
    $runs = Get-Runs $c.Dir.FullName
    if ($runs) { [pscustomobject]@{ Section = $c.Section; Dir = $c.Dir.FullName; Label = "$($c.Section)\$($c.Dir.Name)"; Runs = $runs; Stamps = @($runs | ForEach-Object { Get-Stamp $_.Name } | Sort-Object -Unique -Descending) } }
})
if (-not $lists) { Write-Host "No run folders found under $OutRoot\Practice."; Wait-Close; exit 0 }
Write-Host "`nRuns per list, newest first:"
foreach ($l in $lists) { Write-Host "  $($l.Label)  ($($l.Stamps.Count)): $($l.Stamps -join ', ')" }

# ---------------------------------------------------------------- how many to keep
if ($Keep -lt 0) {
    $last = 3
    if (Test-Path -LiteralPath $StatePath) { try { $v = (Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json).Keep; if ($v -ge 1) { $last = [int]$v } } catch {} }
    $Keep = $last
    while ($Interactive) {
        $ans = "$(Read-Host "`nKeep how many of the newest runs of each list? (Enter = $last)")".Trim()
        if (-not $ans) { break }
        if ($ans -match '^\d{1,4}$' -and [int]$ans -ge 1) { $Keep = [int]$ans; break }
        Write-Host '  Enter a whole number, 1 or more.' -ForegroundColor Yellow
    }
}
if ($Keep -lt 1) { throw 'Keep must be at least 1 (the newest run is always kept).' }
if (-not $WhatIf) { @{ Keep = $Keep } | ConvertTo-Json | Set-Content -LiteralPath $StatePath -Encoding utf8 }

# ---------------------------------------------------------------- what may go
function Get-Text([string]$File) { [IO.File]::ReadAllText($File).Replace("`r`n", "`n") }
# Whether $Old holds nothing that $New lacks: the same text, apart from the date saved, or a file that ends where its
# solution could not be saved then
function Test-Covered([string]$Old, [string]$New) {
    $date = '(?m)^- \*\*Saved:\*\* \d{4}-\d\d-\d\d$'
    $o = $Old -replace $date; $n = $New -replace $date
    $o -ceq $n -or ($o -match '(?s)^(.+\n)\*Not saved: [^\n]*\*\n$' -and $n.StartsWith($Matches[1], [StringComparison]::Ordinal))
}
# The files of a run folder that match neither a kept copy nor what the raw record gives now
function Get-ChangedFiles($List, [IO.DirectoryInfo]$Run, $Kept) {
    $data = $SectionData[$List.Section]; $check = @()
    foreach ($f in Get-ChildItem -LiteralPath $Run.FullName -Filter *.md -File -Force) {
        $text = Get-Text $f.FullName
        $same = $false
        foreach ($k in $Kept) { $p = Join-Path $k.FullName $f.Name; if ((Test-Path -LiteralPath $p) -and (Test-Covered $text (Get-Text $p))) { $same = $true; break } }
        if (-not $same) { $check += [pscustomobject]@{ File = $f; Text = $text; Record = Join-Path $data "$($f.BaseName).json" } }
        foreach ($d in Get-ChildItem -LiteralPath (Join-Path $Run.FullName "$($f.BaseName)_files") -Filter *.drawio -File -Force -ErrorAction SilentlyContinue) {
            $from = @(Join-Path $data $f.BaseName $d.Name) + @($Kept | ForEach-Object { Join-Path $_.FullName "$($f.BaseName)_files" $d.Name }) | Where-Object { Test-Path -LiteralPath $_ }
            $own = Get-Text $d.FullName
            if (-not ($from | Where-Object { (Get-Text $_) -ceq $own })) { "$($f.BaseName)_files\$($d.Name)" }
        }
    }
    if (-not $check) { return }
    $python = (Get-Command python -ErrorAction SilentlyContinue).Source
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "datavidhya_cleanup_$PID"
    try {
        $records = @($check.Record | Where-Object { Test-Path -LiteralPath $_ })
        if ($python -and $records) {
            $null = New-Item -ItemType Directory -Force $tmp
            $records | Set-Content (Join-Path $tmp 'records.txt') -Encoding utf8
            $langs = if ($List.Section -eq 'Coding Problems') { @((Split-Path $List.Dir -Leaf) -split '_' | Where-Object { $_ -in 'pyspark', 'python', 'sql', 'dbt', 'scala' }) }
            $null = & $python (Join-Path $PSScriptRoot 'build_markdown.py') --records (Join-Path $tmp 'records.txt') --out (Join-Path $tmp 'md') --flat @(if ($langs) { '--languages', ($langs -join ',') })
            if ($LASTEXITCODE) { throw 'build_markdown.py failed while checking for changed files.' }
        }
        foreach ($c in $check) {
            $p = Join-Path $tmp 'md' $c.File.Name
            if (-not (Test-Path -LiteralPath $p) -or -not (Test-Covered $c.Text (Get-Text $p))) { $c.File.Name }
        }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force } }
}

$remove = @(); $skipped = @()
foreach ($l in $lists) {
    $keepStamps = @($l.Stamps | Select-Object -First $Keep)
    $l | Add-Member Kept @($l.Runs | Where-Object { (Get-Stamp $_.Name) -in $keepStamps -or $_.Name.EndsWith('_complete') } | Sort-Object Name -Descending)
    foreach ($d in $l.Runs | Where-Object { $_ -notin $l.Kept } | Sort-Object Name) {
        Write-Host "  checking $($l.Label)\$($d.Name) ..." -ForegroundColor DarkGray
        $why = Test-OwnFolder $d
        if (-not $why -and -not $IncludeChanged) {
            $changed = @(Get-ChangedFiles $l $d $l.Kept)
            if ($changed) { $why = "$($changed.Count) changed file(s): $(($changed | Select-Object -First 3) -join ', ')$(if ($changed.Count -gt 3) { ', ...' })" }
        }
        if ($why) { $skipped += [pscustomobject]@{ Folder = $d.FullName; Reason = $why }; continue }
        $files = @(Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force)
        $index = "$($d.FullName).md"; if (-not (Test-OurIndex $index)) { $index = '' }
        $remove += [pscustomobject]@{ List = $l; Run = $d.Name; Folder = $d.FullName; Index = $index; Files = $files.Count + [int][bool]$index
            MB = [Math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1); Slugs = @(Get-ChildItem -LiteralPath $d.FullName -Filter *.md -File -Force | ForEach-Object BaseName) }
    }
}

# ---------------------------------------------------------------- show and confirm
Write-Host "`nKeeping (the newest $Keep run(s) of each list, and complete copies):" -ForegroundColor Green
foreach ($l in $lists) { Write-Host "  $($l.Label): $($l.Kept.Name -join ', ')" -ForegroundColor Green }
if ($skipped) {
    Write-Host "`nLeft alone:" -ForegroundColor Yellow
    foreach ($x in $skipped) { Write-Host "  $($x.Folder)  - $($x.Reason)" -ForegroundColor Yellow }
    if (-not $IncludeChanged -and ($skipped.Reason -match 'changed file')) { Write-Host '  (changed: edited by you, or different on the site since; -IncludeChanged removes them too)' -ForegroundColor Yellow }
}
if (-not $remove) { Write-Host "`nNothing to remove." -ForegroundColor Green; Wait-Close; exit 0 }
if (-not $Permanent -and (Test-NoBin $OutRoot)) {
    Write-Host "`nNote: $([IO.Path]::GetPathRoot($OutRoot)) has no Recycle Bin (network or removable drive), so removed folders cannot be restored." -ForegroundColor Yellow
    $Permanent = $true
}
$where = if ($Permanent) { 'DELETED PERMANENTLY (cannot be undone)' } else { 'moved to the Recycle Bin' }
Write-Host "`nTo be ${where}:" -ForegroundColor Cyan
$remove | Format-Table Run, Files, MB, Folder -AutoSize | Out-String -Width 220 | Write-Host
foreach ($g in $remove | Group-Object { $_.List.Dir }) {
    $l = $g.Group[0].List; $gone = $g.Group.Run
    $left = @($l.Runs | Where-Object { $_.Name -notin $gone } | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter *.md -File -Force } | ForEach-Object BaseName)
    $only = @($g.Group.Slugs | Select-Object -Unique | Where-Object { $_ -notin $left })
    if ($only) { Write-Host "$($l.Label): $($only.Count) problem(s) are in no other run folder; their raw records stay, and they are written again when you next save them." -ForegroundColor Yellow }
    $all = Join-Path $l.Dir 'all_runs.md'; $ticked = '(?m)^- \[[xX]\] .*?\]\([^)]*?([^/)]+)\.md\)'
    $there = @(if (Test-Path -LiteralPath $all) { [regex]::Matches((Get-Text $all), $ticked) | ForEach-Object { $_.Groups[1].Value } })
    $lost = @($g.Group.Index | Where-Object { $_ } | ForEach-Object { [regex]::Matches((Get-Text $_), $ticked) | ForEach-Object { $_.Groups[1].Value } } | Select-Object -Unique | Where-Object { $_ -notin $there })
    if ($lost) { Write-Host "$($l.Label): $($lost.Count) problem(s) ticked in these runs' indexes are not ticked in all_runs.md; those ticks go." -ForegroundColor Yellow }
}
Write-Host ('Total: {0} folder(s), {1} files, {2} MB' -f $remove.Count, ($remove | Measure-Object Files -Sum).Sum, [Math]::Round(($remove | Measure-Object MB -Sum).Sum, 1))
if ($WhatIf) { Write-Host "`n-WhatIf: nothing was removed."; Wait-Close; exit 0 }
if (-not $Yes) {
    if (-not $Interactive) { throw 'Not asking without a console: run with -Yes to remove, or -WhatIf to preview.' }
    if ("$(Read-Host "Remove these $($remove.Count) folder(s)? Type Y to confirm")".Trim() -notmatch '^(y|yes)$') { Write-Host 'Cancelled; nothing removed.'; Wait-Close; exit 0 }
}

# ---------------------------------------------------------------- remove
$done = @()
foreach ($r in $remove) {
    Write-Host "  Removing $($r.Folder) ..." -NoNewline
    try {
        Remove-Path $r.Folder $Permanent
        $done += $r
        if ($r.Index) { Remove-Path $r.Index $Permanent }
        Write-Host ' done' -ForegroundColor Green
    } catch { Write-Host " failed: $($_.Exception.Message)" -ForegroundColor Red }
}
# all_runs.md: say which links lead nowhere now (the line stays, so its tick box is kept for the next run)
foreach ($g in $done | Group-Object { $_.List.Dir }) {
    $all = Join-Path $g.Name 'all_runs.md'
    if (-not (Test-OurIndex $all)) { continue }
    $n = 0
    $lines = foreach ($line in [IO.File]::ReadAllLines($all)) {
        if ($line -match '^- \[.\] .*?\]\((\d{4}-[^/)]+)/[^)]+\.md\)' -and $Matches[1] -in $g.Group.Run) { $n++; "$line · *removed by cleanup*" } else { $line }
    }
    if ($n) { [IO.File]::WriteAllText($all, ($lines -join "`r`n") + "`r`n"); Write-Host "  all_runs.md of $($g.Group[0].List.Label): $n problem(s) marked as removed" }
}
Write-Host "`nRemoved $($done.Count) of $($remove.Count) folder(s)." -ForegroundColor $(if ($done.Count -eq $remove.Count) { 'Green' } else { 'Yellow' })
Wait-Close
if ($done.Count -ne $remove.Count) { exit 1 }
