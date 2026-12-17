<#
  run.ps1 - saves DataVidhya Architecture Design, Data Modeling and Coding Problems questions and solutions as Markdown, for personal offline study; do not share the files.

  pwsh -File run.ps1                          asks what to save (picker.ps1), then saves question + solution (or right-click > Run with PowerShell)
  pwsh -File run.ps1 -UseSaved                 same choices as last time, without asking
  pwsh -File run.ps1 -Url <address>,<address>  these problems
  pwsh -File run.ps1 -Url https://datavidhya.com/learn/tracks/data-engineer/   a whole career track, or one course or project (learn.ps1)
  pwsh -File run.ps1 -Difficulty Hard          every problem in that list (Easy, Medium, Hard or All; Easy,Medium for several)
  pwsh -File run.ps1 -Url https://datavidhya.com/learn/tracks/skills/          asks which skill tracks (.../learn/tracks/ for career tracks)
  pwsh -File run.ps1 -Project All -ListOnly    lists the hands-on projects of https://datavidhya.com/projects/, with their numbers
  pwsh -File run.ps1 -Project 1,4              saves those; also All, or words from the name: -Project kafka,ridestream
  pwsh -File run.ps1 -Sheet All -ListOnly      lists the sub-sections of the Interview Sheet, https://datavidhya.com/interview-questions/ (sheet.ps1)
  pwsh -File run.ps1 -Sheet joins,top-n        saves those; also numbers from the list, a round (sql, python, modeling, system-design, behavioral), words or All
  pwsh -File run.ps1 -Blog All                 saves every article of https://datavidhya.com/blog/ (blog.ps1); -ListOnly lists them, with their numbers
  pwsh -File run.ps1 -Blog kafka,12            saves those: words from the title or address, or numbers. No browser and no sign-in
  -Section "Data Modeling"   the section(s) -Difficulty lists (default: Architecture Design); -Url tells its own
  -Language sql,python       Coding Problems: languages to save (pyspark, python, sql, dbt, scala; default: all)
  -QuestionOnly   question part only (no sign-in needed)
  -ListOnly       with -Difficulty, -Project, -Sheet or -Blog: show what was found, save nothing
  -Refresh        fetch again problems already saved with their solution
  -KeepBrowser    leave the browser open

  Press Enter while it runs to stop early; finished problems stay saved.

  Sign in by hand in the Chromium window the first time; its own profile keeps you signed in.
  Output: <datavidhya_media>\Practice\<section>\<choices>\<run>\<problem>.md (or <OutDir>\<choices>\<run>\).
    <choices>  difficulty, and for Coding Problems the languages: hard, hard_sql, medium_pyspark_python; by_address for -Url
    <run>      start time, 2026-12-16_145433: only the problems that run added
    <run>.md   index of that folder; all_runs.md: index of every problem saved for those choices
    <run>_complete  every problem of the list, written when a run completes it; the one to open
  Raw records: extraction_script\data\<problem>.json (Architecture Design), data\data-modeling\, data\coding-problems\
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [string[]]$Url,
    [string[]]$Project,
    [string[]]$Sheet,
    [string[]]$Blog,
    [string[]]$Difficulty,
    [string[]]$Section,
    [string[]]$Language,
    [switch]$UseSaved, [switch]$QuestionOnly, [switch]$ListOnly, [switch]$Refresh, [switch]$KeepBrowser,
    [string]$OutDir,
    [string]$Browser = "$env:LOCALAPPDATA\Chromium\Application\chrome.exe",
    [int]$Port = 9228, [int]$DelaySeconds = 4
)
$ErrorActionPreference = 'Stop'
trap { Write-Host "ERROR: $_" -ForegroundColor Red; if ($menu -and -not [Console]::IsInputRedirected) { $null = Read-Host 'Press Enter to close' }; exit 1 }
$Site = 'https://datavidhya.com'
$NotOnSite = 'none on the site for this problem'          # solution status; counts as saved, not fetched again without -Refresh
$ProfileDir = Join-Path $env:USERPROFILE '.datavidhya-browser'
$DataDir = Join-Path $PSScriptRoot 'data'
# address part > folder under Practice, and where the raw records go (slugs may repeat between sections)
$Sections = [ordered]@{
    'architecture-design' = @{ Name = 'Architecture Design'; Data = $DataDir; Label = 'Architecture Design  (question, walkthrough, architecture diagram)' }
    'data-modeling'       = @{ Name = 'Data Modeling'; Data = (Join-Path $DataDir 'data-modeling'); Label = 'Data Modeling        (question, walkthrough, schema diagram)' }
    'coding-problems'     = @{ Name = 'Coding Problems'; Data = (Join-Path $DataDir 'coding-problems'); Label = 'Coding Problems      (question, starter code, solutions per language)' }
}
$Languages = [ordered]@{ pyspark = 'PySpark'; python = 'Python'; sql = 'PostgreSQL'; dbt = 'dbt'; scala = 'Scala' }   # site's name > label (as in build_markdown.py)
$Levels = 'Easy', 'Medium', 'Hard'
$DefaultRoot = Split-Path $PSScriptRoot -Parent
$ConfigPath = Join-Path $PSScriptRoot 'config.json'
$RunStamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$CompleteSuffix = '_complete'                                # on the newest full copy of a list; an older one gets $OldSuffix instead
$OldSuffix = '_complete_old'
$Tools = Get-Content (Join-Path $PSScriptRoot 'page_tools.js') -Raw -Encoding UTF8
$Python = (Get-Command python -ErrorAction Stop).Source
function Split-List($List) { @($List | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
. (Join-Path $PSScriptRoot 'learn.ps1')
. (Join-Path $PSScriptRoot 'sheet.ps1')
. (Join-Path $PSScriptRoot 'blog.ps1')
# The problem's own address from any address of it, or nothing when it is not one
function Get-ProblemAddress([string]$Address) {
    if ($Address -match '^https://datavidhya\.com/coding-problems/questionDetails/[a-z-]+/([a-z0-9_-]+)/?([?#].*)?$') { return "$Site/coding-problems/questionDetails/question/$($Matches[1])/" }
    if ($Address -match '^https://datavidhya\.com/(architecture-design|data-modeling)/([a-z0-9-]+)/?([?#].*)?$') { return "$Site/$($Matches[1])/$($Matches[2])/" }
    Get-LearnAddress $Address
}

# ---------------------------------------------------------------- what to save
$Url = Split-List $Url
$Difficulty = Split-List $Difficulty
foreach ($d in $Difficulty) { if ($d -notin ($Levels + 'All')) { throw "Unknown difficulty: $d (use Easy, Medium, Hard or All)" } }
if ($Difficulty -contains 'All') { $Difficulty = $Levels }
$SectionKeys = @(foreach ($s in Split-List $Section) {
    $k = $Sections.Keys | Where-Object { $_ -eq $s -or $Sections[$_].Name -eq $s }
    if (-not $k) { throw "Unknown section: $s (use $(@($Sections.Values | ForEach-Object { $_.Name }) -join ', '))" }
    $k
})
$Language = @(foreach ($l in Split-List $Language) {
    $k = $Languages.Keys | Where-Object { $_ -eq $l -or $Languages[$_] -eq $l }
    if (-not $k) { throw "Unknown language: $l (use $($Languages.Keys -join ', '))" }
    $k
})
$OutRoot = $DefaultRoot
. (Join-Path $PSScriptRoot 'picker.ps1')
$Project = Split-List $Project
if ($Project) {
    $Project = Resolve-Projects $Project
    Write-Host "$($Project.Count) project$(if ($Project.Count -ne 1) { 's' }):" -ForegroundColor Cyan
    Show-Projects $Project
    if ($ListOnly) { if (-not $Url -and -not $Difficulty) { exit 0 } } else { $Url = @($Url) + $Project }
}
$Sheet = Split-List $Sheet
if ($Sheet) {
    $all = $Sheet -contains 'All'
    $Sheet = Resolve-Sheet $Sheet
    Write-Host "$($Sheet.Count) sub-section$(if ($Sheet.Count -ne 1) { 's' }) of the Interview Sheet:" -ForegroundColor Cyan
    Show-Sheet $Sheet -Items:($ListOnly -and -not $all)
    if ($ListOnly) { if (-not $Url -and -not $Difficulty) { exit 0 } } else { $Url = @($Url) + $Sheet }
}
$Blog = Split-List $Blog
if ($Blog) {
    $Blog = Resolve-Blog $Blog
    if ($ListOnly) {
        Write-Host "$($Blog.Count) blog article$(if ($Blog.Count -ne 1) { 's' }):" -ForegroundColor Cyan
        Show-Blog $Blog
        if (-not $Url -and -not $Difficulty) { exit 0 }
    } else { $Url = @($Url) + $Blog }
}
$Url = @(foreach ($u in $Url | Where-Object { $_ }) {
    $k = Get-TrackListKey $u
    $a = if ($k) { try { Select-Tracks $k } catch { if ("$_" -ne 'Cancelled.') { throw }; Write-Host "`nCancelled."; exit 0 } } else { Get-ProblemAddress $u }
    if (-not $a) { throw "Not an Architecture Design, Data Modeling or Coding Problems problem, nor a track, course, project, Interview Sheet or blog address: $u" }
    $a
})
$menu = -not $Url -and -not $Difficulty -and -not $UseSaved
if ($menu -or $UseSaved) {
    if ($UseSaved) {
        $choice = Read-Config
        $saved = @(foreach ($k in $choice.Learn) { $choice.Tracks.$k })
        if (-not $saved -and (-not $choice.Sections -or -not $choice.Difficulties)) { throw 'No saved choices yet: run once without -UseSaved.' }
        if (-not $SectionKeys) { $Url = @($Url + $saved | Where-Object { $_ } | Select-Object -Unique) }
    } else {
        try { $choice = Read-Choices $SectionKeys $Language } catch { if ("$_" -ne 'Cancelled.') { throw }; Write-Host "`nCancelled."; exit 0 }
        $Url = @($choice.Urls); $SectionKeys = @(); $Language = @()
    }
    if (-not $SectionKeys) { $SectionKeys = @($choice.Sections) }
    if (-not $Language) { $Language = @($choice.Languages) }
    if (-not $Difficulty) { $Difficulty = @($choice.Difficulties) }
    if ($choice.OutRoot) { $OutRoot = $choice.OutRoot }
    if ($Url -and -not $SectionKeys) { $Difficulty = @() }
} elseif (-not $SectionKeys) { $SectionKeys = @('architecture-design') }
if (-not $Language) { $Language = @($Languages.Keys) }
New-Item -ItemType Directory -Force (@($ProfileDir) + @($Sections.Values | ForEach-Object { $_.Data })) | Out-Null

# ---------------------------------------------------------------- browser (DevTools), after the DataInterview run.ps1
$script:ws = $null; $script:id = 0; $script:opened = $false; $script:stop = $false
function Test-Port { try { $null = Invoke-RestMethod "http://127.0.0.1:$Port/json/version" -TimeoutSec 2; $true } catch { $false } }
# Enter stops the run: checked during every wait, never while files are being written
function Test-Stop {
    if ([Console]::IsInputRedirected) { return }
    while ([Console]::KeyAvailable) {
        if ([Console]::ReadKey($true).Key -eq 'Enter') { $script:stop = $true; throw 'Stopped by Enter.' }
    }
}
function Wait-Ms([int]$Ms) {
    $t0 = [Environment]::TickCount64
    do { Test-Stop; Start-Sleep -Milliseconds 100 } while ([Environment]::TickCount64 - $t0 -lt $Ms)
}
function Connect-Page {
    $page = @(Invoke-RestMethod "http://127.0.0.1:$Port/json/list") | ForEach-Object { $_ } | Where-Object { $_.type -eq 'page' } |
        Sort-Object { $_.url -notlike '*datavidhya.com*' } | Select-Object -First 1
    if (-not $page) { throw 'No browser page is open.' }
    $script:ws = [Net.WebSockets.ClientWebSocket]::new()
    $null = $script:ws.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
}
function Invoke-Cdp([string]$Method, [hashtable]$Params = @{}) {
    $id = ++$script:id
    $bytes = [Text.Encoding]::UTF8.GetBytes((@{ id = $id; method = $Method; params = $Params } | ConvertTo-Json -Depth 10 -Compress))
    $cts = [Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds(120))
    $null = $script:ws.SendAsync([ArraySegment[byte]]::new($bytes), 'Text', $true, $cts.Token).GetAwaiter().GetResult()
    $buf = [byte[]]::new(1MB)
    do {
        $ms = [IO.MemoryStream]::new()
        do {
            $task = $script:ws.ReceiveAsync([ArraySegment[byte]]::new($buf), $cts.Token)
            while ([Threading.Tasks.Task]::WaitAny([Threading.Tasks.Task[]]@($task), 100) -lt 0) { if (-not $script:stop) { Test-Stop } }
            $r = $task.GetAwaiter().GetResult()
            if ($r.MessageType -eq 'Close') { throw 'The browser page was closed.' }
            $ms.Write($buf, 0, $r.Count)
        } while (-not $r.EndOfMessage)
        $msg = [Text.Encoding]::UTF8.GetString($ms.ToArray()) | ConvertFrom-Json -Depth 50
    } while ($msg.id -ne $id)
    if ($msg.error) { throw "DevTools error: $($msg.error.message)" }
    $msg.result
}
function Invoke-Js([string]$Expression) {
    $r = Invoke-Cdp 'Runtime.evaluate' @{ expression = $Expression; returnByValue = $true; awaitPromise = $true }
    if ($r.exceptionDetails) { throw "Page script error: $($r.exceptionDetails.exception.description)" }
    $r.result.value
}
function Open-Page([string]$Address, [string]$ReadyJs) {
    $null = Invoke-Cdp 'Page.navigate' @{ url = $Address }
    $t0 = Get-Date
    do {
        Wait-Ms 800
        $ok = $false
        try {
            $ok = Invoke-Js "document.readyState === 'complete' && location.href.startsWith('$(($Address -split '\?')[0])')"
            if ($ok) { $null = Invoke-Js $Tools; $ok = Invoke-Js $ReadyJs }
        } catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw } }
        if (-not $ok -and ((Get-Date) - $t0).TotalSeconds -gt 45) { throw "Page did not load: $Address" }
    } until ($ok)
    Wait-Ms 2000
}
function Get-Chip([string]$Name) {                       # Company / Topics: a hover or click popup
    $p = Invoke-Js "DV.chipPoint('$Name')"
    if (-not $p) { return @() }
    $null = Invoke-Cdp 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = $p.x; y = $p.y }
    Wait-Ms 700
    $items = @(Invoke-Js "DV.chipItems('$Name')")
    if (-not $items) {
        foreach ($t in 'mousePressed', 'mouseReleased') { $null = Invoke-Cdp 'Input.dispatchMouseEvent' @{ type = $t; x = $p.x; y = $p.y; button = 'left'; clickCount = 1 } }
        Wait-Ms 700
        $items = @(Invoke-Js "DV.chipItems('$Name')")
    }
    $null = Invoke-Cdp 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = 2; y = 2 }
    Wait-Ms 400
    $items
}
function Wait-SignIn([string]$SignedOutJs = 'DV.signedOut()') {
    $null = Invoke-Cdp 'Page.bringToFront'
    Write-Host "`nThe solution needs you signed in. Sign in to datavidhya.com in the Chromium window." -ForegroundColor Yellow
    Write-Host 'If Google sign-in is refused there, use "Continue with email". This continues by itself (Enter to quit);'
    Write-Host 'if it does not within a few seconds of signing in, refresh that page.'
    $t0 = Get-Date
    while ($true) {
        Wait-Ms 3000
        $in = $false
        try {
            $in = Invoke-Js "location.hostname === 'datavidhya.com' && document.readyState === 'complete' && !!document.body"
            if ($in) { $null = Invoke-Js $Tools; $in = -not (Invoke-Js $SignedOutJs) }
            if ($in) { Wait-Ms 3000; $in = -not (Invoke-Js $SignedOutJs) }
        } catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw }; $in = $false }
        if ($in) { Write-Host 'Signed in.' -ForegroundColor Green; return }
        if (((Get-Date) - $t0).TotalMinutes -gt 20) { throw 'Timed out waiting for sign-in (20 min).' }
    }
}

# Writes a problem's raw record and its Markdown; without $Out only the record (sheet.ps1 writes its own Markdown)
function Save-Record($Rec, [string]$Json, [string]$Out) {
    $Rec | ConvertTo-Json -Depth 20 | Set-Content $Json -Encoding utf8
    $md = Write-Markdown $Json $Out
    $script:added++
    $status = $Rec.solution.status
    Write-Host "  saved: $md  (solution: $status)" -ForegroundColor $(if ($status -eq 'ok') { 'Green' } else { 'Yellow' })
}
# Runs build_markdown.py on a saved record
function Write-Markdown([string]$Json, [string]$Out) {
    if (-not $Out) { return $Json }
    $md = & $Python (Join-Path $PSScriptRoot 'build_markdown.py') $Json --out $Out --flat --languages ($Language -join ',')
    if ($LASTEXITCODE) { throw 'build_markdown.py failed.' }
    $md
}
# ---- output folders: <section>\<choices>\<run>
function Get-ChoiceFolder([string]$Key, [string]$First) {
    $base = if (-not $OutDir) { Join-Path $OutRoot 'Practice' $Sections[$Key].Name } elseif (@($jobs.Key | Select-Object -Unique).Count -gt 1) { Join-Path $OutDir $Sections[$Key].Name } else { $OutDir }
    $langs = if ($Key -eq 'coding-problems') { @($Languages.Keys | Where-Object { $_ -in $Language }) }
    Join-Path $base (@($First.ToLower()) + @($langs | Where-Object { $_ }) -join '_')
}
function Get-RunFolders([string]$ChoiceDir) {
    @(Get-ChildItem -LiteralPath $ChoiceDir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d_\d{6}(_[a-z_]+)?$' })
}
function Get-Slug([string]$Address) { ($Address.TrimEnd('/') -split '/')[-1] }
# Runs build_markdown.py over several problems' raw records
function Invoke-Builder($Job, [string]$Out, [string[]]$More) {
    $list = New-TemporaryFile
    try {
        $Job.Urls | ForEach-Object { Join-Path $Sections[$Job.Key].Data "$(Get-Slug $_).json" } | Set-Content $list -Encoding utf8
        $null = & $Python (Join-Path $PSScriptRoot 'build_markdown.py') --records $list --out $Out @More
        if ($LASTEXITCODE) { throw "build_markdown.py failed writing in $Out" }
    } finally { Remove-Item $list }
}
# <run>.md beside each run folder, and all_runs.md over all of them; nothing to do when no run folder is new
function Update-Indexes($Job, [int]$Added) {
    $runs = Get-RunFolders $Job.Dir
    if (-not $runs) { return }
    $missing = @('all_runs') + $runs.Name | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Job.Dir "$_.md")) }
    if (-not $Added -and -not $missing) { return }
    $langs = if ($Job.Key -eq 'coding-problems') { " · $(@($Languages.Keys | Where-Object { $_ -in $Language } | ForEach-Object { $Languages[$_] }) -join ', ')" }
    $title = "$($Sections[$Job.Key].Name)${langs}: $(if ($Job.List) { $Job.Name } else { 'By address' })"
    Invoke-Builder $Job $Job.Dir @('--index', $title, '--run', $RunStamp)
    Write-Host "Index: $(Join-Path $Job.Dir 'all_runs.md')"
}
# When every problem of a list is saved: writes all of them, from the raw records, to <run>_complete
function Write-Complete($Job, [int]$Added) {
    $left = @($Job.Urls | Where-Object { $script:status[$_] -notin 'ok', $NotOnSite })
    if ($left) { Write-Host "$($left.Count) of $($Job.Urls.Count) not complete yet; run again to retry them. The $CompleteSuffix folder is made when all are saved." -ForegroundColor Yellow; return }
    $older = @(Get-RunFolders $Job.Dir | Where-Object { $_.Name.EndsWith($CompleteSuffix) })
    if (-not $Added -and $older) { Write-Host "Nothing new. Full copy: $($older[-1].FullName)" -ForegroundColor Green; return }
    $dir = Join-Path $Job.Dir "$RunStamp$CompleteSuffix"
    Write-Host "All $($Job.Urls.Count) saved; writing the full copy..."
    Invoke-Builder $Job $dir @('--flat', '--languages', ($Language -join ','))
    Write-Host "Full copy: $dir" -ForegroundColor Green
    # written under its final name, and only the older copy renamed: renaming a folder just written breaks on cloud drives
    foreach ($o in $older) {
        $to = $o.Name.Substring(0, $o.Name.Length - $CompleteSuffix.Length) + $OldSuffix
        try {
            Rename-Item -LiteralPath $o.FullName -NewName $to
            $md = Join-Path $Job.Dir "$($o.Name).md"         # its index: same boxes, links to the new name
            if (Test-Path -LiteralPath $md) {
                (Get-Content -LiteralPath $md -Raw -Encoding UTF8).Replace("]($($o.Name)/", "]($to/") | Set-Content -LiteralPath (Join-Path $Job.Dir "$to.md") -Encoding utf8 -NoNewline
                Remove-Item -LiteralPath $md
            }
        } catch { Write-Host "Could not rename the older copy $($o.Name) to ${to}: $_" -ForegroundColor Yellow }
    }
}
# Reads a Coding Problems problem: the record with its solution
function Get-CodingProblem([string]$Slug) {
    $page = if ($QuestionOnly) { 'question' } else { 'solution' }
    for ($try = 1; $try -le 3; $try++) {
        Open-Page "$Site/coding-problems/questionDetails/$page/$Slug/" "!!document.querySelector('main')"
        $rec = Invoke-Js "DV.codingQuestion('$Slug')"
        if ($rec.error) { throw $rec.error }
        if (-not $rec.title -or -not $rec.description) { throw 'The question came back empty; the site may have changed.' }
        $sol = if ($QuestionOnly) { [pscustomobject]@{ status = 'not fetched (question only)' } } else { Invoke-Js 'DV.codingSolution()' }
        if ($sol.status -ne 'signed-out') { break }
        if ($try -lt 3) { Wait-SignIn 'DV.noSession()' }
    }
    $rec | Add-Member savedAt (Get-Date -Format 'yyyy-MM-dd')
    $rec | Add-Member solution $sol -PassThru
}

# $Out: this run's folder. $Have: problems already in some run folder of the same choices.
function Save-Problem([string]$Address, [string]$Out, [hashtable]$Have) {
    $Address = $Address.TrimEnd('/') + '/'
    $key = ($Address -split '/')[3]; $slug = ($Address.TrimEnd('/') -split '/')[-1]
    $DataDir = $Sections[$key].Data
    $json = Join-Path $DataDir "$slug.json"
    $old = if (Test-Path $json) { Get-Content $json -Raw | ConvertFrom-Json -Depth 50 }
    if (-not $Refresh -and $old.solution.status -in 'ok', $NotOnSite) {
        if (-not $Have[$slug]) { Write-Host "  already fetched; wrote $(Write-Markdown $json $out)" -ForegroundColor Green; $script:added++; return $old.solution.status }
        Write-Host "  already saved: $slug$(if ($old.solution.status -eq $NotOnSite) { ' (the site has no solution for it)' })"; return $old.solution.status
    }
    $script:fetched = $true
    if ($key -eq 'coding-problems') {
        $rec = Get-CodingProblem $slug
        if ($rec.solution.status -ne 'ok' -and $old.solution.status -eq 'ok') { Write-Host "  solution $($rec.solution.status); kept the earlier copy" -ForegroundColor Yellow; if (-not $Have[$slug]) { $null = Write-Markdown $json $out; $script:added++ }; return $rec.solution.status }
        Save-Record $rec $json $out
        return $rec.solution.status
    }
    for ($try = 1; $try -le 3; $try++) {
        Open-Page $Address 'DV.ready()'
        $rec = Invoke-Js 'DV.question()'
        if ($rec.error) { throw $rec.error }
        if (-not $rec.title -or -not $rec.sections) { throw 'The question came back empty; the page layout may have changed.' }
        if (@($rec.hints).Count -ne $rec.hintCount) { Write-Host "  only $(@($rec.hints).Count) of $($rec.hintCount) hints opened" -ForegroundColor Yellow }
        $rec | Add-Member companies @(Get-Chip 'Company')
        $rec | Add-Member topics @(Get-Chip 'Topics')
        $rec | Add-Member savedAt (Get-Date -Format 'yyyy-MM-dd')
        $sol = if ($QuestionOnly) { [pscustomobject]@{ status = 'not fetched (question only)' } } else { Invoke-Js 'DV.solution()' }
        if ($sol.status -ne 'signed-out') { break }
        if ($try -lt 3) { Wait-SignIn }
    }
    if ($sol.status -ne 'ok' -and $old.solution.status -eq 'ok') { Write-Host "  solution $($sol.status); kept the earlier copy" -ForegroundColor Yellow; if (-not $Have[$slug]) { $null = Write-Markdown $json $out; $script:added++ }; return $sol.status }
    $figDir = Join-Path $DataDir $slug
    for ($i = 0; $i -lt [int]$sol.figures; $i++) {
        $r = Invoke-Js "DV.figRect($i)"; Wait-Ms 500
        $shot = Invoke-Cdp 'Page.captureScreenshot' @{ format = 'png'; clip = @{ x = $r.x; y = $r.y; width = $r.width; height = $r.height; scale = 2 } }
        New-Item -ItemType Directory -Force $figDir | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $figDir "figure-$i.png"), [Convert]::FromBase64String($shot.data))
    }
    if ($sol.status -eq 'ok' -and $sol.hasDiagram) {
        if ($sol.diagram) {
            New-Item -ItemType Directory -Force $figDir | Out-Null
            [IO.File]::WriteAllBytes((Join-Path $figDir 'architecture.png'), [Convert]::FromBase64String(($sol.diagram.png -split 'base64,', 2)[1]))
            Set-Content (Join-Path $figDir 'architecture.drawio') $sol.diagram.xml -Encoding utf8
            $sol.diagram = 'saved'
        } else { $sol.status = 'ok, but the architecture diagram did not export (run again)' }
    }
    if ($sol.status -eq 'ok' -and $sol.hasSchema) {
        # the canvas is only drawn while the page is visible
        if ((Invoke-Js 'document.visibilityState') -ne 'visible') { $null = Invoke-Cdp 'Page.bringToFront'; Wait-Ms 500 }
        $er = Invoke-Js 'DV.schema()'
        if ($er.none) {                                  # the site says it has none; often there is no walkthrough either
            $sol | Add-Member noSchema $true
            if (-not (($sol.html -replace '<[^>]+>').Trim())) { $sol.status = $NotOnSite }
        } elseif ($er) {
            $null = Invoke-Cdp 'Emulation.setDeviceMetricsOverride' @{ width = $er.width; height = $er.height; deviceScaleFactor = 1.5; mobile = $false }
            Wait-Ms 1000
            $shot = Invoke-Cdp 'Page.captureScreenshot' @{ format = 'png' }
            $null = Invoke-Cdp 'Emulation.clearDeviceMetricsOverride'
            New-Item -ItemType Directory -Force $figDir | Out-Null
            [IO.File]::WriteAllBytes((Join-Path $figDir 'schema.png'), [Convert]::FromBase64String($shot.data))
            $sol | Add-Member schema $er
            if (@($er.links).Count -ne $er.linkCount) { Write-Host "  only $(@($er.links).Count) of $($er.linkCount) relationships read" -ForegroundColor Yellow }
        } else { $sol.status = 'ok, but the schema diagram did not load (run again)' }
        if ($sol.closedTables) { $sol.status = "ok, but $($sol.closedTables) schema tables did not open (run again)" }
    }
    $rec | Add-Member solution $sol
    Save-Record $rec $json $out
    $sol.status
}

# ---------------------------------------------------------------- run
$env:PYTHONUTF8 = '1'
$failed = 0; $blogFailed = 0
if (-not [Console]::IsInputRedirected) {
    while ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true) }   # keys typed ahead at the menu
    Write-Host "`nPress Enter at any time to stop." -ForegroundColor Cyan
}
# blog articles first: they need no browser, so none is opened when there is nothing else to save
$Blog = @($Url | Where-Object { $_ -like "$BlogPage*" } | Select-Object -Unique); $Url = @($Url | Where-Object { $_ -notin $Blog })
if ($Blog) {
    $more = $Url -or $Difficulty
    try {
        if ($ListOnly) { Show-Blog $Blog }
        else { $r = Save-Blog $Blog; $blogFailed = $r.Failed; Write-Host "Blog: $($r.Total - $r.Failed) of $($r.Total) articles saved as asked." }
    } catch {
        if (-not $script:stop) { throw }
        Write-Host "`nStopped. Articles already saved are kept; run again to continue." -ForegroundColor Yellow
        exit 0
    }
    if (-not $more) {
        if ($menu -and -not [Console]::IsInputRedirected) { $null = Read-Host 'Press Enter to close' }
        exit [int]($blogFailed -gt 0)
    }
}
try {
    if (-not (Test-Port)) {
        if (-not (Test-Path $Browser)) { throw 'Chromium was not found. Install it: winget install Hibbiki.Chromium   (or pass -Browser <path>)' }
        Start-Process $Browser -ArgumentList "--remote-debugging-port=$Port", "--user-data-dir=`"$ProfileDir`"", '--no-first-run', '--no-default-browser-check',
            '--window-size=1600,1000', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows', "$Site/$(if ($SectionKeys) { $SectionKeys[0] } else { ($Url[0] -split '/')[3] })/"
        $script:opened = $true
        $t0 = Get-Date
        while (-not (Test-Port)) { if (((Get-Date) - $t0).TotalSeconds -gt 30) { throw "The browser did not open port $Port." }; Wait-Ms 500 }
    }
    Connect-Page
    $learn = @($Url | Where-Object { $_ -like "$Site/learn/*" -or $_ -like "$Site/projects/*" -or $_ -like "$SheetPage*" }); $Url = @($Url | Where-Object { $_ -notin $learn })
    # one job per list (section and difficulty), and one per section for problems given by address
    $jobs = @($Url | Group-Object { ($_ -split '/')[3] } | ForEach-Object { [pscustomobject]@{ Key = $_.Name; Name = 'by_address'; List = $false; Urls = @($_.Group | Select-Object -Unique); Dir = '' } })
    if ($Difficulty) {
        foreach ($SectionKey in $SectionKeys) {
            $name = $Sections[$SectionKey].Name
            if ($SectionKey -eq 'coding-problems') {
                Open-Page "$Site/coding-problems/" "!!document.querySelector('main')"
                $all = @(Invoke-Js 'DV.codingList()')
                foreach ($level in $Difficulty) {
                    $found = @($all | Where-Object { $_.difficulty -eq $level -and ($_.languages | Where-Object { $_ -in $Language }) } | ForEach-Object { Get-ProblemAddress "$Site/coding-problems/questionDetails/question/$($_.slug)/" })
                    Write-Host "$($found.Count) $level $name found."
                    $jobs += [pscustomobject]@{ Key = $SectionKey; Name = $level; List = $true; Urls = $found; Dir = '' }
                }
                continue
            }
            foreach ($level in $Difficulty) {
                $found = @()
                for ($n = 1; $n -le 20; $n++) {
                    Open-Page "$Site/$SectionKey/?difficulty=$level&page=$n" "DV.links('$SectionKey').length > 0 || /no .*(question|result)/i.test(document.body.innerText)"
                    $new = @(Invoke-Js "DV.links('$SectionKey')" | Where-Object { $_ -and $_ -notin $found })
                    if (-not $new) { break }
                    $found += $new
                    if (-not (Invoke-Js "[...document.querySelectorAll('main button, main a')].some((e) => e.innerText.trim() === '$($n + 1)')")) { break }   # no next page in the pager
                }
                Write-Host "$($found.Count) $level $name problems found."
                $jobs += [pscustomobject]@{ Key = $SectionKey; Name = $level; List = $true; Urls = $found; Dir = '' }
            }
        }
    }
    if ($ListOnly) { foreach ($u in $learn) { $null = Save-Learn $u }; $jobs.Urls; return }
    $total = 0; $script:status = @{}
    foreach ($u in $learn) {
        try { $r = Save-Learn $u; $total += $r.Total; $failed += $r.Failed }
        catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw }; $total++; $failed++; Write-Host "FAILED: ${u}: $_" -ForegroundColor Red }
    }
    foreach ($job in $jobs | Where-Object { $_.Urls }) {
        $job.Dir = Get-ChoiceFolder $job.Key $job.Name
        $runDir = Join-Path $job.Dir $RunStamp
        Write-Host "`n== $($Sections[$job.Key].Name): $($job.Name), $($job.Urls.Count) problem$(if ($job.Urls.Count -ne 1) { 's' })" -ForegroundColor Cyan
        Write-Host "   $runDir"
        $have = @{}
        if ($job.List) { foreach ($f in Get-RunFolders $job.Dir) { Get-ChildItem -LiteralPath $f.FullName -Filter *.md -File | ForEach-Object { $have[$_.BaseName] = $true } } }
        $script:added = 0; $i = 0
        try {
            foreach ($u in $job.Urls) {
                $i++; $total++; Write-Host "[$i/$($job.Urls.Count)] $u"
                $script:fetched = $false
                try {
                    $s = Save-Problem $u $runDir $have; $script:status[$u] = $s
                    if ($s -notin 'ok', $NotOnSite -and -not $QuestionOnly) { $failed++ }
                } catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw }; $failed++; $script:status[$u] = 'failed'; Write-Host "  FAILED: $_" -ForegroundColor Red }
                if ($script:fetched) { Wait-Ms ($DelaySeconds * 1000) }
            }
            if ($job.List) { Write-Complete $job $script:added }
        } finally {                                      # also when stopped
            try { Update-Indexes $job $script:added } catch { Write-Host "The index files were not written: $_" -ForegroundColor Yellow }
        }
    }
    Write-Host "Done: $($total - $failed) of $total saved as asked."
} catch {
    if (-not $script:stop) { throw }
    Write-Host "`nStopped. Problems already saved are kept; run again to continue." -ForegroundColor Yellow
} finally {
    if ($menu -and -not $script:stop -and -not [Console]::IsInputRedirected) { $null = Read-Host 'Press Enter to close' }
    if ($script:opened -and -not $KeepBrowser -and $script:ws.State -eq 'Open') { try { $null = Invoke-Cdp 'Browser.close' } catch {} }
}
if ($failed + $blogFailed) { exit 1 }
