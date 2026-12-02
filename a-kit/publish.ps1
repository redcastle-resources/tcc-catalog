<#
.SYNOPSIS
  Build and publish the TCC v2025-6 Portolan catalog from computer A.

.DESCRIPTION
  Run one stage at a time:  .\publish.ps1 -Stage <name> [-Region conus|hi|seak|prvi]
  Every stage prints exactly one line starting PASS or FAIL, then a PASTE line.
  Copy the PASS/FAIL line and the PASTE line back to B. Every stage is safe to rerun.
  Do not edit files by hand and do not run portolan yourself.

  Stages, in order:
    check-tools   tools, credentials, network, disk, copy speed
    layout        copy one region's .tif files from the share to local disk
    add-one       catalog + ONE year (default conus 2020), the test run
    add-all       catalog + every year of one region, thumbnail, checks
    check         portolan check and metadata validate on the local catalog
    push-dry      show what push would upload (uploads nothing)
    push          upload (needs -Approved, which B tells you to add)

  Settings come from a-kit\local.ps1 (see local.ps1.example) or the
  TCC_SOURCE / TCC_WORK environment variables, or -Source / -Work.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('check-tools', 'layout', 'add-one', 'add-all', 'check', 'push-dry', 'push')]
  [string]$Stage,
  [ValidateSet('conus', 'hi', 'seak', 'prvi')]
  [string]$Region,
  [int]$Year = 2020,
  [string]$Source,
  [string]$Work,
  [int[]]$Years,
  [switch]$Approved
)

$ErrorActionPreference = 'Stop'
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'

$Kit = $PSScriptRoot
if (Test-Path (Join-Path $Kit 'local.ps1')) { . (Join-Path $Kit 'local.ps1') }
if (-not $Source) { if ($env:TCC_SOURCE) { $Source = $env:TCC_SOURCE } elseif ($LocalSource) { $Source = $LocalSource } }
if (-not $Work)   { if ($env:TCC_WORK)   { $Work   = $env:TCC_WORK }   elseif ($LocalWork)   { $Work   = $LocalWork } else { $Work = 'C:\tcc-work' } }
if (-not $Years) { $Years = 1985..2025 }
$Catalog  = Join-Path $Work 'catalog'
$RemoteUrl = 's3://rcr/usfs-tcc/'
$Endpoint  = 'https://data.source.coop'
$AwsProfile = 'source-coop'

# id -> folder on the share, token in the file name
$Regions = @{
  conus = @{ Folder = 'CONUS';  Token = 'conus' }
  hi    = @{ Folder = 'HAWAII'; Token = 'hawaii' }
  seak  = @{ Folder = 'SEAK';   Token = 'seak' }
  prvi  = @{ Folder = 'PRUSVI'; Token = 'prusvi' }
}

$script:Paste = ''

function Fail([string]$m) { throw $m }

function Run([string]$exe, [string[]]$a, [switch]$Quiet) {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & $exe @a 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE }
  finally { $ErrorActionPreference = $old }
  if (-not $Quiet) { $out | ForEach-Object { Write-Host $_ } }
  if ($code -ne 0) { throw "$exe $($a -join ' ') exited with code $code" }
  return ($out -join "`n")
}

function Need-Source {
  if (-not $Source) { Fail 'no source folder. Set it in a-kit\local.ps1 (see local.ps1.example)' }
  if (-not (Test-Path $Source)) { Fail "source folder not found: $Source" }
}

function Need-Region {
  if (-not $Region) { Fail 'this stage needs -Region conus|hi|seak|prvi' }
}

function Src-Dir([string]$r) { Join-Path $Source "$($Regions[$r].Folder)\nlcd_tcc\albers_wgs84" }
function Src-Name([string]$r, [int]$y) { "nlcd_tcc_$($Regions[$r].Token)_wgs84_v2025-6_${y}0101_${y}1231.tif" }
function Dest-Tif([string]$r, [int]$y) { Join-Path $Catalog "v2025-6\$r\$y\$y.tif" }

function Get-Python {
  if ($env:TCC_PYTHON -and (Test-Path $env:TCC_PYTHON)) { return $env:TCC_PYTHON }
  $uv = Get-Command uv -ErrorAction SilentlyContinue
  if ($uv) {
    $dir = (& uv tool dir 2>$null | Select-Object -First 1)
    if ($dir) {
      $p = Join-Path $dir 'portolan-cli\Scripts\python.exe'
      if (Test-Path $p) { return $p }
    }
  }
  $py = Get-Command python -ErrorAction SilentlyContinue
  if ($py) { return $py.Source }
  Fail 'no Python found. Install Portolan with uv (see COMPUTER_A.md) or set TCC_PYTHON'
}

function Get-FreeGB([string]$path) {
  $drive = (Split-Path -Qualifier (Resolve-Path -LiteralPath $path -ErrorAction SilentlyContinue)) 2>$null
  if (-not $drive) { $drive = Split-Path -Qualifier $path }
  $d = Get-PSDrive -Name $drive.TrimEnd(':')
  return [math]::Round($d.Free / 1GB, 1)
}

# ---------------------------------------------------------------- stages

function Stage-CheckTools {
  $notes = @()
  $v = Run 'portolan' @('--version') -Quiet
  if ($v -notmatch '0\.9\.0') { Fail "portolan must be 0.9.0, found: $v" }
  $notes += 'portolan=0.9.0'
  $sv = Run 'source-coop' @('--version') -Quiet
  if ($sv -notmatch '(\d+)\.(\d+)\.(\d+)') { Fail "cannot read source-coop version: $sv" }
  if ([int]$Matches[1] -eq 0 -and [int]$Matches[2] -lt 3) { Fail "source-coop must be 0.3.0 or later, found: $sv" }
  $notes += "source-coop=$($Matches[0])"

  $py = Get-Python
  $null = Run $py @('-c', 'import rasterio, numpy, PIL') -Quiet
  $notes += 'python-libs=ok'

  $cfg = if ($env:AWS_CONFIG_FILE) { $env:AWS_CONFIG_FILE } else { Join-Path $HOME '.aws\config' }
  if ((Test-Path $cfg) -and ((Get-Content $cfg -Raw) -match "\[profile $AwsProfile\]")) {
    $null = Run 'source-coop' @('creds') -Quiet
    $notes += 'profile+creds=ok'
  } else {
    Fail "no [profile $AwsProfile] in $cfg. See COMPUTER_A.md, credentials"
  }

  try {
    $null = Invoke-WebRequest -Uri "$Endpoint/rcr/usfs-tcc/catalog.json" -Method Head -UseBasicParsing -TimeoutSec 30
    $notes += 'network=ok'
  } catch {
    if ($_.Exception.Response) { $notes += 'network=ok' } else { Fail "cannot reach $Endpoint : $($_.Exception.Message)" }
  }

  New-Item -ItemType Directory -Force -Path $Work | Out-Null
  $notes += "free_gb=$(Get-FreeGB $Work)"

  Need-Source
  $sample = Join-Path (Src-Dir 'hi') (Src-Name 'hi' 2025)
  if (-not (Test-Path $sample)) { Fail "sample file not found: $sample" }
  $tmp = Join-Path $Work '_speedtest'
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  $dest = Join-Path $tmp 'sample.tif'
  if (Test-Path $dest) { Remove-Item $dest -Force }
  $t = Measure-Command { Copy-Item -LiteralPath $sample -Destination $dest }
  $mb = (Get-Item $dest).Length / 1MB
  $rate = [math]::Round($mb / [math]::Max($t.TotalSeconds, 0.01), 1)
  Remove-Item $tmp -Recurse -Force
  $notes += "copy_mb_per_s=$rate"
  $script:Paste = 'check-tools ' + ($notes -join ' ')
}

function Stage-Layout {
  Need-Source; Need-Region
  $dir = Src-Dir $Region
  if (-not (Test-Path $dir)) { Fail "region folder not found: $dir" }
  $expected = @{}
  foreach ($y in $Years) { $expected[(Src-Name $Region $y)] = $y }
  $found = @{}
  Get-ChildItem -LiteralPath $dir -Filter '*.tif' -File | ForEach-Object { $found[$_.Name] = $_ }
  $missing = @($expected.Keys | Where-Object { -not $found.ContainsKey($_) })
  $extra = @($found.Keys | Where-Object { -not $expected.ContainsKey($_) })
  if ($missing.Count) { Fail "missing $($missing.Count) file(s), first: $($missing[0])" }
  if ($extra.Count) { Fail "unexpected .tif file(s), first: $($extra[0])" }

  $total = 0; foreach ($y in $Years) { $total += $found[(Src-Name $Region $y)].Length }
  $need = 0
  foreach ($y in $Years) {
    $d = Dest-Tif $Region $y
    if (-not ((Test-Path $d) -and ((Get-Item $d).Length -eq $found[(Src-Name $Region $y)].Length))) { $need += $found[(Src-Name $Region $y)].Length }
  }
  New-Item -ItemType Directory -Force -Path $Catalog | Out-Null
  $free = Get-FreeGB $Catalog
  $needGB = [math]::Round($need * 1.1 / 1GB, 1)
  if ($free -lt $needGB) { Fail "not enough disk: need about $needGB GB free, have $free GB" }

  foreach ($y in $Years) {
    $name = Src-Name $Region $y
    $d = Dest-Tif $Region $y
    $dstDir = Split-Path $d
    New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
    $srcLen = $found[$name].Length
    if ((Test-Path $d) -and ((Get-Item $d).Length -eq $srcLen)) { Write-Host "have $y"; continue }
    Write-Host "copying $y ..."
    $tmpName = "$y.copying"
    $tmpDir = Join-Path $dstDir '_in'
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    $null = & robocopy $dir $tmpDir $name /R:3 /W:5 /NP /NFL /NDL /NJH /NJS
    if ($LASTEXITCODE -ge 8) { Fail "robocopy failed for $y (code $LASTEXITCODE)" }
    Move-Item -LiteralPath (Join-Path $tmpDir $name) -Destination $d -Force
    Remove-Item $tmpDir -Recurse -Force
    if ((Get-Item $d).Length -ne $srcLen) { Fail "size mismatch after copy for $y" }
  }

  Write-Host ''
  Write-Host 'year  size_bytes'
  foreach ($y in $Years) { Write-Host ("{0}  {1}" -f $y, (Get-Item (Dest-Tif $Region $y)).Length) }
  $script:Paste = "layout $Region years=$($Years.Count) first=$($Years[0]) last=$($Years[-1]) total_gb=$([math]::Round($total / 1GB, 2))"
}

function Prepare-Catalog {
  New-Item -ItemType Directory -Force -Path $Catalog | Out-Null
  Push-Location $Catalog
  try {
    if (-not (Test-Path '.portolan')) {
      $null = Run 'portolan' @('init', '--auto', '--id', 'usfs-tcc', '--title', 'TCC v2025-6', '--license', 'CC0-1.0', '.') -Quiet
    }
    $envFile = ".env"
    "PORTOLAN_REMOTE=$RemoteUrl`nPORTOLAN_S3_ENDPOINT=$Endpoint`n" | Set-Content -Path $envFile -Encoding ascii
    # kit-owned metadata and docs, placed before the first add so they apply
    Copy-Item (Join-Path $Kit 'metadata\root.metadata.yaml') '.portolan\metadata.yaml' -Force
    Copy-Item (Join-Path $Kit 'agents\root.AGENTS.md') 'AGENTS.md' -Force
    New-Item -ItemType Directory -Force -Path 'v2025-6\.portolan' | Out-Null
    Copy-Item (Join-Path $Kit 'metadata\v2025-6.metadata.yaml') 'v2025-6\.portolan\metadata.yaml' -Force
    Copy-Item (Join-Path $Kit 'agents\v2025-6.AGENTS.md') 'v2025-6\AGENTS.md' -Force
    foreach ($r in $Regions.Keys) {
      if (Test-Path "v2025-6\$r") {
        New-Item -ItemType Directory -Force -Path "v2025-6\$r\.portolan" | Out-Null
        Copy-Item (Join-Path $Kit "metadata\$r.metadata.yaml") "v2025-6\$r\.portolan\metadata.yaml" -Force
        Copy-Item (Join-Path $Kit "agents\$r.AGENTS.md") "v2025-6\$r\AGENTS.md" -Force
      }
    }
  } finally { Pop-Location }
}

function Add-Years([int[]]$ys) {
  Push-Location $Catalog
  try {
    foreach ($y in $ys) {
      if (-not (Test-Path (Dest-Tif $Region $y))) { Fail "year $y not laid out. Run the layout stage first" }
      Write-Host "adding $Region $y ..."
      $null = Run 'portolan' @('add', "v2025-6/$Region/$y", '--datetime', "$y-01-01")
    }
    # untrack and delete the baseline item thumbnails (the collection has one palette thumbnail instead)
    foreach ($y in $ys) {
      $t = "v2025-6/$Region/$y/$y.thumb.jpg"
      # --keep only untracks. NEVER use rm -f here: on an item thumbnail it deletes the whole item folder.
      if (Test-Path $t) {
        $null = Run 'portolan' @('rm', '--keep', $t) -Quiet
        if (-not (Test-Path (Dest-Tif $Region $y))) { Fail "the tif for $y disappeared after untracking its thumbnail" }
      }
    }
    $py = Get-Python
    $out = Run $py @((Join-Path $Kit 'tools\patch_catalog.py'), '--catalog', $Catalog, '--region', $Region)
    $null = Run 'portolan' @('stac-geoparquet', '-c', "v2025-6/$Region")
    $null = Run 'portolan' @('readme')
    return $out
  } finally { Pop-Location }
}

function Do-Check([string[]]$allowed) {
  Push-Location $Catalog
  try {
    $null = Run 'portolan' @('metadata', 'validate')
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $out = & portolan check 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    $out | ForEach-Object { Write-Host $_ }
    $ids = @([regex]::Matches(($out -join "`n"), '(?m)^[^\w]*(?:[^\w]\s)?.*?\b(PTL-[A-Z]+-\d+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if ($code -ne 0) {
      $bad = @($ids | Where-Object { $allowed -notcontains $_ })
      if ($bad.Count -gt 0 -or $ids.Count -eq 0) { Fail "portolan check reported: $($ids -join ', ')" }
    }
    return ($ids -join ',')
  } finally { Pop-Location }
}

function Stage-AddOne {
  Need-Region
  Prepare-Catalog
  $out = Add-Years @($Year)
  Write-Host $out
  $ids = Do-Check @('PTL-COL-001', 'PTL-VIZ-001')
  $script:Paste = "add-one $Region $Year ok; check_ids=[$ids]; $out"
}

function Stage-AddAll {
  Need-Region
  Prepare-Catalog
  $last = ($Years | Sort-Object)[-1]
  $lastTif = Dest-Tif $Region $last
  if (-not (Test-Path $lastTif)) { Fail "year $last not laid out. Run the layout stage first" }
  $py = Get-Python
  $thumb = Join-Path $Catalog "v2025-6\$Region\thumbnail.png"
  $tlog = Run $py @((Join-Path $Kit 'tools\make_thumbnail.py'), $lastTif, $thumb)
  $out = Add-Years ($Years | Sort-Object)
  Write-Host $out
  $n = [int](($out | ConvertFrom-Json).items)
  if ($n -ne $Years.Count) { Fail "expected $($Years.Count) items, catalog has $n" }
  $ids = Do-Check @()
  $script:Paste = "add-all $Region ok; check_ids=[$ids]; $out; thumb=$tlog"
}

function Stage-Check {
  $ids = Do-Check @('PTL-COL-001')
  $script:Paste = "check ok ids=[$ids]"
}

function Push-Args([switch]$Dry) {
  $a = @('push')
  if ($Region) { $a += @('--collection', "v2025-6/$Region") }
  $a += @('--profile', $AwsProfile)
  if ($Dry) { $a += '--dry-run' } else { $a += '--verbose' }
  return $a
}

function Stage-PushDry {
  Push-Location $Catalog
  try {
    $null = Run 'source-coop' @('creds') -Quiet
    $out = Run 'portolan' (Push-Args -Dry)
    $script:Paste = "push-dry ok region=$Region"
  } finally { Pop-Location }
}

function Stage-Push {
  if (-not $Approved) { Fail 'push needs -Approved. B tells you when to add it' }
  Push-Location $Catalog
  try {
    $null = Run 'source-coop' @('creds') -Quiet
    $out = Run 'portolan' (Push-Args)
    $script:Paste = "push ok region=$Region"
  } finally { Pop-Location }
}

# ---------------------------------------------------------------- main
try {
  switch ($Stage) {
    'check-tools' { Stage-CheckTools }
    'layout'      { Stage-Layout }
    'add-one'     { Stage-AddOne }
    'add-all'     { Stage-AddAll }
    'check'       { Stage-Check }
    'push-dry'    { Stage-PushDry }
    'push'        { Stage-Push }
  }
  Write-Host ''
  Write-Host "PASS $Stage"
  Write-Host "PASTE: $script:Paste"
  exit 0
} catch {
  Write-Host ''
  Write-Host "FAIL ${Stage}: $($_.Exception.Message)"
  Write-Host "PASTE: FAIL $Stage $($_.Exception.Message)"
  exit 1
}
