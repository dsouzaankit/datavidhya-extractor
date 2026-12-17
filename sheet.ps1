<#
  sheet.ps1 - saves sub-sections of the Interview Sheet, https://datavidhya.com/interview-questions/ (dot-sourced by run.ps1;
              for -Sheet, the menu, or an address). The sheet is rounds > sub-sections > items: short lessons, and questions
              of Coding Problems, Data Modeling and Architecture Design. Each kind is fetched as everywhere else, and shares its raw record.
  A sub-section's address, here and in config.json: https://datavidhya.com/interview-questions/#<id>, such as #joins.
  Uses from run.ps1: $Sections, $Language, $NotOnSite, Save-Problem, Get-ProblemAddress; from learn.ps1: $LearnData, $TrackLists, $TrackNames, Get-Lesson, Open-Learn.
  Output: <root>\Interview Prep\Interview Sheet\<NN-round>\<NN-sub-section>\<NN-item>.md and index.md; an index.md over all of them.
  Names and order of the sheet: data\learn\plan-interview-sheet.json
#>
$SheetPage = "$Site/interview-questions/"
$script:SheetPlan = $null
$script:SheetKinds = $null                                   # lesson address > article, video, quiz...: the sheet itself only says "lesson"
function Get-SheetSlug([string]$Title) { ($Title.ToLower() -replace '[^a-z0-9]+', '-').Trim('-') }
# The whole sheet, from the list the page carries for its own script. Public, so this needs no browser.
function Get-Sheet {
    if ($script:SheetPlan) { return $script:SheetPlan }
    try { $html = (Invoke-WebRequest $SheetPage -TimeoutSec 60).Content } catch { throw "Could not read the Interview Sheet at ${SheetPage}: $_" }
    $data = -join @(foreach ($m in [regex]::Matches($html, '(?s)self\.__next_f\.push\((\[1,".*?"\])\)</script>')) { ($m.Groups[1].Value | ConvertFrom-Json)[1] })
    # "rounds":[ ... ], up to the bracket that closes it; brackets inside strings do not count
    $m = [regex]::Match($data, '"rounds":(\[(?>"(?:\\.|[^"\\])*"|[^\[\]"]+|(?<o>\[)|(?<-o>\]))*(?(o)(?!))\])')
    $rounds = if ($m.Success) { @($m.Groups[1].Value | ConvertFrom-Json -Depth 50) }
    if (-not $rounds.patterns.items) { throw "No sub-sections found at $SheetPage; the site may have changed." }
    $rn = 0
    $parts = @(foreach ($r in $rounds) {
        $rn++; $pn = 0
        foreach ($p in $r.patterns) {
            $pn++; $n = 0
            [pscustomobject]@{
                id = $p.id; title = $p.title; why = $p.why; round = $r.title; roundId = $r.id; url = "$SheetPage#$($p.id)"
                dir = '{0:d2}-{1}/{2:d2}-{3}' -f $rn, (Get-SheetSlug $r.title), $pn, (Get-SheetSlug $p.title)
                items = @(foreach ($i in $p.items) {
                    $n++
                    $url = "$Site$($i.href)"; $segments = @($i.href.Trim('/') -split '/'); $section = ''; $record = ''
                    if ($i.kind -eq 'lesson') {              # learn/<course>/<module>/<lesson>: the record Learn uses
                        if ($segments[0] -eq 'learn' -and $segments.Count -ge 4) { $section = 'lesson'; $record = "$($segments[1])/$(@($segments | Select-Object -Skip 2) -join '--').json" }
                    } elseif (($a = Get-ProblemAddress $url) -and $Sections.Contains(($a -split '/')[3])) {
                        $url = $a; $section = ($a -split '/')[3]; $record = Join-Path $Sections[$section].Data "$(($a.TrimEnd('/') -split '/')[-1]).json"
                    }
                    [pscustomobject]@{ title = $i.title; section = $section; kind = $i.kind; path = $i.href; url = $url; record = $record
                        difficulty = "$($i.difficulty)".ToLower(); companies = @($i.companies); file = '{0:d2}-{1}.md' -f $n, $segments[-1] }
                })
            }
        }
    })
    $script:SheetPlan = [pscustomobject]@{ title = 'DE Interview Sheet'; url = $SheetPage; parts = $parts }
    $script:SheetPlan
}
function Get-SheetCounts($Part) {                            # "15 coding, 1 lesson"
    $names = [ordered]@{ 'coding-problems' = 'coding'; 'data-modeling' = 'data modeling'; 'architecture-design' = 'architecture'; 'lesson' = 'lesson'; '' = 'other' }
    @(foreach ($k in $names.Keys) {
        $c = @($Part.items | Where-Object { $_.section -eq $k }).Count
        if ($c) { "$c $($names[$k])$(if ($k -eq 'lesson' -and $c -gt 1) { 's' })" }
    }) -join ', '
}
# Address > name, for the menu
function Get-SheetNames {
    $names = [ordered]@{}
    foreach ($p in (Get-Sheet).parts) { $names[$p.url] = "$($p.round -replace ' Round$'): $($p.title)  ($(Get-SheetCounts $p))" }
    $names
}
# Whether any of these addresses is a sub-section with coding problems (then the languages matter)
function Test-SheetCoding([string[]]$Addresses) {
    if (-not ($Addresses -like "$SheetPage#*")) { return $false }
    [bool]@((Get-Sheet).parts | Where-Object { $_.url -in $Addresses -and $_.items.section -contains 'coding-problems' })
}
# Sub-section addresses for what -Sheet names: All, numbers from the list, a sub-section's or round's id, or words from the name
function Resolve-Sheet([string[]]$Names) {
    $parts = @((Get-Sheet).parts)
    $chosen = @(foreach ($n in $Names) {
        if ($n -eq 'All') { $parts.url; continue }
        if ($n -match '^\d+$') {
            if ([int]$n -lt 1 -or [int]$n -gt $parts.Count) { throw "No sub-section number ${n}: the list has 1 to $($parts.Count)." }
            $parts[[int]$n - 1].url; continue
        }
        $hit = @($parts | Where-Object { $_.id -eq $n -or $_.url -eq $n })
        if (-not $hit) { $hit = @($parts | Where-Object { $_.roundId -eq $n -or $_.round -eq $n }) }
        if (-not $hit) { $hit = @($parts | Where-Object { $_.title.Contains($n, 'OrdinalIgnoreCase') }) }
        if (-not $hit) { throw "No sub-section matches '$n'. To see them: run.ps1 -Sheet All -ListOnly" }
        $hit.url
    })
    @($parts.url | Where-Object { $_ -in $chosen })          # each once, in the site's order
}
function Show-Sheet([string[]]$Addresses, [switch]$Items) {
    $n = 0; $names = Get-SheetNames
    foreach ($p in (Get-Sheet).parts) {
        $n++
        if ($p.url -notin $Addresses) { continue }
        Write-Host ('{0,3}  {1,-19} {2}' -f $n, $p.id, $names[$p.url])
        if ($Items) { foreach ($i in $p.items) { Write-Host ('       {0,-19} {1,-7} {2}' -f $(if ($i.section) { $i.section } else { $i.kind }), $i.difficulty, $i.title) -ForegroundColor DarkGray } }
    }
}

# ---------------------------------------------------------------- saving
function Get-SheetStatus($Item) {                            # of the raw record; nothing when there is none
    $f = if ($Item.section -eq 'lesson') { Join-Path $LearnData $Item.record } else { $Item.record }
    if (-not $Item.section -or -not (Test-Path -LiteralPath $f)) { return }
    $r = Get-Content -LiteralPath $f -Raw | ConvertFrom-Json -Depth 50
    if ($r.status) { $r.status } else { $r.solution.status }
}
function Invoke-SheetBuilder([string]$PlanFile, [string]$Out, [string]$Id, [string[]]$More) {
    $r = & $Python (Join-Path $PSScriptRoot 'build_sheet.py') $PlanFile --data $LearnData --out $Out --part $Id --languages ($Language -join ',') @More
    if ($LASTEXITCODE) { throw 'build_sheet.py failed.' }
    $r
}
# What kind of page each lesson is, from the lesson list of its course
function Add-LessonKinds($Items) {
    if ($null -eq $script:SheetKinds) { $script:SheetKinds = @{} }
    foreach ($i in $Items | Where-Object { $_.section -eq 'lesson' }) {
        $course = ($i.path.Trim('/') -split '/')[1]
        if (-not $script:SheetKinds.ContainsKey($course)) {
            $kinds = @{}; $script:SheetKinds[$course] = $kinds
            Open-Learn "$Site/learn/$course/"
            $c = Invoke-Js "DVL.course('$course')"
            foreach ($m in $c.modules) { foreach ($l in $m.lessons) { $kinds[$l.path.TrimEnd('/')] = @{ kind = $l.kind; course = $c.title; module = $m.title } } }
        }
        $k = $script:SheetKinds[$course][$i.path.TrimEnd('/')]
        $i.kind = if ($k.kind) { $k.kind } else { 'article' }
        $i | Add-Member course "$($k.course)" -Force
        $i | Add-Member module "$($k.module)" -Force
    }
}
# Fetches one item into its raw record. Returns its status.
function Get-SheetItem($Item, [string]$Had) {
    if ($Item.section -ne 'lesson') { return Save-Problem $Item.url '' @{} }                # no folder: only the raw record
    $record = Join-Path $LearnData $Item.record
    $rec = Get-Lesson $Item $record
    $status = if ($rec.kind -eq 'coding') { $rec.solution.status } else { $rec.status }
    if ($rec.odd) { Write-Host "  check: $($rec.odd -join '; ')" -ForegroundColor DarkYellow }
    if ($status -eq 'ok' -or $Had -ne 'ok') {
        New-Item -ItemType Directory -Force (Split-Path $record) | Out-Null
        $rec | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $record -Encoding utf8
    }
    $status
}
# A count that stays on one line while nothing else is printed (reading and writing many files can be slow); '' clears it
function Show-Step([string]$Text) {
    if ([Console]::IsOutputRedirected) { return }
    Write-Host "`r$($Text.PadRight(60))$(if (-not $Text) { "`r" })" -NoNewline -ForegroundColor DarkGray
}
# Saves one sub-section. Returns @{ Total; Failed }
function Save-SheetPart([string]$Address) {
    $plan = Get-Sheet
    $part = $plan.parts | Where-Object { $_.url -eq $Address }
    if (-not $part) { throw "The Interview Sheet has no sub-section '$(($Address -split '#')[-1])'. To see them: run.ps1 -Sheet All -ListOnly" }
    $all = @($part.items)
    $out = if ($OutDir) { $OutDir } else { Join-Path $OutRoot 'Interview Prep' 'Interview Sheet' }
    Write-Host "`n== $($part.round): $($part.title): $(Get-SheetCounts $part)" -ForegroundColor Cyan
    Write-Host "   $(Join-Path $out $part.dir)"
    if ($ListOnly) { Show-Sheet $Address -Items; return @{ Total = $all.Count; Failed = 0 } }
    New-Item -ItemType Directory -Force $LearnData | Out-Null
    Add-LessonKinds $all
    $planFile = Join-Path $LearnData 'plan-interview-sheet.json'
    $plan | ConvertTo-Json -Depth 20 | Set-Content $planFile -Encoding utf8
    $bad = 0; $n = 0; $before = 0
    try {
        foreach ($i in $all) {
            $n++
            if (-not $i.section) { $bad++; Show-Step ''; Write-Host "[$n/$($all.Count)] $($i.title)`n  not saved: this script does not know this kind of page ($($i.kind), $($i.url))" -ForegroundColor Yellow; continue }
            Show-Step "  looking for earlier copies: $n of $($all.Count)"
            $had = Get-SheetStatus $i
            if ($had -in 'ok', $NotOnSite -and -not $Refresh) { $before++; continue }
            Show-Step ''
            Write-Host "[$n/$($all.Count)] $($i.kind): $($i.title)"
            try {
                $status = Get-SheetItem $i $had
                if ($status -notin 'ok', $NotOnSite) {
                    if (-not ($QuestionOnly -and $i.section -ne 'lesson')) { $bad++ }
                    Write-Host "  $status$(if ($had -in 'ok', $NotOnSite) { '; kept the earlier copy' })" -ForegroundColor Yellow
                }
                $null = Invoke-SheetBuilder $planFile $out $part.id @('--item', $i.file, '--rewrite')
            } catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw }; $bad++; Write-Host "  FAILED: $_" -ForegroundColor Red }
            Wait-Ms ($DelaySeconds * 1000)
        }
        Show-Step ''
        if ($before) { Write-Host "$before of $($all.Count) were fetched before; written from their raw records where missing." }
    } finally {                                              # also when stopped: what was fetched before, and the indexes
        Show-Step ''
        try { Write-Host "Index: $(Invoke-SheetBuilder $planFile $out $part.id)" } catch { Write-Host "The index was not written: $_" -ForegroundColor Yellow }
    }
    @{ Total = $all.Count; Failed = $bad }
}
