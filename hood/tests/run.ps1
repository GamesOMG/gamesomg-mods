# run.ps1 - the offline tests (Windows PowerShell 5.1). The game is never started: a stand-in (tests/stub) is packed into a
# .pck and run headless on Godot's OFFICIAL 4.7.2 release template, whose code is byte-identical to HOOD.exe's (only the icon
# and version resources differ, checked 2026-11-28). The mod is installed beside it exactly as a player installs it:
# override.cfg + the GamesOMG folder, with tests/fixture-places.tsv as its places.
#   powershell -ExecutionPolicy Bypass -File tests\run.ps1 [-Survey] [-Godot <dir with the 4.7.2 editor + export_templates>]
# -Workshop: the same checks on the Steam Workshop / mods-folder version (workshop/build.py), started by a stand-in for
#          the game's own mod loader, with no override.cfg.
# -Survey: a dry run of the overnight survey build (survey/) on the stand-in instead of the checks: it must get from the
#          main menu into the city by itself, pass its flow checks, survey the fixture places and write DONE.
param([switch]$Survey, [switch]$Workshop, [string]$Godot = 'C:\Tools\godot\4.7.2-stable')
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$top = Split-Path $here -Parent
$mod = Join-Path $top 'mod'
$editor = Join-Path $Godot 'Godot_v4.7.2-stable_win64_console.exe'
$template = Join-Path $Godot 'editor_data\export_templates\4.7.2.stable\windows_release_x86_64.exe'
foreach ($f in $editor, $template) { if (-not (Test-Path $f)) { throw "missing $f" } }
$stub = Join-Path $here 'stub'
$out = Join-Path $here 'out'
$game = Join-Path $out 'game'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $game | Out-Null

# the class cache an export carries (.godot/global_script_class_cache.cfg): the editor writes it on import
& $editor --headless --path $stub --import 2>&1 | Out-Null
if (-not (Test-Path (Join-Path $stub '.godot\global_script_class_cache.cfg'))) { throw 'the editor wrote no class cache' }
& $editor --headless --script (Join-Path $here 'pack.gd') -- $stub (Join-Path $game 'HOODTest.pck') 2>&1 | Select-String 'packed' | ForEach-Object { $_.Line }
Copy-Item $template (Join-Path $game 'HOODTest.exe')
if ($Workshop) {
    & python (Join-Path $top 'workshop\build.py') (Join-Path $out 'ws') | Out-Null
    if ($LASTEXITCODE) { throw 'workshop/build.py failed' }
    $w = Join-Path $out 'ws\gamesomg_teleport'
    Copy-Item (Join-Path $here 'fixture-places.tsv') (Join-Path $w 'places.tsv') -Force
    Copy-Item (Join-Path $here 'fixture-names.tsv') (Join-Path $w 'names.tsv') -Force
    & python -c "import sys,zipfile,pathlib; z=zipfile.ZipFile(sys.argv[2],'w'); [z.write(p,'mods/gamesomg_teleport/'+p.name) for p in pathlib.Path(sys.argv[1]).iterdir()]; z.close()" $w (Join-Path $game 'gamesomg_teleport.zip')
} else {
Copy-Item (Join-Path $mod 'override.cfg') $game
Copy-Item (Join-Path $mod 'GamesOMG') (Join-Path $game 'GamesOMG') -Recurse
Copy-Item (Join-Path $here 'fixture-places.tsv') (Join-Path $game 'GamesOMG\places.tsv') -Force
Copy-Item (Join-Path $here 'fixture-names.tsv') (Join-Path $game 'GamesOMG\names.tsv') -Force
}
$runArgs = @('--headless')
if ($Survey) {
    $sv = Join-Path $top 'survey'
    Copy-Item (Join-Path $sv 'override.cfg') $game -Force
    Copy-Item (Join-Path $sv 'survey.gd') (Join-Path $game 'GamesOMG')
    Copy-Item (Join-Path $here 'fixture-places.tsv') (Join-Path $game 'GamesOMG\survey-list.tsv')
    $so = (Join-Path $out 'survey').Replace('\', '/')
    [IO.File]::WriteAllText((Join-Path $game 'GamesOMG\survey.cfg'), "[survey]`nout=`"$so`"`nlist=`"survey-list.tsv`"`nreal_keys=false`n")
    $runArgs += @('--', '--survey')
}

# started from another folder on purpose: the mod must load whatever the working folder is
Push-Location $out
try {
    $p = Start-Process -FilePath (Join-Path $game 'HOODTest.exe') -ArgumentList $runArgs -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $out 'stdout.txt') -RedirectStandardError (Join-Path $out 'stderr.txt')
    if (-not $p.WaitForExit(180000)) { $p.Kill(); throw 'the test run hung (180 s)' }
} finally { Pop-Location }
$userdir = Join-Path $env:APPDATA 'Godot\app_userdata\GamesOMG HOOD teleport test'
if (Test-Path $userdir) { Remove-Item $userdir -Recurse -Force }
$errs = Get-Content (Join-Path $out 'stderr.txt') | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|ERROR: .*GamesOMG' }

if ($Survey) {
    $log = Join-Path $out 'survey\survey-log.txt'
    if (-not (Test-Path $log)) { Get-Content (Join-Path $out 'stderr.txt') -Tail 30; throw 'no survey-log.txt' }
    Get-Content $log
    ''
    $tsv = Join-Path $out 'survey\survey.tsv'
    if (Test-Path $tsv) { Get-Content $tsv | ForEach-Object { $c = $_ -split "`t"; '{0} | {1} | {2} | {3}' -f $c[1], $c[6], $c[7], $c[16] } }
    if ($errs) { 'stderr:'; $errs }
    if (-not (Test-Path (Join-Path $out 'survey\DONE')) -or (Select-String -Path $log -Pattern ' FAIL ' -Quiet) -or $errs) { exit 1 }
    exit 0
}

$res = Join-Path $game 'results.txt'
if (-not (Test-Path $res)) { Get-Content (Join-Path $out 'stderr.txt') -Tail 30; throw 'no results.txt: the driver never finished' }
$lines = Get-Content $res
$lines
if ($errs) { 'stderr:'; $errs }
$failed = @($lines | Where-Object { $_ -like 'FAIL *' }).Count
if ($failed -gt 0 -or $errs) { exit 1 }
exit 0
