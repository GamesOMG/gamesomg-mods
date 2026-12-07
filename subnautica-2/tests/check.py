"""Offline checks for GamesOMG Teleport (Subnautica 2). The game is never started.

    python -I tests/check.py            the checks: exit 0 = all green
    python -I tests/check.py --plant    proof the checks can fail: each planted defect must turn one red

What runs in the game instead (no Lua interpreter outside it): the mod's pure functions (the /tp parser, the save-slot
reader, depth and distance text, spoiler names, every place's landing) are checked by the test harness's `selftest`
command in UE4SS's own Lua, during a sitting; its line `SELFTEST <passed> <failed>` lands in gomg_survey.txt.
"""
import math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(HERE)
MOD = os.path.join(TOP, 'GamesOMGTeleport')

# keys Subnautica 2 binds itself, read from all its input mapping contexts (IMC_*), build 26494769 (2026-12-02), the same on
# Tar Trek Hotfix 1, build 26960618 (2026-12-07):
# F1 reset settings (UI), F5 / F6 buffer views, F8 in-game feedback, F10 debug settings
GAME_KEYS = {'F1', 'F5', 'F6', 'F8', 'F10'}
SEA = (-390000, -90000, 280000, 500000, -120000, 20000)     # main.lua's SEA: x0 x1 y0 y1 zlo zhi


def read(p):
    return open(p, encoding='utf-8').read()


def checks(files):
    bad = []
    main, places, settings, changelog = files['main'], files['places'], files['settings'], files['changelog']
    m = re.search(r'local VERSION = "([0-9.]+)"', main)
    if not m:
        bad.append('main.lua has no VERSION')
    elif not re.search(r'(?m)^## ' + re.escape(m.group(1)) + r'\b', changelog):
        bad.append(f'CHANGELOG.md has no section for {m.group(1)}')
    for k, v in re.findall(r'(?m)^\s*(PanelKey|BackKey)\s*=\s*(\S+)', settings):
        if v.upper() in GAME_KEYS:
            bad.append(f'settings.txt {k} = {v}: the game already uses {v}')
    code = re.sub(r'--[^\n]*', '', main)          # the code, not its comments (the header names the map's URL)
    for word in ('http', 'socket', 'GetClipboard', 'ClipboardPaste', 'os.execute', 'io.popen'):
        if word in code:
            bad.append(f'main.lua uses {word}: no network calls, no clipboard reads, no shell')
    groups = set(re.findall(r'\{ id = "([a-z]+)", label = "', places))
    rows = re.findall(r'(?m)^\s*\{ id = "([0-9a-f]{8})", g = "([a-z]+)", (.*) \},$', places)
    if not rows:
        bad.append('places.lua has no rows')
    seen = set()
    for pid, g, rest in rows:
        if pid in seen:
            bad.append(f'place {pid} twice')
        seen.add(pid)
        if g not in groups:
            bad.append(f'place {pid} in group {g}, which the list does not declare')
        num = {k: float(v) for k, v in re.findall(r'\b(x|y|z|yaw|px|py|pz) = (-?[\d.]+)', rest)}
        if not all(k in num for k in ('x', 'y', 'z', 'yaw', 'px', 'py', 'pz')):
            bad.append(f'place {pid} lacks a coordinate')
            continue
        if not re.search(r'\bn = "[^"]+"', rest):
            bad.append(f'place {pid} has no name')
        off = math.dist((num['x'], num['y'], num['z']), (num['px'], num['py'], num['pz']))
        if off < 150:
            bad.append(f'place {pid} lands {off:.0f} cm from the thing: a landing is beside it, never on it')
        if num['z'] > 0:
            bad.append(f'place {pid} lands above the sea')
        if not (SEA[0] <= num['x'] <= SEA[1] and SEA[2] <= num['y'] <= SEA[3] and SEA[4] <= num['z'] <= SEA[5]):
            bad.append(f'place {pid} lands outside the sea the /tp parser accepts')
    return bad, len(rows), 'PROVISIONAL' in places


def load():
    return {'main': read(os.path.join(MOD, 'Scripts', 'main.lua')), 'places': read(os.path.join(MOD, 'Scripts', 'places.lua')),
            'settings': read(os.path.join(MOD, 'settings.txt')), 'changelog': read(os.path.join(TOP, 'CHANGELOG.md'))}


if '--plant' in sys.argv:
    base = load()
    first = re.search(r'(?m)^\s*\{ id = "[0-9a-f]{8}".*$', base['places']).group(0)
    pid = re.search(r'id = "([0-9a-f]{8})"', first).group(1)
    px = re.search(r'px = (-?[\d.]+), py = (-?[\d.]+), pz = (-?[\d.]+)', first)

    def on_thing(f):
        line = re.sub(r'\bx = -?[\d.]+, y = -?[\d.]+, z = -?[\d.]+', f'x = {px.group(1)}, y = {px.group(2)}, z = {px.group(3)}', first)
        f['places'] = f['places'].replace(first, line)

    plants = {
        'a landing on the thing': on_thing,
        'F8 as the back key': lambda f: f.__setitem__('settings', f['settings'].replace('BackKey = F9', 'BackKey = F8')),
        'a network call': lambda f: f.__setitem__('main', f['main'] + '\nlocal u = "http://example.invalid"\n'),
        'a version with no changelog': lambda f: f.__setitem__('main', re.sub(r'local VERSION = "[0-9.]+"', 'local VERSION = "9.9.9"', f['main'])),
        'a place twice': lambda f: f.__setitem__('places', f['places'].replace(first, first + '\n' + first)),
        'a landing above the sea': lambda f: f.__setitem__('places', f['places'].replace(first, re.sub(r'\bz = -?[\d.]+', 'z = 500', first, count=1))),
        'an undeclared group': lambda f: f.__setitem__('places', f['places'].replace(first, re.sub(r'g = "[a-z]+"', 'g = "nowhere"', first, count=1))),
    }
    red = 0
    before = set(checks(base)[0])
    for name, fn in plants.items():
        f = dict(base)
        fn(f)
        b = [x for x in checks(f)[0] if x not in before]       # caught = a failure the clean files don't have
        print(('RED   ' if b else 'GREEN ') + name + (f'  ({b[0]})' if b else '  <- a check that cannot fail'))
        red += 1 if b else 0
    print(f'{red} of {len(plants)} planted defects caught')
    sys.exit(0 if red == len(plants) else 1)

bad, n, prov = checks(load())
for b in bad:
    print('FAIL ' + b)
print(f'{n} places checked, {len(bad)} problems' + ('  (places.lua is PROVISIONAL: the UI-test list, never released)' if prov else ''))
sys.exit(1 if bad else 0)
