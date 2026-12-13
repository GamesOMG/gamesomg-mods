# GamesOMG Teleport for HOOD

**Every job, property, shop, business, heist, gang crew, ATM and taxi stop on our map, in one list. Press F7, type a few letters or open
a heading, pick one and you're there. Tick off the ones you've found.**

Use our map too? Copy a pin on the [GamesOMG HOOD map](https://gamesomg.com/hood-map/), press **F7** in game. You're standing on the pavement
beside it. **F10** takes you back.

Or skip the browser: **F7**, start typing a place (*pizzeria*, *taxi*, *hardware*, *gang*) and press **Enter**. Every pin
on the map is in the list, under the same headings.

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

The code was written with Anthropic's Claude, directed by us. HOOD has no teleport of its own for players (its taxi costs
money and only goes to its stops; its debug menu is locked in the release build).

**Download:** `HOOD-GamesOMG-Teleport-<version>.zip` from [Releases](https://github.com/GamesOMG/gamesomg-mods/releases)
(tag `hood-teleport-v<version>`) or [Nexus Mods](https://www.nexusmods.com/Hood/mods/32). Step-by-step install and use guide: [gamesomg.com/hood-teleport-mod/](https://gamesomg.com/hood-teleport-mod/).

Tested in game on HOOD 0.14.38 (Steam build 27245245, 2026-12-13, version 0.2.0), solo, both ways in (the mods folder and
`override.cfg`), with a real keyboard and mouse: the teleport, the search and Back, the list, the tick boxes and the Found drawer, the ticks
after a restart and after an update in a real save, Korean and Polish names, and a sample of landings. On 0.14.36 (build 27238748) and on
0.14.17 when it was built, a live character stood on the landing of every place in the list; on the Pawn Shop's and the Chop shop's, new since
then, on 0.14.38.

**"Unchecked scripts" on the title screen** (since 0.14.38): the `override.cfg` way gets a card at the bottom left naming
`GamesOMGTeleport` and saying to delete the file unless you put it there on purpose. It shows once, blocks nothing, and needs
no click: leave the file. The mods-folder / Workshop version doesn't get it.

**F7 does nothing after a Workshop update?** HOOD switches a mod off when its files change, and the title screen doesn't say so. Open MODS, click
the switch on GamesOMG Teleport and press ENABLE. It's on at once: you don't need the RESTART button. Your keys and ticks are kept.

**Built for** HOOD Early Access 0.14.17 (Steam build 26998953). **Languages:** the place names come in the game's own words
for whichever of its languages you play in (German, Spanish, French, Italian, Japanese, Brazilian Portuguese, Russian,
Turkish, Simplified or Traditional Chinese, and since 0.2.0 Korean and Polish), and typing the English name finds them too. The box's own words are English, its headings included.
A `/tp` line is only numbers, so it works whatever language your game is set to.

## Install

Needs HOOD on Steam (Windows). No mod loader: Godot, the engine HOOD is made with, reads an `override.cfg` beside the game
and loads the mod from the folder next to it.

1. In Steam, right-click HOOD → Manage → Browse local files. That's the game folder (`HOOD.exe` is in it).
2. Open `HOOD-GamesOMG-Teleport-<version>.zip` and drag everything in it into that folder: `override.cfg` and the
   `GamesOMG` folder end up next to `HOOD.exe`.
3. Start the game from Steam as normal, load in, press **F7**: the GamesOMG Teleport box opens.

**Already have an `override.cfg` there** (another mod)? Don't replace it: open it and add this line under its `[autoload]`
section (add the section if it has none):

```
GamesOMGTeleport="*res://GamesOMG/teleport.gd"
```

## Use it

| Key | What it does |
|---|---|
| **F7** | A `/tp` line on your clipboard (the map's **Copy Teleport Command**): you go straight there. Nothing copied (or you're already standing there): the box opens. Type a place, open a heading, or paste a line (Ctrl+V), ↑ ↓ to pick, Enter or a click goes. Esc or F7 closes it. |
| **Tab** (box open) | Ticks the picked place, or unticks it. So does a click on its tick box. |
| **F10** | Back to where you stood before your last teleport. Press it again to swap back. |

The box also has **Copy where I stand**: it puts your own spot on the clipboard as a `/tp` line, for a friend or for later.

### Tick off what you've found

With nothing typed, the box lists every place under our map's headings, each with found / all. Tick a place and it leaves the list for
the **Found** drawer at the bottom, under the same heading. Open the drawer and untick it, and it goes back to where it was. The search
looks in the drawer too. Nothing is ticked for you.

Each save slot has its own ticks, and a new game starts with none. A friend's game you join, or one with saving off, has a list of its
own. They're in a small text file, `gamesomg_teleport_found.txt`, in HOOD's user folder (`%APPDATA%\Godot\app_userdata\HOOD`). An update
of the mod never touches it, and the zip and the Workshop version read the same one. Delete it to start over.

### Keys

Keys live in `GamesOMG\teleport.cfg`. Change one if another mod already uses it, then restart the game. HOOD itself uses
F1 (camera), F3 (its locked debug menu) and F4 (hide the HUD), so leave those alone.

## Read this before you complain

- **It lands you beside the pin, on the pavement, not inside it.** A shop's pin puts you outside its door, a taxi stop's at
  the stop.
- **It checks the landing first, with the game's own checks.** The ground under the line, then the same "do you fit here"
  test HOOD runs before it puts you back on your feet. A car or a crowd on the spot: it finds room within 3 m. No ground, no
  room, or outside the city: it says so and moves nothing.
- **It watches the landing.** Drop more than 6 m in the first seconds and it puts you back where you stood.
- **Not while you're down, ragdolled, in a car, sitting, carrying something, in a heist, or with one of the game's menus
  open:** it says so and moves nothing. Get out of the car first; the car stays where you left it.
- **The box is one of the game's own windows.** While it's open the game frees your mouse and your character doesn't walk
  when you type "w". Esc closes the box and never opens the pause menu.
- **Co-op:** it moves only you, the player who pressed the key. Not tested in a co-op game yet.
- It's a teleport and nothing else: no money, no items, no unlocks, and achievements are untouched. It makes no network
  calls and reads your clipboard only when you press F7 (or Ctrl+V in its box), and never keeps it.

## Uninstall

Delete `override.cfg` and the `GamesOMG` folder from the game folder. Your saves aren't in there. (If you added the line
to another mod's `override.cfg` instead, delete just that line.) Your ticks stay in `%APPDATA%\Godot\app_userdata\HOOD` for next time:
`gamesomg_teleport_found.txt`, delete it if you don't want them.

## Bugs and questions

[Open an issue](https://github.com/GamesOMG/gamesomg-mods/issues/new/choose): say the mod version, your HOOD version (the
main menu shows it) and what you did. Not made or endorsed by HOOD's developer. MIT licence.

## Building it

- `tests\run.ps1`: the offline checks. A stand-in for HOOD (same class names and window logic, the world in a SubViewport
  like HOOD's, Jolt physics) is packed and run headless on Godot's official 4.7.2 release template, whose code is
  byte-identical to HOOD.exe's. The mod is installed beside it the way a player installs it. It starts four times: the checks, then a
  restart, an update and a switch between the zip and the mods folder, where the ticks have to be there still. `-Survey` dry-runs the
  overnight survey build the same way. `-Workshop` checks the mods-folder version. `-Plant <name>` breaks one thing on purpose and has to fail.
- `tests\map-check.mjs`: the list against the live map (gone, moved, renamed or missing places, every language). `run.ps1` and `release.ps1` run it.
- `tests\guard-check.py`: what HOOD's own Mod Guard says about the files, by its own rules (needs the game's decompiled scripts).
- `tools\build-places.mjs`: writes `mod\GamesOMG\places.tsv` and `names.tsv` from the map's data and every in-game survey in `data\`. The first
  survey that stood on a place keeps it, so a later one only adds what had no landing.
- `survey\`: the overnight test build (the mod plus `survey.gd`, which starts a solo game with saving off by itself, runs
  the player flow and stands on every landing). Never in a release zip.
- `release.ps1 [-Test]`: both zips and their SHA-256.
- `workshop\build.py`: the Steam Workshop / mods-folder version (the same scripts plus `workshop\mod.json`).
  `survey\override-workshop.cfg` with `workshop=true` in `survey.cfg` checks it in the real game.
