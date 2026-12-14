"""Offline checks for GamesOMG Teleport (Subnautica 2). The game is never started.

    python -I tests/check.py            the checks: exit 0 = all green
    python -I tests/check.py --plant    proof the checks can fail: each planted defect must turn one red

The panel's list itself (order, pages, search, ticks, files from an older version) runs in a real Lua 5.4 in listtest.py.
What only the game can check: the test harness's `selftest` (the same functions in UE4SS's own Lua, every place's landing) and
`bench` (what the panel costs), during a sitting; their lines land in gomg_survey.txt.
"""
import math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(HERE)
MOD = os.path.join(TOP, 'GamesOMGTeleport')

# keys Subnautica 2 binds itself, read from all its input mapping contexts (IMC_*), build 26494769 (2026-12-02), the same on
# Tar Trek Hotfix 1, build 26960618 (2026-12-07):
# F1 reset settings (UI), F5 / F6 buffer views, F8 in-game feedback, F10 debug settings
GAME_KEYS = {'F1', 'F5', 'F6', 'F8', 'F10'}
# the panel's headings, in their order: a heading that goes missing takes its places with it
HEADINGS = ['places', 'signals', 'spires', 'caves', 'air', 'story', 'glyphs', 'bloom', 'supplies', 'materials', 'blueprints', 'base', 'decor']
SECRET = {'signals', 'story', 'glyphs'}                     # listed by kind while spoilers are off, so every row needs one
FAR = 2500                                                  # cm: a landing further off than this is not "beside" it, so its row must say so
WAYS = ['north', 'northeast', 'east', 'southeast', 'south', 'southwest', 'west', 'northwest']
SEA = (-390000, -90000, 280000, 500000, -120000, 20000)     # main.lua's SEA: x0 x1 y0 y1 zlo zhi


def read(p):
    return open(p, encoding='utf-8').read()


# the Graveyard's water, read in the game 2026-12-13 (gamesomg-site tools/sn2-map/hotwater.py): three boxes set 85 °C and fall off over
# 45 m at their sides, so the water passes 50 °C 20.8 m inside each
SEA85 = [(-277521, 441862, -8938, 18030, 17488, 13244), (-300646, 443816, -8938, 16383, 15183, 13244), (-296671, 457148, -8938, 17965, 8846, 13244)]


def graveyard(x, y, z):
    """how far inside the 50 °C line a point is, in cm (negative: outside)"""
    return max(min(b[3] - abs(x - b[0]), b[4] - abs(y - b[1]), b[5] - abs(z - b[2])) for b in SEA85) - 2077


def checks(files):
    bad = []
    main, places, changelog = files['main'], files['places'], files['changelog']
    # settings.txt is the player's: main.lua writes it when there is none, and it is in no zip (an update would go over his keys)
    settings = re.search(r'(?s)local SETTINGS = \[\[\n(.*?)\]\]', main)
    settings = settings.group(1) if settings else ''
    usual = dict(re.findall(r'(\w+) = "(\w+)"', (re.search(r'(?m)^local SET = \{(.*)\}$', main) or [0, ''])[1]))
    if not usual or dict(re.findall(r'(?m)^(\w+) = (\w+)$', settings)) != usual:
        bad.append("the settings.txt main.lua writes doesn't hold the usual keys it runs on without one")
    if 'settings.txt' in files['shipped']:
        bad.append('a settings.txt in the mod folder: an update would put it over the one the player has')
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
    heads = re.findall(r'\{ id = "([a-z]+)", label = "([^"]*)"', places)
    groups = {h[0] for h in heads}
    if 'PROVISIONAL' not in places and [h[0] for h in heads] != HEADINGS:
        bad.append(f'the headings are {[h[0] for h in heads]}, not {HEADINGS}')
    if len({h[1] for h in heads}) != len(heads):
        bad.append('two headings with one label')
    rows = re.findall(r'(?m)^\s*\{ id = "([0-9a-f]{8})", g = "([a-z]+)", (.*) \},$', places)
    if not rows:
        bad.append('places.lua has no rows')
    seen, used = set(), {}
    mouths = {m[0]: m[1] for m in re.findall(r'(?m)^  ([a-z]+) = \{ (n = "[^"]+") \},$', places)}
    at_mouth = set()
    for pid, g, rest in rows:
        if pid in seen:
            bad.append(f'place {pid} twice')
        seen.add(pid)
        used[g] = used.get(g, 0) + 1
        if g in SECRET and not re.search(r'\bkind = "[^"]+"', rest):
            bad.append(f'place {pid} ({g}) has no kind: its title would show with spoilers off')
        if g not in groups:
            bad.append(f'place {pid} in group {g}, which the list does not declare')
        num = {k: float(v) for k, v in re.findall(r'\b(x|y|z|yaw|px|py|pz) = (-?[\d.]+)', rest)}
        if not all(k in num for k in ('x', 'y', 'z', 'yaw', 'px', 'py', 'pz')):
            bad.append(f'place {pid} lacks a coordinate')
            continue
        if not re.search(r'\bn = "[^"]+"', rest):
            bad.append(f'place {pid} has no name')
        off = math.dist((num['x'], num['y'], num['z']), (num['px'], num['py'], num['pz']))
        M = re.search(r'\bm = "([a-z]+)", swim = (\d+), to = "([a-z]*)", dn = (-?\d+), t = \d+\b', rest)
        if off > FAR and not M:
            bad.append(f'place {pid} lands {off / 100:.0f} m from the thing and its row does not say so')
        if ' m = "' in rest and (not M or M.group(1) not in mouths):
            bad.append(f'place {pid} lands at a mouth the list does not describe, or says only half of it')
        elif M:
            at_mouth.add(M.group(1))
            e, n, dn = num['px'] - num['x'], num['y'] - num['py'], round((num['z'] - num['pz']) / 100)
            to = '' if math.hypot(e, n) < 1000 else WAYS[round(math.degrees(math.atan2(e, n)) / 45) % 8]
            if M.group(3) != to or abs(int(M.group(4)) - dn) > 1:
                bad.append(f'place {pid} says {M.group(3) or "below"}, {M.group(4)} m down: it is {to or "below"}, {dn} m down')
            if int(M.group(2)) < off / 100 - 3:
                bad.append(f'place {pid} says {M.group(2)} m to swim, shorter than the {off / 100:.0f} m straight line')
        # hot water: a landing in it says so, with a number Heat Tolerance takes (over 100 nobody lands), and no cool one claims it
        H = re.search(r'\bh = (\d+)\b', rest)
        deg = int(H.group(1)) if H else 0
        inside = graveyard(num['x'], num['y'], num['z'])
        if H and not 50 <= deg <= 100:
            bad.append(f'place {pid} lands in water of {deg} °C: 50 to 100 is what a row may say, over 100 there is no landing')
        if inside > 150 and not H:
            bad.append(f"place {pid} lands in the Graveyard's 85 °C water and its row does not say so")
        if inside < -150 and H:
            bad.append(f'place {pid} says {deg} °C, outside the Graveyard, where the game reads 20')
        if off < 150:
            bad.append(f'place {pid} lands {off:.0f} cm from the thing: a landing is beside it, never on it')
        if num['z'] > 0:
            bad.append(f'place {pid} lands above the sea')
        if not (SEA[0] <= num['x'] <= SEA[1] and SEA[2] <= num['y'] <= SEA[3] and SEA[4] <= num['z'] <= SEA[5]):
            bad.append(f'place {pid} lands outside the sea the /tp parser accepts')
    for m in sorted(set(mouths) - at_mouth):
        bad.append(f'mouth {m} has no places')
    for g in sorted(groups - set(used)):
        bad.append(f'heading {g} has no places')
    # a released place keeps its id for good: players' tick files are lists of ids
    gone = [i for i in files['released'].split() if i not in seen]
    if gone:
        bad.append(f'{len(gone)} places of a released version are gone ({", ".join(gone[:4])}): their ticks would be lost')
    # the panel draws pages, never the whole list (listtest.py proves what they hold)
    for name, most in (('PAGE', 60), ('HOVER_ROWS', 100)):
        n = re.search(r'local ' + name + r'\b[^=\n]*= (\d+)', code)
        if not n or int(n.group(1)) > most:
            bad.append(f'main.lua: {name} is {n.group(1) if n else "missing"}, at most {most}')
    # the words players read: no count of places (it moves with every version), no "free, no account"
    total = len(rows)
    for doc in ('readme', 'changelog'):
        text = files[doc]
        if doc == 'changelog':                              # its newest section; the old ones are history
            text = re.split(r'(?m)^## ', text)[1]
        for n in {f'{total}', f'{total:,}'}:
            if re.search(r'(?<![\d.,])' + re.escape(n) + r'(?![\d])', text):
                bad.append(f'{doc} counts the places ({n}): the next version makes it wrong')
        own = re.sub(r'(?m)^>.*$', '', text)                # Jason's line about AI is a quote and stays as he wrote it
        if re.search(r'(?i)\bno account|\bfree, ', own):
            bad.append(f'{doc} says "free" or "no account"')
    return bad, len(rows), 'PROVISIONAL' in places


def load():
    return {'main': read(os.path.join(MOD, 'Scripts', 'main.lua')), 'places': read(os.path.join(MOD, 'Scripts', 'places.lua')),
            'shipped': sorted(os.listdir(MOD)), 'changelog': read(os.path.join(TOP, 'CHANGELOG.md')),
            'readme': read(os.path.join(TOP, 'README.md')), 'released': read(os.path.join(HERE, 'released-ids.txt'))}


def with_mouth(f):
    """the list with one made-up thing landing at a made-up mouth, so these checks are tested before the list has real ones"""
    row = ('  { id = "feed0001", g = "story", n = "T", kind = "Blackbox", m = "hotx", swim = 85, to = "southeast", dn = 62, t = 100, h = 85, a = "A", k = "k", '
           'x = -300038, y = 453262, z = -15767, yaw = 45, px = -298000, py = 455300, pz = -21967 },\n')
    f['places'] = f['places'].replace(' places = {\n', ' mouths = {\n  hotx = { n = "a mouth" },\n },\n places = {\n' + row, 1)
    return f


if '--plant' in sys.argv:
    base = with_mouth(load())
    if [b for b in checks(base)[0] if 'feed0001' in b or 'hotx' in b]:
        sys.exit('the made-up mouth row does not pass: fix that first')
    first = next(r for r in re.findall(r'(?m)^\s*\{ id = "[0-9a-f]{8}".*$', base['places']) if ' m = "' not in r)
    pid = re.search(r'id = "([0-9a-f]{8})"', first).group(1)
    cool = next(r for r in re.findall(r'(?m)^\s*\{ id = "[0-9a-f]{8}".*$', base['places']) if ' h = ' not in r and ' a = "Shallows"' in r)
    px = re.search(r'px = (-?[\d.]+), py = (-?[\d.]+), pz = (-?[\d.]+)', first)

    def on_thing(f):
        line = re.sub(r'\bx = -?[\d.]+, y = -?[\d.]+, z = -?[\d.]+', f'x = {px.group(1)}, y = {px.group(2)}, z = {px.group(3)}', first)
        f['places'] = f['places'].replace(first, line)

    old = base['released'].split()[0]

    def without(files, pattern):
        files['places'] = re.sub(pattern, '', files['places'])

    plants = {
        'a released place gone': lambda f: without(f, r'(?m)^\s*\{ id = "' + old + r'".*\n'),
        'a released place under a new id': lambda f: f.__setitem__('places', f['places'].replace(old, 'deadbeef')),
        'a glyph without its kind': lambda f: f.__setitem__('places', f['places'].replace(', kind = "Axum glyph"', '', 1)),
        'a heading gone with its places': lambda f: (without(f, r'(?m)^\s*\{ id = "[0-9a-f]{8}", g = "bloom".*\n'), without(f, r'(?m)^\s*\{ id = "bloom".*\n')),
        'a heading with nothing in it': lambda f: without(f, r'(?m)^\s*\{ id = "[0-9a-f]{8}", g = "bloom".*\n'),
        'every row on one page': lambda f: f.__setitem__('main', f['main'].replace('SHARE_MIN = 40,', 'SHARE_MIN = 4000,')),
        'a count of the places in the README': lambda f: f.__setitem__('readme', f['readme'] + f'\nAll {checks(base)[1]:,} places.\n'),
        '"free, no account" in the README': lambda f: f.__setitem__('readme', f['readme'] + '\nFree, no account.\n'),
        'a landing far off that does not say so': lambda f: f.__setitem__('places', f['places'].replace(' m = "hotx", swim = 85, to = "southeast", dn = 62, t = 100,', '')),
        'a landing in hot water that does not say so': lambda f: f.__setitem__('places', f['places'].replace(' h = 85, a = "A"', ' a = "A"')),
        'a landing in water nothing protects from': lambda f: f.__setitem__('places', f['places'].replace(' h = 85, a = "A"', ' h = 112, a = "A"')),
        'a cool landing called hot': lambda f: f.__setitem__('places', f['places'].replace(cool, cool.replace(', a = "', ', h = 85, a = "', 1))),
        'the wrong way to it': lambda f: f.__setitem__('places', f['places'].replace('to = "southeast"', 'to = "northwest"')),
        'the wrong depth': lambda f: f.__setitem__('places', f['places'].replace('dn = 62', 'dn = 6')),
        'a swim shorter than the straight line': lambda f: f.__setitem__('places', f['places'].replace('swim = 85', 'swim = 8')),
        'a mouth that is not described': lambda f: f.__setitem__('places', f['places'].replace('  hotx = {', '  other = {')),
        'a landing on the thing': on_thing,
        'F8 as the back key': lambda f: f.__setitem__('main', f['main'].replace('BackKey = F9\n', 'BackKey = F8\n')),
        'a settings.txt that would ship': lambda f: f.__setitem__('shipped', f['shipped'] + ['settings.txt']),
        'a written settings.txt with other keys than the mod runs on': lambda f: f.__setitem__('main', f['main'].replace('PanelKey = F7\n', 'PanelKey = HOME\n')),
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
