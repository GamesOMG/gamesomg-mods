# Doggo Recall for Satisfactory

![Two tamed Lizard Doggos in FICSMAS antlers side by side in a factory](listing/doggo-recall.jpg)

**Doggos don't come when you call them. Now they do.**

You tamed one, gave it a name and a nice corner of the factory, and now it's somewhere in the swamp. You're not walking back there.
Press **F8** and you get a little window with every Lizard Doggo you've tamed, what it's called, where it is and how far it's
wandered. Click **Bring here** and it's standing next to you like nothing happened.

That's the whole mod. If you want the hard drives, Somersloops and the rest in a list too,
[GamesOMG Teleport](https://gamesomg.com/satisfactory-teleport-mod/) has the doggos and all of that. You can run both.

![The window: every tamed doggo by name, region and distance, with a Bring here button each](listing/window.png)

> Yes, AI helped make these. No, we're not sorry. They're free, they work, and they get patched faster than you can write
> the angry comment. Not for you? The back button still works.

The code was written with Anthropic's Claude, directed by us and tested in the game.

## Stuff worth knowing

- It's the same doggo, with the same name and whatever junk it was carrying.
- It still has the survival instincts of a potato. We can put it next to you, but we can't stop it walking off a cliff five minutes
  later, and a long fall kills it for good. Bring it somewhere flat, or somewhere with walls.
- Don't call it over in the middle of a fight. It gets shot too.
- It lands 1.5 to 4 m from you, on floor at your level, where you can see it, and not a step from an edge.
- If it can't land, it stays where it is and the window tells you why: no room, you're in a vehicle, in the air or swimming, one of
  the game's own windows is open, the doggo is knocked over, or another player is busy with it.
- A moment later the mod looks again and tells you "Rex is here." If it died or ran off in that moment, it tells you that instead.
- Wild ones aren't in the list. Never named yours? It's listed as Lizard Doggo, and you should feel a little bad about that.
- Already using F8 for something? Click **Change key** in the window and press another one. It won't take a key the game uses, or
  GamesOMG Teleport's.
- Region names show up in your game's language. The buttons and messages are in English.

**What we've played so far** (14 December 2026, game build 523335, SML 3.12.1): solo on Steam next to GamesOMG Teleport, for more than
two hours. It also starts on a Windows dedicated server. **What we haven't yet:** playing with friends, the Linux server, Epic, running
it without Teleport, and pressing Change key in a real world. If one of those does something weird,
[tell us](https://github.com/GamesOMG/gamesomg-mods/issues).

## Install

Needs Satisfactory on Windows (Steam or Epic) and SML 3.12.1 or newer, the mod loader made by the Satisfactory Modding team.

**Satisfactory Mod Manager:** search *Doggo Recall* and click Install ([its page on ficsit.app](https://ficsit.app/mod/GamesOMGDoggos)). It adds SML too.

Step by step, with what to do when a doggo won't come: [the guide](https://gamesomg.com/satisfactory-doggo-mod/).

**By hand:** from [Releases](https://github.com/GamesOMG/gamesomg-mods/releases), unzip the `-Windows.zip` into
`FactoryGame\Mods\GamesOMGDoggos` in the game folder, and `SML-Windows.zip` from
[SML 3.12.1](https://github.com/satisfactorymodding/SatisfactoryModLoader/releases/tag/v3.12.1) into `FactoryGame\Mods\SML`.

## Playing with friends

The host or the dedicated server needs the mod, and so does everybody who joins. A dedicated server takes our `-WindowsServer` or
`-LinuxServer` zip and SML's, into the same two folders under its own `FactoryGame/Mods`.

The game doesn't remember who tamed which doggo, so everyone sees the same list and anyone can bring any of them. Yes, your friends
can steal yours. Running the server and not having it? One setting, in `FactoryGame/Saved/GamesOMGDoggos/server.json` in the server's
folder:

```json
{ "allowGuests": false }
```

Then only the host can bring doggos, and on a dedicated server nobody can. Restart the server after changing it.

## Uninstall

Delete `FactoryGame\Mods\GamesOMGDoggos`. Your key is in `%LOCALAPPDATA%\FactoryGame\Saved\GamesOMGDoggos\`: delete that too if you
want no trace. The mod keeps nothing in your world. The mod loader notes which mods a save was played with, so the first load
without it shows a "Modded Save" warning: press Confirm and nothing goes missing. The mod makes no network calls of its own.

## Source and licence

MIT. Source: [github.com/GamesOMG/gamesomg-mods](https://github.com/GamesOMG/gamesomg-mods) (folder `satisfactory-doggos`).
Bug reports: [issues](https://github.com/GamesOMG/gamesomg-mods/issues).

The doggo half is GamesOMG Teleport 1.3.0's own code: `from-teleport.mjs` writes it from there and `--check` says whether it still
is the same.
