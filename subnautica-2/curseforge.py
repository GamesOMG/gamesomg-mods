"""The CurseForge zip (class "UE4SS Mods"): its check allows only .txt .lua .dll .utoc .ucas .pak .json, so no .md, no .ini, no file without an
extension. That rules out the Easy zip (UE4SS needs its .ini). One folder, GamesOMGTeleport, for ue4ss/Mods; the files are the release's own.
  python curseforge.py [--test]    after release.ps1 [-Test]: takes the scripts from release-out/<v>[-test]/...-Mod-Only.zip"""
import glob, os, re, sys, zipfile
here = os.path.dirname(os.path.abspath(__file__))
v = re.search(r'local VERSION = "([0-9.]+)"', open(os.path.join(here, "GamesOMGTeleport/Scripts/main.lua"), encoding="utf-8").read())[1]
folder = os.path.join(here, "release-out", v + ("-test" if "--test" in sys.argv else ""))
src = zipfile.ZipFile(glob.glob(os.path.join(folder, "*Mod-Only.zip"))[0])
root = "Subnautica2/Binaries/Win64/ue4ss/Mods/GamesOMGTeleport/"
README = f"""GamesOMG Teleport {v} for Subnautica 2

1. You need UE4SS 4.0.0: https://github.com/UE4SS-RE/RE-UE4SS
2. Put this GamesOMGTeleport folder in Subnautica2/Binaries/Win64/ue4ss/Mods
3. Start the game, load a save, press F7. Pick a place or type its name, press Enter. F9 takes you back.
   After a death F9 takes you back to where you died first.

Updating: put the new files over the old ones. Your keys (settings.txt), saved spots, Found ticks and last death stay.
Keys and spoilers: settings.txt in this folder. The mod writes it at its first start. Remove it: delete this folder.
Full guide: https://gamesomg.com/subnautica-2-teleport-mod/
Written with Anthropic's Claude and OpenAI's Codex and ChatGPT, directed and tested in game by GamesOMG. MIT licence (LICENSE.txt).
Not made or endorsed by Unknown Worlds or Krafton.
"""
out = os.path.join(folder, f"Subnautica2-GamesOMG-Teleport-{v}-CurseForge.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for f in ("enabled.txt", "Scripts/main.lua", "Scripts/places.lua"):
        z.writestr("GamesOMGTeleport/" + f, src.read(root + f))
    z.writestr("GamesOMGTeleport/LICENSE.txt", src.read(root + "LICENSE"))
    z.writestr("GamesOMGTeleport/README.txt", README.replace("\n", "\r\n"))
bad = [n for n in zipfile.ZipFile(out).namelist() if not n.endswith((".txt", ".lua")) or n.endswith("/settings.txt")]          # (settings.txt is the player's: never in a zip)
assert not bad, bad
print(out, os.path.getsize(out), zipfile.ZipFile(out).namelist())
