# release.ps1 - build GamesOMG Teleport for HOOD's two release zips (Windows PowerShell 5.1; needs node and python).
#   powershell -ExecutionPolicy Bypass -File release.ps1 [-Test]
# Writes release-out\<version>\:
#   HOOD-GamesOMG-Teleport-<v>.zip   override.cfg + GamesOMG\ (the mod's scripts, its places, its keys file, README,
#                                     LICENSE). Unzip into the game folder (next to HOOD.exe). Nothing of the game's is in it:
#                                     no game file, no Godot binary, no third-party code (the mod is GDScript run by the
#                                     game's own engine), so the MIT licence is the only notice.
#   workshop\                         the Steam Workshop / mods-folder version, from workshop\build.py: the same scripts and
#                                     places, a folder to upload and HOOD-GamesOMG-Teleport-<v>-mods-folder.zip
#   SHA256SUMS.txt                    both zips
# Refuses: a version that isn't the one in teleport.gd, a CHANGELOG with no section for it or one still marked
# "not released" (unless -Test: a sitting's zip, never published), the survey build (survey.gd / survey override.cfg),
# the tests' stand-in places, a places.tsv the overnight survey hasn't folded (unless -Test), a file not on the list, and a
# list that isn't the live map's (tests\map-check.mjs; a pin still waiting for its survey stops a release, not a -Test).
param([switch]$Test)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression
$here = $PSScriptRoot
$src = Join-Path $here 'mod'
$tp = [IO.File]::ReadAllText((Join-Path $src 'GamesOMG\teleport.gd'))
if ($tp -notmatch 'const VERSION := "([0-9.]+)"') { throw 'no VERSION in teleport.gd' }
$v = $Matches[1]
$cl = [IO.File]::ReadAllText((Join-Path $here 'CHANGELOG.md'))
if ($cl -notmatch "(?m)^## $([regex]::Escape($v))\b(.*)$") { throw "CHANGELOG.md has no section for $v" }
if ($Matches[1] -match 'not released' -and -not $Test) { throw "CHANGELOG.md still says ${v} is not released: run the survey, fold it, then take that out (or -Test for a sitting's zip)" }

# exactly these, nothing else
$files = [ordered]@{
    'override.cfg'          = 'override.cfg'
    'GamesOMG\teleport.gd'  = 'GamesOMG\teleport.gd'
    'GamesOMG\keys.gd'      = 'GamesOMG\keys.gd'
    'GamesOMG\mover.gd'     = 'GamesOMG\mover.gd'
    'GamesOMG\panel.gd'     = 'GamesOMG\panel.gd'
    'GamesOMG\found.gd'     = 'GamesOMG\found.gd'
    'GamesOMG\places.gd'    = 'GamesOMG\places.gd'
    'GamesOMG\tp_line.gd'   = 'GamesOMG\tp_line.gd'
    'GamesOMG\teleport.cfg' = 'GamesOMG\teleport.cfg'
    'GamesOMG\places.tsv'   = 'GamesOMG\places.tsv'
    'GamesOMG\names.tsv'    = 'GamesOMG\names.tsv'
}
$extra = Get-ChildItem $src -Recurse -File | ForEach-Object { $_.FullName.Substring($src.Length + 1) } | Where-Object { -not $files.Contains($_) }
if ($extra) { throw "mod\ holds files that aren't on the release list: $($extra -join ', ')" }
foreach ($k in $files.Keys) { if (-not (Test-Path (Join-Path $src $k))) { throw "missing mod\$k" } }
$ov = [IO.File]::ReadAllText((Join-Path $src 'override.cfg'))
if ($ov -match 'survey' -or $ov -notmatch 'GamesOMGTeleport="\*res://GamesOMG/teleport\.gd"') { throw 'override.cfg is not the release one (one autoload, no survey)' }
$places = [IO.File]::ReadAllText((Join-Path $src 'GamesOMG\places.tsv'))
if ($places -match '(?m)^t-(hardware|pizzeria)\t') { throw 'places.tsv is the tests'' stand-in list' }
$rows = @($places -split "`n" | Where-Object { $_ -and -not $_.StartsWith('#') }).Count
if ($rows -lt 1) { throw 'places.tsv has no places' }
if ($places -notmatch '(?m)^# Surveyed in game' -and -not $Test) { throw 'places.tsv has not been through the overnight survey (no "# Surveyed in game" line): -Test only' }
$mc = @((Join-Path $here 'tests\map-check.mjs')); if (-not $Test) { $mc += '--release' }
& node $mc
if ($LASTEXITCODE) { throw 'the list does not match the map (above)' }

$out = Join-Path $here "release-out\$v"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null
$zipPath = Join-Path $out "HOOD-GamesOMG-Teleport-$v.zip"
function Add-File($zip, $from, $entry) {
    $e = $zip.CreateEntry($entry.Replace('\', '/'), [IO.Compression.CompressionLevel]::Optimal)
    $s = $e.Open(); try { $b = [IO.File]::ReadAllBytes($from); $s.Write($b, 0, $b.Length) } finally { $s.Dispose() }
}
$z = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
try {
    foreach ($k in $files.Keys) { Add-File $z (Join-Path $src $k) $files[$k] }
    Add-File $z (Join-Path $here 'README.md') 'GamesOMG\README.md'
    Add-File $z (Join-Path $here 'LICENSE') 'GamesOMG\LICENSE.txt'
} finally { $z.Dispose() }

$r = [IO.Compression.ZipFile]::OpenRead($zipPath)
try { $names = $r.Entries | ForEach-Object { $_.FullName } } finally { $r.Dispose() }
"zip holds $($names.Count) files ($rows places):"; $names | ForEach-Object { "  $_" }
& python (Join-Path $here 'workshop\build.py')
if ($LASTEXITCODE) { throw 'workshop\build.py failed' }
$wsZip = Join-Path $out "workshop\HOOD-GamesOMG-Teleport-$v-mods-folder.zip"
$sums = $zipPath, $wsZip | ForEach-Object { '{0}  {1}' -f (Get-FileHash $_ -Algorithm SHA256).Hash.ToLower(), (Split-Path $_ -Leaf) }
[IO.File]::WriteAllLines((Join-Path $out 'SHA256SUMS.txt'), @($sums))
$sums
if ($Test) { "TEST zip (not for release): $out" } else { "release zip: $out" }
