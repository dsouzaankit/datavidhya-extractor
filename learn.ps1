<#
  learn.ps1 - saves Learn pages: a career track, or one course or project (dot-sourced by run.ps1, for -Url or "By address"),
              and the hands-on projects of https://datavidhya.com/projects/ (for -Project, the menu, or an address).
  Uses from run.ps1: $Site, $DataDir, $OutRoot, $OutDir, $Python, $Refresh, $QuestionOnly, $ListOnly, $DelaySeconds,
                     Open-Page, Invoke-Js, Wait-Ms, Wait-SignIn, Get-CodingProblem.
  Skill tracks go to <root>\Learn\Skill Tracks\<track>\ in the same way.
  Output: <root>\Learn\Career Tracks\<track>\<NN-course>\<NN-module>\<NN-lesson>.md, and index.md
          one course or project: <root>\Learn\Courses\<course>\, <root>\Learn\Projects\<project>\
          a hands-on project: <root>\Practice\Projects\<project>\<NN-lesson>.md, index.md with the overview, and architecture.<png|jpg>.
          Its page is only an overview; the lessons are those of a Learn project, which several hands-on projects may share.
  Raw records: data\learn\<course>\<module>--<lesson>.json, shared by every track that holds the course.
#>
$LearnData = Join-Path $DataDir 'learn'
$LearnTools = Get-Content (Join-Path $PSScriptRoot 'learn_tools.js') -Raw -Encoding UTF8
# The site's lists of tracks and of hands-on projects: key in the menu and config.json > page and folder
$TrackLists = [ordered]@{
    'career-tracks' = @{ Name = 'Career Tracks'; Page = "$Site/learn/tracks/"; Label = 'Learn: Career Tracks (whole tracks for a role, such as Data Engineer)' }
    'skill-tracks'  = @{ Name = 'Skill Tracks'; Page = "$Site/learn/tracks/skills/"; Label = 'Learn: Skill Tracks  (shorter tracks for one skill, such as SQL Mastery)' }
    'projects'      = @{ Name = 'Projects'; Page = "$Site/projects/"; Label = 'Projects             (hands-on projects: overview, architecture diagram, every lesson)' }
    'interview-sheet' = @{ Name = 'Interview Sheet sub-sections'; Page = "$Site/interview-questions/"; Label = 'Interview Sheet      (most asked interview questions and short lessons, by round and pattern)' }
    'blog'          = @{ Name = 'Blog articles'; Page = "$Site/blog/"; Label = 'Blog                 (articles of datavidhya.com/blog, with their pictures; no sign-in needed)' }
}
$TrackNames = @{}
$FetchedNow = @{}                                            # lesson records fetched by this run: projects share some
# The tracks or projects on one of those pages: address > name. The page is public, so this needs no browser.
function Get-Tracks([string]$Key) {
    if ($TrackNames[$Key]) { return $TrackNames[$Key] }
    if ($Key -eq 'interview-sheet') { $TrackNames[$Key] = Get-SheetNames; return $TrackNames[$Key] }   # sheet.ps1
    if ($Key -eq 'blog') { $TrackNames[$Key] = Get-BlogNames; return $TrackNames[$Key] }               # blog.ps1
    $page = $TrackLists[$Key].Page
    try { $html = (Invoke-WebRequest $page -TimeoutSec 60).Content } catch { throw "Could not read the list of tracks at ${page}: $_" }
    $found = [ordered]@{}
    foreach ($m in [regex]::Matches($html, '(?s)<script[^>]*application/ld\+json[^>]*>(.*?)</script>')) {
        $j = $m.Groups[1].Value | ConvertFrom-Json -Depth 50
        foreach ($i in @($j.'@graph' ?? $j | Where-Object { $_.'@type' -eq 'ItemList' }).itemListElement) {
            $a = Get-LearnAddress $i.url
            if ($a) { $found[$a] = $i.name -replace '\s+(Career|Skill) track$' }
        }
    }
    if (-not $found.Count) { throw "Nothing found at $page; the site may have changed. Paste the address of the track or project instead (By address)." }
    if ($Key -eq 'projects') {                               # difficulty and number of lessons, from the cards
        foreach ($m in [regex]::Matches($html, '(?s)<a\b[^>]*href="/projects/([a-z0-9-]+)/"[^>]*>(.*?)</a>')) {
            $a = "$Site/projects/$($m.Groups[1].Value)/"; $card = $m.Groups[2].Value
            $facts = @(if ($card -match '>(Easy|Medium|Hard)</span>') { $Matches[1] }; if ($card -match '\d+ of (\d+) tasks') { "$($Matches[1]) lessons" })
            if ($facts -and $found.Contains($a) -and $found[$a] -notmatch '  \(') { $found[$a] += "  ($($facts -join ', '))" }
        }
    }
    $TrackNames[$Key] = $found
    $found
}
# Project addresses for what -Project names: All, numbers from the list, or words found in the name or address
function Resolve-Projects([string[]]$Names) {
    $all = Get-Tracks 'projects'; $keys = @($all.Keys)
    $chosen = @(foreach ($n in $Names) {
        if ($n -eq 'All') { $keys }
        elseif ($n -match '^\d+$') { if ([int]$n -lt 1 -or [int]$n -gt $keys.Count) { throw "No project number ${n}: the list has 1 to $($keys.Count)." }; $keys[[int]$n - 1] }
        else {
            $word = if ($a = Get-LearnAddress $n) { $a } else { $n }
            $hit = @($keys | Where-Object { $_.Contains($word, 'OrdinalIgnoreCase') -or $all[$_].Contains($word, 'OrdinalIgnoreCase') })
            if (-not $hit) { throw "No project matches '$n'. To see them: run.ps1 -Project All -ListOnly" }
            $hit
        }
    })
    @($keys | Where-Object { $_ -in $chosen })               # each once, in the site's order
}
function Show-Projects([string[]]$Addresses) {
    $all = Get-Tracks 'projects'; $n = 0
    foreach ($a in $all.Keys) { $n++; if ($a -in $Addresses) { Write-Host ('{0,3}  {1}' -f $n, $all[$a]); Write-Host "     $a" -ForegroundColor DarkGray } }
}
# 'career-tracks', 'skill-tracks', 'projects', 'interview-sheet' or 'blog' when the address is one of those pages
function Get-TrackListKey([string]$Address) {
    if ($Address -match '/interview-questions/?#[a-z0-9-]+$') { return }                       # one sub-section of the sheet
    $TrackLists.Keys | Where-Object { ($Address -replace '[?#].*$').TrimEnd('/') -eq $TrackLists[$_].Page.TrimEnd('/') }
}
# The track, course, project, Interview Sheet sub-section or blog article address, or nothing when it is not one
function Get-LearnAddress([string]$Address) {
    if ($a = Get-BlogAddress $Address) { return $a }         # blog.ps1
    if ($Address -match '^https://datavidhya\.com/interview-questions/?#([a-z0-9-]+)$') { return "$Site/interview-questions/#$($Matches[1])" }
    if ($Address -match '^https://datavidhya\.com/projects/([a-z0-9-]+)/?([?#].*)?$') { return "$Site/projects/$($Matches[1])/" }
    if ($Address -match '^https://datavidhya\.com/learn/(tracks/[a-z0-9-]+|projects/[a-z0-9-]+|[a-z0-9-]+)/?([?#].*)?$' -and $Matches[1] -notin 'tracks', 'projects', 'tracks/skills') { "$Site/learn/$($Matches[1])/" }
}
function Open-Learn([string]$Address) {
    Open-Page $Address "!!document.querySelector('main')"
    $null = Invoke-Js $LearnTools
}
# Reads the list of courses, modules and lessons, and names every file
function Get-LearnPlan([string]$Address) {
    Open-Learn $Address
    $overview = $null; $title = ''
    if ($Address -like "$Site/projects/*") {                 # a hands-on project: its page names the Learn project that holds the lessons
        $overview = Invoke-Js "DVL.project('$($Address.Substring($Site.Length))')"
        if (-not $overview.path) { throw 'The project page links to no lessons; the site may have changed.' }
        $path = $overview.path; $title = $overview.title
    } else { $path = $Address.Substring("$Site/learn/".Length).TrimEnd('/') }
    $isTrack = $path -like 'tracks/*'
    $courses = @($path)
    if ($isTrack) {
        $t = Invoke-Js "DVL.steps('/learn/$path/')"
        $title = $t.title; $courses = @($t.courses)
        $isSkill = if ($title -match '(Career|Skill) Track$') { $Matches[1] -eq 'Skill' } else { (Get-Tracks 'skill-tracks').Contains($Address) }
        if ($t.soon) { Write-Host "`nComing soon on the site, not saved: $($t.soon -join ', ')" -ForegroundColor Yellow }
        if (-not $courses) { throw 'The track lists no courses; the site may have changed.' }
    }
    $n = 0
    $list = @(foreach ($c in $courses) {
        $n++; $mn = 0
        $x = Invoke-Js "DVL.course('$c')"
        if ($x.error -or -not $x.modules) { throw "${c}: $($x.error ?? 'no lessons found')" }
        $dir = if ($isTrack) { '{0:d2}-{1}/' -f $n, ($c -split '/')[-1] } else { '' }
        foreach ($m in $x.modules) {
            $mn++; $ln = 0
            $mdir = if ($c -like 'projects/*') { '' } else { '{0:d2}-{1}/' -f $mn, ($m.title.ToLower() -replace '[^a-z0-9]+', '-').Trim('-') }
            foreach ($l in $m.lessons) {
                $ln++
                $rest = @($l.path.Trim('/') -split '/' | Select-Object -Skip (1 + @($c -split '/').Count))     # module, lesson(, lab | exercise)
                $name = if ($rest.Count -gt 1) { @($rest | Select-Object -Skip 1) -join '-' } else { $rest[0] }
                $l | Add-Member file ('{0}{1}{2:d2}-{3}.md' -f $dir, $mdir, $ln, $name)
                $l | Add-Member record "$($c -replace '/', '--')/$($rest -join '--').json"
            }
        }
        $x | Add-Member path $c -PassThru
    })
    if (-not $title) { $title = $list[0].title }
    $leaf = ($Address.TrimEnd('/') -split '/')[-1]
    $out = if ($OutDir) { Join-Path $OutDir $leaf } elseif ($overview) { Join-Path $OutRoot 'Practice' 'Projects' $leaf } else { Join-Path $OutRoot 'Learn' $(if ($isTrack) { if ($isSkill) { 'Skill Tracks' } else { 'Career Tracks' } } elseif ($path -like 'projects/*') { 'Projects' } else { 'Courses' }) $leaf }
    [pscustomobject]@{ title = $title; url = $Address; out = $out; overview = $overview; courses = $list }
}
# The architecture diagram of a hands-on project, as architecture.<type> beside its index. It lies on another public
# server that the page's own scripts may not read, so it is fetched here, without the browser.
function Save-Architecture($Plan) {
    $o = $Plan.overview; $o | Add-Member file ''
    if (-not $o.image) { return }
    $ext = [IO.Path]::GetExtension(([Uri]$o.image).AbsolutePath).ToLower()
    if ($ext -notin '.png', '.jpg', '.jpeg', '.webp', '.svg', '.gif') { $ext = '.png' }
    $file = Join-Path $Plan.out "architecture$ext"
    if ($Refresh -or -not (Test-Path -LiteralPath $file)) {
        try {
            $r = Invoke-WebRequest $o.image -TimeoutSec 60
            if ("$($r.Headers.'Content-Type')" -match 'text/|json|xml;|application/xml') { throw 'not an image' }
            New-Item -ItemType Directory -Force $Plan.out | Out-Null
            [IO.File]::WriteAllBytes($file, $r.RawContentStream.ToArray())
        } catch { Write-Host "  architecture diagram not saved: $_" -ForegroundColor Yellow }
    }
    if (Test-Path -LiteralPath $file) { $o.file = "architecture$ext" }
}
function Invoke-LearnBuilder([string]$PlanFile, [string]$Out, [string[]]$More) {
    $r = & $Python (Join-Path $PSScriptRoot 'build_learn.py') $PlanFile --data $LearnData --out $Out @More
    if ($LASTEXITCODE) { throw 'build_learn.py failed.' }
    $r
}
# Fetches the pictures of a record, or of its lab part, into <record>\ and notes their file names
function Save-LearnImages($Part, [string]$Folder, [string]$Prefix) {
    $files = @(); $k = 0
    foreach ($u in $Part.images) {
        $k++
        $r = Invoke-Js "DVL.image($(ConvertTo-Json $u))"
        if ($r.error) {
            Write-Host "  picture not saved: $($u.Substring(0, [Math]::Min(100, $u.Length))) ($($r.error))" -ForegroundColor Yellow
            $files += $(if ($u -like 'http*') { $u } else { 'missing' })
            continue
        }
        $ext = if ($r.type -like '*svg*') { 'svg' } elseif ($r.type -like '*jpeg*') { 'jpg' } else { ($r.type -split '/')[-1] -replace '[^a-z0-9]' }
        New-Item -ItemType Directory -Force $Folder | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $Folder "$Prefix$k.$ext"), [Convert]::FromBase64String($r.data))
        $files += "$Prefix$k.$ext"
    }
    $Part | Add-Member files $files -Force
    $Part.images = @($Part.images | ForEach-Object { if ($_ -like 'data:*') { 'drawn on the page' } else { $_ } })
}
function Get-Lesson($Lesson, [string]$Record) {
    if ($Lesson.kind -eq 'practice') {                       # a Coding Problems problem inside a course
        return Get-CodingProblem @($Lesson.path.Trim('/') -split '/' | Where-Object { $_ -ne 'question' })[-1]
    }
    for ($try = 1; $try -le 3; $try++) {
        Open-Learn "$Site$($Lesson.path)"
        $rec = Invoke-Js "DVL.lesson('$($Lesson.kind)')"
        if ($rec.status -ne 'signed-out' -or $QuestionOnly) { break }
        if ($try -lt 3) { Wait-SignIn 'DV.noSession()' }
    }
    $rec | Add-Member url "$Site$($Lesson.path)"
    $rec | Add-Member savedAt (Get-Date -Format 'yyyy-MM-dd')
    $folder = $Record -replace '\.json$'
    if ($rec.images) { Save-LearnImages $rec $folder 'image-' }
    if ($rec.lab.images) { Save-LearnImages $rec.lab $folder 'lab-' }
    $rec
}
# Saves one address. Returns @{ Total; Failed }
function Save-Learn([string]$Address) {
    if ($Address -like "$Site/interview-questions/*") { return Save-SheetPart $Address }          # sheet.ps1
    $plan = Get-LearnPlan $Address
    $all = @($plan.courses.modules.lessons)
    Write-Host "`n== $($plan.title): $(if (-not $plan.overview) { "$($plan.courses.Count) courses and projects, " })$($all.Count) lessons" -ForegroundColor Cyan
    Write-Host "   $($plan.out)"
    if ($ListOnly) {
        foreach ($l in $all) { Write-Host ('{0,-9} {1}{2}' -f $l.kind, $Site, $l.path) }
        return @{ Total = $all.Count; Failed = 0 }
    }
    New-Item -ItemType Directory -Force $LearnData | Out-Null
    if ($plan.overview) { Save-Architecture $plan }
    $planName = if ($plan.overview) { "practice--$(($Address.TrimEnd('/') -split '/')[-1])" } else { $Address.Substring("$Site/learn/".Length).Trim('/') -replace '/', '--' }
    $planFile = Join-Path $LearnData "plan-$planName.json"
    $plan | ConvertTo-Json -Depth 20 | Set-Content $planFile -Encoding utf8
    $bad = 0; $i = 0; $skipped = 0
    try {
        foreach ($l in $all) {
            $i++; $record = Join-Path $LearnData $l.record
            $old = if (Test-Path -LiteralPath $record) { Get-Content -LiteralPath $record -Raw | ConvertFrom-Json -Depth 50 }
            $had = ($old.kind -eq 'coding' -and $old.solution.status -eq 'ok') -or $old.status -eq 'ok'
            $now = $FetchedNow[$l.record]
            if ($had -and ($now -or -not $Refresh)) {
                if (($now -and $Refresh) -or -not (Test-Path -LiteralPath (Join-Path $plan.out $l.file))) { $null = Invoke-LearnBuilder $planFile $plan.out @('--lesson', $l.record) }
                $skipped++; continue
            }
            Write-Host "[$i/$($all.Count)] $($l.kind): $($l.title)"
            try {
                $rec = Get-Lesson $l $record
                $status = if ($rec.kind -eq 'coding') { $rec.solution.status } else { $rec.status }
                if ($status -ne 'ok') { $bad++; Write-Host "  $status$(if ($had) { '; kept the earlier copy' })" -ForegroundColor Yellow }
                if ($rec.odd) { Write-Host "  check: $($rec.odd -join '; ')" -ForegroundColor DarkYellow }
                if ($status -eq 'ok' -or -not $had) {
                    New-Item -ItemType Directory -Force (Split-Path $record) | Out-Null
                    $rec | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $record -Encoding utf8
                    $FetchedNow[$l.record] = $true
                    $null = Invoke-LearnBuilder $planFile $plan.out @('--lesson', $l.record)
                }
            } catch { if ($script:stop -or $script:ws.State -ne 'Open') { throw }; $bad++; Write-Host "  FAILED: $_" -ForegroundColor Red }
            Wait-Ms ($DelaySeconds * 1000)
        }
        if ($skipped) { Write-Host "$skipped lessons were fetched before." }
    } finally {                                              # also when stopped
        try { Write-Host "Index: $(Invoke-LearnBuilder $planFile $plan.out @('--index-only'))" } catch { Write-Host "The index was not written: $_" -ForegroundColor Yellow }
    }
    @{ Total = $all.Count; Failed = $bad }
}
