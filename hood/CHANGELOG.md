# Changelog: GamesOMG Teleport for HOOD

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
