# Changelog: GamesOMG Teleport for Satisfactory

## 1.2.0 (2026-12-13)
Played in the game on 13 Dec 2026 (1.2.5.2, build 523335): solo, and as a guest on a dedicated server. No item stack has a
landing yet.
- **A hard drive says what it needs, whole.** 1.1 put the need and the distance on one line and cut what didn't fit, need first:
  "5 × Modular Frame · 1.2 km" came out as "1.2 km". The need now has its own line under the region, wrapped when your language
  needs the room, and nothing is cut off it. If something has to give way it's the distance. The hard drive with no landing says
  what it needs too.
- The same for the rest: a tape's region and a well's nodes are there in full, and in Nearest or a search every row says which
  layer it's from.
- **Item stacks.** The loose parts and gear lying around the crash sites are a layer of their own under Hard Drives & loot (the
  map's name for that heading): "30 × Computer", the region, how far. Search "computer" or "heavy modular frame". Off in Nearest
  until you tick the layer. A stack you've picked up goes to Found by itself.
- **Back to where you died.** Die, respawn, and a line says "Press F10 to go back to where you died" (or the key you set). The
  same button is first in the F9 list. It puts you beside the crate with your things, not on it; no crate, and it's the spot
  itself, or the last safe ground when there's nothing to stand on. It's kept with the world until you've been back or died
  again. Your Return spot is the one you had before you died. In co-op it's your own death only.
- **A teleport waits while the game is paused.** In single player the world doesn't load around you in the pause menu, so a trip
  that started or finished there could set you down inside a hill. The two keys do nothing in that menu now, and a trip you
  pause goes on when you do.
- **Search takes your words in any order:** "hard drive modular frame" finds every hard drive that wants one. It no longer minds
  capitals in Russian, Greek and every other alphabet (1.1 only knew A to Z), and the list starts at the nearest match.
- The line under "Places", the headings and the Return button's line are there in full: nothing ends in "…" because a name is long.
- **The new GamesOMG logo.** The header's mark is the G Emblem the site has worn since 11-22, not the old gear.
- Your ticks, notes, saved places and settings from 1.1.1 carry over: the file is the same version and every place keeps its id.
  Everyone on a server updates together: a server on another version can't tick your list.
- 1.1.1 works on 1.2.5.2, FICSMAS (Steam build 27064678), the only game update since 1.2.5.1.

## 1.1.1
Fixes from the first in-game runs of 1.1.0.
- **Going back to 1.0.0 no longer costs you your places.** 1.0.0 reads 1.1's `places.json` but writes back only keys,
  ticks and Return, so a trip back to 1.0.0 dropped My places, notes, Recently travelled and the other settings. Every save
  now also leaves `places.v2.json`, a copy 1.0.0 never touches. Come back to 1.1.1 and what 1.0.0 dropped is put back;
  ticks and a Return spot from your 1.0.0 run are kept. (Already went 1.1.0 → 1.0.0? That copy didn't exist yet.)
- **1.0.0's folded headings carry over.** 1.1.0 dropped them when it moved your file to version 2. A layer you opened in
  1.0.0 opens, with its group; what you closed was closed in 1.1 already. 1.0.0's own list stays in the file, for 1.0.0.
- **Return's message names the key:** "Back where you were. Press F10 again to swap back." It said "Press Return", which
  reads as the Enter key. Picking the other action's key in Settings says "F10 already does Return to previous spot."
- **Settings › Controls:** Enter is refused as a key the panel uses itself, not as a typing key, and "pick one that
  doesn't, like …" never suggests a key you're already on.
- After you change a key, the Places list says the new one ("F6 closes this.") as soon as you leave Settings, not on the
  next open.

## 1.1.0
Made to look and work like the Planet Crafter mod's panel, the model for every GamesOMG Teleport mod.
- **Save a spot.** Save here keeps where you stand in **My places** (named for the nearest map place: "Near Iron Ore, Grass
  Fields"). Rename it, star it as a favourite, give it a short note, delete it (with Undo), go back to it any time.
  **Recently travelled** keeps your last five trips. Each world has its own list.
- **My places | Map places**, as two tabs. Map places is the Planet Crafter tree: **Nearest** at the top (tick a layer and its
  nearest places show there), then each heading folds open to its layers, and each layer to its places, 15 at a time with
  "Show 25 more". Chevrons, not + and –. The Found drawer stays at the bottom. Headings count what you've found, "3/48 found"
  (1.0.0 said "45 left"), the same way in every GamesOMG Teleport mod.
- **Smaller text and a narrower panel**, the same sizes as the Planet Crafter mod: 1.0.0 drew every word a third bigger.
  A **Text and panel size** setting goes from 70 % to 200 %.
- The gear-G mark and **Places** in the header, the orange line along the top, the same colours and icons.
- Pick a place (right-click it, or set clicks to select) and its actions show under the list: Teleport, Favourite or Save to
  My places, Mark found, Rename, Show on map (opens the GamesOMG map at that pin), Delete.
- **From clipboard** goes to a `/tp` line or place id you copied. **Return to <where you were>** says where Return goes.
- **Settings** (the gear): change the Places and Return keys in game (no file editing, no restart), text size, panel side,
  background, what a click does, close after a teleport; Help says what everything does.
- Every place row has a **+** for a short note of your own ("Come back later", "Locked", or your own words).
- What happened (saved, deleted, refused) shows at the bottom of the panel while it's open; the line at the top of the
  screen is for when it's closed.
- `places.json` is version 2. A 1.0.0 file reads as it is (keys, ticks, Return) and is copied to `places.v1.json` before
  1.1.0 first writes over it.

## 1.0.0
First release.
- 23 Nov 2026, same day: an **Easy-Install** zip joins the release, the mod and SML 3.12.1 (unmodified) laid out as the
  game folder, so one download installs both. The mod's files are the `-Windows` zip's, byte for byte.
- **Places** (F9): every Somersloop, Mercer Sphere, hard drive, Power Slug, boombox tape, resource node, geyser, resource well
  and starting area from the GamesOMG Satisfactory map, by the map's headings, nearest first.
- Ticks from your save: picked-up slugs, Somersloops and Mercer Spheres, looted hard drives and unlocked tapes move to a
  **Found** drawer by themselves; tick the rest yourself.
- Click a place: you land beside it at its own height (caves, overhangs, under your factory), after the area has loaded.
  **Back** (F10) returns you; press it again to swap back.
- Paste a `/tp X Y Z` line from the map's Copy Teleport Command into the search box.
- Works solo, hosting, as a guest and on dedicated servers (the server moves you).
- In your game's language: names, headings and buttons come from the game's own text.
