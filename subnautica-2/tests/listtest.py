"""The panel's list, run in a real Lua 5.4 outside the game: main.lua and places.lua as they ship, against a stand-in for the
engine (fake_ue.lua). It proves what is listed, in what order, what Enter and the mouse do, the Found drawer, My places and
files from an older version. It does not prove how the game draws it or how long that takes: that is the in-game `bench`.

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


def run(mode, files, settings=None, extra=None):
    top = tempfile.mkdtemp(prefix='sn2list-').replace('\\', '/')
    try:
        os.makedirs(top + '/Scripts')
        for n, text in files.items():
            open(f'{top}/Scripts/{n}', 'w', encoding='utf-8', newline='\n').write(text)
        s = open(os.path.join(MOD, 'settings.txt'), encoding='utf-8').read()
        open(top + '/settings.txt', 'w', encoding='utf-8').write(settings(s) if settings else s)
        for n, text in (extra or {}).items():
            open(f'{top}/{n}', 'w', encoding='utf-8', newline='\n').write(text)
        L = LuaRuntime(unpack_returned_tuples=True, encoding='utf-8')
        g = L.globals()
        g.MODE, g.MODDIR, g.FAKE, g.SPOILED = mode, top, os.path.join(HERE, 'fake_ue.lua').replace('\\', '/'), mode == 'spoilers'
        try:
            n, fails = L.execute(open(os.path.join(HERE, 'list_test.lua'), encoding='utf-8').read())
            return n, list(fails.values())
        except Exception as e:                       # a crash is a failure, with its line
            return 0, ['the run stopped: ' + str(e).split('\n')[0][:200]]
    finally:
        shutil.rmtree(top, ignore_errors=True)


def everything(files):
    old = {'ticks-savegame_0.txt': ''.join(i + '\n' for i in sorted(RELEASED)[::2]),
           'my-places.txt': 'Home base\t-330000\t430000\t-900\t90\n'}
    out, total = [], 0
    for mode, kw in (('list', {}), ('ticks', {}), ('old', {'extra': old}),
                     ('spoilers', {'settings': lambda s: s.replace('ShowSpoilers = no', 'ShowSpoilers = yes')})):
        n, fails = run(mode, files, **kw)
        total += n
        out += [f'{mode}: {f}' for f in fails]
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

    def swap(n, a, b, count=1):
        def f(files):
            assert a in files[n], a
            files[n] = files[n].replace(a, b, count)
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
        "what's in a crate not shown": swap('main.lua', 'if p.c then put(f, "holds", p.c) end', ''),
        'a row left over from the last text': swap('main.lua', 'for i = #rows + 1, #S.ui.pool do show(S.ui.pool[i], S.ui.pool[i].w, 1) end', ''),
        'saved spots named after a stool': swap('main.lua', 'local SMALL = { base = true, decor = true, supplies = true, materials = true }', 'local SMALL = {}'),
    }
    red = 0
    for name, fn in plants.items():
        files = dict(base)
        fn(files)
        bad = everything(files)[1]
        print(('RED   ' if bad else 'GREEN ') + name + (f'  ({bad[0][:140]})' if bad else '  <- a check that cannot fail'))
        red += bool(bad)
    print(f'{red} of {len(plants)} planted defects caught')
    sys.exit(0 if red == len(plants) else 1)

total, bad = everything(base)
for b in bad:
    print('FAIL ' + b)
print(f'{total} checks passed, {len(bad)} failed')
sys.exit(1 if bad else 0)
