# build.py: the Steam Workshop / mods-folder version of GamesOMG Teleport for HOOD.
#   python workshop/build.py [out folder]        default: release-out/<version>/workshop
# Writes <out>/gamesomg_teleport/ (what goes in HOOD's mods folder and is uploaded from the game's MODS window) and a zip of it.
# Same scripts and places as the override.cfg version (mod/GamesOMG), plus mod.json, the picture and the licence.
import hashlib, json, re, shutil, sys, zipfile
from pathlib import Path

here = Path(__file__).resolve().parent
src = here.parent / "mod" / "GamesOMG"
files = ["teleport.gd", "keys.gd", "mover.gd", "panel.gd", "found.gd", "places.gd", "tp_line.gd", "teleport.cfg", "places.tsv", "names.tsv"]
extra = {p.name for p in src.iterdir()} - set(files)
assert not extra, f"mod/GamesOMG holds files that aren't on the list: {extra}"
man = json.loads((here / "mod.json").read_text(encoding="utf-8"))
ver = re.search(r'const VERSION := "([0-9.]+)"', (src / "teleport.gd").read_text(encoding="utf-8")).group(1)
assert man["version"] == ver, f"mod.json {man['version']} is not teleport.gd {ver}"
assert len(man["description"]) <= 2000 and len(man["name"]) <= 64
assert "# Surveyed in game" in (src / "places.tsv").read_text(encoding="utf-8"), "places.tsv is not the surveyed one"
assert (here / "preview.png").stat().st_size <= 1024 * 1024, "preview.png is over 1 MB"

out = Path(sys.argv[1]) if len(sys.argv) > 1 else here.parent / "release-out" / ver / "workshop"
folder = out / man["id"]
if folder.exists():
    shutil.rmtree(folder)
folder.mkdir(parents=True)
for f in files:
    shutil.copyfile(src / f, folder / f)
# the keys file's own comment says to edit it and restart: here the Mods window's SETTINGS does that
(folder / "teleport.cfg").write_text('; The keys it starts with. Change them in the game: MODS, GamesOMG Teleport, SETTINGS.\n[keys]\nteleport="F7"\nback="F10"\n', encoding="utf-8", newline="\n")
shutil.copyfile(here / "mod.json", folder / "mod.json")
shutil.copyfile(here / "preview.png", folder / "preview.png")
shutil.copyfile(here.parent / "LICENSE", folder / "LICENSE.txt")
z = out / f"HOOD-GamesOMG-Teleport-{ver}-mods-folder.zip"
with zipfile.ZipFile(z, "w", zipfile.ZIP_DEFLATED) as zf:
    for p in sorted(folder.iterdir()):
        zf.write(p, f"{man['id']}/{p.name}")
print(folder, len(list(folder.iterdir())), "files")
print(hashlib.sha256(z.read_bytes()).hexdigest(), z.name)
