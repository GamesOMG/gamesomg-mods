# Moon Sweepers Teleport 1.1.2

Windows Steam 1.1.1, build 27529147. Play Grind Mode or Creative on your own or in invite-only co-op. Ask the host before using the mod. Only players using the hotkeys need to install it. Back up your saves first. The game can autosave your new location.

1. Close the game. In Steam, browse local files for Moon Sweepers.
2. Requires the unofficial Moon Sweepers BepInEx pack v0.1.0 (separate test build). Get it from https://github.com/Andrew1431/MoonSweepers-BepInExPack/releases/tag/v0.1.0. Copy the contents inside BepInExPack into the folder containing MoonSweepers.exe. Avoid mixing loaders.
3. Extract our plugin zip into that same folder. Check for BepInEx/plugins/GamesOMG.MoonTeleport.dll. Allow extra time for the first launch.
4. Match your world size at https://gamesomg.com/moon-sweepers-map/ and click Copy sector on a pin. You can also copy plain digits. Share copies a link instead.
5. Choose Invite Only. In a new Grind Mode world, open the field manual with H and take the toothbrush from the supply wall before jumping.
6. Close menus and press F7 on foot. Stay still for three seconds while the plugin checks the landing. Look around the sector for your flag or landmark.
7. Once the landing is confirmed, F10 returns you once, even during the eight-second wait between F7 jumps. Each confirmed jump replaces your previous return point. Leaving the world clears it.

## What changed

Teleport 1.1.2 restores F7 and F10 after the December 19 Windows update. Moon Sweepers still shows 1.1.1 on both builds. Close the game and replace GamesOMG.MoonTeleport.dll in BepInEx/plugins. For build 27515146 use [Teleport 1.1.1](https://github.com/GamesOMG/gamesomg-mods/releases/tag/moon-sweepers-teleport-v1.1.1). For build 27483193 use [Teleport 1.1.0](https://github.com/GamesOMG/gamesomg-mods/releases/tag/moon-sweepers-teleport-v1.1.0).

On Windows Steam build 27529147 we checked solo round trips in saved Small and Medium Creative worlds and a Large Grind Mode world. All six landings matched the requested sectors. F10 worked during the F7 cooldown. We tested invite-only co-op with a second player on build 27483193 only. Public and Friends Only lobbies are blocked. Legacy worlds are untested.

Other game binaries are blocked until checked. To uninstall, close the game and delete GamesOMG.MoonTeleport.dll. This leaves the loader and other plugins in place.

## Build from source

Run the game with the pack once to generate interop libraries. With the .NET SDK run `dotnet build -c Release -p:Version=1.1.2 -p:GameDir="C:/path/to/Moon Sweepers"` here. Only the plugin DLL is needed.
