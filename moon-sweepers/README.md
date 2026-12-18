# Moon Sweepers Teleport 1.1.0

Windows Steam 1.1.0, build 27483193. Play Normal or Creative on your own or in invite-only co-op. Ask the host before using the mod. Only players using the hotkeys need to install it. Back up your saves first. The game can autosave your new location.

1. Close the game. In Steam, browse local files for Moon Sweepers.
2. Requires the unofficial Moon Sweepers BepInEx pack v0.1.0 (separate test build). Get it from https://github.com/Andrew1431/MoonSweepers-BepInExPack/releases/tag/v0.1.0. Copy the contents inside BepInExPack into the folder containing MoonSweepers.exe. Avoid mixing loaders.
3. Extract our plugin zip into that same folder. Check for BepInEx/plugins/GamesOMG.MoonTeleport.dll. Allow extra time for the first launch.
4. Match your world size at https://gamesomg.com/moon-sweepers-map/ and click Copy sector on a pin. You can also copy plain digits. Share copies a link instead.
5. Choose Invite Only. In a new Normal world, open the field manual with H and take the toothbrush from the supply wall before jumping.
6. Close menus and press F7 on foot. Stay still for three seconds while the plugin checks the landing. Look around the sector for your flag or landmark.
7. Once the landing is confirmed, F10 returns you once, even during the eight-second wait between F7 jumps. Each confirmed jump replaces your previous return point. Leaving the world clears it.

## What changed

Version 1.1.0 adds Normal and invite-only co-op. The plugin checks the sector again after you land. A failed check keeps your previous return point. To upgrade, close the game and replace the old GamesOMG.MoonTeleport.dll with this one.

Tested on Windows Steam build 27483193. We checked Normal on a Large world and as a guest on a Small world with an unmodded host, plus Small Creative. During development we also tested hosting Medium Normal with an unmodded guest. Public and Friends Only lobbies are blocked. Legacy worlds are untested. Back up your saves before playing.

Other game binaries are blocked until checked. To uninstall, close the game and delete GamesOMG.MoonTeleport.dll. This leaves the loader and other plugins in place.

## Build from source

Run the game with the pack once to generate interop libraries. With the .NET SDK run `dotnet build -c Release -p:Version=1.1.0 -p:GameDir="C:/path/to/Moon Sweepers"` here. Only the plugin DLL is needed.
