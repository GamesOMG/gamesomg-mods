# run.ps1 - the offline tests (Windows PowerShell 5.1). The game is never started: a stand-in (tests/stub) is packed into a
# .pck and run headless on Godot's OFFICIAL 4.7.2 release template, whose code is byte-identical to HOOD.exe's (only the icon
# and version resources differ, checked 2026-11-28). The mod is installed beside it exactly as a player installs it:
# override.cfg + the GamesOMG folder, with tests/fixture-places.tsv as its places.
#   powershell -ExecutionPolicy Bypass -File tests\run.ps1 [-Survey] [-Godot <dir with the 4.7.2 editor + export_templates>]
# The stand-in starts four times: all the checks; then again, again with the mod's files replaced by a fresh copy (an update),
# and again with the mod installed the other way (zip <-> mods folder), each time looking for the ticks of the first start.
# -Workshop: the same checks on the Steam Workshop / mods-folder version (workshop/build.py), started by a stand-in for
#          the game's own mod loader, with no override.cfg.
# -Plant:  proves a check can fail: breaks one thing in the copy under test (never in mod/) and runs the checks, which must
#          then report it and exit 1. noko / nopl = no names in that language; qmarks = the Polish letters lost to '?';
#          twice = one place listed twice; example = a list without the gang crews the box suggests. In the code ($code below):
#          tickstays, nountick, order, count, emptyhead, nodrawersearch, notab, nowrite, modfolder, ghost, damaged, unreadable,
#          oneslot, newgame, quickgame, twins. The list against the map
#          is tests/map-check.mjs, which has its own --plant; this script runs it first (-NoMap leaves it out: it needs the
#          site's hood-map.json, read from gamesomg.com unless -Map names a file).
# -Survey: a dry run of the overnight survey build (survey/) on the stand-in instead of the checks: it must get from the
#          main menu into the city by itself, pass its flow checks, survey the fixture places and write DONE, twice: the
#          second start looks for the first one's ticks.
param([switch]$Survey, [switch]$Workshop, [string]$Plant = '', [string]$Map = '', [switch]$NoMap, [string]$Godot = 'C:\Tools\godot\4.7.2-stable')
$ErrorActionPreference = 'Stop'
# what -Plant breaks in the code: file, the line as it is, the line broken
$code = [ordered]@{
    tickstays      = 'panel.gd', 'if not owner.found.has(p["id"]):', 'if true:'                                     # a ticked place stays in the list
    nountick       = 'found.gd', 'ids.erase(id)', 'pass'                                                            # unticking does nothing
    order          = 'panel.gd', 'total += got.size()', 'total += got.size(); got.reverse()'                        # the drawer in another order
    count          = 'panel.gd', '"%d / %d found" % [got.size(), all.size()]', '"%d / %d found" % [got.size(), all.size() - got.size()]'
    emptyhead      = 'panel.gd', 'if got.size() < all.size():', 'if true:'                                          # an empty heading stays
    nodrawersearch = 'panel.gd', 'var hits := Places.scored(owner.places, text)', 'var hits := Places.scored(owner.places, text).filter(func(s): return not owner.found.has(s[2]["id"]))'
    notab          = 'teleport.gd', 'KEY_TAB:', 'KEY_F24:'                                                          # Tab goes on to the game
    nowrite        = 'found.gd', 'if not write(all):', 'if false:'                                                  # never on disk: gone after a restart
    modfolder      = 'found.gd', '"user://gamesomg_teleport_found.txt"', '"res://GamesOMG/gamesomg_teleport_found.txt"'   # in the mod's folder: gone after an update
    ghost          = 'panel.gd', '_heading("found", 0, "Found", str(total), _drawer)', '_heading("found", 0, "Found", str(owner.found.ids.size()), _drawer)'
    damaged        = 'found.gd', 'or not _is_id(c[1]):', 'or false:'                                                # any line counts
    unreadable     = 'found.gd', "if fa == null:`n		return null", "if fa == null:`n		return {}"                   # a file it can't open = no ticks, written over
    oneslot        = 'teleport.gd', 'return "slot_%d" % slot if slot is int and slot > 0 else Found.OTHER', 'return Found.OTHER'
    twins          = 'places.gd', 'if twin.is_empty():', 'if true:'                                               # a shop and its taxi stop read the same in a search
    quickgame      = 'teleport.gd', 'net.connect("session_started", _on_session)', 'pass'                                # a new game's first save beats the once-a-second look
    newgame        = 'teleport.gd', "_new_done = true`n		found.forget(slot)", '_new_done = true'                                                    # a new game keeps the deleted save's ticks
}
$data = 'noko', 'nopl', 'qmarks', 'twice', 'example'
if ($Plant -and -not ($code.Contains($Plant) -or $data -contains $Plant)) { throw "-Plant: $(($data + @($code.Keys)) -join ', ')" }
$here = $PSScriptRoot
$top = Split-Path $here -Parent
$mod = Join-Path $top 'mod'
$editor = Join-Path $Godot 'Godot_v4.7.2-stable_win64_console.exe'
$template = Join-Path $Godot 'editor_data\export_templates\4.7.2.stable\windows_release_x86_64.exe'
foreach ($f in $editor, $template) { if (-not (Test-Path $f)) { throw "missing $f" } }
if (-not $NoMap -and -not $Survey -and -not $Plant) {
    if ($Map) { & node (Join-Path $here 'map-check.mjs') $Map } else { & node (Join-Path $here 'map-check.mjs') }
    if ($LASTEXITCODE) { throw 'map-check.mjs: the list does not match the map' }
}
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
$utf8 = New-Object Text.UTF8Encoding $false
# the mod as it ships, with the tests' places, and -Plant's one broken line
function Set-Fixture($dir) {
    foreach ($n in 'places', 'names') { Copy-Item (Join-Path $here "fixture-$n.tsv") (Join-Path $dir "$n.tsv") -Force }
    if ($code.Contains($Plant)) {
        $f, $old, $new = $code[$Plant]
        $f = Join-Path $dir $f
        $text = [IO.File]::ReadAllText($f, $utf8).Replace("`r`n", "`n")
        $old = $old.Replace('\t', "`t"); $new = $new.Replace('\t', "`t")
        if (([regex]::Matches($text, [regex]::Escape($old))).Count -ne 1) { throw "-Plant ${Plant}: '$old' is not in $f exactly once" }
        [IO.File]::WriteAllText($f, $text.Replace($old, $new), $utf8)
    }
}
# put the mod in: the zip's way or the mods folder's way; whatever was there goes first, as an update does it
function Install-Mod([bool]$AsWorkshop) {
    foreach ($old in 'override.cfg', 'GamesOMG', 'gamesomg_teleport.zip') { $o = Join-Path $game $old; if (Test-Path $o) { Remove-Item $o -Recurse -Force } }
    if ($AsWorkshop) {
        & python (Join-Path $top 'workshop\build.py') (Join-Path $out 'ws') | Out-Null
        if ($LASTEXITCODE) { throw 'workshop/build.py failed' }
        $w = Join-Path $out 'ws\gamesomg_teleport'
        Set-Fixture $w
        & python -c "import sys,zipfile,pathlib; z=zipfile.ZipFile(sys.argv[2],'w'); [z.write(p,'mods/gamesomg_teleport/'+p.name) for p in pathlib.Path(sys.argv[1]).iterdir()]; z.close()" $w (Join-Path $game 'gamesomg_teleport.zip')
    } else {
        Copy-Item (Join-Path $mod 'override.cfg') $game
        Copy-Item (Join-Path $mod 'GamesOMG') (Join-Path $game 'GamesOMG') -Recurse
        Set-Fixture (Join-Path $game 'GamesOMG')
    }
}
Install-Mod $Workshop
# the list players get, for the driver's real_list()
$real = Join-Path $game 'real'
New-Item -ItemType Directory -Force $real | Out-Null
$rp = [IO.File]::ReadAllText((Join-Path $mod 'GamesOMG\places.tsv'), $utf8)
$rn = [IO.File]::ReadAllText((Join-Path $mod 'GamesOMG\names.tsv'), $utf8)
$was = $rp + $rn
switch ($Plant) {
    'noko'    { $rn = [regex]::Replace($rn, '(?m)^[^\t\r\n]+\tko\t.*\n', '') }
    'nopl'    { $rn = [regex]::Replace($rn, '(?m)^[^\t\r\n]+\tpl\t.*\n', '') }
    'qmarks'  { $rn = [regex]::Replace($rn, '(?m)^[^\t\r\n]+\tpl\t.*$', { param($m) [regex]::Replace($m.Value, '[^\x00-\x7F]', '?') }) }
    'twice'   { $rp += (($rp -split "`n" | Where-Object { $_ -and -not $_.StartsWith('#') })[0]) + "`n" }
    'example' { $rp = [regex]::Replace($rp, '(?m)^gang-.*\n', '') }
}
if ($data -contains $Plant -and ($rp + $rn) -eq $was) { throw "-Plant $Plant changed nothing" }
[IO.File]::WriteAllText((Join-Path $real 'places.tsv'), $rp, $utf8)
[IO.File]::WriteAllText((Join-Path $real 'names.tsv'), $rn, $utf8)
$runArgs = @('--headless')
if ($Survey) {
    $sv = Join-Path $top 'survey'
    Copy-Item (Join-Path $sv 'override.cfg') $game -Force
    Copy-Item (Join-Path $sv 'survey.gd') (Join-Path $game 'GamesOMG')
    Copy-Item (Join-Path $here 'fixture-places.tsv') (Join-Path $game 'GamesOMG\survey-list.tsv')
    $so = (Join-Path $out 'survey').Replace('\', '/')
    [IO.File]::WriteAllText((Join-Path $game 'GamesOMG\survey.cfg'), "[survey]`nout=`"$so`"`nlist=`"survey-list.tsv`"`nreal_keys=true`nfake_keys=true`nreal_go=`"t-pizzeria`"`nlangs=`"ko,pl`"`ngo=`"t-pizzeria`"`nticks=`"make`"`n")
    $runArgs += @('--', '--survey')
}
$userdir = Join-Path $env:APPDATA 'Godot\app_userdata\GamesOMG HOOD teleport test'
if (Test-Path $userdir) { Remove-Item $userdir -Recurse -Force }
$errs = @()

# started from another folder on purpose: the mod must load whatever the working folder is
function Start-Standin([string[]]$With, [string]$Name) {
    Push-Location $out
    try {
        $p = Start-Process -FilePath (Join-Path $game 'HOODTest.exe') -ArgumentList $With -NoNewWindow -PassThru `
            -RedirectStandardOutput (Join-Path $out "stdout$Name.txt") -RedirectStandardError (Join-Path $out "stderr$Name.txt")
        if (-not $p.WaitForExit(180000)) { $p.Kill(); throw "the test run hung (180 s) $Name" }
    } finally { Pop-Location }
    $script:errs += @(Get-Content (Join-Path $out "stderr$Name.txt") | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|ERROR: .*GamesOMG' })
}
$lines = @()
try {
    if ($Survey) {
        Start-Standin $runArgs ''
        # a second start, as the next drive does it: the ticks of the first must be there, then they go
        [IO.File]::WriteAllText((Join-Path $game 'GamesOMG\survey.cfg'), "[survey]`nout=`"$so-2`"`nlist=`"survey-list.tsv`"`nreal_keys=false`nticks=`"last`"`n")
        Start-Standin $runArgs '-2'
    }
    else {
        # a file with ticks that another program holds open all through the first start
        New-Item -ItemType Directory -Force $userdir | Out-Null
        $lockedFile = Join-Path $userdir 'locked.txt'
        [IO.File]::WriteAllText($lockedFile, "slot_2`ts-bank`n", $utf8)
        $lock = [IO.File]::Open($lockedFile, 'Open', 'Read', 'None')
        try { Start-Standin $runArgs '' } finally { $lock.Dispose() }
        foreach ($stage in '', 'restart', 'update', 'other-way') {
            if ($stage -eq 'update') { Install-Mod $Workshop }
            if ($stage -eq 'other-way') { Install-Mod (-not $Workshop) }
            if ($stage) { Start-Standin ($runArgs + @('--', "--stage=$stage")) "-$stage" }
            $res = Join-Path $game ('results' + $(if ($stage) { "-$stage" }) + '.txt')
            if (-not (Test-Path $res)) { Get-Content (Join-Path $out ('stderr' + $(if ($stage) { "-$stage" }) + '.txt')) -Tail 30; throw "no $(Split-Path $res -Leaf): the driver never finished" }
            $lines += Get-Content $res -Encoding UTF8
        }
    }
} finally { if (Test-Path $userdir) { Remove-Item $userdir -Recurse -Force } }

if ($Survey) {
    $log = 'survey', 'survey-2' | ForEach-Object { Join-Path $out "$_\survey-log.txt" }
    foreach ($l in $log) { if (-not (Test-Path $l)) { Get-Content (Join-Path $out 'stderr.txt') -Tail 30; throw "no $l" }; Get-Content $l -Encoding UTF8 }
    ''
    $tsv = Join-Path $out 'survey\survey.tsv'
    if (Test-Path $tsv) { Get-Content $tsv | ForEach-Object { $c = $_ -split "`t"; '{0} | {1} | {2} | {3}' -f $c[1], $c[6], $c[7], $c[16] } }
    if ($errs) { 'stderr:'; $errs }
    if (-not (Test-Path (Join-Path $out 'survey\DONE')) -or -not (Test-Path (Join-Path $out 'survey-2\DONE')) -or (Select-String -Path $log -Pattern ' FAIL ' -Quiet) -or $errs) { exit 1 }
    exit 0
}

$lines
if ($errs) { 'stderr:'; $errs }
$failed = @($lines | Where-Object { $_ -like 'FAIL *' }).Count
"$(@($lines | Where-Object { $_ -like 'PASS *' }).Count) passed, $failed failed"
if ($failed -gt 0 -or $errs) { exit 1 }
exit 0
