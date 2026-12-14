"""The panel's list, run in a real Lua 5.4 outside the game: main.lua and places.lua as they ship, against a stand-in for the
engine (fake_ue.lua). It proves what is listed, in what order, what Enter and the mouse do, the Found drawer, My places, files
from an older version, and a death played by the game's own steps (its record, its box, its respawn screen), from the line at the top
to the landing beside your things. It does not prove how the game draws it or how long that takes: that is the in-game `bench`.

    python tests/listtest.py            exit 0 = all green
    python tests/listtest.py --plant    each planted defect must turn one red
    python tests/listtest.py --time     what the mod's own Lua costs here (no engine in it)
    python tests/listtest.py --dev <dev.lua>   the sitting's harness against the same stand-in: selftest, bench, the list commands

Needs the lupa package (a Lua 5.4 in a wheel), which nothing installs by itself:
    pip download lupa --no-deps -d somewhere; unzip the wheel; PYTHONPATH=<that folder>
Without it this prints NOT RUN and exits 2.
"""
import os, re, shutil, sys, tempfile

sys.dont_write_bytecode = True
try:
    from lupa.lua54 import LuaRuntime
except ImportError:
    print('NOT RUN: no Lua 5.4 here (the lupa package is missing)')
    sys.exit(2)

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.join(os.path.dirname(HERE), 'GamesOMGTeleport')
RELEASED = open(os.path.join(HERE, 'released-ids.txt'), encoding='utf-8').read().split()


def run(mode, files, settings=None, extra=None, key=None):
    top = tempfile.mkdtemp(prefix='sn2list-').replace('\\', '/')
    try:
        os.makedirs(top + '/Scripts')
        for n, text in files.items():
            open(f'{top}/Scripts/{n}', 'w', encoding='utf-8', newline='\n').write(text)
        # no zip has a settings.txt: without one here the mod writes its own. `settings` = what a player made of it
        if settings:
            s = re.search(r'(?s)local SETTINGS = \[\[\n(.*?)\]\]', files['main.lua']).group(1)
            open(top + '/settings.txt', 'w', encoding='utf-8').write(settings(s))
        for n, text in (extra or {}).items():
            open(f'{top}/{n}', 'w', encoding='utf-8', newline='\n').write(text)
        L = LuaRuntime(unpack_returned_tuples=True, encoding='utf-8')
        g = L.globals()
        g.KEYNAME = key
        g.MODE, g.MODDIR, g.FAKE, g.SPOILED = mode, top, os.path.join(HERE, 'fake_ue.lua').replace('\\', '/'), mode == 'spoilers'
        try:
            n, fails = L.execute(open(os.path.join(HERE, 'list_test.lua'), encoding='utf-8').read())
            return n, list(fails.values())
        except Exception as e:                       # a crash is a failure, with its line
            return 0, ['the run stopped: ' + str(e).split('\n')[0][:200]]
    finally:
        shutil.rmtree(top, ignore_errors=True)


# three things that land at one mouth and one that lands beside itself, all in hot water, made up and far from every real one, so this is
# tested whatever the list has
MOUTH = ' hotx = { n = "the hot cave\'s mouth" },\n'
FAR_ROWS = ''.join(f'  {{ id = "feed000{i}", g = "{g}", n = "{n}"{kind}, m = "hotx", swim = {swim}, to = "{to}", dn = {dn}, t = {t}, h = 85, a = "Graveyard", k = "x", '
                   f'x = -250000, y = 400000, z = -15767, yaw = 45, px = {px}, py = {py}, pz = {pz} }},\n' for i, g, n, kind, swim, to, dn, t, px, py, pz in (
                       (1, 'story', 'Secret Rowboat Title', ', kind = "Blackbox"', 85, 'southeast', 62, 100, -247962, 402038, -21967),
                       (2, 'base', 'Made-up Plant', '', 115, '', 98, 118, -250000, 400300, -25567),
                       (3, 'decor', 'Made-up Stool', '', 40, 'west', 0, 100, -254000, 400000, -15767)))
FAR_ROWS += ('  { id = "feed0004", g = "supplies", n = "Made-up Crate", c = "Nutrient Block", h = 85, a = "Graveyard", k = "x", '
             'x = -245000, y = 405000, z = -9000, yaw = 0, px = -245000, py = 405300, pz = -9000 },\n')


def with_mouths(files):
    p = files['places.lua']
    p = p.replace(' mouths = {\n', ' mouths = {\n' + MOUTH, 1) if ' mouths = {\n' in p else p.replace(' places = {\n', ' mouths = {\n' + MOUTH + ' },\n places = {\n', 1)
    assert MOUTH in p
    return {**files, 'places.lua': p.replace(' places = {\n', ' places = {\n' + FAR_ROWS, 1)}


def everything(files, stop=False):
    old = {'ticks-savegame_0.txt': ''.join(i + '\n' for i in sorted(RELEASED)[::2]),
           'my-places.txt': 'Home base\t-330000\t430000\t-900\t90\n'}
    some = sorted(RELEASED)
    shared = {'ticks.txt': ''.join(i + '\n' for i in some[:12]), 'ticks-savegame_0.txt': ''.join(i + '\n' for i in some[10:13])}
    out, total = [], 0
    for mode, kw in (('list', {}), ('ticks', {}), ('shared', {'extra': shared}), ('settings', {}), ('mouth', {}), ('old', {'extra': old}), ('death', {}),
                     ('deathkey', {'settings': lambda s: s.replace('BackKey = F9', 'BackKey = insert'), 'key': 'INSERT'}),
                     ('deathkey', {'settings': lambda s: s.replace('BackKey = F9', 'BackKey = F99'), 'key': 'F9'}),
                     ('spoilers', {'settings': lambda s: s.replace('ShowSpoilers = no', 'ShowSpoilers = yes')})):
        n, fails = run(mode, with_mouths(files) if mode == 'mouth' else files, **kw)
        total += n
        out += [f'{mode}: {f}' for f in fails]
        if stop and out:                             # a planted defect is caught: the rest would say it again
            break
    return total, out


def read(n):
    return open(os.path.join(MOD, 'Scripts', n), encoding='utf-8').read()


base = {n: read(n) for n in ('main.lua', 'places.lua')}
if '--time' in sys.argv:
    for f in run('time', base)[1]:
        print('FAIL ' + f)
    sys.exit(0)
if '--dev' in sys.argv:
    dev = open(sys.argv[sys.argv.index('--dev') + 1], encoding='utf-8').read()
    home = os.getcwd()
    with tempfile.TemporaryDirectory() as d:
        os.chdir(d)
        n, bad = run('dev', {**base, 'dev.lua': dev})
        os.chdir(home)
    print('\n'.join('FAIL ' + b for b in bad) or f'{n} checks passed')
    sys.exit(1 if bad else 0)
if '--plant' in sys.argv:
    if everything(base)[1]:
        sys.exit('the files as they are do not pass: fix that first')

    def swap(n, a, b, count=1, then=None):
        def f(files):
            for old, new in [(a, b)] + ([then] if then else []):
                assert old in files[n], old
                files[n] = files[n].replace(old, new, count)
        return f
    gone = sorted(RELEASED)[0]
    plants = {
        'every row drawn at once': swap('main.lua', 'PAGE, SHARED, SHARE_MIN = 40, 60, 3', 'PAGE, SHARED, SHARE_MIN = 4000, 6000, 3000'),
        'the list not sorted by distance': swap('main.lua', 'if not s.mine then table.sort(s.items, nearer) end', ''),
        'Enter picks any match, not the exact name': swap('main.lua', '(e.name == q and 1) or ', ''),
        'Enter picks the first match, not the nearest': swap('main.lua', 'or (rank == best.rank and e.d < best.e.d)', ''),
        'counts over the drawn rows only': swap('main.lua', 't.match = #t.hits', 't.match = math.min(#t.hits, 40)'),
        'Show more does nothing': swap('main.lua', 'r.sec.extra = (r.sec.extra or 0) + PAGE', ''),
        'new widgets on every draw': swap('main.lua', 'if not pool[i] then', 'if true then'),
        'the mouse check over every row': swap('main.lua', 'local HOVER_ROWS = 60', 'local HOVER_ROWS = 6000'),
        'a tick that stays in its group': swap('main.lua', 'local t = (f and S.ticks[e.id]) and f or s', 'local t = s'),
        'a glyph listed by its words': swap('places.lua', ', kind = "Axum glyph"', '', 500),
        'a place from 0.1.1 gone': lambda files: files.__setitem__('places.lua', re.sub(r'(?m)^\s*\{ id = "' + gone + r'".*\n', '', files['places.lua'])),
        'a place id changed': swap('places.lua', f'id = "{gone}"', 'id = "deadbeef"'),
        "what's in a crate not shown": swap('main.lua', 'if under then put(f, "holds", under) end', ''),
        'a row left over from the last text': swap('main.lua', 'for i = #rows + 1, #S.ui.pool do show(S.ui.pool[i], S.ui.pool[i].w, 1) end', ''),
        'a row that keeps quiet about landing short': swap('main.lua', 'if M then return string.format("Lands at', 'if false then return string.format("Lands at'),
        "the landing's depth in place of the thing's": swap('main.lua', 'mouthOf(p) and p.pz or p.z', 'p.z'),
        'a toast that says you are at the thing': swap('main.lua', 'elseif M then', 'elseif false then'),
        'a pasted line that keeps quiet about the heat': swap('main.lua', ', mouthAt(t.x, t.y, t.z)', ''),
        'the heat left in a row used again': swap('main.lua', 'if f.noting ~= (note ~= nil) then', 'if note and not f.noting then'),
        'a hot landing whose row keeps quiet': swap('main.lua', 'return p.h and hotRow(p.h) or nil', 'return nil'),
        'a hot landing that says nothing when you are there': swap('main.lua', 'elseif H then', 'elseif false then'),
        'a pasted line into hot water that keeps quiet': swap('main.lua', 't.hot = heatAt(t.x, t.y, t.z)', ''),
        'too hot even with the adaptation, not said': swap('main.lua', 'p.t > TOP and (', 'false and ('),
        'a click that keeps the keyboard in the list': swap('main.lua', 'S.refocusBox = 2', 'S.refocusBox = 0'),
        'the heading over the picked row cut': swap('main.lua', 'local HEAD_H = 40.0', 'local HEAD_H = 24.0'),
        # 0.3.0, the ticks 0.1.x and 0.2.0 put in one file for every new world
        'the ticks in ticks.txt lost on the click': swap('main.lua', 'else new[#new + 1] = id; S.ticks[id] = true end end', 'end end', then=('        if not there[id] then\n', '        if false then\n')),
        'the ones the save had already lost on the click': swap('main.lua', 'local there = saveTicks() and', 'S.ticks = {}; for k in pairs(took) do S.ticks[k] = true end; local there = saveTicks() and'),
        'old ticks in a world by themselves': swap('main.lua', 'S.ticks = S.tickFile and readTicks(S.tickFile) or {}', 'S.ticks = readTicks(S.tickFile or TICK_FILE)'),
        'old ticks in a new world by themselves': swap('main.lua', 'S.ticks = S.tickFile and readTicks(S.tickFile) or {}', 'S.ticks = readTicks(via == NEW_WORLD and TICK_FILE or S.tickFile or "")'),
        'no backup of ticks.txt': swap('main.lua', 'local kept = S.tickFile and aside(TICK_FILE) or nil', 'local kept = nil; os.remove(TICK_FILE)'),
        'an older backup written over': swap('main.lua', '        if f then f:close() else return', '        if f then f:close(); os.remove(to) end\n        do return'),
        'the row there after the click': swap('main.lua', '    S.shared = {}\n    local kept', '    local kept'),
        'the row with nothing in the file': swap('main.lua', '    if shared > 0 or (drawer.total > 0', '    if true or (drawer.total > 0'),
        'no row': swap('main.lua', 'if shared > 0 then rows[#rows + 1]', 'if false then rows[#rows + 1]'),
        'a list that could not be written, and the file put away all the same': swap('main.lua', '        if not there[id] then\n', '        if false then\n'),
        'a world with no name writes over the old ticks': swap('main.lua', 'return writeTicks(TICK_FILE, S.ticks, S.shared)', 'return writeTicks(TICK_FILE, S.ticks)'),
        'a new world with the ticks of the one before it': swap('main.lua', '    if fresh and next(S.ticks) then', '    if false then'),
        'a new world that loses its ticks when you are out of your body': swap('main.lua', 'if via == NEW_WORLD then S.wrote[key] = world end', ''),
        'ticks made before the save had a name, left behind': swap('main.lua', 'S.worldKey == "all" and S.world == world and S.ticks or {}', '{}'),
        "a guest taken for one of his own saves": swap('main.lua', '    if S.auth then key, via = worldKey(); key = key or "all" end', '    key, via = worldKey(); key = key or "all"'),
        "a guest's ticks in the old shared file": swap('main.lua', '    local key, via = GUEST, "you\'re a guest here"', '    local key, via = "all", nil'),
        "a guest's list that he has to ask for": swap('main.lua', 'S.ticks = S.tickFile and readTicks(S.tickFile) or {}', 'S.ticks = S.tickFile and key ~= GUEST and readTicks(S.tickFile) or {}'),
        "a guest without the row": swap('main.lua', 'else S.shared = readTicks(TICK_FILE) end', 'else S.shared = key ~= GUEST and readTicks(TICK_FILE) or {} end'),
        "a world of your own with the guest list in it": swap('main.lua', '    S.ticks = S.tickFile and readTicks(S.tickFile) or {}\n', '    S.ticks = S.tickFile and readTicks(S.tickFile) or {}\n    for id in pairs(readTicks(MODDIR .. "ticks-guest.txt")) do S.ticks[id] = true end\n'),
        "a guest's list given to a nameless world": swap('main.lua', 'key = key or "all" end', 'key = key or GUEST end'),
        'not known yet, and taken for a guest': swap('main.lua', '    if S.auth == nil then return false end\n', ''),
        'not known yet, and taken for the host': swap('main.lua', '    if fine and gm then return true end\n    return nil\n', '    return true\n'),
        'a tick before it is known': swap('main.lua', '    if unsettled() then return end\n    local k = r.e.id', '    local k = r.e.id'),
        'the open panel not told when it is known': swap('main.lua', '    if S.open and S.ui then\n        measure(', '    if false then\n        measure('),
        'never asked again': swap('main.lua', '        S.auth = hosting(p)\n        settle(l)\n        if S.death', '        if S.death'),
        'the ticks of the world you left, shown in the next': swap('main.lua', '    S.auth, S.ticks, S.shared, S.owe = nil, {}, {}, nil\n', ''),
        "a guest's death file": swap('main.lua', 'return S.auth and S.worldKey and S.worldKey ~= "all"', 'return S.worldKey and S.worldKey ~= "all"'),
        # 0.3.0, settings.txt is the player's
        'no settings.txt where there is none': swap('main.lua', '    elseif code == 2 then', '    elseif false then'),
        "the player's settings.txt written over": swap('main.lua', '    elseif code == 2 then', '    end\n    if true then'),
        'one that is in use written over': swap('main.lua', '    elseif code == 2 then', '    elseif true then'),
        'his key not read': swap('main.lua', 'if k and v and v ~= "" then SET[k] = v end', ''),
        'no word when it cannot be written': swap('main.lua', 'else log("settings.txt isn\'t there and can\'t be written: the usual keys, F7 and F9") end', 'end'),
        # 0.3.0, where you died
        'one death for every save': swap('main.lua', '(MODDIR .. "death-" .. S.worldKey .. ".txt")', '(MODDIR .. "death-savegame_0.txt")'),
        'a death that is not written down': swap('main.lua', '    writeLines(path, L)\nend\n\nlocal function count(', 'end\n\nlocal function count('),
        'a death that stays after you have been back': swap('main.lua', '    keepDeath(nil)\n    S.tell, S.lastDest = nil, nil', '    S.tell, S.lastDest = nil, nil'),
        'the first death kept, not the last': swap('main.lua', 'local function noteDeath(p)\n', 'local function noteDeath(p)\n    if S.death then return end\n'),
        'dead again before you were up, missed': swap('main.lua', 'elseif not S.dead or S.dead.moved then', 'elseif not S.dead then'),
        'the Return spot lost to the trip back': swap('main.lua', 'if not (dest.death and S.back) then S.back = from end', 'S.back = from'),
        'down and helped up counted as a death': swap('main.lua', 'elseif left then S.low = nil;', 'elseif left then died(p, {}, "up again");'),
        'the line while you are still dead': swap('main.lua', 'local up = awake and', 'local up = true or'),
        'the line the moment you wake up, behind the respawn screen': swap('main.lua', 'local UP_TICKS = 30', 'local UP_TICKS = 1'),
        'the line on the respawn screen of a co-op host': swap('main.lua', 'and 600 or 100))', 'and 10 or 10))'),
        'no button': swap('main.lua', 'S.ui.deathBtn:SetVisibility(d and 0 or 1)', 'S.ui.deathBtn:SetVisibility(1)'),
        'the button under the list': swap('main.lua', '    vadd(vb, deathBtn, M(0, 0, 0, 8))\n', '    S.late = function() vadd(vb, deathBtn, M(0, 0, 0, 8)) end\n', then=('    vadd(vb, list, M(0, 0, 0, 8), true)\n', '    vadd(vb, list, M(0, 0, 0, 8), true)\n    S.late()\n')),
        'the button there after you have been back': swap('main.lua', 'local d = S.auth and S.death or nil\n    if d then setText', 'local d = S.auth and S.death or S.was; S.was = d\n    if d then setText'),
        'the panel over a window of the game': swap('main.lua', 'if gameWindow(pc) then toast("Close the game\'s menu', 'if false then toast("Close the game\'s menu'),
        'a trip with a window of the game open': swap('main.lua', 'if gameWindow(pc) then toast("Close', 'if false then toast("Close'),
        'a window only known by its cursor': swap('main.lua', 'shown == true and not S.open) or isPaused(pc)', 'shown == true and not S.open)'),
        'a window only known by the pause': swap('main.lua', '(ok and shown == true and not S.open) or isPaused(pc)', 'isPaused(pc)'),
        "our own panel taken for one of the game's": swap('main.lua', 'if isPaused(pc) then S.owe = true else gameInput(pc) end', ''),
        'the input taken from a window opened on the way': swap('main.lua', 'if S.open or gameWindow(pc) then return end', ''),
        'a landing judged while the world stands still': swap('main.lua', 'if p and isPaused(p) then return end', ''),
        'the pause menu without a cursor after Esc in the panel': swap('main.lua', 'if isPaused(pc) then S.owe = true else gameInput(pc) end', 'gameInput(pc)'),
        'the input taken from a window opened after the respawn': swap('main.lua', '        if pc and not gameWindow(pc) then gameInput(pc) end\n    end\n    if S.toastLeft', '        if pc then gameInput(pc) end\n    end\n    if S.toastLeft'),
        'a keyboard that never comes back after the pause menu': swap('main.lua', 'if isPaused(pc) then S.owe = true else', 'if isPaused(pc) then else'),
        'a keyboard that never comes back after a death in the panel': swap('main.lua', 'if D.shut then S.owe = true end', ''),
        'the keyboard taken from the panel opened again': swap('main.lua', 'if S.owe and not S.open then', 'if S.owe then'),
        'a trip off the bed that holds you': swap('main.lua', 'if heldBy(p) then toast(', 'if false then toast('),
        'the way back promised while the key goes to the death': swap('main.lua', '((S.auth and S.death) and " goes to', '(false and " goes to'),
        'the line always says F9': swap('main.lua', '"Press " .. SET.BackKey .. " to go', '"Press F9 to go'),
        'the button always says F9': swap('main.lua', 'SET.BackKey .. "  Back to where you died"', '"F9  Back to where you died"'),
        'a key that does not exist, named': swap('main.lua', 'if not Key[SET[k]] then log(', 'if false then log('),
        'hot water not on the line': swap('main.lua', 'if d.heat then more[#more + 1]', 'if false then more[#more + 1]'),
        'hot water not on the button': swap('main.lua', 'if d.heat then s = s .. "\\n"', 'if false then s = s .. "\\n"'),
        'hot water not said when you are there': swap('main.lua', '(dest.heat and (hotHere(dest.heat) .. "  ") or "") .. deep', '"" .. deep'),
        'a cool landing called hot because the death was': swap('main.lua', 'if how == "list" then warm = s.h elseif how == "round" or (how == "way" and not warm) then warm = heat end', 'warm = heat'),
        "the water you left taken for this place's": swap('main.lua', 'if S.at and apart(l, S.at) > JUMP then S.water, S.still = nil, l end', ''),
        'a landing in hot water not called hot': swap('main.lua', ' or (how == "way" and not warm)', ''),
        "a death before the first stroke, with the last place's water": swap('main.lua', 'S.still and 0 or math.max(', 'math.max('),
        'a nameless save that keeps its death for the next world': swap('main.lua', 'S.worldKey, S.death, S.slotAsks = nil, nil, nil, nil, nil, nil, nil, nil', 'S.slotAsks = nil, nil, nil, nil, nil, nil'),
        'a new world whose save is not known': swap('main.lua', 'if v ~= "" and v ~= "Empty" then', 'if false then'),
        'a new world with the death of the one before it': swap('main.lua', '    elseif fresh then keepDeath(nil)', '    elseif false then keepDeath(nil)'),
        'a health reading gone wrong shuts the mod for good': swap('main.lua', 'S.low, S.deaf = nil, true', ''),
        'hot water forgotten in the file': swap('main.lua', 'if d.heat then L[#L + 1]', 'if false then L[#L + 1]'),
        'past what the adaptation takes, not said': swap('main.lua', 'h > TOP and ", too hot', 'false and ", too hot'),
        'deep and no word about air': swap('main.lua', 'local DEEP = 200', 'local DEEP = 2000'),
        'on top of the box': swap('main.lua', 'local NEAR, FAR = 250, 1200', 'local NEAR, FAR = 0, 1200'),
        'with your back to it': swap('main.lua', 'math.deg(math.atan(a.y - s.y, a.x - s.x))', 'math.deg(math.atan(s.y - a.y, s.x - a.x))'),
        "beside somebody else's box": swap('main.lua', 'if whose and mine and whose ~= mine then return end', ''),
        "the game's unstuck counted as a death": swap('main.lua', '(R.why or ""):find("Unstuck", 1, true)', 'false'),
        'the respawn judged as a landing that failed': swap('main.lua', 'local function dropTrip()', 'local function dropTrip() if true then return end'),
        'a world left by the menu, not noticed': swap('main.lua', 'if not isA(p, VEHICLE) then leftWorld(); return end', 'if not isA(p, VEHICLE) then return end'),
        'a blocked spot and no other tried': swap('main.lua', 'while not ok and why == "blocked" do', 'while false do'),
        'shoved out and no other tried': swap('main.lua', 'local other = nextSpot(P.dest)', 'local other = nil'),
        'set down before the floor is there': swap('main.lua', 'if P.dest.floor and not P.ground then', 'if false then'),
        'a spot behind a wall': swap('main.lua', 'local function clear(s, x, y, z) return solid(p, s, { x = x, y = y, z = z }) == false end', 'local function clear() return true end'),
        'a name the game no longer has stops the watch': swap('main.lua', '    local ok, v = pcall(function()\n        local h = p.HealthSetComponent\n        if alive(h) then return h:IsAlive() end\n    end)', '    local ok, v = true, p.HealthSetComponent:IsAlive()'),
        'only the record, never the move': swap('main.lua', 'if L.last and apart(l, L.last) > 2000 then', 'if false then'),
        'swimming back does not count': swap('main.lua', 'elseif d.away and m < 500 then', 'elseif false then'),
        'a guest promised a way back': swap('main.lua', '    if not S.auth then return end\n    if S.worldKey', '    S.auth = true\n    if S.worldKey'),
        'every object walked through while you play': swap('main.lua', 'S.water = waterOf(p) end', 'S.water = waterOf(p); thingsNear(p, l) end'),
        'no line after a restart': swap('main.lua', 'S.death and { t = 0, from = l } or nil end', 'nil end'),
        'the line behind the loading screen': swap('main.lua', 'if T.now or step >= 50 or', 'if T.now or step >= 0 or'),
        'the panel left open over the respawn screen': swap('main.lua', '        if S.open then closePanel() end\n        dropTrip()\n        log("down at', '        dropTrip()\n        log("down at', then=('    if shut then ', '    if false then ')),
        'saved spots named after a stool': swap('main.lua', 'local SMALL = { base = true, decor = true, supplies = true, materials = true }', 'local SMALL = {}'),
    }
    red = 0
    for name, fn in plants.items():
        files = dict(base)
        fn(files)
        bad = everything(files, stop=True)[1]
        print(('RED   ' if bad else 'GREEN ') + name + (f'  ({bad[0][:140]})' if bad else '  <- a check that cannot fail'))
        red += bool(bad)
    print(f'{red} of {len(plants)} planted defects caught')
    sys.exit(0 if red == len(plants) else 1)

total, bad = everything(base)
for b in bad:
    print('FAIL ' + b)
print(f'{total} checks passed, {len(bad)} failed')
sys.exit(1 if bad else 0)
