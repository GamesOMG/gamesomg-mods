# Changelog: GamesOMG Teleport for HOOD

## 0.2.0 (2026-12-13)

One number for both versions again: the zip (it was 0.1.0) and the Steam Workshop / mods-folder one (it was 0.1.1) are the same scripts and
the same places.

- **The whole list, before you type.** The box used to be empty until you typed. Now it opens with every place under the headings
  our map uses, folded, each with how many you've found out of how many there are. Click a heading, or pick it with ↑ ↓ and press
  Enter. Typing still searches, and Enter still goes.
- **Tick off what you've found.** Every place has a tick box: click it, or pick the row and press Tab. The place leaves the list and
  goes to the **Found** drawer at the bottom, under the same heading. Untick it there and it's back in its old spot. A heading with
  nothing left disappears. Searching finds places in the drawer too. Nothing gets ticked for you.
- **Ticks are kept per save slot.** Start a new game in a slot and it starts with nothing ticked. A friend's game you join, or one with
  saving off, uses a list of its own. They're in `gamesomg_teleport_found.txt` in HOOD's user folder
  (`%APPDATA%\Godot\app_userdata\HOOD`), not in the mod's folder, so an update doesn't lose them, and neither does going from the
  zip to the Workshop version. Your saves aren't touched.
- A shop and the taxi stop in front of it can share a name (Square Hardware, Tenements Pizza, Eastside Gas). In a search those rows now say
  which is which.
- Come back to the box after a trip and the place you went to is picked, if its heading is open: Tab ticks it.
- The headings are in English in every language, like the box's other words.
- **Two shops join the list:** the Pawn Shop (Tower Row) and the Chop shop (Rust Lane). HOOD added both after 0.1.0 was built. There's
  nothing to buy or sell at the Chop shop yet.
- **Korean and Polish.** Play HOOD in either and the places show under the game's own names, like the other languages. The English names
  still find them.
- **One place is gone:** the Kastel crew in front of Kastel HQ. HOOD took that crew out of the city.
- Every other landing is the same spot as before.
- The examples in the empty box all find something now ("gang HQ" never did).
- Updating: the zip goes over the old files, same steps as the first time. Changed `GamesOMG\teleport.cfg`? Change it again, or keep your
  copy. The Workshop version updates itself and keeps your keys and ticks, but HOOD switches a mod off when its files change, and the title screen
  doesn't say so: F7 just does nothing. Open MODS, click our switch and press ENABLE. It's on at once, no restart. In co-op everyone needs
  the same version.
- **Played 2026-12-13 on HOOD 0.14.38 (Steam build 27245245), solo,** this zip and the mods-folder version: everything above in a real save slot,
  from a real keyboard and mouse, with a restart, an update from 0.1.1 and a new game in between. Not in co-op.

## 0.1.1 (2026-12-08, Steam Workshop version)

Built 2026-12-08 for HOOD's own mod loader (0.14.36, Steam build 27238748). Same places, same landings, same keys as 0.1.0.

- **Still works on 0.14.38 (Steam build 27245245), played 2026-12-10, no new version:** 0.1.1 through the game's loader (Mod Guard
  "Scan: OK") 37 checks green, 0.1.0 through `override.cfg` 24 green, real F7 and Esc both times. 0.1.0 now gets the game's one-time
  "Unchecked scripts" card on the title screen; it blocks nothing.

- Runs from HOOD's mods folder or the Steam Workshop: `mod.json` (`workshop/`), no `override.cfg`. Turns on and off in the MODS window
  while the game runs.
- **SETTINGS** in the MODS window: pick both keys. They change at once and are kept in `user://gamesomg_teleport.cfg`.
- The copy beside `HOOD.exe` is there too: that one keeps the keys, this one stays quiet and its SETTINGS says so.

## 0.1.0 (2026-11-28)

Built 2026-11-28 for HOOD Early Access 0.14.17 (Steam build 26998953, Godot 4.7.2). Tested in game the same day: every
place's landing is a spot a live character stood on (the pin in the open, else its street door, else the pavement beside it).

- **F7**: a `/tp x y z` line on the clipboard (the map's Copy Teleport Command) takes you straight there. Nothing copied, or
  you're already standing there: the box opens. Paste a line or type a place, ↑ ↓ to pick, Enter (or a click) goes.
- **F10**: back to where you stood before your last teleport; again swaps back.
- **Copy where I stand** in the box: your spot as a `/tp` line.
- Lands with the game's own move (`Player.teleport`), on ground the game's own check (`Player._standable`) says you fit,
  with room found within 3 m when a car or a crowd is on the spot. Upstairs interiors: woken the moment you arrive.
- Refuses, moving nothing: no ground, outside the city, no room to stand, while you're down, ragdolled, in a car, sitting,
  carrying something, during a heist, with one of the game's menus open, during the cutscene.
- Watches the landing: dropped more than 6 m in the first seconds = back where you stood.
- The box is one of the game's own windows, so the game frees the mouse, stops your character walking while you type, and
  Esc closes only the box (never the pause menu).
- Installs beside the game with Godot's own `override.cfg`: no loader, no DLL, nothing of the game's changed.
