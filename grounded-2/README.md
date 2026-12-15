# GamesOMG Teleport for Grounded 2

**The yard in one list: Milk Molars, optical disks, notes, chests, eggs, outposts, labs, wonders and bosses. Press F7, click one
and you're standing beside it**, found or not.

Use our map too? Copy a spot on the [GamesOMG Grounded 2 map](https://gamesomg.com/grounded-2-map/), press **F7** in game, paste it
(**Ctrl+V**), press **Enter**. You're standing there. **F8** takes you back.

Died? Once you're up again, **F8** takes you back to your pack.

Or skip the browser: **F7**, start typing (*pergola*, *mega*, *molar fire pit*, *dozer*) and press **Enter**. Everything is under the
game's own names, in groups that fold. What you've already collected is in the Found drawer, also on an old save.

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

The code was written with Anthropic's Claude and OpenAI's Codex and ChatGPT, directed by us and tested in the game.

**Tested in game** on Grounded 2 0.6.0.5 (Steam build 26399478), hosting solo. **Languages:** the panel and the place
list are in English (the game's English names). A pasted `/tp` line is only numbers, so it works whatever language your
game is set to.

## Install

Needs Grounded 2 on Steam (Windows). It runs on [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 4.0.0, the mod loader
Grounded 2's mods use.

**Easy (no UE4SS yet):** download `Grounded2-GamesOMG-Teleport-<version>-Easy-Install.zip` from
[Releases](https://github.com/GamesOMG/gamesomg-mods/releases). It holds UE4SS 4.0.0 (without its console and cheat
add-ons) and this mod.

1. In Steam, right-click Grounded 2 → Manage → Browse local files, then open `Augusta\Binaries\Win64`
   (`Grounded2Steam-Win64-Shipping.exe` is in it).
2. Open the zip, select everything in it and drag it into that folder: `dwmapi.dll` and the `ue4ss` folder end up next to
   the exe.
3. Start the game from Steam as normal and load a world. Press **F7**: the GamesOMG Teleport panel opens.

**Already run UE4SS 4?** Take `…-Mod-Only.zip` and drag its `Augusta` folder into your Grounded 2 folder (Steam: Manage,
Browse local files), letting Windows merge it. It adds one mod folder (`Augusta\Binaries\Win64\ue4ss\Mods\GamesOMGTeleport`,
with an `enabled.txt` so it loads) and touches nothing else. It's laid out from the game's root so mod managers place it.

## Use it

| Key | What it does |
|---|---|
| **F7** | Opens the panel. Paste a `/tp` line copied from the map and press Enter, or type a place and press Enter (↑ ↓ to pick, or click one). Esc or F7 closes it. |
| **F8** | After a death: back to where you died, beside your pack. Otherwise back to where you stood before your last teleport; press it again to swap back. |

Keys live in `ue4ss\Mods\GamesOMGTeleport\settings.txt`, which the mod makes the first time the game starts with it. Change one if
another mod already uses it, then restart the game. Updates leave the file alone.

## Read this before you complain

- **It lands you beside the place, not on it.** Every place in the list and every map pin with a Copy Teleport button
  lands where we stood next to it in the game, underground ones at their own floor, not on the lawn above them.
- **Some are sealed in.** A few molars sit behind cracked rock or Dead Roots, and one has no way out on foot. F8 always takes
  you back.
- **It keeps one death per world**, until you've gone back or died again, also after you quit. It lands you beside your
  pack; where there's no floor near it, on the last ground you stood on.
- **It watches the landing.** If you keep falling, or the area never finishes loading, it puts you back where you were.
- **Nothing hurts you while a trip holds you, nor for 5 seconds after you land.** Then it can again, so look around first.
- **The Abyss is under water.** Bring your diving gear, or the trip back is short.
- **On foot only.** Get off your mount or out of the buggy first.
- **It ticks off what you've collected.** The mod asks the game and moves it to the Found drawer (a green tick). Chests and
  remains go when you've been near the empty one, and so does a molar the game never counted when there's nothing left of it.
  Eggs, Toenails and Weak Spots grow back, so you tick those yourself. Same for a Gunked-Up Door that stays in the list: it's
  the one kind we haven't seen tick itself. Untick one and it stays in the list. Don't want it? The switch is at the bottom of the panel.
- **Ticked the wrong thing?** Press **Match my save** at the bottom of the panel. It says which things you ticked are still out
  there; press it again and they're back in the list. **Bring back** undoes it. Eggs, Toenails, Weak Spots, chests, remains and
  Gunked-Up Doors stay as you left them: the game can't tell. In co-op it works for the host only.
- **The Toe Biter egg has company.** Papa Toe Biter is there too. In a brand-new world neither of them has shown up yet.
- **Going somewhere a lot?** Click the star on its row and it's under Favorites, at the top of the list. Save here is for spots that
  aren't in the list.
- **Found ticks are per world, your saved spots and Favorites are not.** Tick a place off and it moves to the Found drawer in that
  world only. Saved spots (My places) and Favorites show in every world: it's the same yard.
- **Co-op:** it moves only you, never anyone else. Tested hosting solo; a guest's teleport goes through the host the way
  the game's own tubes do, but that path hasn't been played with a second person yet. Nor have the 5 seconds
  without damage: as a guest, don't count on them.
- It's a teleport and nothing else: no item spawns, no unlocks, no console, no cheat menu. It makes no network calls and
  never reads your clipboard: you paste into the box yourself.

## Uninstall

- **This mod only:** delete `ue4ss\Mods\GamesOMGTeleport`.
- **Everything the Easy zip added:** delete `dwmapi.dll` and the `ue4ss` folder from `Augusta\Binaries\Win64`. Your saves
  aren't in there.

## Bugs and questions

[Open an issue](https://github.com/GamesOMG/gamesomg-mods/issues) with your game version, the mod version and the line or
place you used. `ue4ss\UE4SS.log` helps (lines starting `[GamesOMG Teleport]`).

Not made or endorsed by Obsidian Entertainment or Xbox Game Studios. MIT licence; UE4SS is MIT too (its licence ships in
the zip).
