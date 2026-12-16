<#
  cleanup_all.ps1 - full cleanup: remove everything run.ps1 has made, or the parts you choose.

  What it can remove (you pick; nothing else is touched):
    1  Markdown output   every run folder, complete copies too, with the indexes (<run>.md, all_runs.md), under
                         <root>\Practice\<section>\<choices>, and <choices> folders left empty. A run folder holding
                         anything run.ps1 did not write is left alone, and so are .md files lying directly in
                         easy\, medium\ or hard\ (saved before the run folders). Notes you typed into a saved problem
                         are not looked for: they go with it.
    2  Raw records       extraction_script\data: what run.ps1 resumes from and writes Markdown from.
                         After this, every problem is fetched from the site again.
    3  Settings          config.json (last choices) and cleanup.json (cleanup.ps1's keep count).
    4  Browser profile   %USERPROFILE%\.datavidhya-browser: signs you out of the site.

  It shows everything it would remove and asks first: Enter at the menu picks the full cleanup (parts 1-3), Enter at
  the confirmation deletes, N cancels. Removed items are deleted permanently by default; -RecycleBin sends them to the
  Recycle Bin where the drive has one (a network or removable drive, e.g. a mapped cloud drive, has none).

  Usage: right-click cleanup_all.ps1 > Run with PowerShell, or
      pwsh -File cleanup_all.ps1 [-Markdown] [-Records] [-Settings] [-BrowserProfile] [-All]
                                 [-OutRoot <folder>] [-RecycleBin] [-Yes] [-WhatIf]
  -All means parts 1-3; the browser profile goes only when named.
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [switch]$Markdown, [switch]$Records, [switch]$Settings, [switch]$BrowserProfile, [switch]$All,
    [string]$OutRoot,
    [switch]$RecycleBin, [switch]$Yes, [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
trap { Write-Host "`nERROR: $_" -ForegroundColor Red; try { if (-not [Console]::IsInputRedirected) { Read-Host 'Press Enter to close' | Out-Null } } catch {}; exit 1 }
. (Join-Path $PSScriptRoot 'cleanup_common.ps1')
$ProfileDir = Join-Path $env:USERPROFILE '.datavidhya-browser'
if (-not $WhatIf) { Assert-NoRun }
$OutRoot = Get-OutRoot $OutRoot

# ---------------------------------------------------------------- which parts
$parts = [ordered]@{
    Markdown       = "Markdown output under $OutRoot\Practice (run folders, complete copies and indexes)"
    Records        = "Raw records in $DataDir (every problem is fetched again)"
    Settings       = 'Settings: config.json (last choices) and cleanup.json'
    BrowserProfile = "Browser profile $ProfileDir (signs you out of the site)"
}
$full = 'Markdown', 'Records', 'Settings'
$chosen = @($parts.Keys | Where-Object { (Get-Variable $_ -ValueOnly) -or ($All -and $_ -in $full) })
if (-not $chosen) {
    if (-not $Interactive) { throw 'No console to ask in: name the parts to remove (-Markdown -Records -Settings -BrowserProfile, or -All).' }
    Write-Host "Full cleanup. Output root: $OutRoot`n" -ForegroundColor Cyan
    $keys = @($parts.Keys)
    for ($i = 0; $i -lt $keys.Count; $i++) { Write-Host "  $($i + 1)  $($parts[$keys[$i]])" }
    Write-Host ''
    while (-not $chosen) {
        $ans = "$(Read-Host 'Remove which? Enter = full cleanup (1-3), or numbers separated by commas, Q = quit')".Trim()
        if ($ans -eq 'q') { Write-Host 'Cancelled; nothing removed.'; Wait-Close; exit 0 }
        $nums = @($ans -split '[,\s]+' | Where-Object { $_ })
        if (-not $ans) { $chosen = $full }
        elseif ($nums -and -not ($nums -notmatch '^[1-4]$')) { $chosen = @($nums | ForEach-Object { $keys[[int]$_ - 1] } | Select-Object -Unique) }
        else { Write-Host '  Type numbers from 1 to 4, e.g. 1,3' -ForegroundColor Yellow }
    }
}

# ---------------------------------------------------------------- collect what to remove
$items = [Collections.Generic.List[object]]::new(); $skipped = [Collections.Generic.List[object]]::new()
function Add-Item([string]$Part, [string]$Path) { $items.Add([pscustomobject]@{ Part = $Part; Path = $Path }) }
function Add-Skipped([string]$Path, [string]$Reason) { $skipped.Add([pscustomobject]@{ Path = $Path; Reason = $Reason }) }
$emptied = @()                                             # folders to drop when nothing is left in them
if ($chosen -contains 'Markdown') {
    foreach ($c in Get-ChoiceFolders $OutRoot) {
        $n = $items.Count; $left = @()
        foreach ($r in Get-Runs $c.Dir.FullName) {
            $why = Test-OwnFolder $r
            if ($why) { Add-Skipped $r.FullName $why; $left += $r.Name } else { Add-Item Markdown $r.FullName }
        }
        foreach ($f in Get-ChildItem -LiteralPath $c.Dir.FullName -Filter *.md -File -Force) {
            if (($f.BaseName -eq 'all_runs' -or $f.BaseName -match $RunNameRe) -and $f.BaseName -notin $left -and (Test-OurIndex $f.FullName)) { Add-Item Markdown $f.FullName }
        }
        if ($items.Count -gt $n) { $emptied += $c.Dir.FullName }
    }
}
if ($chosen -contains 'Records') {
    foreach ($dir in $SectionData.Values | Where-Object { Test-Path -LiteralPath $_ }) {
        $sub = @($SectionData.Values | Where-Object { $_ -ne $dir })
        $here = @(Get-ChildItem -LiteralPath $dir -Force | Where-Object { $_.FullName -notin $sub })
        $slugs = @($here | Where-Object { -not $_.PSIsContainer -and $_.Extension -eq '.json' -and (Select-String -LiteralPath $_.FullName -SimpleMatch '"url": "https://datavidhya.com/' -Quiet) } | ForEach-Object BaseName)
        foreach ($x in $here) {
            $ours = if ($x.PSIsContainer) { $x.Name -in $slugs -and -not (Get-ChildItem -LiteralPath $x.FullName -Force | Where-Object { $_.PSIsContainer -or $_.Name -notmatch $FigureRe }) } else { $x.Extension -eq '.json' -and $x.BaseName -in $slugs }
            if ($ours) { Add-Item Records $x.FullName } else { Add-Skipped $x.FullName 'not a raw record' }
        }
        $emptied = @($dir) + $emptied                      # data\ itself is looked at after its subfolders
    }
}
if ($chosen -contains 'Settings') { foreach ($p in $ConfigPath, $StatePath) { if (Test-Path -LiteralPath $p) { Add-Item Settings $p } } }
if ($chosen -contains 'BrowserProfile' -and (Test-Path -LiteralPath $ProfileDir)) { Add-Item BrowserProfile $ProfileDir }

# ---------------------------------------------------------------- show and confirm
if ($skipped.Count) {
    Write-Host "`nLeft alone:" -ForegroundColor Yellow
    foreach ($x in $skipped) { Write-Host "  $($x.Path)  - $($x.Reason)" -ForegroundColor Yellow }
}
if (-not $items.Count) { Write-Host "`nNothing to remove for: $($chosen -join ', ')." -ForegroundColor Green; Wait-Close; exit 0 }
foreach ($it in $items) {
    $files = @(Get-ChildItem -LiteralPath $it.Path -Recurse -File -Force -ErrorAction SilentlyContinue)
    $it | Add-Member Perm (-not $RecycleBin -or (Test-NoBin $it.Path))
    $it | Add-Member Files $files.Count
    $it | Add-Member Bytes ([long]($files | Measure-Object Length -Sum).Sum)
}
Write-Host "`nTo be removed:" -ForegroundColor Cyan
foreach ($part in $chosen) {
    $p = @($items | Where-Object Part -eq $part)
    if (-not $p) { Write-Host "  ${part}: nothing found"; continue }
    Write-Host ('  {0}: {1} item(s), {2} files, {3} MB' -f $part, $p.Count, ($p | Measure-Object Files -Sum).Sum, [Math]::Round(($p | Measure-Object Bytes -Sum).Sum / 1MB, 1))
    foreach ($r in $p | Select-Object -First 12) { Write-Host "      $($r.Path)" }
    if ($p.Count -gt 12) { Write-Host "      ... and $($p.Count - 12) more" }
}
$perm = @($items | Where-Object Perm).Count
Write-Host ''
if ($perm -eq $items.Count) { Write-Host 'All of it is DELETED PERMANENTLY: it cannot be restored.' -ForegroundColor Yellow }
elseif ($perm) { Write-Host "$perm item(s) are DELETED PERMANENTLY (no Recycle Bin on their drive); the rest go to the Recycle Bin." -ForegroundColor Yellow }
else { Write-Host 'Everything goes to the Recycle Bin.' }
if ($chosen -contains 'Records') { Write-Host 'Raw records are removed: every problem has to be fetched from the site again (roughly half a minute each).' -ForegroundColor Yellow }
elseif ($chosen -contains 'Markdown') { Write-Host 'Raw records are kept: run.ps1 writes the Markdown again from them.' }
if ($WhatIf) { Write-Host "`n-WhatIf: nothing was removed."; Wait-Close; exit 0 }
if (-not $Yes) {
    if (-not $Interactive) { throw 'Not asking without a console: run with -Yes to remove, or -WhatIf to preview.' }
    if ("$(Read-Host "`nPress Enter to $(if ($perm) { 'delete' } else { 'remove' }) all of the above, or N to cancel")".Trim() -notmatch '^(y|yes)?$') { Write-Host 'Cancelled; nothing removed.'; Wait-Close; exit 0 }
}

# ---------------------------------------------------------------- remove
if ($chosen -contains 'BrowserProfile' -and (Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($ProfileDir, [StringComparison]::OrdinalIgnoreCase) })) {
    throw 'The extraction browser is still open: close its window first, then run this again. Nothing was removed.'
}
$done = 0; $failed = 0
foreach ($r in $items) {
    try { Remove-Path $r.Path $r.Perm; $done++ } catch { $failed++; Write-Host "  Could not remove $($r.Path): $($_.Exception.Message)" -ForegroundColor Red }
}
foreach ($d in $emptied | Sort-Object Length -Descending) { if ((Test-Path -LiteralPath $d) -and -not (Get-ChildItem -LiteralPath $d -Force)) { Remove-Item -LiteralPath $d -Force } }
Write-Host "`nRemoved $done of $($items.Count) item(s)$(if ($failed) { "; $failed failed" })." -ForegroundColor $(if ($failed) { 'Yellow' } else { 'Green' })
Wait-Close
if ($failed) { exit 1 }
