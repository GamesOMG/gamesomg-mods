# GamesOMG Teleport for Subnautica 2

Press **F7** in a save and pick a place from the list, nearest first. You're floating beside it. **F9** takes you back. Died? **F9**
takes you back to the box with your things.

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

**Tested in game (0.3.0)** on Subnautica 2 v0.2.0.2 (Tar Trek Hotfix 2, Steam build 27219222, 13 Dec 2026), single player, on an
NVIDIA card (RTX 4080): put over 0.2.0 with its ticks, a saved spot and a changed key in `settings.txt`, and started without a
`settings.txt`; the panel, search, 20 landings, ticks in new worlds and after a restart, the old ticks; deaths in open water, in hot
water, inside a base and in the middle of a trip, with the way back by key, by swimming and after a restart. No crash. Co-op wasn't
played: what the mod does for a guest is checked outside the game only. On an AMD card (RX 7800 XT) 0.2.0 was the last one played, every
landing that hadn't been through the mod's own teleport before among it, with no failure and no crash.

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

**Updating?** Close the game and put the new files over the old ones the same way. Your keys (`settings.txt`), saved spots, Found
ticks and last death are in files no zip brings, so they stay. Added other UE4SS mods since? Update with `…-Mod-Only.zip`: the Easy
one brings UE4SS's own `mods.txt` and `UE4SS-settings.ini` again, and they go over yours.

## Use it

| Key | What it does |
|---|---|
| **F7** | Opens the panel. Paste a `/tp` line copied from the map and press Enter, or type a place and press Enter (↑ ↓ to pick, or click one; ← → folds a heading). F7 closes it (Esc does too, and opens the game's own menu as it always does). |
| **F9** | Back to where you were before your last teleport. Press it again to swap back. After a death it goes to where you died first (below). |

Not F8: Subnautica 2 keeps F8 for its feedback form and F10 for its debug settings. Keys live in
`ue4ss\Mods\GamesOMGTeleport\settings.txt`, which the mod writes the first time it starts. Change one if another mod already uses it, then restart the game.

A heading shows its nearest places first, a page at a time. **Show more** at the bottom of it gets you the next page. A search
looks through all of them, shown or not.

The pause screen's own numbers work too, the way it prints them: `/tp -293889, 435701, -11600`.

## When you die

The game leaves a box with some of what you carried where you died, and reprints you somewhere else. Once you're up, a line at the top
says **Press F9 to go back to where you died** (with the key you've set), and the same button sits on top of the list.

- It puts you beside the box, not on it, facing it: on a spot you swam through yourself shortly before. If that one is blocked or
  doesn't hold, it takes the next one, down to the nearest safe landing in the list. Then it says which way your things are.
- **The water that killed you is still there.** The line, the button and the arrival say how deep it is and how hot, and the mod takes you
  there anyway. Fix the reason first.
- It's kept per save until you've been back, by key or by swimming there, or died again. Quitting the game doesn't lose it.
- Your Return spot stays what it was before you died. Once you've been back, F9 goes there again.
- Down and helped up again isn't a death. Neither is the game's own Unstuck.
- Load a save from before you died and the line still comes up. There's no box there then.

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
  where you left it, and F9 brings you back to it. Same on a biobed, where a new world wakes you up: stand up first.
  And with one of the game's own windows open: close it first.
- **Found ticks are per save, your saved spots are not.** Tick a place off and it moves to the Found drawer in that save
  only. As a guest in somebody else's game you have one list for all the games you join. Saved spots (My places) show in every save:
  it's the same sea.
- **Ticks from before 0.3.0, made in a world you had just started or as a guest,** sit in one file for all of them. The Found drawer
  starts with a row for them: load the world they're from (or join a game) and click it.
- **Spoilers are off.** Blackboxes, audiologs, data cards, signals and Axum glyphs are listed by kind, not by title or by what
  they say. Set `ShowSpoilers = yes` in `settings.txt` to see the words.
- **Not everything on the map has a row.** Ordinary resources and creatures don't, and neither does a place where no
  spot beside it passed our check. Its card on the map says why.
- **Co-op:** the host can teleport; a guest can't (the host's game decides where everyone is). It moves only you, and only your own
  death counts.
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
