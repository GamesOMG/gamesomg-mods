// Refusal: why you can't be moved right now, in words, or null. One place, so every trip (the list, a copied line, the Return key, and
// the way back to where you died where there is one) is refused alike.
// The game's own windows (read offline, build 27226147). A trip touches neither the cursor, the keyboard nor the time, so most of them
// don't mind: the bag, talents, skills, your stats, the map, the building menu and the minions are with you wherever you go. Three belong
// to a place, and the game doesn't close them when you're gone: a chest or the salvager (a pane beside the open bag), a workbench
// (GameState.CraftingMenu: crafting, fuel, research, the altar) and your base (PlayerBaseInfo). The game locks your movement in those,
// but the end of a stagger lifts that lock without asking, so they are asked for by name. Pause, settings and the codex stop the time,
// no stagger ends there, and the lock says no by itself.
using System;
using GamePlayer = _Project.Scripts.Player.Player;
using Bag = _Project.Scripts.UI.InventoryWindow;

namespace GamesOMG.LordOfUndeadTeleport
{
    internal static class Refusal
    {
        public static string Why(GamePlayer p)
        {
            if (p == null) return "Load a world first.";
            if (Teleporter.Dead(p)) return "You're dead. Nothing moved.";
            if (Window(p)) return "Close the game's window first. Nothing moved.";
            try { if (p.Movement != null && !p.Movement.EnabledMove) return "The game has your movement locked right now (a menu or an action). Nothing moved."; }
            catch (Exception) { }
            return null;
        }

        // a window that belongs to a place. A game that can't be asked: as before, the movement lock alone
        static bool Window(GamePlayer p)
        {
            try
            {
                var game = p.GameManager;
                if (game == null) return false;
                var state = game.GameState;
                if (state == global::GameState.CraftingMenu || state == global::GameState.PlayerBaseInfo) return true;
                if (state != global::GameState.Inventory || game.CharacterWindow == null) return false;
                var page = game.CharacterWindow.TrGetOpenedPage(global::CharacterWindowPage.Inventory);
                var bag = page != null ? page.TryCast<Bag>() : null;
                return bag != null && bag.IsAnyChestOpen();
            }
            catch (Exception) { return false; }
        }
    }
}
