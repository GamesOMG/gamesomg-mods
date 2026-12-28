# Changelog: GamesOMG Teleport for Grounded 2

## 0.4.4
- Land beside the Mega Milk Molar under the yellow flyer in the Entrance Area.
- In the Greenhouse Area, step forward along the sill to reach the Moldy Milk Molar.
- Land clear of the web beside the Ice Cream Cart Area Moldy Milk Molar.
- Face the Cracked Rock in the Ceremony Area from the tunnel floor.
- The Empty Terrarium now warns you about a spider web at the landing.

## 0.4.3
- The Snackbar Front Area Milk Molar now lands you beside the molar, clear of the cave wall.
- Sinkhole Anthill: South Entrance now lands you outside by the leaf, above ground.

## 0.4.2
- **Nothing hurts you while a trip holds you, nor for 5 seconds after you land.** You hang there for a moment until the area
  has loaded and can't move, and whatever lives there could have a free go at you. Now it can't. The five seconds start once
  you're on your feet, also when the trip fails and puts you back. God mode from another mod stays as you left it.
- **Your save doesn't keep it.** Quit in the middle of a trip, load again, and you can be hurt as normal.
- **Safer:** it says "You're at ..." only once you stand. With no ground it tries again, then takes you back. The old
  version had a gap there. In our test it caught every fall anyway.
- **Safer:** die on the way back to where you died, and F8 takes you to the new spot. The old version could lose it. In
  our test it didn't.
- Tested in the game, hosting solo: a bug biting the whole time took nothing during a 15-second hold, and it could bite again
  5 to 6 seconds after the landing. As a guest in someone else's game it isn't tested, so don't count on those
  five seconds there.

## 0.4.1
- **Favorites.** Every place has a star. Click it and the place moves up to Favorites, right under My places, in every world. Click it
  again and it goes back.
- **Match my save**, a button at the bottom of the panel. Ticked something you never picked up? It finds the things you ticked
  that are still lying out there and puts them back in the list. The first press says how many and which, the second does
  it, and **Bring back** undoes it, also after a restart.
- It leaves alone what the game can't tell: Eggs, Toenails, Weak Spots, chests, remains, Gunked-Up Doors, and places you travel to.
- **The Toe Biter egg is in the Eggs list.** Its row says Papa Toe Biter is there too.
- **New group: O.G.R.R. bugs.** Every one of them drops a Buffin' Gland for your buggy. Most only turn up once the story gets there.
- **New group: Rare resources**, the ones with only a handful of spots in the whole yard: Lingonberries, Cattails, Key Limes, Charcoal
  and the Supreme Quartzite, Marble and Bismuth.
- The Moldy Milk Molar at 48 N / 51 E hangs in mid-air. Its row says so, and you land on top of it now, not on the
  ground far below.
- The one at 40 N / 31 E sits on a ledge over the greenhouse glass. You landed behind the glass; now you land on the ledge.
- The Mega Milk Molar in the trash-can top is under the flyer you land on. It says so once you're there.
- **Fixed:** a molar with nothing left at its spot could stay in the list, because the game itself never counted it. Stand there for a
  few seconds and it goes to Found. One you broke and left the core of stays in the list: the core is still there.
- **Fixed:** on a far trip you could fall because the ground there hadn't loaded yet, and end up back where you started. It tries
  again by itself now.
- **Fixed:** with more than nine tenths of the yard's one-time things taken, uniques, shards, rocks and receivers would have come
  back into the list.

## 0.4.0
- **Die, and F8 takes you back to where it happened.** Once you're up again a line at the top says so, and the panel has the same
  button on top. It sets you down beside your pack, not on it. Where there's no floor near it, on the last ground you stood on.
- It's kept per world until you've gone back or died again, also after you quit. The spot Back had before survives a death.
- **What you've already collected goes to Found by itself**, also on a save from before you had the mod: Milk Molars of all three
  kinds, flavor schemes, disks, notes, audio logs, recipes, keys, Critter Capz, raised transmitters, uniques, upgrade shards and
  the rest of what the yard gives once. Chests and remains when you're near an empty one. It asks the game; it doesn't guess.
- A green tick is the game's, an orange one is yours, and yours always wins. The switch is at the bottom of the panel
  (`AutoFound` in `settings.txt`).
- Eggs, Toenails and Weak Spots grow back, so those stay yours to tick.
- **Fixed:** F8 pressed with a note, your backpack or a menu open moved you and left that window stuck on screen. It asks you to
  close it first now.
- Updating keeps your `settings.txt`: the mod makes the file itself, so it's no longer in the download.

## 0.3.0
- **The list has the things you go looking for now**, each under the game's own name: Milk Molars, Mega Milk Molars, Moldy
  Milk Molars, Optical Disks, SCA.B 2K Flavor Schemes, Critter Capz, Eggs, O.R.C. Receivers, Notes & schematics, Audio Logs,
  Recipes, Quest items, Unique weapons & trinkets, Ominent Chests, Ominent remains, Keys, Chewed Gum, Upgrade shards,
  Toenails, O.R.C. Transmitters, Ranger Stations, Resource Analyzers, Workbenches, PTS tubes, Cracked Rocks, Gunked-Up Doors
  and Weak Spots. 0.2.1 had outposts, labs, MIX.Rs, wonders and bosses only.
- A molar's row is its area with its N / E, and says when it's underground, so two in one area can be told apart.
- **Typing takes more than one word:** *molar fire pit* lists the molars at the Fire Pit, *chest pine hill* the chests there. An
  outpost or a wonder still comes before a disk or a note with the same name.
- Each one lands where we stood beside it in the game, facing it. A thing we couldn't find a safe spot beside has no row.
- The list stays quick with everything in it: a row is made when you open its group, and ticking a place off no longer
  rebuilds the panel or jumps it back to the top.
- Your found ticks, My places and key settings carry over. Nothing to redo.

## 0.2.1
- **Found ticks really are per world now.** 0.2.0 looked for the world's id in the wrong place, found nothing on game
  0.6.0.5, and kept one list for every world. 0.2.1 reads the id the game gives the loaded world (the same one its save
  folders carry, `(ID-…)`), so each world has its own `ticks-<that id>.txt`. A 0.2.0 `ticks.txt` carries into the first
  world you open the panel in (the old file is kept as `ticks-carried-into-<id>.txt`).
- Long place names wrap inside their own column instead of running into the PTS / N · E / UNDER WATER text on the right.
  The search box's hint fits the box, the map link at the bottom stays inside the panel, and the group headings' fold
  marks are + and – (the font has no ▸ ▾, so 0.2.0 showed a box there).
- Typing a place's name and pressing Enter goes to that place, even when it's in the Found drawer. 0.2.0 picked the first
  place in the same area instead ("pergola" with Pergola found went to the Crow's Nest).
- A name you type for Save here is cut at 48 letters, never through the middle of one (names typed in any language).

## 0.2.0 (unreleased)
- The panel slides in from the right side, full height and see-through, like the Planet Crafter mod's.
- **My places:** Save here keeps where you stand (the name you typed, or "Near <place>"); × removes one. Kept in
  `my-places.txt` next to the mod, so they hold across your worlds (one yard).
- **Groups fold:** My places, Outposts, Labs, MIX.R, Wonders, Bosses are drop-downs (click, Enter, or ← →); typing opens
  every group with a match.
- **Tick places off:** the box on each row; each group counts "found / all". Meant to be kept per world; on game 0.6.0.5
  every world shared one `ticks.txt` (fixed in 0.2.1).
- An F8 Back button in the panel too.
- **Found drawer:** a ticked place leaves its group and drops into a closed **Found** drawer at the
  bottom, under the same heading and in the same order; untick it and it goes back. A heading with nothing left above
  disappears; the drawer shows only when something is in it.
- Abyss outposts (and The Wall) land inside at their own tube door; places that land you under water say UNDER WATER.

## 0.1.0 (unreleased)
- First build. **F7** opens the panel: paste a `/tp` line copied from a pin on the GamesOMG Grounded 2 map and press
  Enter, or type a place's name and pick it from the list (outposts, labs, MIX.R, wonders, bosses, in the game's own
  names). **F8** takes you back to where you were; press it again to swap back.
- Moves you with the game's own fast-travel call (the one the PTS uses), the engine's teleport as a fallback.
- Watches every landing: if you keep falling, or the area never finishes loading, it puts you back where you were.
- Each listed place lands where our in-game survey stood beside it (underground outposts at their own floor), never on it.
