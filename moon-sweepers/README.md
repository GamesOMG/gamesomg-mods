# Moon Sweepers Teleport 1.0.0

Windows Steam 1.1.0, build 27483193. Creative only. Play alone in an invite-only world. Back up your saves first. The game can autosave your new location.

1. Close the game. In Steam, browse local files for Moon Sweepers.
2. Requires the unofficial Moon Sweepers BepInEx pack v0.1.0 (separate test build). Get it from https://github.com/Andrew1431/MoonSweepers-BepInExPack/releases/tag/v0.1.0. Copy the contents inside BepInExPack into the folder containing MoonSweepers.exe. Avoid mixing loaders.
3. Extract our plugin zip into that same folder. Check for BepInEx/plugins/GamesOMG.MoonTeleport.dll. Allow extra time for the first launch.
4. Match your world size at https://gamesomg.com/moon-sweepers-map/ and click Copy sector on a pin. You can also copy plain digits. Share copies a link instead.
5. While on foot, press F7 to go to the sector. Look around for the flag or landmark. F10 takes you back once, even during the eight-second wait between jumps. The return point lasts only in this session and the next jump replaces it.

Tested F7 and F10 in Small, Medium and Large Creative worlds. Other game binaries are blocked until checked. For removal, close the game and delete GamesOMG.MoonTeleport.dll. This leaves the loader and other plugins in place.

## Build from source

Run the game with the pack once to generate interop libraries. With the .NET SDK run `dotnet build -c Release -p:GameDir="C:/path/to/Moon Sweepers"` here. Only the plugin DLL is needed.
