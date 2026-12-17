# Changelog: GamesOMG Teleport for Satisfactory

## 1.3.2 (2026-12-17)
A trip home after several jumps could crash the game. The mod now starts loading the destination before moving
your camera. A long jump can take a moment. Once you land, F10 works immediately. If you press it while a trip
is in progress, wait for the landing and press it again.

The destination list, saved places and key bindings are unchanged. We replayed the crash sequence and logged
2,990 arrivals and 499 F10 returns across solo runs on Windows (Steam 27395895, CL 588266) with the fix.
We haven't play-tested this patch with a guest, on Epic or on a Linux server.

## 1.3.1 (2026-12-15)
Played in the game on 14 Dec 2026 (1.2.5.2, build 523335): solo, and as a guest on a dedicated server, with 1.3.0 and with
1.3.1 on the server. Not played: two players at once, the Linux server build, the Epic version.
- **Nothing hurts you while a teleport holds you, nor for 5 seconds after you land.** Up to 1.3.0 you hung over the spot while it
  loaded, couldn't move, and whatever lives there had a free go at you. A free Hard Drive in Titan Forest could kill you before you
  took a step. Creatures, gas, radiation and falls: none of them counts until the five seconds are over, and where something would
  hurt you the line on arrival says so.
- It isn't a way through a fight: land again within a minute and it's 1 second, and a trip of under 10 m or one that puts you back
  gives none. Gas and radiation start on you when it ends, so have the mask or the suit on. Your God Mode setting isn't touched, on or off.
  In co-op this is the server's doing: it needs 1.3.1 there.
- **It tells you what's bad where you land.** Gas, spores and radiation are in red on the place's row. Pick the place and it says what
  to put on first ("You land in poison gas and radiation. Gas Mask and Hazmat Suit on first."), and the line when you arrive says
  it again. Drops one step away, deep water, clouds close by and the creatures that attack are in the picked place's bar, not on
  the row: two places in three have one.
- The same for a `/tp` line copied off the GamesOMG map and for a place under Recently travelled.
- It comes from our survey of every landing, so it knows nothing about a spot that isn't in the list, and nothing about what you've
  cleared out since.
- **"Combat zone, enter at your own risk"**, also in red, is on a place with three or more strong creatures within 50 m: alpha hogs and
  spitters, cliff hogs, alpha and gas stingers. 91 places have it, 50 of them item stacks and 7 Hard Drives. One, a SAM node, says "at night", because
  that's when they come. Pick the place and the bar names
  the ones close to the landing.
- **71 landings moved**, most by a few metres, and none is more than 22 m from its place. 62 were inside a rock or right behind its face: you
  see out from in there but not where you are. Seven were deep in a gas cloud, one was under the ground (a Hard Drive in Rocky
  Desert), and one had a hole beside it with nothing below.
- **15 places lost their landing**: 14 inside a rock and one deep in gas, with nothing better within 25 m. They say "no checked landing yet",
  as eight did before.
- **42 more moved and 4 more taken out, because the game has something on the spot that our survey never saw**: a boulder, a plant or a
  stalagmite you can clear away, or a closed crab hatcher that opens when you come. 1.3.0 then looked round the place, and one of the
  first spots it tried could be inside the rock next to it. Two keep their old spot: there you're put a step beside it.
- **When a spot is taken** (you've built on it, a boulder or a stalagmite you haven't cleared is in the way) you land a step or two beside
  it, on the same side of any rock, and not on top of the boulder. That goes for the list, for coordinates with a height and for your own places.
  1.3.0 looked round the place again, which could put you inside the rock next to it. Where a moved landing has no room and nothing
  beside it either, you stay where you are and it says so.
- **The map's line for a place is now the same trip as a click on it in the list**: same spot, and you look at the place. 1.3.0 looked for
  the floor from higher up, so with a ledge over the landing you could end up on the ledge, and it turned you round at random, or to
  the east.
- A spot of your own keeps you looking the way you did. In co-op that part is the server's version's doing.
- Plays with 1.2.0 and 1.3.0 on the other side, as a guest or as the server.

## 1.3.0 (2026-12-14)
Played in the game on 14 Dec 2026 (1.2.5.2, build 523335): solo, as a guest on a dedicated server, and 1.2.0 and 1.3.0 together both
ways round. Coordinates without a height were played solo, after the rest.
- **Your doggos, and a button that brings one to you.** At the end of My places, under **Doggos**: every tamed Lizard Doggo in the
  world by name, its region and how far, nearest first. **Bring here** puts that one on the ground beside you. Clicking the row does
  nothing; with the keyboard it's Up/Down to the row, then Enter.
- The game doesn't keep who tamed a doggo, so the list is every tamed one, and in co-op everybody has the same list. Wild ones are
  never in it.
- It lands within 4 m of you, at your height, in your sight, on floor with room for it, not a step from an edge. Nowhere like that,
  or you're in a vehicle, in the air, swimming or down: it stays where it is and you're told why.
- A moment after the move the mod looks again and says "Rex is here.", or what went wrong and where it is.
- It can still walk off an edge afterwards, and a long fall kills it for good. So does a shot meant for you. Bring it somewhere
  walled or flat, with nothing after you.
- `allowGuests` in `server.json` covers it, as it does teleports.
- A player on 1.2.0 and a server with this version (or the other way round) can still play together. The one on 1.2.0, or the guest
  of a 1.2.0 server, has no Doggos heading.
- Nothing about doggos is written to `places.json`.
- **Enter does what the ring says.** With a `/tp` line from your clipboard in the box and a place ringed from last time, Enter went
  to the line. Now the line takes the ring away, and a row you pick after that is where Enter goes.
- **Two numbers are enough.** The box on F9 and **From clipboard** only took `/tp X Y Z`, and most maps give you X and Y. Now
  `1499, 1467` works, with or without `/tp`, and so do `1,499, 1,467` and the in-game map's whole
  *Coordinates:* line. If they're a place's own numbers you land at that place, cave or not. If not, you land on the surface and the
  line says no height was given: anything in a cave is below you.
- One number is still a search: "90" finds stacks of 90, "5 modular" finds hard drives. Works on a server that still has 1.2.0.
- A longer line at the bottom of the panel stays up longer.
- **Every item stack can be clicked.** All 703 have a landing now, 2.5 m beside the stack, found on our own server by a stand-in
  with your size that looked for floor, room and a clear view there. We stood at 28 of them in the game. 1.2.0 listed them without
  one.
- **40 stacks had the wrong name.** 1.2.0 went by what a stack looks like in the files; now the game itself was asked what's in
  each one. What it called "30 × Computer" in one spot is 30 × Heavy Modular Frame.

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
