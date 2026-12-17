<#
  blog.ps1 - saves the articles of https://datavidhya.com/blog/ (dot-sourced by run.ps1; for -Blog, the menu, or an address).
  The articles are public and complete in the page the server sends: no browser and no sign-in.
  Uses from run.ps1: $Site, $DataDir, $OutRoot, $OutDir, $Python, $Refresh, $ListOnly, $DelaySeconds, Wait-Ms; from learn.ps1: $TrackLists, Get-Tracks.
  Output: <root>\Blog\<article>.md, its pictures in <article>_files\, and index.md by category.
  Raw records: data\blog\<article>.json, and the pictures in data\blog\<article>\
#>
$BlogPage = "$Site/blog/"
$BlogData = Join-Path $DataDir 'blog'
# The article's own address from any address of it, or nothing when it is not one
function Get-BlogAddress([string]$Address) {
    if ($Address -match '^https://datavidhya\.com/blog/([a-z0-9-]+)/?([?#].*)?$') { "$BlogPage$($Matches[1])/" }
}
# Address > title, in the site's order; then any article only the site map has
function Get-BlogNames {
    try { $html = (Invoke-WebRequest $BlogPage -TimeoutSec 60).Content } catch { throw "Could not read the list of articles at ${BlogPage}: $_" }
    $found = [ordered]@{}
    foreach ($m in [regex]::Matches($html, '(?s)<a\b[^>]*href="/blog/([a-z0-9-]+)/"[^>]*>(.*?)</a>')) {
        if ($m.Groups[2].Value -match '(?s)<h[23][^>]*>(.*?)</h[23]>') {
            $found["$BlogPage$($m.Groups[1].Value)/"] = ([Net.WebUtility]::HtmlDecode(($Matches[1] -replace '<[^>]+>')) -replace '\s+', ' ').Trim()
        }
    }
    try {
        foreach ($m in [regex]::Matches((Invoke-WebRequest "$Site/sitemap.xml" -TimeoutSec 60).Content, '<loc>([^<]+)</loc>')) {
            $a = Get-BlogAddress $m.Groups[1].Value
            if ($a -and -not $found.Contains($a)) { $found[$a] = Get-BlogSlug $a }
        }
    } catch { Write-Host "The site map could not be read, so only the articles on $BlogPage are listed: $_" -ForegroundColor Yellow }
    if (-not $found.Count) { throw "No articles found at $BlogPage; the site may have changed." }
    $found
}
function Get-BlogSlug([string]$Address) { ($Address.TrimEnd('/') -split '/')[-1] }
# Article addresses for what -Blog names: All, numbers from the list, an address, or words found in the title or address
function Resolve-Blog([string[]]$Names) {
    $all = Get-Tracks 'blog'; $keys = @($all.Keys)
    $chosen = @(foreach ($n in $Names) {
        if ($n -eq 'All') { $keys }
        elseif ($n -match '^\d+$') { if ([int]$n -lt 1 -or [int]$n -gt $keys.Count) { throw "No article number ${n}: the list has 1 to $($keys.Count)." }; $keys[[int]$n - 1] }
        elseif ($keys -contains "$BlogPage$n/") { "$BlogPage$n/" }
        else {
            $word = if ($a = Get-BlogAddress $n) { $a } else { $n }
            $hit = @($keys | Where-Object { $_.Substring($Site.Length + 6).Contains($word, 'OrdinalIgnoreCase') -or $_ -eq $word -or $all[$_].Contains($word, 'OrdinalIgnoreCase') })
            if (-not $hit) { throw "No article matches '$n'. To see them: run.ps1 -Blog All -ListOnly" }
            $hit
        }
    })
    @($keys | Where-Object { $_ -in $chosen })               # each once, in the site's order
}
function Show-Blog([string[]]$Addresses) {
    $all = Get-Tracks 'blog'; $n = 0
    foreach ($a in $all.Keys) { $n++; if ($a -in $Addresses) { Write-Host ('{0,3}  {1}' -f $n, $all[$a]); Write-Host "     $a" -ForegroundColor DarkGray } }
}

# ---------------------------------------------------------------- saving
function Invoke-BlogBuilder([string[]]$More) {
    $r = & $Python (Join-Path $PSScriptRoot 'build_blog.py') @More
    if ($LASTEXITCODE) { throw 'build_blog.py failed.' }
    $r
}
# Invoke-WebRequest, tried three times: a connection sometimes drops halfway
function Get-BlogFile([string]$Address, [string]$File) {
    for ($try = 1; ; $try++) {
        try { if ($File) { return Invoke-WebRequest $Address -TimeoutSec 60 -OutFile $File } else { return Invoke-WebRequest $Address -TimeoutSec 60 } }
        catch { if ($try -ge 3 -or "$($_.Exception.Response.StatusCode.value__)" -like '4*') { throw } }
        Wait-Ms (2000 * $try)
    }
}
# Downloads an article and its pictures into data\blog. Returns the record; one with pictures missing is fetched again next time.
function Get-BlogArticle([string]$Address) {
    $slug = Get-BlogSlug $Address; $folder = Join-Path $BlogData $slug
    $page = New-TemporaryFile; $new = New-TemporaryFile
    try {
        Get-BlogFile $Address $page
        $null = Invoke-BlogBuilder @('read', "$page", '--url', $Address, '--record', "$new")
        $rec = Get-Content -LiteralPath $new -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20
    } finally { Remove-Item -LiteralPath $page, $new -ErrorAction SilentlyContinue }
    $k = 0; $lost = 0
    $rec.files = @(foreach ($u in $rec.images) {
        $k++; Wait-Ms 100
        try {
            $r = Get-BlogFile $u
            $type = "$($r.Headers.'Content-Type')" -replace ';.*$'
            if ($type -notlike 'image/*') { throw "not an image ($type)" }
            $ext = switch -Wildcard ($type) { '*svg*' { 'svg' } '*jpeg*' { 'jpg' } default { ($type -split '/')[-1] -replace '[^a-z0-9]' } }
            New-Item -ItemType Directory -Force $folder | Out-Null
            [IO.File]::WriteAllBytes((Join-Path $folder "image-$k.$ext"), $r.RawContentStream.ToArray())
            "image-$k.$ext"
        } catch { if ($script:stop) { throw }; $lost++; Write-Host "  picture not saved: $u ($_)" -ForegroundColor Yellow; $u }
    })
    if ($lost) { $rec.status = "$lost picture$(if ($lost -ne 1) { 's' }) missing" }
    $rec
}
# Saves these articles. Returns @{ Total; Failed }
function Save-Blog([string[]]$Addresses) {
    $out = if ($OutDir) { $OutDir } else { Join-Path $OutRoot 'Blog' }
    Write-Host "`n== Blog: $($Addresses.Count) article$(if ($Addresses.Count -ne 1) { 's' })" -ForegroundColor Cyan
    Write-Host "   $out"
    New-Item -ItemType Directory -Force $BlogData | Out-Null
    $bad = 0; $i = 0; $before = 0
    try {
        foreach ($a in $Addresses) {
            $i++; $slug = Get-BlogSlug $a; $record = Join-Path $BlogData "$slug.json"
            $had = (Test-Path -LiteralPath $record) -and (Get-Content -LiteralPath $record -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20).status -eq 'ok'
            $write = @('write', $slug, '--data', $BlogData, '--out', $out)
            try {
                if ($had -and -not $Refresh) {
                    if (-not (Test-Path -LiteralPath (Join-Path $out "$slug.md"))) { $null = Invoke-BlogBuilder $write }
                    $before++; continue
                }
                Write-Host "[$i/$($Addresses.Count)] $slug"
                $rec = Get-BlogArticle $a
                if ($rec.odd) { Write-Host "  check: $($rec.odd -join '; ')" -ForegroundColor DarkYellow }
                if ($rec.status -ne 'ok') { $bad++; Write-Host "  $($rec.status)$(if ($had) { '; kept the earlier copy' })" -ForegroundColor Yellow }
                if ($rec.status -eq 'ok' -or -not $had) {
                    $rec | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $record -Encoding utf8
                    Write-Host "  saved: $(Invoke-BlogBuilder $write)  ($(@($rec.images).Count) pictures)" -ForegroundColor Green
                }
            } catch { if ($script:stop) { throw }; $bad++; Write-Host "  FAILED: $_" -ForegroundColor Red }
            Wait-Ms ($DelaySeconds * 1000)
        }
        if ($before) { Write-Host "$before of $($Addresses.Count) were fetched before; written from their raw records where missing." }
    } finally {                                              # also when stopped
        $list = New-TemporaryFile
        try {
            $all = Get-Tracks 'blog'
            ConvertTo-Json @($all.Keys | ForEach-Object { @{ slug = Get-BlogSlug $_; url = $_; title = $all[$_] } }) | Set-Content $list -Encoding utf8
            Write-Host "Index: $(Invoke-BlogBuilder @('index', "$list", '--data', $BlogData, '--out', $out))"
        } catch { Write-Host "The index was not written: $_" -ForegroundColor Yellow }
        finally { Remove-Item -LiteralPath $list }
    }
    @{ Total = $Addresses.Count; Failed = $bad }
}
