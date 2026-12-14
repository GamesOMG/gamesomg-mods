# Changelog: GamesOMG Teleport for Lord of Undead

## 0.2.1 (2026-12-14)
- **No more cut-off names.** A name too wide for its line goes on over a second one, in the list, a search and the Found drawer, and the
  layer, region and distance under it are whole again.
- **Fixed:** load another world without closing the game, and F10 went to a spot you had left in the first one. A Return spot now stays in
  its own world.
- The messages name the Return key you set, not always F10.
- No trip while a chest, a workbench or your base's window is open: it says "Close the game's window first". Your bag, the map and the
  others can stay open.
- Your settings and ticks carry over as they are.
- **Played on build 27226147 (Update #7), 2026-12-13**, solo, in English: installed over 0.2.0, its settings and ticks kept; long names in
  a search and in the Found drawer; a place and back; a second world, where F10 has nothing to go back to until you teleport there; a chest
  and the Summoning Altar stopping a trip, the bag and the map not. Not seen in the game: the base's window stopping one.

## 0.2.0 (2026-12-13)
- **The whole list, without typing.** F7 opens on the map's own headings, each with its found / all count. Open one with a click or
  Enter. Typing still searches, Enter still goes, and the search no longer stops at 200 places.
- **Tick off what you've found.** Every place has a tick box: click it, or press Tab. A ticked place moves to the **Found** drawer at
  the bottom, under the same heading, and back to its old spot when you untick it. The search finds it there too. Nothing is ticked
  for you.
- **Each world keeps its own ticks** (the game says which world is loaded: its slot and when it was made), in
  `BepInEx\config\GamesOMGTeleport`. They outlive a restart and a mod update, and your saves are never written. A damaged file falls
  back on the copy from before the last tick.
- Open the box again and it's where you left it, with the place you went to still picked, so a tick is one key away.
- Everything 0.1.0 did works the same: the `/tp` line, F10, minions coming along, Copy where I stand, Esc without the pause menu.
- **Three more places:** the Ponds, the cave in the Spider queen's lair and the Low chest by the Guard tower. No other landing moved.
- **Easier to read:** the grey text (counts, the line under a name, the hints) came out much darker in the game than it was meant to.
- If you die with the box open, it closes, so the game's "Hold Space to resurrect" gets its key. F7 still opens the list while you're dead.
- A name too wide for the box ("Enraged Berserker Spirit, Enraged Spirit · near Troll pyramid") no longer runs out of it: the "near" part
  goes on the line below. F10 with nowhere to go says so in red, and "1000 m" reads "1.0 km".
- **Played on build 27226147 (Update #7), 2026-12-13**, solo, in English: installed over 0.1.0; the headings, the search, Enter, ticking with
  Tab and with a click, the Found drawer, unticking; the ticks after a restart; a second world and a new world in a deleted one's slot, both
  starting with none; a `/tp` line, F10, two minions coming along, Copy where I stand, Esc without the pause menu; the three new
  places, stood on. Not seen in the game: the box closing when you die (the offline tests play it).

## 0.1.0 (2026-12-02)
- **Still fits build 27226147 (Update #7), checked 2026-12-08, no new download:** every game member the released DLL uses
  resolves in that build's interop assemblies, the source compiles against them unchanged, and no pin moved. **Played on it
  2026-12-10** (Update #7 changed Esc on panels and moved input settings): a copied `/tp` line, the search, F10 back, Esc closes
  the box with no pause menu behind it.
- First release, for Lord of Undead build 27054352 (Update #5) on BepInEx 6.0.0-be.793. First built for build 26969408
  (Update #4); the release DLL is compiled against build 27054352's own interop assemblies.
- **The hard landings re-measured 2026-12-01** (Borg-Cube, build 27054352, whose world moved no place): the pins the 11-29 survey marked hard to reach,
  the ones it couldn't reach, and every cave, were teleported to and then walked to on foot by a live character (no
  deaths). The places list is that fold: landings moved to the spot the character stood on, and caves whose floor the
  game's NavMesh does not cover land on the floor itself.
- **Proven in game 2026-11-28** (Borg-Cube, build 26969408): it loads; F7 opens the box, the search finds a place, Enter
  goes there; a `/tp` line goes straight there; F10 goes back and swaps back; a line with no ground under it is refused
  with nothing moved; Copy where I stand copies a `/tp` line; two minions came along. The first landing survey
  logged no alive flag and measured some rows on a dead character, so every pin was surveyed again 2026-11-29 with the
  fixed survey (every row: time, HP, alive before the teleport and at the measurement): the places list is that run's
  landings, every one measured alive. A pin whose landing is a fall-death zone, has no ground, or would put you on top
  of it has no entry.
- **F7** with a `/tp` line on the clipboard (the map's Copy Teleport Command) teleports straight there. With none, it
  opens the box (so does F7 when you're already standing at the copied spot): paste a line, or type a place from the map's own list (every pin: places, chests, ore, plants, camps,
  the enemies they hold), ↑ ↓ to pick, Enter goes. **F10** takes you back, and again swaps back.
- Moves you with the game's own teleport (`PlayerRespawn.TeleportTo`, the one its Teleport Stone uses), to a spot
  snapped to the game's walkable NavMesh within 4 m of the line, on the same level. No walkable ground: refused, nothing
  moves.
- A landing the survey stood on (a line copied from the map, matched to its place) may be a floor the NavMesh does
  not cover, such as a cave interior: there it lands on that floor at the line's own height, when no NavMesh is on that
  level and your body fits (added for the 2026-12-01 cave walk test; any other line keeps the NavMesh rule).
- Watches every landing for 3 s: a drop of more than 8 m, or the game's fall-death zone, puts you back where you stood.
- The minions following you within 40 m come along, each to a spot the game picks beside you.
- **Copy where I stand** puts your own spot on the clipboard as a `/tp` line.
- While the box is open the game gets no keyboard or mouse, so typing a place never moves you.
- Esc closes only the box: the game's pause menu no longer opens behind it (seen in the 2026-11-28 sitting, proven fixed
  in game the same day, both ways: Esc with the box open closes just the box; Esc with it closed still opens the pause
  menu). The game gets its keyboard back when you let go of the key that closed the box, so neither Esc, Enter nor F7
  reaches it as a fresh press. As a second guard, the game's pause entry points are held for half a second after the
  box's Esc, and a pause menu opening in that moment is closed again.
- With the game's god mode on (its console's `set godmode 1`), one fall-death zone no longer turns every later teleport
  into "That landing dropped you": the game clears its fall-death flag only when you die, so each move now clears it
  first (found in the 2026-11-28 survey, where it failed every landing after the first fall-death pin).
