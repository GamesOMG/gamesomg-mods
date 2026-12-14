# GamesOMG Teleport for Lord of Undead

**Chests, lootboxes, ore, plants, caves, camps and bosses, in one list. Press F7, pick one, Enter, and you're there**, minions
included.

Open a heading to see what's under it, or start typing (*copper mine*, *graveyard*, *rare chest*). Found it? Tick it, and it
moves out of the list into the **Found** drawer. **F10** takes you back.

Use our map too? Copy a pin on the [GamesOMG Lord of Undead map](https://gamesomg.com/lord-of-undead-map/), press **F7** in game, and you're
standing beside it. The list holds every place the map can teleport you to.

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

The code was written with Anthropic's Claude, directed by us. The game has no teleport of its own (its hidden developer
console spawns items and switches god mode on, nothing more). As far as we can find, this is the first Lord of Undead mod.

**Download:** `LordOfUndead-GamesOMG-Teleport-<version>-Easy-Install.zip` (or `…-Plugin-Only.zip`) from
[Releases](https://github.com/GamesOMG/gamesomg-mods/releases) (tag `lord-of-undead-teleport-v<version>`). Step-by-step
install and use guide: [gamesomg.com/lord-of-undead-teleport-mod/](https://gamesomg.com/lord-of-undead-teleport-mod/).

**Tested in game (0.2.1):** on build 27226147 (Update #7), 2026-12-13, solo, in English: installed over 0.2.0 with its settings and ticks
kept, long names in a search and in the Found drawer, a place and back, the Return spot staying in its own world, no trip while a chest or
the Summoning Altar is open, not even while bandits are at you, and trips with the bag and the map open.

**Tested in game (0.2.0):** on build 27226147 (Update #7), 2026-12-13, solo, in English: installed over 0.1.0, the headings, the search, ticking
with Tab and with a click, the Found drawer, the ticks after a restart, each world with its own, a `/tp` line, F10, minions coming
along, Copy where I stand, Esc without the game's pause menu, and the three new places (the Ponds, the Spider queen's lair cave, the Low
chest by the Guard tower).

**Tested in game (0.1.0):** the whole player flow on build 26969408 (2026-11-28: F7, the search, Enter, a `/tp` line, F10, a refused
line, Copy where I stand, minions coming along, Esc); every landing in the list stood on by a live character (2026-11-29);
then on build 27054352 (2026-12-01, whose world moved no place) the hard ones and every cave teleported to again and
walked to on foot; on build 27226147 (Update #7, 2026-12-10) a copied `/tp` line, the search, F10 back, minions coming along,
and Esc closing the box without the game's pause menu.

**Built for** Lord of Undead Early Access, Steam build 27226147 (Update #7), on BepInEx 6.0.0-be.793. No place on the map has moved
since build 27054352. **Languages:** the panel and the place names are in English (the map's names). A `/tp` line is only numbers,
so it works whatever language your game is set to.

## Install

Needs Lord of Undead on Steam (Windows). It runs on [BepInEx 6](https://github.com/BepInEx/BepInEx) (the IL2CPP build),
the mod loader proven on this game.

**Easy (no BepInEx yet):** download `LordOfUndead-GamesOMG-Teleport-<version>-Easy-Install.zip` from
[Releases](https://github.com/GamesOMG/gamesomg-mods/releases). It holds BepInEx 6.0.0-be.793 exactly as its authors
publish it, and this mod.

1. In Steam, right-click Lord of Undead → Manage → Browse local files. That's the game folder (`Lord of Undead.exe` is in it).
2. Open the zip, select everything in it and drag it into that folder: `winhttp.dll`, `doorstop_config.ini`, `dotnet` and
   `BepInEx` end up next to the exe.
3. Start the game from Steam as normal. **The first start takes about a minute longer** while BepInEx builds its files for
   your copy of the game (it also downloads Unity's base libraries once, from BepInEx's own server). After that it starts
   at normal speed, until the game updates.
4. Load a world and press **F7**: the GamesOMG Teleport box opens.

**Already run BepInEx 6 (IL2CPP)?** Take `…-Plugin-Only.zip` and drop its `BepInEx` folder into the game folder. It adds
one folder (`BepInEx\plugins\GamesOMGTeleport`) and touches nothing else.

## Use it

| Key | What it does |
|---|---|
| **F7** | A `/tp` line on your clipboard (the map's **Copy Teleport Command**): you go straight there. Nothing copied (or you're already standing there): the box opens. Open a heading, type a place, or paste a line (Ctrl+V). ↑ ↓ to pick, Enter or a click goes. Esc or F7 closes it. |
| **Tab** | In the box: ticks the picked place, or unticks it. A click on its tick box does the same. |
| **F10** | Back to where you stood before your last teleport. Press it again to swap back. |

**The list** has the map's own headings, each with its found / all count. **A ticked place leaves it** and sits in **Found** at the
bottom, under the same heading; untick it there and it goes back where it was. A heading with nothing left is gone from the list.
The search finds the places in Found too. Nothing is ticked for you, not even a place you teleport to.

**Each of your worlds has its own ticks**, and a new world starts with none. They're in small text files of the mod's own, in
`BepInEx\config\GamesOMGTeleport`, so updating the mod doesn't touch them. Your saves are never written.

The box also has **Copy where I stand**: it puts your own spot on the clipboard as a `/tp` line, for a friend or for later.

Keys live in `BepInEx\config\com.gamesomg.lordofundead.teleport.cfg`. Change one if another mod already uses it, then
restart the game. The game itself uses F1 to F4 and F8 (photo mode), so leave those alone.

## Read this before you complain

- **It lands you beside the pin, not on it.** Every pin's line is a spot a few metres off it, on open ground at its own
  level: a cave's pin at the cave floor, a pin standing over water on the thing it stands on.
- **It checks the landing first.** The spot is snapped to the game's own walkable ground (the NavMesh its minions walk
  on, the one its Teleport Stone uses). No walkable ground within 4 m: it says so and moves nothing. A landing from our map that our
  survey stood on can be a cave floor the NavMesh does not reach: that one lands on the floor itself.
- **It watches the landing.** If you drop more than 8 m in the first 3 seconds, or hit the game's own fall-death zone, it
  puts you back where you stood.
- **Your squad comes along.** Minions following you (your current squad) within 40 m land beside you, each where the
  game itself would put them. Minions on guard at your base or out on patrol stay put. `BringSquad = false` in the
  config turns it off.
- **Not while a chest, a workbench or your base's window is open**, while the game has your movement locked (the pause menu, a blow that
  staggers you), or while you're dead: it says so and moves nothing. Your bag, the map and the other windows can stay open.
- **The box takes the keyboard and mouse while it's open,** so typing "wood" never walks you forward. Close it and the
  game has them back. Die with it open and it closes by itself, so you can hold Space.
- It's a teleport and nothing else: no items, no unlocks, no cheats. Achievements stay the game's own: it still hands out the one for
  entering the swamps when you land there. It makes no network
  calls and reads your clipboard only when you press F7 (or Ctrl+V in its box), and never keeps it.

## Uninstall

- **This mod only:** delete `BepInEx\plugins\GamesOMGTeleport`. Your ticks stay in `BepInEx\config\GamesOMGTeleport` for when you
  come back; delete that folder too if you won't.
- **Everything the Easy zip added:** delete `BepInEx`, `dotnet`, `winhttp.dll`, `doorstop_config.ini`, `.doorstop_version`
  and `changelog.txt` from the game folder. Your ticks go with `BepInEx`. Your saves aren't in there.

## Bugs and questions

[Open an issue](https://github.com/GamesOMG/gamesomg-mods/issues) with your game's Steam build, the mod version and the
line or place you used. `BepInEx\LogOutput.log` helps (lines with `GamesOMG Teleport`).

## Building it

Windows, the .NET SDK (8 or newer), Lord of Undead installed.
1. `powershell -ExecutionPolicy Bypass -File fetch-dependency.ps1` checks and unpacks the pinned BepInEx be.793 into `.deps\`.
2. `dotnet run -c Release --project tools\interop-gen -- "<Lord of Undead folder>" .deps\interop` builds the game's interop
   assemblies offline from `GameAssembly.dll` and `global-metadata.dat`, the way BepInEx does on the game's first start
   (the game never runs). They are the game's own stripped API: anything the mod calls is in the game's build.
   `dotnet run -c Release --project tools\ref-check -- <the mod's dll> .deps\interop .deps\bepinex\BepInEx\core .deps\bepinex\dotnet` says what
   a built DLL refers to that those files don't have: run it on the released DLL after a game update.
3. `dotnet build -c Release` → `bin\Release\net6.0\GamesOMG.LordOfUndeadTeleport.dll`. `dotnet run --project tests` runs
   the checks that need no game: the F7 box and the found list (the shipped code on stand-ins for Unity), the `/tp` parser, the place
   list, the landing rule over every place. `python tests\plant.py` breaks the code one line at a time and wants each break noticed.
   `dotnet run --project tests -- --picture box.html` draws the box as a web page.
4. `data\places.tsv` (every pin and its landing) comes from the site: `gamesomg-site\tools\lord-of-undead-map\tp\landings.py`.

Not made or endorsed by Megame. MIT licence (this mod). BepInEx and the parts it ships carry their own licences, listed
in the Easy zip's `THIRD-PARTY-NOTICES.txt`.
