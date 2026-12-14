# Changelog: GamesOMG Teleport for Subnautica 2

## 0.2.0 (2026-12-13)
- **The list has the rest of the map in it.** New headings: Gateway spires, Axum glyphs, The Bloom (its cores and nodes, and the
  angel comb), Supplies (crates, lockers, first aid kits), Rare materials (Metal Salvage, Enamel Husks, Collector Curio and the
  like), Blueprints: base & power, Blueprints: decor. Every pin with a Copy Teleport Command button on our map is in the list
  now. The old Blueprints heading is called Blueprints: tools & vehicles, as on the map.
- **Nearest first.** A heading lists its places from the closest one out, as you stood when you opened the panel. It shows a
  page at a time, with a **Show more** row at the bottom of it. The counts and the search always cover the whole list.
- **Search:** typing a place's full name goes to the nearest place called exactly that (*coral jar* is the Coral Jar, not a
  Small Coral Jar that's closer). A crate or a locker says what's in it on its row, and you can search for that (*distraction flare*).
- Axum glyphs are listed by kind, like blackboxes and audiologs: what they say is story. `ShowSpoilers = yes` in
  `settings.txt` shows the words.
- **Hot water says so.** The whole Graveyard is 85 °C, landings included (read on the game's own gauge). Those rows say it, a pasted
  line says it before you press Enter, and the mod says it when you arrive. Without Heat Tolerance you last about 20 seconds in it.
- **The hot cave is in the list.** You don't land beside things in it: you land at one of its mouths, and the row says how far it is
  to swim, which way, how deep and how hot it is there.
- After a click in the list you can type again straight away. Before, the box had lost the keyboard until you clicked it.
- A click on a row goes to that row, also with a `/tp` line still in the box. A panel you open again starts at the top with
  nothing picked.
- Save here never names a spot after a stool: an unnamed spot is "Near" a place, a spire, a cave, a glyph, a find of the story,
  or a tool's blueprint.
- **Your ticks and saved spots carry over** from 0.1.1: every place it had is still here under the same id.

## 0.1.1 (2026-12-10)
- For Tar Trek Hotfix 2 (v0.2.0.2, Steam build 27219222). Re-tested on it in single player: the panel, search, Enter, F9
  back, 100 places in a row through the mod's own teleport, the game's own save, and loading that save with the mod on. Hotfix 2
  warned that community mods may crash until updated: this one does not. Nothing changed in the mod but its version number.

## 0.1.0 (2026-12-08)
- First build. **F7** opens the panel (it slides in from the right, full height, see-through): paste a `/tp` line copied
  from a pin on the GamesOMG Subnautica 2 map and press Enter, or type a place's name and pick it from the list (points of
  interest, abandoned bases, lifepods, biohacking chambers, signals, caves, air fissures, blackboxes, data cards,
  audiologs, blueprint fragments, in the game's own names). **F9** takes you back to where you were; press it again to
  swap back. F8 stays the game's feedback form.
- Each row shows its area, how deep it is, and how far it is from you (worked out each time the panel opens). Typing a
  name and pressing Enter goes to the nearest place of that name.
- **My places:** Save here keeps where you are (the name you typed, or "Near <place>"); × removes one. Kept in
  `my-places.txt` next to the mod, so they hold across your saves.
- **Tick places off:** the box on each row; each group counts "found / all", kept per save (`ticks-<save slot>.txt`). A
  ticked place moves to a closed **Found** drawer at the bottom, under the same heading; untick it and it goes back.
- **Spoilers off by default:** blackboxes, audiologs, data cards and signals are listed by kind; `ShowSpoilers = yes` in
  `settings.txt` lists them by title.
- Moves you with the engine's own teleport, which refuses a spot a swimmer doesn't fit. Watches every landing for 3 s: if
  the game shoves you out of the spot, it puts you back where you were.
- Every listed place lands where our in-game survey proved a swimmer fits, can swim to the place and back, and holds
  still: open water beside it, never inside rock, under the seabed or in water past 50 °C.
- Refuses in a vehicle ("get out of the Tadpole first"), and for a co-op guest. The pause screen's own
  `X: … Y: … Z: …` numbers paste too.
