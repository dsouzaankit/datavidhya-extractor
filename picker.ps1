<#
  picker.ps1 - asks what to save (dot-sourced by run.ps1). Same console flow as the DataInterview extractor:
  sections > difficulties > addresses > languages > output root > summary.
  Checklists: arrow keys move, Space ticks, A ticks all/none, Enter confirms, Esc cancels.
  Choices are kept in config.json and come back ticked next time.
  Uses from run.ps1: $Sections, $Languages, $Levels, $DefaultRoot, $ConfigPath, Get-ProblemAddress.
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
    $toggled = $false
    while ($true) {
        Clear-Screen
        Write-Host $Title -ForegroundColor Cyan
        Write-Host "Up/Down move   Space tick   A all/none   Enter confirm   Esc cancel`n" -ForegroundColor DarkGray
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $mark = if ($checked[$keys[$i]]) { '[x]' } else { '[ ]' }
            if ($i -eq $pos) { Write-Host "> $mark $($Items[$keys[$i]])" -ForegroundColor Yellow } else { Write-Host "  $mark $($Items[$keys[$i]])" }
        }
        $picked = @($keys | Where-Object { $checked[$_] })
        $ticked = @($picked | ForEach-Object { & $short $_ }) -join ', '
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

# $Section / $Language: given on the command line, they come up ticked instead of the saved ones.
# Returns Sections (address parts), Difficulties, Languages, OutRoot and Urls (problems pasted by address).
function Read-Choices([string[]]$Section, [string[]]$Language) {
    $saved = Read-Config
    $c = [pscustomobject]@{
        Sections     = @(if ($Section) { $Section } elseif ($saved.Sections) { $saved.Sections } else { 'architecture-design' })
        Difficulties = @(if ($saved.Difficulties) { $saved.Difficulties } else { 'Hard' })
        Languages    = @(if ($Language) { $Language } elseif ($saved.Languages) { $saved.Languages })           # none ticked until chosen once
        OutRoot      = if ($saved.OutRoot) { $saved.OutRoot } else { $DefaultRoot }
    }
    $sectionItems = [ordered]@{}
    foreach ($k in $Sections.Keys) { $sectionItems[$k] = $Sections[$k].Label }
    $sectionItems['url'] = 'By address           (paste one or more problem addresses, any section)'
    $levelItems = [ordered]@{}; foreach ($l in $Levels) { $levelItems[$l] = $l }
    $ticked = $c.Sections
    while ($true) {
        $ticked = @(Select-Checklist 'Which sections?' $sectionItems $ticked)
        $lists = @($ticked | Where-Object { $_ -ne 'url' })
        if ($lists) { $c.Sections = $lists; $c.Difficulties = @(Select-Checklist 'Which difficulties?' $levelItems $c.Difficulties) }
        $urls = @()
        if ($ticked -contains 'url') {
            Write-Host ''
            while (-not $urls) {
                $a = Read-Host 'Problem addresses, separated by commas or spaces'
                if ($null -eq $a) { throw 'No problem address given.' }
                foreach ($x in ($a -split '[,\s]+' | Where-Object { $_ })) {
                    $u = Get-ProblemAddress $x
                    if ($u) { $urls += $u } else { Write-Host "  Skipped, not a problem address: $x" -ForegroundColor Yellow }
                }
                if (-not $urls -and -not (Test-Interactive)) { throw 'No problem address given.' }
            }
        }
        $coding = $lists -contains 'coding-problems' -or ($urls -match '/coding-problems/')
        if ($coding) { $c.Languages = @(Select-Checklist 'Coding Problems: which languages to save?' $Languages $c.Languages) }

        if (Test-Interactive) { Clear-Screen } else { Write-Host '' }
        if (-not $OutDir) {
            Write-Host 'Output root folder?' -ForegroundColor Cyan
            Write-Host "Problems go to <root>\Practice\<section>\<choices>\<run>\`nEnter keeps: $($c.OutRoot)" -ForegroundColor DarkGray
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
        foreach ($u in $urls) { Write-Host "  - $u" }
        if ($coding) { Write-Host "  Coding languages: $(@($c.Languages | ForEach-Object { $Languages[$_] }) -join ', ')" }
        Write-Host "into: $(if ($OutDir) { $OutDir } else { Join-Path $c.OutRoot 'Practice' })`n"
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
