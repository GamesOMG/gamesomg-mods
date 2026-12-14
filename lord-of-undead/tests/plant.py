"""plant.py: proves the panel's checks can fail. For each line below it breaks ONE thing in a copy of src/, builds the tests
against that copy and wants the named check to go red. A break nobody notices = exit 1.

  python tests/plant.py [part of a label]      a few minutes for all; needs the .NET SDK, never the game

Works in folders of its own under the system's temp folder and removes them at the end. The repo is only read."""
import os, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
P, R, T, B, W, L = 'Panel.cs', 'PlaceRows.cs', 'Ticks.cs', 'Behaviour.cs', 'World.cs', 'Places.cs'

# (file, what is there, what the break puts there, the check that must fail: the start of its words)
PLANTS = [
    # the list
    (R, 'layers.Add(by[p.Layer] = l = new', 'layers.Insert(0, by[p.Layer] = l = new', "nothing typed: the map's headings"),
    (R, 'return "Loot";', 'return "Treasure";', "the headings sit under the map's four groups"),
    (R, 'bool o = open.Contains(l.Key);', 'bool o = true;', 'every heading starts folded'),
    (R, 'Count = f + " / " + l.Places.Count + " found"', 'Count = l.Places.Count + " found"', 'each heading has its found / all count'),
    (R, 'if (total == 0) return rows;', '', 'nothing ticked: no Found drawer'),
    (P, 'for (int i = top; i < end; i++) { if (DrawRow(', 'for (int i = top; i < rows.Count; i++) { if (DrawRow(', '1920x1080: only the rows that fit are drawn'),
    (P, 'for (int i = top; i < end; i++) { if (DrawRow(', 'for (int i = top; i < end - 2; i++) { if (DrawRow(', '1920x1080: no row that fits is left out'),
    (P, 'Tex(new Rect(x + inset, y + 4 * scale, 18 * scale', 'if (i % 2 == 0) Tex(new Rect(x + inset, y + 4 * scale, 18 * scale', '1920x1080: a tick box on every place drawn'),
    (R, 'return Math.Min(t, Math.Max(0, h.Count - 1));', 'return Math.Max(0, t - 3);', '1920x1080: the wheel reaches the last place'),
    (P, 'else if (r.Folds && !(below && r.Open)) Fold(hit);', '', 'opened: all its places'),
    # ticking
    (P, 'else if (r.P != null) OnGo?.Invoke(r.P.Target, r.P.Title);\n            else if (r.Folds', 'else if (r.P != null) { ticks.Toggle(r.P.Id); OnGo?.Invoke(r.P.Target, r.P.Title); }\n            else if (r.Folds', 'going there ticks nothing'),
    (P, 'if (hitTick) Tick(hit);', 'if (hitTick) { Tick(hit); OnGo?.Invoke(r.P.Target, r.P.Title); }', 'a click on the tick box ticks, and goes nowhere'),
    (R, 'foreach (var p in l.Places) if (!ticked(p.Id)) rows.Add', 'foreach (var p in l.Places) rows.Add', 'a ticked place leaves the list at once'),
    (P, 'y += 41 * scale;\n            // the box, with', 'y += (Status != null ? 60 : 41) * scale;\n            // the box, with', 'the list stays put under the mouse'),
    (P, 'else Say((on ? "Found: "', 'else if (!on) Say((on ? "Found: "', 'the box says what moved'),
    (R, 'bool drawerOpen;', 'bool drawerOpen = true;', 'a closed Found drawer at the bottom'),
    (P, 'if (drawer >= end)\n', 'if (drawer >= end && end < 0)\n', 'the list is longer than the screen: the Found heading still shows'),
    (R, 'if (f > 0) rows.Insert(head', 'rows.Insert(head', 'the drawer opened: the same heading, only that one'),
    (R, 'foreach (var p in l.Places)\n                {\n                    if (!ticked(p.Id)) continue;', 'for (int z = l.Places.Count - 1; z >= 0; z--)\n                {\n                    var p = l.Places[z]; if (!ticked(p.Id)) continue;', 'found places keep their original order'),
    (P, 'part, row); ty', 'part, r.InDrawer ? rowSub : row); ty', 'a found place is drawn like any other'),
    (P, 'r.InDrawer ? tickOn : tickOff', 'tickOff', 'its box has the tick in it'),
    (T, 'bool on = !ids.Remove(id);', 'bool on = true;', 'unticked: back in the list at its old place'),
    (R, 'if (f == l.Places.Count) continue;', '', 'every camp ticked: its heading is gone'),
    (R, 'if (rows.Count == 0) rows.Add(new Row { Kind = RowKind.Caption, Label = "Every place is ticked." });', '', 'everything ticked: the box says so'),
    (P, '            held = KeyCode.None;\n        }\n\n        public void Hide()', '            held = KeyCode.None; Selected = -1; top = 0;\n        }\n\n        public void Hide()', 'the place you went to is still the picked row'),
    # search
    (R, '(ticked(p.Id) ? found : rows).Add', 'rows.Add', 'a search lists what is still to find first'),
    (R, 'foreach (var p in Places.Search(all, q))\n', 'foreach (var p in Places.Search(all, q)) if (!ticked(p.Id))\n', 'a search finds the place in the drawer'),
    (P, '{ Enter(); return true; }', '{ return true; }', 'Enter goes to the best match'),
    (L, 'Select(t => t.p).ToList()', 'Select(t => t.p).Take(200).ToList()', 'a search shows every match'),
    (R, 'if (rows.Count + found.Count == 0) rows.Add(new Row { Kind = RowKind.Caption, Label = "No place matches." });', '', 'nothing matches: the box says so'),
    # keys
    (B, 'if (Owner.BlockGameInput.Value) SetDevices(false);', '', 'the box open: the game gets no keyboard'),
    (R, 'public bool Picks => P != null || Folds;', 'public bool Picks => true;', 'the arrow keys step over the group names'),
    (P, 'if (r != null && r.Folds) { Fold(Selected); return; }', '', 'Enter on a heading opens it'),
    (P, 'Refresh(); if (Selected >= 0 && Selected < rows.Count) Tick(Selected); return true; }', 'return true; }', 'Tab ticks the picked place'),
    (P, 'if (held == k) return true; held = k;', 'held = k;', 'Tab held down ticks one place'),
    (P, 'if (k == KeyCode.Tab && (e.shift || e.alt || e.control)) return true;', '', "Shift+Tab (Steam's overlay) ticks nothing"),
    (P, '            top = PlaceRows.Reveal(heights, top, Selected, room, drawer);\n', '', 'the picked row is on screen (arrow keys)'),
    (P, 'if (Selected < top) Selected = Stop(top, 1);\n            else if', 'if', 'the picked row is on screen (wheel down)'),
    (P, 'else if (Selected > last) Selected = Stop(last, -1);', '', 'the picked row is on screen (wheel up)'),
    (P, 'if (!on && r.InDrawer && drawer >= 0)', 'if (false)', 'unticking in the drawer does not make the list jump'),
    (B, 'if (TpLine.TryParse(clip, out var t))', 'TpTarget t = default; if (false)', 'F7 with a copied /tp line goes straight there'),
    (B, '> 6f * 6f)', '>= 0f)', 'F7 again, standing there: the box opens'),
    (P, 'if (TpLine.TryParse(Text, out var t)) { OnGo?.Invoke(t, null); return; }', '', 'Enter on a pasted line goes there'),
    (B, '                Say(why, true);\n', '', 'a refused line: the box opens with the line in it'),
    (B, 'if (key == KeyCode.Escape) EscGuard.Hold(0.5f);', '', 'Esc closes the box and the pause menu is held off'),
    # the 2026-11-28 defect itself: the key read after the event was used
    (B, 'KeyCode pressed = e.type == EventType.KeyDown ? e.keyCode : KeyCode.None;', 'KeyCode pressed = KeyCode.None;', "the game's keyboard stays off while Esc is down"),
    (B, 'reenableOnUp = KeyCode.None; SetDevices(true);\n                }', 'reenableOnUp = KeyCode.None;\n                }', "the game's keyboard is back when Esc is up"),
    (B, 'f10Held = true; GoBack(); }\n                    e.Use();', 'f10Held = true; }\n                    e.Use();', 'F10 goes back with the box closed'),
    (P, 'OnBack?.Invoke(); e.Use();', 'e.Use();', 'the Back button goes back'),
    (P, 'OnCopyHere?.Invoke(); e.Use();', 'e.Use();', 'Copy where I stand puts your own /tp line'),
    (B, 'if (panel.Open && p == null) ClosePanel();', '', 'left the world with the box open'),
    # seen in the game, 13 Dec 2026
    (P, 'st.normal.textColor = Ask(c);', 'st.normal.textColor = c;', 'every word is readable on the screen'),
    (B, 'if (isDead && !wasDead && panel.Open) ClosePanel();', '', 'you died with the box open'),
    (B, 'if (isDead && !wasDead && panel.Open) ClosePanel();', 'if (isDead && panel.Open) ClosePanel();', 'dead: F7 still opens the list'),
    (B, 'Say(tp.Back(p), no);', 'Say(tp.Back(p));', 'nowhere to go back to'),
    (L, 'string dist = m >= 1000 ?', 'string dist = d >= 1000 ?', 'just short of a kilometre'),
    # names, never cut (0.2.1)
    (R, 'if (wide(whole) <= room) {', 'if (true) {', 'no name is cut'),
    (R, 'if (near != null) Break("near " + near, wide, room, lines);', '', 'no name is cut'),
    (P, 'PlaceH + (Name(r).Count - 1) * NameH', 'PlaceH', 'no line of a row runs into the next'),
    (P, 'inner = iw; names.Clear(); rows = null; }', 'inner = iw; }', 'no name is cut'),
    (P, 'Parts(Text.Trim().Length > 0 ? r.P.LayerName : null, r.P.Region,', 'Parts(Text.Trim().Length > 0 ? r.P.LayerName : null, "near " + r.P.Near, r.P.Region,', 'the line under a name is whole too'),
    (R, 'if (line.Length > 0 && wide(more) > room)', 'if (false)', 'a name too wide even by itself goes on at a space'),
    (R, 'while (line.Length > 1 && wide(line) > room)', 'while (false)', 'one word wider than the box'),
    # the Return spot and its key
    (B, 'if (world != null && key != world) tp.OtherWorld(); ', '', 'another world: the Return spot'),
    (B, 'if (world != null && key != world) tp.OtherWorld(); ', 'if (world != null) tp.OtherWorld(); ', 'the same world: the Return spot stays'),
    (B, '            UseWorld();                       // the Return', '            // the Return', 'another world after a copied line alone'),
    (B, 'void GoBack()\n        {\n            UseWorld();', 'void GoBack()\n        {', 'another world: the Return spot'),
    (B, ', BackKey = o.BackKeyCode.ToString() };', ', BackKey = "F10" };', 'a teleport names the Return key you set'),
    # a window that belongs to a place is open
    ('Refusal.cs', 'if (Window(p)) return "Close', 'if (false) return "Close', 'a window that belongs to a place (CraftingMenu)'),
    ('Refusal.cs', ' || state == global::GameState.PlayerBaseInfo', '', 'a window that belongs to a place (PlayerBaseInfo)'),
    ('Refusal.cs', 'state == global::GameState.CraftingMenu || ', '', 'a window that belongs to a place (CraftingMenu)'),
    ('Refusal.cs', 'if (state != global::GameState.Inventory || game', 'if (state == global::GameState.Map) return true; if (state != global::GameState.Inventory || game', 'nothing that belongs to a place is open (Map)'),
    ('Refusal.cs', 'return bag != null && bag.IsAnyChestOpen();', 'return bag != null;', 'nothing that belongs to a place is open (Inventory)'),
    ('Refusal.cs', 'return bag != null && bag.IsAnyChestOpen();', 'return false;', 'a chest open beside the bag'),
    ('Refusal.cs', 'p.Movement != null && !p.Movement.EnabledMove', 'false', 'paused or staggered'),
    ('Refusal.cs', '            if (Teleporter.Dead(p)) return "You\'re dead. Nothing moved.";\n', '', 'dead: that is what it says'),
    ('Refusal.cs', 'if (game == null) return false;', 'if (game == null) return true;', "a game that can't be asked"),
    # the file
    (T, '"found-" + world + ".txt"', '"found-all.txt"', 'another world has its own list'),
    (T, '(made != null ? "-" + made : "")', '""', "a new world in a deleted world's slot"),
    (W, 'string key = Ticks.WorldKey(slot, made);', 'string key = name;', 'a renamed world keeps its list'),
    (T, '            Save();\n            return on;', '            return on;', 'after a restart the ticks are still there'),
    (T, '            Read();\n            return true;', '            Read(); Save();\n            return true;', 'opening the box writes nothing'),
    (T, 'createdTicksUtc > new DateTime(2020, 1, 1).Ticks', 'createdTicksUtc >= 0', 'a world with no creation date goes by its slot'),
    (T, 'all.AddRange(strangers);', '', "an id this version doesn't know stays in the file"),
    (T, 'if (File.Exists(FilePath + ".bak")) Take(FilePath + ".bak");', '', 'damaged file, empty: the copy from before the last tick is read'),
    (T, 'if (File.Exists(FilePath) && !damaged)', 'if (File.Exists(FilePath))', 'damaged file, empty: the good copy beside it is kept'),
    (T, 'if (unread) return;', '', "a file that couldn't be read is not written over"),
    (T, 'if (loaded && !unread && world == World) return false;', 'if (loaded && world == World) return false;', 'opened again once it is free'),
]


WORKERS = 8
NAMES = ('no name is cut', 'the line under a name', 'no line of a row', 'only a name too wide', 'a name too wide even', 'one word wider')     # the checks of PanelTests.Names


def copy(tmp):
    for d in ('src', 'tests', 'data'):
        shutil.copytree(os.path.join(MOD, d), os.path.join(tmp, d), ignore=shutil.ignore_patterns('bin', 'obj'))


def run(tmp, names=True):
    quiet = {'capture_output': True, 'text': True, 'encoding': 'utf-8', 'errors': 'replace', 'creationflags': 0x4000 if os.name == 'nt' else 0}   # below normal priority
    b = subprocess.run(['dotnet', 'build', os.path.join(tmp, 'tests'), '-v', 'q', '--nologo', '-nodeReuse:false', '-p:UseSharedCompilation=true'], **quiet)
    if b.returncode:
        return b.returncode, b.stdout + b.stderr
    r = subprocess.run([os.path.join(tmp, 'tests', 'bin', 'Debug', 'net8.0', 'Tests.exe')] + ([] if names else ['--no-names']), env=dict(os.environ, TMP=tmp, TEMP=tmp), **quiet)
    return r.returncode, r.stdout + r.stderr


def plant(tmp, case):
    """one break: None when the named check noticed, else what went wrong"""
    name, old, new, want = case
    path = os.path.join(tmp, 'src', name)
    good = open(path, encoding='utf-8', newline='').read()
    text = good.replace('\r\n', '\n')
    if text.count(old) != 1:
        return 'STALE    %s: the line to break is there %d times: %s' % (name, text.count(old), old[:70])
    try:
        open(path, 'w', encoding='utf-8', newline='').write(text.replace(old, new))
        code, out = run(tmp, want.startswith(NAMES))
    finally:
        open(path, 'w', encoding='utf-8', newline='').write(good)
    fails = [l[5:] for l in out.splitlines() if l.startswith('FAIL ')]
    if 'error CS' in out:
        return 'NO BUILD %s\n%s' % (want, '\n'.join(l for l in out.splitlines() if 'error CS' in l)[:400])
    if code != 0 and any(f.startswith(want) for f in fails):
        print('caught   %s%s' % (want, '' if len(fails) == 1 else '  (+%d more)' % (len(fails) - 1)), flush=True)
        return None
    return 'MISSED   %s  (red: %s)' % (want, 'it crashed' if 'Unhandled' in out else '; '.join(fails)[:300] or 'nothing')


def main():
    only = sys.argv[1] if len(sys.argv) > 1 else ''
    todo = [p for p in PLANTS if only in p[3]]
    tmps = [tempfile.mkdtemp(prefix='gomg-lou-plant-') for _ in range(min(WORKERS, max(1, len(todo))))]
    bad = []
    try:
        for t in tmps:
            copy(t)
        code, out = run(tmps[0])
        if code != 0:
            print(out[-3000:]); sys.exit('the tests are red with nothing broken: fix that first')
        print('nothing broken: ' + out.strip().splitlines()[-1], flush=True)

        def work(n):
            return [r for r in (plant(tmps[n], c) for c in todo[n::len(tmps)]) if r]

        with ThreadPoolExecutor(len(tmps)) as ex:
            for r in ex.map(work, range(len(tmps))):
                bad += r
        for b in bad:
            print(b)
        print('%s: %d of %d planted defects caught' % ('FAIL' if bad else 'PASS', len(todo) - len(bad), len(todo)))
    finally:
        for t in tmps:
            shutil.rmtree(t, ignore_errors=True)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
