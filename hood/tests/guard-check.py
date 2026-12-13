# guard-check.py: what HOOD's Mod Guard says about the mod, without the game. It reads the rules out of the game's own script
# (a decompiled scripts/core/mod_guard.gd: nothing of it is kept here) and scans the mod's files the way that script does.
#   python tests/guard-check.py [--gd <folder of the decompiled scripts>] [--plant outside|protected|program]
# Must say "ok": "ask" would put a question in front of every player, "blocked" would stop the mod.
# It also lists every user:// file the mod names: none may be one the game keeps for itself.
# --plant adds one line to what is scanned and has to fail: a path outside the user folder, a protected file, starting a program.
import re, sys
from pathlib import Path

args = sys.argv[1:]
opt = lambda k, d: args[args.index(k) + 1] if k in args else d
gd = Path(opt("--gd", "D:/Research/hood/b27245245/gd"))
plant = {"": "", "outside": 'var f = FileAccess.open("C:/ticks.txt", FileAccess.WRITE)', "protected": 'DirAccess.remove_absolute("user://mods.cfg")',
         "program": 'OS.execute("cmd", [])'}[opt("--plant", "")]
src = (gd / "scripts/core/mod_guard.gd").read_text(encoding="utf-8")


def strings(text):      # the script's '...' literals, unescaped
    return [re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m[1], m[1]), s) for s in re.findall(r"'((?:[^'\\]|\\.)*)'", text)]


def const(name):
    return strings(re.search(r"const " + name + r" (?:: \w+ )?: = (.*?)(?= const | static )", src)[1])


perm = {m[1]: m[2] for m in re.finditer(r"const (PERM_\w+) : = '(\w+)'", src)}
rules = [(perm[m[1]], strings(m[2])[0]) for m in re.finditer(r"\[ (PERM_\w+) , ('(?:[^'\\]|\\.)*') \]", src[src.index("const RULES"):src.index("const PROTECTED_NAMES")])]
protected, writes = const("PROTECTED_NAMES")[0], const("WRITE_CALLS")[0]
hidden = re.search(r"const HIDDEN_NAMES : PackedStringArray = \[(.*?)\]", src)[1]
hidden = strings(hidden)
ask = [perm[n] for n in re.findall(r"PERM_\w+", re.search(r"const ASK_PERMISSIONS : PackedStringArray = \[(.*?)\]", src)[1])]
assert len(rules) >= 10 and len(hidden) >= 15 and len(ask) == 5, "mod_guard.gd doesn't read the way this check expects: look at it"


def strip(line):        # _strip_comment
    quote, i = "", 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 2
                continue
            if c == quote:
                quote = ""
        elif c in "\"'":
            quote = c
        elif c == "#":
            return line[:i]
        i += 1
    return line


def scan(name, text):   # _scan_code; the engine's regex (PCRE) and Python's agree on everything these rules use
    out, seen, wrote = [], set(), False
    for n, raw in enumerate(text.split("\n"), 1):
        code = strip(raw)
        if not code.strip():
            continue
        here = re.search(writes, code)
        wrote = wrote or bool(here)
        m = re.search(protected, code)
        if m:
            out.append((perm["PERM_TAMPER"] if here else "mention", name, n, m[0]))
        for p, rx in rules:
            m = re.search(rx, code)
            if m:
                out.append((p, name, n, m[0]))
        for s in re.findall(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'', re.sub(r'["\']\s*\+\s*["\']', "", code)):
            out += [(perm["PERM_HIDDEN"], name, n, f'"{h}" inside a string') for h in hidden if h in s[0] + s[1]]
    if text.count("char(") + text.count("String.chr(") > 12 or text.count("get_string_from_utf8") + text.count("get_string_from_ascii") > 4:
        out.append((perm["PERM_HIDDEN"], name, 0, "builds text from character codes"))
    return out, wrote


files = sorted((Path(__file__).parent.parent / "mod/GamesOMG").iterdir())
found, wrote, used = [], False, set()
for f in files:
    if f.suffix not in (".gd", ".cfg"):
        assert f.suffix == ".tsv", f"{f.name}: a kind of file this check doesn't know"
        continue
    text = f.read_text(encoding="utf-8") + ("\n" + plant if f.name == "found.gd" else "")
    a, b = scan(f.name, text)
    found += a
    wrote = wrote or b
    used |= set(re.findall(r'"(user://[^"]*)"', text))
found = [(perm["PERM_FILES"] if p == "mention" else p, *r) for p, *r in found if p != "mention" or wrote]
verdict = "ok" if not found else "blocked" if any(p not in ask for p, *_ in found) else "ask"
game = set()
for f in gd.rglob("*.gd"):
    game |= set(re.findall(r"'(user://[^']+)'", f.read_text(encoding="utf-8")))
clash = sorted(u for u in used if u in game or any(u.startswith(g + "/") for g in game if g != "user://"))
for x in found:
    print("  ", *x)
print(f"Mod Guard: {verdict} (writes files: {wrote}); our files in the user folder: {', '.join(sorted(used))}; the game's own names clash: {clash or 'none'}")
sys.exit(0 if verdict == "ok" and not clash else 1)
