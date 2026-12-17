<#
  picker.ps1 - asks what to save (dot-sourced by run.ps1). Same console flow as the DataInterview extractor:
  sections > difficulties > Learn tracks and projects > addresses > languages > output root > summary.
  Checklists: arrow keys move, Space ticks, A ticks all/none, Enter confirms, Esc cancels.
  Choices are kept in config.json and come back ticked next time.
  Uses from run.ps1: $Sections, $Languages, $Levels, $DefaultRoot, $ConfigPath, Get-ProblemAddress; from learn.ps1: $TrackLists, Get-Tracks, Get-TrackListKey; from sheet.ps1: $SheetPage, Test-SheetCoding; from blog.ps1: $BlogPage.
#>
function Test-Interactive { try { -not [Console]::IsInputRedirected } catch { $false } }
function Clear-Screen { try { Clear-Host } catch { Write-Host '' } }
function Read-Config { if (Test-Path $ConfigPath) { try { Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {} } }

# Multi-select checklist (from the DataInterview config.ps1). Returns the ticked keys.
function Select-Checklist([string]$Title, [Collections.Specialized.OrderedDictionary]$Items, [string[]]$Selected) {
    $keys = @($Items.Keys)
    $checked = @{}
    foreach ($k in $keys) { $checked[$k] = ($Selected -contains $k) }
    $pos = [Math]::Max(0, [Array]::IndexOf($keys, ($keys | Where-Object { $checked[$_] } | Select-Object -First 1)))
    if (-not (Test-Interactive)) {
        Write-Host "`n$Title" -ForegroundColor Cyan
        for ($i = 0; $i -lt $keys.Count; $i++) { Write-Host ('  {0,2}. [{1}] {2}' -f ($i + 1), $(if ($checked[$keys[$i]]) { 'x' } else { ' ' }), $Items[$keys[$i]]) }
        $nums = @("$(Read-Host 'Numbers separated by commas (Enter keeps the ticked ones)')" -split '[,\s]+' | Where-Object { $_ -match '^\d+$' -and [int]$_ -ge 1 -and [int]$_ -le $keys.Count })
        $picked = if ($nums) { @($nums | ForEach-Object { $keys[[int]$_ - 1] }) } else { @($keys | Where-Object { $checked[$_] }) }
        if (-not $picked) { throw "Nothing chosen for: $Title" }
        return $picked
    }
    $short = { param($k) ($Items[$k] -split '\s{2,}|\(')[0].Trim() }
    $toggled = $false; $top = 0
    while ($true) {
        Clear-Screen
        Write-Host $Title -ForegroundColor Cyan
        Write-Host "Up/Down move   Space tick   A all/none   Enter confirm   Esc cancel`n" -ForegroundColor DarkGray
        # a list longer than the window scrolls with the highlighted line
        $rows = try { [Math]::Max(5, [Console]::WindowHeight - 13) } catch { $keys.Count }
        $top = [Math]::Max(0, [Math]::Min([Math]::Max([Math]::Min($top, $pos), $pos - $rows + 1), $keys.Count - $rows))
        $end = [Math]::Min($keys.Count, $top + $rows)
        if ($rows -lt $keys.Count) { Write-Host $(if ($top) { "  ... $top more above" } else { '' }) -ForegroundColor DarkGray }
        for ($i = $top; $i -lt $end; $i++) {
            $mark = if ($checked[$keys[$i]]) { '[x]' } else { '[ ]' }
            if ($i -eq $pos) { Write-Host "> $mark $($Items[$keys[$i]])" -ForegroundColor Yellow } else { Write-Host "  $mark $($Items[$keys[$i]])" }
        }
        if ($rows -lt $keys.Count) { Write-Host $(if ($end -lt $keys.Count) { "  ... $($keys.Count - $end) more below" } else { '' }) -ForegroundColor DarkGray }
        $picked = @($keys | Where-Object { $checked[$_] })
        $ticked = @($picked | ForEach-Object { & $short $_ }) -join ', '
        if ($ticked.Length -gt 200) { $ticked = "$($picked.Count) of $($keys.Count)" }
        Write-Host "`nTicked: $(if ($ticked) { $ticked } else { '(none)' })" -ForegroundColor Green
        switch ([Console]::ReadKey($true).Key) {
            'UpArrow'   { $pos = ($pos - 1 + $keys.Count) % $keys.Count }
            'DownArrow' { $pos = ($pos + 1) % $keys.Count }
            'Home'      { $pos = 0 }
            'End'       { $pos = $keys.Count - 1 }
            'Spacebar'  { $checked[$keys[$pos]] = -not $checked[$keys[$pos]]; $toggled = $true }
            'A'         { $all = $picked.Count -eq $keys.Count; foreach ($k in $keys) { $checked[$k] = -not $all }; $toggled = $true }
            'Escape'    { throw 'Cancelled.' }
            'Enter' {
                $here = $keys[$pos]
                if (-not $picked) { return @($here) }                    # nothing ticked: take the highlighted one
                if ($toggled -or $checked[$here]) { return $picked }
                # moved to an item without ticking it: Enter alone would keep the old ticks, so ask
                $name = & $short $here
                Write-Host "`n'$name' is highlighted but not ticked." -ForegroundColor Yellow
                Write-Host "  Enter = only $name    A = add $name    K = keep ticked ($ticked)    Esc = back" -ForegroundColor Yellow
                switch ([Console]::ReadKey($true).Key) {
                    'Enter' { return @($here) }
                    'A'     { $checked[$here] = $true; return @($keys | Where-Object { $checked[$_] }) }
                    'K'     { return $picked }
                }
            }
        }
    }
}

# Asks which tracks, projects, Interview Sheet sub-sections or blog articles of a list to save. Returns their addresses.
function Select-Tracks([string]$Key, [string[]]$Selected) {
    Select-Checklist "$(if ($Key -like '*-tracks') { 'Learn: ' })Which $($TrackLists[$Key].Name.ToLower())?" (Get-Tracks $Key) $Selected
}
# $Section / $Language: given on the command line, they come up ticked instead of the saved ones.
# Returns Sections (address parts), Difficulties, Languages, OutRoot and Urls (Learn tracks ticked, and what was pasted by address).
# Learn: the track lists ticked ('projects' is one); Tracks: the tracks or projects ticked in each.
function Read-Choices([string[]]$Section, [string[]]$Language) {
    $saved = Read-Config
    $c = [pscustomobject]@{
        Sections     = @(if ($Section) { $Section } elseif ($saved.Sections) { $saved.Sections } elseif (-not $saved.Learn) { 'architecture-design' })
        Learn        = @(if (-not $Section -and $saved.Learn) { $saved.Learn })
        Tracks       = [ordered]@{}
        Difficulties = @(if ($saved.Difficulties) { $saved.Difficulties } else { 'Hard' })
        Languages    = @(if ($Language) { $Language } elseif ($saved.Languages) { $saved.Languages })           # none ticked until chosen once
        OutRoot      = if ($saved.OutRoot) { $saved.OutRoot } else { $DefaultRoot }
    }
    foreach ($k in $TrackLists.Keys) { $c.Tracks[$k] = @($saved.Tracks.$k | Where-Object { $_ }) }
    $sectionItems = [ordered]@{}
    foreach ($k in $Sections.Keys) { $sectionItems[$k] = $Sections[$k].Label }
    foreach ($k in $TrackLists.Keys) { $sectionItems[$k] = $TrackLists[$k].Label }
    $sectionItems['url'] = 'By address           (paste problem addresses, or a Learn track, course or project, or a blog article)'
    $levelItems = [ordered]@{}; foreach ($l in $Levels) { $levelItems[$l] = $l }
    $ticked = @($c.Sections) + @($c.Learn)
    while ($true) {
        $ticked = @(Select-Checklist 'Which sections?' $sectionItems $ticked)
        $lists = @($ticked | Where-Object { $Sections.Contains($_) })
        $learn = @($ticked | Where-Object { $TrackLists.Contains($_) })
        if ($lists -or $learn) { $c.Sections = $lists; $c.Learn = $learn }     # addresses only: the saved choices stay
        if ($lists) { $c.Difficulties = @(Select-Checklist 'Which difficulties?' $levelItems $c.Difficulties) }
        $urls = @()
        foreach ($k in $learn) { $c.Tracks[$k] = @(Select-Tracks $k $c.Tracks[$k]); $urls += $c.Tracks[$k] }
        if ($ticked -contains 'url') {
            Write-Host ''
            $pasted = @()
            while (-not $pasted) {
                $a = Read-Host 'Problem, track, course, project, Interview Sheet or blog addresses, separated by commas or spaces'
                if ($null -eq $a) { throw 'No problem address given.' }
                foreach ($x in ($a -split '[,\s]+' | Where-Object { $_ })) {
                    $k = Get-TrackListKey $x
                    $u = if ($k) { Select-Tracks $k $c.Tracks[$k] } else { Get-ProblemAddress $x }   # a page of tracks: ask which
                    if ($u) { $pasted += $u } else { Write-Host "  Skipped, not an address this script can save: $x" -ForegroundColor Yellow }
                }
                if (-not $pasted -and -not (Test-Interactive)) { throw 'No problem address given.' }
            }
            $urls = @($urls + $pasted | Select-Object -Unique)
        }
        $coding = $lists -contains 'coding-problems' -or ($urls -match '/coding-problems/') -or (Test-SheetCoding $urls)
        if ($coding) { $c.Languages = @(Select-Checklist 'Coding problems: which languages to save?' $Languages $c.Languages) }

        if (Test-Interactive) { Clear-Screen } else { Write-Host '' }
        if (-not $OutDir) {
            Write-Host 'Output root folder?' -ForegroundColor Cyan
            Write-Host "Problems go to <root>\Practice\<section>\<choices>\<run>\, projects to <root>\Practice\Projects\, Learn pages to <root>\Learn\,`nthe Interview Sheet to <root>\Interview Prep\Interview Sheet\, blog articles to <root>\Blog\`nEnter keeps: $($c.OutRoot)" -ForegroundColor DarkGray
            while ($true) {
                $a = "$(Read-Host 'Folder')".Trim().Trim('"')
                if (-not $a) { break }
                $a = [Environment]::ExpandEnvironmentVariables($a)
                if (-not [IO.Path]::IsPathFullyQualified($a)) { Write-Host '  Type a full path, such as D:\Study.' -ForegroundColor Yellow; continue }
                if (Test-Path -LiteralPath $a -PathType Leaf) { Write-Host '  That is a file, not a folder.' -ForegroundColor Yellow; continue }
                $c.OutRoot = [IO.Path]::GetFullPath($a); break
            }
        }

        if (Test-Interactive) { Clear-Screen }
        Write-Host 'Will save:' -ForegroundColor Cyan
        foreach ($s in $lists) { Write-Host "  - $($Sections[$s].Name): $($c.Difficulties -join ', ')" }
        $articles = @($urls -like "$BlogPage*")
        if ($articles) { Write-Host "  - Blog: $($articles.Count) article$(if ($articles.Count -ne 1) { 's' })" }
        foreach ($u in $urls | Where-Object { $_ -notin $articles }) { Write-Host "  - $(if ($u -like "$SheetPage#*") { "Interview Sheet, $((Get-Tracks 'interview-sheet')[$u] ?? $u)" } else { $u })" }
        if ($coding) { Write-Host "  Coding languages: $(@($c.Languages | ForEach-Object { $Languages[$_] }) -join ', ')" }
        Write-Host "into: $(if ($OutDir) { $OutDir } else { @(if ($lists -or ($urls -notlike '*/learn/*' -notlike "$SheetPage*" -notlike "$BlogPage*")) { Join-Path $c.OutRoot 'Practice' }; if ($urls -like '*/learn/*') { Join-Path $c.OutRoot 'Learn' }; if ($urls -like "$SheetPage*") { Join-Path $c.OutRoot 'Interview Prep' 'Interview Sheet' }; if ($articles) { Join-Path $c.OutRoot 'Blog' }) -join ' and ' })`n"
        if (Test-Interactive) {
            Write-Host 'Enter = start    B = go back and change    Esc = cancel' -ForegroundColor Yellow
            do { $key = [Console]::ReadKey($true).Key } until ($key -in 'Enter', 'B', 'Escape')
            if ($key -eq 'Escape') { throw 'Cancelled.' }
            if ($key -eq 'B') { continue }
        }
        $c | ConvertTo-Json | Set-Content $ConfigPath -Encoding utf8
        if (-not $lists) { $c.Sections = @() }                           # addresses only: no list to read
        $c | Add-Member Urls $urls
        return $c
    }
}
