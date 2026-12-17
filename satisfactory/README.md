# GamesOMG Teleport for Satisfactory

Every hard drive and what it needs to open, item stack, Somersloop, Mercer Sphere, Power Slug, boombox tape, resource node,
geyser and resource well from the [GamesOMG Satisfactory map](https://gamesomg.com/satisfactory-map/), as a list in game. Press
**F9**, click one, and you're standing beside it. At its own height: inside the cave, under the overhang, under your factory,
not on the roof above it. **F10** takes you back, and after a death it takes you back to the crate with your things. **Save
here** keeps your own spots (your base, that cave entrance) in **My places**, to go back to.

The list reads your save. Slugs, Somersloops, Mercer Spheres and item stacks you've picked up, hard drives you've taken and
tapes you've unlocked move into a **Found** drawer by themselves. Nodes, wells and starting areas you tick yourself.

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

We built the mod with help from Claude and Codex and tested it in the game.

**1.2.0, tested in game** by us on 13 Dec 2026 on 1.2.5.2 (build 523335, Steam
27064678) with SML 3.12.1. Solo: what every kind of hard drive needs, in the list, a search and the Found drawer, in English,
German and Russian; a stack picked up and in Found by itself; a click, a pasted /tp line, Save here, Return; 1.1.1's places file;
and back to the crate after a death on open ground and one from a fall, the second after quitting and loading. As a guest on a
dedicated server: a trip, a stack's tick from the server's save, and back to the crate. Every place's row in every language the
game ships, with the game's own font widths, is checked by tests outside the game (`tests/run.mjs`).

**1.3.0, tested in game** by us on 14 Dec 2026 on the same build. Solo: doggos we tamed ourselves, one named and carrying something,
brought from 24 m to 5.6 km away, with the button and with Enter. What the named one carried was still with it after loading a
save, and after quitting and starting again they stood where we had left them. No room, one of the game's windows open, or us in the
air: the doggo stayed where it was and the line said why.
28 item stacks all over the map: each was right there, with the name and number the game gives it. Coordinates without a height: a
place in a cave, an item stack, open ground, the in-game map's whole line from the clipboard, and open sea and a spot outside the world,
both refused. As a guest on a dedicated server:
the server's doggos in the list, one brought and petted, and guests turned off. A 1.2.0 player on a 1.3.0 server and the other way
round: connected, teleports work, no Doggos heading. Not tested: two players at once, and the Linux server build in play.

**1.3.1, tested in game** by us on 14 Dec 2026 on the same build. Solo, with God Mode off: at seven landings beside creatures, in gas
and in radiation nothing hurt us while the teleport held us, nor for five seconds after, and then it did. A second trip within a
minute gave one second. The red lines for gas, radiation and a combat zone were on the row, in the bar and in the line on arrival.
The first 72 landings that moved were all stood on. As a guest on a dedicated server: the same protection with 1.3.1 on the server,
and none with 1.3.0 on it; of 57 later landings, map pins among them, 52 ended exactly on their spot and five a step beside it.
Not tested: two players at once, the Linux server build in play, and the Epic version.

**1.3.2 crash fix, tested solo** on 17 Dec 2026 on Windows, Satisfactory 1.2.5.3 (Steam 27395895, CL 588266) and SML 3.12.1.
The destination starts loading before the camera moves. We replayed the trip home that crashed and then checked
2,955 listed landings, 35 alternate coordinates and 499 F10 returns across multiple sittings with the fix.
These checks recorded arrivals. They do not certify every spot is clear of obstacles. We did not test a guest with this patch.

**The versions before it:** 1.1.1 was played by us on 1.2.5.2, FICSMAS (Steam build 27064678).
First on 1.2.5.1 (build 520140) with SML 3.12.1, 23 Nov 2026: solo (the host path: a cave, an
overhang, under a factory, a far hard drive, Back, a pasted /tp line, from a vehicle, German and Japanese, switching worlds)
and as a guest on a dedicated server (moved by the server, Found from the server's save, guests turned off, a server without
the mod). That was 1.0.0. 1.1.0 kept its teleport and save reading and brought the new panel (My places, Settings),
run in game on 24 Nov 2026: Save here, Rename, a map place, a saved spot, Return both ways, Recently travelled, and a key
changed in Settings (F9 to F6 and back). 1.1.1 fixes what those runs found; its places file and key rules are checked by
tests outside the game.

**Languages:** the list speaks your game's language, in the game's own words. Every place, region, item, tape and purity
name comes from the game itself, and so do the headings, the search box's hint and Close: set Satisfactory to German, and
the headings say *Elektroschnecken* and *Festplatten*. That covers every language the game translates (Chinese, Japanese,
Korean, Russian, Polish, French, Spanish, Portuguese, Turkish, Arabic and the rest). What the game has no word for stays in
English: the buttons (Save here, Return, Teleport), the tabs, the **Found** drawer, Settings, the hints and the messages, and
the "Resource wells" heading. The item stacks' heading is the game's own word for *Parts*, and the doggos' is its word for one
*Lizard Doggo* (German: *Echsenhund*), because it has none for several. Coordinates work in any language, with the in-game map's own *Coordinates:* in front or without.

## Install

Needs Satisfactory on Windows (Steam or Epic) and SML 3.12.1 or newer, the mod loader made by the Satisfactory Modding team.

**Satisfactory Mod Manager:** search *GamesOMG Teleport* and click Install. It adds SML too. No manager? You don't need it.

**Easy install** (the mod and SML in one zip):
1. Download `Satisfactory-GamesOMG-Teleport-<version>-Easy-Install.zip` from
   [Releases](https://github.com/GamesOMG/gamesomg-mods/releases).
2. Open the game folder. The window that opens has `FactoryGame` and `Engine` in it.
   - **Bought it on Steam?** Library → right-click Satisfactory → Manage → Browse local files.
   - **Bought it on the Epic Games Store?** Library → the three dots on Satisfactory → Manage → the folder icon beside
     Installation.
3. Open the zip, press Ctrl+A and drag it all onto an empty spot in the game folder's window, not onto a folder in it. You
   now have `FactoryGame\Mods\SML` and `FactoryGame\Mods\GamesOMGTeleport`.
4. Start the game, load a world, press **F9**.

The Easy-Install zip is built by `easy-install.ps1` from the two published zips, each file byte for byte: SML 3.12.1's
`SML-Windows.zip` (GPL-3.0; its licence and source link ride along in the zip) and our `-Windows.zip`.

**Already have SML** that you put in yourself: download `Satisfactory-GamesOMG-Teleport-<version>-Windows.zip` and unzip it into
`FactoryGame\Mods\GamesOMGTeleport`. Your SML stays as it is.

**SML by hand:** `SML-Windows.zip` from [SML 3.12.1](https://github.com/satisfactorymodding/SatisfactoryModLoader/releases/tag/v3.12.1),
unzipped into `FactoryGame\Mods\SML`.

**Multiplayer:** the host or the dedicated server needs the mod, and so does everyone who joins: the server is what moves
you, so the teleport works the same on a dedicated server as in single player. A dedicated server takes `SML-WindowsServer.zip`
or `SML-LinuxServer.zip` and our `-WindowsServer` or `-LinuxServer` zip, into the same two folders under its own
`FactoryGame/Mods`.

## Use it

| Key | What it does |
|---|---|
| **F9** | Opens **Places**. Click a place to go there. Up/Down and Enter work too. Esc or F9 closes it. |
| **F10** | **Return to previous spot**: where you stood before your last teleport. Press it again to swap back. After a death it goes back to where you died first (below). |

Other keys: **Settings** (the gear at the top of Places) → **Controls** → Change, then press the new key.

**Inside Places** (the Planet Crafter mod's panel: the same layout and sizes):
- **From clipboard** goes to the coordinates, `/tp` line or place id you copied. **Save here** keeps where you stand in **My places**.
  **Return to …** goes back to the spot you left, and says which one.
- **My places**: your favourites first, then your saved places, then **Recently travelled** (your last five trips), then your
  tamed doggos under **Doggos** (below).
- **Map places**: **Nearest** at the top lists the nearest places on the layers you tick. Under it are the map's headings
  (Alien artifacts, Hard Drives & loot, Power Slugs, Resource nodes, Resource wells, Starting areas; in another language,
  the game's own word for each). A heading opens to its layers, a layer to its places, nearest first, 15 at a time.
  Each row says what matters about the place and how far it is. What a hard drive needs is on its own line, whole, in every
  language: how many of which part, how many MW, or that it opens free. The game asks for one or the other, never both.
- **Item stacks**, under Hard Drives & loot: the loose parts and gear lying around, "30 × Computer", nearly all of them by a
  crash site. Each is there once per world. Take part of a stack and it stays in the list; take all of it and it's Found.
- The box at the left of a place marks it found: it moves to **Found**, under the same heading. Click it again to put it
  back. A green box the game ticked means the save says it's collected; that one stays in Found. **Hide found** hides the
  drawer; the **Nearest / A–Z** chip sorts.
- **+** on a row adds a short note ("Come back later", "Locked", or your own words). It never marks the place found.
- Right-click a place to pick it without going: Teleport, Favourite (or Save to My places), Mark found, Rename, Show on
  map (the GamesOMG map, at that pin), Delete (with Undo).
- The search box filters by name, region or cost: "computer" finds the stacks of them and the hard drives that want them.
- **Coordinates go in the same box**, then Enter. Two numbers are enough: `1499, 1467`, the way the in-game map and the
  GamesOMG map's cards show them; `1,499, 1,467` is read too. With a height it's a **`/tp X Y Z`** line, which the map's **Copy Teleport
  Command** gives you. If one of these is on your clipboard when you press F9, it's already in the box: just press Enter.
  - **Two numbers that belong to a place in the list** take you to that place's own landing, in its cave if it's in one.
  - **Any other two numbers** take you to the surface there, and the line says so. A cave below needs the height.
  - One number on its own ("90") is still a search, and so is anything with a word in it ("5 modular").
- **Settings**: Controls (keys), Appearance (text and panel size, side, background), Behaviour (what a click does, close
  after a teleport), Help.

## When you die

The mod remembers where, for that world. Once you've respawned, a line at the top says **Press F10 to go back to where you
died** (with the key you've set), and the same button is the first thing in the F9 list.

- It puts you beside the crate with your things, not on top of it. The game drops that crate on the last safe ground it saw you
  on, so if you fell into a pit, that's where you and it are.
- No crate (you carried nothing, or your world keeps your inventory): the spot itself, or that last safe ground when there's
  nothing to stand on.
- No safe spot at either: you stay where you are, it says so, and the death stays remembered.
- It's kept until you've been back, on foot or with F10, or died again. Leaving the game doesn't lose it.
- F10 is Return again after that, to the spot it had before you died.
- In co-op and on a dedicated server it's your own death only, and the server moves you, as with every teleport.
- Whatever killed you may still be standing there.

## Doggos (new in 1.3.0)

Every tamed Lizard Doggo in the world is at the end of **My places**, under **Doggos**: its name, the region it's in, how far it
is, nearest first. One nobody named is called Lizard Doggo. Press **Bring here** and that one is put on the ground beside you, so
press it at your base. No tamed doggo, no heading.

- **The button brings it, the row doesn't.** Clicking the row takes you nowhere and moves nothing, it only puts the blue ring
  there. With the keyboard: **Up/Down** to its row, then **Enter**.
- **"Yours" means every tamed one.** The game doesn't keep who tamed a doggo. In co-op everybody sees the same list and can bring
  any of them, as anybody can already pet, rename or empty one.
- **Where it lands:** 1.5 to 4 m from you, within 1 m of your height, in your sight, on floor with room for it, and not a step
  from an edge. Nothing like that beside you: it stays where it is, and the line says so. It also stays put while you're in a
  vehicle, in the air, swimming or down, and while it's knocked over or another player is busy with it.
- **A moment later the mod looks again** and tells you: "Rex is here." If it died or wandered off in that moment, the line says
  that instead, and where it is.
- **It can still walk off an edge afterwards.** It follows whoever it notices, or wanders. It has little health, and one that
  falls far dies and is gone with its name. The mod can't stop that: **bring it somewhere walled or flat.**
- **Not while something is after you.** What's shot at you hits it too. In our own test we stood under fire, and two doggos that had
  just arrived were dead within half a minute. With Creature Hostility on Passive it didn't happen again.
- It's the same doggo that's moved, with its name and what it carries. The mod doesn't make it stay, follow or heal, and it
  keeps nothing about doggos in `places.json`. They have no tick and aren't in Found or Nearest.

## How the landing works (read this before you complain)

- **Beside the place, at its height.** It looks for floor in rings around the place, starting just above the place's own
  height and looking down. That's how a cave Somersloop lands you in the cave and not on the hill over it. It wants floor
  you can stand on, room for you, and a clear view of the place. An item stack or your crate: a step or two away, never on it.
- **It waits for the world to load.** Far trips hold you at the destination for a moment while the area streams in (on the
  server and on your side), then put you down. You can't move during that.
- **Nothing hurts you while it holds you, nor for 5 seconds after** (from 1.3.1, and in co-op it's the server that needs 1.3.1). That's
  creatures, gas, radiation and falls. Where something would hurt you, the line on arrival says so. Land again within a minute and it's
  1 second, so it gets you out of a fight, not through one. After that you're on your own: your God Mode setting stays as you had it.
- **No safe spot, no teleport.** If there's nothing to stand on, you're put straight back where you were and told so. A place
  the survey found no landing for says "no checked landing yet" and can't be clicked. A few are: high up on rock arches, in
  treetops, inside a rock.
- **It says what's bad there, and still lands you in it.** Gas, spores and radiation are in red on the place's row; pick the place and it
  says what to put on first, and what else is there: a drop one step away, deep water, clouds close by, creatures that attack. The
  line when you arrive says the gear and the drop again. It's from our survey of the list's own landings (and the map's `/tp` lines for
  them), so your own coordinates get no warning, and a Stinger you shot last week is still in it.
- **"Combat zone, enter at your own risk"** is red too: three or more strong creatures within 50 m (alpha hogs and spitters, cliff hogs,
  alpha and gas stingers). "At night" in it means that's when they come. Pick the place and the bar names the ones close to the landing.
- **Coordinates without a height** look for the ground from the sky down, so you land on the highest thing there: a hill, a rock
  arch, the roof of your factory. Never in the cave under it.
- **Not from a vehicle**, not while down or respawning.
- **The panel doesn't pause the game.**

## Dedicated servers

The server keeps one setting in `server.json`, in the server's own install folder under
`FactoryGame/Saved/GamesOMGTeleport/` (a game you host from your own PC keeps it beside your `places.json`):

```json
{ "allowGuests": true }
```

`false` lets only the host teleport (on a dedicated server, nobody). Restart the server after changing it. From the version with
the doggos on, it covers **Bring here** too.

That version and 1.2.0 can play together: whoever is on 1.2.0, or joins a server that is, just has no Doggos heading. Anything
older than 1.2.0 has to update first, and the mod loader says so when you join.

## Where your places live

`%LOCALAPPDATA%\FactoryGame\Saved\GamesOMGTeleport\places.json` (paste that into the Explorer address bar): your places,
notes, Recently travelled, found marks, where you last died and settings, per session (and per host, as a guest). Ticks the game makes for you
aren't stored there: they're read from the save each time. `places.v2.json` beside it is the same file, kept where 1.0.0
never writes: go back to 1.0.0 and return, and your places come back from it. `places.v1.json` is your 1.0.0 file as it
was before 1.1 first wrote over it. Show on map opens your browser only when you press it; the mod
makes no network calls of its own.

## Uninstall

Delete `FactoryGame\Mods\GamesOMGTeleport`. To remove every trace, also delete `%LOCALAPPDATA%\FactoryGame\Saved\GamesOMGTeleport\`.
The mod keeps nothing in your world. The mod loader does note which mods a save was played with, so the first time you load
that save without it you get a "Modded Save" warning naming GamesOMG Teleport: press Confirm and nothing goes missing.

## Source and licence

MIT. Source: [github.com/GamesOMG/gamesomg-mods](https://github.com/GamesOMG/gamesomg-mods) (folder `satisfactory`).
Bug reports: [issues](https://github.com/GamesOMG/gamesomg-mods/issues).
