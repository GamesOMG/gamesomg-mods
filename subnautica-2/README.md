# GamesOMG Teleport for Subnautica 2

Press **F7** in a save and pick a place from the list, nearest first. You're floating beside it. **F9** takes you back.

The list has the points of interest, abandoned bases, lifepods, biohacking chambers, signals, gateway spires, caves, air
fissures, blackboxes, data cards, audiologs, Axum glyphs, the Bloom's cores and nodes, supply crates and lockers, rare
materials, and every blueprint fragment with a spot to land beside it, in the game's own names. Each row says which area it's
in, how deep it is and how far it is from you. Or type part of a name (*welcome*, *camp one*, *repair tool*, *air fissure*)
and press **Enter**.

Using the [GamesOMG Subnautica 2 map](https://gamesomg.com/subnautica-2-map/)? Copy a pin, press **F7** in game, paste it
(**Ctrl+V**), press **Enter**.

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

The code was written with Anthropic's Claude and OpenAI's Codex and ChatGPT, directed by us and tested in the game.

**Tested in game (0.2.0)** on Subnautica 2 v0.2.0.2 (Tar Trek Hotfix 2, Steam build 27219222, 13 Dec 2026), single player, on an AMD
card (RX 7800 XT): the panel, search, ticks and saved spots from 0.1.1, and every landing that hadn't been through the mod's own
teleport before, one after the other, with no failure and no crash. 0.1.1 was tested on the same build on an NVIDIA card (RTX 4080).

**Languages:** the panel and
the place list are in English (the game's English names). A pasted `/tp` line is only numbers, so it works whatever
language your game is set to.

## Install

Needs Subnautica 2 on Steam (Windows). It runs on [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 4.0.0, the mod loader
Subnautica 2's mods use.

**Easy (no UE4SS yet):** download `Subnautica2-GamesOMG-Teleport-<version>-Easy-Install.zip` from
[Releases](https://github.com/GamesOMG/gamesomg-mods/releases). It holds UE4SS 4.0.0 (without its console and cheat
add-ons) and this mod.

1. In Steam, right-click Subnautica 2 → Manage → Browse local files, then open `Subnautica2\Binaries\Win64`
   (`Subnautica2-Win64-Shipping.exe` is in it).
2. Open the zip, select everything in it and drag it into that folder: `dwmapi.dll` and the `ue4ss` folder end up next to
   the exe.
3. Start the game from Steam as normal and load a save. Press **F7**: the GamesOMG Teleport panel opens.

**Already run UE4SS 4?** Take `…-Mod-Only.zip` and drag its `Subnautica2` folder into your Subnautica 2 folder (Steam:
Manage, Browse local files), letting Windows merge it. It adds one mod folder
(`Subnautica2\Binaries\Win64\ue4ss\Mods\GamesOMGTeleport`, with an `enabled.txt` so it loads) and touches nothing else.
It's laid out from the game's root so mod managers place it.

**Updating?** Close the game and put the new files over the old ones the same way. Your saved spots and Found ticks are in files
of their own, so they stay. `settings.txt` is replaced: if you changed a key, change it again.

## Use it

| Key | What it does |
|---|---|
| **F7** | Opens the panel. Paste a `/tp` line copied from the map and press Enter, or type a place and press Enter (↑ ↓ to pick, or click one; ← → folds a heading). F7 closes it (Esc does too, and opens the game's own menu as it always does). |
| **F9** | Back to where you were before your last teleport. Press it again to swap back. |

Not F8: Subnautica 2 keeps F8 for its feedback form and F10 for its debug settings. Keys live in
`ue4ss\Mods\GamesOMGTeleport\settings.txt`. Change one if another mod already uses it, then restart the game.

A heading shows its nearest places first, a page at a time. **Show more** at the bottom of it gets you the next page. A search
looks through all of them, shown or not.

The pause screen's own numbers work too, the way it prints them: `/tp -293889, 435701, -11600`.

## Read this before you complain

- **It lands you beside the place, in open water, not on it.** Every place in the list and every map pin with a Copy
  Teleport button lands on a spot our in-game survey proved: the game let a swimmer in there without nudging it, a swim
  from the spot to the place and back hit nothing, and the swimmer held still there. Never inside rock or under the seabed.
- **The Graveyard is hot.** Its water is 85 °C from the surface down, so every landing there is in it. The row says so, and so does
  the mod when you arrive. Without Heat Tolerance you last about 20 seconds in it, so get that first.
- **The hot cave** under it is hotter still, 100 °C and up, so you don't land beside anything in there. You land at one of the cave's
  mouths, and the row says how far the thing is to swim, which way, how deep and how hot it is there.
- **It watches the landing for 3 seconds.** If the game shoves you out of the spot, it puts you back where you were.
- **Deep is deep.** Each row says how far down it is. The mod moves you; it doesn't top up your air. Check your oxygen
  before a trip to the bottom, and remember F9 is a way home.
- **Swimming only.** In the Tadpole (or anything else you drive) it says so and does nothing. Get out first: the sub stays
  where you left it, and F9 brings you back to it.
- **Found ticks are per save, your saved spots are not.** Tick a place off and it moves to the Found drawer in that save
  only. Saved spots (My places) show in every save: it's the same sea.
- **Spoilers are off.** Blackboxes, audiologs, data cards, signals and Axum glyphs are listed by kind, not by title or by what
  they say. Set `ShowSpoilers = yes` in `settings.txt` to see the words.
- **Not everything on the map has a row.** Ordinary resources and creatures don't, and neither does a place where no
  spot beside it passed our check. Its card on the map says why.
- **Co-op:** the host can teleport; a guest can't (the host's game decides where everyone is). It moves only you.
- It's a teleport and nothing else: no item spawns, no unlocks, no console, no cheat menu. It makes no network calls and
  never reads your clipboard: you paste into the box yourself.

## Uninstall

- **This mod only:** delete `ue4ss\Mods\GamesOMGTeleport`.
- **Everything the Easy zip added:** delete `dwmapi.dll` and the `ue4ss` folder from `Subnautica2\Binaries\Win64`. Your
  saves aren't in there.

## Bugs and questions

[Open an issue](https://github.com/GamesOMG/gamesomg-mods/issues) with your game version, the mod version and the line or
place you used. `ue4ss\UE4SS.log` helps (lines starting `[GamesOMG Teleport]`).

Not made or endorsed by Unknown Worlds or Krafton. MIT licence; UE4SS is MIT too (its licence ships in the zip).
